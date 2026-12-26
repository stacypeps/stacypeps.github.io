import Accelerate
import Foundation

// MARK: - Ce que veut dire une image, en 768 nombres
// Le « Cerveau » résume chaque photo et chaque capture en 768 nombres. Comparés à ceux d'un mot (« chien », « Snapchat »), ils disent si l'image parle de ça.
// Les mots sont calculés d'avance sur nos ordinateurs et rangés dans l'app (`Sujets`) : on peut en ajouter sans tout relire. Rien ne quitte l'iPhone.

/// Une pile de choses qui montrent la même chose
enum Topic: Hashable, Identifiable {
    /// Grande famille apprise par nous, sujet précis d'une photo, genre de capture ou d'image d'écran reçue
    case family(Family), subject(Int), screen(Int)
    var id: String {
        switch self {
        case .family(let f): return "f-" + f.rawValue
        case .subject(let i): return "s-\(i)"
        case .screen(let i): return "e-\(i)"
        }
    }
    var title: String {
        switch self {
        case .family(let f): return f.plural
        case .subject(let i): return Vocabulary.shared.photos[i].name
        case .screen(let i): return Vocabulary.shared.groups[i].name
        }
    }
    var isScreen: Bool { if case .screen = self { return true } else { return false } }
    var isDelicate: Bool { ["Banque et argent", "Billets et trajets", "Cours et notes", "Messages et discussions"].contains(title) }
    /// L'app peut proposer d'en jeter d'autres du même genre. Jamais les personnes.
    var offersMore: Bool {
        switch self {
        case .family(let f): return f.offersMore
        case .subject(let i): return !Vocabulary.shared.photos[i].people
        case .screen: return true
        }
    }
}

struct TopicPile: Identifiable { let topic: Topic; let count: Int; let bytes: Int64; let covers: [MediaItem]; var id: String { topic.id } }

/// Les sujets et les mots que Bazarde connaît
final class Vocabulary: Sendable {
    struct Subject: Decodable, Sendable { let name: String; let rows: [Int]; let floor: Float; let people: Bool; let mean: Float; let sd: Float }
    struct Group: Decodable, Sendable { let name: String; let rows: [Int] }
    struct Word: Decodable, Sendable { let names: [String]; let rows: [Int]; let screen: Bool; let mean: Float; let sd: Float }
    private struct File: Decodable { let scale: Float; let bias: Float; let photos: [Subject]; let groups: [Group]; let words: [Word] }

    static let shared = Vocabulary()
    static let length = 768
    let photos: [Subject], groups: [Group], words: [Word]
    private let scale: Float, bias: Float, count: Int
    /// Une colonne par phrase
    private let table: [Float]

    private init() {
        guard let j = Bundle.main.url(forResource: "Sujets", withExtension: "json"), let b = Bundle.main.url(forResource: "Sujets", withExtension: "bin"),
              let d = try? Data(contentsOf: j), let f = try? JSONDecoder().decode(File.self, from: d), let raw = try? Data(contentsOf: b) else {
            assertionFailure("Sujets manquants"); photos = []; groups = []; words = []; scale = 0; bias = 0; count = 0; table = []; return
        }
        let v = raw.withUnsafeBytes { $0.bindMemory(to: Float16.self).map(Float.init) }, n = v.count / Self.length
        var t = [Float](repeating: 0, count: v.count)
        vDSP_mtrans(v, 1, &t, 1, vDSP_Length(Self.length), vDSP_Length(n))
        (photos, groups, words, scale, bias, count, table) = (f.photos, f.groups, f.words, f.scale, f.bias, n, t)
    }

    /// Pour chaque image, sa note avec chaque phrase connue. Au-dessus de 0 : presque sûr.
    func notes(_ vectors: [Float]) -> [ArraySlice<Float>] {
        let n = vectors.count / Self.length
        guard n > 0, count > 0 else { return [] }
        var out = [Float](repeating: 0, count: n * count), s = scale, b = bias
        vDSP_mmul(vectors, 1, table, 1, &out, 1, vDSP_Length(n), vDSP_Length(count), vDSP_Length(Self.length))
        vDSP_vsmsa(out, 1, &s, &b, &out, 1, vDSP_Length(out.count))
        return (0..<n).map { out[($0 * count)..<(($0 + 1) * count)] }
    }

    struct Label: Equatable { var subjects: [Int] = []; var screen: Int? = nil; var looksLikeScreen = false; var guarded = false }

    /// Réglé sur 22 000 photos publiques : une photo au hasard sur 10 000 est prise pour une image d'écran
    func label(_ r: ArraySlice<Float>) -> Label {
        func top(_ rows: [Int]) -> Float { rows.reduce(-99) { max($0, r[r.startIndex + $1]) } }
        func odds(_ x: Float) -> Float { 1 / (1 + exp(-x)) }
        let tops = photos.map { top($0.rows) }, best = tops.max() ?? -99
        let subjects = photos.indices.filter { i in
            let p = photos[i], x = tops[i], z = (x - p.mean) / p.sd
            return x >= best - 4 && (x > p.floor && z > 2.5 || x > p.floor - 2 && z > 5)
        }.sorted { tops[$0] > tops[$1] }
        // Hésiter entre « Snapchat » et « story », c'est être sûr du genre : les notes d'un genre s'additionnent
        let sums = groups.map { $0.rows.reduce(Float(0)) { $0 + odds(r[r.startIndex + $1]) } }, high = sums.max() ?? 0
        return Label(subjects: subjects, screen: high >= 0.005 ? sums.firstIndex(of: high) : nil, looksLikeScreen: high > 0.12 && high > 1.5 * odds(best))
    }

    // MARK: Recherche

    static func plain(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR")).lowercased().replacingOccurrences(of: "’", with: "'").trimmingCharacters(in: .whitespacesAndNewlines)
    }
    /// « chiens » et « chien » sont le même mot
    private static func stem(_ s: String) -> String { s.count > 3 && (s.hasSuffix("s") || s.hasSuffix("x")) ? String(s.dropLast()) : s }
    private static let skipped: Set<String> = ["de", "du", "des", "la", "le", "les", "un", "une", "mes", "ma", "mon", "et", "avec", "sur", "photo", "photos", "image", "images", "capture", "captures"]

    private lazy var names: [(name: String, word: Int)] = words.enumerated().flatMap { i, w in w.names.map { (Self.plain($0), i) } }
    private func exact(_ s: String) -> Int? { names.first { $0.name == s }?.word ?? names.first { Self.stem($0.name) == Self.stem(s) }?.word }
    private func starting(_ s: String) -> [Int] {
        var seen = Set<Int>()
        let q = Self.stem(s)
        guard q.count >= 2 else { return [] }
        return names.filter { n in n.name.hasPrefix(q) || n.name.split(whereSeparator: { " ',".contains($0) }).contains { $0.hasPrefix(q) } }.sorted { ($0.name.hasPrefix(q) ? 0 : 1, $0.name.count) < ($1.name.hasPrefix(q) ? 0 : 1, $1.name.count) }.map(\.word).filter { seen.insert($0).inserted }
    }
    /// Ce qu'on a compris de la demande : les mots à trouver ensemble, et d'autres idées proches
    func understand(_ text: String) -> (words: [Int], others: [Int]) {
        let q = Self.plain(text), near = starting(q)
        if let w = exact(q) { return ([w], near.filter { $0 != w }) }
        if let w = near.first { return ([w], Array(near.dropFirst())) }
        var left = q.split(separator: " ").map(String.init).filter { !Self.skipped.contains($0) }, found: [Int] = []
        // « coucher de soleil plage » : d'abord les mots les plus longs
        while !left.isEmpty {
            var step = 1
            for n in stride(from: min(3, left.count), through: 1, by: -1) { if let w = exact(left.prefix(n).joined(separator: " ")) ?? (n == 1 ? starting(left[0]).first : nil) { found.append(w); step = n; break } }
            left.removeFirst(step)
        }
        return (found, [])
    }
    /// À quel point une image répond au mot. Vide : elle n'en parle pas.
    func score(_ word: Int, _ r: ArraySlice<Float>) -> Float? {
        let w = words[word], x = w.rows.reduce(-99) { max($0, r[r.startIndex + $1]) }, z = (x - w.mean) / w.sd
        return w.screen ? (x > -3 ? x : nil) : x > -5 && z > 2.5 || x > -6.5 && z > 5 ? x : nil
    }
}

/// Le résumé de chaque image, gardé sur l'iPhone : 769 octets chacune
final class Senses: @unchecked Sendable {
    static let shared = Senses()
    private static let url = Store.dir.appendingPathComponent("sens.plist"), size = Vocabulary.length + 1
    private let lock = NSLock()
    private var data: [String: Data] = [:]
    private var labels: [String: Vocabulary.Label] = [:]
    private var loaded = false

    private let loading = NSLock()
    /// À appeler hors du fil principal : relit tout et retrouve les sujets. L'écran n'attend jamais : pendant ce temps, `all` est seulement vide.
    func load() {
        loading.withLock {
            guard !loaded else { return }
            let d = ((try? Data(contentsOf: Self.url)).flatMap { try? PropertyListDecoder().decode([String: Data].self, from: $0) } ?? [:]).filter { $0.value.count == Self.size }
            let l = Self.labels(d)
            lock.withLock { data = d.merging(data) { $1 }; labels = l.merging(labels) { $1 } }
            loaded = true
        }
    }
    private static func labels(_ d: [String: Data]) -> [String: Vocabulary.Label] {
        let ids = Array(d.keys)
        var l: [String: Vocabulary.Label] = [:]
        for s in stride(from: 0, to: ids.count, by: 512) {
            let part = ids[s..<min(s + 512, ids.count)]
            for (id, r) in zip(part, Vocabulary.shared.notes(part.flatMap { floats(d[$0]!) })) { l[id] = Vocabulary.shared.label(r); l[id]!.guarded = d[id]!.last == 1 }
        }
        return l
    }
    #if DEBUG
    func relabel() -> Int { Self.labels(lock.withLock { data }).count }
    #endif
    func save() { let d = lock.withLock { data }, e = PropertyListEncoder(); e.outputFormat = .binary; try? e.encode(d).write(to: Self.url, options: .atomic) }
    func has(_ id: String) -> Bool { lock.withLock { data[id] != nil } }
    func keepOnly(_ ids: Set<String>) { lock.withLock { data = data.filter { ids.contains($0.key) }; labels = labels.filter { ids.contains($0.key) } } }
    func forget() { lock.withLock { data = [:]; labels = [:] } }
    func label(_ id: String) -> Vocabulary.Label? { lock.withLock { labels[id] } }
    var all: [String: Vocabulary.Label] { lock.withLock { labels } }

    /// `guarded` : papier d'identité ou carte, à ne jamais proposer
    func set(_ id: String, _ v: [Float], guarded: Bool) {
        guard v.count == Vocabulary.length, let top = v.map(abs).max(), top > 0 else { return }
        var d = Data(v.map { UInt8(bitPattern: Int8(($0 / top * 127).rounded())) }); d.append(guarded ? 1 : 0)
        var l = Vocabulary.shared.notes(Self.floats(d)).first.map(Vocabulary.shared.label) ?? .init(); l.guarded = guarded
        lock.withLock { data[id] = d; labels[id] = l }
    }
    private static func floats(_ d: Data) -> [Float] {
        var f = [Float](repeating: 0, count: Vocabulary.length), n: Float = 0
        d.withUnsafeBytes { vDSP_vflt8($0.bindMemory(to: Int8.self).baseAddress!, 1, &f, 1, vDSP_Length(f.count)) }
        vDSP_svesq(f, 1, &n, vDSP_Length(f.count)); n = n.squareRoot()
        vDSP_vsdiv(f, 1, &n, &f, 1, vDSP_Length(f.count))
        return f
    }

    /// Les images qui parlent de tous ces mots, les plus sûres d'abord
    func search(_ words: [Int]) -> [String] {
        guard !words.isEmpty else { return [] }
        let d = lock.withLock { data }, ids = Array(d.keys)
        var out: [(String, Float)] = []
        for s in stride(from: 0, to: ids.count, by: 512) {
            if Task.isCancelled { return [] }
            let part = ids[s..<min(s + 512, ids.count)]
            for (id, r) in zip(part, Vocabulary.shared.notes(part.flatMap { Self.floats(d[$0]!) })) {
                let n = words.compactMap { Vocabulary.shared.score($0, r) }
                if n.count == words.count { out.append((id, n.min()!)) }
            }
        }
        return out.sorted { $0.1 > $1.1 }.map(\.0)
    }

    /// Mesuré sur des photos publiques : à partir de 0,75, un café ramène des cafés et une chambre des chambres
    static let sameKind: Float = 0.75
    /// Les images du même genre, les plus ressemblantes d'abord. Marche même quand l'IA n'a pas de mot pour ça.
    func alike(_ id: String, limit: Int = 300) -> [String] {
        let d = lock.withLock { data }
        guard let me = d[id].map(Self.floats) else { return [] }
        return d.compactMap { k, v -> (String, Float)? in
            guard k != id else { return nil }
            let s = vDSP.dot(me, Self.floats(v))
            return s > Self.sameKind ? (k, s) : nil
        }.sorted { $0.1 > $1.1 }.prefix(limit).map(\.0)
    }
}

import Accelerate
import Foundation

// MARK: - Ce que veut dire une image, en 768 nombres
// Le « Cerveau » résume chaque photo et chaque capture en 768 nombres. Comparés à ceux d'un mot (« chien », « Snapchat »), ils disent si l'image parle de ça.
// Les mots sont calculés d'avance sur nos ordinateurs et rangés dans l'app (`Sujets`) : on peut en ajouter sans tout relire. Rien ne quitte l'iPhone.

/// Une pile de choses qui montrent la même chose
enum Topic: Hashable, Identifiable {
    /// Grande famille apprise par nous, sujet précis d'une photo, genre de capture ou d'image d'écran reçue
    case family(Family), subject(Int), screen(Int)
    /// Des photos qui vont ensemble, sans mot pour le dire
    case alike(Int)
    var id: String {
        switch self {
        case .family(let f): return "f-" + f.rawValue
        case .subject(let i): return "s-\(i)"
        case .screen(let i): return "e-\(i)"
        case .alike(let i): return "z-\(i)"
        }
    }
    var title: String {
        switch self {
        case .family(let f): return f.plural
        case .subject(let i): return Vocabulary.shared.photos[i].name
        case .screen(let i): return Vocabulary.shared.groups[i].name
        case .alike: return "Se ressemblent"
        }
    }
    var isAlike: Bool { if case .alike = self { return true } else { return false } }
    var isScreen: Bool { if case .screen = self { return true } else { return false } }
    var isDelicate: Bool { ["Banque et argent", "Billets et trajets", "Cours et notes", "Messages et discussions", "Cours et exercices", "Notes manuscrites", "Médicament"].contains(title) }
    /// L'IA peut demander si tu jettes ce genre d'images : ce qu'on accumule sans y penser.
    /// Jamais les personnes, les papiers, ni les souvenirs (paysages, voyages, animaux).
    var canAsk: Bool {
        switch self {
        case .family(let f): return f == .plat || f == .image || f.isNote
        case .subject: return Self.piled.contains(title)
        case .screen: return !isDelicate
        case .alike: return false
        }
    }
    /// Photo d'une chose, prise pour la montrer ou la vendre : elle sert un moment, puis reste là
    var isObject: Bool { if case .subject = self { return Self.objects.contains(title) } else { return false } }
    private static let objects: Set<String> = ["Vêtements", "Chaussures", "Colis", "Produits et emballages", "Cosmétiques et soins", "Électroménager", "Bouteilles et canettes", "Meubles", "Outils et réparation", "Câbles et électronique", "Téléphone", "Ordinateur", "Place de parking", "Parfum", "Sac"]
    private static let piled: Set<String> = ["Vêtements", "Chaussures", "Colis", "Produits et emballages", "Cosmétiques et soins", "Électroménager", "Bouteilles et canettes", "Meubles", "Plat", "Burger", "Pizza", "Sushi", "Pâtes", "Dessert", "Boisson", "Café", "Fruits", "Courses", "Viande et grillade", "Livre", "Affiche", "Menu", "Ordinateur", "Téléphone", "Enseignes", "Place de parking", "Outils et réparation", "Câbles et électronique", "Magasin", "Voiture", "Intérieur de voiture", "Parfum", "Sac", "Jouet"]
    /// L'app peut proposer d'en jeter d'autres du même genre. Jamais les personnes.
    var offersMore: Bool {
        switch self {
        case .family(let f): return f.offersMore
        case .subject(let i): return !Vocabulary.shared.photos[i].people
        case .screen: return true
        case .alike: return false   // sans mot, on ne sait pas si ce sont des gens
        }
    }
}

struct TopicPile: Identifiable { let topic: Topic; let count: Int; let bytes: Int64; let covers: [MediaItem]; var id: String { topic.id } }

/// Les sujets et les mots que Bazarde connaît
final class Vocabulary: Sendable {
    /// `learned` : modèle entraîné sur des photos publiques, pour les sujets qui avaient assez d'exemples. Les autres se reconnaissent aux phrases seules.
    struct Learned: Decodable, Sendable { let row: Int; let shift: Float }
    struct Subject: Decodable, Sendable { let name: String; let rows: [Int]; let floor: Float; let people: Bool; let mean: Float; let sd: Float; let learned: Learned? }
    struct Group: Decodable, Sendable { let name: String; let rows: [Int] }
    struct Word: Decodable, Sendable { let names: [String]; let rows: [Int]; let screen: Bool; let mean: Float; let sd: Float; let subject: Int? }
    /// Quand croire son premier mot : appris sur 780 photos publiques vérifiées à l'œil
    struct Certain: Decodable, Sendable { let weights: [Float]; let shift: Float; let floor: Float }
    private struct File: Decodable { let certain: Certain; let scale: Float; let bias: Float; let photos: [Subject]; let groups: [Group]; let words: [Word] }

    static let shared = Vocabulary()
    static let length = 768
    let photos: [Subject], groups: [Group], words: [Word]
    private let scale: Float, bias: Float, count: Int, certain: Certain
    /// Une colonne par phrase
    private let table: [Float]

    private init() {
        guard let j = Bundle.main.url(forResource: "Sujets", withExtension: "json"), let b = Bundle.main.url(forResource: "Sujets", withExtension: "bin"),
              let d = try? Data(contentsOf: j), let f = try? JSONDecoder().decode(File.self, from: d), let raw = try? Data(contentsOf: b) else {
            assertionFailure("Sujets manquants"); photos = []; groups = []; words = []; scale = 0; bias = 0; count = 0; certain = Certain(weights: [], shift: 0, floor: 0); table = []; names = []; return
        }
        let v = raw.withUnsafeBytes { $0.bindMemory(to: Float16.self).map(Float.init) }, n = v.count / Self.length
        var t = [Float](repeating: 0, count: v.count)
        vDSP_mtrans(v, 1, &t, 1, vDSP_Length(Self.length), vDSP_Length(n))
        (photos, groups, words, scale, bias, count, certain, table) = (f.photos, f.groups, f.words, f.scale, f.bias, n, f.certain, t)
        names = f.words.enumerated().flatMap { i, w in w.names.map { (Self.plain($0), i) } }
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

    /// Note du modèle appris. Au-dessus de 1 : on peut le dire.
    private func learned(_ i: Int, _ r: ArraySlice<Float>) -> Float? { photos[i].learned.map { r[r.startIndex + $0.row] + $0.shift } }

    /// Images d'écran : réglé sur 22 000 photos publiques, une photo au hasard sur 10 000 est prise pour une image d'écran
    func label(_ r: ArraySlice<Float>) -> Label {
        func top(_ rows: [Int]) -> Float { rows.reduce(-99) { max($0, r[r.startIndex + $1]) } }
        func odds(_ x: Float) -> Float { 1 / (1 + exp(-x)) }
        let tops = photos.map { top($0.rows) }, best = tops.max() ?? -99
        let zs = photos.indices.map { (tops[$0] - photos[$0].mean) / photos[$0].sd }, own = photos.indices.map { learned($0, r) }
        let notes = photos.indices.map { i -> Float in
            let known = zs[i] > 1 ? own[i] ?? -99 : -99, told = tops[i] > photos[i].floor - 3 && zs[i] > 1.5 ? 1 + tops[i] - photos[i].floor : -99
            return max(known, told)
        }
        var subjects: [Int] = []
        let rank = photos.indices.filter { notes[$0] > -50 }.sorted { notes[$0] > notes[$1] }
        // Le premier mot, si Baz est assez sûr de lui. Sur 149 photos publiques tirées au hasard, il parle 83 fois sur 100 et il a raison 96 fois sur 100.
        if let a = rank.first, certain.weights.count == 6 {
            let q = notes[a], next = rank.count > 1 ? max(notes[rank[1]], -9) : -9
            let signs = [q, min(q - next, 6), min(max(tops[a] - photos[a].floor, -8), 6), min(zs[a], 8), photos[a].people ? q : 0, min(max(own[a] ?? -6, -6), 8)]
            if zip(signs, certain.weights).reduce(certain.shift, { $0 + $1.0 * $1.1 }) > certain.floor {
                // Puis les autres sujets, seulement s'ils sont clairs
                subjects = [a] + rank.dropFirst().filter { i in
                    let p = photos[i], x = tops[i], told = x >= best - 4 && (x > p.floor && zs[i] > 2.5 || x > p.floor - 2 && zs[i] > 5), known = zs[i] > 2 && (own[i] ?? -99) > 1
                    return notes[i] >= q - 4 && (told || known)
                }
            }
        }
        // Hésiter entre « Snapchat » et « story », c'est être sûr du genre : les notes d'un genre s'additionnent
        let sums = groups.map { $0.rows.reduce(Float(0)) { $0 + odds(r[r.startIndex + $1]) } }, high = sums.max() ?? 0
        return Label(subjects: subjects, screen: high >= 0.005 ? sums.firstIndex(of: high) : nil, looksLikeScreen: high > 0.12 && high > 1.5 * odds(best))
    }

    /// Le nom d'une pile entière : la moyenne de vingt photos est bien plus claire qu'une seule
    func name(_ rows: [ArraySlice<Float>]) -> Int? {
        guard !rows.isEmpty else { return nil }
        let known = photos.indices.compactMap { i in photos[i].learned == nil ? nil : (i, rows.reduce(Float(0)) { $0 + (learned(i, $1) ?? 0) } / Float(rows.count)) }
        if let top = known.max(by: { $0.1 < $1.1 }), top.1 > 0 { return top.0 }
        let means = photos.map { p in rows.reduce(Float(0)) { sum, r in sum + p.rows.reduce(-99) { max($0, r[r.startIndex + $1]) } } / Float(rows.count) }
        guard let i = means.indices.max(by: { means[$0] < means[$1] }), means[i] > -7, (means[i] - photos[i].mean) / photos[i].sd > 2.5 else { return nil }
        return i
    }

    // MARK: Recherche

    static func plain(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR")).lowercased().replacingOccurrences(of: "’", with: "'").trimmingCharacters(in: .whitespacesAndNewlines)
    }
    /// « chiens » et « chien » sont le même mot
    private static func stem(_ s: String) -> String { s.count > 3 && (s.hasSuffix("s") || s.hasSuffix("x")) ? String(s.dropLast()) : s }
    private static let skipped: Set<String> = ["de", "du", "des", "la", "le", "les", "un", "une", "mes", "ma", "mon", "et", "avec", "sur", "photo", "photos", "image", "images", "capture", "captures"]

    private let names: [(name: String, word: Int)]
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
        if w.screen { return x > -3 ? x : nil }
        let known = w.subject.flatMap { learned($0, r) } ?? -99
        return known > 1 && z > 2 || x > -5 && z > 2.5 || x > -8 && z > 3.5 ? max(x, known - 8) : nil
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
    /// Tes corrections : pour chaque image, les sujets qui ne sont pas les bons. Gardées même si on relit tout.
    private var refused: [String: Set<String>] = {
        #if DEBUG
        if ProcessInfo.processInfo.environment["TRI_OUBLI"] != nil { return [:] }   // l'essai repart sans correction
        #endif
        return Store.load([String: Set<String>].self, "corrections.json") ?? [:]
    }()
    var corrections: Int { lock.withLock { refused.count } }
    func isRefused(_ id: String, _ title: String) -> Bool { lock.withLock { refused[id]?.contains(title) == true } }
    private static func fix(_ l: Vocabulary.Label, _ no: Set<String>?) -> Vocabulary.Label {
        guard let no else { return l }
        var l = l
        l.subjects.removeAll { no.contains(Vocabulary.shared.photos[$0].name) }
        if let s = l.screen, no.contains(Vocabulary.shared.groups[s].name) { l.screen = nil }
        return l
    }
    /// « Ce n'est pas un chien » : vaut pour ces images, et pour celles rangées pareil qui leur ressemblent presque trait pour trait
    func refuse(_ ids: [String], _ title: String) -> Int {
        let (d, l) = lock.withLock { (data, labels) }, v = Vocabulary.shared, asked = Set(ids), wrong = ids.compactMap { d[$0].map(Self.floats) }
        let near = l.filter { id, x in !asked.contains(id) && (x.subjects.contains { v.photos[$0].name == title } || x.screen.map { v.groups[$0].name } == title) }.keys
            .filter { id in d[id].map(Self.floats).map { f in wrong.contains { vDSP.dot($0, f) > 0.92 } } ?? false }
        let all = asked.union(near)
        let kept = lock.withLock { () -> [String: Set<String>] in
            for id in all { refused[id, default: []].insert(title); if let x = labels[id] { labels[id] = Self.fix(x, refused[id]) } }
            return refused
        }
        Store.save(kept, "corrections.json")
        return all.count
    }

    private let loading = NSLock()
    /// À appeler hors du fil principal : relit tout et retrouve les sujets. L'écran n'attend jamais : pendant ce temps, `all` est seulement vide.
    func load() {
        loading.withLock {
            guard !loaded else { return }
            let d = ((try? Data(contentsOf: Self.url)).flatMap { try? PropertyListDecoder().decode([String: Data].self, from: $0) } ?? [:]).filter { $0.value.count == Self.size }
            let no = lock.withLock { refused }, l = Dictionary(uniqueKeysWithValues: Self.labels(d).map { ($0.key, Self.fix($0.value, no[$0.key])) })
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
        lock.withLock { data[id] = d; labels[id] = Self.fix(l, refused[id]) }
    }
    /// À quel point deux images disent la même chose, de 0 à 1. Rien si l'une n'a pas été lue.
    func likeness(_ a: String, _ b: String) -> Float? {
        let (x, y) = lock.withLock { (data[a], data[b]) }
        guard let x, let y else { return nil }
        return vDSP.dot(Self.floats(x), Self.floats(y))
    }
    /// Le résumé d'une image, sauf papier d'identité
    func sense(_ id: String) -> Data? { lock.withLock { data[id].flatMap { $0.last == 1 ? nil : $0 } } }
    static func floats(_ d: Data) -> [Float] {
        var f = [Float](repeating: 0, count: Vocabulary.length), n: Float = 0
        d.withUnsafeBytes { vDSP_vflt8($0.bindMemory(to: Int8.self).baseAddress!, 1, &f, 1, vDSP_Length(f.count)) }
        vDSP_svesq(f, 1, &n, vDSP_Length(f.count)); n = n.squareRoot()
        vDSP_vsdiv(f, 1, &n, &f, 1, vDSP_Length(f.count))
        return f
    }

    struct Kindred: Equatable { var names: [String: Int] = [:]; var piles: [[String]] = [] }
    /// Ce qu'une photo seule ne dit pas, ses voisines le disent. `photos` : récentes d'abord, sans les captures.
    /// 1. Entourée de photos d'un même sujet, elle prend ce sujet (96 % d'accord sur 737 photos publiques). 2. Le reste se range par ressemblance, et une pile peut recevoir un nom.
    func kindred(_ photos: [String]) -> Kindred {
        let (d, l) = lock.withLock { (data, labels) }
        let ids = photos.filter { d[$0] != nil && l[$0]?.guarded == false }, n = ids.count, len = Vocabulary.length
        guard n > 5 else { return Kindred() }
        let table = ids.flatMap { Self.floats(d[$0]!) }
        var names = ids.map { l[$0]!.looksLikeScreen ? nil : l[$0]!.subjects.first }
        let unknown = Array(ids.indices.filter { names[$0] == nil && !l[ids[$0]]!.looksLikeScreen }.prefix(12_000))
        /// Pour chaque photo de `a`, ses voisines dans `b`
        func near(_ a: [Int], _ b: [Int], _ limit: Float, _ use: (Int, [(at: Int, s: Float)]) -> Void) -> Bool {
            let B = b.count == n ? table : b.flatMap { table[($0 * len)..<(($0 + 1) * len)] }
            var t = [Float](repeating: 0, count: B.count)
            vDSP_mtrans(B, 1, &t, 1, vDSP_Length(len), vDSP_Length(b.count))
            for s in stride(from: 0, to: a.count, by: 256) {
                if Task.isCancelled { return false }
                let part = a[s..<min(s + 256, a.count)], A = part.flatMap { table[($0 * len)..<(($0 + 1) * len)] }
                var dot = [Float](repeating: 0, count: part.count * b.count)
                vDSP_mmul(A, 1, t, 1, &dot, 1, vDSP_Length(part.count), vDSP_Length(b.count), vDSP_Length(len))
                dot.withUnsafeBufferPointer { p in
                    for (r, i) in part.enumerated() {
                        var found: [(at: Int, s: Float)] = []
                        for c in 0..<b.count where p[r * b.count + c] > limit && b[c] != i { found.append((c, p[r * b.count + c])) }
                        use(s + r, found)
                    }
                }
            }
            return true
        }
        var out = Kindred(), given: [Int: Int] = [:]
        guard near(unknown, Array(ids.indices), 0.77, { k, found in
            let close = found.sorted { $0.s > $1.s }.prefix(15), votes = Dictionary(grouping: close.compactMap { names[$0.at] }) { $0 }
            guard votes.values.reduce(0, { $0 + $1.count }) >= 4, let best = votes.max(by: { ($0.value.count, $1.key) < ($1.value.count, $0.key) }), Double(best.value.count) >= 0.6 * Double(close.count), !isRefused(ids[unknown[k]], Vocabulary.shared.photos[best.key].name) else { return }
            given[unknown[k]] = best.key
        }) else { return out }
        for (i, s) in given { names[i] = s; out.names[ids[i]] = s }

        let rest = unknown.filter { names[$0] == nil }
        var links = [[Int32]](repeating: [], count: rest.count)
        guard near(rest, rest, 0.78, { k, found in links[k] = found.map { Int32($0.at) } }) else { return Kindred() }
        // La plus entourée d'abord : elle et ses voisines font une pile
        var free = [Bool](repeating: true, count: rest.count), count = links.map(\.count)
        while let top = count.indices.max(by: { count[$0] < count[$1] }), count[top] >= 5 {
            let pile = [top] + links[top].map(Int.init).filter { free[$0] }
            for i in pile { free[i] = false; count[i] = -1 }
            for i in pile { for j in links[i] where free[Int(j)] { count[Int(j)] -= 1 } }
            let own = pile.map { ids[rest[$0]] }
            if let s = Vocabulary.shared.name(Vocabulary.shared.notes(pile.flatMap { table[(rest[$0] * len)..<((rest[$0] + 1) * len)] })) { for id in own where !isRefused(id, Vocabulary.shared.photos[s].name) { out.names[id] = s } }
            else { out.piles.append(own) }
        }
        return out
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

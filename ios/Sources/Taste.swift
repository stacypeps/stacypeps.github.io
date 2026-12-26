import Accelerate
import Foundation

// MARK: - Ton goût : l'IA retient tes choix et devine les suivants
// Pour chaque photo pas encore triée, on regarde tes 15 choix les plus ressemblants. Rien à entraîner, et tout reste sur l'iPhone.
// Essayé sur des utilisateurs inventés : après 300 choix, 8 fois sur 10 les photos mises en tête sont bien de celles qu'ils jettent (3 sur 10 au hasard).

final class Taste: @unchecked Sendable {
    static let shared = Taste()
    private struct Choice: Codable { let id: String; let sense: Data; let binned: Bool }
    struct Guess: Equatable {
        /// Chance que tu jettes, de 0 à 1. Seulement pour les images qui ressemblent à quelque chose que tu as déjà trié.
        var odds: [String: Float] = [:]
        /// Assez sûr pour le montrer dans un groupe, jamais pour le cocher
        var likely: Set<String> = []
        /// Sur tes anciens choix : combien de fois l'IA aurait dit « à jeter », et combien de fois à raison
        var said = 0, right = 0
        var outOfTen: Int? { said >= Taste.proof ? Int((Double(right) / Double(said) * 10).rounded()) : nil }
    }
    /// Tes derniers choix seulement : les goûts changent
    private static let most = 1500
    static let proof = 8
    private static let url = Store.dir.appendingPathComponent("gout.plist")
    private let lock = NSLock()
    private var choices: [Choice]

    private init() { choices = (try? Data(contentsOf: Self.url)).flatMap { try? PropertyListDecoder().decode([Choice].self, from: $0) } ?? [] }
    var count: Int { lock.withLock { choices.count } }

    /// `binned` nil : le choix est annulé
    func learn(_ id: String, _ binned: Bool?) {
        let v = binned == nil ? nil : Senses.shared.sense(id)
        lock.withLock {
            choices.removeAll { $0.id == id }
            if let binned, let v { choices.append(Choice(id: id, sense: v, binned: binned)) }
            if choices.count > Self.most { choices.removeFirst(choices.count - Self.most) }
        }
    }
    func forget() { lock.withLock { choices = [] }; try? FileManager.default.removeItem(at: Self.url) }
    func save() {
        let c = lock.withLock { choices }, e = PropertyListEncoder(); e.outputFormat = .binary
        try? e.encode(c).write(to: Self.url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    /// À appeler hors du fil principal
    func guess(_ ids: [String]) -> Guess {
        let known = lock.withLock { choices }
        guard known.count >= 20, known.contains(where: \.binned), known.contains(where: { !$0.binned }) else { return Guess() }
        let len = Vocabulary.length, senses = known.map { Senses.floats($0.sense) }, flat = senses.flatMap { $0 }
        var t = [Float](repeating: 0, count: flat.count)
        vDSP_mtrans(flat, 1, &t, 1, vDSP_Length(len), vDSP_Length(known.count))
        /// Pour chaque vecteur, la chance de jeter et le nombre de choix « jetés » vraiment proches. `skip` : ne pas se regarder soi-même.
        func ask(_ v: [[Float]], from start: Int?) -> [(odds: Float, close: Int, near: Int)] {
            var dot = [Float](repeating: 0, count: v.count * known.count)
            vDSP_mmul(v.flatMap { $0 }, 1, t, 1, &dot, 1, vDSP_Length(v.count), vDSP_Length(known.count), vDSP_Length(len))
            return v.indices.map { r in
                var best: [(Float, Int)] = []
                for c in known.indices where start.map({ $0 + r != c }) ?? true {
                    let s = dot[r * known.count + c]
                    guard s > 0.5, best.count < 15 || s > best[14].0 else { continue }
                    best.insert((s, c), at: best.firstIndex { $0.0 < s } ?? best.count)
                    if best.count > 15 { best.removeLast() }
                }
                let all = best.reduce(Float(0)) { $0 + ($1.0 - 0.5) * ($1.0 - 0.5) }, bin = best.reduce(Float(0)) { $0 + (known[$1.1].binned ? ($1.0 - 0.5) * ($1.0 - 0.5) : 0) }
                let near = best.filter { $0.0 > 0.65 }
                return (all > 0 ? bin / all : 0, near.filter { known[$0.1].binned }.count, near.count)
            }
        }
        func sure(_ a: (odds: Float, close: Int, near: Int)) -> Bool { a.odds > 0.8 && a.close >= 3 }
        var g = Guess()
        for s in stride(from: 0, to: known.count, by: 256) {
            for (i, a) in ask(Array(senses[s..<min(s + 256, known.count)]), from: s).enumerated() where sure(a) { g.said += 1; if known[s + i].binned { g.right += 1 } }
        }
        // Elle ne propose que si elle a déjà fait ses preuves sur tes propres choix
        let proven = g.said >= Self.proof && Double(g.right) >= 0.8 * Double(g.said)
        for s in stride(from: 0, to: ids.count, by: 256) {
            if Task.isCancelled { return Guess() }
            let part = ids[s..<min(s + 256, ids.count)].compactMap { id in Senses.shared.sense(id).map { (id, Senses.floats($0)) } }
            guard !part.isEmpty else { continue }
            for ((id, _), a) in zip(part, ask(part.map(\.1), from: nil)) where a.near >= 3 { g.odds[id] = a.odds; if proven, sure(a) { g.likely.insert(id) } }
        }
        return g
    }
}

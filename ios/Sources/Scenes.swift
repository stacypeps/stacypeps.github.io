import Foundation
import Accelerate

// MARK: - Même scène, autre jour
// L'empreinte de chaque photo (768 nombres calculés par Vision, sur l'iPhone) sert à retrouver
// la même chose photographiée à des moments différents. Une ressemblance, jamais une certitude.

struct Prints: Codable {
    static let length = 768
    /// Empreinte normalisée en demi-précision : 1,5 ko par photo
    private(set) var data: [String: Data] = [:]

    func has(_ id: String) -> Bool { data[id] != nil }
    mutating func set(_ id: String, _ v: [Float]) {
        guard v.count == Self.length else { return }
        data[id] = v.map(Float16.init).withUnsafeBytes { Data($0) }
    }
    mutating func keepOnly(_ ids: Set<String>) { data = data.filter { ids.contains($0.key) } }
    func vector(_ id: String) -> [Float]? {
        data[id].map { d in d.withUnsafeBytes { raw in raw.bindMemory(to: Float16.self).map(Float.init) } }
    }

    /// Même mesure que `computeDistance` de Vision (vérifié : écart inférieur à un millionième)
    func distance(_ a: String, _ b: String) -> Float? {
        guard let x = vector(a), let y = vector(b) else { return nil }
        return vDSP.distanceSquared(x, y).squareRoot()
    }

    static let url = Store.dir.appendingPathComponent("prints.plist")
    static func load() -> Prints {
        (try? Data(contentsOf: url)).flatMap { try? PropertyListDecoder().decode(Prints.self, from: $0) } ?? Prints()
    }
    func save() {
        let e = PropertyListEncoder(); e.outputFormat = .binary
        try? e.encode(self).write(to: Self.url, options: .atomic)
    }
}

enum Scenes {
    /// Distance Vision sous laquelle deux photos montrent la même scène.
    /// Mesuré : 14 paires vraies sur 16 en dessous, première fausse à 0,53.
    static let threshold: Float = 0.42
    /// Écart minimum entre la première et la dernière : sinon c'est la même sortie, pas une scène retrouvée
    static let apart: TimeInterval = 12 * 3600

    /// Groupes de photos ressemblantes prises à des moments différents, de la plus ancienne à la plus récente.
    static func groups(_ photos: [(id: String, date: Date)], prints: Prints, block: Int = 512) -> [[String]] {
        let list = photos.filter { prints.has($0.id) }.sorted { $0.date < $1.date }
        let n = list.count, len = Prints.length
        guard n > 1 else { return [] }
        let minDot = 1 - threshold * threshold / 2   // vecteurs normalisés : d² = 2 - 2·cos
        var near: [Int: [Int]] = [:]
        func load(_ s: Int) -> (m: [Float], count: Int) {
            let c = min(block, n - s)
            return ((s..<(s + c)).flatMap { prints.vector(list[$0].id) ?? [Float](repeating: 0, count: len) }, c)
        }
        for a in stride(from: 0, to: n, by: block) {
            let A = load(a)
            for b in stride(from: a, to: n, by: block) {
                if Task.isCancelled { return [] }
                let B = b == a ? A : load(b)
                var dot = [Float](repeating: 0, count: A.count * B.count)
                var t = [Float](repeating: 0, count: B.m.count)
                vDSP_mtrans(B.m, 1, &t, 1, vDSP_Length(len), vDSP_Length(B.count))
                vDSP_mmul(A.m, 1, t, 1, &dot, 1, vDSP_Length(A.count), vDSP_Length(B.count), vDSP_Length(len))
                for i in 0..<A.count {
                    for j in 0..<B.count where b + j > a + i && dot[i * B.count + j] > minDot { near[a + i, default: []].append(b + j) }
                }
            }
        }
        var used = Set<Int>(), out: [[String]] = []
        // Chaque photo se compare à la première du groupe : pas de dérive de proche en proche
        for i in 0..<n where !used.contains(i) {
            let g = [i] + (near[i] ?? []).filter { !used.contains($0) }
            guard g.count > 1, list[g.last!].date.timeIntervalSince(list[i].date) > apart else { continue }
            used.formUnion(g)
            out.append(g.map { list[$0].id })
        }
        return out
    }
}

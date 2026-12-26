import Accelerate
import CoreGraphics
import Foundation
import FoundationModels
import Photos

/// Netteté d'une photo, sur une image de 512 px de côté.
/// On refloute un peu la photo : un contour net s'écrase beaucoup (0,5), un contour déjà flou presque pas (0,9).
/// Seules les 4 zones les plus nettes comptent : un portrait à fond flou reste une photo nette.
enum Sharpness {
    static func measure(_ img: CGImage) -> (soft: Float, lum: Float) {
        let k = min(1, 512 / Double(max(img.width, img.height)))
        let W = max(16, Int(Double(img.width) * k)), H = max(16, Int(Double(img.height) * k))
        guard let px = gray(img, W, H) else { return (0, 128) }
        let lum = Float(px.reduce(0) { $0 + Int($1) }) / Float(W * H)
        let (soft, grain) = edges(px, W, H)
        // Photo de nuit pleine de grain : le grain passe pour des détails. On le fond en réduisant l'image.
        guard grain > 2, W >= 64, H >= 64, let half = gray(img, W / 2, H / 2) else { return (soft, lum) }
        return (edges(half, W / 2, H / 2).soft, lum)
    }

    private static func gray(_ img: CGImage, _ W: Int, _ H: Int) -> [UInt8]? {
        var px = [UInt8](repeating: 0, count: W * H)
        let ok = px.withUnsafeMutableBytes { buf in
            guard let c = CGContext(data: buf.baseAddress, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W,
                                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            c.interpolationQuality = .medium
            c.draw(img, in: CGRect(x: 0, y: 0, width: W, height: H))
            return true
        }
        return ok ? px : nil
    }

    private static func edges(_ px: [UInt8], _ W: Int, _ H: Int) -> (soft: Float, grain: Float) {
        let N = 8, count = W * H
        // Lu par l'adresse, sans vérifier chaque case : un tiers de temps en moins, au même résultat
        let p = UnsafeMutablePointer<Float>.allocate(capacity: count), b = UnsafeMutablePointer<Float>.allocate(capacity: count)
        defer { p.deallocate(); b.deallocate() }
        px.withUnsafeBufferPointer { vDSP_vfltu8($0.baseAddress!, 1, p, 1, vDSP_Length(count)) }
        b.update(from: p, count: count)
        let col = (0..<W).map { $0 * N / W }, hist = UnsafeMutablePointer<Int32>.allocate(capacity: N * N * 256)
        defer { hist.deallocate() }
        hist.initialize(repeating: 0, count: N * N * 256)
        for y in 1..<(H - 1) { for x in 1..<(W - 1) {
            let i = y * W + x
            let corners = p[i - W - 1] + p[i - W + 1] + p[i + W - 1] + p[i + W + 1]
            let sides = p[i - W] + p[i + W] + p[i - 1] + p[i + 1]
            b[i] = (corners + 2 * sides + 4 * p[i]) / 16
        } }
        // Grain : écart médian dans les zones les plus calmes
        var n = [Int](repeating: 0, count: N * N)
        col.withUnsafeBufferPointer { col in for y in 3..<(H - 3) { let row = y * N / H * N; for x in 3..<(W - 3) {
            let i = y * W + x
            hist[(row + col[x]) * 256 + min(255, Int(abs(p[i] - b[i]) * 8))] += 1
        } } }
        for t in 0..<(N * N) { n[t] = (0..<256).reduce(0) { $0 + Int(hist[t * 256 + $1]) } }
        var grains = [Float]()
        for t in 0..<(N * N) {
            var c = 0
            for k in 0..<256 { c += Int(hist[t * 256 + k]); if c * 2 >= n[t] { grains.append(Float(k) / 8); break } }
        }
        grains.sort()
        let grain = grains[grains.count / 5], floor = max(8, 9 * grain)
        var zones = [[(before: Float, after: Float)]](repeating: [], count: N * N)
        for y in 3..<(H - 3) { for x in 3..<(W - 3) {
            let i = y * W + x, dx = abs(p[i + 1] - p[i]), dy = abs(p[i + W] - p[i]), a = max(dx, dy)
            guard a > floor else { continue }
            zones[y * N / H * N + col[x]].append((a, dx >= dy ? abs(b[i + 1] - b[i]) : abs(b[i + W] - b[i])))
        } }
        let scores = zones.filter { $0.count >= 12 }.map { z -> Float in
            let top = z.sorted { $0.before > $1.before }.prefix(max(8, z.count / 8))
            return top.reduce(0) { $0 + $1.after } / top.reduce(0) { $0 + $1.before }
        }.sorted()
        guard !scores.isEmpty else { return (0.8, grain) }   // ciel, mur, brume ou flou total : aucun contour, on ne tranche pas, l'IA regardera
        let best = scores.prefix(4)
        return (best.reduce(0, +) / Float(best.count), grain)
    }
}

/// Deuxième avis de l'IA d'Apple installée dans l'iPhone (Apple Intelligence). La photo ne sort pas de l'appareil.
@available(iOS 27.0, macOS 27.0, *)
enum SecondLook {
    @Generable struct Verdict {
        @Guide(description: "true only if the main subject itself is out of focus or motion-blurred. A blurred background behind a sharp subject is false. Fog, night, smooth sky or water are false.")
        var blurry: Bool
    }
    /// Elle innocente une photo que la mesure accuse, ou tranche quand il n'y a aucun contour. Elle n'accuse jamais une photo mesurée nette.
    static let doubt: ClosedRange<Float> = 0.8...0.9
    static let perRun = 150
    static var available: Bool { if case .available = SystemLanguageModel.default.availability { return true }; return false }

    static func isBlurry(_ asset: PHAsset) async -> Bool? {
        let img = await Task.detached(priority: .utility) { Analyzer.shared.image(asset, side: 768) }.value
        guard let img else { return nil }
        return await isBlurry(img)
    }
    static func isBlurry(_ img: CGImage) async -> Bool? {
        try? await LanguageModelSession().respond(generating: Verdict.self, options: GenerationOptions(samplingMode: .greedy)) { "Is this photo blurry?"; Attachment(img) }.content.blurry
    }
}

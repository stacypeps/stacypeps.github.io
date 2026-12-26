import AVFoundation
import CoreGraphics
import Foundation
import Photos

/// Ce que Bazarde a vu dans une vidéo. Aucune image n'est gardée.
struct VideoLook: Codable, Equatable {
    enum Miss: String, Codable { case noire, floue, doigt, immobile }
    var miss: Miss?
    /// Passage utile, en secondes : ce qui dépasse au début ou à la fin est noir, flou ou caché par un doigt
    var from: Double?
    var to: Double?
    let version: Int
    /// Date de modification de la vidéo : retouchée, elle est relue
    let mod: Double
}

/// L'œil de Bazarde sur les vidéos : quelques images réparties sur toute la durée, jamais la vidéo entière.
enum VideoEye {
    static let version = 2

    struct Frame { let at: Double; let lum: Float; let soft: Float; let kind: PhotoAI.Kind?; let tiny: [Float]; let bright: Float; let doubt: Float
        /// Sombre et sans aucun point clair : un feu d'artifice ou un concert n'est pas une vidéo noire
        var dark: Bool { bright < 45 && (lum < 14 || (kind == .noire && lum < 30)) }
        /// L'IA décide ; la mesure peut seulement innocenter. Seule, elle se trompe : la compression vidéo dessine de faux contours.
        var blurry: Bool { !dark && kind == .floue && soft >= 0.65 }
        var hidden: Bool { !dark && kind == .doigt }
        var bad: Bool { dark || blurry || hidden }
        /// Vraiment propre : ni ratée, ni douteuse
        var clean: Bool { !bad && doubt < 0.4 }
    }

    /// Vidéo déjà sur l'iPhone, même en version légère. Rien n'est téléchargé d'iCloud. À appeler hors du fil principal.
    static func local(_ asset: PHAsset) -> AVAsset? {
        for mode in [PHVideoRequestOptionsDeliveryMode.fastFormat, .highQualityFormat] {
            let o = PHVideoRequestOptions(), box = Found<AVAsset>(), done = DispatchSemaphore(value: 0)
            o.isNetworkAccessAllowed = false; o.deliveryMode = mode; o.version = .current
            PHImageManager.default().requestAVAsset(forVideo: asset, options: o) { a, _, _ in if let a { box.set(0, a) }; done.signal() }
            _ = done.wait(timeout: .now() + 20)
            if let a = box.all[0] { return a }
        }
        return nil
    }

    static func look(_ asset: AVAsset, duration: Double, mod: Double, full: Bool = false) -> VideoLook? {
        let f = frames(asset, duration: duration, full: full)
        guard f.count >= 3 else { return nil }
        var l = judge(f, duration: duration)
        if l.miss == nil, let cut = usable(f, duration: duration) { l.from = cut.lowerBound; l.to = cut.upperBound }
        return VideoLook(miss: l.miss, from: l.from, to: l.to, version: version, mod: mod)
    }

    /// Une image toutes les secondes au plus, 24 en tout
    static func frames(_ asset: AVAsset, duration: Double, full: Bool = false) -> [Frame] {
        guard duration > 0.2 else { return [] }
        let gen = AVAssetImageGenerator(asset: asset), n = min(24, max(4, Int(duration.rounded()) + 1))
        gen.appliesPreferredTrackTransform = true
        gen.maximumSize = CGSize(width: 512, height: 512)
        // Tomber sur une image toute proche déjà décodable est bien plus rapide que viser juste
        let slack = CMTime(seconds: min(0.5, duration / Double(n) / 2), preferredTimescale: 600)
        gen.requestedTimeToleranceBefore = slack; gen.requestedTimeToleranceAfter = slack
        func frame(_ i: Int) -> Frame? {
            autoreleasepool {
                let t = 0.05 + (duration - 0.15) * Double(i) / Double(n - 1)
                var real = CMTime.zero
                guard let img = try? gen.copyCGImage(at: CMTime(seconds: t, preferredTimescale: 600), actualTime: &real), let tiny = gray(img, 16), let fine = gray(img, 64) else { return nil }
                let m = Sharpness.measure(img), ai = PhotoAI.look(img)
                return Frame(at: real.seconds, lum: m.lum, soft: m.soft, kind: ai.kind, tiny: tiny, bright: fine.max() ?? 255, doubt: ai.doubt)
            }
        }
        // Le début, la fin et le milieu d'abord. Dès que ces images prouvent que la vidéo est bonne, les autres ne changeraient rien au verdict.
        let order = [0, n - 1, n / 2] + (1..<(n - 1)).filter { $0 != n / 2 }.sorted { ($0 % 4, $0) < ($1 % 4, $1) }
        var seen: [Int: Frame] = [:]
        for i in order {
            seen[i] = frame(i)
            if !full, isFine(seen, of: n, duration: duration) { break }
        }
        let out = seen.sorted { $0.key < $1.key }.map(\.value)
        return out
    }

    /// Rien à dire de cette vidéo, quoi que montrent les images pas encore lues : les deux bouts sont bons (rien à couper),
    /// plus d'une image sur cinq est bonne (ni noire, ni floue, ni cachée), et quelque chose bouge.
    static func isFine(_ seen: [Int: Frame], of n: Int, duration: Double) -> Bool {
        guard seen.count >= 3, let a = seen[0], let z = seen[n - 1], !a.bad, !z.bad, Double(seen.values.filter { !$0.bad }.count) > Double(n) * 0.2 else { return false }
        // `isStill` compare tout à la première image : une seule qui en diffère suffit
        return duration < 4 || seen.values.contains { f in zip(a.tiny, f.tiny).contains { abs($0 - $1) >= stillness } }
    }

    static func judge(_ f: [Frame], duration: Double) -> VideoLook {
        func share(_ test: (Frame) -> Bool) -> Double { Double(f.filter(test).count) / Double(f.count) }
        var miss: VideoLook.Miss?
        if share(\.dark) >= 0.95 { miss = .noire }
        else if share(\.hidden) >= 0.8 { miss = .doigt }
        else if share(\.blurry) >= 0.8 { miss = .floue }
        else if duration >= 4, isStill(f) { miss = .immobile }
        return VideoLook(miss: miss, version: version, mod: 0)
    }

    /// Téléphone posé, rien ne se passe. À la main, l'image bouge toujours un peu.
    static func isStill(_ f: [Frame]) -> Bool { move(f) < stillness }
    static let stillness: Float = 5
    /// La zone qui change le plus entre deux images, sur 255. Une seule zone suffit : un enfant qui passe au fond compte.
    static func move(_ f: [Frame]) -> Float {
        var most: Float = 0
        for a in [f[0], f[f.count / 2]] { for b in f { for i in a.tiny.indices { most = max(most, abs(a.tiny[i] - b.tiny[i])) } } }
        return most
    }

    /// Bouts inutiles à couper, avec une demi-seconde de marge. Rien pour moins de deux secondes gagnées.
    static func usable(_ f: [Frame], duration: Double) -> ClosedRange<Double>? {
        guard duration >= 6, let first = f.firstIndex(where: { !$0.bad }), let last = f.lastIndex(where: { !$0.bad }), first < last else { return nil }
        // Le passage gardé doit être franchement bon : si l'IA hésite aussi dedans, c'est toute la vidéo qui est douteuse
        let kept = f[first...last]
        guard f[first].clean, f[last].clean, Double(kept.filter(\.clean).count) >= Double(kept.count) * 0.8 else { return nil }
        // On ne coupe qu'à partir d'une image vraiment mauvaise, jamais au milieu de deux bonnes
        var a = first == 0 ? 0 : max(0, f[first - 1].at - 0.5), b = last == f.count - 1 ? duration : min(duration, f[last + 1].at + 0.5)
        if a < 2 { a = 0 }
        if duration - b < 2 { b = duration }
        return (a > 0 || b < duration) && b - a >= 2 ? a...b : nil
    }

    /// Image réduite à n × n gris : le grain disparaît, les mouvements et les lumières restent
    static func gray(_ img: CGImage, _ n: Int) -> [Float]? {
        var px = [UInt8](repeating: 0, count: n * n)
        let ok = px.withUnsafeMutableBytes { buf in
            guard let c = CGContext(data: buf.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            c.interpolationQuality = .high
            c.draw(img, in: CGRect(x: 0, y: 0, width: n, height: n))
            return true
        }
        return ok ? px.map(Float.init) : nil
    }
}

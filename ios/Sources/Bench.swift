#if DEBUG
import Photos
import AVFoundation

// MARK: - Mesures sur un vrai iPhone (jamais dans la version donnée)
// N'enregistre rien dans Photos, n'écrit que des chiffres. TRI_BENCH choisit la mesure.

@MainActor
enum Bench {
    nonisolated static let mode = ProcessInfo.processInfo.environment["TRI_BENCH"]
    nonisolated static func say(_ s: String) { print("BENCH \(s)"); fflush(stdout) }
    nonisolated private static func since(_ t: Date) -> String { String(format: "%.2f s", Date().timeIntervalSince(t)) }

    static func run(_ lib: Library) async {
        switch mode {
        case "vitesse": await speed()
        case "qualite": await quality()
        case "galerie": await gallery(lib)
        #if targetEnvironment(simulator)
        case "notes": await notes(lib)
        #endif
        default: return
        }
        say("FIN")
    }

    nonisolated static func local(_ a: PHAsset) async -> AVAsset? {
        let o = PHVideoRequestOptions(); o.isNetworkAccessAllowed = false; o.deliveryMode = .highQualityFormat; o.version = .current
        return await withCheckedContinuation { c in PHImageManager.default().requestAVAsset(forVideo: a, options: o) { v, _, _ in c.resume(returning: v) } }
    }

    /// Dix secondes de deux vidéos déjà sur l'iPhone, dans les trois qualités
    static func speed() async {
        Compressor.work.begin()
        var list: [PHAsset] = [], seen = Set<Int>(), chosen: [(PHAsset, AVAsset)] = []
        PHAsset.fetchAssets(with: .video, options: nil).enumerateObjects { a, _, _ in if a.duration >= 6 { list.append(a) } }
        for a in list.sorted(by: { $0.pixelWidth * $0.pixelHeight > $1.pixelWidth * $1.pixelHeight }) where !seen.contains(max(a.pixelWidth, a.pixelHeight)) {
            if let v = await local(a) { chosen.append((a, v)); seen.insert(max(a.pixelWidth, a.pixelHeight)) }
            if chosen.count == 2 { break }
        }
        for (a, v) in chosen {
            let fps = (try? await v.loadTracks(withMediaType: .video).first?.load(.nominalFrameRate)) ?? 0
            let len = min(10, a.duration), bytes = Double(PHAssetResource.assetResources(for: a).first { $0.type == .video }?.bytes ?? 0)
            say("video \(a.pixelWidth)x\(a.pixelHeight) \(Int(fps)) i/s, \(Int(bytes * 8 / a.duration / 1e6)) Mbit/s")
            for q in CompressQuality.allCases {
                let t = Date()
                do {
                    let u = try await Compressor.encode(v, rate: bytes * 8 / a.duration, quality: q, range: CMTimeRange(start: .zero, duration: CMTime(seconds: len, preferredTimescale: 600)), canceller: nil) { _ in }
                    let s = Date().timeIntervalSince(t)
                    say(String(format: "  %@ x%.2f, %.1f Mbit/s, chaleur %d", q.title, len / s, Double(Compressor.fileSize(u)) * 8 / len / 1e6, ProcessInfo.processInfo.thermalState.rawValue))
                    try? FileManager.default.removeItem(at: u)
                } catch { say("  \(q.title) ERREUR \(error)") }
            }
        }
    }

    /// Encode la vidéo de test posée dans le dossier de l'app (Documents/src.mov)
    static func quality() async {
        Compressor.work.begin()
        let d = URL.documentsDirectory, t = Date()
        do {
            let u = try await Compressor.encode(AVURLAsset(url: d.appending(path: "src.mov")), rate: 60_000_000, quality: .fullHD, range: nil, canceller: nil) { _ in }
            let o = d.appending(path: "out.mov"); try? FileManager.default.removeItem(at: o); try FileManager.default.moveItem(at: u, to: o)
            say("test \(since(t))")
        } catch { say("ERREUR \(error)") }
    }

    #if targetEnvironment(simulator)
    /// Une copie garde-t-elle étoiles, légende et mots-clés ? (crée une copie : simulateur seulement)
    static func notes(_ lib: Library) async {
        while lib.items.isEmpty || lib.scanning { try? await Task.sleep(for: .milliseconds(100)) }
        guard let it = lib.items.first(where: { $0.isVideo && $0.duration < 3 }), #available(iOS 27, *) else { say("pas de video"); return }
        do {
            try await PHPhotoLibrary.shared().performChanges { let r = PHAssetChangeRequest(for: it.asset); r.rating = .five; r.caption = "Légende d'essai"; r.addKeyword("plage"); r.addKeyword("été") }
            let a = PHAsset.fetchAssets(withLocalIdentifiers: [it.id], options: nil).firstObject!
            let v = try await Compressor.load(it), id = try await Compressor.saveCopy(of: a, file: (v as! AVURLAsset).url, as: .video)
            let b = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject!
            say("original \(Notes(a)) protegee \(a.isCherished)"); say("copie \(Notes(b)), pareil \(Notes(a) == Notes(b))")
        } catch { say("ERREUR \(error)") }
    }
    #endif

    /// Ouverture de la galerie, puis vitesse de l'analyse
    static func gallery(_ lib: Library) async {
        let t = Date()
        while lib.items.isEmpty || lib.scanning { if Date().timeIntervalSince(t) > 40 { break }; try? await Task.sleep(for: .milliseconds(50)) }
        say("ouverture \(since(t)), \(lib.items.count) elements")
        // Plus gros gel de l'écran pendant 15 s
        var worst = 0.0; let p0 = lib.analysisProgress, end = Date().addingTimeInterval(15)
        while Date() < end { let a = Date(); try? await Task.sleep(for: .milliseconds(10)); worst = max(worst, Date().timeIntervalSince(a) - 0.01) }
        say(String(format: "pire gel %.0f ms, analyse %.3f -> %.3f en 15 s", worst * 1000, p0 ?? 1, lib.analysisProgress ?? 1))
    }
}
#endif

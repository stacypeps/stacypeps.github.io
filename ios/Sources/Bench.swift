#if DEBUG
import Photos
import AVFoundation
import Vision
import UIKit

// MARK: - Mesures sur un vrai iPhone (jamais dans la version donnée)
// N'enregistre rien dans Photos, n'écrit que des chiffres. TRI_BENCH choisit la mesure.

@MainActor
enum Bench {
    nonisolated static let mode = ProcessInfo.processInfo.environment["TRI_BENCH"]
    /// Modes où aucun choix de tri n'est enregistré : « vrai » mesure, « gestes » laisse les tests glisser
    nonisolated static let frozen = mode == "vrai" || mode == "gestes"
    nonisolated static func say(_ s: String) { print("BENCH \(s)"); fflush(stdout) }
    nonisolated private static func since(_ t: Date) -> String { String(format: "%.2f s", Date().timeIntervalSince(t)) }

    static func run(_ lib: Library) async {
        switch mode {
        case "vitesse": await speed()
        case "qualite": await quality()
        case "galerie": await gallery(lib)
        case "choix":
            while lib.partial || lib.scanning || lib.workProgress != nil { try? await Task.sleep(for: .milliseconds(200)) }
            (Ask.check() + lib.checkChoice()).forEach { say($0) }
        case "analyse": await sources(lib)
        case "captures": await shots(lib)
        case "sens": await senses(lib); say("fini")
        case "relecture": await reread(lib)
        case "gros": await big(lib)
        case "copie": await copy(lib)
        case "efface": try? FileManager.default.removeItem(at: copies); say("efface")
        case "icloud": await cloud(lib)
        case "vrai": await real(lib)
        #if targetEnvironment(simulator)
        case "sujets": subjects()
        case "notes": await notes(lib)
        case "tri": await sorting(lib)
        #endif
        default: return
        }
        say("FIN")
    }

    /// Baz répond-il comme pendant son entraînement ? (Documents/vecteurs.bin et attendu.json, écrits par ia/entrainement/sujets/parite.py)
    static func subjects() {
        let d = URL.documentsDirectory, v = Vocabulary.shared, len = Vocabulary.length
        guard let raw = try? Data(contentsOf: d.appending(path: "vecteurs.bin")), let j = try? Data(contentsOf: d.appending(path: "attendu.json")), let want = try? JSONDecoder().decode([[String]].self, from: j) else { return say("fichiers absents") }
        let all = raw.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        for packed in [false, true] {
            var same = 0, first = 0
            for s in stride(from: 0, to: want.count, by: 500) {
                let n = min(500, want.count - s)
                let part = (0..<n).flatMap { i -> [Float] in
                    let f = Array(all[((s + i) * len)..<((s + i + 1) * len)])
                    guard packed, let top = f.map(abs).max() else { return f }
                    return Senses.floats(Data(f.map { UInt8(bitPattern: Int8(($0 / top * 127).rounded())) } + [0]))
                }
                for (i, r) in v.notes(part).enumerated() {
                    let got = v.label(r).subjects.map { v.photos[$0].name }
                    if got == want[s + i] { same += 1 }
                    if got.first == want[s + i].first { first += 1 }
                }
            }
            say("\(packed ? "comme dans l'app" : "sans arrondi") : \(same) réponses identiques et \(first) premiers mots identiques sur \(want.count)")
        }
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

    /// Posé par l'écran de tri pour que la mesure passe par le vrai chemin
    static var drive: ((Decision) -> Void)?

    final class Frames: NSObject {
        private var link: CADisplayLink?, last = 0.0, gaps: [Double] = []
        /// Geste en cours, et où sont les gels
        var at = -1, where_: [String] = []
        func start() { link = CADisplayLink(target: self, selector: #selector(tick)); link?.preferredFrameRateRange = .init(minimum: 80, maximum: 120, preferred: 120); link?.add(to: .main, forMode: .common) }
        func stop() { link?.invalidate() }
        @objc private func tick() { let n = CACurrentMediaTime(); if last > 0 { let g = (n - last) * 1000; gaps.append(g); if g > 40 { where_.append("\(at):\(Int(g))") } }; last = n }
        func report() -> String {
            defer { gaps = []; where_ = [] }
            return String(format: "pire gel %.0f ms, médiane %.1f ms, %d images de plus de 12 ms, %d images de plus de 25 ms, %d de plus de 50 ms, sur %d, geste:ms " + where_.joined(separator: " "), gaps.max() ?? 0, gaps.sorted().dropFirst(gaps.count / 2).first ?? 0, gaps.filter { $0 > 12 }.count, gaps.filter { $0 > 25 }.count, gaps.filter { $0 > 50 }.count, gaps.count)
        }
    }

    static var top: (() -> MediaItem?)?
    /// Photos arrivées en pleine qualité à l'écran
    static var sharp = Set<String>()

    /// Vraie galerie, 40 choix au rythme d'une personne pressée. Rien n'est écrit : `saveState` ne fait rien dans ce mode, jamais de favori.
    static func real(_ lib: Library) async {
        let tempo = Int(ProcessInfo.processInfo.environment["TRI_TEMPO"] ?? "") ?? 700
        let t0 = Date(), keys = ["swipeHintSeen", "pileDay", "pileCount"], before = keys.map { UserDefaults.standard.object(forKey: $0) }
        UserDefaults.standard.set(3, forKey: "swipeHintSeen")
        while top?() == nil, Date().timeIntervalSince(t0) < 20 { try? await Task.sleep(for: .milliseconds(5)) }
        say("premiere carte \(since(t0))")
        while let i = top?(), !i.isVideo, !sharp.contains(i.id), Date().timeIntervalSince(t0) < 20 { try? await Task.sleep(for: .milliseconds(5)) }
        say("premiere photo nette \(since(t0))")
        while lib.partial, Date().timeIntervalSince(t0) < 20 { try? await Task.sleep(for: .milliseconds(20)) }
        say("galerie complete \(since(t0)), \(lib.items.count) elements")
        let meter = Frames(); meter.start()
        try? await Task.sleep(for: .seconds(2)); say("repos : \(meter.report())")
        for (name, pause) in [("un choix toutes les \(tempo) ms", tempo)] {
            var calls: [Double] = [], waits: [Double] = [], n = 0, clear = 0
            for i in 0..<18 {
                guard top?() != nil else { break }
                let t = Date(); meter.at = i; drive?(i % 3 == 0 ? .delete : .keep); calls.append(Date().timeIntervalSince(t) * 1000)
                let next = top?(), end = t.addingTimeInterval(Double(pause) / 1000)
                if let next, !next.isVideo {
                    n += 1
                    if sharp.contains(next.id) { clear += 1 } else {
                        while !sharp.contains(next.id), Date() < end { try? await Task.sleep(for: .milliseconds(4)) }
                        waits.append(Date().timeIntervalSince(t) * 1000)
                    }
                }
                try? await Task.sleep(for: .seconds(max(0, end.timeIntervalSinceNow)))
            }
            say("\(name) : \(meter.report())")
            say(String(format: "  appel pire %.1f ms, déjà nettes %d sur %d, attentes %@", calls.max() ?? 0, clear, n, "\(waits.map { Int($0) })"))
        }
        meter.stop()
        for (k, v) in zip(keys, before) { if let v { UserDefaults.standard.set(v, forKey: k) } else { UserDefaults.standard.removeObject(forKey: k) } }
        UserDefaults.standard.synchronize(); say("FIN"); exit(0)   // les choix de la mesure disparaissent avec l'app
    }

    #if targetEnvironment(simulator)
    /// 16 000 fausses photos dont 8 000 déjà triées, puis 40 gestes : combien de temps l'écran se fige-t-il ?
    /// Efface les choix de tri : simulateur seulement.
    static func sorting(_ lib: Library) async {
        while lib.partial || lib.scanning { try? await Task.sleep(for: .milliseconds(100)) }
        let real = lib.items.filter { !$0.isProtected && !$0.isVideo }
        guard !real.isEmpty else { say("pas de photo"); return }
        lib.items = (0..<16_000).map { i in let r = real[i % real.count]; return MediaItem(id: "faux-\(i)", asset: r.asset, size: r.size, filename: r.filename, motion: 0) }
        lib.decisions = Dictionary(uniqueKeysWithValues: (8_000..<16_000).map { ("faux-\($0)", $0 % 3 == 0 ? .delete : .keep) })
        try? await Task.sleep(for: .seconds(4))
        let meter = Frames(); meter.start()
        try? await Task.sleep(for: .seconds(3))
        say("repos : \(meter.report())")
        var calls: [Double] = []
        for i in 0..<40 {
            let t = Date(); meter.at = i; drive?(i % 3 == 0 ? .delete : .keep); calls.append(Date().timeIntervalSince(t) * 1000)
            try? await Task.sleep(for: .milliseconds(i % 5 == 4 ? 1200 : 300))   // une pause de temps en temps laisse partir la sauvegarde
        }
        calls.sort()
        say("40 gestes : \(meter.report())"); say(String(format: "appel median %.1f ms, pire %.1f ms", calls[20], calls[39]))
        meter.stop(); lib.decisions = [:]; lib.saveState()
    }
    /// Une copie garde-t-elle étoiles, légende et mots-clés ? (crée une copie : simulateur seulement)
    static func notes(_ lib: Library) async {
        while lib.partial || lib.scanning { try? await Task.sleep(for: .milliseconds(100)) }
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

    /// Quelles images l'iPhone peut-il donner sans rien télécharger, à quelle vitesse, et sont-elles fidèles ?
    static func sources(_ lib: Library) async {
        while lib.partial || lib.scanning { try? await Task.sleep(for: .milliseconds(50)) }
        let photos = lib.items.filter { !$0.isVideo && !$0.isScreenshot }.sorted { $0.date < $1.date }, done = lib.analysisCache
        say("photos \(photos.count), analysees \(photos.filter { done[$0.id] != nil }.count), captures \(lib.items.filter(\.isScreenshot).count), captures lues \(lib.shots.count)")
        say("floues \(lib.blurry.count), similaires \(lib.similarGroups.count) groupes, rafales \(lib.burstGroups.count), scenes \(lib.sceneGroups.count), doublons \(lib.duplicateExtras.count)")
        let step = max(1, photos.count / 150), sample = stride(from: 0, to: photos.count, by: step).map { photos[$0].asset }
        await Task.detached {
            Compressor.work.begin()
            func get(_ a: PHAsset, _ mode: PHImageRequestOptionsDeliveryMode, _ side: CGFloat) -> CGImage? {
                let o = PHImageRequestOptions(); o.isSynchronous = true; o.deliveryMode = mode; o.resizeMode = .fast; o.isNetworkAccessAllowed = false
                var g: CGImage?
                PHImageManager.default().requestImage(for: a, targetSize: CGSize(width: side, height: side), contentMode: .aspectFit, options: o) { i, _ in g = i?.cgImage }
                return g
            }
            for (n, m, side) in [("precis 320", PHImageRequestOptionsDeliveryMode.highQualityFormat, 320.0), ("rapide 320", .fastFormat, 320), ("rapide 200", .fastFormat, 200)] {
                let t = Date(); var ok = 0, sizes: [Int: Int] = [:]
                for a in sample { autoreleasepool { if let g = get(a, m, side) { ok += 1; sizes[max(g.width, g.height), default: 0] += 1 } } }
                say(String(format: "%@ : %d sur %d, %.1f ms chacune, cotes %@", n, ok, sample.count, Date().timeIntervalSince(t) * 1000 / Double(sample.count), "\(sizes.sorted { $0.value > $1.value }.prefix(4).map { "\($0.key)px:\($0.value)" })"))
            }
            // Même photo, image précise contre petite image : l'écart doit rester loin des seuils (0,32 et 0,42)
            func features(_ g: CGImage) -> VNFeaturePrintObservation? { let r = VNGenerateImageFeaturePrintRequest(); try? VNImageRequestHandler(cgImage: g, options: [:]).perform([r]); return r.results?.first }
            var gaps: [Float] = [], blur: [String] = [], t = Date(), n = 0
            for a in sample { autoreleasepool {
                guard let x = get(a, .highQualityFormat, 320), let y = get(a, .fastFormat, 320), let p = features(x), let q = features(y) else { return }
                var d: Float = 0; try? p.computeDistance(&d, to: q); gaps.append(d); n += 1
                if blur.count < 14 { blur.append("\(Int(Sharpness.measure(x).soft * 100))/\(Int(Sharpness.measure(y).soft * 100))(\(max(y.width, y.height)))") }
            } }
            gaps.sort()
            if !gaps.isEmpty { say("ecart d'empreinte median \(gaps[gaps.count / 2]), 90% \(gaps[gaps.count * 9 / 10]), max \(gaps.last!), \(gaps.count) photos, nettete \(blur)") }
            t = Date(); n = 0
            let an = Analyzer()
            for a in sample { autoreleasepool { if an.analyze(a) != nil { n += 1 } } }
            say(String(format: "analyse complete : %d sur %d, %.0f ms chacune", n, sample.count, Date().timeIntervalSince(t) * 1000 / Double(sample.count)))
            let images = sample.prefix(100).compactMap { get($0, .highQualityFormat, 320) }; t = Date()
            for g in images { autoreleasepool { _ = Family.of(g) } }
            t = Date(); for g in images { autoreleasepool { _ = Sharpness.measure(g) } }
            say(String(format: "nettete seule : %.1f ms", Date().timeIntervalSince(t) * 1000 / Double(max(images.count, 1))))
            t = Date(); for g in images { autoreleasepool { _ = PhotoAI.look(g) } }
            say(String(format: "petite IA seule : %.1f ms", Date().timeIntervalSince(t) * 1000 / Double(max(images.count, 1))))
            t = Date()
            Compressor.work.end()   // l'analyse normale reprend
            say(String(format: "cerveau seul : %.1f ms par photo", Date().timeIntervalSince(t) * 1000 / Double(max(images.count, 1))))
        }.value
        // Seulement des nombres, jamais une photo
        func topics() { say("analysees \(photos.filter { lib.analysisCache[$0.id]?.seen == Analyzer.version }.count) sur \(photos.count), sujets : \(lib.home.topics.map { "\($0.topic.title) \($0.count)" }.joined(separator: ", "))") }
        topics()
        for _ in 0..<14 where lib.workProgress != nil { try? await Task.sleep(for: .seconds(5)); say("avance \(Int((lib.workProgress ?? 1) * 100)) %, \(lib.stages.map { "\($0.key) \($0.value.done)/\($0.value.total)" }.sorted().joined(separator: " "))") }
        try? await Task.sleep(for: .seconds(1)); topics()
        say("conseils : \(lib.home.advice.map { "\($0.title) \($0.items.count), \(Fmt.size($0.gain))" }.joined(separator: " | "))")
    }

    /// Simulateur : chaque élément compte pour `TRI_GROS`, pour avoir la taille d'une vraie galerie
    #if targetEnvironment(simulator)
    nonisolated static let times = ProcessInfo.processInfo.environment["TRI_GROS"].flatMap { Int($0) } ?? 1
    #else
    nonisolated static let times = 1
    #endif
    /// Temps passés sur le fil de l'écran par les gros calculs, en ms
    static var costs: [String: [Double]] = [:]
    static func cost(_ name: String, _ t: Date) { if mode != nil { costs[name, default: []].append(Date().timeIntervalSince(t) * 1000) } }
    /// Les gels de l'écran pendant que Baz travaille sur une grosse galerie
    static func big(_ lib: Library) async {
        let meter = Frames(), t = Date(), env = ProcessInfo.processInfo.environment; meter.start()
        while lib.partial || lib.scanning { try? await Task.sleep(for: .milliseconds(20)) }
        say("ouverture \(since(t)), \(lib.items.count) elements : \(meter.report())")
        if env["TRI_TOURS"] == "2" {   // trier pendant que Baz lit
            try? await Task.sleep(for: .seconds(2)); _ = meter.report()
            var calls: [Double] = []
            for i in 0..<30 {
                let t = Date(); meter.at = i; drive?(i % 3 == 0 ? .delete : .keep); calls.append(Date().timeIntervalSince(t) * 1000)
                try? await Task.sleep(for: .milliseconds(500))
            }
            say("trier pendant l'analyse : \(meter.report())"); say(String(format: "appel median %.1f ms, pire %.1f ms", calls.sorted()[15], calls.max()!)); return
        }
        if env["TRI_TOURS"] == "3" {   // faire défiler une grille de plusieurs milliers de photos
            try? await Task.sleep(for: .seconds(4))
            func find(_ v: UIView) -> [UIScrollView] { (v as? UIScrollView).map { [$0] } ?? [] + v.subviews.flatMap(find) }
            let win = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
            var top = win?.rootViewController; while let p = top?.presentedViewController { top = p }
            guard let sc = top.map({ find($0.view) })?.max(by: { $0.contentSize.height < $1.contentSize.height }) else { say("rien a defiler"); return }
            _ = meter.report()
            let end = Date().addingTimeInterval(10)
            while Date() < end { sc.contentOffset.y += 45; try? await Task.sleep(for: .milliseconds(8)) }
            say("defiler \(Int(sc.contentOffset.y)) points : \(meter.report())")
            for (k, v) in costs where k == "vignette" { say("\(k) : \(v.count) fois, pire \(Int(v.max()!)) ms, total \(Int(v.reduce(0, +))) ms") }
            return
        }
        if env["TRI_TOURS"] == "1" { try? await Task.sleep(for: .seconds(5)); say("ecran \(env["TRI_SCREEN"] ?? "") : \(meter.report())"); return }
        for i in 1...4 {
            try? await Task.sleep(for: .seconds(8))
            say("\(i * 8) s, \(lib.stages.map { "\($0.key) \(Int($0.value.done))/\(Int($0.value.total))" }.sorted().joined(separator: ", ")) : \(meter.report())")
        }
        meter.stop()
        for (k, v) in costs.sorted(by: { $0.key < $1.key }) { say("\(k) : \(v.count) fois, pire \(Int(v.max()!)) ms, total \(Int(v.reduce(0, +))) ms") }
    }

    /// Tout relire et chronométrer chaque partie. Seulement des nombres.
    static func reread(_ lib: Library) async {
        while lib.partial || lib.scanning || lib.workProgress != nil { try? await Task.sleep(for: .milliseconds(200)) }
        UIApplication.shared.isIdleTimerDisabled = true
        let videos = lib.items.filter { $0.isVideo && !$0.isScreenRecording && $0.duration > 0 }.prefix(30)
        say("galerie : photos \(lib.items.filter { !$0.isVideo && !$0.isScreenshot }.count), captures \(lib.items.filter { !$0.isVideo && $0.isScreenshot }.count), videos \(lib.items.filter(\.isVideo).count), chaleur \(ProcessInfo.processInfo.thermalState.rawValue), economie \(ProcessInfo.processInfo.isLowPowerModeEnabled)")
        await Task.detached(priority: .userInitiated) {
            var gap = 0, a = 0.0, b = 0.0
            for it in videos { autoreleasepool {
                guard let v = VideoEye.local(it.asset) else { return }
                var t = Date(); let x = VideoEye.look(v, duration: it.duration, mod: 0, full: true); a += Date().timeIntervalSince(t)
                t = Date(); let y = VideoEye.look(v, duration: it.duration, mod: 0); b += Date().timeIntervalSince(t)
                if x?.miss != y?.miss || x?.from != y?.from || x?.to != y?.to { gap += 1 }
            } }
            say(String(format: "videos : tout lire %.1f s, s'arreter des que c'est sur %.1f s, verdicts differents %d sur %d", a, b, gap, videos.count))
        }.value
        lib.analyseAgain()
        let t = Date(); var alive: [String: Double] = [:], quiet = 0, near = 0, told = 0.0
        while quiet < 20, Date().timeIntervalSince(t) < 1500 {
            if Date().timeIntervalSince(t) > told { say(String(format: "%.0f s : ", told) + lib.stages.map { "\($0.key) \(Int($0.value.done))/\(Int($0.value.total))" }.sorted().joined(separator: ", ") + ", chaleur \(ProcessInfo.processInfo.thermalState.rawValue)"); told += 10 }
            for (s, v) in lib.stages { alive["\(s)"] = Date().timeIntervalSince(t); if s == .compare { near = max(near, v.total) } }
            quiet = lib.workProgress == nil ? quiet + 1 : 0
            try? await Task.sleep(for: .milliseconds(50))
        }
        say(String(format: "relecture : %.1f s, ", Date().timeIntervalSince(t) - 1) + alive.map { "\($0.key) \(Fmt.count(Int($0.value * 10)))" }.sorted().joined(separator: ", ") + " (dixiemes), a comparer \(near)")
        for wait in [0, 9] { try? await Task.sleep(for: .seconds(wait))
        say("conseils : \(lib.home.advice.map { "\($0.title) \($0.items.count) \($0.gain)" }.joined(separator: " | ")), scenes \(lib.sceneGroups.count)")
        say("resultat : similaires \(lib.similarGroups.map(\.count).sorted()), ratees \(lib.blurry.count), videos ratees \(lib.looks.values.filter { $0.miss != nil }.count), a couper \(lib.looks.values.filter { $0.from != nil }.count), sujets \(lib.home.topics.map { "\($0.topic.title) \($0.count)" }), gain \(lib.home.potential)") }
    }

    /// Le temps de recherche avec une galerie de 14 000 images inventées
    static func senses(_ lib: Library) async {
        while lib.partial || lib.scanning || lib.workProgress != nil { try? await Task.sleep(for: .milliseconds(200)) }
        await Task.detached(priority: .userInitiated) {
            Senses.shared.load()
            let v = (0..<200).map { _ in (0..<Vocabulary.length).map { _ in Float.random(in: -1...1) } }
            for i in 0..<14_000 { Senses.shared.set("essai\(i)", v[i % 200], guarded: false) }
            var t = Date(); _ = Senses.shared.search(Vocabulary.shared.understand("chien").words); say("chercher un mot : \(Int(Date().timeIntervalSince(t) * 1000)) ms")
            t = Date(); _ = Senses.shared.alike("essai1"); say("meme genre : \(Int(Date().timeIntervalSince(t) * 1000)) ms")
            let g = (0..<8000).map { "essai\($0)" }, few = v.count
            t = Date(); let k = Senses.shared.kindred(g); say("ranger 8000 photos : \(Int(Date().timeIntervalSince(t) * 1000)) ms, \(k.piles.count) piles pour \(few) modeles, \(k.names.count) nommees")
            for i in 0..<1500 { Taste.shared.learn("essai\(i)", i % 200 < 60) }
            t = Date(); let q = Taste.shared.guess((1500..<14_000).map { "essai\($0)" }); say("deviner 12500 images avec 1500 choix : \(Int(Date().timeIntervalSince(t) * 1000)) ms, \(q.likely.count) a jeter, juste \(q.right)/\(q.said)"); Taste.shared.forget()
            t = Date(); _ = Senses.shared.relabel(); say("retrouver les sujets de tout : \(Int(Date().timeIntervalSince(t) * 1000)) ms")
            for q in ["chiens", "Église", "tour eiffel", "chien plage", "mcdo", "zzzz", "photo de chat"] { let u = Vocabulary.shared.understand(q); say("\(q) -> \(u.words.map { Vocabulary.shared.words[$0].names[0] }), aussi \(u.others.prefix(4).map { Vocabulary.shared.words[$0].names[0] })") }
        }.value
    }

    private nonisolated static var copies: URL { FileManager.default.temporaryDirectory.appendingPathComponent("copie") }
    /// À la demande du propriétaire de l'iPhone : images réduites, récupérées par câble sur son Mac pour entraîner l'IA. Rien ne passe par internet.
    static func copy(_ lib: Library) async {
        while lib.partial || lib.scanning { try? await Task.sleep(for: .milliseconds(50)) }
        Compressor.work.begin(); UIApplication.shared.isIdleTimerDisabled = true
        let items = lib.items.filter { !$0.isVideo }, dir = copies
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let rows = items.enumerated().map { n, it -> [String: Any] in
            ["n": n, "shot": it.isScreenshot, "fav": it.asset.isFavorite, "w": it.asset.pixelWidth, "h": it.asset.pixelHeight, "year": Calendar.current.component(.year, from: it.date), "size": it.size,
             "family": lib.analysisCache[it.id]?.family?.rawValue ?? "", "kind": lib.shots[it.id].map { "\($0.kind)" } ?? ""]
        }
        try? JSONSerialization.data(withJSONObject: rows).write(to: dir.appendingPathComponent("liste.json"))
        await Task.detached(priority: .userInitiated) {
            for start in stride(from: 0, to: items.count, by: 1000) {
                let end = min(start + 1000, items.count)
                await Lanes.run(end - start, width: 4) { i in
                    let u = dir.appendingPathComponent("\(start + i).jpg")
                    if FileManager.default.fileExists(atPath: u.path) { return }
                    if let g = Analyzer.shared.image(items[start + i].asset, side: 448) { try? UIImage(cgImage: g).jpegData(compressionQuality: 0.7)?.write(to: u) }
                }
                say("copie \(end) sur \(items.count)")
            }
        }.value
    }

    /// Vitesse de lecture des captures, et part rangée pareil avec une image plus petite
    static func shots(_ lib: Library) async {
        while lib.partial || lib.scanning { try? await Task.sleep(for: .milliseconds(50)) }
        Compressor.work.begin(); try? await Task.sleep(for: .seconds(3))
        let all = lib.items.filter(\.isScreenshot), list = stride(from: 0, to: all.count, by: max(1, all.count / 48)).map { all[$0].asset }.prefix(48)
        let photos = lib.items.filter { !$0.isVideo && !$0.isScreenshot }, some = stride(from: 0, to: photos.count, by: max(1, photos.count / 96)).map { photos[$0].asset }.prefix(96)
        await Task.detached(priority: .userInitiated) {
            for a in list { _ = ShotSorter.picture(a) }; for a in some { _ = Analyzer.shared.analyze(a) }   // tout le monde part à chaud
            let pi = ProcessInfo.processInfo; say("cote economie \(pi.isLowPowerModeEnabled), chaleur \(pi.thermalState.rawValue)")
            var t = Date(); func ms(_ n: Int) -> String { defer { t = Date() }; return String(format: "%.1f ms", Date().timeIntervalSince(t) * 1000 / Double(max(n, 1))) }
            let img = list.compactMap { ShotSorter.picture($0) }; say("cote image \(ms(img.count))")
            let w = img.map { ShotSorter.words($0, .fast) ?? [] }; say("cote texte rapide \(ms(img.count))")
            let k = img.indices.map { ShotSorter.sort(w[$0].map(\.text)) }; say("cote rangement \(ms(img.count)), \(Dictionary(grouping: k) { "\($0.kind)" }.mapValues(\.count))")
            let m = img.indices.map { ShotSorter.missed(img[$0], w[$0]) }; say("cote ratees \(ms(img.count)), \(m.compactMap { $0 }.count)")
            let b = img.filter { Blank.isBlank($0, trim: 0.08).blank }.count; say("cote vides \(ms(img.count)), \(b)")
            _ = img.prefix(20).map { ShotSorter.words($0) }; say("cote texte precis \(ms(20))")
            for w in [1, 2, 1, 2] { let t = Date(); await Lanes.run(list.count, width: w) { i in _ = ShotSorter.glance(list[i]) }
                say(String(format: "cote captures, %d a la fois : %.1f par seconde", w, Double(list.count) / Date().timeIntervalSince(t))) }
            for w in [1, 2, 4, 6, 1, 2, 4, 6] { let t = Date(); await Lanes.run(some.count, width: w) { i in _ = Analyzer.shared.analyze(some[i]) }
                say(String(format: "cote photos, %d a la fois : %.0f par seconde", w, Double(some.count) / Date().timeIntervalSince(t))) }
            for w in [1, 2] {   // les deux ensemble, comme dans l'app
                let t = Date()
                async let p: Void = Lanes.run(some.count * 2, width: 4) { i in _ = Analyzer.shared.analyze(some[i % some.count]) }
                async let c: Void = Lanes.run(list.count, width: w) { i in _ = ShotSorter.glance(list[i]) }
                await p; let tp = Date().timeIntervalSince(t); await c; let tc = Date().timeIntervalSince(t)
                say(String(format: "cote ensemble, captures %d a la fois : %d photos en %.1f s, %d captures en %.1f s", w, some.count * 2, tp, list.count, tc))
            }
        }.value
    }

    /// Télécharge une petite vidéo d'iCloud (cache de Photos seulement), l'annule en route, puis la compresse sans l'enregistrer
    static func cloud(_ lib: Library) async {
        while lib.partial || lib.scanning { try? await Task.sleep(for: .milliseconds(50)) }
        Compressor.work.begin()
        var pick: MediaItem?
        for v in lib.studioVideos.filter({ $0.size > 40_000_000 && $0.size < 90_000_000 }) { if await Compressor.onlyInCloud(v.asset) { pick = v; break } }
        guard let it = pick else { say("aucune video iCloud de cette taille"); return }
        say("video \(it.size / 1_000_000) Mo, \(Int(it.duration)) s, \(it.asset.pixelWidth)x\(it.asset.pixelHeight)")
        let c = CompressCanceller(), box = Box()
        var t = Date()
        let first = Task { try await Compressor.load(it, canceller: c) { p in box.got(p) } }
        while box.last < 0.1, Date().timeIntervalSince(t) < 30 { try? await Task.sleep(for: .milliseconds(20)) }
        say(String(format: "premier avancement en %.2f s, %d %% apres %.1f s", box.first?.timeIntervalSince(t) ?? -1, Int(box.last * 100), Date().timeIntervalSince(t)))
        t = Date(); c.cancel()
        do { _ = try await first.value; say("annulation RATEE") } catch { say(String(format: "annule en %.0f ms (\(error))", Date().timeIntervalSince(t) * 1000)) }
        t = Date()
        do {
            let a = try await Compressor.load(it) { p in box.got(p) }
            say(String(format: "telechargee en %.1f s, %d nouvelles d'avancement", Date().timeIntervalSince(t), box.count)); t = Date()
            let u = try await Compressor.encode(a, rate: Double(it.size) * 8 / it.duration, quality: .fullHD, range: nil, canceller: nil) { _ in }
            say(String(format: "compressee en %.1f s : %d Mo, annonce %d Mo", Date().timeIntervalSince(t), Compressor.fileSize(u) / 1_000_000, Compressor.estimate(it, quality: .fullHD) / 1_000_000))
            try? FileManager.default.removeItem(at: u)
        } catch { say("ERREUR \(error)") }
        t = Date(); let some = Array(lib.items.sorted { $0.size > $1.size }.prefix(200)), here = await Place.onPhone(some)
        say(String(format: "place : %d Mo sur l'iPhone parmi %d Mo, en %.1f s", (here ?? -1) / 1_000_000, some.reduce(Int64(0)) { $0 + $1.size } / 1_000_000, Date().timeIntervalSince(t)))
    }
    final class Box: @unchecked Sendable {
        private let lock = NSLock(); private var _last = 0.0, _n = 0, _first: Date?
        func got(_ p: Double) { lock.withLock { _last = p; _n += 1; if _first == nil { _first = Date() } } }
        var last: Double { lock.withLock { _last } }; var count: Int { lock.withLock { _n } }; var first: Date? { lock.withLock { _first } }
    }

    /// Ouverture de la galerie, puis vitesse de l'analyse
    static func gallery(_ lib: Library) async {
        let t = Date()
        while lib.items.isEmpty { if Date().timeIntervalSince(t) > 40 { break }; try? await Task.sleep(for: .milliseconds(5)) }
        say("premiere photo \(since(t)), \(lib.items.count) elements")
        while lib.partial || lib.scanning { if Date().timeIntervalSince(t) > 40 { break }; try? await Task.sleep(for: .milliseconds(50)) }
        say("ouverture \(since(t)), \(lib.items.count) elements")
        // Toutes les 10 s : où en est l'analyse, et le plus gros gel de l'écran
        for i in 1...(Int(ProcessInfo.processInfo.environment["TRI_TOURS"] ?? "") ?? 5) {
            var worst = 0.0; let end = Date().addingTimeInterval(10)
            while Date() < end { let a = Date(); try? await Task.sleep(for: .milliseconds(10)); worst = max(worst, Date().timeIntervalSince(a) - 0.01) }
            say(String(format: "%d s : %d elements, photos %.1f %%, captures %.1f %%, pire gel %.0f ms, floues %d, similaires %d, scenes %d, captures lues %d, chaleur %d", i * 10, lib.items.count, (lib.analysisProgress ?? 1) * 100, (lib.shotProgress ?? 1) * 100, worst * 1000, lib.blurry.count, lib.similarGroups.count, lib.sceneGroups.count, lib.shots.count, ProcessInfo.processInfo.thermalState.rawValue))
            if lib.analysisProgress == nil, lib.shotProgress == nil, i > 1, ProcessInfo.processInfo.environment["TRI_TOURS"] == nil { say("rangement \(await lib.shelves().groups.map { "\($0.title) \($0.items.count)" })"); break }
        }
    }
}
#endif

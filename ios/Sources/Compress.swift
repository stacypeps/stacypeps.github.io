import SwiftUI
import Photos
import AVFoundation

// MARK: - Compression vidéo (100 % sur l'iPhone)

enum CompressError: LocalizedError {
    case load, export(String), notWorth, save, cancelled, cloud, network, space, interrupted
    var errorDescription: String? {
        switch self {
        case .load: return "Impossible de lire cette vidéo (elle est peut-être seulement sur iCloud et le réseau est coupé)."
        case .export(let m): return "La compression a échoué : \(m)"
        case .notWorth: return "Cette vidéo est déjà bien compressée : on ne gagnerait presque rien. Elle n'a pas été modifiée."
        case .save: return "Impossible d'enregistrer la vidéo compressée. L'original n'a pas été touché."
        case .cloud: return "iCloud ne répond plus : le téléchargement n'avance pas. Réessaie avec un bon Wi-Fi."
        case .network: return "Cette vidéo est sur iCloud et le réseau ne suffit pas. Connecte-toi au Wi-Fi, ou autorise les données cellulaires pour Photos."
        case .space: return "Il n'y a pas assez de place sur l'iPhone pour télécharger cette vidéo depuis iCloud."
        case .interrupted: return "iOS a arrêté la compression. Garde Bazarde ouvert à l'écran. L'original n'a pas été touché."
        case .cancelled: return "Compression annulée. L'original n'a pas été touché."
        }
    }
}

/// Qualité de sortie choisie par l'utilisateur (mémorisée)
enum CompressQuality: String, CaseIterable, Identifiable {
    case hd720, fullHD, original
    var id: String { rawValue }
    var title: String {
        switch self {
        case .hd720: return "720p"
        case .fullHD: return "1080p"
        case .original: return "Origine"
        }
    }
    var detail: String {
        switch self {
        case .hd720: return "Le plus léger. Perte visible sur grand écran ou en zoomant."
        case .fullHD: return "Conseillé. Une vidéo 4K perd des détails fins, surtout visibles en zoomant ou sur une télé."
        case .original: return "Même taille d'image. La perte la plus faible, mais le gain peut être petit."
        }
    }
    var presets: [String] {
        switch self {
        case .hd720: return [AVAssetExportPreset1280x720]
        case .fullHD: return [AVAssetExportPresetHEVC1920x1080, AVAssetExportPreset1920x1080]
        case .original: return [AVAssetExportPresetHEVCHighestQuality, AVAssetExportPresetHighestQuality]
        }
    }
    static var current: CompressQuality {
        CompressQuality(rawValue: UserDefaults.standard.string(forKey: "compressQuality") ?? "") ?? .fullHD
    }
}

/// Permet d'arrêter proprement une compression en cours
final class CompressCanceller: @unchecked Sendable {
    private let lock = NSLock()
    private var _cancelled = false
    private weak var session: AVAssetExportSession?
    private var download: PHImageRequestID?
    var cancelled: Bool { lock.lock(); defer { lock.unlock() }; return _cancelled }
    func attach(_ s: AVAssetExportSession) { lock.lock(); session = s; let c = _cancelled; lock.unlock(); if c { s.cancelExport() } }
    func attach(download id: PHImageRequestID?) {
        lock.lock(); download = id; let c = _cancelled; lock.unlock()
        if c, let id { PHImageManager.default().cancelImageRequest(id) }
    }
    /// Arrête le téléchargement sans marquer l'opération comme annulée par l'utilisateur
    func cancelDownload() {
        lock.lock(); let d = download; lock.unlock()
        if let d { PHImageManager.default().cancelImageRequest(d) }
    }
    func cancel() {
        lock.lock(); _cancelled = true; let s = session, d = download; lock.unlock()
        s?.cancelExport()
        if let d { PHImageManager.default().cancelImageRequest(d) }
    }
}

enum Compressor {
    /// Vidéos créées par Tri (pas de double compression)
    nonisolated(unsafe) static var done: Set<String> = []
    /// Une vidéo vaut la peine d'être compressée si on gagne au moins ~40 Mo. Jamais les favoris.
    static func worthIt(_ it: MediaItem, done: Set<String> = Compressor.done) -> Bool { !done.contains(it.id) && !it.isProtected && it.isVideo && !it.losesEffect && it.duration > 3 && it.size - estimate(it) > 40_000_000 }

    /// Estimation (pas une mesure) de la taille après compression
    /// Égale à la taille d'origine quand il n'y a rien à gagner : on le dit avant de télécharger ou d'attendre.
    static func estimate(_ it: MediaItem, quality: CompressQuality = .current) -> Int64 {
        guard it.duration > 0 else { return it.size }
        let p = plan(CGSize(width: it.asset.pixelWidth, height: it.asset.pixelHeight), rate: Double(it.size) * 8 / it.duration, quality: quality)
        let est = Int64(it.duration * Double(p.bitrate + soundRate) / 8)
        return Double(est) < Double(it.size) * 0.85 ? est : it.size
    }
    private static let soundRate = 200_000

    /// Taille d'image et débit visés. Le même calcul sert à annoncer le gain et à encoder.
    /// `rate` : débit total de l'original. Une vidéo très fluide ou très détaillée a un débit élevé : elle en garde un peu plus.
    static func plan(_ size: CGSize, rate: Double, quality: CompressQuality) -> Encoder.Plan {
        let long = max(size.width, size.height, 1), short = max(min(size.width, size.height), 1)
        let box: (CGFloat, CGFloat) = quality == .hd720 ? (1280, 720) : quality == .fullHD ? (1920, 1080) : (long, short)
        let k = min(1, box.0 / long, box.1 / short)
        func even(_ x: CGFloat) -> Int { max(2, Int((x * k / 2).rounded()) * 2) }
        let w = even(size.width), h = even(size.height)
        let detail = min(1.4, max(1, (rate / (long * short * 30) / 0.2).squareRoot()))
        return .init(width: w, height: h, bitrate: Int(8_000_000 * pow(Double(w * h) / 2_073_600, 0.75) * detail))
    }

    static func preset(for asset: AVAsset, quality: CompressQuality) async -> String {
        for p in quality.presets {
            let ok = await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
                AVAssetExportSession.determineCompatibility(ofExportPreset: p, with: asset, outputFileType: .mov) { c.resume(returning: $0) }
            }
            if ok { return p }
        }
        return quality.presets.last ?? AVAssetExportPreset1920x1080
    }

    /// Va chercher la vidéo, sur iCloud s'il le faut. Le téléchargement se voit, s'annule, et n'attend pas pour toujours.
    static func load(_ it: MediaItem, canceller: CompressCanceller? = nil, progress: (@Sendable (Double) -> Void)? = nil) async throws -> AVAsset {
        let own = canceller ?? CompressCanceller(), alive = Pulse()
        let opts = PHVideoRequestOptions()
        opts.isNetworkAccessAllowed = true
        opts.deliveryMode = .highQualityFormat
        opts.version = .current
        opts.progressHandler = { p, _, _, _ in alive.beat(p); progress?(p) }
        // Plus rien pendant une minute : on arrête au lieu de laisser croire que ça avance
        let watch = Task.detached {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                if !Task.isCancelled, alive.silence > 60 { alive.dead = true; own.cancelDownload(); return }
            }
        }
        defer { watch.cancel(); own.attach(download: nil) }
        return try await withCheckedThrowingContinuation { c in
            let id = PHImageManager.default().requestAVAsset(forVideo: it.asset, options: opts) { a, _, info in
                if let a { c.resume(returning: a); return }
                let code = (info?[PHImageErrorKey] as? NSError)?.code
                c.resume(throwing: alive.dead ? CompressError.cloud : own.cancelled ? CompressError.cancelled
                         : code == PHPhotosError.networkAccessRequired.rawValue || code == PHPhotosError.networkError.rawValue ? CompressError.network
                         : code == PHPhotosError.notEnoughSpace.rawValue ? CompressError.space : CompressError.load)
            }
            own.attach(download: id)
        }
    }

    /// Version légère, juste pour les images de la pellicule : pas question de télécharger tout l'original pour ça
    static func light(_ it: MediaItem) async -> AVAsset? {
        let o = PHVideoRequestOptions()
        o.isNetworkAccessAllowed = true; o.deliveryMode = .fastFormat; o.version = .current
        return await withCheckedContinuation { c in
            PHImageManager.default().requestAVAsset(forVideo: it.asset, options: o) { a, _, _ in c.resume(returning: a) }
        }
    }

    /// Vrai si l'original n'est que sur iCloud. Ne télécharge rien.
    static func onlyInCloud(_ asset: PHAsset) async -> Bool {
        let o = PHVideoRequestOptions()
        o.isNetworkAccessAllowed = false; o.deliveryMode = .highQualityFormat; o.version = .current
        return await withCheckedContinuation { c in
            PHImageManager.default().requestAVAsset(forVideo: asset, options: o) { a, _, _ in c.resume(returning: a == nil) }
        }
    }

    final class Pulse: @unchecked Sendable {
        private let lock = NSLock()
        private var at = Date(), value = -1.0, _dead = false
        func beat(_ p: Double) { lock.withLock { if p != value { value = p; at = Date() } } }
        var silence: TimeInterval { lock.withLock { Date().timeIntervalSince(at) } }
        var dead: Bool { get { lock.withLock { _dead } } set { lock.withLock { _dead = newValue } } }
    }

    static func fileSize(_ u: URL) -> Int64 { ((try? FileManager.default.attributesOfItem(atPath: u.path)[.size]) as? NSNumber)?.int64Value ?? 0 }

    /// Exporte vers un fichier temporaire, à supprimer par l'appelant
    static func export(_ source: AVAsset, preset: String, range: CMTimeRange? = nil, canceller: CompressCanceller?,
                       progress: @escaping @MainActor (Double) -> Void) async throws -> URL {
        guard let ex = AVAssetExportSession(asset: source, presetName: preset) else { throw CompressError.export("préréglage indisponible") }
        let out = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mov")
        ex.outputURL = out
        ex.outputFileType = .mov
        ex.shouldOptimizeForNetworkUse = false
        if let range { ex.timeRange = range }
        canceller?.attach(ex)
        let poll = Task { @MainActor in
            while !Task.isCancelled {
                progress(Double(ex.progress))
                try? await Task.sleep(for: .milliseconds(150))
            }
        }
        await ex.export()
        poll.cancel()
        let cancelled = ex.status == .cancelled || canceller?.cancelled == true
        guard !cancelled, ex.status == .completed, FileManager.default.fileExists(atPath: out.path) else {
            try? FileManager.default.removeItem(at: out)
            throw cancelled ? CompressError.cancelled : CompressError.export(ex.error?.localizedDescription ?? "inconnue")
        }
        return out
    }

    /// Encode avec le débit prévu. Si l'app passe en arrière-plan, iOS coupe l'encodeur : on attend le retour et on recommence.
    static func encode(_ source: AVAsset, rate: Double, quality: CompressQuality, range: CMTimeRange?, canceller: CompressCanceller?,
                       progress: @escaping @MainActor (Double) -> Void) async throws -> URL {
        var tries = 0
        while true {
            do {
                if let u = try await Encoder.encode(source, plan: { plan($0, rate: rate, quality: quality) }, range: range, canceller: canceller, progress: progress) { return u }
                return try await export(source, preset: await preset(for: source, quality: quality), range: range, canceller: canceller, progress: progress)
            } catch {
                if canceller?.cancelled == true { throw CompressError.cancelled }
                tries += 1
                let left = await MainActor.run { UIApplication.shared.applicationState != .active }
                guard tries < 4, left || (error as NSError).code == AVError.operationInterrupted.rawValue else { throw error }
                while await MainActor.run(body: { UIApplication.shared.applicationState != .active }) {
                    if canceller?.cancelled == true { throw CompressError.cancelled }
                    try? await Task.sleep(for: .milliseconds(300))
                }
            }
        }
    }

    /// Compressions en cours : l'analyse de la galerie se met en pause pour leur laisser la puce
    static let work = Work()
    final class Work: @unchecked Sendable {
        private let lock = NSLock()
        private var n = 0
        var busy: Bool { lock.withLock { n > 0 } }
        func begin() { lock.withLock { n += 1 } }
        func end() { lock.withLock { n -= 1 } }
        /// À appeler entre deux éléments d'un travail de fond
        func giveWay() async { while busy, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(500)) } }
    }

    final class IdBox: @unchecked Sendable { var id: String? }

    /// Vidéo téléchargée d'avance. Si son tour arrive avant la fin, son avancement s'affiche.
    final class Ready: @unchecked Sendable {
        let id: String, canceller = CompressCanceller()
        private(set) var task: Task<AVAsset, Error>!
        private let lock = NSLock()
        private var last: Double?, listener: (@Sendable (Double) -> Void)?
        init(_ it: MediaItem) {
            id = it.id
            task = Task { [weak self, canceller] in try await Compressor.load(it, canceller: canceller) { p in self?.got(p) } }
        }
        private func got(_ p: Double) { let l = lock.withLock { last = p; return listener }; l?(p) }
        func show(_ l: @escaping @Sendable (Double) -> Void) { if let p = lock.withLock({ listener = l; return last }) { l(p) } }
    }

    /// Compresse la vidéo, enregistre la copie dans Photos (même date, même lieu) et renvoie sa taille réelle.
    /// L'original n'est pas touché : c'est à l'utilisateur de le mettre à la corbeille.
    /// `kept` : passage gardé en secondes. `lossless` : coupe sans réencoder, l'image reste exactement la même.
    static func compress(_ it: MediaItem, quality: CompressQuality = .current, kept: ClosedRange<Double>? = nil, lossless: Bool = false, canceller: CompressCanceller? = nil,
                         ready: Ready? = nil, progress: @escaping @MainActor (CompressStep) -> Void) async throws -> (size: Int64, newId: String?) {
        // Rien à gagner : on le sait déjà, inutile de télécharger puis d'encoder pour rien
        if kept == nil, !lossless, estimate(it, quality: quality) >= it.size { throw CompressError.notWorth }
        work.begin()
        defer { work.end() }
        let source: AVAsset
        ready?.show { p in Task { @MainActor in progress(.cloud(p)) } }
        if let ready, let a = try? await ready.task.value { source = a } else {
            source = try await load(it, canceller: canceller) { p in Task { @MainActor in progress(.cloud(p)) } }
        }
        if canceller?.cancelled == true { throw CompressError.cancelled }
        let range = kept.map { CMTimeRange(start: CMTime(seconds: $0.lowerBound, preferredTimescale: 600), end: CMTime(seconds: $0.upperBound, preferredTimescale: 600)) }
        await progress(.encoding(0))
        let out = lossless
            ? try await export(source, preset: AVAssetExportPresetPassthrough, range: range, canceller: canceller) { progress(.encoding($0)) }
            : try await encode(source, rate: Double(it.size) * 8 / max(it.duration, 0.1), quality: quality, range: range, canceller: canceller) { progress(.encoding($0)) }
        defer { try? FileManager.default.removeItem(at: out) }   // fichier temporaire toujours nettoyé
        let newSize = fileSize(out)
        guard newSize > 0, Double(newSize) < Double(it.size) * (kept == nil ? 0.85 : 0.98) else { throw CompressError.notWorth }
        // La copie doit être complète avant de remplacer quoi que ce soit
        let copied = (try? await AVURLAsset(url: out).load(.duration).seconds) ?? 0
        guard abs(copied - (kept.map { $0.upperBound - $0.lowerBound } ?? it.duration)) < 1 else { throw CompressError.export("la copie est incomplète") }
        await progress(.saving)
        let newId = try await saveCopy(of: it.asset, file: out, as: .video)
        return (newSize, newId)
    }

    /// Enregistre une copie avec la date, le lieu, les albums, les étoiles, la légende et les mots-clés de l'original
    static func saveCopy(of original: PHAsset, file: URL, as type: PHAssetResourceType, name: String? = nil) async throws -> String {
        var albums: [PHAssetCollection] = []
        PHAssetCollection.fetchAssetCollectionsContaining(original, with: .album, options: nil).enumerateObjects { c, _, _ in if c.canPerform(.addContent) { albums.append(c) } }
        let targets = albums, box = IdBox(), notes = Notes(original)
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let r = PHAssetCreationRequest.forAsset()
                let o = PHAssetResourceCreationOptions()
                o.shouldMoveFile = false   // copie : l'appelant supprime son fichier temporaire
                o.originalFilename = name
                r.addResource(with: type, fileURL: file, options: o)
                r.creationDate = original.creationDate
                r.location = original.location
                r.isFavorite = original.isFavorite
                notes.write(to: r)
                guard let new = r.placeholderForCreatedAsset else { return }
                box.id = new.localIdentifier
                for a in targets { PHAssetCollectionChangeRequest(for: a)?.addAssets([new] as NSArray) }
            }
        } catch {
            throw CompressError.save
        }
        // On ne valide que si la copie existe vraiment dans Photos
        guard let newId = box.id, PHAsset.fetchAssets(withLocalIdentifiers: [newId], options: nil).count == 1 else { throw CompressError.save }
        return newId
    }
}

/// Où en est une vidéo
enum CompressStep: Equatable {
    case cloud(Double), encoding(Double), saving
    var value: Double { switch self { case .cloud(let p), .encoding(let p): p; case .saving: 1 } }
    var kind: Int { switch self { case .cloud: 0; case .encoding: 1; case .saving: 2 } }
}

/// Avancement avec le temps restant, calculé sur la vitesse réelle
struct CompressMeter {
    private(set) var step: CompressStep?
    private var began = Date()
    mutating func update(_ s: CompressStep) {
        if s.kind != step?.kind { began = Date() }
        else if let old = step, s.value < old.value { return }   // les nouvelles arrivent parfois dans le désordre
        step = s
    }
    var text: String {
        guard let step else { return "Préparation de la vidéo" }
        let p = step.value, gone = Date().timeIntervalSince(began)
        let left = p > 0.03 && p < 1 && gone > 1.5 ? ", encore " + Self.words(gone * (1 - p) / p) : ""
        switch step {
        case .cloud: return "Téléchargement depuis iCloud, \(Int(p * 100)) %\(left)"
        case .encoding: return "Compression, \(Int(p * 100)) %\(left)"
        case .saving: return "Enregistrement dans Photos"
        }
    }
    static func words(_ s: Double) -> String { s < 50 ? "\(max(5, Int((s / 5).rounded(.up)) * 5)) s" : "\(Int((s / 60).rounded(.up))) min" }
}

struct CompressSheet: View {
    @Environment(Library.self) private var lib
    @Environment(\.dismiss) private var dismiss
    let item: MediaItem
    var autoStart = false
    /// Ouvre avec le bon passage déjà choisi
    var suggestCut = false
    var onDone: (() -> Void)? = nil

    @State private var meter = CompressMeter()
    @State private var inCloud = false
    @State private var fetching: Double?
    @State private var running = false
    @State private var result: Int64?
    @State private var error: String?
    @State private var canceller: CompressCanceller?
    @State private var sample: QualitySample?
    @State private var sampling = false
    @State private var kept: ClosedRange<Double> = 0...1
    @State private var lossless = true
    @State private var preview = VideoLoop()
    private var cutting: Bool { kept != 0...1 }
    private var asIs: Bool { cutting && lossless }
    private var estimate: Int64 {
        let whole = asIs ? item.size : sample?.size ?? Compressor.estimate(item, quality: quality)
        return Int64(Double(whole) * (kept.upperBound - kept.lowerBound))
    }
    @AppStorage("compressQuality") private var qualityRaw = CompressQuality.fullHD.rawValue
    private var quality: CompressQuality { CompressQuality(rawValue: qualityRaw) ?? .fullHD }

    var body: some View {
        VStack(spacing: 20) {
            Capsule().fill(.secondary.opacity(0.4)).frame(width: 40, height: 5).padding(.top, 8)
            if let result {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        BigSize(bytes: max(0, item.size - result), size: 120)
                        Text("à gagner").font(.title2.bold())
                        BeforeAfterFilm(item: item, after: result).padding(.vertical, 12)
                        Text("La nouvelle version est dans ta galerie, même date et même lieu. L'original attend dans la corbeille de Bazarde. La place se libère quand tu le supprimes : regarde la copie dans Photos avant, si tu veux.")
                            .font(.subheadline).foregroundStyle(.triText2).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, TriTheme.margin).padding(.top, 28)
                }
                TriPrimaryButton(title: "Continuer") { onDone?(); dismiss() }.padding(.horizontal, TriTheme.margin).padding(.bottom, 20)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if let sample, !asIs { CurtainCompare(sample: sample) } else {
                            ZStack {
                                AssetImage(asset: item.asset, target: CGSize(width: 360, height: 230), fill: false, placeholder: .black)
                                if let p = preview.player { LoopingVideo(player: p) }
                            }
                            .frame(maxWidth: .infinity).frame(height: 230)
                        }
                        FilmTrimmer(item: item, kept: $kept) { t in
                            if preview.playing { preview.togglePlay() }
                            preview.seek(to: t)
                        }
                        .disabled(running || sampling)
                        if let good = lib.cut(for: item) {
                            if kept == good { Text("Bazarde a repéré un bout raté et propose ce passage. Vérifie-le, et bouge les poignées si besoin.").font(.footnote).foregroundStyle(.triText2).fixedSize(horizontal: false, vertical: true) }
                            else if !cutting { TriSecondaryButton(title: "Enlever le bout raté") { withAnimation(.snappy) { kept = good } }.disabled(running || sampling) }
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 10) {
                                Text(Fmt.size(item.size))
                                Image(systemName: "arrow.right").font(.title3.bold()).foregroundStyle(.triText2)
                                Text("≈ \(Fmt.size(estimate))").foregroundStyle(.triAccent)
                                    .contentTransition(.numericText())
                            }
                            .font(.big(56)).lineLimit(1).minimumScaleFactor(0.5)
                            Text(asIs ? "Image identique, seule la durée change." : sample == nil ? "Estimation. Le test de qualité donne un chiffre plus juste." : "Calculé sur de vrais extraits compressés.")
                                .font(.footnote).foregroundStyle(.triText2)
                        }
                        if cutting { Toggle("Couper sans perdre en qualité", isOn: $lossless).font(.subheadline.weight(.semibold)).tint(.triAccent).disabled(running) }
                        if !asIs { QualityPicker(qualityRaw: $qualityRaw).disabled(running || sampling) }
                        if asIs {
                        } else if let sample {
                            VStack(spacing: 8) {
                                ForEach(sample.facts) { f in
                                    HStack {
                                        Text(f.name).foregroundStyle(.triText2)
                                        Spacer()
                                        Text(f.before == f.after ? "\(f.after), inchangé" : "\(f.before) → \(f.after)")
                                            .foregroundStyle(f.before == f.after ? TriTheme.text : Color.triDanger)
                                    }
                                }
                            }
                            .font(.footnote).triBlock()
                        } else if !running {
                            TriSecondaryButton(title: sampling ? fetching.map { "Téléchargement depuis iCloud, \(Int($0 * 100)) %" } ?? "Compression des extraits…" : "Tester la qualité avant", action: test).disabled(sampling)
                        }
                        if inCloud, !running {
                            Text("Cette vidéo est sur iCloud : Bazarde doit d'abord télécharger \(Fmt.size(item.size)). La place gagnée le sera surtout sur iCloud.").font(.footnote).foregroundStyle(.triText2).fixedSize(horizontal: false, vertical: true)
                        }
                        if item.losesEffect {
                            Text("Ralenti ou vidéo cinématique : l'effet sera figé dans la copie, tu ne pourras plus le modifier.").font(.footnote).foregroundStyle(.triDanger)
                        }
                        Text((cutting ? "Ce que tu coupes n'existera plus que dans l'original. " : "") + (asIs ? "" : "Compresser enlève toujours un peu de qualité. ") + "L'original attend dans la corbeille de Bazarde : tu compares, puis tu décides.")
                            .font(.footnote).foregroundStyle(.triText2).fixedSize(horizontal: false, vertical: true)
                        if let error { Text(error).font(.footnote).foregroundStyle(.triDanger) }
                    }
                    .padding(.horizontal, TriTheme.margin).padding(.bottom, 16)
                }
                if running {
                    VStack(alignment: .leading, spacing: 8) {
                        TriProgress(value: meter.step?.value ?? 0)
                        Text("\(meter.text). Garde Bazarde ouvert.").font(.footnote).foregroundStyle(.triText2)
                        TriSecondaryButton(title: "Annuler") { canceller?.cancel() }.padding(.top, 6)
                    }
                    .padding(.horizontal, TriTheme.margin).padding(.bottom, 20)
                } else {
                    TriPrimaryButton(title: asIs ? "Couper" : cutting ? "Couper et compresser" : "Compresser") { start() }.disabled(sampling).padding(.horizontal, TriTheme.margin).padding(.bottom, 20)
                }
            }
        }
        .background(TableBackground())
        .interactiveDismissDisabled(running)
        .onAppear { if suggestCut, let good = lib.cut(for: item) { kept = good }; if autoStart { start() } }
        .onChange(of: qualityRaw) { sample = nil }
        .onAppear { preview.load(item.asset) }
        .task { inCloud = await Compressor.onlyInCloud(item.asset) }
        .onDisappear { canceller?.cancel(); preview.stop() }
    }

    private func test() {
        let c = CompressCanceller(), q = quality
        canceller = c; sampling = true; error = nil
        Task {
            defer { sampling = false; fetching = nil }
            do {
                let r = try await Compressor.sample(item, quality: q, canceller: c) { p in Task { @MainActor in fetching = p < 1 ? p : nil } }
                withAnimation(.snappy) { sample = r }
            } catch CompressError.cancelled {
            } catch { self.error = error.localizedDescription }
        }
    }

    private func start() {
        guard !running else { return }
        running = true; error = nil; meter = CompressMeter()
        let previousIdle = UIApplication.shared.isIdleTimerDisabled
        UIApplication.shared.isIdleTimerDisabled = true
        let c = CompressCanceller()
        canceller = c
        let q = quality, cut = cutting ? (kept.lowerBound * item.duration)...(kept.upperBound * item.duration) : nil, same = asIs
        preview.stop()
        Task {
            defer {
                running = false
                canceller = nil
                UIApplication.shared.isIdleTimerDisabled = previousIdle
            }
            do {
                let r = try await Compressor.compress(item, quality: q, kept: cut, lossless: same, canceller: c) { s in meter.update(s) }
                let size = r.size
                lib.replace(item, by: r, compressed: !same)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                withAnimation(.spring) { result = size }
            } catch {
                self.error = error.localizedDescription
                UINotificationFeedbackGenerator().notificationOccurred(.error)
            }
        }
    }
}

/// Avant et après, à la même échelle
struct BeforeAfterFilm: View {
    let item: MediaItem
    let after: Int64
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            bar("Avant", item.size, 1, Color(.systemGray3))
            bar("Après", after, Double(after) / Double(max(item.size, 1)), TriTheme.accent)
        }
        .accessibilityElement().accessibilityLabel("Avant \(Fmt.size(item.size)), après \(Fmt.size(after))")
    }
    private func bar(_ name: String, _ size: Int64, _ part: Double, _ color: Color) -> some View {
        VStack(spacing: 6) {
            HStack { Text(name); Spacer(); Text(Fmt.size(size)).monospacedDigit() }.font(.subheadline)
            GeometryReader { g in Capsule().fill(color).frame(width: max(8, g.size.width * min(1, part))) }.frame(height: 8)
        }
    }
}

struct QualityPicker: View {
    @Binding var qualityRaw: String
    var body: some View {
        let q = CompressQuality(rawValue: qualityRaw) ?? .fullHD
        VStack(alignment: .leading, spacing: 8) {
            TriSegments(label: "Qualité", options: CompressQuality.allCases.map { ($0.rawValue, $0.title) }, selection: $qualityRaw)
            Text(q.detail).font(.footnote).foregroundStyle(.triText2).fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Compresser plusieurs vidéos d'un coup

enum VideoSort: String, CaseIterable, Identifiable {
    case gain = "Plus gros gain", size = "Plus lourdes", long = "Plus longues", recent = "Plus récentes", old = "Plus anciennes"
    var id: String { rawValue }
}

struct CompressAllView: View {
    /// Vidéos cochées à l'ouverture (plan d'un objectif) ; sinon rien n'est coché
    var preselected: Set<String> = []
    @Environment(Library.self) private var lib
    @Environment(\.dismiss) private var dismiss
    @State private var videos: [MediaItem] = []
    @State private var sort = VideoSort.gain
    @State private var only4K = false
    @State private var testing: MediaItem?
    @State private var selection: Set<String> = []
    @State private var running = false
    @State private var current = 0
    @State private var meter = CompressMeter()
    @State private var cloud: Set<String> = []
    @State private var onlyHere = false
    @State private var skipped = 0
    @State private var fromCloud = false
    @State private var problem: String?
    @State private var total = 0
    @State private var todo: [MediaItem] = []
    @State private var cancelling = false
    @State private var saved: Int64 = 0
    @State private var originals: Set<String> = []
    @State private var failures = 0
    @State private var finished = false
    @State private var stop = false
    @State private var canceller: CompressCanceller?
    @AppStorage("compressQuality") private var qualityRaw = CompressQuality.fullHD.rawValue
    private var quality: CompressQuality { CompressQuality(rawValue: qualityRaw) ?? .fullHD }
    @State private var deleting = false
    @State private var freed: Int64?

    /// Le tri et les gains, calculés quand un filtre change : pas à chaque image pendant qu'on fait défiler
    @State private var shown: [MediaItem] = []
    @State private var gains: [String: Int64] = [:]
    /// Même au plus petit format, rien d'utile à gagner
    @State private var nothing = false
    private struct Filter: Equatable { let sort: VideoSort, only4K: Bool, onlyHere: Bool, cloud: Int, quality: String }
    private var filter: Filter { Filter(sort: sort, only4K: only4K, onlyHere: onlyHere, cloud: cloud.count, quality: qualityRaw) }
    private func gain(_ v: MediaItem) -> Int64 { gains[v.id] ?? 0 }
    private func arrange() {
        let g = Dictionary(videos.map { ($0.id, max(0, $0.size - Compressor.estimate($0, quality: quality))) }, uniquingKeysWith: { a, _ in a })
        gains = g
        nothing = videos.reduce(Int64(0)) { $0 + max(0, $1.size - Compressor.estimate($1, quality: .hd720)) } < 5_000_000
        let l = videos.filter { (!only4K || max($0.asset.pixelWidth, $0.asset.pixelHeight) >= 3840) && (!onlyHere || !cloud.contains($0.id)) }
        switch sort {
        case .gain: shown = l.sorted { g[$0.id] ?? 0 > g[$1.id] ?? 0 }
        case .size: shown = l.sorted { $0.size > $1.size }
        case .long: shown = l.sorted { $0.duration > $1.duration }
        case .recent: shown = l.sorted { $0.date > $1.date }
        case .old: shown = l.sorted { $0.date < $1.date }
        }
    }
    private var gain: Int64 {
        videos.filter { selection.isEmpty || selection.contains($0.id) }.reduce(0) { $0 + gain($1) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if let freed {
                    SuccessView(bytes: freed) { dismiss() }
                } else if running || finished {
                    progressView
                } else if videos.isEmpty {
                    TriEmpty(title: "Rien à compresser", text: "Aucune vidéo à traiter. Les favorites et celles déjà compressées ne sont pas proposées.")
                } else {
                    picker
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).background(TableBackground())
            .navigationTitle("Alléger les vidéos")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !running { TriClose { dismiss() } }
            }
        }
        .interactiveDismissDisabled(running)
        .task {
            // Quelles vidéos sont déjà sur l'iPhone ? Rien n'est téléchargé.
            var found: Set<String> = []
            for (i, v) in lib.studioVideos.enumerated() {
                if Task.isCancelled { return }
                if await Compressor.onlyInCloud(v.asset) { found.insert(v.id) }
                if i % 60 == 59 { cloud = found }
            }
            cloud = found
        }
        .onAppear {
            guard videos.isEmpty else { return }
            videos = lib.studioVideos; arrange()
            selection = preselected.intersection(videos.map(\.id))
        }
        .sheet(item: $testing, onDismiss: {
            // La vidéo a pu être compressée depuis la feuille
            videos = lib.studioVideos; arrange()
            selection.formIntersection(videos.map(\.id))
        }) { CompressSheet(item: $0) }
        .onChange(of: filter) { withAnimation(.snappy) { arrange() } }
    }

    /// Un gain minuscule ne s'affiche pas en géant
    private var small: Bool { gain < 5_000_000 }

    private var picker: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    if nothing { Text("Tout est déjà léger").font(.big(52)).fixedSize(horizontal: false, vertical: true).padding(.horizontal, TriTheme.margin).accessibilityAddTraits(.isHeader) }
                    else { BigSize(bytes: gain, size: small ? 56 : 128, approx: gain > 0).animation(.snappy, value: gain).padding(.horizontal, TriTheme.margin) }
                    Text(nothing ? "Compresser ne ferait presque rien gagner. Tu peux encore couper une vidéo." : small ? "à gagner. Ces vidéos sont déjà légères, ça ne vaut pas vraiment le coup." : selection.isEmpty ? "à gagner au maximum. Choisis les vidéos à alléger." : "gain estimé sur \(Fmt.items(selection.count, "vidéo", "vidéos"))").font(.subheadline).foregroundStyle(.triText2).padding(.horizontal, TriTheme.margin)
                    if !nothing { QualityPicker(qualityRaw: $qualityRaw).padding(.horizontal, TriTheme.margin).padding(.top, 8) }
                    HStack(spacing: 10) {
                        Menu {
                            Picker("Trier", selection: $sort) { ForEach(VideoSort.allCases) { Text($0.rawValue).tag($0) } }
                        } label: { chip(sort.rawValue, "arrow.up.arrow.down", on: false) }
                        Button { withAnimation(.snappy) { only4K.toggle() } } label: { chip("4K", "4k.tv", on: only4K) }
                            .accessibilityAddTraits(only4K ? .isSelected : [])
                        if !cloud.isEmpty {
                            Button { withAnimation(.snappy) { onlyHere.toggle() } } label: { chip("Sur l'iPhone", "iphone", on: onlyHere) }
                                .accessibilityAddTraits(onlyHere ? .isSelected : [])
                        }
                        Spacer(minLength: 0)
                        Button(allShown ? "Aucune" : "Toutes") {
                            withAnimation(.snappy) { if allShown { selection.subtract(shown.map(\.id)) } else { selection.formUnion(worth.map(\.id)) } }
                        }
                        .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                    }
                    .padding(.horizontal, TriTheme.margin).padding(.top, 10)
                }
                .padding(.vertical, 16)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 3), spacing: 3) {
                    ForEach(shown) { v in
                        let on = selection.contains(v.id)
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            if on { selection.remove(v.id) } else { selection.insert(v.id) }
                        } label: {
                            Color.clear.aspectRatio(1, contentMode: .fit)
                                .overlay(AssetImage(asset: v.asset, target: CGSize(width: 130, height: 130)))
                                .clipped().contentShape(Rectangle())   // une image large ne prend pas les touches de sa voisine
                                .overlay(alignment: .bottomLeading) {
                                    EdgePrint("\(Fmt.size(v.size)) · \(Fmt.duration(v.duration))").padding(4)
                                }
                                .overlay(alignment: .topTrailing) {
                                    if cloud.contains(v.id) {
                                        Image(systemName: "icloud").font(.footnote.weight(.semibold)).foregroundStyle(.white).shadow(color: .black.opacity(0.7), radius: 2).padding(6)
                                    }
                                }
                                .overlay(alignment: .bottomTrailing) { ChoiceMark(kind: .keep, amount: on ? 1 : 0).padding(5).animation(.snappy, value: on) }
                        }
                        .buttonStyle(.plain)
                        .contextMenu { Button("Couper ou tester la qualité", systemImage: "scissors") { testing = v } }
                        .accessibilityLabel("Vidéo du \(Fmt.date(v.date)), \(Fmt.duration(v.duration)), \(Fmt.size(v.size))\(cloud.contains(v.id) ? ", sur iCloud" : "")")
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                Color.clear.frame(height: 190)
            }
            VStack(spacing: 8) {
                if let first = shown.first(where: { selection.contains($0.id) }) {
                    TriSecondaryButton(title: selection.count == 1 ? "Couper ou tester la qualité" : "Tester la qualité sur une vidéo") { testing = first }
                }
                TriPrimaryButton(title: selection.isEmpty ? "Choisis une vidéo" : "Compresser \(Fmt.items(selection.count, "vidéo", "vidéos"))") { Task { await run() } }
                    .disabled(selection.isEmpty)
                Text(toDownload > 0 ? "\(Fmt.size(toDownload)) à télécharger depuis iCloud. Mets-toi en Wi-Fi et garde Bazarde ouvert." : "Garde l'app ouverte et l'iPhone branché pendant la compression.").font(.footnote).foregroundStyle(.triText2)
            }
            .padding(.horizontal, TriTheme.margin).padding(.vertical, 12).background(TriTheme.background.ignoresSafeArea()).overlay(alignment: .top) { Rule() }
        }
    }

    /// « Toutes » ne coche pas les vidéos déjà légères
    private var worth: [MediaItem] { shown.filter { gain($0) > 0 } }
    private var allShown: Bool { let w = worth; return !w.isEmpty && w.allSatisfy { selection.contains($0.id) } }
    private var toDownload: Int64 { videos.filter { selection.contains($0.id) && cloud.contains($0.id) }.reduce(0) { $0 + $1.size } }
    private func chip(_ t: String, _ symbol: String, on: Bool) -> some View {
        Label(t, systemImage: symbol).font(.subheadline.weight(.semibold)).padding(.horizontal, 14).frame(minHeight: 44)
            .background(on ? TriTheme.accent : TriTheme.surface2, in: Capsule()).foregroundStyle(on ? TriTheme.onAccent : TriTheme.text)
    }

    private var progressView: some View {
        VStack(spacing: 22) {
            Spacer()
            VStack(alignment: .leading, spacing: 14) {
                if finished { BigSize(bytes: saved, size: 128) } else { BigPercent(value: overall) }
                Text(finished ? "à gagner, une fois les originaux supprimés" : "Vidéo \(min(current + 1, total)) sur \(total)\(saved > 0 ? ", déjà \(Fmt.size(saved)) à gagner" : "")").font(.title3.bold())
                TriProgress(value: overall).animation(.easeInOut, value: overall)
                if finished, !originals.isEmpty {
                    Receipt(rows: [("\(Fmt.items(originals.count, "original", "originaux"))", Fmt.size(originalBytes)),
                                   ("\(Fmt.items(originals.count, "copie", "copies")), même date, lieu et albums", Fmt.size(originalBytes - saved)),
                                   ("Gain réel", Fmt.size(saved))])
                }
                if !finished { Text(meter.text).font(.subheadline).foregroundStyle(.triText2).monospacedDigit() }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if failures > 0 {
                Text("\(Fmt.items(failures, "vidéo non compressée", "vidéos non compressées")). \(problem ?? "")").font(.footnote).foregroundStyle(.triDanger).frame(maxWidth: .infinity, alignment: .leading)
            }
            if skipped > 0 {
                Text("\(Fmt.items(skipped, "vidéo déjà légère, laissée", "vidéos déjà légères, laissées")) telle\(skipped > 1 ? "s" : "") quelle\(skipped > 1 ? "s" : "").").font(.footnote).foregroundStyle(.triText2).frame(maxWidth: .infinity, alignment: .leading)
            }
            Spacer()
            if finished {
                if !originals.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Les copies sont dans ta galerie. Regardes-en une ou deux dans Photos avant de supprimer. iOS te demandera de confirmer.")
                            .font(.footnote).foregroundStyle(.triText2).fixedSize(horizontal: false, vertical: true)
                        TriPrimaryButton(title: "Supprimer \(originals.count > 1 ? "les originaux" : "l'original")", color: TriTheme.danger, busy: deleting) { Task { await deleteOriginals() } }
                        TriSecondaryButton(title: "Plus tard") { dismiss() }.disabled(deleting)
                    }
                    .padding(.bottom, 12)
                } else {
                    TriPrimaryButton(title: "Fermer") { dismiss() }.padding(.bottom, 12)
                }
            } else {
                VStack(spacing: 10) {
                    if current + 1 < total { TriSecondaryButton(title: stop ? "Arrêt après cette vidéo" : "Arrêter après cette vidéo") { stop = true }.disabled(stop) }
                    TriSecondaryButton(title: cancelling ? "Annulation…" : "Annuler maintenant") { stop = true; cancelling = true; canceller?.cancel() }.disabled(cancelling)
                }
                .padding(.bottom, 12)
            }
        }
        .padding(.horizontal, TriTheme.margin)
    }

    private var part: Double {
        guard let s = meter.step else { return 0 }
        switch s { case .cloud(let p): return p * 0.5; case .encoding(let p): return fromCloud ? 0.5 + p * 0.5 : p; case .saving: return 1 }
    }
    private var overall: Double { total == 0 ? 0 : finished ? 1 : (Double(current) + part) / Double(total) }
    private var originalBytes: Int64 { lib.items.filter { originals.contains($0.id) }.reduce(0) { $0 + $1.size } }

    private func run() async {
        // Celles déjà sur l'iPhone d'abord : on gagne de la place tout de suite
        let picked = videos.filter { selection.contains($0.id) }
        todo = picked.filter { !cloud.contains($0.id) } + picked.filter { cloud.contains($0.id) }
        total = todo.count; current = 0; running = true
        let previousIdle = UIApplication.shared.isIdleTimerDisabled
        UIApplication.shared.isIdleTimerDisabled = true
        defer { UIApplication.shared.isIdleTimerDisabled = previousIdle }
        // Pendant qu'une vidéo se compresse, la suivante se télécharge
        var next: Compressor.Ready?
        defer { next?.canceller.cancel() }
        for (i, v) in todo.enumerated() {
            if stop { break }
            current = i; meter = CompressMeter(); fromCloud = cloud.contains(v.id)
            do {
                let ready = next?.id == v.id ? next : nil
                let c = ready?.canceller ?? CompressCanceller()
                canceller = c
                next = nil
                let q = quality
                let after = todo.dropFirst(i + 1).first { cloud.contains($0.id) && Compressor.estimate($0, quality: q) < $0.size }
                let r = try await Compressor.compress(v, quality: q, canceller: c, ready: ready) { s in
                    meter.update(s)
                    if s.kind == 1, next == nil, !stop, let after { next = Compressor.Ready(after) }
                }
                lib.replace(v, by: r)
                originals.insert(v.id)
                withAnimation { saved += v.size - r.size }
            } catch CompressError.cancelled {
                break
            } catch CompressError.notWorth {
                skipped += 1
            } catch {
                failures += 1; problem = error.localizedDescription
            }
        }
        canceller = nil; cancelling = false
        running = false
        // Annulé avant d'avoir rien fait : retour au choix, pas un bilan à « 0 ko »
        if stop, originals.isEmpty, failures == 0, skipped == 0 { stop = false; return }
        withAnimation { finished = true }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func deleteOriginals() async {
        deleting = true
        let before = lib.netFreed
        let r = await lib.delete(originals)
        deleting = false
        if r.ok { withAnimation(.spring) { freed = lib.netFreed - before } }   // copies déduites
    }
}

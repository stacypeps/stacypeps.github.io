import SwiftUI
import Photos
import AVFoundation

// MARK: - Compression vidéo (100 % sur l'iPhone)

enum CompressError: LocalizedError {
    case load, export(String), notWorth, save, cancelled
    var errorDescription: String? {
        switch self {
        case .load: return "Impossible de lire cette vidéo (elle est peut-être seulement sur iCloud et le réseau est coupé)."
        case .export(let m): return "La compression a échoué : \(m)"
        case .notWorth: return "Cette vidéo est déjà bien compressée : on ne gagnerait presque rien. Elle n'a pas été modifiée."
        case .save: return "Impossible d'enregistrer la vidéo compressée. L'original n'a pas été touché."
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
        case .original: return "Même définition, réencodée. La perte la plus faible, mais le gain peut être petit."
        }
    }
    var presets: [String] {
        switch self {
        case .hd720: return [AVAssetExportPreset1280x720]
        case .fullHD: return [AVAssetExportPresetHEVC1920x1080, AVAssetExportPreset1920x1080]
        case .original: return [AVAssetExportPresetHEVCHighestQuality, AVAssetExportPresetHighestQuality]
        }
    }
    /// Débit moyen (vidéo + son), d'après la taille de la vidéo source. Plutôt haut : mieux vaut gagner plus que promis.
    func bitrate(longSide: Int) -> Double {
        switch self {
        case .hd720: return longSide >= 1200 ? 4_000_000 : 2_500_000
        case .fullHD: return longSide >= 1900 ? 11_000_000 : longSide >= 1200 ? 4_500_000 : 2_500_000
        case .original: return longSide >= 3000 ? 22_000_000 : longSide >= 1900 ? 8_000_000 : 3_000_000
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
    var cancelled: Bool { lock.lock(); defer { lock.unlock() }; return _cancelled }
    func attach(_ s: AVAssetExportSession) { lock.lock(); session = s; let c = _cancelled; lock.unlock(); if c { s.cancelExport() } }
    func cancel() { lock.lock(); _cancelled = true; let s = session; lock.unlock(); s?.cancelExport() }
}

enum Compressor {
    /// Vidéos créées par Tri (pas de double compression)
    nonisolated(unsafe) static var done: Set<String> = []
    /// Une vidéo vaut la peine d'être compressée si on gagne au moins ~40 Mo. Jamais les favoris.
    static func worthIt(_ it: MediaItem, done: Set<String> = Compressor.done) -> Bool { !done.contains(it.id) && !it.isProtected && it.isVideo && !it.losesEffect && it.duration > 3 && it.size - estimate(it) > 40_000_000 }

    /// Estimation (pas une mesure) de la taille après compression
    static func estimate(_ it: MediaItem, quality: CompressQuality = .current) -> Int64 {
        let long = max(it.asset.pixelWidth, it.asset.pixelHeight)
        let est = Int64(it.duration * quality.bitrate(longSide: long) / 8)
        return max(0, min(est, Int64(Double(it.size) * 0.9)))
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

    static func load(_ it: MediaItem) async throws -> AVAsset {
        let opts = PHVideoRequestOptions()
        opts.isNetworkAccessAllowed = true
        opts.deliveryMode = .highQualityFormat
        opts.version = .current
        return try await withCheckedThrowingContinuation { c in
            PHImageManager.default().requestAVAsset(forVideo: it.asset, options: opts) { a, _, _ in
                if let a { c.resume(returning: a) } else { c.resume(throwing: CompressError.load) }
            }
        }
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

    final class IdBox: @unchecked Sendable { var id: String? }

    /// Compresse la vidéo, enregistre la copie dans Photos (même date, même lieu) et renvoie sa taille réelle.
    /// L'original n'est pas touché : c'est à l'utilisateur de le mettre à la corbeille.
    /// `kept` : passage gardé en secondes. `lossless` : coupe sans réencoder, l'image reste exactement la même.
    static func compress(_ it: MediaItem, quality: CompressQuality = .current, kept: ClosedRange<Double>? = nil, lossless: Bool = false, canceller: CompressCanceller? = nil,
                         progress: @escaping @MainActor (Double) -> Void) async throws -> (size: Int64, newId: String?) {
        let source = try await load(it)
        if canceller?.cancelled == true { throw CompressError.cancelled }
        let range = kept.map { CMTimeRange(start: CMTime(seconds: $0.lowerBound, preferredTimescale: 600), end: CMTime(seconds: $0.upperBound, preferredTimescale: 600)) }
        let chosen = lossless ? AVAssetExportPresetPassthrough : await preset(for: source, quality: quality)
        let out = try await export(source, preset: chosen, range: range, canceller: canceller, progress: progress)
        defer { try? FileManager.default.removeItem(at: out) }   // fichier temporaire toujours nettoyé
        let newSize = fileSize(out)
        guard newSize > 0, Double(newSize) < Double(it.size) * (kept == nil ? 0.85 : 0.98) else { throw CompressError.notWorth }
        // La copie doit être complète avant de remplacer quoi que ce soit
        let copied = (try? await AVURLAsset(url: out).load(.duration).seconds) ?? 0
        guard abs(copied - (kept.map { $0.upperBound - $0.lowerBound } ?? it.duration)) < 1 else { throw CompressError.export("la copie est incomplète") }
        let newId = try await saveCopy(of: it.asset, file: out, as: .video)
        await progress(1)
        return (newSize, newId)
    }

    /// Enregistre une copie avec la date, le lieu et les albums de l'original
    static func saveCopy(of original: PHAsset, file: URL, as type: PHAssetResourceType, name: String? = nil) async throws -> String {
        var albums: [PHAssetCollection] = []
        PHAssetCollection.fetchAssetCollectionsContaining(original, with: .album, options: nil).enumerateObjects { c, _, _ in if c.canPerform(.addContent) { albums.append(c) } }
        let targets = albums, box = IdBox()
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

struct CompressSheet: View {
    @Environment(Library.self) private var lib
    @Environment(\.dismiss) private var dismiss
    let item: MediaItem
    var autoStart = false
    var onDone: (() -> Void)? = nil

    @State private var progress: Double = 0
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
                        Text("La nouvelle version est dans ta galerie, même date et même lieu. L'original attend dans la corbeille de Tri. La place se libère quand tu le supprimes : regarde la copie dans Photos avant, si tu veux.")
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
                                AssetImage(asset: item.asset, target: CGSize(width: 360, height: 230), fill: false, placeholder: TriTheme.film)
                                if let p = preview.player { LoopingVideo(player: p) }
                            }
                            .frame(maxWidth: .infinity).frame(height: 230)
                        }
                        FilmTrimmer(item: item, kept: $kept) { t in
                            if preview.playing { preview.togglePlay() }
                            preview.seek(to: t)
                        }
                        .disabled(running || sampling)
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
                            TriSecondaryButton(title: sampling ? "Compression des extraits…" : "Tester la qualité avant", action: test).disabled(sampling)
                        }
                        if item.losesEffect {
                            Text("Ralenti ou vidéo cinématique : l'effet sera figé dans la copie, tu ne pourras plus le modifier.").font(.footnote).foregroundStyle(.triDanger)
                        }
                        Text((cutting ? "Ce que tu coupes n'existera plus que dans l'original. " : "") + (asIs ? "" : "Compresser enlève toujours un peu de qualité. ") + "L'original attend dans la corbeille de Tri : tu compares, puis tu décides.")
                            .font(.footnote).foregroundStyle(.triText2).fixedSize(horizontal: false, vertical: true)
                        if let error { Text(error).font(.footnote).foregroundStyle(.triDanger) }
                    }
                    .padding(.horizontal, TriTheme.margin).padding(.bottom, 16)
                }
                if running {
                    VStack(alignment: .leading, spacing: 8) {
                        TriProgress(value: progress).frame(height: 32)
                        Text("\(Int(progress * 100)) %. Garde l'app ouverte.").font(.footnote).foregroundStyle(.triText2)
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
        .onAppear { if autoStart { start() } }
        .onChange(of: qualityRaw) { sample = nil }
        .onAppear { preview.load(item.asset) }
        .onDisappear { canceller?.cancel(); preview.stop() }
    }

    private func test() {
        let c = CompressCanceller(), q = quality
        canceller = c; sampling = true; error = nil
        Task {
            defer { sampling = false }
            do {
                let r = try await Compressor.sample(item, quality: q, canceller: c)
                withAnimation(.snappy) { sample = r }
            } catch CompressError.cancelled {
            } catch { self.error = error.localizedDescription }
        }
    }

    private func start() {
        guard !running else { return }
        running = true; error = nil; progress = 0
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
                let r = try await Compressor.compress(item, quality: q, kept: cut, lossless: same, canceller: c) { p in progress = p }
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

/// Avant et après, à la même échelle : la longueur de pellicule est la place prise
struct BeforeAfterFilm: View {
    let item: MediaItem
    let after: Int64
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn = false
    var body: some View {
        GeometryReader { g in
            VStack(alignment: .leading, spacing: 8) {
                film(width: g.size.width)
                    .overlay { GreaseMark(kind: .cross, amount: drawn ? 1 : 0, width: 7).padding(.horizontal, 60).padding(.vertical, 8) }
                Text("Avant, \(Fmt.size(item.size))").font(.edge).foregroundStyle(.triText2)
                film(width: max(52, g.size.width * Double(after) / Double(max(item.size, 1))))
                    .overlay { GreaseMark(kind: .circle, amount: drawn ? 1 : 0, width: 5).padding(-9) }
                    .padding(.top, 14)
                Text("Après, \(Fmt.size(after))").font(.edge).foregroundStyle(.triAccent).padding(.top, 6)
            }
        }
        .frame(height: 248)
        .onAppear { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.7).delay(0.3)) { drawn = true } }
        .accessibilityElement().accessibilityLabel("Avant \(Fmt.size(item.size)), après \(Fmt.size(after))")
    }
    private func film(width: CGFloat) -> some View {
        Color.clear.overlay(alignment: .leading) {
            HStack(spacing: 3) { ForEach(0..<7, id: \.self) { _ in AssetImage(asset: item.asset, target: CGSize(width: 78, height: 50)).frame(width: 78, height: 50) } }
        }
        .clipped()
        .padding(.vertical, 16).padding(.horizontal, 5)
        .frame(width: width, height: 82).background(FilmBase())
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
    @State private var currentProgress: Double = 0
    @State private var total = 0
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

    private func gain(_ v: MediaItem) -> Int64 { max(0, v.size - Compressor.estimate(v, quality: quality)) }
    private var shown: [MediaItem] {
        let l = only4K ? videos.filter { max($0.asset.pixelWidth, $0.asset.pixelHeight) >= 3840 } : videos
        switch sort {
        case .gain: return l.map { ($0, gain($0)) }.sorted { $0.1 > $1.1 }.map(\.0)
        case .size: return l.sorted { $0.size > $1.size }
        case .long: return l.sorted { $0.duration > $1.duration }
        case .recent: return l.sorted { $0.date > $1.date }
        case .old: return l.sorted { $0.date < $1.date }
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
            .navigationTitle("Studio vidéo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !running { TriClose { dismiss() } }
            }
        }
        .interactiveDismissDisabled(running)
        .onAppear {
            guard videos.isEmpty else { return }
            videos = lib.studioVideos
            selection = preselected.intersection(videos.map(\.id))
        }
        .sheet(item: $testing, onDismiss: {
            // La vidéo a pu être compressée depuis la feuille
            videos = lib.studioVideos
            selection.formIntersection(videos.map(\.id))
        }) { CompressSheet(item: $0) }
    }

    /// Un gain minuscule ne s'affiche pas en géant
    private var small: Bool { gain < 5_000_000 }

    private var picker: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    BigSize(bytes: gain, size: small ? 56 : 128, approx: gain > 0).animation(.snappy, value: gain).padding(.horizontal, TriTheme.margin)
                    Text(small ? "à gagner. Ces vidéos sont déjà légères, ça ne vaut pas vraiment le coup." : selection.isEmpty ? "à gagner au maximum. Choisis les vidéos à alléger." : "gain estimé sur \(Fmt.items(selection.count, "vidéo", "vidéos"))").font(.subheadline).foregroundStyle(.triText2).padding(.horizontal, TriTheme.margin)
                    QualityPicker(qualityRaw: $qualityRaw).padding(.horizontal, TriTheme.margin).padding(.top, 8)
                    HStack(spacing: 10) {
                        Menu {
                            Picker("Trier", selection: $sort) { ForEach(VideoSort.allCases) { Text($0.rawValue).tag($0) } }
                        } label: { chip(sort.rawValue, "arrow.up.arrow.down", on: false) }
                        Button { withAnimation(.snappy) { only4K.toggle() } } label: { chip("4K", "4k.tv", on: only4K) }
                            .accessibilityAddTraits(only4K ? .isSelected : [])
                        Spacer()
                        Button(allShown ? "Aucune" : "Toutes") {
                            withAnimation(.snappy) { if allShown { selection.subtract(shown.map(\.id)) } else { selection.formUnion(shown.map(\.id)) } }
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
                                .overlay { GreaseMark(kind: .circle, amount: on ? 1 : 0, width: 6).padding(14).padding(.bottom, 26).animation(.easeOut(duration: 0.3), value: on) }
                        }
                        .buttonStyle(.plain)
                        .contextMenu { Button("Couper ou tester la qualité", systemImage: "scissors") { testing = v } }
                        .accessibilityLabel("Vidéo du \(Fmt.date(v.date)), \(Fmt.duration(v.duration)), \(Fmt.size(v.size))")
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
                Text("Garde l'app ouverte et l'iPhone branché pendant la compression.").font(.footnote).foregroundStyle(.triText2)
            }
            .padding(.horizontal, TriTheme.margin).padding(.vertical, 12).background(TriTheme.background.ignoresSafeArea()).overlay(alignment: .top) { Rule() }
        }
    }

    private var allShown: Bool { !shown.isEmpty && shown.allSatisfy { selection.contains($0.id) } }
    private func chip(_ t: String, _ symbol: String, on: Bool) -> some View {
        Label(t, systemImage: symbol).font(.subheadline.weight(.semibold)).padding(.horizontal, 14).frame(minHeight: 44)
            .background(on ? TriTheme.text : .clear).overlay(Rectangle().strokeBorder(TriTheme.text, lineWidth: 1.5)).foregroundStyle(on ? TriTheme.onColor : TriTheme.text)
    }

    private var progressView: some View {
        VStack(spacing: 22) {
            Spacer()
            VStack(alignment: .leading, spacing: 14) {
                BigSize(bytes: saved, size: 128)
                Text(finished ? "à gagner, une fois les originaux supprimés" : "à gagner. Vidéo \(min(current + 1, total)) sur \(total)").font(.title3.bold())
                TriProgress(value: overall).animation(.easeInOut, value: overall).frame(height: 48)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if failures > 0 {
                Text("\(Fmt.items(failures, "vidéo ignorée : déjà légère ou illisible.", "vidéos ignorées : déjà légères ou illisibles."))").font(.footnote).foregroundStyle(.triDanger)
            }
            Spacer()
            if finished {
                if !originals.isEmpty {
                    VStack(spacing: 10) {
                        BottomAction(title: "Supprimer les originaux · \(Fmt.size(originalBytes))",
                                     subtitle: "Vérifie une ou deux copies dans Photos avant si tu veux. iOS te demandera de confirmer.",
                                     busy: deleting, disabled: false) { Task { await deleteOriginals() } }
                        Button("Plus tard (ils restent dans la corbeille)") { dismiss() }.font(.subheadline).padding(.bottom, 8)
                    }
                } else {
                    TriPrimaryButton(title: "Fermer") { dismiss() }.padding(.bottom, 12)
                }
            } else {
                VStack(spacing: 10) {
                    Button("Arrêter après cette vidéo") { stop = true }.disabled(stop)
                    Button("Annuler maintenant", role: .destructive) { stop = true; canceller?.cancel() }
                }
                .padding(.bottom, 30)
            }
        }
        .padding(.horizontal, 16)
    }

    private var overall: Double { total == 0 ? 0 : finished ? 1 : (Double(current) + currentProgress) / Double(total) }
    private var originalBytes: Int64 { lib.items.filter { originals.contains($0.id) }.reduce(0) { $0 + $1.size } }

    private func run() async {
        let todo = videos.filter { selection.contains($0.id) }
        total = todo.count; current = 0; running = true
        let previousIdle = UIApplication.shared.isIdleTimerDisabled
        UIApplication.shared.isIdleTimerDisabled = true
        defer { UIApplication.shared.isIdleTimerDisabled = previousIdle }
        for (i, v) in todo.enumerated() {
            if stop { break }
            current = i; currentProgress = 0
            do {
                let c = CompressCanceller()
                canceller = c
                let r = try await Compressor.compress(v, quality: quality, canceller: c) { p in currentProgress = p }
                lib.replace(v, by: r)
                originals.insert(v.id)
                withAnimation { saved += v.size - r.size }
            } catch CompressError.cancelled {
                break
            } catch {
                failures += 1
            }
        }
        canceller = nil
        running = false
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

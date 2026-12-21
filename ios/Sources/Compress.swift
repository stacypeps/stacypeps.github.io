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
        case .hd720: return "Le plus léger. Correct sur téléphone, moins net sur grand écran."
        case .fullHD: return "Conseillé : parfait sur téléphone, Insta et TikTok, beaucoup plus léger."
        case .original: return "Garde la résolution (ex. 4K) avec un codage plus efficace. Gain plus faible."
        }
    }
    var presets: [String] {
        switch self {
        case .hd720: return [AVAssetExportPreset1280x720]
        case .fullHD: return [AVAssetExportPresetHEVC1920x1080, AVAssetExportPreset1920x1080]
        case .original: return [AVAssetExportPresetHEVCHighestQuality, AVAssetExportPresetHighestQuality]
        }
    }
    /// Débit moyen visé (vidéo + son), d'après la taille de la vidéo source
    func bitrate(longSide: Int) -> Double {
        switch self {
        case .hd720: return longSide >= 1200 ? 4_000_000 : 2_500_000
        case .fullHD: return longSide >= 1900 ? 7_500_000 : longSide >= 1200 ? 4_500_000 : 2_500_000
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
    static func worthIt(_ it: MediaItem) -> Bool { !done.contains(it.id) && !it.isProtected && it.isVideo && it.duration > 3 && it.size - estimate(it) > 40_000_000 }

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

    final class IdBox: @unchecked Sendable { var id: String? }

    /// Compresse la vidéo, enregistre la copie dans Photos (même date, même lieu) et renvoie sa taille réelle.
    /// L'original n'est pas touché : c'est à l'utilisateur de le mettre à la corbeille.
    static func compress(_ it: MediaItem, quality: CompressQuality = .current, canceller: CompressCanceller? = nil,
                         progress: @escaping @MainActor (Double) -> Void) async throws -> (size: Int64, newId: String?) {
        let opts = PHVideoRequestOptions()
        opts.isNetworkAccessAllowed = true
        opts.deliveryMode = .highQualityFormat
        opts.version = .current
        let source: AVAsset = try await withCheckedThrowingContinuation { c in
            PHImageManager.default().requestAVAsset(forVideo: it.asset, options: opts) { a, _, _ in
                if let a { c.resume(returning: a) } else { c.resume(throwing: CompressError.load) }
            }
        }
        if canceller?.cancelled == true { throw CompressError.cancelled }
        let presetName = await preset(for: source, quality: quality)
        guard let ex = AVAssetExportSession(asset: source, presetName: presetName) else { throw CompressError.export("préréglage indisponible") }
        let out = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mov")
        defer { try? FileManager.default.removeItem(at: out) }   // fichier temporaire toujours nettoyé
        ex.outputURL = out
        ex.outputFileType = .mov
        ex.shouldOptimizeForNetworkUse = false
        canceller?.attach(ex)

        let poll = Task { @MainActor in
            while !Task.isCancelled {
                progress(Double(ex.progress))
                try? await Task.sleep(for: .milliseconds(150))
            }
        }
        await ex.export()
        poll.cancel()
        if ex.status == .cancelled || canceller?.cancelled == true { throw CompressError.cancelled }
        guard ex.status == .completed, FileManager.default.fileExists(atPath: out.path) else {
            throw CompressError.export(ex.error?.localizedDescription ?? "inconnue")
        }
        let newSize = ((try? FileManager.default.attributesOfItem(atPath: out.path)[.size]) as? NSNumber)?.int64Value ?? 0
        guard newSize > 0, Double(newSize) < Double(it.size) * 0.85 else { throw CompressError.notWorth }
        let original = it.asset
        let box = IdBox()
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let r = PHAssetCreationRequest.forAsset()
                let o = PHAssetResourceCreationOptions()
                o.shouldMoveFile = false   // copie : le fichier temporaire est supprimé par le defer
                r.addResource(with: .video, fileURL: out, options: o)
                r.creationDate = original.creationDate
                r.location = original.location
                r.isFavorite = original.isFavorite
                box.id = r.placeholderForCreatedAsset?.localIdentifier
            }
        } catch {
            throw CompressError.save
        }
        // On ne valide que si la copie existe vraiment dans Photos
        guard let newId = box.id, PHAsset.fetchAssets(withLocalIdentifiers: [newId], options: nil).count == 1 else { throw CompressError.save }
        await progress(1)
        return (newSize, newId)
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
    @AppStorage("compressQuality") private var qualityRaw = CompressQuality.fullHD.rawValue
    private var quality: CompressQuality { CompressQuality(rawValue: qualityRaw) ?? .fullHD }

    var body: some View {
        VStack(spacing: 20) {
            Capsule().fill(.secondary.opacity(0.4)).frame(width: 40, height: 5).padding(.top, 8)
            AssetImage(asset: item.asset, target: CGSize(width: 220, height: 220))
                .frame(width: 130, height: 130).clipShape(RoundedRectangle(cornerRadius: 22))
                .overlay(alignment: .bottomTrailing) {
                    Text(Fmt.duration(item.duration)).font(.caption2.bold()).padding(.horizontal, 6).padding(.vertical, 3)
                        .background(.black.opacity(0.6), in: Capsule()).padding(6)
                }
            if let result {
                Image(systemName: "checkmark.seal.fill").font(.system(size: 44)).foregroundStyle(.triAccent)
                    .symbolEffect(.bounce, value: result)
                HStack(spacing: 10) {
                    Text(Fmt.size(item.size)).strikethrough().foregroundStyle(.secondary)
                    Image(systemName: "arrow.right")
                    Text(Fmt.size(result)).foregroundStyle(.triAccent)
                }
                .font(.title2.bold())
                Text("La version compressée est dans ta galerie (même date, même lieu). L'original est dans ta corbeille : supprime-le pour gagner \(Fmt.size(item.size - result)).")
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal, 24)
                Spacer()
                bigButton("Continuer", color: .white, fg: .black) { onDone?(); dismiss() }
            } else {
                VStack(spacing: 6) {
                    Text("Compresser cette vidéo").font(.title3.bold())
                    HStack(spacing: 10) {
                        Text(Fmt.size(item.size))
                        Image(systemName: "arrow.right").foregroundStyle(.secondary)
                        Text("≈ \(Fmt.size(Compressor.estimate(item, quality: quality)))").foregroundStyle(.triAccent)
                            .contentTransition(.numericText())
                    }
                    .font(.headline)
                    Text("\(item.resolution) · taille finale estimée").font(.caption).foregroundStyle(.triText2)
                }
                QualityPicker(qualityRaw: $qualityRaw).disabled(running).padding(.horizontal, 24)
                Text("L'original va dans ta corbeille seulement une fois la copie enregistrée. Tu décides ensuite.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal, 24)
                if let error {
                    Text(error).font(.footnote).foregroundStyle(.orange).multilineTextAlignment(.center).padding(.horizontal, 24)
                }
                Spacer()
                if running {
                    VStack(spacing: 8) {
                        ProgressView(value: progress).tint(.triAccent)
                        Text("Compression… \(Int(progress * 100)) % — garde l'app ouverte").font(.footnote).foregroundStyle(.secondary)
                        Button("Annuler", role: .cancel) { canceller?.cancel() }.padding(.top, 6)
                    }
                    .padding(.horizontal, 24).padding(.bottom, 24)
                } else {
                    bigButton("Compresser", color: .triAccent, fg: .black) { start() }
                }
            }
        }
        .interactiveDismissDisabled(running)
        .onAppear { if autoStart { start() } }
    }

    private func bigButton(_ t: String, color: Color, fg: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(t).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 18)
                .background(color, in: RoundedRectangle(cornerRadius: 18)).foregroundStyle(fg)
        }
        .padding(.horizontal, 24).padding(.bottom, 20)
    }

    private func start() {
        guard !running else { return }
        running = true; error = nil; progress = 0
        let previousIdle = UIApplication.shared.isIdleTimerDisabled
        UIApplication.shared.isIdleTimerDisabled = true
        let c = CompressCanceller()
        canceller = c
        let q = quality
        Task {
            defer {
                running = false
                canceller = nil
                UIApplication.shared.isIdleTimerDisabled = previousIdle
            }
            do {
                let r = try await Compressor.compress(item, quality: q, canceller: c) { p in progress = p }
                let size = r.size
                lib.markCompressed(r.newId)
                lib.decide(item, .delete)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                withAnimation(.spring) { result = size }
            } catch {
                self.error = error.localizedDescription
                UINotificationFeedbackGenerator().notificationOccurred(.error)
            }
        }
    }
}

struct QualityPicker: View {
    @Binding var qualityRaw: String
    var body: some View {
        let q = CompressQuality(rawValue: qualityRaw) ?? .fullHD
        VStack(spacing: 8) {
            Picker("Qualité", selection: $qualityRaw) {
                ForEach(CompressQuality.allCases) { Text($0.title).tag($0.rawValue) }
            }
            .pickerStyle(.segmented)
            Text(q.detail).font(.caption).foregroundStyle(.triText2).multilineTextAlignment(.center)
        }
    }
}

// MARK: - Compresser plusieurs vidéos d'un coup

struct CompressAllView: View {
    @Environment(Library.self) private var lib
    @Environment(\.dismiss) private var dismiss
    @State private var videos: [MediaItem] = []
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

    private var gain: Int64 {
        videos.filter { selection.contains($0.id) }.reduce(0) { $0 + max(0, $1.size - Compressor.estimate($1, quality: quality)) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if let freed {
                    SuccessView(bytes: freed) { dismiss() }
                } else if running || finished {
                    progressView
                } else if videos.isEmpty {
                    ContentUnavailableView("Rien à compresser", systemImage: "wand.and.stars",
                                           description: Text("Tes vidéos sont déjà légères."))
                } else {
                    picker
                }
            }
            .navigationTitle("Compresser les vidéos")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !running { Button("Fermer") { dismiss() } }
                }
            }
        }
        .interactiveDismissDisabled(running)
        .onAppear {
            guard videos.isEmpty else { return }
            videos = lib.compressible
            selection = Set(videos.map(\.id))
        }
    }

    private var picker: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(spacing: 6) {
                    Text("≈ \(Fmt.size(gain))").font(.system(size: 46, weight: .heavy, design: .rounded))
                        .foregroundStyle(LinearGradient(colors: [.blue, .cyan], startPoint: .leading, endPoint: .trailing))
                        .contentTransition(.numericText()).animation(.snappy, value: gain)
                    Text("gain estimé en compressant \(Fmt.count(selection.count)) vidéos").font(.subheadline).foregroundStyle(.secondary)
                    QualityPicker(qualityRaw: $qualityRaw).padding(.horizontal, 20).padding(.top, 8)
                    Text("Full HD : parfait pour Insta, TikTok et ton écran. Même date, même lieu. Tes favoris ⭐ ne sont jamais compressés. Les originaux vont dans ta corbeille, c'est toi qui les supprimes à la fin.")
                        .font(.footnote).foregroundStyle(.tertiary).multilineTextAlignment(.center).padding(.horizontal, 24).padding(.top, 2)
                }
                .padding(.vertical, 16)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 3), spacing: 3) {
                    ForEach(videos) { v in
                        let on = selection.contains(v.id)
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            if on { selection.remove(v.id) } else { selection.insert(v.id) }
                        } label: {
                            Color.clear.aspectRatio(1, contentMode: .fit)
                                .overlay(AssetImage(asset: v.asset, target: CGSize(width: 130, height: 130)))
                                .clipped()
                                .opacity(on ? 1 : 0.45)
                                .overlay(alignment: .bottomLeading) {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text("\(Fmt.size(v.size)) → ≈\(Fmt.size(Compressor.estimate(v, quality: quality)))").font(.caption2.bold())
                                        Text(Fmt.duration(v.duration)).font(.caption2)
                                    }
                                    .padding(6).frame(maxWidth: .infinity, alignment: .leading)
                                    .background(LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom))
                                }
                                .overlay(alignment: .topTrailing) {
                                    Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3)
                                        .symbolRenderingMode(.palette).foregroundStyle(.white, on ? Color.blue : Color.black.opacity(0.3)).padding(5)
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }
                Color.clear.frame(height: 130)
            }
            VStack(spacing: 8) {
                Button { Task { await run() } } label: {
                    Label("Compresser \(Fmt.count(selection.count)) vidéos", systemImage: "wand.and.stars").font(.headline)
                        .frame(maxWidth: .infinity).padding(.vertical, 18)
                        .background(selection.isEmpty ? Color(white: 0.2) : Color.blue, in: RoundedRectangle(cornerRadius: 18))
                        .foregroundStyle(.white)
                }
                .disabled(selection.isEmpty)
                Text("Garde l'app ouverte et l'iPhone branché pendant la compression.").font(.caption2).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16).padding(.vertical, 12).background(.ultraThinMaterial)
        }
    }

    private var progressView: some View {
        VStack(spacing: 22) {
            Spacer()
            ZStack {
                Circle().stroke(Color.triSurface2, lineWidth: 14)
                Circle().trim(from: 0, to: overall).stroke(LinearGradient(colors: [.blue, .cyan], startPoint: .top, endPoint: .bottom), style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(-90)).animation(.easeInOut, value: overall)
                VStack(spacing: 4) {
                    Text(finished ? "Terminé" : "\(min(current + 1, total)) / \(total)").font(.title.bold()).contentTransition(.numericText())
                    Text("\(Fmt.size(saved)) gagnés").font(.subheadline).foregroundStyle(.secondary).contentTransition(.numericText())
                }
            }
            .frame(width: 200, height: 200)
            if failures > 0 {
                Text("\(failures) vidéo(s) ignorée(s) : déjà légères ou illisibles.").font(.footnote).foregroundStyle(.orange)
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
                    Button("Fermer") { dismiss() }.buttonStyle(.borderedProminent).controlSize(.large).padding(.bottom, 30)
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
                lib.markCompressed(r.newId)
                lib.decide(v, .delete)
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
        let r = await lib.delete(originals)
        deleting = false
        if r.ok { withAnimation(.spring) { freed = r.bytes } }
    }
}

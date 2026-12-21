import SwiftUI
import Photos
import AVFoundation

// MARK: - Compression vidéo (100 % sur l'iPhone)

enum CompressError: LocalizedError {
    case load, export(String), notWorth, save
    var errorDescription: String? {
        switch self {
        case .load: return "Impossible de lire cette vidéo (elle est peut-être seulement sur iCloud et le réseau est coupé)."
        case .export(let m): return "La compression a échoué : \(m)"
        case .notWorth: return "Cette vidéo est déjà bien compressée : on ne gagnerait presque rien. Elle n'a pas été modifiée."
        case .save: return "Impossible d'enregistrer la vidéo compressée."
        }
    }
}

enum Compressor {
    /// Une vidéo vaut la peine d'être compressée si on gagne au moins ~40 Mo
    static func worthIt(_ it: MediaItem) -> Bool { it.isVideo && it.duration > 3 && it.size - estimate(it) > 40_000_000 }

    /// Débit visé en Full HD HEVC (~ 7 Mbit/s vidéo + son)
    static func estimate(_ it: MediaItem) -> Int64 {
        let long = max(it.asset.pixelWidth, it.asset.pixelHeight)
        let bps: Double = long >= 1900 ? 7_500_000 : long >= 1200 ? 4_500_000 : 2_500_000
        let est = Int64(it.duration * bps / 8)
        return min(est, Int64(Double(it.size) * 0.9))
    }

    static func preset(for asset: AVAsset) async -> String {
        let presets = await withCheckedContinuation { (c: CheckedContinuation<[String], Never>) in
            AVAssetExportSession.determineCompatibility(ofExportPreset: AVAssetExportPresetHEVC1920x1080, with: asset, outputFileType: .mov) { ok in
                c.resume(returning: ok ? [AVAssetExportPresetHEVC1920x1080] : [])
            }
        }
        return presets.first ?? AVAssetExportPreset1920x1080
    }

    /// Compresse la vidéo, enregistre la copie dans Photos (même date, même lieu) et renvoie sa taille.
    /// L'original n'est pas touché : c'est à l'utilisateur de le mettre à la corbeille.
    static func compress(_ it: MediaItem, progress: @escaping @MainActor (Double) -> Void) async throws -> Int64 {
        let opts = PHVideoRequestOptions()
        opts.isNetworkAccessAllowed = true
        opts.deliveryMode = .highQualityFormat
        opts.version = .current
        let source: AVAsset = try await withCheckedThrowingContinuation { c in
            PHImageManager.default().requestAVAsset(forVideo: it.asset, options: opts) { a, _, _ in
                if let a { c.resume(returning: a) } else { c.resume(throwing: CompressError.load) }
            }
        }
        let presetName = await preset(for: source)
        guard let ex = AVAssetExportSession(asset: source, presetName: presetName) else { throw CompressError.export("préréglage indisponible") }
        let out = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mov")
        ex.outputURL = out
        ex.outputFileType = .mov
        ex.shouldOptimizeForNetworkUse = false

        let poll = Task { @MainActor in
            while !Task.isCancelled {
                progress(Double(ex.progress))
                try? await Task.sleep(for: .milliseconds(150))
            }
        }
        await ex.export()
        poll.cancel()
        guard ex.status == .completed else {
            try? FileManager.default.removeItem(at: out)
            throw CompressError.export(ex.error?.localizedDescription ?? "inconnue")
        }
        let newSize = ((try? FileManager.default.attributesOfItem(atPath: out.path)[.size]) as? NSNumber)?.int64Value ?? 0
        guard newSize > 0, Double(newSize) < Double(it.size) * 0.85 else {
            try? FileManager.default.removeItem(at: out)
            throw CompressError.notWorth
        }
        let original = it.asset
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let r = PHAssetCreationRequest.forAsset()
                let o = PHAssetResourceCreationOptions()
                o.shouldMoveFile = true
                r.addResource(with: .video, fileURL: out, options: o)
                r.creationDate = original.creationDate
                r.location = original.location
                r.isFavorite = original.isFavorite
            }
        } catch {
            try? FileManager.default.removeItem(at: out)
            throw CompressError.save
        }
        await progress(1)
        return newSize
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
                Image(systemName: "checkmark.seal.fill").font(.system(size: 44)).foregroundStyle(.green)
                    .symbolEffect(.bounce, value: result)
                HStack(spacing: 10) {
                    Text(Fmt.size(item.size)).strikethrough().foregroundStyle(.secondary)
                    Image(systemName: "arrow.right")
                    Text(Fmt.size(result)).foregroundStyle(.green)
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
                        Text("≈ \(Fmt.size(Compressor.estimate(item)))").foregroundStyle(.green)
                    }
                    .font(.headline)
                }
                Text("Qualité Full HD 1080p : parfaite sur téléphone, et beaucoup plus légère. L'original va dans ta corbeille, tu décides ensuite.")
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal, 24)
                if let error {
                    Text(error).font(.footnote).foregroundStyle(.orange).multilineTextAlignment(.center).padding(.horizontal, 24)
                }
                Spacer()
                if running {
                    VStack(spacing: 8) {
                        ProgressView(value: progress).tint(.green)
                        Text("Compression… \(Int(progress * 100)) % — garde l'app ouverte").font(.footnote).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 24).padding(.bottom, 30)
                } else {
                    bigButton("Compresser", color: .green, fg: .black) { start() }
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
        UIApplication.shared.isIdleTimerDisabled = true
        Task {
            do {
                let size = try await Compressor.compress(item) { p in progress = p }
                lib.decide(item, .delete)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                withAnimation(.spring) { result = size }
            } catch {
                self.error = error.localizedDescription
                UINotificationFeedbackGenerator().notificationOccurred(.error)
            }
            running = false
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }
}

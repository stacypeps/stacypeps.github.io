import SwiftUI
import Photos
import PhotosUI

// MARK: - Live Photos : garder l'image, jeter le mouvement

enum Stills {
    /// Recopie le fichier photo tel quel, octet pour octet : l'image ne perd rien, seul le petit film disparaît.
    static func make(_ it: MediaItem, canceller: CompressCanceller) async throws -> (size: Int64, newId: String?) {
        guard let photo = PHAssetResource.assetResources(for: it.asset).first(where: { $0.type == .photo }) else { throw CompressError.load }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "." + ((photo.originalFilename as NSString).pathExtension))
        defer { try? FileManager.default.removeItem(at: url) }
        try await fetch(photo, to: url, canceller: canceller)
        let size = Compressor.fileSize(url)
        guard size > 0 else { throw CompressError.load }
        return (size, try await Compressor.saveCopy(of: it.asset, file: url, as: .photo, name: photo.originalFilename))
    }

    /// Télécharge depuis iCloud s'il le faut, sans jamais attendre pour toujours : ni après « Arrêter », ni si iCloud se tait
    private static func fetch(_ r: PHAssetResource, to url: URL, canceller: CompressCanceller) async throws {
        let alive = Compressor.Pulse(), once = Once(), o = PHAssetResourceRequestOptions()
        o.isNetworkAccessAllowed = true
        o.progressHandler = { alive.beat($0) }
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            PHAssetResourceManager.default().writeData(for: r, toFile: url, options: o) { e in
                guard once.first() else { try? FileManager.default.removeItem(at: url); return }   // arrivé trop tard
                if e == nil { c.resume() } else { c.resume(throwing: CompressError.load) }
            }
            Task.detached {
                while !once.done {
                    try? await Task.sleep(for: .milliseconds(300))
                    let late = alive.silence > 45
                    if canceller.cancelled || late, once.first() { c.resume(throwing: late ? CompressError.cloud : CompressError.cancelled) }
                }
            }
        }
    }
    private final class Once: @unchecked Sendable {
        private let lock = NSLock()
        private var used = false
        var done: Bool { lock.withLock { used } }
        func first() -> Bool { lock.withLock { defer { used = true }; return !used } }
    }
}

struct LiveView: View {
    var preselected: Set<String> = []
    @Environment(Library.self) private var lib
    @Environment(\.dismiss) private var dismiss
    @State private var items: [MediaItem] = []
    @State private var selection: Set<String> = []
    @State private var running = false
    @State private var stop = false
    @State private var canceller = CompressCanceller()
    @State private var done = 0
    @State private var total = 0
    @State private var saved: Int64 = 0
    @State private var originals: Set<String> = []
    @State private var failures = 0
    @State private var finished = false
    @State private var todo: [MediaItem] = []
    private var before: Int64 { items.filter { originals.contains($0.id) }.reduce(0) { $0 + $1.size } }
    @State private var deleting = false
    @State private var freed: Int64?

    var body: some View {
        NavigationStack {
            Group {
                if let freed { SuccessView(bytes: freed) { dismiss() } }
                else if running || finished { progress }
                else if items.isEmpty {
                    TriEmpty(title: "Aucune Live Photo", text: "Les favorites et celles que tu as modifiées ne sont pas proposées.")
                } else {
                    PickGridScreen(title: "Live Photos", items: items, selection: $selection, kind: .circle, weight: \.motion,
                                   hint: "Entoure celles dont l'image suffit : seul le petit film disparaît. Appui long pour revoir le mouvement.",
                                   commitTitle: "Garder l'image seule") { Task { await run() } }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).background(TableBackground())
            .navigationTitle("Live Photos").navigationBarTitleDisplayMode(.inline)
            .toolbar { if !running { TriClose { dismiss() } } }
        }
        .interactiveDismissDisabled(running)
        .onAppear {
            guard items.isEmpty else { return }
            items = lib.queue(for: Category.live)
            selection = preselected.intersection(items.map(\.id))
        }
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: 14) {
            Spacer()
            if finished { BigSize(bytes: saved, size: 128) } else { BigPercent(value: Double(done) / Double(max(total, 1))) }
            Text(finished ? "à gagner, une fois les originaux supprimés" : "Photo \(min(done + 1, total)) sur \(total)").font(.title3.bold())
            TriProgress(value: finished ? 1 : Double(done) / Double(max(total, 1)), items: todo).frame(height: 84)
            if finished, !originals.isEmpty {
                Receipt(rows: [(Fmt.items(originals.count, "Live Photo", "Live Photos"), Fmt.size(before)),
                               (Fmt.items(originals.count, "image fixe", "images fixes"), Fmt.size(before - saved)),
                               ("Gain réel", Fmt.size(saved))])
            }
            if failures > 0 { Text("\(Fmt.items(failures, "photo laissée telle quelle : illisible ou seulement sur iCloud.", "photos laissées telles quelles : illisibles ou seulement sur iCloud."))").font(.footnote).foregroundStyle(.triDanger) }
            Spacer()
            if !finished {
                TriSecondaryButton(title: "Arrêter") { stop = true; canceller.cancel() }.disabled(stop)
            } else if originals.isEmpty {
                TriPrimaryButton(title: "Fermer") { dismiss() }
            } else {
                Text("Les photos fixes sont dans ta galerie, même date, même lieu, mêmes albums. Les Live Photos d'origine attendent dans la corbeille de Tri.")
                    .font(.footnote).foregroundStyle(.triText2)
                TriPrimaryButton(title: "Supprimer \(Fmt.items(originals.count, "original", "originaux"))", color: TriTheme.danger, busy: deleting) {
                    Task {
                        deleting = true
                        let before = lib.netFreed, r = await lib.delete(originals)
                        deleting = false
                        if r.ok { withAnimation(.spring) { freed = lib.netFreed - before } }   // copies déduites
                    }
                }
                TriSecondaryButton(title: "Plus tard") { dismiss() }.disabled(deleting)
            }
        }
        .padding(.horizontal, TriTheme.margin).padding(.bottom, 12)
    }

    private func run() async {
        todo = items.filter { selection.contains($0.id) }
        total = todo.count; running = true
        let c = canceller
        // Quatre à la fois : presque tout le temps passe à attendre iCloud
        await withTaskGroup(of: (MediaItem, (size: Int64, newId: String?)?).self) { group in
            var rest = todo.makeIterator()
            @MainActor func add() { if !stop, let it = rest.next() { group.addTask { (it, try? await Stills.make(it, canceller: c)) } } }
            for _ in 0..<4 { add() }
            while let (it, r) = await group.next() {
                if let r {
                    lib.replace(it, by: r)
                    originals.insert(it.id)
                    withAnimation { saved += it.size - r.size }
                } else if !stop { failures += 1 }
                withAnimation { done += 1 }
                add()
            }
        }
        running = false
        withAnimation { finished = true }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

/// Rejoue le mouvement d'une Live Photo
struct LivePlayer: UIViewRepresentable {
    let asset: PHAsset
    func makeUIView(context: Context) -> PHLivePhotoView {
        let v = PHLivePhotoView()
        v.contentMode = .scaleAspectFit
        let o = PHLivePhotoRequestOptions()
        o.deliveryMode = .highQualityFormat; o.isNetworkAccessAllowed = true
        PHImageManager.default().requestLivePhoto(for: asset, targetSize: CGSize(width: 1200, height: 1600), contentMode: .aspectFit, options: o) { [weak v] live, _ in
            guard let v, let live else { return }
            v.livePhoto = live
            v.startPlayback(with: .full)
        }
        return v
    }
    func updateUIView(_ v: PHLivePhotoView, context: Context) {}
}

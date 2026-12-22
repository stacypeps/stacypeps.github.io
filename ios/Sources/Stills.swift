import SwiftUI
import Photos
import PhotosUI

// MARK: - Live Photos : garder l'image, jeter le mouvement

enum Stills {
    /// Recopie le fichier photo tel quel, octet pour octet : l'image ne perd rien, seul le petit film disparaît.
    static func make(_ it: MediaItem) async throws -> (size: Int64, newId: String?) {
        guard let photo = PHAssetResource.assetResources(for: it.asset).first(where: { $0.type == .photo }) else { throw CompressError.load }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "." + ((photo.originalFilename as NSString).pathExtension))
        defer { try? FileManager.default.removeItem(at: url) }
        let o = PHAssetResourceRequestOptions()
        o.isNetworkAccessAllowed = true
        do { try await PHAssetResourceManager.default().writeData(for: photo, toFile: url, options: o) } catch { throw CompressError.load }
        let size = Compressor.fileSize(url)
        guard size > 0 else { throw CompressError.load }
        return (size, try await Compressor.saveCopy(of: it.asset, file: url, as: .photo, name: photo.originalFilename))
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
    @State private var done = 0
    @State private var total = 0
    @State private var saved: Int64 = 0
    @State private var originals: Set<String> = []
    @State private var failures = 0
    @State private var finished = false
    @State private var deleting = false
    @State private var freed: Int64?

    var body: some View {
        NavigationStack {
            Group {
                if let freed { SuccessView(bytes: freed) { dismiss() } }
                else if running || finished { progress }
                else if items.isEmpty {
                    ContentUnavailableView("Aucune Live Photo", systemImage: "livephoto", description: Text("Les favorites et celles que tu as modifiées ne sont pas proposées."))
                } else {
                    PickGridScreen(title: "Live Photos", items: items, selection: $selection, kind: .circle, weight: \.motion,
                                   hint: "Entoure celles dont l'image suffit. La photo reste exactement la même, son petit film et son son disparaissent. Appui long pour revoir le mouvement.",
                                   commitTitle: "Garder l'image seule") { Task { await run() } }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).background(TableBackground())
            .navigationTitle("Live Photos").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { if !running { Button("Fermer") { dismiss() } } } }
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
            BigSize(bytes: saved, size: 128)
            Text(finished ? "à gagner, une fois les originaux supprimés" : "à gagner. Photo \(min(done + 1, total)) sur \(total)").font(.title3.bold())
            GeometryReader { g in FilmBase().frame(width: max(26, g.size.width * (finished ? 1 : Double(done) / Double(max(total, 1))))) }.frame(height: 48)
            if failures > 0 { Text("\(Fmt.items(failures, "photo laissée telle quelle : illisible ou seulement sur iCloud.", "photos laissées telles quelles : illisibles ou seulement sur iCloud."))").font(.footnote).foregroundStyle(.triDanger) }
            Spacer()
            if !finished {
                Button("Arrêter") { stop = true }.disabled(stop).frame(maxWidth: .infinity, minHeight: 44)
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
        let todo = items.filter { selection.contains($0.id) }
        total = todo.count; running = true
        for it in todo where !stop {
            do {
                let r = try await Stills.make(it)
                lib.replace(it, by: r)
                originals.insert(it.id)
                withAnimation { saved += it.size - r.size }
            } catch { failures += 1 }
            withAnimation { done += 1 }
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

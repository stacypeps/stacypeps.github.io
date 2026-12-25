import SwiftUI
import Photos

// MARK: - Ranger dans un album de Photos

struct AlbumRow: Identifiable {
    let album: PHAssetCollection
    let title: String
    let count: Int
    let cover: PHAsset?
    var id: String { album.localIdentifier }
}

enum Albums {
    /// Albums créés par l'utilisateur, le plus rempli d'abord
    static func all() -> [AlbumRow] {
        var out: [AlbumRow] = []
        PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: nil).enumerateObjects { c, _, _ in
            guard c.canPerform(.addContent) else { return }
            let assets = PHAsset.fetchAssets(in: c, options: nil)
            out.append(AlbumRow(album: c, title: c.localizedTitle ?? "Sans nom", count: assets.count, cover: assets.lastObject))
        }
        return out.sorted { $0.count > $1.count }
    }
    static func find(_ id: String) -> PHAssetCollection? {
        id.isEmpty ? nil : PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [id], options: nil).firstObject
    }
    static func contains(_ album: PHAssetCollection, _ asset: PHAsset) -> Bool {
        var found = false
        PHAssetCollection.fetchAssetCollectionsContaining(asset, with: .album, options: nil).enumerateObjects { c, _, stop in
            if c.localIdentifier == album.localIdentifier { found = true; stop.pointee = true }
        }
        return found
    }
    static func add(_ asset: PHAsset, to album: PHAssetCollection) async -> Bool {
        (try? await PHPhotoLibrary.shared().performChanges { PHAssetCollectionChangeRequest(for: album)?.addAssets([asset] as NSArray) }) != nil
    }
    /// Sort la photo de l'album ; elle reste dans la galerie
    static func remove(_ asset: PHAsset, from album: PHAssetCollection) async {
        try? await PHPhotoLibrary.shared().performChanges { PHAssetCollectionChangeRequest(for: album)?.removeAssets([asset] as NSArray) }
    }
    static func create(_ title: String) async -> PHAssetCollection? {
        let box = Compressor.IdBox()
        do {
            try await PHPhotoLibrary.shared().performChanges {
                box.id = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: title).placeholderForCreatedAssetCollection.localIdentifier
            }
        } catch { return nil }
        return box.id.flatMap(find)
    }
}

struct AlbumPicker: View {
    let choose: (PHAssetCollection) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var rows: [AlbumRow]?
    @State private var name = ""
    @State private var failed = false
    @FocusState private var typing: Bool
    private var cleanName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 10) {
                        TextField("Nouvel album", text: $name).focused($typing).submitLabel(.done).onSubmit(create)
                            .padding(.horizontal, 14).frame(minHeight: 50).background(TriTheme.surface2, in: RoundedRectangle(cornerRadius: TriTheme.radius))
                        Button(action: create) {
                            Text("Créer").font(.headline).padding(.horizontal, 18).frame(minHeight: 50)
                                .background(cleanName.isEmpty ? TriTheme.surface2 : TriTheme.text).foregroundStyle(cleanName.isEmpty ? TriTheme.text2 : TriTheme.onColor)
                        }
                        .buttonStyle(PressStyle()).disabled(cleanName.isEmpty)
                    }
                    .padding(.vertical, 16)
                    ForEach(rows ?? []) { r in
                        Button { pick(r.album) } label: {
                            HStack(spacing: 14) {
                                Color.clear.frame(width: 56, height: 56)
                                    .overlay { if let c = r.cover { AssetImage(asset: c, target: CGSize(width: 56, height: 56)) } else { TriTheme.surface2 } }
                                    .clipped()
                                Text(r.title).font(.headline).lineLimit(2).multilineTextAlignment(.leading)
                                Spacer()
                                Text(Fmt.count(r.count)).font(.edge).foregroundStyle(.triText2)
                            }
                            .padding(.vertical, 10).frame(maxWidth: .infinity).contentShape(Rectangle())
                            .overlay(alignment: .top) { Rule() }
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityLabel("\(r.title), \(Fmt.items(r.count))")
                    }
                    if rows?.isEmpty == true {
                        Text("Tu n'as pas encore d'album. Donne un nom au premier.").font(.subheadline).foregroundStyle(.triText2)
                    }
                }
                .foregroundStyle(TriTheme.text)
                .padding(.horizontal, TriTheme.margin)
            }
            .background(TableBackground())
            .navigationTitle("Ranger dans un album").navigationBarTitleDisplayMode(.inline)
            .toolbar { TriClose { dismiss() } }
            .alert("Album non créé", isPresented: $failed) { Button("OK") {} } message: { Text("iOS a refusé. Vérifie que Bazarde a l'accès complet à tes photos.") }
        }
        .task { rows = await Task.detached(priority: .userInitiated) { Albums.all() }.value }
    }

    private func pick(_ a: PHAssetCollection) { dismiss(); choose(a) }
    private func create() {
        let n = cleanName
        guard !n.isEmpty else { return }
        name = ""; typing = false
        Task { if let a = await Albums.create(n) { pick(a) } else { failed = true; name = n } }
    }
}

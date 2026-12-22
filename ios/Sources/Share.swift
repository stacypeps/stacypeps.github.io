import SwiftUI
import Photos
import AVFoundation
import ImageIO

// MARK: - Partager l'original, avec ou sans le lieu

enum SharePrep {
    enum Failure: Error { case unavailable, place }
    static let folder = FileManager.default.temporaryDirectory.appendingPathComponent("partage", isDirectory: true)

    /// Copie temporaire du fichier d'origine (ou de la version retouchée)
    static func file(for asset: PHAsset, keepPlace: Bool) async throws -> URL {
        clean()   // une copie peut rester si l'app a été fermée pendant un partage
        let all = PHAssetResource.assetResources(for: asset)
        let wanted: [PHAssetResourceType] = asset.mediaType == .video ? [.fullSizeVideo, .video] : [.fullSizePhoto, .photo]
        guard let r = wanted.lazy.compactMap({ t in all.first { $0.type == t } }).first else { throw Failure.unavailable }
        let dir = folder.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        // Une version retouchée s'appelle « FullRender » : on lui rend le nom de la photo
        let base = ((all.first { $0.type == .photo || $0.type == .video } ?? r).originalFilename as NSString).deletingPathExtension
        let ext = (r.originalFilename as NSString).pathExtension
        let raw = dir.appendingPathComponent(base).appendingPathExtension(ext)
        let o = PHAssetResourceRequestOptions()
        o.isNetworkAccessAllowed = true   // l'utilisateur a demandé ce fichier : il peut venir de son iCloud
        try await PHAssetResourceManager.default().writeData(for: r, toFile: raw, options: o)
        guard !keepPlace, asset.location != nil else { return raw }
        if asset.mediaType == .image, !hasPlace(raw) { return raw }   // lieu connu de Photos, absent du fichier
        let clean = dir.appendingPathComponent("sans-lieu", isDirectory: true)
        try FileManager.default.createDirectory(at: clean, withIntermediateDirectories: true)
        let out = clean.appendingPathComponent(base).appendingPathExtension(ext)
        if asset.mediaType == .video { try await stripVideo(raw, out) } else { try stripPhoto(raw, out) }
        return out
    }

    /// Retire la position sans réencoder l'image. Il faut redonner les métadonnées : sans elles, un JPEG perd sa date
    /// et son orientation, et un HEIC garde son lieu.
    static func stripPhoto(_ from: URL, _ to: URL) throws {
        guard let src = CGImageSourceCreateWithURL(from as CFURL, nil), let type = CGImageSourceGetType(src), let meta = CGImageSourceCopyMetadataAtIndex(src, 0, nil),
              let dst = CGImageDestinationCreateWithURL(to as CFURL, type, 1, nil),
              CGImageDestinationCopyImageSource(dst, src, [kCGImageDestinationMetadata: meta, kCGImageMetadataShouldExcludeGPS: true] as CFDictionary, nil),
              !hasPlace(to) else { throw Failure.place }   // dans le doute, on ne partage pas
    }
    static func hasPlace(_ url: URL) -> Bool {
        guard let s = CGImageSourceCreateWithURL(url as CFURL, nil), let p = CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any] else { return true }
        return p[kCGImagePropertyGPSDictionary] != nil
    }
    private static func stripVideo(_ from: URL, _ to: URL) async throws {
        guard let s = AVAssetExportSession(asset: AVURLAsset(url: from), presetName: AVAssetExportPresetPassthrough) else { throw Failure.place }
        let type: AVFileType = to.pathExtension.lowercased() == "mp4" ? .mp4 : .mov
        s.outputURL = to; s.outputFileType = type
        s.metadataItemFilter = .forSharing()   // le filtre d'Apple : retire le lieu et ce qui identifie
        await s.export()
        guard s.status == .completed else { throw Failure.place }
        let left = try await AVURLAsset(url: to).load(.metadata)
        guard AVMetadataItem.metadataItems(from: left, filteredByIdentifier: .quickTimeMetadataLocationISO6709).isEmpty else { throw Failure.place }
    }
    static func clean() { try? FileManager.default.removeItem(at: folder) }
}

private struct SharedFile: Identifiable { let url: URL; var id: URL { url } }

private struct ActivitySheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: [url], applicationActivities: nil) }
    func updateUIViewController(_ c: UIActivityViewController, context: Context) {}
}

private struct ShareFlow: ViewModifier {
    @Binding var item: MediaItem?
    @State private var asked: MediaItem?
    @State private var asking = false
    @State private var ready: SharedFile?
    @State private var busy = false
    @State private var problem: String?
    func body(content: Content) -> some View {
        content
            .onChange(of: item) { _, it in
                guard let it, !busy else { return }
                item = nil; asked = it
                if it.asset.location != nil { asking = true } else { prepare(it, keepPlace: true) }
            }
            .confirmationDialog("Le lieu est inscrit dans le fichier", isPresented: $asking, titleVisibility: .visible) {
                Button("Partager sans le lieu") { if let asked { prepare(asked, keepPlace: false) } }
                Button("Partager avec le lieu") { if let asked { prepare(asked, keepPlace: true) } }
            } message: { Text("La personne qui le reçoit pourrait voir où il a été pris.") }
            .sheet(item: $ready, onDismiss: SharePrep.clean) { ActivitySheet(url: $0.url).presentationDetents([.medium, .large]).ignoresSafeArea() }
            .alert("Partage impossible", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) { Button("OK") {} } message: { Text(problem ?? "") }
            .overlay { if busy { ProgressView().controlSize(.large).padding(24).background(TriTheme.background).accessibilityLabel("Préparation du fichier") } }
    }
    private func prepare(_ it: MediaItem, keepPlace: Bool) {
        busy = true
        Task {
            do { ready = SharedFile(url: try await SharePrep.file(for: it.asset, keepPlace: keepPlace)) }
            catch SharePrep.Failure.place { problem = "Le lieu n'a pas pu être retiré, donc rien n'a été partagé." }
            catch { problem = "Le fichier d'origine n'est pas disponible. S'il est sur iCloud, vérifie ta connexion." }
            busy = false
        }
    }
}
extension View {
    /// Donner un élément à `item` ouvre le partage
    func sharing(_ item: Binding<MediaItem?>) -> some View { modifier(ShareFlow(item: item)) }
}

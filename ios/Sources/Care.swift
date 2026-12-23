import Photos

// MARK: - Ce que l'utilisateur a écrit lui-même sur ses photos
// Étoiles, légende et mots-clés arrivent avec iOS 27 : une photo bien notée est protégée, une copie garde tout.

extension PHAsset {
    /// Favorite, ou notée 4 ou 5 étoiles dans Photos : Tri n'y touche jamais
    var isCherished: Bool {
        if isFavorite { return true }
        #if compiler(>=6.4)
        if #available(iOS 27, *) { return rating.rawValue >= 4 }
        #endif
        return false
    }
}

extension PHAssetResource {
    /// Taille du fichier ; `nil` si Photos ne la connaît pas.
    /// Avant iOS 27, aucune propriété publique : on lit « fileSize » (KVC), méthode largement utilisée.
    var bytes: Int64? {
        #if compiler(>=6.4)
        if #available(iOS 27, *), let s = dataSize { return Int64(s) }
        #endif
        return (value(forKey: "fileSize") as? NSNumber)?.int64Value
    }
}

/// Étoiles, légende, mots-clés et fuseau horaire à reporter sur une copie
struct Notes: Sendable, Equatable {
    var stars = 0, caption: String?, keywords: [String] = [], zone: TimeZone?

    init(_ a: PHAsset) {
        #if compiler(>=6.4)
        if #available(iOS 27, *) {
            let m = a.extendedMetadata
            stars = a.rating.rawValue; caption = m.caption; keywords = m.keywords
            if #available(iOS 27.3, *) { zone = m.timeZone }
        }
        #endif
    }

    func write(to r: PHAssetChangeRequest) {
        #if compiler(>=6.4)
        if #available(iOS 27, *) {
            if let s = PHAsset.Rating(rawValue: stars), s != .unset { r.rating = s }
            if let caption, !caption.isEmpty { r.caption = caption }
            for k in keywords { r.addKeyword(k) }
            if #available(iOS 27.3, *), let zone { r.timeZone = zone }
        }
        #endif
    }
}

// MARK: - Où est la place ?

enum Place {
    /// Taille des originaux présents sur l'iPhone. `nil` si rien n'est seulement sur iCloud : la question ne se pose pas.
    /// Rien n'est téléchargé. Au-delà des 200 plus lourds, le reste est estimé d'après eux.
    static func onPhone(_ items: [MediaItem]) async -> Int64? {
        let list = items.sorted { $0.size > $1.size }, checked = list.prefix(200)
        var here: Int64 = 0, seen: Int64 = 0, cloud = false
        for it in checked {
            if Task.isCancelled { return nil }
            seen += it.size
            if await isHere(it) { here += it.size } else { cloud = true }
        }
        guard cloud, seen > 0 else { return nil }
        let rest = list.dropFirst(200).reduce(Int64(0)) { $0 + $1.size }
        return here + Int64(Double(rest) * Double(here) / Double(seen))
    }

    private static func isHere(_ it: MediaItem) async -> Bool {
        if it.isVideo { return await !Compressor.onlyInCloud(it.asset) }
        let o = PHImageRequestOptions()
        o.isNetworkAccessAllowed = false; o.deliveryMode = .highQualityFormat; o.version = .current
        return await withCheckedContinuation { c in
            PHImageManager.default().requestImageDataAndOrientation(for: it.asset, options: o) { d, _, _, _ in c.resume(returning: d != nil) }
        }
    }
}

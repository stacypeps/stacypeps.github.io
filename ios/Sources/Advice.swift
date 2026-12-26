import Foundation
import Photos

// MARK: - Ce que Bazarde conseille : des groupes sans mélange, puis les gains en Go

extension ExpressGroup {
    /// Un élément n'apparaît que dans un groupe, le plus sûr. Seuls les groupes sûrs sont cochés.
    static func all(_ open: [MediaItem], _ m: Marks) -> [ExpressGroup] {
        func ago(_ days: Int) -> Date { Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? .distantPast }
        let month = ago(30), season = ago(90)
        var left = open.filter { !m.identity.contains($0.id) || m.duplicateExtras.contains($0.id) }, out: [ExpressGroup] = []
        func g(_ id: String, _ t: String, _ sub: String, sure: Bool = false, delicate: Bool = false, _ f: (MediaItem) -> Bool) {
            let l = left.filter(f)
            guard !l.isEmpty else { return }
            let taken = Set(l.map(\.id)); left.removeAll { taken.contains($0.id) }
            out.append(ExpressGroup(id: id, title: t, subtitle: sub, items: l.sorted { $0.size > $1.size }, preselected: sure, delicate: delicate))
        }
        g("dup", "Doublons exacts", "Copies identiques, une de chaque reste", sure: true) { m.duplicateExtras.contains($0.id) }
        g("void", "Captures noires ou vides", "Rien dessus, à part l'heure", sure: true) { m.voidShots.contains($0.id) }
        g("lock", "Captures par erreur", "Écran verrouillé ou écran d'accueil") { m.errorShots.contains($0.id) }
        g("copy", "Copies en plus petit", "Tu as la même en meilleure qualité") { m.copies.contains($0.id) }
        g("video", "Vidéos ratées", "Noires, floues, cachées ou sans rien qui bouge") { m.failedVideos.contains($0.id) }
        g("burst", "Rafales non choisies", "La photo choisie de chaque rafale reste") { m.burstExtras.contains($0.id) }
        g("blur", "Photos ratées", "Floues, noires, vides ou un doigt devant") { m.blurry.contains($0.id) }
        g("sim", "Presque identiques", "Prises à quelques secondes d'écart") { m.similarExtras.contains($0.id) }
        left.removeAll { m.spared.contains($0.id) }   // « Non, je les garde »
        g("short", "Vidéos très courtes", "Moins de 3 secondes") { $0.isShortVideo }
        g("rec", "Enregistrements d'écran", "Souvent très lourds") { $0.isScreenRecording }
        // Un tas de 6 000 captures décourage : une pile par genre, et le reste ensemble
        for (t, ids) in m.topics where t.isScreen && ids.count >= 12 {
            g("shots-" + t.id, "Vieilles captures : " + t.title.prefix(1).lowercased() + t.title.dropFirst(), t.isDelicate ? "Plus d'un mois, à regarder avant de jeter" : "Plus d'un mois", delicate: t.isDelicate) { $0.isScreenshot && $0.date < month && ids.contains($0.id) }
        }
        g("shots", "Autres vieilles captures", "Plus d'un mois") { $0.isScreenshot && $0.date < month }
        g("meme", "Mèmes et images avec texte", "Blagues, citations, affiches, plus d'un mois") { m.memes.contains($0.id) && $0.date < month }
        g("note", "Vieux prix et étiquettes", "Rayons, codes-barres, numéros, plus d'un mois") { m.notes.contains($0.id) && $0.date < month }
        g("paper", "Vieux papiers et photos d'écran", "Tickets, documents, tableaux de plus de 3 mois") { m.utility.contains($0.id) && $0.date < season }
        // Un vêtement à vendre, un colis, un produit : la photo a servi, elle est restée
        let half = ago(180), things = m.topics.filter(\.key.isObject).sorted { ($0.value.count, $1.key.id) > ($1.value.count, $0.key.id) }
        for (t, ids) in things where ids.intersection(m.objects).count >= 40 {
            g("thing-" + t.id, "Vieilles photos : " + t.title.prefix(1).lowercased() + t.title.dropFirst(), "Plus de 6 mois", delicate: true) { m.objects.contains($0.id) && ids.contains($0.id) && $0.date < half }
        }
        g("thing", "Vieilles photos d'objets", "Produits, colis, vêtements de plus de 6 mois", delicate: true) { m.objects.contains($0.id) && $0.date < half }
        g("saved", "Images et vidéos enregistrées", "Reçues ou téléchargées, plus d'un mois") { m.saved.contains($0.id) && $0.date < month }
        g("taste", "Ce que tu jettes d'habitude", "D'après tes choix et tes réponses") { m.disliked.contains($0.id) }
        return out.filter(\.preselected) + out.filter { !$0.preselected }.sorted { $0.bytes > $1.bytes }
    }
}

struct Advice: Identifiable {
    enum Way { case group(ExpressGroup), compress, live }
    let id: String
    let title: String
    let detail: String
    let items: [MediaItem]
    let gain: Int64
    let way: Way

    static func all(items: [MediaItem], marks: Marks, compressed: Set<String>) -> [Advice] {
        let groups = ExpressGroup.all(items, marks), taken = Set(groups.flatMap(\.items).map(\.id)), rest = items.filter { !taken.contains($0.id) }
        var out = groups.map { Advice(id: $0.id, title: $0.title, detail: $0.subtitle, items: $0.items, gain: $0.bytes, way: .group($0)) }
        let videos = rest.filter { Compressor.worthIt($0, done: compressed) }.map { ($0, $0.size - Compressor.estimate($0)) }.sorted { $0.1 > $1.1 }
        if !videos.isEmpty { out.append(Advice(id: "compress", title: "Compresser des vidéos", detail: "Tu les gardes toutes, en plus léger", items: videos.map(\.0), gain: videos.reduce(0) { $0 + $1.1 }, way: .compress)) }
        let live = rest.filter { $0.motion > 0 }.sorted { $0.motion > $1.motion }
        if !live.isEmpty { out.append(Advice(id: "live", title: "Alléger les Live Photos", detail: "La photo reste, son petit film disparaît", items: live, gain: live.reduce(0) { $0 + $1.motion }, way: .live)) }
        return out.filter { $0.gain > 0 }.sorted { $0.gain > $1.gain }
    }
}

/// D'où vient une image. iOS ne le dit pas : on se fie aux albums créés par les apps et aux noms de fichier, jamais comme une certitude.
enum Origin {
    private static let apps: Set<String> = ["whatsapp", "whatsapp business", "snapchat", "instagram", "messenger", "facebook", "telegram", "tiktok", "twitter", "viber", "signal", "pinterest", "reddit", "discord", "wechat", "download", "downloads", "téléchargements"]
    static func albums() -> [String: String] {
        var out: [String: String] = [:]
        PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil).enumerateObjects { c, _, _ in
            guard let t = c.localizedTitle, apps.contains(t.lowercased()) else { return }
            PHAsset.fetchAssets(in: c, options: nil).enumerateObjects { a, _, _ in out[a.localIdentifier] = t }
        }
        return out
    }
    /// Seulement des noms qu'aucun appareil photo ne donne
    static func looksSaved(_ name: String) -> Bool {
        let n = name.lowercased()
        return n.range(of: #"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-|whatsapp|telegram|snapchat|tiktok|instagram|facebook|messenger|^fb_img|^received_|^ssstik|^snaptik|^download|^telechargement|^unnamed|^images?[ (.\-_0-9]|^photo-output|-wa\d{4}|^[0-9]{12,}(_n|_o)?\."#, options: .regularExpression) != nil
    }
}

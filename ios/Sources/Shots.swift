import SwiftUI
import Photos
import Vision

// MARK: - Captures d'écran rangées par usage
// Le texte est lu sur l'iPhone puis oublié : on ne garde que le rangement et la dernière date lue.
// C'est un rangement, pas un verdict : seules les captures sans contenu sont signalées comme ratées, et toujours à vérifier.

enum ShotKind: String, Codable, CaseIterable, Identifiable {
    case missed, past, code, ticket, order, chat, text, picture
    var id: String { rawValue }
    var title: String {
        switch self {
        case .missed: return "Captures ratées"
        case .past: return "Date passée"
        case .code: return "Codes"
        case .ticket: return "Billets et rendez-vous"
        case .order: return "Achats et colis"
        case .chat: return "Conversations"
        case .text: return "Autres textes"
        case .picture: return "Sans texte"
        }
    }
    var subtitle: String {
        switch self {
        case .missed: return "Noires, vides ou prises par erreur"
        case .past: return "Billets et rendez-vous dont la dernière date lue est derrière nous"
        case .code: return "Codes de connexion ou de validation"
        case .ticket: return "Billets, réservations, rendez-vous"
        case .order: return "Commandes, livraisons, reçus"
        case .chat: return "Discussions"
        case .text: return "Pages, articles, réglages"
        case .picture: return "Images, jeux, vidéos"
        }
    }
}

struct ShotInfo: Codable, Equatable {
    let kind: ShotKind
    /// Dernière date complète (avec l'année) lue sur un billet
    var last: Date? = nil
    /// Pourquoi la capture semble ratée
    var miss: ShotMiss? = nil
    /// Version du tri : une capture lue par une ancienne version est relue une fois
    var seen: Int? = nil
    /// Un billet daté change de rangement tout seul le lendemain
    func current(_ now: Date = Date()) -> ShotKind {
        guard kind == .ticket, let last, last < Calendar.current.startOfDay(for: now) else { return kind }
        return .past
    }
}

enum ShotMiss: String, Codable { case black, empty, lock, home
    var reason: String {
        switch self {
        case .black: return "Capture toute noire"
        case .empty: return "Capture vide, il n'y a presque rien dessus"
        case .lock: return "Écran verrouillé, sans doute capturé par erreur"
        case .home: return "Écran d'accueil, sans doute capturé par erreur"
        }
    }
}

/// Une seule couleur du haut en bas : rien à garder
enum Blank {
    /// `trim` : part ignorée en haut et en bas, où iOS écrit l'heure et pose sa barre
    static func isBlank(_ img: CGImage, trim: Double = 0) -> (blank: Bool, black: Bool) {
        let n = 64
        guard let px = VideoEye.gray(img, n) else { return (false, false) }
        let cut = Int((Double(n) * trim).rounded(.up)), inside = Array(px[(cut * n)..<((n - cut) * n)]), mid = inside.sorted()[inside.count / 2]
        let same = inside.filter { abs($0 - mid) <= 6 }.count
        return (Double(same) >= Double(inside.count) * 0.985, mid < 24)
    }
    /// Photo sans rien dessus. `light` : un point clair dans le noir, comme la lune, une bougie ou un feu d'artifice. Celle-là n'est ni vide ni noire.
    static func photo(_ img: CGImage) -> (blank: Bool, light: Bool) {
        guard let px = VideoEye.gray(img, 64), let low = px.min(), let high = px.max() else { return (false, false) }
        return (high - low < 40 && isBlank(img).blank, high >= 90)
    }
}

enum ShotSorter {
    static let version = 1
    private static let days = ["lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi", "dimanche", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday",
                               "lun.", "mar.", "mer.", "jeu.", "ven.", "sam.", "dim.", "mon ", "tue ", "wed ", "thu ", "fri ", "sat ", "sun "]
    private static let apps: Set<String> = ["reglages", "settings", "photos", "app store", "safari", "messages", "telephone", "phone", "mail", "musique", "music", "calendrier", "calendar", "appareil photo", "camera",
        "horloge", "clock", "meteo", "weather", "notes", "rappels", "reminders", "plans", "maps", "facetime", "sante", "health", "cartes", "wallet", "fichiers", "files", "podcasts", "livres", "books", "tv", "localiser", "find my",
        "raccourcis", "shortcuts", "traduire", "translate", "contacts", "calculatrice", "calculator", "bourse", "stocks", "maison", "home", "watch", "dictaphone", "voice memos", "forme", "fitness", "freeform", "journal", "conseils", "tips",
        "whatsapp", "instagram", "tiktok", "snapchat", "youtube", "facebook", "messenger", "spotify", "netflix", "chrome", "google", "google maps", "gmail", "x", "discord", "telegram", "waze", "uber", "amazon", "deezer", "vinted", "leboncoin", "chatgpt", "news", "siri", "mots de passe", "passwords"]

    /// Un texte lu et sa place, de 0 à 1, l'origine en bas à gauche
    struct Word { let text: String; let box: CGRect }

    /// Capture prise sans le vouloir : rien dessus, écran verrouillé ou écran d'accueil
    static func missed(_ img: CGImage, _ words: [Word]) -> ShotMiss? {
        func plain(_ s: String) -> String { s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR")).lowercased().trimmingCharacters(in: .whitespaces) }
        let body = words.filter { $0.box.maxY < 0.93 && $0.box.minY > 0.04 }, letters = body.reduce(0) { $0 + $1.text.filter(\.isLetter).count }
        let b = Blank.isBlank(img, trim: 0.08)
        // Un mot, un code ou un numéro au milieu du vide : c'est peut-être lui qu'on voulait garder
        if b.blank, body.allSatisfy({ $0.text.filter { $0.isLetter || $0.isNumber }.count < 2 }) { return b.black ? .black : .empty }
        guard img.height > img.width else { return nil }
        // Écran verrouillé : une heure énorme en haut, le jour juste à côté, et presque rien d'autre
        if let clock = body.first(where: { $0.box.height > 0.045 && $0.box.midY > 0.6 && $0.text.range(of: #"^\s*\d{1,2}\s?[:.]?\s?\d{2}\s*$"#, options: .regularExpression) != nil }), letters < 60,
           body.contains(where: { w in abs(w.box.midY - clock.box.midY) < 0.2 && days.contains { plain(w.text + " ").contains($0) } }) { return .lock }
        // Écran d'accueil : des noms d'apps connus, sur plusieurs colonnes. Une liste de réglages n'en a qu'une.
        let icons = body.filter { apps.contains(plain($0.text)) }
        if icons.count >= 6, Set(icons.map { Int($0.box.midX * 4) }).count >= 3, icons.count * 2 >= body.filter({ $0.text.count > 2 }).count { return .home }
        return nil
    }

    private static func hits(_ s: String, _ words: [String]) -> Int { words.reduce(0) { $0 + (s.contains($1) ? 1 : 0) } }
    private static func count(_ s: String, _ pattern: String) -> Int {
        guard let r = try? NSRegularExpression(pattern: pattern) else { return 0 }
        return r.numberOfMatches(in: s, range: NSRange(s.startIndex..., in: s))
    }

    /// `lines` : le texte lu, de haut en bas
    static func sort(_ lines: [String]) -> ShotInfo {
        let text = lines.joined(separator: "\n").folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR")).lowercased()
        guard text.filter(\.isLetter).count >= 12 else { return ShotInfo(kind: .picture) }

        // 4 chiffres, ou 6 (« 482 913 », « G-482913 »), mais ni prix, ni heure, ni date, ni bout de téléphone
        let digits = count(text, #"(?<!\d)(?<!\d[.,/: -])(?<![€$£+])(\d{3}[ -]?\d{3}|\d{4})(?!\d)(?![.,/: -]\d)(?! ?[€$£])"#)
        let code = hits(text, ["code de verification", "code de securite", "code de confirmation", "code de connexion", "code a usage unique", "votre code", "ton code", "verification code",
                               "security code", "login code", "your code", "one-time", "code otp", "code sms", "ne le partage", "ne partagez pas", "do not share"])
        if code > 0, digits > 0 { return ShotInfo(kind: .code) }

        let ticket = hits(text, ["billet", "e-ticket", "embarquement", "boarding", "votre vol", "flight", "porte ", "gate", "siege", "seat", "place ", "reservation", "booking", "check-in", "enregistrement",
                                 "depart", "arrivee", "voiture ", "quai", "passager", "passenger", "rendez-vous", "rdv", "appointment", "seance", "hotel", "concert"])
        let order = hits(text, ["commande", "order", "livraison", "delivery", "colis", "suivi", "tracking", "expedie", "shipped", "facture", "invoice", "recu", "receipt", "tva", "sous-total", "subtotal",
                                "total", "panier", "paiement", "payment", "remboursement"])
            + (count(text, #"\d+[.,]\d{2} ?[€$£]|[€$£] ?\d+[.,]\d{2}"#) > 0 ? 1 : 0)
        let chat = hits(text, ["imessage", "en ligne", "online", "distribue", "delivered", "lu a", "read ", "ecrit...", "typing", "repondre", "reply", "whatsapp", "messenger", "snapchat", "message...", "votre message", "ecrire un message", "hier", "vu a"])
            + (count(text, #"(?m)\b\d{1,2}:\d{2}\b"#) >= 4 ? 2 : 0)   // l'horloge du haut compte pour une

        let best = max(ticket, order, chat)
        guard best >= 2 else { return ShotInfo(kind: .text) }
        if ticket == best { return ShotInfo(kind: .ticket, last: lastDate(lines)) }
        return ShotInfo(kind: order == best ? .order : .chat)
    }

    /// Seulement les dates écrites avec leur année : « le 12 mars » seul serait deviné, donc peut-être faux
    static func lastDate(_ lines: [String]) -> Date? {
        guard let d = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) else { return nil }
        return lines.flatMap { line -> [Date] in
            d.matches(in: line, range: NSRange(line.startIndex..., in: line)).compactMap { m in
                guard let date = m.date, let r = Range(m.range, in: line), line[r].range(of: #"20\d\d|\d{1,2}[/.]\d{1,2}[/.]\d{2}\b"#, options: .regularExpression) != nil else { return nil }
                return date
            }
        }.max()
    }

    /// Petite version gardée sur l'iPhone : agrandie, ses petits mots se lisent bien mieux
    static func readable(_ img: CGImage) -> CGImage {
        guard max(img.width, img.height) < 1000, let c = CGContext(data: nil, width: img.width * 2, height: img.height * 2, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                                   bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return img }
        c.interpolationQuality = .high
        c.draw(img, in: CGRect(x: 0, y: 0, width: img.width * 2, height: img.height * 2))
        return c.makeImage() ?? img
    }

    static func info(_ img: CGImage, _ words: [Word]) -> ShotInfo {
        var i = missed(img, words).map { ShotInfo(kind: .missed, miss: $0) } ?? sort(words.map(\.text))
        i.seen = version
        return i
    }

    /// Beaucoup de captures ne sont en grand que sur iCloud : la version gardée sur l'iPhone (600 px) donne le même rangement
    static func read(_ asset: PHAsset) -> ShotInfo? {
        let o = PHImageRequestOptions()
        o.isSynchronous = true; o.deliveryMode = .highQualityFormat; o.resizeMode = .fast
        o.isNetworkAccessAllowed = false   // rien n'est téléchargé d'iCloud
        var cg: CGImage?
        for side in [1600, 600, 500] as [CGFloat] where cg == nil {
            PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: side, height: side), contentMode: .aspectFit, options: o) { img, _ in cg = img?.cgImage }
        }
        guard let cg = cg.map(readable) else { return nil }
        let r = VNRecognizeTextRequest()
        r.recognitionLevel = .accurate
        r.usesLanguageCorrection = false
        r.recognitionLanguages = ["fr-FR", "en-US"]
        guard (try? VNImageRequestHandler(cgImage: cg).perform([r])) != nil else { return nil }
        let words = (r.results ?? []).sorted { $0.boundingBox.maxY > $1.boundingBox.maxY }.compactMap { o in o.topCandidates(1).first.flatMap { $0.confidence > 0.3 ? Word(text: $0.string, box: o.boundingBox) : nil } }
        return info(cg, words)
    }
}

/// Une bande par usage
struct ShotsView: View {
    @Environment(Library.self) private var lib
    @Environment(\.dismiss) private var dismiss
    @State private var session: SortSource?
    var body: some View {
        let groups = lib.shotGroups
        NavigationStack {
            Group {
            if groups.isEmpty, lib.shotProgress == nil, lib.queue(for: Category.screenshots).isEmpty {
                TriEmpty(title: "Tout est trié", text: "Tes prochaines captures arriveront ici.")
            } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Rangées par usage").font(.big(52)).lineLimit(1).minimumScaleFactor(0.6)
                        Text("Le texte est lu sur ton iPhone, puis oublié. Bazarde range, c'est toi qui choisis.").font(.subheadline).foregroundStyle(.triText2)
                        if let p = lib.shotProgress { Text("Lecture des captures, \(Int(p * 100)) %").font(.edge).foregroundStyle(.triText2) }
                    }
                    ForEach(groups, id: \.kind) { g in
                        StripRow(title: g.kind.title, detail: g.kind.subtitle, count: g.items.count, bytes: g.items.reduce(0) { $0 + $1.size }, covers: Array(g.items.prefix(8))) {
                            session = .list(title: g.kind.title, items: g.items)
                        }
                    }
                    TriSecondaryButton(title: "Trier toutes les captures") { session = .category(.screenshots) }
                }
                .padding(TriTheme.margin)
            }
            }
            }
            .background(TableBackground())
            .navigationTitle("Captures d'écran").navigationBarTitleDisplayMode(.inline)
            .toolbar { TriClose { dismiss() } }
        }
        .fullScreenCover(item: $session) { SwipeSession(source: $0) }
    }
}

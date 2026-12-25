import SwiftUI
import Photos
import Vision

// MARK: - Captures d'écran rangées par usage
// Le texte est lu sur l'iPhone puis oublié : on ne garde que le rangement et la dernière date lue.
// C'est un rangement, jamais un verdict : Tri ne dit pas qu'une capture est inutile.

enum ShotKind: String, Codable, CaseIterable, Identifiable {
    case past, code, ticket, order, chat, text, picture
    var id: String { rawValue }
    var title: String {
        switch self {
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
    /// Un billet daté change de rangement tout seul le lendemain
    func current(_ now: Date = Date()) -> ShotKind {
        guard kind == .ticket, let last, last < Calendar.current.startOfDay(for: now) else { return kind }
        return .past
    }
}

enum ShotSorter {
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

    /// Beaucoup de captures ne sont en grand que sur iCloud : la version gardée sur l'iPhone (600 px) donne le même rangement
    static func read(_ asset: PHAsset) -> ShotInfo? {
        let o = PHImageRequestOptions()
        o.isSynchronous = true; o.deliveryMode = .highQualityFormat; o.resizeMode = .fast
        o.isNetworkAccessAllowed = false   // rien n'est téléchargé d'iCloud
        var cg: CGImage?
        for side in [1600, 600, 500] as [CGFloat] where cg == nil {
            PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: side, height: side), contentMode: .aspectFit, options: o) { img, _ in cg = img?.cgImage }
        }
        guard let cg else { return nil }
        let r = VNRecognizeTextRequest()
        r.recognitionLevel = .accurate
        r.usesLanguageCorrection = false
        r.recognitionLanguages = ["fr-FR", "en-US"]
        guard (try? VNImageRequestHandler(cgImage: cg).perform([r])) != nil else { return nil }
        let lines = (r.results ?? []).sorted { $0.boundingBox.maxY > $1.boundingBox.maxY }.compactMap { $0.topCandidates(1).first }.filter { $0.confidence > 0.3 }.map(\.string)
        return sort(lines)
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
                        Text("Le texte est lu sur ton iPhone, puis oublié. Tri range, c'est toi qui choisis.").font(.subheadline).foregroundStyle(.triText2)
                        if let p = lib.shotProgress { Text("Lecture des captures, \(Int(p * 100)) %").font(.edge).foregroundStyle(.triText2) }
                    }
                    ForEach(groups, id: \.kind) { g in
                        StripRow(title: g.kind.title, detail: g.kind.subtitle, count: g.items.count, bytes: g.items.reduce(0) { $0 + $1.size }, covers: Array(g.items.prefix(8)), whole: true) {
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

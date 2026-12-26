import Foundation

// MARK: - Tri intelligent : Tri apprend de tes choix, sur l'iPhone, avec de simples comptages

/// La raison principale de proposer un élément (une seule par élément : on n'additionne pas les indices)
enum Trait: String, Codable, CaseIterable {
    case duplicate, copy, burst, blurry, failedVideo, similar, recording, screenshot, short, saved, document, meme, note, plat, animal, lieu, gens, vehicule, plante, dessin

    /// « Tu jettes 8 … sur 10 »
    var plural: String {
        switch self {
        case .duplicate: return "doublons"
        case .copy: return "copies en plus petit"
        case .saved: return "images enregistrées"
        case .burst: return "photos de rafale"
        case .blurry: return "photos ratées"
        case .failedVideo: return "vidéos ratées"
        case .similar: return "photos similaires"
        case .recording: return "enregistrements d'écran"
        case .screenshot: return "captures d'écran"
        case .short: return "vidéos très courtes"
        case .document: return "papiers et photos d'écran"
        case .meme: return "images avec du texte"
        case .note: return "photos de prix et d'étiquettes"
        case .plat: return "photos de plats"
        case .animal: return "photos d'animaux"
        case .lieu: return "photos de lieux"
        case .gens: return "photos de personnes"
        case .vehicule: return "photos de véhicules"
        case .plante: return "photos de plantes"
        case .dessin: return "dessins"
        }
    }
}

extension Trait {
    /// Un simple sujet : rien à redire à ces photos, sauf si tu les jettes presque toujours
    var isTopic: Bool { [.plat, .animal, .lieu, .gens, .vehicule, .plante, .dessin].contains(self) }
}

struct Habits: Codable, Equatable {
    struct Tally: Codable, Equatable { var kept = 0; var binned = 0; var total: Int { kept + binned } }
    private(set) var tallies: [String: Tally] = [:]
    /// Tes réponses à « tu les jettes d'habitude ? » : genre d'images, et oui ou non. Facultatif : absent des anciens fichiers enregistrés.
    var answers: [String: Bool]? = nil
    /// En dessous, on n'affirme rien
    static let enough = 8

    mutating func learn(_ t: Trait, binned: Bool, undo: Bool = false) {
        var x = tallies[t.rawValue] ?? Tally()
        let d = undo ? -1 : 1
        if binned { x.binned = max(0, x.binned + d) } else { x.kept = max(0, x.kept + d) }
        tallies[t.rawValue] = x
    }

    /// Tendance à jeter, lissée vers 50 % tant qu'il y a peu de choix. Sert à ordonner, jamais à cocher.
    func tendency(_ t: Trait) -> Double {
        let x = tallies[t.rawValue] ?? Tally()
        return Double(x.binned + 2) / Double(x.total + 4)
    }

    /// Part jetée sur 10, seulement avec assez de choix
    func outOfTen(_ t: Trait) -> Int? {
        guard let x = tallies[t.rawValue], x.total >= Self.enough else { return nil }
        return Int((Double(x.binned) / Double(x.total) * 10).rounded())
    }
}

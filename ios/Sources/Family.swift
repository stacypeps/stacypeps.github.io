import CoreML
import CoreGraphics

/// Ce que montre une photo. Reconnu par le « Cerveau », une grande IA (SigLIP 2, licence Apache 2.0) dont nous avons entraîné la dernière couche.
/// Elle est rangée dans l'app et marche sans internet.
enum Family: String, Codable, CaseIterable {
    // L'ordre des réponses du modèle
    case image, prix, etiquette, tableau, identite, ticket, document, capture, ecran, plat, gens, animal, lieu, autre, vehicule, plante, dessin

    var name: String {
        switch self {
        case .image: return "Image avec texte"
        case .prix: return "Prix"
        case .etiquette: return "Étiquette"
        case .tableau: return "Tableau"
        case .identite: return "Papier d'identité"
        case .ticket: return "Ticket"
        case .document: return "Document"
        case .capture: return "Capture"
        case .ecran: return "Écran"
        case .plat: return "Plat"
        case .gens: return "Personnes"
        case .animal: return "Animal"
        case .lieu: return "Lieu"
        case .autre: return "Autre"
        case .vehicule: return "Véhicule"
        case .plante: return "Plante"
        case .dessin: return "Dessin"
        }
    }
    var plural: String {
        switch self {
        case .image: return "Images avec texte"
        case .prix: return "Prix"
        case .etiquette: return "Étiquettes"
        case .tableau: return "Tableaux et présentations"
        case .identite: return "Papiers d'identité"
        case .ticket: return "Tickets"
        case .document: return "Documents"
        case .capture: return "Captures reçues"
        case .ecran: return "Écrans"
        case .plat: return "Plats"
        case .gens: return "Personnes"
        case .animal: return "Animaux"
        case .lieu: return "Lieux"
        case .autre: return "Le reste"
        case .vehicule: return "Véhicules"
        case .plante: return "Plantes"
        case .dessin: return "Dessins"
        }
    }
    /// L'app peut proposer d'en jeter d'autres du même genre. Jamais les personnes, ni les papiers d'identité.
    var offersMore: Bool { self != .gens && self != .identite && self != .autre }
    var isPaper: Bool { [.ticket, .document, .tableau, .capture, .ecran].contains(self) }
    /// Photo prise pour se souvenir d'une info, vite périmée
    var isNote: Bool { self == .prix || self == .etiquette }

    private static let model: MLModel? = {
        guard let u = Bundle.main.url(forResource: "Cerveau", withExtension: "mlmodelc") else { return nil }
        let c = MLModelConfiguration()
        #if targetEnvironment(simulator)
        c.computeUnits = .cpuOnly
        #else
        c.computeUnits = .cpuAndNeuralEngine
        #endif
        return try? MLModel(contentsOf: u, configuration: c)
    }()
    /// Le premier chargement prend quelques secondes : on le lance pendant la lecture de la galerie
    static func warmUp() { _ = model; Senses.shared.load() }

    /// Mesuré sur 1 800 photos prises au hasard : une vingtaine rangées en papier, mème ou prix, la plupart à raison.
    static func of(_ img: CGImage) -> Family? { look(img)?.family }

    /// Un seul passage donne la famille et le sens de l'image. `family` vide : rien de sûr.
    static func look(_ img: CGImage, _ ready: CVPixelBuffer? = nil) -> (family: Family?, sense: [Float])? {
        guard let model, let px = ready ?? PhotoAI.pixels(img),
              let input = try? MLDictionaryFeatureProvider(dictionary: ["image": MLFeatureValue(pixelBuffer: px)]),
              let r = try? model.prediction(from: input), let s = r.featureValue(for: "familles")?.multiArrayValue, s.count == allCases.count,
              let v = r.featureValue(for: "sens")?.multiArrayValue, v.count == Vocabulary.length else { return nil }
        let sense = v.withUnsafeBufferPointer(ofType: Float.self) { Array($0) }
        return (decide(allCases.indices.map { (family: allCases[$0], note: s[$0].floatValue) }, img), sense)
    }

    private static func decide(_ notes: [(family: Family, note: Float)], _ img: CGImage) -> Family? {
        // Une carte ou un passeport : au moindre doute on protège
        if notes.contains(where: { $0.family == .identite && $0.note > 0.12 }) { return .identite }
        // Hésiter entre « ticket » et « document », c'est être sûr que c'est un papier : ces notes s'additionnent
        let info = notes.filter { $0.family.isPaper || $0.family.isNote }
        // Un prix ou une étiquette ressemble moins à du papier : à 0,6 on en trouve trois fois plus, avec 5 cas sur 1 800 photos au hasard
        let label = info.filter(\.family.isNote).reduce(0) { $0 + $1.note }
        let paper = info.reduce(0) { $0 + $1.note }
        if label > 0.6 || paper > 0.8 {
            let best = info.max { $0.note < $1.note }?.family
            // Une rue pleine d'enseignes ressemble à un papier : sans certitude, il faut du vrai texte dessus
            if best == .ticket || best == .document, paper < 0.95, !ShotSorter.hasText(img) { return nil }
            return best
        }
        return notes.first { $0.note > 0.7 && !info.map(\.family).contains($0.family) }?.family
    }
}

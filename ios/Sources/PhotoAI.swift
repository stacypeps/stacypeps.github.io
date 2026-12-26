import CoreGraphics
import CoreML

/// L'IA de Bazarde : petite, rangée dans l'app, sans internet. Entraînée par nous sur des photos libres de droits (voir `ia/LISEZMOI.md`).
/// Elle marche sur tous les iPhone, avec ou sans Apple Intelligence. Elle propose, la personne décide.
enum PhotoAI {
    /// Change quand le modèle change : les photos déjà vues sont relues une fois
    static let version = 6
    static let side = 256

    enum Kind: String, Codable, CaseIterable { case ticket, document, capture, ecran, floue, doigt, noire
        var isPaper: Bool { !isMiss }
        var isMiss: Bool { self == .floue || self == .doigt || self == .noire }
    }
    /// Ordre des 9 notes : 5 pour ce que montre la photo, 4 pour son défaut
    private static let order: [Kind?] = [nil, .ticket, .document, .capture, .ecran, nil, .floue, .doigt, .noire]

    /// Certitude minimale pour proposer. Haute exprès : mieux vaut rater un ticket que déranger un souvenir.
    /// Mesuré sur 1 832 photos jamais vues : 3 sur 1 000 prises pour un papier, 2 sur 1 000 pour un raté
    static let floor: Float = 0.9
    /// Un papier est seulement rangé, jamais accusé : on peut demander un peu moins
    static let paperFloor: Float = 0.8

    private static let model: MLModel? = {
        guard let u = Bundle.main.url(forResource: "Bazarde", withExtension: "mlmodelc") else { return nil }
        let c = MLModelConfiguration()
        #if targetEnvironment(simulator)
        c.computeUnits = .cpuOnly
        #else
        c.computeUnits = .all
        #endif
        return try? MLModel(contentsOf: u, configuration: c)
    }()

    static func kind(_ px: CVPixelBuffer?) -> Kind? { look(px).kind }

    /// `doubt` : de 0 (rien à redire) à 1 (sûrement ratée), utile quand l'IA hésite sans oser trancher
    static func look(_ img: CGImage) -> (kind: Kind?, doubt: Float) { look(pixels(img)) }
    static func look(_ px: CVPixelBuffer?) -> (kind: Kind?, doubt: Float) {
        guard let model, let px,
              let input = try? MLDictionaryFeatureProvider(dictionary: ["image": MLFeatureValue(pixelBuffer: px)]),
              let s = try? model.prediction(from: input).featureValue(for: "scores")?.multiArrayValue, s.count == order.count else { return (nil, 0) }
        let notes = order.indices.compactMap { i in order[i].map { (kind: $0, note: s[i].floatValue) } }
        // Un raté l'emporte sur ce que montre la photo
        let misses = notes.filter { $0.kind.isMiss }
        return (best(misses, floor) ?? best(notes.filter { $0.kind.isPaper }, paperFloor), misses.reduce(0) { $0 + $1.note })
    }

    /// Hésiter entre « ticket » et « document », c'est être sûr que c'est un papier : les notes d'une famille s'additionnent
    private static func best(_ family: [(kind: Kind, note: Float)], _ floor: Float) -> Kind? {
        family.reduce(0) { $0 + $1.note } > floor ? family.max { $0.note < $1.note }?.kind : nil
    }

    /// Photo entière étirée en carré, comme à l'entraînement
    static func pixels(_ img: CGImage) -> CVPixelBuffer? {
        var b: CVPixelBuffer?
        CVPixelBufferCreate(nil, side, side, kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &b)
        guard let b else { return nil }
        CVPixelBufferLockBaseAddress(b, []); defer { CVPixelBufferUnlockBaseAddress(b, []) }
        guard let c = CGContext(data: CVPixelBufferGetBaseAddress(b), width: side, height: side, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(b),
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        c.interpolationQuality = .medium
        c.draw(img, in: CGRect(x: 0, y: 0, width: side, height: side))
        return b
    }
}

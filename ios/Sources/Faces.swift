import CoreImage
import Photos
import UIKit

// MARK: - Visages : qui sourit, qui a peut-être les yeux fermés
// Lu sur l'iPhone, seulement pour le groupe comparé, jamais gardé. C'est un indice, pas un verdict.

struct FaceNote: Sendable {
    var count = 0, smiling = 0, closed = 0

    /// Points ajoutés à la note de la photo ; `most` = le plus de visages vus dans le groupe
    func bonus(most: Int) -> Float {
        most == 0 ? 0 : (Float(smiling) * 0.3 - Float(closed) * 0.8 - Float(most - count) * 0.5) / Float(most)
    }
    var sentence: String? {
        guard count > 0 else { return nil }
        if closed > 0 { return count == 1 ? "Yeux peut-être fermés" : "\(closed) sur \(count) avec les yeux peut-être fermés" }
        if smiling == count { return count == 1 ? "Yeux ouverts, sourire" : "Tout le monde sourit" }
        return smiling > 0 ? "\(smiling) sur \(count) sourient" : nil
    }
}

enum FaceReader {
    static func read(_ asset: PHAsset) -> FaceNote? {
        let o = PHImageRequestOptions()
        o.isSynchronous = true; o.deliveryMode = .highQualityFormat; o.resizeMode = .fast
        o.isNetworkAccessAllowed = false   // rien n'est téléchargé d'iCloud
        var cg: CGImage?
        PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 1400, height: 1400), contentMode: .aspectFit, options: o) { img, _ in cg = img?.cgImage }
        guard let cg, let detector = CIDetector(ofType: CIDetectorTypeFace, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]) else { return nil }
        var n = FaceNote()
        for case let f as CIFaceFeature in detector.features(in: CIImage(cgImage: cg), options: [CIDetectorSmile: true, CIDetectorEyeBlink: true]) {
            n.count += 1
            if f.hasSmile { n.smiling += 1 }
            if f.leftEyeClosed && f.rightEyeClosed { n.closed += 1 }   // un seul œil : trop incertain
        }
        return n
    }
}

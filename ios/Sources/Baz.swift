import SwiftUI

// MARK: - Baz, l'IA de Bazarde : la bouche du logo. Elle mâche quand Baz travaille.

struct BazMark: View {
    var size: CGFloat = 24
    var busy = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let still = !busy || reduceMotion
        TimelineView(.animation(minimumInterval: 1 / 30, paused: still)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate * 2 * .pi / 0.62
            Canvas { c, s in c.fill(Self.shape(s.width, angle: still ? 14 : 15 + 15 * sin(t)), with: .color(TriTheme.accent)) }
        }
        .frame(width: size, height: size).accessibilityHidden(true)
    }

    /// Le logo dans un carré de côté `w`, bouche ouverte de `angle` degrés
    static func shape(_ w: CGFloat, angle: Double) -> Path {
        var p = Path()
        p.addPath(Splash.sheet(560, 316), transform: .init(translationX: 236, y: 531))
        p.addPath(Splash.sheet(500, 306), transform: CGAffineTransform(translationX: 236, y: 511).rotated(by: -angle * .pi / 180).translatedBy(x: 0, y: -306))
        return p.applying(CGAffineTransform(scaleX: w / 800, y: w / 800).translatedBy(x: -80, y: -60))
    }
    /// En couleur même à côté des icônes grises : c'est l'IA, pas un onglet de plus
    static let icon: UIImage = UIGraphicsImageRenderer(size: CGSize(width: 30, height: 30)).image { r in
        let c = r.cgContext
        c.addPath(shape(30, angle: 14).cgPath); c.clip()
        let colors = [UIColor(red: 1, green: 0.8, blue: 0, alpha: 1), .systemOrange, UIColor(red: 1, green: 0.33, blue: 0.42, alpha: 1)].map(\.cgColor)
        if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: nil) { c.drawLinearGradient(g, start: .zero, end: CGPoint(x: 26, y: 30), options: .drawsAfterEndLocation) }
    }.withRenderingMode(.alwaysOriginal)
}

/// Baz hésite sur tout un genre d'images : une réponse, et il sait quoi en faire
struct BazQuestion: View {
    let pile: TopicPile
    let reply: (Bool) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) { BazMark(size: 22); Text("Baz te demande").font(.subheadline.weight(.semibold)).foregroundStyle(.triText2) }
                Text("Tes \(pile.topic.isScreen ? "captures" : "photos") « \(pile.topic.title) », tu les jettes d'habitude ?")
                    .font(.title3.bold()).fixedSize(horizontal: false, vertical: true)
                Text("\(Fmt.items(pile.count)), \(Fmt.size(pile.bytes)). Rien n'est supprimé en répondant.").font(.footnote).foregroundStyle(.triText2)
            }
            HStack(spacing: 4) {
                ForEach(pile.covers) { c in
                    Color.clear.aspectRatio(1, contentMode: .fit).overlay { AssetImage(asset: c.asset, target: CGSize(width: 120, height: 120)) }
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
            .accessibilityHidden(true)
            HStack(spacing: 10) {
                TriSecondaryButton(title: "Non, je garde") { reply(false) }
                TriSecondaryButton(title: "Oui, montre-les") { reply(true) }
            }
        }
    }
}

/// Le pourcentage change plusieurs fois par seconde : lui seul se redessine, pas l'écran autour
struct WorkNote: View {
    var ink = TriTheme.text2
    @Environment(Library.self) private var lib
    var body: some View {
        if let p = lib.workProgress { Text("Baz regarde encore, \(Int(p * 100)) %").font(.edge).monospacedDigit().foregroundStyle(ink) }
    }
}

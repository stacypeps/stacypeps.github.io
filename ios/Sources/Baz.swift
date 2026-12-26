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
    /// Pour la barre d'onglets, qui la teinte elle-même
    static let icon: UIImage = UIGraphicsImageRenderer(size: CGSize(width: 30, height: 30)).image { r in
        r.cgContext.addPath(shape(30, angle: 14).cgPath); r.cgContext.fillPath()
    }.withRenderingMode(.alwaysTemplate)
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

/// En haut de son onglet : ce que Baz sait de ta galerie, et ce que tu lui as appris
struct BazHeader: View {
    @Environment(Library.self) private var lib
    let report: () -> Void
    var body: some View {
        let busy = lib.workProgress != nil, fixed = Senses.shared.corrections, chosen = Taste.shared.count
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                BazMark(size: 64, busy: busy)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(Fmt.count(lib.recognised)) sur \(Fmt.count(lib.home.photoCount))").font(.title.bold()).monospacedDigit().contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.6)
                    Text(lib.workProgress.map { "photos et captures reconnues. Baz regarde encore, \(Int($0 * 100)) %." } ?? "photos et captures reconnues par Baz").font(.subheadline).foregroundStyle(.triText2)
                }
            }
            .accessibilityElement(children: .combine)
            TriPrimaryButton(title: busy ? "Voir Baz travailler" : "Voir mon bilan", action: report)
            Text(chosen + fixed == 0 ? "Baz apprend quand tu tries. S'il se trompe de sujet, ouvre la pile et corrige-le."
                 : "Appris de toi : " + [chosen > 0 ? Fmt.items(chosen, "choix", "choix") : nil, fixed > 0 ? Fmt.items(fixed, "photo corrigée", "photos corrigées") : nil].compactMap { $0 }.joined(separator: ", ") + ".")
                .font(.footnote).foregroundStyle(.triText2)
        }
    }
}

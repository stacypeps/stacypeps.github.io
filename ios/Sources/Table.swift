import SwiftUI
import Photos

struct TableBackground: View {
    var body: some View { TriTheme.background.ignoresSafeArea() }
}

/// Une rangée de vraies photos
struct FilmStrip: View {
    let items: [MediaItem]
    var height: CGFloat = 84
    /// Images entières, à leur forme, au lieu d'un recadrage
    var whole = false
    var crossed: Set<String> = []

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items) { it in
                let w = whole ? height * min(1.8, Double(it.asset.pixelWidth) / Double(max(it.asset.pixelHeight, 1))) : height
                AssetImage(asset: it.asset, target: CGSize(width: w, height: height))
                    .frame(width: w, height: height)
                    .overlay { if crossed.contains(it.id) { Color.black.opacity(0.35) } }
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(alignment: .bottomTrailing) { if crossed.contains(it.id) { ChoiceMark(kind: .delete).padding(4) } }
            }
        }
    }
}

/// Petit texte blanc posé sur une vignette, comme la durée d'une vidéo dans Photos
struct EdgePrint: View {
    let text: String
    init(_ t: String) { text = t }
    var body: some View {
        Text(text).font(.caption2.weight(.semibold)).monospacedDigit().foregroundStyle(.white)
            .shadow(color: .black.opacity(0.7), radius: 2).lineLimit(1).fixedSize()
    }
}

/// Le choix fait sur une photo : une pastille dans un coin, comme la sélection de Photos
struct ChoiceMark: View {
    enum Kind { case keep, delete, favorite, later
        init(_ d: Decision) { self = d == .keep ? .keep : d == .delete ? .delete : .favorite }
        var symbol: String { switch self { case .keep: "checkmark"; case .delete: "trash.fill"; case .favorite: "heart.fill"; case .later: "clock.fill" } }
        var word: String { switch self { case .keep: "Garder"; case .delete: "Jeter"; case .favorite: "Favori"; case .later: "Plus tard" } }
        var color: Color { switch self { case .keep: TriTheme.accent; case .delete: TriTheme.danger; case .favorite: TriTheme.star; case .later: Color(.systemOrange) } }
    }
    let kind: Kind
    var amount: CGFloat = 1
    var size: CGFloat = 24
    var body: some View {
        Image(systemName: kind.symbol).font(.system(size: size * 0.46, weight: .bold)).foregroundStyle(kind == .keep ? TriTheme.onAccent : .white)
            .frame(width: size, height: size).background(kind.color, in: Circle())
            .overlay(Circle().strokeBorder(.white, lineWidth: max(1.5, size * 0.05)))
            .scaleEffect(0.6 + 0.4 * amount).opacity(amount)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Ce que le geste va faire : la pastille est pleine quand on peut lâcher
struct SwipeMark: View {
    let offset: CGSize
    static func choice(_ o: CGSize) -> (kind: ChoiceMark.Kind, amount: CGFloat)? {
        let up = -o.height
        if up > 30, abs(o.width) < 70 { return (.favorite, min(1, up / 120)) }
        if up < -30, abs(o.width) < 70 { return (.later, min(1, -up / 120)) }
        if abs(o.width) > 8 { return (o.width > 0 ? .keep : .delete, min(1, abs(o.width) / 110)) }
        return nil
    }
    var body: some View {
        if let c = Self.choice(offset) {
            // Du côté qui reste à l'écran pendant que la photo s'en va
            let side: Alignment = c.kind == .delete ? .trailing : c.kind == .keep ? .leading : c.kind == .favorite ? .bottom : .top
            ZStack(alignment: side) {
                Color.black.opacity(0.3 * c.amount)
                VStack(spacing: 10) {
                    ChoiceMark(kind: c.kind, amount: c.amount, size: 76)
                    Text(c.kind.word).font(.title3.bold()).foregroundStyle(.white).opacity(c.amount)
                }
                .padding(24)
            }
        }
    }
}

/// Un poids, dans la police d'iOS
struct BigSize: View {
    let bytes: Int64
    var size: CGFloat = 120
    var approx = false
    var color: Color = TriTheme.text
    var body: some View {
        Text((approx ? "≈ " : "") + Fmt.size(bytes)).font(.big(size)).monospacedDigit().contentTransition(.numericText())
            .foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.5)
            .accessibilityLabel(Fmt.size(bytes))
    }
}

extension Font {
    /// Les tailles d'iOS : elles suivent le réglage de l'utilisateur
    static func big(_ size: CGFloat) -> Font {
        size >= 80 ? .system(size: 48, weight: .bold) : size >= 45 ? .largeTitle.bold() : size >= 36 ? .title2.bold() : .title3.weight(.semibold)
    }
    static let edge = Font.footnote
}

struct Rule: View {
    var body: some View { Divider().accessibilityHidden(true) }
}

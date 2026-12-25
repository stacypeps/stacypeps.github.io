import SwiftUI
import Photos

// MARK: - La table lumineuse : pellicule et crayon gras
// Règle : la pellicule ne sert qu'à montrer de vraies photos, le crayon gras qu'à marquer un choix.

/// Fond de l'app : une table éclairée, un peu plus claire au centre. La nuit, la lampe rouge d'une chambre noire.
struct TableBackground: View {
    var body: some View {
        GeometryReader { g in
            RadialGradient(colors: [TriTheme.tableLight, TriTheme.background], center: .init(x: 0.5, y: 0.38),
                           startRadius: 0, endRadius: max(g.size.width, g.size.height) * 0.7)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// Bande de film : un rectangle percé de perforations (on voit la table au travers)
struct FilmShape: Shape {
    var hole = CGSize(width: 6, height: 7)
    var pitch: CGFloat = 13
    var margin: CGFloat = 4
    /// Coup de pince au bord du film : la vue est condamnée
    var notched = false
    func path(in r: CGRect) -> Path {
        var p = Path(r)
        let cut = notched ? CGRect(x: r.minX + r.width * 0.74 - 17, y: r.minY, width: 34, height: 16) : .null
        if notched {
            p.move(to: CGPoint(x: cut.minX, y: cut.minY)); p.addLine(to: CGPoint(x: cut.maxX, y: cut.minY))
            p.addLine(to: CGPoint(x: cut.midX, y: cut.maxY)); p.closeSubpath()
        }
        var x = r.minX + (pitch - hole.width) / 2
        while x + hole.width <= r.maxX {
            for y in [r.minY + margin, r.maxY - margin - hole.height] where !cut.intersects(CGRect(x: x, y: y, width: hole.width, height: hole.height)) {
                p.addRoundedRect(in: CGRect(origin: CGPoint(x: x, y: y), size: hole), cornerSize: CGSize(width: 1.5, height: 1.5))
            }
            x += pitch
        }
        return p
    }
}
struct FilmBase: View {
    var shape = FilmShape()
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        // Dans la chambre noire, la lampe rouge passe par les perforations : sinon, noir sur noir
        shape.fill(TriTheme.film, style: FillStyle(eoFill: true))
            .background { if scheme == .dark { Color(red: 0.52, green: 0.13, blue: 0.1).padding(1) } }
    }
}

/// Bande de vraies photos. Avec `weighted`, une image est d'autant plus large que son fichier est lourd.
struct FilmStrip: View {
    let items: [MediaItem]
    var height: CGFloat = 84
    var weighted = false
    /// Images entières, à leur forme (captures d'écran) au lieu d'un recadrage
    var whole = false
    var crossed: Set<String> = []
    private static let edge: CGFloat = 16

    var body: some View {
        let top = Double(items.map(\.size).max() ?? 1)
        HStack(spacing: 3) {
            ForEach(items) { it in
                let w = weighted ? height * (0.42 + 1.25 * sqrt(Double(it.size) / max(top, 1))) : whole ? height * min(1.8, Double(it.asset.pixelWidth) / Double(max(it.asset.pixelHeight, 1))) : height * 1.12
                AssetImage(asset: it.asset, target: CGSize(width: w, height: height), placeholder: Color(white: 0.2))
                    .frame(width: w, height: height)
                    .overlay(alignment: .bottomLeading) {
                        if weighted { EdgePrint(Fmt.size(it.size)).padding(4) }
                    }
                    .overlay { if crossed.contains(it.id) { GreaseMark(kind: .cross).padding(10) } }
            }
        }
        .padding(.vertical, Self.edge).padding(.horizontal, 6)
        .background(FilmBase())
    }
}

/// La pile en cours : à chaque choix la vue reçoit sa marque et le film avance d'un cran, comme dans un appareil photo
struct ReelStrip: View {
    @Environment(Library.self) private var lib
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let items: [MediaItem]
    let index: Int
    private static let frame = CGSize(width: 38, height: 42), gap: CGFloat = 2

    var body: some View {
        let pitch = Self.frame.width + Self.gap, length = pitch * CGFloat(items.count) + 6
        GeometryReader { g in
            HStack(spacing: Self.gap) {
                ForEach(Array(items.enumerated()), id: \.element.id) { i, it in view(it, at: i) }
            }
            .padding(.vertical, 8).padding(.horizontal, 4)
            .background(FilmBase(shape: FilmShape(hole: .init(width: 4, height: 4), pitch: 9, margin: 2)))
            .offset(x: length < g.size.width ? (g.size.width - length) / 2 : max(g.size.width - length, min(0, g.size.width / 2 - pitch * (CGFloat(index) + 0.5))))
            .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.78), value: index)
        }
        .frame(height: Self.frame.height + 16)
        .allowsHitTesting(false)
        .accessibilityHidden(true)   // « 3 sur 20 » le dit déjà
    }

    private func view(_ it: MediaItem, at i: Int) -> some View {
        AssetImage(asset: it.asset, target: CGSize(width: 90, height: 90), placeholder: Color(white: 0.2), spinner: false)
            .overlay { if i < index { Color.black.opacity(0.4) } }
            .overlay {
                if i < index, let kind = lib.decisions[it.id].map(GreaseMark.Kind.init) ?? (lib.isLater(it) ? .question : nil) {
                    GreaseMark(kind: kind, width: 2.6, color: Self.ink(kind)).frame(width: 20, height: 20)
                }
            }
            .overlay { if i == index { Rectangle().strokeBorder(.white, lineWidth: 2.5) } }
            .frame(width: Self.frame.width, height: Self.frame.height)
    }
    /// Sur le film noir, les encres du jour seraient trop sombres
    private static func ink(_ k: GreaseMark.Kind) -> Color {
        switch k { case .circle: Color(hex: 0x8FA2FF); case .star, .question: TriTheme.star; default: Color(hex: 0xFF6A48) }
    }
}

/// Inscription en marge de film
struct EdgePrint: View {
    let text: String
    init(_ t: String) { text = t }
    var body: some View {
        Text(text).font(.system(size: 10, weight: .semibold, design: .monospaced)).foregroundStyle(.white)
            .padding(.horizontal, 4).padding(.vertical, 2).background(TriTheme.film)
            .lineLimit(1).fixedSize()
    }
}

// MARK: Crayon gras

struct GreaseCircle: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let n = 90, a0 = -2.0, turn = 2 * Double.pi * 1.09   // le trait dépasse son départ, comme à la main
        for i in 0...n {
            let t = Double(i) / Double(n), a = a0 + turn * t
            let k = 0.93 + 0.025 * sin(3 * a + 0.6) + 0.055 * t
            let q = CGPoint(x: r.midX + r.width / 2 * k * cos(a), y: r.midY + r.height / 2 * k * sin(a))
            if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
        }
        return p
    }
}

struct GreaseCross: Shape {
    func path(in r: CGRect) -> Path {
        func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: r.minX + r.width * x, y: r.minY + r.height * y) }
        var p = Path()
        p.move(to: at(0.04, 0.07)); p.addCurve(to: at(0.95, 0.94), control1: at(0.36, 0.33), control2: at(0.6, 0.69))
        p.move(to: at(0.96, 0.03)); p.addCurve(to: at(0.05, 0.97), control1: at(0.7, 0.36), control2: at(0.33, 0.62))
        return p
    }
}

/// Étoile à cinq branches d'un seul trait
struct GreaseStar: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        for i in 0...5 {
            let a = -Double.pi / 2 + Double(i * 2) * 2 * .pi / 5, k = i == 5 ? 1.06 : 0.97 + 0.03 * Double(i % 2)
            let q = CGPoint(x: r.midX + min(r.width, r.height) / 2 * k * cos(a), y: r.midY + min(r.width, r.height) / 2 * k * sin(a))
            if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
        }
        return p
    }
}

struct GreaseLine: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY + r.height * 0.45))
        p.addCurve(to: CGPoint(x: r.maxX, y: r.minY + r.height * 0.2), control1: CGPoint(x: r.minX + r.width * 0.3, y: r.minY), control2: CGPoint(x: r.minX + r.width * 0.7, y: r.maxY * 0.7))
        p.addCurve(to: CGPoint(x: r.minX + r.width * 0.18, y: r.maxY), control1: CGPoint(x: r.maxX * 0.75, y: r.midY), control2: CGPoint(x: r.minX + r.width * 0.45, y: r.midY))
        return p
    }
}

/// Point d'interrogation tracé vite : « à revoir »
struct GreaseQuestion: Shape {
    func path(in r: CGRect) -> Path {
        func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: r.minX + r.width * x, y: r.minY + r.height * y) }
        var p = Path()
        p.move(to: at(0.24, 0.26))
        p.addCurve(to: at(0.76, 0.3), control1: at(0.28, -0.06), control2: at(0.78, -0.04))
        p.addCurve(to: at(0.5, 0.72), control1: at(0.75, 0.5), control2: at(0.48, 0.48))
        p.move(to: at(0.49, 0.95)); p.addLine(to: at(0.51, 0.97))
        return p
    }
}

/// Une marque au crayon gras : trait épais, bords irréguliers. `amount` la dessine de 0 à 1.
struct GreaseMark: View {
    enum Kind { case circle, cross, star, line, question
        init(_ d: Decision) { self = d == .keep ? .circle : d == .delete ? .cross : .star }
    }
    let kind: Kind
    var amount: CGFloat = 1
    var width: CGFloat = 5
    var color: Color? = nil

    private var shape: AnyShape {
        switch kind {
        case .circle: AnyShape(GreaseCircle())
        case .cross: AnyShape(GreaseCross())
        case .star: AnyShape(GreaseStar())
        case .line: AnyShape(GreaseLine())
        case .question: AnyShape(GreaseQuestion())
        }
    }
    private var tint: Color {
        color ?? { switch kind { case .circle: TriTheme.accent; case .star, .question: TriTheme.star; default: TriTheme.danger } }()
    }
    var body: some View {
        ZStack {
            stroke(width, 1)
            stroke(width * 0.45, 0.8).offset(x: width * 0.42, y: -width * 0.3)
            stroke(width * 0.3, 0.6).offset(x: -width * 0.5, y: width * 0.42)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
    private func stroke(_ w: CGFloat, _ o: Double) -> some View {
        shape.trim(from: 0, to: amount).stroke(tint.opacity(o), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round))
    }
}

/// Le trait qui se dessine pendant le geste : il est complet quand le choix est validé
struct SwipeMark: View {
    let offset: CGSize
    static func choice(_ o: CGSize) -> (kind: GreaseMark.Kind, amount: CGFloat)? {
        let up = -o.height
        if up > 30, abs(o.width) < 70 { return (.star, min(1, up / 120)) }
        if up < -30, abs(o.width) < 70 { return (.question, min(1, -up / 120)) }
        if abs(o.width) > 8 { return (o.width > 0 ? .circle : .cross, min(1, abs(o.width) / 110)) }
        return nil
    }
    var body: some View {
        if let c = Self.choice(offset) { GreaseMark(kind: c.kind, amount: c.amount, width: 13).padding(22).frame(maxHeight: c.kind == .question ? 260 : nil) }
    }
}

// MARK: Chiffres

/// Très grand nombre compressé, unité en petit à côté
struct BigSize: View {
    let bytes: Int64
    var size: CGFloat = 120
    var approx = false
    var color: Color = TriTheme.text
    var body: some View {
        let p = Fmt.parts(bytes)
        HStack(alignment: .firstTextBaseline, spacing: size * 0.06) {
            Text((approx ? "≈" : "") + p.value).font(.big(size)).contentTransition(.numericText())
            Text(p.unit).font(.big(size * 0.36))
        }
        .foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Fmt.size(bytes))
    }
}

extension Font {
    /// Chiffres et titres courts seulement : jamais de texte long en compressé
    static func big(_ size: CGFloat) -> Font { .system(size: size, weight: .black).width(.compressed).leading(.tight) }
    static let edge = Font.system(.caption, design: .monospaced).weight(.medium)
}

struct Rule: View {
    var weight: CGFloat = 1
    var body: some View { Rectangle().fill(TriTheme.text.opacity(weight > 1 ? 1 : 0.22)).frame(height: weight).accessibilityHidden(true) }
}

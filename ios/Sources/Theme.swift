import SwiftUI

// MARK: - Système de design Tri (une seule source pour couleurs, rayons, espacements)

enum TriTheme {
    /// Table lumineuse le jour, chambre noire (lampe rouge) la nuit
    private static func light(_ day: UInt32, _ night: UInt32) -> Color {
        Color(UIColor { UIColor(Color(hex: $0.userInterfaceStyle == .dark ? night : day)) })
    }
    static let background = light(0xE7E8E6, 0x160504)
    static let tableLight = light(0xFFFFFF, 0x35100B)
    static let surface2 = light(0xD3D5D3, 0x431811)
    static let text = light(0x111316, 0xFFD2C7)
    static let text2 = light(0x50534F, 0xD79A8C)
    /// Pellicule
    static let film = light(0x111316, 0x050101)
    // Trois couleurs, trois actions : garder, jeter, favori
    static let accent = light(0x1F3FE0, 0x8FA2FF)
    static let danger = light(0xD8330F, 0xFF6A48)
    static let star = Color(hex: 0xF5B800)
    /// Aplats des boutons de choix : les mêmes jour et nuit, la lampe change l'ambiance, pas le langage
    static let deleteFill = Color(hex: 0xD8330F), keepFill = Color(hex: 0x1F3FE0)
    static let onColor = light(0xFFFFFF, 0x160504)

    static let margin: CGFloat = 20
    static let radius: CGFloat = 3
    static let buttonHeight: CGFloat = 60
}

/// Réglage « Lumière » de l'app
enum LightMode: String, CaseIterable, Identifiable {
    case table = "Table lumineuse", darkroom = "Chambre noire", auto = "Comme l'iPhone"
    var id: String { rawValue }
    var scheme: ColorScheme? { self == .table ? .light : self == .darkroom ? .dark : nil }
}

extension ShapeStyle where Self == Color {
    static var triAccent: Color { TriTheme.accent }
    static var triSurface2: Color { TriTheme.surface2 }
    static var triDanger: Color { TriTheme.danger }
    static var triText2: Color { TriTheme.text2 }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// Bloc posé sur la table : un filet au-dessus, pas de carte
struct TriBlock: ViewModifier {
    func body(content: Content) -> some View {
        VStack(alignment: .leading, spacing: 14) { Rule(); content }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
extension View {
    func triBlock() -> some View { modifier(TriBlock()) }
}

/// Amorce de pellicule : le coin entaillé qu'on glisse dans l'appareil
struct LeaderShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let cut = min(34, r.width * 0.12), h = r.height * 0.4
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - cut - 10, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX - cut, y: r.minY + 10), control: CGPoint(x: r.maxX - cut, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - cut, y: r.minY + h - 8))
        p.addQuadCurve(to: CGPoint(x: r.maxX - cut + 8, y: r.minY + h), control: CGPoint(x: r.maxX - cut, y: r.minY + h))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + h))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

struct TriPrimaryButton: View {
    let title: String
    var symbol: String? = nil
    var color: Color = TriTheme.text
    var busy = false
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if busy { ProgressView().tint(TriTheme.onColor) } else if let symbol { Image(systemName: symbol) }
                Text(title).font(.headline).contentTransition(.numericText()).dynamicTypeSize(...DynamicTypeSize.accessibility2)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: TriTheme.buttonHeight)
            .background(enabled || busy ? color : TriTheme.surface2, in: LeaderShape())
            .contentShape(Rectangle())
            .foregroundStyle(enabled || busy ? TriTheme.onColor : TriTheme.text2)
        }
        .buttonStyle(PressStyle())
        .allowsHitTesting(!busy)
    }
}

/// Bouton rond d'en-tête (cible tactile de 44 pt)
struct CircleIcon: View {
    let symbol: String
    let label: String
    var onPhoto = false
    let action: () -> Void
    var body: some View {
        Button(action: action) { CircleIconLabel(symbol: symbol, onPhoto: onPhoto) }
            .buttonStyle(PressStyle())
            .accessibilityLabel(label)
    }
}
struct CircleIconLabel: View {
    let symbol: String
    /// Posé sur une photo ou une vidéo : fond de pellicule pour rester lisible
    var onPhoto = false
    var body: some View {
        Image(systemName: symbol).font(.system(size: 18, weight: .semibold)).foregroundStyle(onPhoto ? .white : TriTheme.text)
            .frame(width: 44, height: 44).background(onPhoto ? TriTheme.film : .clear).contentShape(Rectangle())
    }
}

/// Élément d'en-tête posé à même la table, sans la bulle de verre d'iOS 26
struct TriBarItem<Label: View>: ToolbarContent {
    let placement: ToolbarItemPlacement
    @ViewBuilder let label: Label
    var body: some ToolbarContent {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            ToolbarItem(placement: placement) { label }.sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: placement) { label }
        }
        #else
        ToolbarItem(placement: placement) { label }
        #endif
    }
}
/// La croix en haut à gauche, la même sur tous les écrans
struct TriClose: ToolbarContent {
    let action: () -> Void
    var body: some ToolbarContent {
        TriBarItem(placement: .topBarLeading) { CircleIcon(symbol: "xmark", label: "Fermer", action: action) }
    }
}
/// Action en toutes lettres à droite de l'en-tête
struct TriBarText: ToolbarContent {
    let title: String
    let action: () -> Void
    var body: some ToolbarContent {
        TriBarItem(placement: .topBarTrailing) {
            Button(action: action) { Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(TriTheme.text).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
                .buttonStyle(PressStyle())
        }
    }
}

/// Rien à montrer : dit en grand, comme le reste de l'app
/// Rien à montrer : une vue vide, une phrase, et une sortie
struct TriEmpty: View {
    let title: String
    let text: String
    /// Faux dans un onglet : il n'y a rien à fermer
    var back = true
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            FilmBase().overlay { Rectangle().fill(TriTheme.tableLight).padding(.vertical, 18).padding(.horizontal, 7) }
                .frame(width: 176, height: 146).accessibilityHidden(true)
            Text(title).font(.big(52)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            Text(text).font(.body).foregroundStyle(.triText2).fixedSize(horizontal: false, vertical: true)
            if back { TriPrimaryButton(title: "Retour") { dismiss() }.padding(.top, 8) }
        }
        .padding(TriTheme.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

/// Avancement en grand : un « 0 ko » immobile pendant la première vidéo ferait croire à un blocage
struct BigPercent: View {
    let value: Double
    @ScaledMetric(relativeTo: .largeTitle) private var scale = 1.0
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("\(Int(min(1, max(0, value)) * 100))").font(.big(128 * min(scale, 1.15))).contentTransition(.numericText())
            Text("%").font(.big(48 * min(scale, 1.15)))
        }
        .lineLimit(1).minimumScaleFactor(0.5)
        .animation(.snappy, value: Int(value * 100))
        .accessibilityHidden(true)   // dit par la pellicule
    }
}

/// Avancement : la pellicule se déroule sur sa piste, visible aussi dans la chambre noire
struct TriProgress: View {
    let value: Double
    /// Ce qui est traité : les vraies vues se développent avec l'avancement
    var items: [MediaItem] = []
    private var views: [MediaItem] {
        let n = min(items.count, 6)
        return (0..<n).map { items[$0 * items.count / n] }
    }
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                if items.isEmpty {
                    Rectangle().fill(.triSurface2)
                    FilmBase().frame(width: min(g.size.width, max(26, g.size.width * value)))
                } else {
                    FilmBase()
                    strip.opacity(0.22)
                    strip.mask(alignment: .leading) { Rectangle().frame(width: g.size.width * min(1, max(0, value))) }
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Avancement")
        .accessibilityValue("\(Int(value * 100)) %")
    }
    private var strip: some View {
        HStack(spacing: 3) {
            ForEach(views) { it in
                Color.clear.overlay(AssetImage(asset: it.asset, target: CGSize(width: 360 / CGFloat(views.count), height: 120))).clipped()
            }
        }
        .padding(.vertical, 13).padding(.horizontal, 3)
    }
}

/// Reçu d'une opération : ce qui a été traité, ce que ça pèse, ce qu'on gagne vraiment
struct Receipt: View {
    let rows: [(name: String, value: String)]
    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                Rule()
                HStack(alignment: .firstTextBaseline) {
                    Text(r.name).foregroundStyle(i == rows.count - 1 ? TriTheme.text : TriTheme.text2)
                    Spacer(minLength: 12)
                    Text(r.value).monospacedDigit()
                }
                .font(i == rows.count - 1 ? .subheadline.bold() : .subheadline).padding(.vertical, 9)
                .accessibilityElement(children: .combine)
            }
            Rule()
        }
    }
}

/// Choix parmi quelques valeurs : des cases carrées, la choisie est pleine
struct TriSegments<T: Hashable>: View {
    let label: String
    let options: [(value: T, title: String)]
    @Binding var selection: T
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.value) { o in
                let on = o.value == selection
                Button { withAnimation(.snappy) { selection = o.value } } label: {
                    Text(o.title).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(on ? TriTheme.text : .clear).foregroundStyle(on ? TriTheme.onColor : TriTheme.text)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .opacity(enabled || on ? 1 : 0.4)   // le choix en cours reste lisible
                .accessibilityLabel("\(label), \(o.title)")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .overlay(Rectangle().strokeBorder(TriTheme.text.opacity(enabled ? 1 : 0.4), lineWidth: 1.5))
    }
}

/// Écran de fin unique : le chiffre, puis ta planche-contact annotée
struct TriEndScreen<Actions: View>: View {
    var bytes: Int64? = nil
    let title: String
    var message: String? = nil
    var sheet: [(item: MediaItem, decision: Decision)] = []
    /// Toucher une photo de la planche change son choix
    var flip: ((MediaItem) -> Void)? = nil
    /// Faux quand la table est déjà dessous
    var table = true
    @ViewBuilder let actions: Actions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn = false
    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let bytes { BigSize(bytes: bytes, size: flip == nil ? 128 : 84) }
                    Text(title).font(.title2.bold())
                    if let message {
                        Text(message).font(.subheadline).foregroundStyle(.triText2).fixedSize(horizontal: false, vertical: true)
                    }
                    if !sheet.isEmpty { contact.padding(.top, 12) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, TriTheme.margin).padding(.top, flip == nil ? 40 : 16).padding(.bottom, 20)
            }
            VStack(spacing: 10) { actions }.padding(.horizontal, TriTheme.margin).padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { if table { TableBackground() } }
        .onAppear { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.6).delay(0.1)) { drawn = true } }
    }
    private var contact: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: flip == nil ? min(4, max(2, sheet.count)) : min(5, sheet.count)), spacing: 3) {
            ForEach(sheet.prefix(60), id: \.item.id) { e in
                let cell = Color.clear.aspectRatio(1, contentMode: .fit)
                    .overlay(AssetImage(asset: e.item.asset, target: sheet.count > 4 ? CGSize(width: 90, height: 90) : CGSize(width: 180, height: 180)))
                    .clipped().contentShape(Rectangle())   // une image large ne prend pas les touches de sa voisine
                    .overlay { GreaseMark(kind: .init(e.decision), amount: drawn ? 1 : 0, width: flip == nil ? 4 : 3.5).padding(flip == nil ? 9 : 14) }
                if let flip {
                    Button { UIImpactFeedbackGenerator(style: .light).impactOccurred(); flip(e.item) } label: { cell }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(e.item.isVideo ? "Vidéo" : "Photo") du \(Fmt.date(e.item.date)), \(e.decision == .delete ? "à jeter" : e.decision == .keep ? "gardée" : "favorite")")
                        .accessibilityHint(e.decision == .favorite ? "" : "Change le choix")
                } else { cell }
            }
        }
        .padding(6).background(TriTheme.film)
        .frame(maxWidth: flip == nil || sheet.count > 3 ? .infinity : 130 * CGFloat(sheet.count))   // pas de film vide
        .accessibilityElement(children: flip == nil ? .ignore : .contain)
        .accessibilityLabel("Planche de ton tri : \(sheet.filter { $0.decision == .delete }.count) à jeter, \(sheet.filter { $0.decision != .delete }.count) à garder")
    }
}

struct TriSecondaryButton: View {
    let title: String
    var symbol: String? = nil
    var color = TriTheme.text
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol { Image(systemName: symbol) }
                Text(title).font(.headline)
            }
            .frame(maxWidth: .infinity, minHeight: 50)
            .overlay(Rectangle().strokeBorder(color, lineWidth: 1.5))
            .contentShape(Rectangle())
            .foregroundStyle(color)
        }
        .buttonStyle(PressStyle())
    }
}

struct TriSectionHeader: View {
    let title: String
    var subtitle: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.big(34))
            if let subtitle { Text(subtitle).font(.footnote).foregroundStyle(.triText2) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 18)
        .accessibilityAddTraits(.isHeader)
    }
}

struct PressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(duration: 0.25), value: configuration.isPressed)
    }
}

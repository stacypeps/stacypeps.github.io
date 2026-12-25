import SwiftUI

// MARK: - Système de design Tri (une seule source pour couleurs, rayons, espacements)

enum TriTheme {
    // Les couleurs d'iOS, plus une : le jaune de Bazarde en sombre, le noir en clair (le jaune ne se lit pas sur blanc)
    static let background = Color(.systemBackground)
    static let surface2 = Color(.secondarySystemBackground)
    static let text = Color(.label)
    static let text2 = Color(.secondaryLabel)
    static let accent = Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 1, green: 0.84, blue: 0.04, alpha: 1) : UIColor(white: 0.07, alpha: 1) })
    /// Écrit sur l'accent
    static let onAccent = Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.07, alpha: 1) : .white })
    static let danger = Color(.systemRed)
    static let star = Color(.systemPink)
    static let onColor = Color.white

    static let margin: CGFloat = 20
    static let radius: CGFloat = 12
    static let buttonHeight: CGFloat = 50
}

/// Réglage « Apparence » de l'app
enum LightMode: String, CaseIterable, Identifiable {
    case auto = "Comme l'iPhone", light = "Clair", dark = "Sombre"
    var id: String { rawValue }
    var scheme: ColorScheme? { self == .light ? .light : self == .dark ? .dark : nil }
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

struct TriBlock: ViewModifier {
    func body(content: Content) -> some View { content.frame(maxWidth: .infinity, alignment: .leading) }
}
extension View {
    func triBlock() -> some View { modifier(TriBlock()) }
}

struct TriPrimaryButton: View {
    let title: String
    var symbol: String? = nil
    var color: Color = TriTheme.accent
    var busy = false
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled
    private var ink: Color { color == TriTheme.accent ? TriTheme.onAccent : TriTheme.onColor }
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if busy { ProgressView().tint(ink) } else if let symbol { Image(systemName: symbol) }
                Text(title).font(.headline).contentTransition(.numericText()).dynamicTypeSize(...DynamicTypeSize.accessibility2)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: TriTheme.buttonHeight)
            .background(enabled || busy ? color : TriTheme.surface2, in: Capsule())
            .contentShape(Capsule())
            .foregroundStyle(enabled || busy ? ink : TriTheme.text2)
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
    /// Posé sur une photo ou une vidéo : voile sombre pour rester lisible
    var onPhoto = false
    var body: some View {
        Image(systemName: symbol).font(.system(size: 18, weight: .semibold)).foregroundStyle(onPhoto ? .white : TriTheme.text)
            .frame(width: 44, height: 44).background { if onPhoto { Circle().fill(.black.opacity(0.45)) } }.contentShape(Rectangle())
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

/// Rien à montrer : l'écran vide d'iOS, et une sortie
struct TriEmpty: View {
    let title: String
    let text: String
    /// Faux dans un onglet : il n'y a rien à fermer
    var back = true
    var symbol = "photo.on.rectangle.angled"
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: symbol)
        } description: { Text(text).foregroundStyle(.triText2) } actions: {
            if back { Button("Retour") { dismiss() }.font(.headline).buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.large) }
        }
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
        .accessibilityHidden(true)   // dit par la barre
    }
}

struct TriProgress: View {
    let value: Double
    var body: some View {
        ProgressView(value: min(1, max(0, value))).accessibilityLabel("Avancement")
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

struct TriSegments<T: Hashable>: View {
    let label: String
    let options: [(value: T, title: String)]
    @Binding var selection: T
    var body: some View {
        Picker(label, selection: $selection.animation(.snappy)) {
            ForEach(options, id: \.value) { Text($0.title).tag($0.value) }
        }
        .pickerStyle(.segmented)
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
                    .overlay { if e.decision == .delete { Color.black.opacity(0.45) } }
                    .clipShape(RoundedRectangle(cornerRadius: 6)).contentShape(Rectangle())   // une image large ne prend pas les touches de sa voisine
                    .overlay(alignment: .bottomTrailing) { ChoiceMark(kind: .init(e.decision), amount: drawn ? 1 : 0).padding(4) }
                if let flip {
                    Button { UIImpactFeedbackGenerator(style: .light).impactOccurred(); flip(e.item) } label: { cell }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(e.item.isVideo ? "Vidéo" : "Photo") du \(Fmt.date(e.item.date)), \(e.decision == .delete ? "à jeter" : e.decision == .keep ? "gardée" : "favorite")")
                        .accessibilityHint(e.decision == .favorite ? "" : "Change le choix")
                } else { cell }
            }
        }
                .frame(maxWidth: flip == nil || sheet.count > 3 ? .infinity : 130 * CGFloat(sheet.count))
        .accessibilityElement(children: flip == nil ? .ignore : .contain)
        .accessibilityLabel("Planche de ton tri : \(sheet.filter { $0.decision == .delete }.count) à jeter, \(sheet.filter { $0.decision != .delete }.count) à garder")
    }
}

struct TriSecondaryButton: View {
    let title: String
    var symbol: String? = nil
    var color = TriTheme.accent
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol { Image(systemName: symbol) }
                Text(title).font(.headline)
            }
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(TriTheme.surface2, in: Capsule())
            .contentShape(Capsule())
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
            Text(title).font(.title2.bold())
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

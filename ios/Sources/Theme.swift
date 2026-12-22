import SwiftUI

// MARK: - Système de design Tri (une seule source pour couleurs, rayons, espacements)

enum TriTheme {
    /// Table lumineuse le jour, chambre noire (lampe rouge) la nuit
    private static func light(_ day: UInt32, _ night: UInt32) -> Color {
        Color(UIColor { UIColor(Color(hex: $0.userInterfaceStyle == .dark ? night : day)) })
    }
    static let background = light(0xDDE3E7, 0x160504)
    static let tableLight = light(0xFAFCFD, 0x35100B)
    static let surface2 = light(0xCBD3D9, 0x431811)
    static let text = light(0x111316, 0xFFD2C7)
    static let text2 = light(0x4C555D, 0xD79A8C)
    /// Pellicule
    static let film = light(0x111316, 0x050101)
    // Trois couleurs, trois actions : garder, jeter, favori
    static let accent = light(0x1F3FE0, 0x8FA2FF)
    static let danger = light(0xD8330F, 0xFF6A48)
    static let star = Color(hex: 0xF5B800)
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
                Text(title).font(.headline).contentTransition(.numericText())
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

/// Écran de fin unique : le chiffre, puis ta planche-contact annotée
struct TriEndScreen<Actions: View>: View {
    var bytes: Int64? = nil
    let title: String
    var message: String? = nil
    var sheet: [(item: MediaItem, decision: Decision)] = []
    @ViewBuilder let actions: Actions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn = false
    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let bytes { BigSize(bytes: bytes, size: 128) }
                    Text(title).font(.title2.bold())
                    if let message {
                        Text(message).font(.subheadline).foregroundStyle(.triText2).fixedSize(horizontal: false, vertical: true)
                    }
                    if !sheet.isEmpty { contact.padding(.top, 12) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, TriTheme.margin).padding(.top, 40).padding(.bottom, 20)
            }
            VStack(spacing: 10) { actions }.padding(.horizontal, TriTheme.margin).padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(TableBackground())
        .onAppear { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.9).delay(0.2)) { drawn = true } }
    }
    private var contact: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 4), spacing: 3) {
            ForEach(sheet.prefix(60), id: \.item.id) { e in
                Color.clear.aspectRatio(1, contentMode: .fit)
                    .overlay(AssetImage(asset: e.item.asset, target: CGSize(width: 90, height: 90)))
                    .clipped()
                    .overlay { GreaseMark(kind: .init(e.decision), amount: drawn ? 1 : 0, width: 4).padding(9) }
            }
        }
        .padding(6).background(TriTheme.film)
        .accessibilityElement()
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

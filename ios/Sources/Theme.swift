import SwiftUI

// MARK: - Système de design Tri (une seule source pour couleurs, rayons, espacements)

enum TriTheme {
    static let background = Color(hex: 0x090B0A)
    static let surface = Color(hex: 0x141816)
    static let surface2 = Color(hex: 0x1B211D)
    static let accent = Color(hex: 0xB8F27C)
    static let mint = Color(hex: 0x8FE0B7)
    static let text = Color(hex: 0xF4F6F2)
    static let text2 = Color(hex: 0xA0A8A1)
    static let separator = Color.white.opacity(0.07)
    static let danger = Color(red: 1, green: 0.36, blue: 0.38)
    static let info = Color(red: 0.42, green: 0.65, blue: 1)

    static let margin: CGFloat = 20
    static let radiusS: CGFloat = 16
    static let radiusL: CGFloat = 24
    static let buttonHeight: CGFloat = 56
}

extension ShapeStyle where Self == Color {
    static var triAccent: Color { TriTheme.accent }
    static var triMint: Color { TriTheme.mint }
    static var triSurface: Color { TriTheme.surface }
    static var triSurface2: Color { TriTheme.surface2 }
    static var triDanger: Color { TriTheme.danger }
    static var triInfo: Color { TriTheme.info }
    static var triText2: Color { TriTheme.text2 }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// Surface de carte cohérente
struct TriCard: ViewModifier {
    var radius: CGFloat = TriTheme.radiusL
    var padding: CGFloat = 18
    func body(content: Content) -> some View {
        content.padding(padding)
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(.triSurface))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(TriTheme.separator))
    }
}
extension View {
    func triCard(radius: CGFloat = TriTheme.radiusL, padding: CGFloat = 18) -> some View { modifier(TriCard(radius: radius, padding: padding)) }
}

struct TriPrimaryButton: View {
    let title: String
    var symbol: String? = nil
    var color: Color = TriTheme.accent
    var foreground: Color = .black
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol { Image(systemName: symbol) }
                Text(title).font(.headline)
            }
            .frame(maxWidth: .infinity, minHeight: TriTheme.buttonHeight)
            .background(color, in: RoundedRectangle(cornerRadius: TriTheme.radiusS, style: .continuous))
            .foregroundStyle(foreground)
        }
        .buttonStyle(PressStyle())
    }
}

struct TriSecondaryButton: View {
    let title: String
    var symbol: String? = nil
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol { Image(systemName: symbol) }
                Text(title).font(.headline)
            }
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(.triSurface2, in: RoundedRectangle(cornerRadius: TriTheme.radiusS, style: .continuous))
            .foregroundStyle(TriTheme.text)
        }
        .buttonStyle(PressStyle())
    }
}

struct TriSectionHeader: View {
    let title: String
    var subtitle: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.title3.weight(.semibold))
            if let subtitle { Text(subtitle).font(.footnote).foregroundStyle(.triText2) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 10)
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

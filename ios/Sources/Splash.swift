import SwiftUI

// MARK: - L'ouverture : le B s'ouvre, avale quatre photos et claque. L'app se charge dessous, on n'attend rien.

struct Splash: View {
    /// Le logo est au repos : c'est là qu'on construit l'app dessous, l'à-coup ne se voit pas
    let rest: () -> Void
    let done: () -> Void
    @State private var start: Date?
    @State private var leave: Date?
    @State private var clap = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    static let shut = 0.62, still = 0.86, end = 1.22

    var body: some View {
        TimelineView(.animation) { tl in
            let t = leave.map { Self.still + max(0, tl.date.timeIntervalSince($0)) } ?? start.map { min(Self.still, max(0, tl.date.timeIntervalSince($0))) } ?? 0
            Canvas { c, size in Self.draw(&c, size, t) }
        }
        .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
        .sensoryFeedback(.impact(weight: .heavy, intensity: 1), trigger: clap)
        .task {
            if !reduceMotion {
                try? await Task.sleep(for: .milliseconds(260))   // iOS finit de fondre son écran de lancement, le même logo
                start = Date()
                try? await Task.sleep(for: .seconds(Self.shut)); clap = true
                try? await Task.sleep(for: .seconds(Self.still - Self.shut))
            }
            rest()
            guard !reduceMotion else { return done() }
            try? await Task.sleep(for: .milliseconds(60))
            leave = Date()
            try? await Task.sleep(for: .seconds(Self.end - Self.still))
            done()
        }
    }

    /// Avancement entre deux instants, de 0 à 1
    private static func part(_ t: Double, _ a: Double, _ b: Double) -> Double { min(1, max(0, (t - a) / (b - a))) }

    /// Le logo du film, repère 1024 : une photo a deux petits coins à gauche et un grand arrondi à droite
    private static func sheet(_ w: CGFloat, _ h: CGFloat) -> Path {
        UnevenRoundedRectangle(topLeadingRadius: 30, bottomLeadingRadius: 30, bottomTrailingRadius: h / 2, topTrailingRadius: h / 2, style: .circular).path(in: CGRect(x: 0, y: 0, width: w, height: h))
    }

    static func draw(_ c: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        // Ouverture du couvercle : repos 14°, grande ouverture, claque, rebond
        let open = part(t, 0, 0.24), slam = part(t, 0.5, shut), after = max(0, t - shut)
        let angle = t < shut ? 14 + 44 * (1 - pow(1 - open, 3)) - 58 * pow(slam, 3) : 14 * (1 - exp(-9 * after) * cos(26 * after))
        let hit = after > 0 ? exp(-11 * after) * cos(24 * after) : 0
        let exit = pow(part(t, still, end), 2)

        // Le fond s'ouvre depuis le logo : un trou rond qui grandit laisse voir l'app
        let mid = CGPoint(x: size.width / 2, y: size.height / 2), far = hypot(size.width, size.height) / 2 + 40
        var hole = Path(CGRect(origin: .zero, size: size))
        if exit > 0 { hole.addEllipse(in: CGRect(x: mid.x - far * exit, y: mid.y - far * exit, width: 2 * far * exit, height: 2 * far * exit)) }
        c.fill(hole, with: .color(TriTheme.background), style: FillStyle(eoFill: true))
        if exit > 0 {   // un anneau jaune mène l'ouverture
            let w = 90 * (1 - exit) + 6, r = far * exit
            c.stroke(Path(ellipseIn: CGRect(x: mid.x - r, y: mid.y - r, width: 2 * r, height: 2 * r)), with: .color(brand), lineWidth: w)
        }

        var g = c
        let k = 103.0 / 660 * (1 + 0.5 * exit)
        g.opacity = 1 - part(t, still + 0.04, still + 0.2)
        g.translateBy(x: mid.x, y: mid.y)
        g.scaleBy(x: k * (1 + 0.16 * hit), y: k * (1 - 0.2 * hit))
        g.translateBy(x: -480, y: -475)

        // Les photos plongent dans la bouche, l'une après l'autre
        let from: [(x: Double, y: Double, turn: Double, tint: Color)] = [(1900, -900, 70, .white), (2100, 500, -50, Color(red: 1, green: 0.23, blue: 0.19)), (1500, -1500, 110, Color(white: 0.55)), (2200, -200, -95, .white)]
        for (i, f) in from.enumerated() {
            let p = part(t, 0.08 + 0.075 * Double(i), 0.36 + 0.075 * Double(i)), q = p * p * (3 - 2 * p)
            guard p > 0, p < 1 else { continue }
            var d = g
            d.translateBy(x: f.x + (430 - f.x) * q, y: f.y + (480 - f.y) * q - 260 * sin(.pi * q))
            d.rotate(by: .degrees(f.turn * (1 - q) - 12)); d.scaleBy(x: 1 - 0.6 * q, y: 1 - 0.6 * q)
            d.fill(Path(roundedRect: CGRect(x: -170, y: -215, width: 340, height: 430), cornerRadius: 44), with: .color(f.tint))
        }

        var low = g; low.translateBy(x: 236, y: 531)
        low.fill(sheet(560, 316), with: .color(brand))
        var lid = g; lid.translateBy(x: 236, y: 511); lid.rotate(by: .degrees(-angle)); lid.translateBy(x: 0, y: -306)
        lid.fill(sheet(500, 306), with: .color(brand))

        // Le choc : des traits partent de la bouche
        let burst = part(t, shut, shut + 0.26)
        if burst > 0, burst < 1 {
            for i in 0..<7 {
                let a = (-62 + Double(i) * 124 / 6) * .pi / 180, r0 = 380 + 330 * (1 - pow(1 - burst, 2)), r1 = r0 + 170 * (1 - burst)
                var l = Path(); l.move(to: CGPoint(x: 480 + r0 * cos(a), y: 521 + r0 * sin(a))); l.addLine(to: CGPoint(x: 480 + r1 * cos(a), y: 521 + r1 * sin(a)))
                g.stroke(l, with: .color(brand), style: StrokeStyle(lineWidth: 34 * (1 - burst) + 4, lineCap: .round))
            }
        }
    }
    private static let brand = Color(red: 1, green: 214 / 255, blue: 10 / 255)
}

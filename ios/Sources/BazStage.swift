import SwiftUI
import Photos

// MARK: - Baz au travail : tes vraies photos défilent, il les regarde, dit ce qu'il voit et les avale. La lumière prend leurs couleurs.

/// Les couleurs des dernières photos lues. Seule la lumière les écoute : l'écran ne se redessine pas à chaque photo avalée.
@MainActor @Observable final class Glow { var colors = BazLight.rest }

/// La lumière autour de l'écran. Le flou est dessiné une seule fois, puis un dégradé tourne dessous : l'analyse garde toute la puissance de l'iPhone.
struct BazLight: View {
    let glow: Glow
    @State private var ring: UIImage?
    @State private var turn = false
    @State private var breath = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { g in
            let side = hypot(g.size.width, g.size.height)
            Group {
                if let ring {
                    AngularGradient(colors: glow.colors + glow.colors.prefix(1), center: .center)
                        .frame(width: side, height: side)
                        .rotationEffect(.degrees(turn ? 360 : 0))
                        .position(x: g.size.width / 2, y: g.size.height / 2)
                        .mask { Image(uiImage: ring).resizable() }
                        .opacity(breath ? 1 : 0.7)
                        .onAppear {
                            guard !reduceMotion else { breath = true; return }
                            withAnimation(.linear(duration: 7).repeatForever(autoreverses: false)) { turn = true }
                            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { breath = true }
                        }
                }
            }
            .task(id: g.size) { ring = Self.draw(g.size) }
        }
        .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
    private static func draw(_ size: CGSize) -> UIImage? {
        guard size.width > 1, size.height > 1 else { return nil }
        let r = ImageRenderer(content: ZStack {
            RoundedRectangle(cornerRadius: 54, style: .continuous).strokeBorder(lineWidth: 26).blur(radius: 20)
            RoundedRectangle(cornerRadius: 54, style: .continuous).strokeBorder(lineWidth: 5).blur(radius: 2)
        }.frame(width: size.width, height: size.height))
        r.scale = 1
        return r.uiImage
    }
    static let sun = Color(red: 1, green: 0.84, blue: 0.04)
    static let rest: [Color] = [sun, .orange, Color(red: 1, green: 0.36, blue: 0.3), sun, .orange]
}

/// La bouche, qu'on peut ouvrir et fermer en douceur
struct BazFace: Shape {
    var angle: Double
    var animatableData: Double { get { angle } set { angle = newValue } }
    func path(in r: CGRect) -> Path { BazMark.shape(r.width, angle: angle) }
}

struct BazStage: View {
    let glow: Glow
    @Environment(Library.self) private var lib
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Bite: Identifiable { let item: MediaItem; let image: UIImage; let color: Color?; var id: String { item.id } }
    @State private var belt: [Bite] = []
    @State private var known: [String] = []
    @State private var angle = 14.0
    @State private var gulp = false
    @State private var scan: CGFloat = 0
    @State private var word: String?
    @State private var eaten: String?
    @State private var bites = 0
    /// Le sujet qui vient de gagner une photo, et la couleur de l'onde
    @State private var hit: Topic?
    @State private var wave = Color.clear
    private static let face: CGFloat = 132, tile: CGFloat = 104, gap: CGFloat = 10, height: CGFloat = 168

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            title
            ZStack(alignment: .topLeading) {
                ForEach(Array(belt.enumerated()), id: \.element.id) { i, b in photo(b, i) }
                if !reduceMotion, bites > 0 { Ripple(color: wave).id(bites).frame(width: Self.face, height: Self.face).offset(y: 12) }
                BazFace(angle: angle).fill(TriTheme.accent).zIndex(2)
                    .frame(width: Self.face, height: Self.face)
                    .scaleEffect(x: gulp ? 1.1 : 1, y: gulp ? 0.88 : 1, anchor: .bottom)
                    .offset(y: 12)
            }
            .frame(maxWidth: .infinity, minHeight: Self.height, maxHeight: Self.height, alignment: .topLeading)
            .accessibilityHidden(true)
            subjects
        }
        // Les premières bouchées se sentent, puis le téléphone se tait
        .sensoryFeedback(trigger: bites) { _, n in n <= 12 ? .impact(flexibility: .soft, intensity: 0.7) : nil }
        .task { await work() }
    }

    private var title: some View {
        let t = Text("Baz analyse ton iPhone").font(.title.bold())
        return t.overlay { if !reduceMotion { Shine().mask(t).accessibilityHidden(true) } }.accessibilityAddTraits(.isHeader)
    }
    /// Un reflet passe sur le titre
    private struct Shine: View {
        @State private var on = false
        var body: some View {
            GeometryReader { g in
                LinearGradient(colors: [.clear, .orange, BazLight.sun, .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: g.size.width * 0.5).offset(x: on ? g.size.width * 1.2 : -g.size.width * 0.6)
            }
            .onAppear { withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: false)) { on = true } }
        }
    }

    /// Chaque bouchée fait une onde, de la couleur de la photo
    private struct Ripple: View {
        let color: Color
        @State private var out = false
        var body: some View {
            Circle().strokeBorder(color, lineWidth: out ? 1 : 12).scaleEffect(out ? 1.9 : 0.8).opacity(out ? 0 : 0.9)
                .onAppear { withAnimation(.easeOut(duration: 0.7)) { out = true } }
        }
    }

    private func photo(_ b: Bite, _ i: Int) -> some View {
        let gone = eaten == b.id, first = i == 0
        return Image(uiImage: b.image).resizable().scaledToFill()
            .frame(width: Self.tile, height: Self.tile)
            .overlay { if first, !gone { beam } }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(TriTheme.text.opacity(0.2)) }   // une capture noire se voit aussi
            .overlay(alignment: .bottom) {
                if first, !gone, let word {
                    Text(word).font(.footnote.weight(.bold)).fixedSize().foregroundStyle(TriTheme.onAccent)
                        .padding(.horizontal, 10).padding(.vertical, 5).background(TriTheme.accent, in: Capsule())
                        .offset(y: 16).transition(.scale(scale: 0.4, anchor: .top).combined(with: .opacity))
                }
            }
            .scaleEffect(gone ? 0.12 : first ? 1 : 0.86)
            .rotationEffect(.degrees(gone ? -35 : 0))
            .opacity(first || gone ? 1 : 0.55)
            .offset(x: gone ? 14 : Self.face + 10 + CGFloat(i) * (Self.tile + Self.gap), y: gone ? 34 : 24)
            .zIndex(first ? 1 : 0)
            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .identity))
    }
    /// Le regard de Baz : un trait de lumière traverse la photo
    private var beam: some View {
        LinearGradient(colors: [.clear, .orange.opacity(0.35), BazLight.sun.opacity(0.9), .white], startPoint: .leading, endPoint: .trailing)
            .frame(width: 60).offset(x: -Self.tile / 2 - 32 + scan * (Self.tile + 64)).blendMode(.plusLighter)
    }

    /// Ce qu'il a déjà reconnu, et les nombres qui montent
    @ViewBuilder private var subjects: some View {
        let top = lib.home.topics.filter { !$0.topic.isAlike }.prefix(8)
        if !lib.partial, !top.isEmpty {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(top) { p in
                        let on = hit == p.topic
                        HStack(spacing: 6) {
                            Text(p.topic.title).foregroundStyle(on ? TriTheme.onAccent : TriTheme.text)
                            Text(Fmt.count(p.count)).foregroundStyle(on ? AnyShapeStyle(TriTheme.onAccent) : AnyShapeStyle(.triText2)).monospacedDigit().contentTransition(.numericText())
                        }
                        .font(.subheadline.weight(.medium)).padding(.horizontal, 12).padding(.vertical, 8).background(on ? TriTheme.accent : TriTheme.surface2, in: Capsule())
                        .scaleEffect(on && !reduceMotion ? 1.12 : 1)
                        .accessibilityElement(children: .combine)
                    }
                }
                .animation(reduceMotion ? nil : .snappy, value: top.map(\.count))
            }
            .scrollIndicators(.hidden).scrollClipDisabled()
        }
    }

    // MARK: Le rythme : un regard, un mot, une bouchée. Seulement des photos que Baz vient vraiment de lire.

    private func move(_ a: Animation, _ change: () -> Void) { withAnimation(reduceMotion ? nil : a, change) }
    private func pause(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }

    private func work() async {
        while !Task.isCancelled {
            await fill()
            guard let b = belt.first else {   // rien de neuf à montrer : il respire
                move(.easeInOut(duration: 0.6)) { angle = angle > 18 ? 12 : 24 }
                await pause(600); continue
            }
            // Une photo sur quatre se regarde en détail. Les autres filent : il en lit bien plus qu'on ne peut en voir.
            let quick = belt.count > 1 && bites % 4 != 0 && !reduceMotion
            if quick { move(.easeOut(duration: 0.1)) { angle = 40 }; await pause(70) } else {
                scan = 0
                move(.easeInOut(duration: 0.42)) { scan = 1; angle = 34 }
                await pause(230)
                move(.spring(duration: 0.28, bounce: 0.45)) { word = lib.seen(b.item) }
                await pause(word == nil ? 160 : 460)
            }
            guard !Task.isCancelled else { return }
            move(.easeIn(duration: quick ? 0.13 : 0.2)) { eaten = b.id; word = nil; angle = 46 }
            await pause(quick ? 120 : 190)
            move(.easeOut(duration: 0.08)) { angle = 0; gulp = true }
            wave = b.color ?? BazLight.sun; bites += 1
            // La photo rejoint sa pile : son sujet s'allume
            move(.spring(duration: 0.25, bounce: 0.5)) { hit = lib.topic(of: b.item) }
            if let c = b.color { move(.easeInOut(duration: 0.7)) { glow.colors = [BazLight.sun, c] + glow.colors.dropFirst().prefix(3) } }
            scan = 0
            move(.snappy(duration: quick ? 0.2 : 0.34)) { belt.removeFirst(); eaten = nil }
            await pause(quick ? 60 : 90)
            move(.spring(duration: quick ? 0.25 : 0.4, bounce: 0.55)) { angle = 14; gulp = false }
            await pause(reduceMotion ? 900 : quick ? 80 : 200)
            move(.easeOut(duration: 0.3)) { hit = nil }
        }
    }

    private func fill() async {
        for it in lib.watched where belt.count < 4 && !known.contains(it.id) {
            known = known.suffix(60) + [it.id]
            guard let i = await Self.thumb(it.asset), !Task.isCancelled else { continue }
            let c = Self.tint(i)
            move(.snappy(duration: 0.34)) { belt.append(Bite(item: it, image: i, color: c)) }
        }
    }
    /// La vraie image si elle est ici, sinon la petite version
    private static func thumb(_ a: PHAsset) async -> UIImage? {
        for mode in [PHImageRequestOptionsDeliveryMode.highQualityFormat, .fastFormat] {
            let o = PHImageRequestOptions(); o.deliveryMode = mode; o.resizeMode = .fast; o.isNetworkAccessAllowed = false
            let i: UIImage? = await withCheckedContinuation { c in
                PHImageManager.default().requestImage(for: a, targetSize: CGSize(width: 320, height: 320), contentMode: .aspectFill, options: o) { i, _ in c.resume(returning: i) }
            }
            if let i { return i }
        }
        return nil
    }
    /// La couleur de la photo, ravivée pour faire de la lumière. Rien pour une image grise.
    private static func tint(_ i: UIImage) -> Color? {
        var p = [UInt8](repeating: 0, count: 4)
        guard let g = i.cgImage, let c = CGContext(data: &p, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.interpolationQuality = .medium; c.draw(g, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0
        UIColor(red: CGFloat(p[0]) / 255, green: CGFloat(p[1]) / 255, blue: CGFloat(p[2]) / 255, alpha: 1).getHue(&h, saturation: &s, brightness: &b, alpha: nil)
        return s < 0.1 || b < 0.08 ? nil : Color(hue: h, saturation: min(1, s * 1.5 + 0.35), brightness: 1)
    }
}

/// Le bouquet final : la lumière de l'écran se referme en une vague, une seule fois, quand Baz a vraiment tout lu
struct BazBurst: View {
    let colors: [Color]
    let done: () -> Void
    @State private var out = false
    var body: some View {
        GeometryReader { g in
            ZStack {
                ForEach(0..<3) { i in
                    Circle().strokeBorder(AngularGradient(colors: colors + colors.prefix(1), center: .center), lineWidth: out ? 6 : 70).blur(radius: out ? 14 : 5)
                        .frame(width: g.size.width, height: g.size.width).scaleEffect(out ? 2.9 : 0.05).opacity(out ? 0 : 1)
                        .animation(.easeOut(duration: 1.1).delay(Double(i) * 0.16), value: out)
                }
            }
            .position(x: g.size.width / 2, y: g.size.height * 0.24)
        }
        .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
        .task {
            out = true
            let tap = UIImpactFeedbackGenerator(style: .soft)
            for i in 0..<3 { tap.impactOccurred(intensity: 0.5 + Double(i) * 0.25); try? await Task.sleep(for: .milliseconds(160)) }
            try? await Task.sleep(for: .milliseconds(1000)); done()
        }
    }
}

/// Ce que Baz vient de trouver s'envole du total : « + 12 Mo »
struct GainPop: View {
    let bytes: Int64
    @State private var gain: Int64 = 0
    @State private var turn = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        ZStack {
            if gain > 0, !reduceMotion { Fly(text: "+ \(Fmt.size(gain))").id(turn) }
        }
        .accessibilityHidden(true)
        .onChange(of: bytes) { a, b in if b > a, a > 0 { gain = b - a; turn += 1 } }
    }
    private struct Fly: View {
        let text: String
        @State private var up = false
        @State private var gone = false
        var body: some View {
            Text(text).font(.headline).monospacedDigit().fixedSize().foregroundStyle(TriTheme.onAccent)
                .padding(.horizontal, 12).padding(.vertical, 6).background(TriTheme.accent, in: Capsule())
                .scaleEffect(up ? 1 : 0.4).offset(y: gone ? -46 : up ? -8 : 24).opacity(gone ? 0 : 1)
                .task {
                    withAnimation(.spring(duration: 0.35, bounce: 0.5)) { up = true }
                    try? await Task.sleep(for: .milliseconds(900))
                    withAnimation(.easeIn(duration: 0.4)) { gone = true }
                }
        }
    }
}

/// La fin : le total monte jusqu'à sa vraie valeur
struct CountUp: View {
    let bytes: Int64
    let run: Bool
    @State private var part = 1.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        BigSize(bytes: Int64(Double(bytes) * part), size: 128)
            .accessibilityElement(children: .ignore).accessibilityLabel(Fmt.size(bytes))
            .task {
                guard run, !reduceMotion else { return }
                for i in 0...24 { let x = Double(i) / 24; part = 1 - pow(1 - x, 3); try? await Task.sleep(for: .milliseconds(38)) }
                part = 1
                UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            }
    }
}

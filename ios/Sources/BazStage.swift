import SwiftUI
import Photos

// MARK: - Baz au travail : tes vraies photos défilent, il les regarde, dit ce qu'il voit et les avale. La lumière prend leurs couleurs.

/// La lumière autour de l'écran. Seul un dégradé tourne sous un cadre fixe : l'analyse garde toute la puissance de l'iPhone.
struct BazLight: View {
    let colors: [Color]
    @State private var turn = false
    @State private var breath = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { g in
            let side = hypot(g.size.width, g.size.height)
            AngularGradient(colors: colors + colors.prefix(1), center: .center)
                .frame(width: side, height: side)
                .rotationEffect(.degrees(turn ? 360 : 0))
                .position(x: g.size.width / 2, y: g.size.height / 2)
                .mask {
                    ZStack {
                        RoundedRectangle(cornerRadius: 54, style: .continuous).strokeBorder(lineWidth: 26).blur(radius: 20).opacity(breath ? 1 : 0.6)
                        RoundedRectangle(cornerRadius: 54, style: .continuous).strokeBorder(lineWidth: 5).blur(radius: 2)
                    }
                }
        }
        .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
        .onAppear {
            guard !reduceMotion else { breath = true; return }
            withAnimation(.linear(duration: 7).repeatForever(autoreverses: false)) { turn = true }
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { breath = true }
        }
    }
    static let sun = Color(red: 1, green: 0.84, blue: 0.04)
    static let rest: [Color] = [sun, .orange, Color(red: 1, green: 0.36, blue: 0.3), sun, .orange]
}

/// La bouche, qu'on peut ouvrir et fermer en douceur
private struct BazFace: Shape {
    var angle: Double
    var animatableData: Double { get { angle } set { angle = newValue } }
    func path(in r: CGRect) -> Path { BazMark.shape(r.width, angle: angle) }
}

struct BazStage: View {
    @Binding var light: [Color]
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
    private static let face: CGFloat = 132, tile: CGFloat = 104, gap: CGFloat = 10, height: CGFloat = 168

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            title
            ZStack(alignment: .topLeading) {
                ForEach(Array(belt.enumerated()), id: \.element.id) { i, b in photo(b, i) }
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

    private func photo(_ b: Bite, _ i: Int) -> some View {
        let gone = eaten == b.id, first = i == 0
        return Image(uiImage: b.image).resizable().scaledToFill()
            .frame(width: Self.tile, height: Self.tile)
            .overlay { if first, !gone { beam } }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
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
                        HStack(spacing: 6) {
                            Text(p.topic.title).foregroundStyle(TriTheme.text)
                            Text(Fmt.count(p.count)).foregroundStyle(.triText2).monospacedDigit().contentTransition(.numericText())
                        }
                        .font(.subheadline.weight(.medium)).padding(.horizontal, 12).padding(.vertical, 8).background(TriTheme.surface2, in: Capsule())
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
            scan = 0
            move(.easeInOut(duration: 0.42)) { scan = 1; angle = 34 }
            await pause(230)
            move(.spring(duration: 0.28, bounce: 0.45)) { word = lib.seen(b.item) }
            await pause(word == nil ? 220 : 480)
            guard !Task.isCancelled else { return }
            move(.easeIn(duration: 0.2)) { eaten = b.id; word = nil; angle = 46 }
            await pause(190)
            move(.easeOut(duration: 0.08)) { angle = 0; gulp = true }
            bites += 1
            if let c = b.color { move(.easeInOut(duration: 0.7)) { light = [BazLight.sun, c] + light.dropFirst().prefix(3) } }
            scan = 0
            move(.snappy(duration: 0.34)) { belt.removeFirst(); eaten = nil }
            await pause(90)
            move(.spring(duration: 0.4, bounce: 0.55)) { angle = 14; gulp = false }
            await pause(reduceMotion ? 900 : 160)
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

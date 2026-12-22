import SwiftUI
import Photos
import AVFoundation

// MARK: - Couper sur la pellicule : on garde le bon passage au lieu de jeter toute la vidéo

struct FilmTrimmer: View {
    let item: MediaItem
    /// Passage gardé, de 0 à 1
    @Binding var kept: ClosedRange<Double>
    /// Position montrée dans l'aperçu, en secondes
    let show: (Double) -> Void
    @State private var frames: [CGImage] = []
    private static let count = 9
    private var gap: Double { min(1, 1 / max(item.duration, 1)) }   // au moins une seconde

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { g in
                let w = g.size.width, a = w * kept.lowerBound, b = w * kept.upperBound
                HStack(spacing: 2) {
                    ForEach(0..<Self.count, id: \.self) { i in
                        Color(white: 0.2).overlay { if i < frames.count { Image(decorative: frames[i], scale: 1).resizable().scaledToFill() } }.clipped()
                    }
                }
                .padding(.vertical, 16).background(FilmBase())
                // Les chutes : voilées, hors du passage gardé
                .overlay(alignment: .leading) { TriTheme.background.opacity(0.82).frame(width: a) }
                .overlay(alignment: .trailing) { TriTheme.background.opacity(0.82).frame(width: max(0, w - b)) }
                .overlay(alignment: .leading) { handle("Début").offset(x: a - 22).gesture(drag(w, start: true)) }
                .overlay(alignment: .leading) { handle("Fin").offset(x: b - 22).gesture(drag(w, start: false)) }
                .coordinateSpace(.named("film"))
            }
            .frame(height: 92)
            Text(kept == 0...1 ? "Glisse les deux traits bleus pour ne garder qu'un passage."
                 : "Gardé : de \(Fmt.duration(kept.lowerBound * item.duration)) à \(Fmt.duration(kept.upperBound * item.duration)), sur \(Fmt.duration(item.duration))")
                .font(.footnote).foregroundStyle(.triText2)
        }
        .task {
            guard frames.isEmpty, let a = try? await Compressor.load(item) else { return }
            let gen = AVAssetImageGenerator(asset: a)
            gen.appliesPreferredTrackTransform = true
            gen.maximumSize = CGSize(width: 200, height: 200)
            for i in 0..<Self.count {
                if Task.isCancelled { return }
                let t = item.duration * (Double(i) + 0.5) / Double(Self.count)
                if let f = try? await gen.image(at: CMTime(seconds: t, preferredTimescale: 600)).image { frames.append(f) }
            }
        }
    }

    private func handle(_ name: String) -> some View {
        let start = name == "Début"
        return Rectangle().fill(TriTheme.accent).frame(width: 6).padding(.vertical, -4)
            .frame(width: 44).contentShape(Rectangle())
            .accessibilityElement()
            .accessibilityLabel("\(name) du passage gardé")
            .accessibilityValue(Fmt.duration((start ? kept.lowerBound : kept.upperBound) * item.duration))
            .accessibilityAdjustableAction { move(start: start, to: (start ? kept.lowerBound : kept.upperBound) + ($0 == .increment ? gap : -gap)) }
    }
    private func drag(_ w: CGFloat, start: Bool) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("film")).onChanged { move(start: start, to: $0.location.x / max(w, 1)) }
    }
    private func move(start: Bool, to x: Double) {
        kept = Self.moved(kept, start: start, to: x, gap: gap)
        show((start ? kept.lowerBound : kept.upperBound) * item.duration)
    }
    static func moved(_ r: ClosedRange<Double>, start: Bool, to x: Double, gap: Double) -> ClosedRange<Double> {
        start ? max(0, min(x, r.upperBound - gap))...r.upperBound : r.lowerBound...min(1, max(x, r.lowerBound + gap))
    }
}

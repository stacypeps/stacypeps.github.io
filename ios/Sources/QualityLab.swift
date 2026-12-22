import SwiftUI
import Photos
import AVFoundation

// MARK: - Test de qualité : on compresse vraiment des extraits, et on compare la même image

struct QualitySample {
    let before: CGImage
    let after: CGImage
    /// Taille finale calculée d'après le débit réel des extraits
    let size: Int64
    let facts: [Fact]
    struct Fact: Identifiable { let name: String; let before: String; let after: String; var id: String { name } }
}

extension Compressor {
    /// Encode jusqu'à 3 extraits de 2 s (début, milieu, fin) : une scène calme seule fausserait l'estimation.
    static func sample(_ it: MediaItem, quality: CompressQuality, canceller: CompressCanceller) async throws -> QualitySample {
        let source = try await load(it)
        let total = try await source.load(.duration).seconds
        let length = min(2, total)
        let starts: [Double] = total > 12 ? [0.15, 0.5, 0.85].map { $0 * (total - length) } : [(total - length) / 2]
        let preset = await preset(for: source, quality: quality)
        var bytes: Int64 = 0, seconds = 0.0
        var kept: (url: URL, start: Double)?
        defer { if let kept { try? FileManager.default.removeItem(at: kept.url) } }
        for (i, s) in starts.enumerated() {
            let range = CMTimeRange(start: CMTime(seconds: s, preferredTimescale: 600), duration: CMTime(seconds: length, preferredTimescale: 600))
            let url = try await export(source, preset: preset, range: range, canceller: canceller) { _ in }
            bytes += fileSize(url); seconds += length
            if i == starts.count / 2 { kept = (url, s) } else { try? FileManager.default.removeItem(at: url) }
        }
        guard let kept, seconds > 0 else { throw CompressError.export("extrait vide") }
        let copy = AVURLAsset(url: kept.url)
        async let a = frame(source, at: kept.start + length / 2)
        async let b = frame(copy, at: length / 2)
        let (before, after) = try await (a, b)
        return QualitySample(before: before, after: after, size: Int64(Double(bytes) / seconds * total), facts: try await facts(source, copy))
    }

    private static func frame(_ a: AVAsset, at t: Double) async throws -> CGImage {
        let g = AVAssetImageGenerator(asset: a)
        g.appliesPreferredTrackTransform = true
        g.requestedTimeToleranceBefore = .zero
        g.requestedTimeToleranceAfter = .zero
        return try await g.image(at: CMTime(seconds: t, preferredTimescale: 600)).image
    }

    /// Ce qui change vraiment, lu dans les deux fichiers
    private static func facts(_ a: AVAsset, _ b: AVAsset) async throws -> [QualitySample.Fact] {
        func read(_ x: AVAsset) async throws -> (String, String, String) {
            guard let t = try await x.loadTracks(withMediaType: .video).first else { throw CompressError.load }
            let (size, fps) = try await t.load(.naturalSize, .nominalFrameRate)
            let hdr = try await !x.loadTracks(withMediaCharacteristic: .containsHDRVideo).isEmpty
            return ("\(Int(abs(size.width))) × \(Int(abs(size.height)))", "\(Int(fps.rounded())) i/s", hdr ? "HDR" : "Standard")
        }
        let (x, y) = (try await read(a), try await read(b))
        return [.init(name: "Définition", before: x.0, after: y.0), .init(name: "Fluidité", before: x.1, after: y.1), .init(name: "Couleurs", before: x.2, after: y.2)]
    }
}

/// Rideau avant / après
struct CurtainCompare: View {
    let sample: QualitySample
    @State private var cut: CGFloat = 0.5
    @State private var zoom: CGFloat = 1
    var body: some View {
        VStack(spacing: 10) {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    picture(sample.after, g.size)
                    picture(sample.before, g.size).mask(alignment: .leading) { Rectangle().frame(width: g.size.width * cut) }
                    Rectangle().fill(.white).frame(width: 2).offset(x: g.size.width * cut - 1)
                    Image(systemName: "arrow.left.and.right").font(.footnote.bold()).foregroundStyle(.black)
                        .frame(width: 36, height: 36).background(.white, in: Circle())
                        .offset(x: g.size.width * cut - 18)
                }
                .frame(width: g.size.width, height: g.size.height)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { cut = min(1, max(0, $0.location.x / max(g.size.width, 1))) })
                .overlay(alignment: .topLeading) { tag("Avant") }
                .overlay(alignment: .topTrailing) { tag("Après") }
            }
            .frame(height: 300)
            .clipped()
            .accessibilityElement()
            .accessibilityLabel("Comparaison avant et après compression")
            .accessibilityValue("\(Int(cut * 100)) % de l'original visible")
            .accessibilityAdjustableAction { cut = min(1, max(0, cut + ($0 == .increment ? 0.1 : -0.1))) }
            Picker("Zoom", selection: $zoom.animation(.snappy)) {
                Text("×1").tag(CGFloat(1)); Text("×3").tag(CGFloat(3)); Text("×6").tag(CGFloat(6))
            }
            .pickerStyle(.segmented)
        }
    }
    private func picture(_ i: CGImage, _ s: CGSize) -> some View {
        Image(decorative: i, scale: 1).resizable().interpolation(.high).scaledToFit()
            .frame(width: s.width, height: s.height).scaleEffect(zoom).frame(width: s.width, height: s.height).clipped()
            .background(.black)
    }
    private func tag(_ t: String) -> some View {
        EdgePrint(t).padding(8)
    }
}

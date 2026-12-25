import SwiftUI
import Photos
import AVFoundation

// MARK: - Visionneuse plein écran (ouverte en touchant la carte du swipe)

struct MediaViewer: View {
    let item: MediaItem
    /// Appelé avec le choix de l'utilisateur ; la visionneuse se ferme toute seule.
    /// `nil` : on regarde seulement, sans boutons de tri.
    var onDecide: ((Decision) -> Void)? = nil
    @Environment(Library.self) private var lib
    @Environment(\.dismiss) private var dismiss
    @State private var chrome = true
    @State private var showInfo = false
    @State private var zoomed = false
    @State private var pull: CGFloat = 0
    @State private var video = VideoLoop()
    @State private var moving = false
    @State private var sharing: MediaItem?

    var body: some View {
        ZStack {
            TableBackground().opacity(1 - min(0.6, Double(pull) / 500))
            media
                .ignoresSafeArea()
                .offset(y: pull)
                .scaleEffect(1 - min(0.15, pull / 2000))
                .simultaneousGesture(pullToClose)
                .accessibilityElement()
                .accessibilityLabel("\(item.isVideo ? "Vidéo" : "Photo") du \(Fmt.dateTime(item.date))")
            if chrome {
                VStack(spacing: 0) {
                    topBar
                    Spacer()
                    bottomPanel
                }
                .opacity(pull > 0 ? 0 : 1)
                .transition(.opacity)
            }
        }
        .statusBarHidden(!chrome)
        .presentationBackground(.clear)
        .onDisappear { video.stop() }
        .sharing($sharing)
    }

    @ViewBuilder private var media: some View {
        if item.isVideo {
            ZStack {
                AssetImage(asset: item.asset, target: CGSize(width: 400, height: 700), fill: false, placeholder: .clear)
                if let player = video.player { LoopingVideo(player: player) }
            }
            .contentShape(Rectangle())
            .onTapGesture { toggleChrome() }
            .onAppear { video.load(item.asset, muted: false) }
        } else {
            ZoomablePhoto(asset: item.asset, zoomed: $zoomed) { toggleChrome() }
                .overlay { if moving { LivePlayer(asset: item.asset).allowsHitTesting(false) } }
        }
    }

    private func toggleChrome() { withAnimation(.easeInOut(duration: 0.2)) { chrome.toggle() } }

    private var pullToClose: some Gesture {
        DragGesture(minimumDistance: 14)
            .onChanged { v in
                guard !zoomed, v.translation.height > abs(v.translation.width) || pull > 0 else { return }
                pull = max(0, v.translation.height)
            }
            .onEnded { v in
                guard pull > 0 else { return }
                if pull > 120 || v.predictedEndTranslation.height > 380 { dismiss() }
                else { withAnimation(.spring(duration: 0.3)) { pull = 0 } }
            }
    }

    private var topBar: some View {
        HStack {
            CircleIcon(symbol: "xmark", label: "Fermer", onPhoto: true) { dismiss() }
            Spacer()
            if item.isLive { CircleIcon(symbol: moving ? "livephoto.slash" : "livephoto", label: moving ? "Revoir l'image fixe" : "Voir le mouvement", onPhoto: true) { moving.toggle() } }
            CircleIcon(symbol: "square.and.arrow.up", label: "Partager", onPhoto: true) { sharing = item }
            CircleIcon(symbol: showInfo ? "info.circle.fill" : "info", label: showInfo ? "Masquer les infos" : "Voir les infos", onPhoto: true) {
                withAnimation(.snappy) { showInfo.toggle() }
            }
        }
        .padding(.horizontal, 12).padding(.top, 6)
    }

    private var bottomPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            if item.isVideo { VideoControls(video: video, duration: item.duration) }
            HStack(alignment: .firstTextBaseline) {
                BigSize(bytes: item.size, size: 48)
                Spacer()
                Text(Fmt.date(item.date)).font(.subheadline).foregroundStyle(.triText2)
            }
            if showInfo { info.transition(.opacity) }
            if onDecide != nil {
                HStack(spacing: 4) {
                    PencilButton(kind: .cross, title: "Jeter", label: "Mettre dans la corbeille de Tri", color: TriTheme.deleteFill) { choose(.delete) }
                    PencilButton(kind: .star, title: nil, label: "Garder en favori", color: TriTheme.star) { choose(.favorite) }.frame(width: 64)
                    PencilButton(kind: .circle, title: "Garder", label: "Garder", color: TriTheme.keepFill) { choose(.keep) }
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(18)
        .background(TriTheme.background.ignoresSafeArea()).overlay(alignment: .top) { Rule() }
    }

    private var info: some View {
        VStack(spacing: 10) {
            row("Prise le", Fmt.dateTime(item.date))
            row("Résolution", item.resolution)
            if !item.filename.isEmpty { row("Fichier", item.filename) }
            if item.asset.location != nil { row("Lieu", "Enregistré dans le fichier") }
            if let id = lib.duplicateOriginal[item.id], let original = lib.items.first(where: { $0.id == id }) {
                HStack(spacing: 12) {
                    AssetImage(asset: original.asset, target: CGSize(width: 50, height: 50))
                        .frame(width: 44, height: 44)
                    Text("Copie identique conservée, du \(Fmt.date(original.date))").font(.footnote).foregroundStyle(.triText2)
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).foregroundStyle(.triText2)
            Spacer()
            Text(value).multilineTextAlignment(.trailing).lineLimit(2)
        }
        .font(.footnote)
        .accessibilityElement(children: .combine)
    }

    private func choose(_ d: Decision) { onDecide?(d); dismiss() }
}

/// Lecture / pause, position et son
struct VideoControls: View {
    let video: VideoLoop
    let duration: TimeInterval
    var body: some View {
        HStack(spacing: 12) {
            Button { video.togglePlay() } label: {
                Image(systemName: video.playing ? "pause.fill" : "play.fill").font(.title3).frame(width: 44, height: 44)
            }
            .accessibilityLabel(video.playing ? "Pause" : "Lecture")
            Slider(value: Binding(get: { min(video.time, duration) }, set: { video.seek(to: $0) }), in: 0...max(duration, 0.1))
                .tint(.triAccent)
                .accessibilityLabel("Position dans la vidéo")
                .accessibilityValue(Fmt.duration(video.time))
            Text(Fmt.duration(max(0, duration - video.time))).font(.caption).monospacedDigit().foregroundStyle(.triText2)
            Button { video.toggleMute() } label: {
                Image(systemName: video.muted ? "speaker.slash.fill" : "speaker.wave.2.fill").frame(width: 44, height: 44)
            }
            .accessibilityLabel(video.muted ? "Activer le son" : "Couper le son")
        }
        .foregroundStyle(TriTheme.text)
        .disabled(video.player == nil)
    }
}

// MARK: - Photo zoomable (pincer, double toucher)

struct ZoomablePhoto: UIViewRepresentable {
    let asset: PHAsset
    @Binding var zoomed: Bool
    let onTap: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UIScrollView {
        let c = context.coordinator
        let scroll = UIScrollView()
        scroll.delegate = c
        scroll.maximumZoomScale = 5
        scroll.showsHorizontalScrollIndicator = false
        scroll.showsVerticalScrollIndicator = false
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.panGestureRecognizer.isEnabled = false   // à l'échelle 1, le glissement ferme la visionneuse
        c.imageView.contentMode = .scaleAspectFit
        c.imageView.frame = scroll.bounds
        c.imageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scroll.addSubview(c.imageView)
        let double = UITapGestureRecognizer(target: c, action: #selector(Coordinator.doubleTap(_:)))
        double.numberOfTapsRequired = 2
        let single = UITapGestureRecognizer(target: c, action: #selector(Coordinator.singleTap))
        single.require(toFail: double)
        scroll.addGestureRecognizer(double)
        scroll.addGestureRecognizer(single)
        c.load(asset)
        return scroll
    }

    func updateUIView(_ uiView: UIScrollView, context: Context) { context.coordinator.parent = self }
    static func dismantleUIView(_ uiView: UIScrollView, coordinator: Coordinator) { coordinator.cancel() }

    @MainActor
    final class Coordinator: NSObject, UIScrollViewDelegate {
        var parent: ZoomablePhoto
        let imageView = UIImageView()
        private var request: PHImageRequestID?
        init(_ p: ZoomablePhoto) { parent = p }

        func load(_ asset: PHAsset) {
            let o = PHImageRequestOptions()
            o.deliveryMode = .opportunistic
            o.isNetworkAccessAllowed = true
            o.resizeMode = .fast
            // Assez de pixels pour zoomer, sans décoder une photo de 48 Mpx en entier
            request = PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 3000, height: 3000), contentMode: .aspectFit, options: o) { [weak self] img, _ in
                if let img { self?.imageView.image = img }
            }
        }
        func cancel() { if let request { PHImageManager.default().cancelImageRequest(request) } }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }
        func scrollViewDidZoom(_ s: UIScrollView) {
            let z = s.zoomScale > 1.01
            s.panGestureRecognizer.isEnabled = z
            if parent.zoomed != z { parent.zoomed = z }
        }
        @objc func singleTap() { parent.onTap() }
        @objc func doubleTap(_ g: UITapGestureRecognizer) {
            guard let s = g.view as? UIScrollView else { return }
            if s.zoomScale > 1.01 { s.setZoomScale(1, animated: true); return }
            let p = g.location(in: imageView), w = s.bounds.width / 2.5, h = s.bounds.height / 2.5
            s.zoom(to: CGRect(x: p.x - w / 2, y: p.y - h / 2, width: w, height: h), animated: true)
        }
    }
}

import SwiftUI
import Photos
import AVKit

// MARK: - App

@main
struct TriApp: App {
    @State private var library = Library()
    @AppStorage("light") private var light = LightMode.table
    init() {
        // Si l'app a été coupée pendant une compression, son fichier de travail peut peser des Go
        let fm = FileManager.default
        for u in (try? fm.contentsOfDirectory(at: fm.temporaryDirectory, includingPropertiesForKeys: nil)) ?? [] { try? fm.removeItem(at: u) }
    }
    var body: some Scene {
        WindowGroup {
            RootView()
                #if DEBUG
                .task { if Bench.mode != nil { await Bench.run(library) } }
                #endif
                .environment(library)
                .foregroundStyle(TriTheme.text)
                .preferredColorScheme(light.scheme)
                .tint(TriTheme.accent)
        }
    }
}

struct RootView: View {
    @Environment(Library.self) private var lib
    @Environment(\.scenePhase) private var phase
    var body: some View {
        Group {
            switch lib.status {
            case .authorized, .limited: MainView()
            case .notDetermined: OnboardingView()
            default: DeniedView()
            }
        }
        .task {
            await lib.start()
            if lib.status == .notDetermined, ProcessInfo.processInfo.environment["TRI_SCREEN"] != nil { await lib.requestAccess() }
        }
        .onChange(of: phase) { _, p in if p == .background { lib.saveState() } else if p == .active { lib.refreshDay() } }
    }
}

// MARK: - Images de la galerie

/// Petit cache mémoire des miniatures (vidé automatiquement par iOS si la mémoire manque)
enum ThumbCache {
    static let shared: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 600
        c.totalCostLimit = 80 * 1024 * 1024
        return c
    }()
}

struct AssetImage: View {
    let asset: PHAsset
    var target: CGSize
    var fill = true
    var placeholder = TriTheme.surface2
    var spinner = true
    @State private var image: UIImage?
    @State private var requestID: PHImageRequestID?
    private var key: NSString { "\(asset.localIdentifier)|\(Int(target.width))x\(Int(target.height))|\(fill)" as NSString }
    var body: some View {
        // L'image est en overlay et ne reçoit pas les touches : en mode « fill » elle déborde du cadre,
        // et `clipped()` cache le débordement sans l'empêcher de capter les touches des vues voisines.
        placeholder
            .overlay {
                Group {
                    if let image {
                        Image(uiImage: image).resizable().aspectRatio(contentMode: fill ? .fill : .fit)
                    } else if spinner {
                        ProgressView()
                    }
                }
                .allowsHitTesting(false)
            }
            .clipped()
        .onAppear(perform: load)
        .onChange(of: key) { load() }
        .onDisappear {
            if let r = requestID { PHImageManager.default().cancelImageRequest(r); requestID = nil }
        }
        .accessibilityHidden(true)
    }
    private func load() {
        if let r = requestID { PHImageManager.default().cancelImageRequest(r); requestID = nil }
        if let cached = ThumbCache.shared.object(forKey: key) { image = cached; return }
        let o = PHImageRequestOptions()
        o.deliveryMode = .opportunistic
        // Petites miniatures : pas de téléchargement iCloud ; grandes images : autorisé
        o.isNetworkAccessAllowed = target.width > 200
        o.resizeMode = .fast
        let scale = UIScreen.main.scale
        let px = CGSize(width: target.width * scale, height: target.height * scale)
        let k = key
        requestID = PHImageManager.default().requestImage(for: asset, targetSize: px, contentMode: fill ? .aspectFill : .aspectFit, options: o) { img, info in
            guard let img else { return }
            image = img
            let degraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
            if !degraded {
                ThumbCache.shared.setObject(img, forKey: k, cost: Int(img.size.width * img.size.height * img.scale * img.scale * 4))
            }
        }
    }
}

struct LoopingVideo: UIViewRepresentable {
    let player: AVPlayer
    func makeUIView(context: Context) -> PlayerView { let v = PlayerView(); v.playerLayer.player = player; v.playerLayer.videoGravity = .resizeAspect; return v }
    func updateUIView(_ uiView: PlayerView, context: Context) {}
    final class PlayerView: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}

/// Lecture en boucle d'une vidéo de la galerie
@MainActor
@Observable
final class VideoLoop {
    private(set) var player: AVPlayer?
    private(set) var muted = true
    private(set) var playing = false
    private(set) var time: Double = 0
    @ObservationIgnored private var endObserver: NSObjectProtocol?
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var request: PHImageRequestID?

    func load(_ asset: PHAsset, muted: Bool = true) {
        guard player == nil, request == nil else { return }
        self.muted = muted
        let o = PHVideoRequestOptions()
        o.isNetworkAccessAllowed = true
        o.deliveryMode = .automatic
        request = PHImageManager.default().requestPlayerItem(forVideo: asset, options: o) { [weak self] item, _ in
            guard let item else { return }
            DispatchQueue.main.async { self?.start(item) }
        }
    }

    private func start(_ item: AVPlayerItem) {
        guard request != nil, player == nil else { return }   // arrêté pendant le chargement
        let p = AVPlayer(playerItem: item)
        p.isMuted = muted
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak p] _ in
            p?.seek(to: .zero); p?.play()
        }
        timeObserver = p.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 10), queue: .main) { [weak self] t in
            MainActor.assumeIsolated { self?.time = t.seconds }
        }
        player = p
        p.play(); playing = true
    }

    func toggleMute() { muted.toggle(); player?.isMuted = muted }
    func togglePlay() {
        guard let player else { return }
        if playing { player.pause() } else { player.play() }
        playing.toggle()
    }
    func seek(to t: Double) {
        time = t
        player?.seek(to: CMTime(seconds: t, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func stop() {
        if let request { PHImageManager.default().cancelImageRequest(request) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        if let timeObserver { player?.removeTimeObserver(timeObserver) }
        player?.pause()
        request = nil; endObserver = nil; timeObserver = nil; player = nil; playing = false; time = 0
    }
}

/// Vidéo muette par défaut, dans la carte du swipe
struct AssetVideo: View {
    let asset: PHAsset
    @State private var video = VideoLoop()
    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            AssetImage(asset: asset, target: CGSize(width: 400, height: 700), fill: false, placeholder: .clear)
            if let player = video.player { LoopingVideo(player: player).allowsHitTesting(false) }
            CircleIcon(symbol: video.muted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                       label: video.muted ? "Activer le son" : "Couper le son", onPhoto: true) { video.toggleMute() }
                .padding(8)
        }
        .onAppear { video.load(asset) }
        .onDisappear { video.stop() }
    }
}

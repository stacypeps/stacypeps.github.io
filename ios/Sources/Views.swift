import SwiftUI
import CoreImage
import Photos
import AVKit

// MARK: - App

@main
struct TriApp: App {
    @State private var library = Library()
    @AppStorage("light") private var light = LightMode.auto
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
    private static let direct = ProcessInfo.processInfo.environment["TRI_SCREEN"] != nil || ProcessInfo.processInfo.environment["TRI_BENCH"] != nil
    @State private var opening = !direct
    @State private var built = direct
    var body: some View {
        Group {
            if built {
                switch lib.status {
                case .authorized, .limited: MainView(opening: opening)
                case .notDetermined: OnboardingView()
                default: DeniedView()
                }
            } else { TriTheme.background.ignoresSafeArea() }
        }
        .overlay { if opening { Splash(rest: { built = true }, done: { opening = false }) } }
        .task {
            await lib.start()
            if lib.status == .notDetermined, ProcessInfo.processInfo.environment["TRI_SCREEN"] != nil { await lib.requestAccess() }
        }
        .onChange(of: phase) { _, p in if p == .background { lib.saveState(wait: true) } else if p == .active { lib.refreshDay() } }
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
            if let r = requestID { Self.manager.cancelImageRequest(r); requestID = nil }
        }
        .accessibilityHidden(true)
    }
    /// Un seul gestionnaire : ce que `Ahead` prépare sert ici
    static let manager = PHCachingImageManager()
    static func options(for target: CGSize) -> PHImageRequestOptions {
        let o = PHImageRequestOptions()
        o.deliveryMode = .opportunistic
        // Petites miniatures : pas de téléchargement iCloud ; grandes images : autorisé
        o.isNetworkAccessAllowed = target.width > 200
        o.resizeMode = .fast
        return o
    }
    static func pixels(_ t: CGSize) -> CGSize { CGSize(width: t.width * UIScreen.main.scale, height: t.height * UIScreen.main.scale) }

    private func load() {
        if let r = requestID { Self.manager.cancelImageRequest(r); requestID = nil }
        if let cached = ThumbCache.shared.object(forKey: key) { image = cached; return }
        let o = Self.options(for: target), px = Self.pixels(target)
        let k = key
        #if DEBUG
        let clock = Date(); defer { Bench.cost("vignette", clock) }
        #endif
        requestID = Self.manager.requestImage(for: asset, targetSize: px, contentMode: fill ? .aspectFill : .aspectFit, options: o) { img, info in
            guard let img else { return }
            image = img
            let degraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
            if !degraded {
                #if DEBUG
                if target.width > 200 { Bench.sharp.insert(asset.localIdentifier) }
                #endif
                ThumbCache.shared.setObject(img, forKey: k, cost: Int(img.size.width * img.size.height * img.scale * img.scale * 4))
            }
        }
    }
}

/// Prépare les photos qui arrivent : avec une galerie sur iCloud, trier vite ne doit pas rattraper le téléchargement
@MainActor
final class Ahead {
    private var ready: [String: (asset: PHAsset, size: CGSize)] = [:]
    func prepare(_ items: [MediaItem], in area: CGSize) {
        guard area.width > 1 else { return }
        let want = Dictionary(items.filter { !$0.isVideo }.map { ($0.id, (asset: $0.asset, size: CardView.photoSize($0.asset, in: area))) }, uniquingKeysWith: { a, _ in a })
        for (id, w) in want where ready[id]?.size != w.size { call(w, on: true) }
        for (id, r) in ready where want[id]?.size != r.size { call(r, on: false) }
        ready = want
    }
    func stop() { ready.values.forEach { call($0, on: false) }; ready = [:] }
    private func call(_ w: (asset: PHAsset, size: CGSize), on: Bool) {
        let px = AssetImage.pixels(w.size), o = AssetImage.options(for: w.size)
        if on { AssetImage.manager.startCachingImages(for: [w.asset], targetSize: px, contentMode: .aspectFill, options: o) }
        else { AssetImage.manager.stopCachingImages(for: [w.asset], targetSize: px, contentMode: .aspectFill, options: o) }
    }
}

/// La photo, floue, derrière elle-même : remplit la carte sans rien rogner.
/// Floutée une fois en tout petit, puis agrandie : ne coûte rien pendant le geste.
@MainActor
enum Backdrop {
    private static let known: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.countLimit = 300; return c }()
    nonisolated private static let context = CIContext()
    static func cached(_ a: PHAsset) -> UIImage? { known.object(forKey: a.localIdentifier as NSString) }
    static func of(_ a: PHAsset) async -> UIImage? {
        if let i = cached(a) { return i }
        // La vignette toute prête d'abord ; à défaut, une petite image calculée
        var img: UIImage?
        for mode in [PHImageRequestOptionsDeliveryMode.fastFormat, .highQualityFormat] where img == nil {
            let o = PHImageRequestOptions(); o.deliveryMode = mode; o.resizeMode = .exact; o.isNetworkAccessAllowed = false
            img = await withCheckedContinuation { c in
                PHImageManager.default().requestImage(for: a, targetSize: CGSize(width: 80, height: 80), contentMode: .aspectFit, options: o) { i, _ in c.resume(returning: i) }
            }
        }
        guard let g = img?.cgImage else { return nil }
        let soft = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            let k = 80 / CGFloat(max(g.width, g.height)), small = CIImage(cgImage: g).transformed(by: .init(scaleX: k, y: k))
            let out = small.clampedToExtent().applyingGaussianBlur(sigma: 7).cropped(to: small.extent.integral)
            return context.createCGImage(out, from: out.extent).map { UIImage(cgImage: $0) }
        }.value
        if let soft { known.setObject(soft, forKey: a.localIdentifier as NSString) }
        return soft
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

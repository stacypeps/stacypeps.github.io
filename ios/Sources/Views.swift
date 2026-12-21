import SwiftUI
import Photos
import AVKit

// MARK: - App

@main
struct TriApp: App {
    @State private var library = Library()
    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(library)
                .preferredColorScheme(.dark)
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
        .onChange(of: phase) { _, p in if p == .background { lib.saveState() } }
    }
}

// MARK: - Images de la galerie

struct AssetImage: View {
    let asset: PHAsset
    var target: CGSize
    var fill = true
    @State private var image: UIImage?
    @State private var requestID: PHImageRequestID?
    var body: some View {
        ZStack {
            Color(white: 0.08)
            if let image {
                Image(uiImage: image).resizable().aspectRatio(contentMode: fill ? .fill : .fit)
            } else {
                ProgressView()
            }
        }
        .onAppear(perform: load)
        .onDisappear { if let r = requestID { PHImageManager.default().cancelImageRequest(r) } }
    }
    private func load() {
        let o = PHImageRequestOptions()
        o.deliveryMode = .opportunistic
        o.isNetworkAccessAllowed = true
        o.resizeMode = .fast
        let scale = UIScreen.main.scale
        requestID = PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: target.width * scale, height: target.height * scale), contentMode: fill ? .aspectFill : .aspectFit, options: o) { img, _ in
            if let img { image = img }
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

struct AssetVideo: View {
    let asset: PHAsset
    @State private var player: AVPlayer?
    @State private var muted = true
    @State private var looper: Any?
    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            AssetImage(asset: asset, target: CGSize(width: 400, height: 700), fill: false)
            if let player { LoopingVideo(player: player) }
            Button {
                muted.toggle(); player?.isMuted = muted
            } label: {
                Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill").font(.system(size: 15, weight: .semibold))
                    .frame(width: 40, height: 40).background(.ultraThinMaterial, in: Circle())
            }
            .padding(14).padding(.bottom, 100)
        }
        .onAppear {
            let o = PHVideoRequestOptions()
            o.isNetworkAccessAllowed = true
            o.deliveryMode = .automatic
            PHImageManager.default().requestPlayerItem(forVideo: asset, options: o) { item, _ in
                guard let item else { return }
                DispatchQueue.main.async {
                    let p = AVPlayer(playerItem: item)
                    p.isMuted = true
                    looper = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { _ in
                        p.seek(to: .zero); p.play()
                    }
                    player = p
                    p.play()
                }
            }
        }
        .onDisappear {
            player?.pause(); player = nil
            if let looper { NotificationCenter.default.removeObserver(looper) }
        }
    }
}

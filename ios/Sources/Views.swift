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
                .tint(.green)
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

// MARK: - Accueil (premier lancement)

struct OnboardingView: View {
    @Environment(Library.self) private var lib
    @State private var appear = false
    var body: some View {
        VStack(spacing: 28) {
            Spacer()
            ZStack {
                RoundedRectangle(cornerRadius: 26).fill(Color(white: 0.2)).frame(width: 120, height: 156).rotationEffect(.degrees(-16)).offset(x: -46)
                RoundedRectangle(cornerRadius: 26).fill(.red.gradient).frame(width: 120, height: 156).rotationEffect(.degrees(-5)).offset(x: -14)
                RoundedRectangle(cornerRadius: 26).fill(.green.gradient).frame(width: 120, height: 156).rotationEffect(.degrees(10)).offset(x: 34)
                    .overlay(Image(systemName: "checkmark").font(.system(size: 48, weight: .bold)).foregroundStyle(.white).rotationEffect(.degrees(10)).offset(x: 34))
            }
            .shadow(color: .black.opacity(0.5), radius: 30, y: 20)
            .scaleEffect(appear ? 1 : 0.8).opacity(appear ? 1 : 0)
            VStack(spacing: 12) {
                Text("Fais de la place.").font(.system(size: 38, weight: .heavy))
                Text("En swipant.").font(.system(size: 38, weight: .heavy))
                    .foregroundStyle(LinearGradient(colors: [.green, .cyan], startPoint: .leading, endPoint: .trailing))
                Text("Tri scanne ta galerie et te montre tout de suite ce qui prend de la place : vidéos lourdes, doublons, rafales, photos floues, captures d'écran.")
                    .font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal, 28).padding(.top, 4)
            }
            Spacer()
            VStack(spacing: 14) {
                Label("Tout reste sur ton iPhone. Rien n'est envoyé.", systemImage: "lock.fill")
                    .font(.footnote).foregroundStyle(.secondary)
                Button {
                    Task { await lib.requestAccess() }
                } label: {
                    Text("Autoriser l'accès aux photos").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 18)
                        .background(.white, in: RoundedRectangle(cornerRadius: 18)).foregroundStyle(.black)
                }
                Text("Choisis « Autoriser l'accès à toutes les photos » pour que Tri trouve tout.")
                    .font(.caption).foregroundStyle(.tertiary).multilineTextAlignment(.center)
            }
            .padding(.horizontal, 24).padding(.bottom, 20)
        }
        .onAppear { withAnimation(.spring(duration: 0.8)) { appear = true } }
    }
}

struct DeniedView: View {
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "photo.badge.exclamationmark").font(.system(size: 60)).foregroundStyle(.secondary)
            Text("Accès aux photos refusé").font(.title2.bold())
            Text("Tri a besoin d'accéder à ta galerie pour trouver ce qui prend de la place.")
                .foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal, 30)
            Button("Ouvrir les Réglages") {
                if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
            }.buttonStyle(.borderedProminent).controlSize(.large)
        }
    }
}

// MARK: - Écran principal

struct MainView: View {
    @Environment(Library.self) private var lib
    @State private var session: Category?
    @State private var showBin = false
    @State private var showExpress = false
    @State private var showCompress = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if lib.scanning && lib.items.isEmpty {
                        ScanningCard(progress: lib.scanProgress)
                    } else {
                        StorageHero(showBin: $showBin)
                        ExpressCard { showExpress = true }
                        HStack(spacing: 12) {
                            QuickButton(title: "Trier en swipant", subtitle: "Les plus lourds d'abord", symbol: "hand.draw.fill", tint: .orange) { session = .heaviest }
                            QuickButton(title: "Vidéos", subtitle: compressSubtitle, symbol: "wand.and.stars", tint: .blue) {
                                if lib.compressible.isEmpty { session = .videos } else { showCompress = true }
                            }
                        }
                        if lib.status == .limited { LimitedBanner() }
                        if let p = lib.analysisProgress {
                            HStack(spacing: 10) {
                                ProgressView().controlSize(.small)
                                Text("Recherche des photos floues et similaires… \(Int(p * 100)) %").font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        Text("Catégories").font(.title3.bold()).padding(.top, 6)
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                            ForEach(Category.allCases) { c in
                                CategoryTile(category: c) { session = c }
                            }
                        }
                        if lib.freedTotal > 0 || !lib.history.isEmpty { HistoryCard() }
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 30)
            }
            .navigationTitle("Tri")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showBin = true } label: {
                        Image(systemName: "trash")
                            .overlay(alignment: .topTrailing) {
                                if lib.binCount > 0 {
                                    Text("\(min(lib.binCount, 999))").font(.system(size: 10, weight: .bold)).padding(.horizontal, 4).padding(.vertical, 1)
                                        .background(.red, in: Capsule()).foregroundStyle(.white).offset(x: 10, y: -8)
                                }
                            }
                    }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button("Analyser à nouveau", systemImage: "arrow.clockwise") { Task { await lib.scan() } }
                        Button("Effacer mes décisions", systemImage: "arrow.uturn.backward", role: .destructive) { lib.resetDecisions() }
                    } label: { Image(systemName: "ellipsis.circle") }
                }
            }
            .refreshable { await lib.scan() }
        }
        .fullScreenCover(item: $session) { c in SwipeSession(category: c) }
        .fullScreenCover(isPresented: $showExpress) { ExpressView() }
        .fullScreenCover(isPresented: $showCompress) { CompressAllView() }
        .task(id: lib.items.count) {
            // Captures automatiques pour la compilation dans le cloud
            guard !lib.items.isEmpty, let s = ProcessInfo.processInfo.environment["TRI_SCREEN"] else { return }
            try? await Task.sleep(for: .seconds(2))
            switch s {
            case "express": showExpress = true
            case "swipe": session = .heaviest
            case "compress": session = .videos
            case "bin": showBin = true
            case "compressall": showCompress = true
            default: break
            }
        }
        .sheet(isPresented: $showBin) { BinView() }
    }
}

extension MainView {
    var compressSubtitle: String {
        let gain = lib.compressible.reduce(Int64(0)) { $0 + $1.size - Compressor.estimate($1) }
        return gain > 0 ? "Compresser : ≈ \(Fmt.size(gain))" : "Les plus lourdes d'abord"
    }
}

struct ExpressCard: View {
    @Environment(Library.self) private var lib
    let action: () -> Void
    @State private var shine = false
    var body: some View {
        let bytes = lib.expressDefaultBytes
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: "sparkles").font(.system(size: 26, weight: .bold))
                    .frame(width: 54, height: 54).background(.black.opacity(0.15), in: RoundedRectangle(cornerRadius: 16))
                    .symbolEffect(.pulse, options: .repeating, value: shine)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Nettoyage express").font(.headline)
                    Text(bytes > 0 ? "\(Fmt.size(bytes)) sans risque, en 1 toucher" : "Doublons, rafales, vieilles captures")
                        .font(.subheadline).opacity(0.75)
                }
                Spacer()
                Image(systemName: "arrow.right").font(.headline)
            }
            .padding(16)
            .background(LinearGradient(colors: [.green, .mint], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 22))
            .foregroundStyle(.black)
            .shadow(color: .green.opacity(0.35), radius: 18, y: 8)
        }
        .buttonStyle(PressStyle())
        .onAppear { shine = true }
    }
}

struct QuickButton: View {
    let title: String; let subtitle: String; let symbol: String; let tint: Color; let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: symbol).font(.system(size: 18, weight: .semibold)).foregroundStyle(tint)
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20).fill(Color(white: 0.11)))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(0.06)))
        }
        .buttonStyle(PressStyle())
    }
}

struct ScanningCard: View {
    let progress: Double
    var body: some View {
        VStack(spacing: 18) {
            ProgressView(value: progress).tint(.green)
            Text("Analyse de ta galerie…").font(.headline)
            Text("Tri calcule la taille de chaque photo et vidéo. La première fois, cela peut prendre une minute.")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(24).frame(maxWidth: .infinity).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 24)).padding(.top, 40)
    }
}

struct StorageHero: View {
    @Environment(Library.self) private var lib
    @Binding var showBin: Bool
    var body: some View {
        let photos = lib.items.filter { !$0.isVideo }
        let videos = lib.items.filter(\.isVideo)
        let pb = photos.reduce(Int64(0)) { $0 + $1.size }, vb = videos.reduce(Int64(0)) { $0 + $1.size }
        let total = max(pb + vb, 1)
        let reclaim = reclaimable
        VStack(alignment: .leading, spacing: 14) {
            Text("Ta galerie").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            Text(Fmt.size(pb + vb)).font(.system(size: 44, weight: .heavy, design: .rounded)).contentTransition(.numericText())
            GeometryReader { g in
                HStack(spacing: 2) {
                    RoundedRectangle(cornerRadius: 4).fill(Color.blue).frame(width: max(4, g.size.width * CGFloat(Double(pb) / Double(total))))
                    RoundedRectangle(cornerRadius: 4).fill(Color.pink)
                }
            }.frame(height: 10)
            HStack(spacing: 16) {
                Legend(color: .blue, text: "\(Fmt.count(photos.count)) photos · \(Fmt.size(pb))")
                Legend(color: .pink, text: "\(Fmt.count(videos.count)) vidéos · \(Fmt.size(vb))")
            }
            Divider().padding(.vertical, 2)
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Récupérable").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Text(Fmt.size(reclaim)).font(.title2.bold()).foregroundStyle(.green)
                }
                Spacer()
                if lib.binCount > 0 {
                    Button { showBin = true } label: {
                        Label("\(Fmt.size(lib.binBytes)) à supprimer", systemImage: "trash.fill").font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 12).padding(.vertical, 8).background(.red.opacity(0.18), in: Capsule()).foregroundStyle(.red)
                    }
                }
            }
            ProgressView(value: Double(lib.reviewedCount), total: Double(max(lib.items.count, 1))).tint(.green)
            Text("\(Fmt.count(lib.reviewedCount)) sur \(Fmt.count(lib.items.count)) triés").font(.caption).foregroundStyle(.secondary)
        }
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 26).fill(Color(white: 0.11)))
        .overlay(RoundedRectangle(cornerRadius: 26).strokeBorder(.white.opacity(0.06)))
    }
    private var reclaimable: Int64 {
        let ids = lib.duplicateExtras.union(lib.burstExtras).union(lib.similarExtras).union(lib.blurry)
        var total: Int64 = lib.binBytes
        for it in lib.items where lib.decisions[it.id] == nil && !it.isProtected {
            if ids.contains(it.id) || it.isScreenshot || it.isScreenRecording { total += it.size }
        }
        return total
    }
}

struct Legend: View {
    let color: Color; let text: String
    var body: some View {
        HStack(spacing: 6) { Circle().fill(color).frame(width: 8, height: 8); Text(text).font(.caption).foregroundStyle(.secondary) }
    }
}

struct CategoryTile: View {
    @Environment(Library.self) private var lib
    let category: Category
    let action: () -> Void
    var body: some View {
        let s = lib.stats(for: category)
        let pending = category.needsAnalysis && lib.analysisProgress != nil
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: category.symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(category.tint)
                        .frame(width: 36, height: 36).background(category.tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 10))
                    Spacer()
                    if pending { ProgressView().controlSize(.mini) }
                }
                Text(category.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary).lineLimit(1).minimumScaleFactor(0.8)
                HStack(alignment: .firstTextBaseline) {
                    Text(Fmt.size(s.bytes)).font(.title3.bold()).foregroundStyle(s.count > 0 ? .primary : .tertiary)
                    Spacer()
                    Text(Fmt.count(s.count)).font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20).fill(Color(white: 0.11)))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(0.06)))
        }
        .buttonStyle(PressStyle())
        .disabled(s.count == 0)
    }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.96 : 1).animation(.spring(duration: 0.25), value: configuration.isPressed)
    }
}

struct LimitedBanner: View {
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
            VStack(alignment: .leading, spacing: 6) {
                Text("Accès limité").font(.subheadline.bold())
                Text("Tri ne voit qu'une partie de ta galerie. Autorise toutes les photos dans Réglages pour tout trier.").font(.footnote).foregroundStyle(.secondary)
                Button("Ouvrir les Réglages") { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }.font(.footnote.bold())
            }
        }
        .padding(14).background(.yellow.opacity(0.1), in: RoundedRectangle(cornerRadius: 16))
    }
}

struct HistoryCard: View {
    @Environment(Library.self) private var lib
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Déjà supprimé").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                Text(Fmt.size(lib.freedTotal)).font(.headline).foregroundStyle(.green)
            }
            ForEach(lib.history.prefix(5)) { h in
                HStack {
                    Text(Fmt.date(h.date)).font(.footnote)
                    Spacer()
                    Text("\(Fmt.count(h.count)) éléments · \(Fmt.size(h.bytes))").font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .padding(16).background(RoundedRectangle(cornerRadius: 20).fill(Color(white: 0.11)))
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

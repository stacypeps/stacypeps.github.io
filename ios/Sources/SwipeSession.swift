import SwiftUI
import Photos

struct SwipeSession: View {
    let category: Category
    @Environment(Library.self) private var lib
    @Environment(\.dismiss) private var dismiss

    @State private var queue: [MediaItem] = []
    @State private var index = 0
    @State private var offset: CGSize = .zero
    @State private var flying = false
    @State private var undoStack: [UndoStep] = []
    @State private var showBin = false
    @State private var detailsFor: MediaItem?
    @State private var lastHapticZone = 0
    @State private var showGrid = false
    @State private var gridSelection: Set<String> = []
    @State private var compressing: MediaItem?
    @AppStorage("swipeHintSeen") private var hintSeen = 0
    private var showHint: Bool { hintSeen < 3 && index < 2 }

    struct UndoStep { let index: Int; let item: MediaItem; let previous: Decision? }

    private var current: MediaItem? { index < queue.count ? queue[index] : nil }
    private var next: MediaItem? { index + 1 < queue.count ? queue[index + 1] : nil }
    private var remainingBytes: Int64 { queue.dropFirst(index).reduce(0) { $0 + $1.size } }

    var body: some View {
        VStack(spacing: 0) {
            header
            ZStack {
                if let current {
                    if let next {
                        CardView(item: next, tags: lib.tags(for: next), live: false)
                            .scaleEffect(0.94 + 0.06 * progress).offset(y: 14 - 14 * progress)
                            .opacity(0.6 + 0.4 * progress)
                            .id("n-" + next.id)
                    }
                    CardView(item: current, tags: lib.tags(for: current), live: true)
                        .overlay(stamps)
                        .offset(offset)
                        .rotationEffect(.degrees(Double(offset.width) / 18), anchor: .bottom)
                        .gesture(drag)
                        .onTapGesture { detailsFor = current }
                        .id("c-" + current.id)
                        .transition(.identity)
                } else {
                    DoneView(category: category, showBin: $showBin, close: { dismiss() })
                }
            }
            .padding(.horizontal, 14).padding(.top, 8)
            .frame(maxHeight: .infinity)
            buttons
        }
        .background(TriTheme.background.ignoresSafeArea())
        .overlay(alignment: .bottom) {
            if showHint && current != nil {
                Text("← corbeille de Tri · garder → · ↑ favori\nRien n'est supprimé avant ta confirmation.")
                    .font(.footnote).multilineTextAlignment(.center).foregroundStyle(.triText2)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.bottom, 118).transition(.opacity)
                    .allowsHitTesting(false)
            }
        }
        .onAppear { if queue.isEmpty { queue = lib.queue(for: category) } }
        .sheet(isPresented: $showBin) { BinView() }
        .sheet(item: $detailsFor) { it in DetailsSheet(item: it).presentationDetents([.medium, .large]) }
        .sheet(item: $compressing) { it in
            CompressSheet(item: it, autoStart: ProcessInfo.processInfo.environment["TRI_SCREEN"] == "compress") { skipCompressed(it) }.presentationDetents([.large])
        }
        .sheet(isPresented: $showGrid) {
            NavigationStack {
                PickGridScreen(title: category.title, items: Array(queue.dropFirst(index)), selection: $gridSelection, commitTitle: "Mettre à la corbeille") {
                    lib.moveToBin(gridSelection)
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    gridSelection = []
                    queue = lib.queue(for: category); index = 0; undoStack = []
                    showGrid = false
                }
                .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Fermer") { showGrid = false } } }
            }
        }
        .task {
            if ProcessInfo.processInfo.environment["TRI_SCREEN"] == "compress", let v = queue.first(where: Compressor.worthIt) {
                compressing = v
            }
        }
    }

    // MARK: En-tête

    private var header: some View {
        VStack(spacing: 10) {
            HStack {
                Button { lib.saveState(); dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).frame(width: 36, height: 36).background(Color.triSurface2, in: Circle())
                }
                Spacer()
                VStack(spacing: 2) {
                    Text(category.title).font(.headline)
                    Text(current == nil ? "Terminé" : "\(Fmt.count(index + 1)) sur \(Fmt.count(queue.count)) · \(Fmt.size(remainingBytes)) restants")
                        .font(.caption).foregroundStyle(.secondary).contentTransition(.numericText())
                }
                Spacer()
                Button { showGrid = true } label: {
                    Image(systemName: "square.grid.3x3.fill").font(.system(size: 14, weight: .semibold)).frame(width: 36, height: 36).background(Color.triSurface2, in: Circle())
                }
                .disabled(current == nil)
                Button { showBin = true } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "trash.fill")
                        if lib.binCount > 0 { Text(Fmt.size(lib.binBytes)).font(.caption.bold()).contentTransition(.numericText()) }
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .padding(.horizontal, 12).frame(height: 36)
                    .background(lib.binCount > 0 ? Color.red.opacity(0.2) : Color.triSurface2, in: Capsule())
                    .foregroundStyle(lib.binCount > 0 ? .red : .primary)
                }
            }
            ProgressView(value: Double(index), total: Double(max(queue.count, 1))).tint(.triAccent)
        }
        .padding(.horizontal, 16).padding(.top, 6)
    }

    // MARK: Tampons GARDER / SUPPRIMER

    private var progress: CGFloat { min(1, max(abs(offset.width), -offset.height) / 220) }
    private var stamps: some View {
        ZStack {
            Stamp(text: "GARDER", color: .triAccent, angle: -14).opacity(Double(max(0, min(1, offset.width / 110))))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(28)
            Stamp(text: "CORBEILLE", color: .triDanger, angle: 14).opacity(Double(max(0, min(1, -offset.width / 110))))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(28)
            Stamp(text: "FAVORI", color: .yellow, angle: 0).opacity(abs(offset.width) < 70 ? Double(max(0, min(1, (-offset.height - 30) / 110))) : 0)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom).padding(.bottom, 140)
        }
        .allowsHitTesting(false)
    }

    // MARK: Geste

    private var drag: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { v in
                guard !flying else { return }
                offset = v.translation
                let zone = v.translation.width > 110 ? 1 : v.translation.width < -110 ? -1 : (v.translation.height < -120 && abs(v.translation.width) < 70 ? 2 : 0)
                if zone != lastHapticZone { if zone != 0 { UIImpactFeedbackGenerator(style: .light).impactOccurred() }; lastHapticZone = zone }
            }
            .onEnded { v in
                guard !flying else { return }
                let w = v.translation.width, h = v.translation.height
                let pw = v.predictedEndTranslation.width
                if w > 110 || pw > 320 { decide(.keep) }
                else if w < -110 || pw < -320 { decide(.delete) }
                else if h < -120 && abs(w) < 90 { decide(.favorite) }
                else { withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { offset = .zero } }
                lastHapticZone = 0
            }
    }

    // MARK: Boutons

    private var buttons: some View {
        VStack(spacing: 0) {
            if let c = current, Compressor.worthIt(c) {
                Button { compressing = c } label: {
                    Label("Compresser · gagner ≈ \(Fmt.size(c.size - Compressor.estimate(c)))", systemImage: "wand.and.stars")
                        .font(.subheadline.weight(.semibold)).padding(.horizontal, 16).padding(.vertical, 10)
                        .background(Color.blue.opacity(0.2), in: Capsule()).foregroundStyle(.blue)
                }
                .buttonStyle(PressStyle())
                .padding(.top, 12)
                .transition(.opacity)
            }
            actionButtons
        }
    }

    private var actionButtons: some View {
        HStack(spacing: 22) {
            RoundButton(symbol: "arrow.uturn.backward", color: .white, size: 52, label: "Annuler le dernier choix") { undo() }.disabled(undoStack.isEmpty).opacity(undoStack.isEmpty ? 0.35 : 1)
            RoundButton(symbol: "trash", color: .triDanger, size: 72, label: "Mettre dans la corbeille de Tri") { decide(.delete) }
            RoundButton(symbol: "star.fill", color: .yellow, size: 52, label: "Garder en favori") { decide(.favorite) }
            RoundButton(symbol: "checkmark", color: .triAccent, size: 72, label: "Garder") { decide(.keep) }
        }
        .disabled(current == nil)
        .opacity(current == nil ? 0 : 1)
        .padding(.vertical, 18)
    }

    // MARK: Actions

    private func decide(_ d: Decision) {
        guard let it = current, !flying else { return }
        flying = true
        UIImpactFeedbackGenerator(style: d == .delete ? .rigid : .medium).impactOccurred()
        let target: CGSize
        switch d {
        case .keep: target = CGSize(width: 600, height: offset.height + 40)
        case .delete: target = CGSize(width: -600, height: offset.height + 40)
        case .favorite: target = CGSize(width: offset.width, height: -1000)
        }
        withAnimation(.easeIn(duration: 0.22)) { offset = target }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(220))
            undoStack.append(UndoStep(index: index, item: it, previous: lib.decisions[it.id]))
            if undoStack.count > 300 { undoStack.removeFirst() }
            lib.decide(it, d)
            if index == 0 { hintSeen += 1 }
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { index += 1; offset = .zero }
            flying = false
        }
    }

    /// Après compression, l'original est déjà dans la corbeille : on passe à la suite
    private func skipCompressed(_ it: MediaItem) {
        guard current?.id == it.id else { return }
        undoStack.append(UndoStep(index: index, item: it, previous: nil))
        var t = Transaction(); t.disablesAnimations = true
        withTransaction(t) { index += 1; offset = .zero }
    }

    private func undo() {
        guard let step = undoStack.popLast(), !flying else { return }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        lib.decide(step.item, step.previous)
        index = step.index
        offset = CGSize(width: 0, height: -700)
        withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { offset = .zero }
    }
}

struct Stamp: View {
    let text: String; let color: Color; let angle: Double
    var body: some View {
        Text(text).font(.system(size: 30, weight: .black)).tracking(2).foregroundStyle(color)
            .padding(.horizontal, 14).padding(.vertical, 6)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(color, lineWidth: 4))
            .rotationEffect(.degrees(angle))
    }
}

struct RoundButton: View {
    let symbol: String; let color: Color; let size: CGFloat; var label: String = ""; let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size * 0.38, weight: .bold)).foregroundStyle(color)
                .frame(width: size, height: size)
                .background(Color.triSurface, in: Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.1)))
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }
}

// MARK: - Carte

struct CardView: View {
    let item: MediaItem
    let tags: [String]
    let live: Bool
    var body: some View {
        GeometryReader { g in
            ZStack {
                if !item.isVideo {
                    AssetImage(asset: item.asset, target: CGSize(width: 60, height: 60), fill: true)
                        .frame(width: g.size.width, height: g.size.height).blur(radius: 30).opacity(0.55).clipped()
                }
                if item.isVideo && live {
                    AssetVideo(asset: item.asset)
                } else {
                    AssetImage(asset: item.asset, target: g.size, fill: false).background(Color.clear)
                }
                VStack(alignment: .leading) {
                    if !tags.isEmpty || item.isVideo {
                        FlowTags(tags: (item.isVideo ? ["Vidéo · \(Fmt.duration(item.duration))"] : []) + tags)
                    }
                    Spacer()
                    VStack(alignment: .leading, spacing: 4) {
                        Text(Fmt.size(item.size)).font(.system(size: 34, weight: .heavy, design: .rounded))
                        Text("\(Fmt.date(item.date)) · \(item.resolution)").font(.subheadline).foregroundStyle(.white.opacity(0.8))
                    }
                    .padding(.top, 60)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom).padding(-20).allowsHitTesting(false))
                }
                .padding(18)
                .allowsHitTesting(false)
            }
            .frame(width: g.size.width, height: g.size.height)
            .background(Color(white: 0.06))
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.08)))
            .shadow(color: .black.opacity(0.5), radius: 20, y: 10)
        }
    }
}

struct FlowTags: View {
    let tags: [String]
    var body: some View {
        HStack(spacing: 6) {
            ForEach(tags.prefix(3), id: \.self) { t in
                let alert = ["Doublon", "Rafale", "Presque identique", "Floue / ratée"].contains(t)
                Text(t).font(.caption.weight(.bold)).padding(.horizontal, 10).padding(.vertical, 5)
                    .background(alert ? AnyShapeStyle(Color.red.opacity(0.85)) : AnyShapeStyle(.ultraThinMaterial), in: Capsule())
            }
        }
    }
}

struct DetailsSheet: View {
    @Environment(Library.self) private var lib
    let item: MediaItem
    var body: some View {
        NavigationStack {
            List {
                Section {
                    row("Poids", Fmt.size(item.size))
                    row("Date", Fmt.dateTime(item.date))
                    row("Résolution", item.resolution)
                    if item.isVideo { row("Durée", Fmt.duration(item.duration)) }
                    row("Fichier", item.filename)
                    if item.asset.location != nil { row("Lieu", "Oui (GPS)") }
                }
                if let o = lib.duplicateOriginal[item.id], let orig = lib.items.first(where: { $0.id == o }) {
                    Section("Original conservé") {
                        HStack(spacing: 12) {
                            AssetImage(asset: orig.asset, target: CGSize(width: 70, height: 70)).frame(width: 70, height: 70).clipShape(RoundedRectangle(cornerRadius: 10))
                            VStack(alignment: .leading) { Text(Fmt.date(orig.date)); Text(Fmt.size(orig.size)).foregroundStyle(.secondary) }
                        }
                    }
                }
            }
            .navigationTitle("Détails").navigationBarTitleDisplayMode(.inline)
        }
    }
    private func row(_ k: String, _ v: String) -> some View { HStack { Text(k).foregroundStyle(.secondary); Spacer(); Text(v).multilineTextAlignment(.trailing) } }
}

// MARK: - Fin de catégorie

struct DoneView: View {
    @Environment(Library.self) private var lib
    let category: Category
    @Binding var showBin: Bool
    let close: () -> Void
    @State private var deleting = false
    @State private var freed: Int64?
    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            if let freed {
                Text("🎉").font(.system(size: 70))
                Text(Fmt.size(freed)).font(.system(size: 48, weight: .heavy, design: .rounded)).foregroundStyle(.triAccent)
                Text("supprimés de ta galerie. Ils restent 30 jours dans « Supprimés récemment » : vide cet album pour récupérer la place tout de suite.")
                    .foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal, 30)
                Button("Continuer", action: close).buttonStyle(.borderedProminent).controlSize(.large)
            } else {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 64)).foregroundStyle(.triAccent)
                Text("Catégorie terminée").font(.title2.bold())
                if lib.binCount > 0 {
                    Text("\(Fmt.count(lib.binCount)) éléments dans ta corbeille").foregroundStyle(.secondary)
                    Button {
                        Task {
                            deleting = true
                            let r = await lib.emptyBin()
                            deleting = false
                            if r.ok { UINotificationFeedbackGenerator().notificationOccurred(.success); withAnimation(.spring) { freed = r.bytes } }
                        }
                    } label: {
                        HStack { if deleting { ProgressView().tint(.white) }; Text("Supprimer \(Fmt.size(lib.binBytes))").font(.headline) }
                            .frame(maxWidth: .infinity).padding(.vertical, 18).background(.red, in: RoundedRectangle(cornerRadius: 18)).foregroundStyle(.white)
                    }
                    .padding(.horizontal, 30)
                    Button("Revoir la corbeille avant") { showBin = true }.font(.subheadline)
                } else {
                    Text("Rien à supprimer ici.").foregroundStyle(.secondary)
                }
                Button("Retour à l'accueil", action: close).padding(.top, 8)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}

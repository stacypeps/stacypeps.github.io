import SwiftUI
import Photos

struct SwipeSession: View {
    let source: SortSource
    @Environment(Library.self) private var lib
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase

    @State private var queue: [MediaItem] = []
    @State private var loaded = false
    @State private var index = 0
    @State private var offset: CGSize = .zero
    /// Photos déjà choisies qui finissent de s'envoler : elles ne bloquent jamais le geste suivant
    @State private var flyers: [Flyer] = []
    /// Où la loupe regarde ; `nil` = pas de loupe, le doigt trie
    @State private var loupe: CGPoint?
    @State private var touch = CGPoint.zero
    @GestureState private var dragging = false
    @State private var undoStack: [UndoStep] = []
    @State private var showBin = false
    @State private var viewing: MediaItem?
    @State private var chosenInViewer: Decision?
    /// Chrono du tri de 60 secondes : part au premier geste, `nil` = sans chrono
    @State private var secondsLeft: Double?
    @State private var clockStarted = false
    @State private var lastHapticZone = 0
    @State private var showGrid = false
    @State private var gridSelection: Set<String> = []
    @State private var compressing: MediaItem?
    @AppStorage("swipeHintSeen") private var hintSeen = 0
    private var showHint: Bool { hintSeen < 3 && index < 2 }

    struct Flyer { let item: MediaItem; var offset: CGSize }
    struct UndoStep { let index: Int; let item: MediaItem; let previous: Decision? }

    private var current: MediaItem? { index < queue.count ? queue[index] : nil }
    /// Celle qu'on trie, la suivante, puis celles qui partent. L'identité est la photo : elle ne se recharge pas en changeant de rôle.
    private var stack: [MediaItem] {
        let gone = Set(flyers.map(\.item.id))
        return (finished ? [] : queue[index...].prefix(2).filter { !gone.contains($0.id) }) + flyers.map(\.item)
    }
    private var timeUp: Bool { secondsLeft == 0 }
    private var finished: Bool { current == nil || timeUp }
    private var clockRunning: Bool { clockStarted && !finished && phase == .active && viewing == nil && compressing == nil && !showBin && !showGrid }

    var body: some View {
        VStack(spacing: 0) {
            header
            if !loaded {
                Color.clear
            } else if finished && flyers.isEmpty {
                DoneView(sheet: undoStack.compactMap { s in lib.decisions[s.item.id].map { (s.item, $0) } }, timeUp: timeUp && current != nil, showBin: $showBin, resume: { secondsLeft = nil }, close: close)
            } else {
                ZStack {
                    ForEach(stack) { it in
                        let flyer = flyers.first { $0.item.id == it.id }
                        let top = it.id == current?.id
                        let at = flyer?.offset ?? (top ? offset : .zero)
                        let depth = flyer == nil && !top ? progress : 1
                        CardView(item: it, live: flyer != nil || (top && viewing == nil && compressing == nil), mark: at, loupe: top && flyer == nil ? loupe : nil)
                            .offset(at)
                            .rotationEffect(.degrees(max(-5, min(5, Double(at.width) / 30))), anchor: .bottom)
                            .scaleEffect(0.9 + 0.1 * depth)
                            .opacity(depth)
                            .allowsHitTesting(flyer == nil && top)
                            .accessibilityHidden(flyer != nil || !top)
                            .zIndex(flyer != nil ? 2 : top ? 1 : 0)
                            .transition(.identity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(drag)   // sur la pile, qui ne bouge pas avec la photo
                .padding(.horizontal, 14).padding(.vertical, 10)
                if let shown = current ?? flyers.last?.item { caption(shown) }
                buttons
            }
        }
        .background(TableBackground())
        .task(id: clockRunning) {
            guard clockRunning else { return }
            while let left = secondsLeft, left > 0 {
                try? await Task.sleep(for: .milliseconds(500))
                if Task.isCancelled { return }
                secondsLeft = max(0, left - 0.5)
            }
            if timeUp { UINotificationFeedbackGenerator().notificationOccurred(.success); offset = .zero }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            queue = lib.queue(for: source)
            if source == .sprint { secondsLeft = 60 }
        }
        .onChange(of: dragging) { _, on in
            // Geste interrompu par iOS (appel, notification) : `onEnded` n'arrive pas, la carte revient à sa place
            if !on, offset != .zero { withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { offset = .zero } }
        }
        .task(id: dragging) {
            if dragging {   // doigt posé sans bouger : la loupe
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled, offset == .zero, let current, !current.isVideo else { return }
                loupe = touch
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            } else if loupe != nil {   // geste interrompu : `onEnded` ne l'a pas rangée
                try? await Task.sleep(for: .milliseconds(100))
                loupe = nil
            }
        }
        .sheet(isPresented: $showBin) { BinView() }
        .fullScreenCover(item: $viewing, onDismiss: {
            if let d = chosenInViewer { chosenInViewer = nil; decide(d) }
        }) { it in MediaViewer(item: it) { chosenInViewer = $0 } }
        .sheet(item: $compressing) { it in
            CompressSheet(item: it, autoStart: ProcessInfo.processInfo.environment["TRI_SCREEN"] == "compress") { skipCompressed(it) }.presentationDetents([.large])
        }
        .sheet(isPresented: $showGrid) {
            NavigationStack {
                PickGridScreen(title: source.title, items: Array(queue.dropFirst(index)), selection: $gridSelection, commitTitle: "Mettre à la corbeille") {
                    lib.moveToBin(gridSelection)
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    gridSelection = []
                    queue = lib.queue(for: source); index = 0; undoStack = []
                    showGrid = false
                }
                .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Fermer") { showGrid = false } } }
            }
        }
        .task {
            if ProcessInfo.processInfo.environment["TRI_SCREEN"] == "compress", let v = queue.first(where: { Compressor.worthIt($0) }) {
                compressing = v
            }
            if ProcessInfo.processInfo.environment["TRI_SCREEN"] == "viewer" { viewing = queue.first { !$0.isVideo } }
        }
    }

    // MARK: En-tête

    private var header: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                CircleIcon(symbol: "xmark", label: "Fermer", action: close)
                Group {
                    if let s = secondsLeft, loaded, !finished {
                        Text("\(Int(s.rounded(.up)))").font(.big(44)).foregroundStyle(s < 10 ? Color.triDanger : TriTheme.text).contentTransition(.numericText())
                            .accessibilityLabel("\(Int(s.rounded(.up))) secondes")
                    } else { Text(source.title).font(.headline).lineLimit(1).minimumScaleFactor(0.8) }
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                Menu {
                    if let current, !finished { Button("Voir en grand", systemImage: "arrow.up.left.and.arrow.down.right") { viewing = current } }
                    if !finished { Button("Choisir dans la grille", systemImage: "square.grid.3x3") { showGrid = true } }
                    Button("Ouvrir la corbeille", systemImage: "trash") { showBin = true }
                } label: { CircleIconLabel(symbol: "ellipsis") }
                    .accessibilityLabel("Plus d'options")
            }
            if loaded && !finished {
                GeometryReader { g in
                    let part = secondsLeft.map { $0 / 60 } ?? Double(index) / Double(max(queue.count, 1))
                    Rule().overlay(alignment: .leading) { Rectangle().fill(TriTheme.text).frame(width: g.size.width * part, height: 4) }
                        .animation(.linear(duration: secondsLeft == nil ? 0.2 : 0.5), value: part)
                }
                .frame(height: 4).accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 16).padding(.top, 6)
    }

    private func close() { lib.saveState(); dismiss() }

    private var progress: CGFloat { min(1, max(abs(offset.width), -offset.height) / 220) }

    // MARK: Geste

    /// Un seul geste pour tout : toucher ouvre en grand, rester posé sort la loupe, glisser trie
    private var drag: some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($dragging) { _, d, _ in d = true }
            .onChanged { v in
                guard !finished else { return }
                touch = v.location
                if loupe != nil { loupe = v.location; return }
                guard offset != .zero || Self.moved(v) else { return }
                clockStarted = true
                offset = v.translation
                let zone = v.translation.width > 110 ? 1 : v.translation.width < -110 ? -1 : (v.translation.height < -120 && abs(v.translation.width) < 70 ? 2 : 0)
                if zone != lastHapticZone { if zone != 0 { UIImpactFeedbackGenerator(style: .light).impactOccurred() }; lastHapticZone = zone }
            }
            .onEnded { v in
                if loupe != nil { loupe = nil; return }
                guard !finished else { return }
                guard Self.moved(v) else { offset = .zero; viewing = current; return }
                let w = v.translation.width, h = v.translation.height
                let pw = v.predictedEndTranslation.width
                if w > 110 || pw > 320 { decide(.keep) }
                else if w < -110 || pw < -320 { decide(.delete) }
                else if h < -120 && abs(w) < 90 { decide(.favorite) }
                else { withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { offset = .zero } }
                lastHapticZone = 0
            }
    }

    private static func moved(_ v: DragGesture.Value) -> Bool { hypot(v.translation.width, v.translation.height) > 8 }

    // MARK: Boutons

    /// Tout ce qui se lit est sur la table, jamais sur la photo
    private func caption(_ it: MediaItem) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .lastTextBaseline) {
                BigSize(bytes: it.size, size: 60)
                Spacer(minLength: 12)
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(Fmt.count(index + 1)) sur \(Fmt.count(queue.count))")
                    Text(it.isVideo ? "\(Fmt.date(it.date)) · \(Fmt.duration(it.duration))" : Fmt.date(it.date))
                    if lib.binCount > 0 {
                        Text("\(Fmt.size(lib.binBytes)) à jeter").foregroundStyle(.triDanger).contentTransition(.numericText())
                    }
                }
                .font(.edge).foregroundStyle(.triText2).lineLimit(1).minimumScaleFactor(0.7)
            }
            if showHint {
                Text("À gauche pour jeter, à droite pour garder, vers le haut pour un favori. Appui long : la loupe.")
                    .font(.footnote).foregroundStyle(.triText2).fixedSize(horizontal: false, vertical: true)
            } else if let reason = lib.reason(for: it) {
                Text(reason).font(.subheadline.weight(.semibold)).lineLimit(2)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)   // la photo reste visible en très grand texte
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, TriTheme.margin)
    }

    private var buttons: some View {
        VStack(spacing: 0) {
            if !showHint, let c = current, secondsLeft == nil, Compressor.worthIt(c) {
                Button { compressing = c } label: {
                    Text("Compresser et gagner ≈ \(Fmt.size(c.size - Compressor.estimate(c)))").underline()
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.triAccent).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .padding(.horizontal, TriTheme.margin).contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
            }
            Rule().padding(.top, 10)
            HStack(spacing: 0) {
                PencilButton(kind: .cross, title: "Jeter", label: "Mettre dans la corbeille de Tri") { decide(.delete) }
                CircleIcon(symbol: "arrow.uturn.backward", label: "Annuler le dernier choix") { undo() }.disabled(undoStack.isEmpty).opacity(undoStack.isEmpty ? 0.3 : 1)
                Button { decide(.favorite) } label: { GreaseMark(kind: .star, width: 3.5).frame(width: 26, height: 26).frame(width: 52, height: 52).contentShape(Rectangle()) }
                    .buttonStyle(PressStyle()).accessibilityLabel("Garder en favori")
                PencilButton(kind: .circle, title: "Garder", label: "Garder") { decide(.keep) }
            }
            .padding(.bottom, 4)
        }
    }

    // MARK: Actions

    private func decide(_ d: Decision) {
        guard let it = current, !finished else { return }
        clockStarted = true
        UIImpactFeedbackGenerator(style: d == .delete ? .rigid : .medium).impactOccurred()
        undoStack.append(UndoStep(index: index, item: it, previous: lib.decisions[it.id]))
        if undoStack.count > 300 { undoStack.removeFirst() }
        lib.decide(it, d)
        if index == 0 { hintSeen += 1 }
        let target = switch d {
        case .keep: CGSize(width: 600, height: offset.height + 40)
        case .delete: CGSize(width: -600, height: offset.height + 40)
        case .favorite: CGSize(width: offset.width / 2, height: -1000)
        }
        withAnimation(.easeIn(duration: 0.22)) {
            flyers.append(Flyer(item: it, offset: target))
            index += 1
            offset = .zero
        }
        let said = d == .keep ? "Gardé" : d == .delete ? "Dans la corbeille" : "Favori"
        AccessibilityNotification.Announcement(current.map { "\(said). Suivant : \(Fmt.size($0.size)), \(lib.reason(for: $0) ?? Fmt.date($0.date))" } ?? said).post()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(240))
            flyers.removeAll { $0.item.id == it.id }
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
        guard let step = undoStack.popLast() else { return }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        lib.decide(step.item, step.previous)
        flyers.removeAll { $0.item.id == step.item.id }
        index = step.index
        offset = CGSize(width: 0, height: -700)
        withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { offset = .zero }
    }
}

/// Grand bouton : la marque au crayon gras et son nom
struct PencilButton: View {
    let kind: GreaseMark.Kind; let title: String; let label: String; let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                GreaseMark(kind: kind, width: 5).frame(width: 32, height: 32)
                Text(title).font(.big(30)).foregroundStyle(TriTheme.text)
            }
            .frame(maxWidth: .infinity, minHeight: 84).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }
}

// MARK: - Vue de film

/// Une vue découpée dans la pellicule, à la forme de la photo
struct CardView: View {
    let item: MediaItem
    let live: Bool
    var mark: CGSize = .zero
    /// Point regardé à la loupe, dans le repère de la vue
    var loupe: CGPoint? = nil
    /// Petite marque posée dans un coin
    var stamp: GreaseMark.Kind? = nil
    private static let edge: CGFloat = 18, side: CGFloat = 7

    var body: some View {
        GeometryReader { g in
            let p = photoSize(in: g.size)
            ZStack {
                if item.isVideo && live { AssetVideo(asset: item.asset) }
                else { AssetImage(asset: item.asset, target: p, placeholder: Color(white: 0.2)) }
            }
            .frame(width: p.width, height: p.height)
            .overlay { SwipeMark(offset: mark) }
            .overlay(alignment: .bottomTrailing) {
                if let stamp { GreaseMark(kind: stamp, width: 6).frame(width: 40, height: 40).padding(12).background(TriTheme.background) }
            }
            .overlay {
                if let loupe { Loupe(asset: item.asset, photo: p, at: CGPoint(x: loupe.x - (g.size.width - p.width) / 2, y: loupe.y - (g.size.height - p.height) / 2)) }
            }
            .padding(.vertical, Self.edge).padding(.horizontal, Self.side)
            .background(FilmBase())
            .frame(width: g.size.width, height: g.size.height)
        }
    }

    private func photoSize(in s: CGSize) -> CGSize {
        let w = max(1, s.width - Self.side * 2), h = max(1, s.height - Self.edge * 2)
        let ratio = CGFloat(max(item.asset.pixelWidth, 1)) / CGFloat(max(item.asset.pixelHeight, 1))
        return w / h > ratio ? CGSize(width: h * ratio, height: h) : CGSize(width: w, height: w / ratio)
    }
}

struct Loupe: View {
    let asset: PHAsset
    let photo: CGSize
    let at: CGPoint
    private static let size: CGFloat = 170, zoom: CGFloat = 3
    var body: some View {
        let x = min(max(at.x, 0), photo.width), y = min(max(at.y, 0), photo.height)
        let big = CGSize(width: photo.width * Self.zoom, height: photo.height * Self.zoom)
        TriTheme.film
            .overlay {
                AssetImage(asset: asset, target: big, placeholder: .clear).frame(width: big.width, height: big.height)
                    .offset(x: big.width / 2 - x * Self.zoom, y: big.height / 2 - y * Self.zoom)
            }
            .frame(width: Self.size, height: Self.size)
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(.white, lineWidth: 3)).overlay(Circle().strokeBorder(TriTheme.film, lineWidth: 1.5))
            .position(x: x, y: y - 110)   // au-dessus du doigt
            .allowsHitTesting(false)
    }
}

// MARK: - Fin d'une session

struct DoneView: View {
    @Environment(Library.self) private var lib
    let sheet: [(item: MediaItem, decision: Decision)]
    /// Le chrono est fini mais il reste des éléments
    let timeUp: Bool
    @Binding var showBin: Bool
    let resume: () -> Void
    let close: () -> Void
    @State private var deleting = false
    @State private var freed: Int64?
    /// Jeté pendant cette session, sans ce qui attendait déjà
    private var here: Int64 { sheet.reduce(0) { $0 + ($1.decision == .delete ? $1.item.size : 0) } }
    var body: some View {
        if let freed {
            SuccessView(bytes: freed, doneTitle: "Continuer", done: close)
        } else if lib.binCount > 0 {
            TriEndScreen(bytes: here > 0 ? here : lib.binBytes,
                         title: here == 0 ? "dans la corbeille de Tri" : timeUp ? "à jeter, en 60 secondes" : "à jeter",
                         message: (here > 0 && here < lib.binBytes ? "Avec tes choix d'avant, la corbeille de Tri contient \(Fmt.items(lib.binCount)), \(Fmt.size(lib.binBytes))." : "\(Fmt.items(lib.binCount)) en tout.") + " Rien n'est encore supprimé.", sheet: sheet) {
                TriPrimaryButton(title: "Vérifier \(Fmt.items(lib.binCount))") { showBin = true }.disabled(deleting)
                TriSecondaryButton(title: deleting ? "Suppression…" : "Tout supprimer", color: TriTheme.danger) {
                    Task {
                        deleting = true
                        let r = await lib.emptyBin()
                        deleting = false
                        if r.ok { UINotificationFeedbackGenerator().notificationOccurred(.success); withAnimation(.spring) { freed = r.bytes } }
                    }
                }
                .disabled(deleting)
                more
            }
        } else {
            TriEndScreen(title: timeUp ? "60 secondes, c'est fini" : "Tout est trié ici", message: "Rien à jeter.", sheet: sheet) { more }
        }
    }

    private var more: some View {
        Group {
            if timeUp { TriSecondaryButton(title: "Continuer sans chrono", action: resume) }
            Button(action: close) { Text("Retour à l'accueil").font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()) }
        }
        .disabled(deleting)
    }
}

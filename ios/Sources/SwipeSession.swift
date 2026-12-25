import SwiftUI
import Photos

struct SwipeSession: View {
    let source: SortSource
    /// Posé dans l'onglet Trier : ni croix ni titre, et une autre pile après celle-ci
    var deck: Deck? = nil
    struct Deck { let active: Bool; let next: PileKind?; let go: (PileKind) -> Void; let choose: () -> Void }
    @Environment(Library.self) private var lib
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase

    @State private var queue: [MediaItem] = []
    @State private var loaded = false
    @State private var index = 0
    /// Le tri avance par planches de 20 : une vraie fin, au lieu d'une file de milliers de photos
    @State private var sheetStart = 0
    static let sheetSize = PileKind.size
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
    @State private var sharing: MediaItem?
    @State private var filing: MediaItem?
    @State private var filingFailed = false
    /// Petit mot qui confirme une action, à la place de la raison
    @State private var note: String?
    @AppStorage("lastAlbum") private var lastAlbum = ""
    @State private var recentAlbum: PHAssetCollection?
    @AppStorage("swipeHintSeen") private var hintSeen = 0
    /// Photo d'une autre année glissée dans la pile
    @State private var found: String?
    @AppStorage("pileDay") private var pileDay = ""
    @AppStorage("pileCount") private var pileCount = 0
    private var showHint: Bool { hintSeen < 3 && index < 2 }

    struct Flyer { let item: MediaItem; var offset: CGSize }
    struct UndoStep { let index: Int; let item: MediaItem; let previous: Decision?; var wasLater = false; var album: PHAssetCollection? = nil }

    private var current: MediaItem? { index < queue.count ? queue[index] : nil }
    /// Celle qu'on trie, les suivantes (déjà chargées), puis celles qui partent. L'identité est la photo : elle ne se recharge pas en changeant de rôle.
    private var stack: [MediaItem] {
        let gone = Set(flyers.map(\.item.id))
        return (finished ? [] : queue[index...].prefix(4).filter { !gone.contains($0.id) }) + flyers.map(\.item)
    }
    private var timeUp: Bool { secondsLeft == 0 }
    private var finished: Bool { current == nil || timeUp || sheetDone }
    /// Dernière photo de la planche (exclue). Un petit reste rejoint la planche précédente.
    private var sheetEnd: Int { secondsLeft != nil || queue.count - sheetStart <= Self.sheetSize + 8 ? queue.count : sheetStart + Self.sheetSize }
    private var sheetDone: Bool { index >= sheetEnd && index < queue.count }
    private var sheetNumber: Int { sheetStart / Self.sheetSize + 1 }
    private var clockRunning: Bool { clockStarted && !finished && phase == .active && viewing == nil && compressing == nil && filing == nil && sharing == nil && !showBin && !showGrid }

    var body: some View {
        VStack(spacing: 0) {
            header
            if !loaded {
                Color.clear
            } else if sheetDone && flyers.isEmpty {
                sheetBreak
            } else if finished && flyers.isEmpty, let deck {
                pileEnd(deck)
            } else if finished && flyers.isEmpty {
                DoneView(sheet: undoStack.compactMap { s in lib.decisions[s.item.id].map { (s.item, $0) } }, timeUp: timeUp && current != nil, showBin: $showBin, resume: { secondsLeft = nil }, close: close)
            } else {
                ZStack {
                    ForEach(stack) { it in
                        let flyer = flyers.first { $0.item.id == it.id }
                        let top = it.id == current?.id
                        let at = flyer?.offset ?? (top ? offset : .zero)
                        let second = index + 1 < queue.count && it.id == queue[index + 1].id
                        let depth = flyer != nil || top ? 1 : second ? progress : 0
                        CardView(item: it, live: flyer != nil || (top && deck?.active != false && viewing == nil && compressing == nil), mark: at, loupe: top && flyer == nil ? loupe : nil)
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
                .padding(.horizontal, 4).padding(.vertical, 10)
                if let shown = current ?? flyers.last?.item { caption(shown) }
                buttons
            }
        }
        .background { if deck == nil { TableBackground() } }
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
            addSurprise()
            Feel.ready()
            recentAlbum = Albums.find(lastAlbum)
            if source == .sprint { secondsLeft = 60 }
        }
        .onChange(of: lib.partial) { addSurprise() }
        .onChange(of: deck?.active) { _, on in if on == true { refresh() } }
        .onChange(of: finished) { _, done in
            guard done, deck != nil, !undoStack.isEmpty else { return }
            let today = Date().formatted(.iso8601.year().month().day())
            if pileDay != today { pileDay = today; pileCount = 0 }
            pileCount += 1
        }
        .task { await nudge() }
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
        .sheet(isPresented: $showBin, onDismiss: {
            // Corbeille vidée en fin de pile : on enchaîne, sans repasser par une planche vide
            if let deck, finished, lib.binCount == 0, let next = deck.next { deck.go(next) }
        }) { BinView() }
        .sheet(item: $filing) { it in AlbumPicker { file(it, in: $0) }.presentationDetents([.medium, .large]) }
        .sharing($sharing)
        .alert("Photo non rangée", isPresented: $filingFailed) { Button("OK") {} } message: { Text("iOS a refusé. Vérifie que Tri a l'accès complet à tes photos.") }
        .task(id: note) {
            guard note != nil else { return }
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { note = nil }
        }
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
                    queue = lib.queue(for: source); index = 0; sheetStart = 0; undoStack = []
                    showGrid = false
                }
                .toolbar { TriClose { showGrid = false } }
            }
        }
        .task {
            if ProcessInfo.processInfo.environment["TRI_SCREEN"] == "compress", let v = queue.first(where: { Compressor.worthIt($0) }) ?? queue.first {
                compressing = v
            }
            if ProcessInfo.processInfo.environment["TRI_SCREEN"] == "viewer" { viewing = queue.first { !$0.isVideo } }
        }
    }

    // MARK: Fin de planche

    private var sheetBreak: some View {
        let steps = undoStack.filter { $0.index >= sheetStart }
        let sheet = steps.compactMap { s in lib.decisions[s.item.id].map { (item: s.item, decision: $0) } }
        let out = sheet.filter { $0.decision == .delete }, later = steps.filter { lib.isLater($0.item) }.count
        let bytes = out.reduce(Int64(0)) { $0 + $1.item.size }
        let said = ["\(Fmt.count(sheet.count - out.count)) à garder", later > 0 ? "\(Fmt.count(later)) à revoir" : nil].compactMap { $0 }.joined(separator: ", ")
        return TriEndScreen(bytes: out.isEmpty ? nil : bytes, title: out.isEmpty ? "Planche \(sheetNumber) terminée" : "à jeter sur la planche \(sheetNumber)",
                            message: "\(said). Tu t'es trompé ? Touche une photo pour changer.", sheet: sheet, flip: flip) {
            TriPrimaryButton(title: "Planche suivante") { withAnimation(.snappy) { sheetStart = index } }
            TriSecondaryButton(title: "S'arrêter là", action: close)
        }
    }

    // MARK: Fin de pile (onglet Trier)

    private func pileEnd(_ deck: Deck) -> some View {
        let sheet = undoStack.compactMap { s in lib.decisions[s.item.id].map { (item: s.item, decision: $0) } }
        let out = sheet.filter { $0.decision == .delete }, bytes = out.reduce(Int64(0)) { $0 + $1.item.size }
        let title = sheet.isEmpty ? "Rien à trier ici" : out.isEmpty ? "Tout est gardé" : "à récupérer, \(Fmt.items(out.count)) sur \(Fmt.count(sheet.count))"
        let nth = pileCount > 1 && !sheet.isEmpty ? "\(Fmt.count(pileCount)) piles aujourd'hui. " : ""
        return TriEndScreen(bytes: out.isEmpty ? nil : bytes, title: title, message: sheet.isEmpty ? nil : nth + (out.isEmpty ? "" : "Rien n'est encore supprimé. ") + "Une erreur ? Touche la photo.", sheet: sheet, flip: flip, table: false) {
            if let next = deck.next {
                TriPrimaryButton(title: source == .pile(next) ? "Encore 20" : "Pile suivante : \(next.title.prefix(1).lowercased() + next.title.dropFirst())") { deck.go(next) }
            } else {
                TriPrimaryButton(title: "Trier autrement", action: deck.choose)
            }
            if lib.binCount > 0 { TriSecondaryButton(title: "Vider la corbeille · \(Fmt.size(lib.binBytes))") { showBin = true } }
        }
    }

    /// Ce qui a été trié ou supprimé ailleurs quitte la pile
    private func refresh() {
        guard loaded, index < queue.count else { return }
        queue = Array(queue[..<index]) + queue[index...].filter(lib.isOpen)
    }

    private func addSurprise() {
        guard source == .pile(.recent), found == nil, !lib.partial, index < 5, queue.count > 12, let it = lib.surprise(notIn: Set(queue.map(\.id))) else { return }
        queue.insert(it, at: index + 6); queue.removeLast()
        found = it.id
    }

    /// Tout premier tri : la photo montre d'elle-même où elle peut aller
    private func nudge() async {
        guard deck != nil, hintSeen == 0, !reduceMotion else { return }
        for x in [0, -95, 0, 95, 0] as [CGFloat] {
            try? await Task.sleep(for: .milliseconds(x == 0 ? 750 : 650))
            guard !Task.isCancelled, !dragging, index == 0, viewing == nil else { return }
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { offset = CGSize(width: x, height: 0) }
        }
    }

    /// Un favori se change dans le tri, pas d'un simple toucher
    private func flip(_ it: MediaItem) {
        guard let d = lib.decisions[it.id], d != .favorite else { return }
        withAnimation(.snappy) { lib.decide(it, d == .delete ? .keep : .delete) }
    }

    // MARK: En-tête

    private var header: some View {
        VStack(spacing: 10) {
            if deck == nil { HStack(spacing: 12) {
                CircleIcon(symbol: "xmark", label: "Fermer", action: close)
                Group {
                    if let s = secondsLeft, loaded, !finished {
                        Text("\(Int(s.rounded(.up)))").font(.big(44)).foregroundStyle(s < 10 ? Color.triDanger : TriTheme.text).contentTransition(.numericText())
                            .accessibilityLabel("\(Int(s.rounded(.up))) secondes")
                    } else { Text(source.title).font(.headline).lineLimit(1).minimumScaleFactor(0.8) }
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                menu
            } }
            if loaded && !finished {
                if let left = secondsLeft {
                    GeometryReader { g in
                        Rule().overlay(alignment: .leading) { Rectangle().fill(TriTheme.text).frame(width: g.size.width * left / 60, height: 4) }
                            .animation(.linear(duration: 0.5), value: left)
                    }
                    .frame(height: 4).accessibilityHidden(true)
                } else if sheetEnd <= queue.count, sheetEnd - sheetStart > 2 {   // une ou deux photos : rien à situer
                    ReelStrip(items: Array(queue[sheetStart..<sheetEnd]), index: index - sheetStart)
                        .padding(.horizontal, deck == nil ? -16 : -TriTheme.margin)
                }
            }
        }
        .padding(.horizontal, deck == nil ? 16 : TriTheme.margin).padding(.top, 6)
    }

    private var menu: some View {
                Menu {
                    if let current, !finished { Button("Voir en grand", systemImage: "arrow.up.left.and.arrow.down.right") { viewing = current } }
                    if let current, !finished {
                        if let a = recentAlbum { Button("Ranger dans « \(a.localizedTitle ?? "Album") »", systemImage: "rectangle.stack.badge.plus") { file(current, in: a) } }
                        Button("Ranger dans un album…", systemImage: "rectangle.stack") { filing = current }
                        Button("Partager…", systemImage: "square.and.arrow.up") { sharing = current }
                        if deck != nil, Compressor.worthIt(current) { Button("Compresser, gagner ≈ \(Fmt.size(current.size - Compressor.estimate(current)))", systemImage: "arrow.down.right.and.arrow.up.left") { compressing = current } }
                        Button("Revoir plus tard", systemImage: "questionmark") { putOff() }
                    }
                    if !finished { Button("Choisir dans la grille", systemImage: "square.grid.3x3") { showGrid = true } }
                    Button("Ouvrir la corbeille", systemImage: "trash") { showBin = true }
                } label: { CircleIconLabel(symbol: "ellipsis") }
                    .accessibilityLabel("Plus d'options")
    }

    private func close() { lib.saveState(); dismiss() }

    private var progress: CGFloat { min(1, max(abs(offset.width), abs(offset.height)) / 220) }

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
                let zone = v.translation.width > 110 ? 1 : v.translation.width < -110 ? -1 : (abs(v.translation.width) < 70 && abs(v.translation.height) > 120 ? (v.translation.height < 0 ? 2 : 3) : 0)
                if zone != lastHapticZone { if zone != 0 { Feel.edge() }; lastHapticZone = zone }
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
                else if h > 120 && abs(w) < 90 { putOff() }
                else { withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { offset = .zero } }
                lastHapticZone = 0
            }
    }

    private static func age(_ d: Date) -> String {
        let c = Calendar.current, n = max(1, c.dateComponents([.year], from: c.startOfDay(for: d), to: Date()).year ?? 1)
        let same = c.dateComponents([.month, .day], from: d) == c.dateComponents([.month, .day], from: Date())
        return "il y a \(n) an\(n > 1 ? "s" : "")" + (same ? ", jour pour jour" : "")
    }

    private static func moved(_ v: DragGesture.Value) -> Bool { hypot(v.translation.width, v.translation.height) > 8 }

    // MARK: Boutons

    /// Tout ce qui se lit est sur la table, jamais sur la photo
    private func caption(_ it: MediaItem) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .lastTextBaseline) {
                BigSize(bytes: it.size, size: deck == nil ? 60 : 44)
                Spacer(minLength: 12)
                VStack(alignment: .trailing, spacing: 2) {
                    let left = min(index, sheetEnd - 1) - sheetStart + 1, size = sheetEnd - sheetStart
                    Text(queue.count == size ? "\(left) sur \(size)" : "\(left) sur \(size) · planche \(Fmt.count(sheetNumber))")
                    Text(it.isVideo ? "\(Fmt.date(it.date)) · \(Fmt.duration(it.duration))" : Fmt.date(it.date))
                    if deck == nil, lib.binCount > 0 {
                        Text("\(Fmt.size(lib.binBytes)) à jeter").foregroundStyle(.triDanger).contentTransition(.numericText())
                    }
                }
                .font(.edge).foregroundStyle(.triText2).lineLimit(1).minimumScaleFactor(0.7)
            }
            HStack(spacing: 8) {
                if showHint {
                    Text(index == 0 ? "Gauche : jeter. Droite : garder." : "Vers le haut : favori. Vers le bas : plus tard.").font(.subheadline.weight(.semibold))
                } else {
                    // Ligne toujours là : la photo ne bouge pas quand le texte change
                    let line = note ?? (it.id == found ? "Retrouvée : \(Self.age(it.date))" : lib.reason(for: it))
                    Text(line ?? " ").font(.subheadline.weight(.semibold)).lineLimit(2).accessibilityHidden(line == nil)
                }
                Spacer(minLength: 0)
                HStack(spacing: 0) {
                    CircleIcon(symbol: "arrow.uturn.backward", label: "Annuler le dernier choix") { undo() }.disabled(undoStack.isEmpty).opacity(undoStack.isEmpty ? 0.3 : 1)
                    if deck != nil { menu }
                }
                .padding(.trailing, -12)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)   // la photo reste visible en très grand texte
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, TriTheme.margin)
    }

    private var buttons: some View {
        VStack(spacing: 0) {
            if deck == nil, !showHint, let c = current, secondsLeft == nil, Compressor.worthIt(c) {
                Button { compressing = c } label: {
                    Text("Compresser et gagner ≈ \(Fmt.size(c.size - Compressor.estimate(c)))").underline()
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.triAccent).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .padding(.horizontal, TriTheme.margin).contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
            }
            HStack(spacing: 4) {
                PencilButton(kind: .cross, title: "Jeter", label: "Mettre dans la corbeille de Tri", color: TriTheme.deleteFill) { decide(.delete) }
                PencilButton(kind: .star, title: nil, label: "Garder en favori", color: TriTheme.star) { decide(.favorite) }.frame(width: 64)
                PencilButton(kind: .circle, title: "Garder", label: "Garder", color: TriTheme.keepFill) { decide(.keep) }
            }
            .padding(.horizontal, TriTheme.margin).padding(.top, 6).padding(.bottom, 12)
        }
    }

    // MARK: Actions

    private func decide(_ d: Decision, album: PHAssetCollection? = nil) {
        guard let it = current, !finished else { return }
        clockStarted = true
        Feel.choose(d)
        undoStack.append(UndoStep(index: index, item: it, previous: lib.decisions[it.id], wasLater: lib.isLater(it), album: album))
        if undoStack.count > 300 { undoStack.removeFirst() }
        lib.decide(it, d)
        if index == 0 { hintSeen += 1 }
        let target = switch d {
        case .keep: CGSize(width: 600, height: offset.height + 40)
        case .delete: CGSize(width: -600, height: offset.height + 40)
        case .favorite: CGSize(width: offset.width / 2, height: -1000)
        }
        fly(it, to: target)
        let said = d == .keep ? "Gardé" : d == .delete ? "Dans la corbeille" : "Favori"
        AccessibilityNotification.Announcement(current.map { "\(said). Suivant : \(Fmt.size($0.size)), \(lib.reason(for: $0) ?? Fmt.date($0.date))" } ?? said).post()
    }

    private func fly(_ it: MediaItem, to target: CGSize) {
        withAnimation(.timingCurve(0.25, 0.55, 0.45, 1, duration: 0.24)) {   // part franchement, sans élan mou
            flyers.append(Flyer(item: it, offset: target))
            index += 1
            offset = .zero
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))
            flyers.removeAll { $0.item.id == it.id }
        }
    }

    /// Ni oui ni non : la photo attend dans « À revoir »
    private func putOff() {
        guard let it = current, !finished else { return }
        clockStarted = true
        Feel.choose(nil)
        undoStack.append(UndoStep(index: index, item: it, previous: lib.decisions[it.id], wasLater: lib.isLater(it)))
        lib.setLater(it, true)
        note = "La précédente est dans « À revoir »"
        AccessibilityNotification.Announcement("Mise de côté").post()
        fly(it, to: CGSize(width: offset.width / 2, height: 1000))
    }

    /// Ranger, c'est garder : la photo entre dans l'album et le tri continue
    private func file(_ it: MediaItem, in album: PHAssetCollection) {
        Task {
            let already = Albums.contains(album, it.asset)
            guard already ? true : await Albums.add(it.asset, to: album) else { filingFailed = true; return }
            lastAlbum = album.localIdentifier; recentAlbum = album
            note = "La précédente est dans « \(album.localizedTitle ?? "Album") »"
            if current?.id == it.id { decide(.keep, album: already ? nil : album) }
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
        lib.setLater(step.item, step.wasLater)
        if let a = step.album { note = "Retirée de l'album"; Task { await Albums.remove(step.item.asset, from: a) } }
        flyers.removeAll { $0.item.id == step.item.id }
        index = step.index
        if index < sheetStart { sheetStart = max(0, sheetStart - Self.sheetSize) }
        offset = CGSize(width: 0, height: -700)
        withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { offset = .zero }
    }
}

/// Grand bouton : la marque au crayon gras et son nom
/// Un choix, une couleur : le bloc entier se touche
struct PencilButton: View {
    let kind: GreaseMark.Kind; let title: String?; let label: String; let color: Color; let action: () -> Void
    var body: some View {
        let ink = kind == .star ? Color(hex: 0x111316) : .white
        Button(action: action) {
            HStack(spacing: 10) {
                GreaseMark(kind: kind, width: 4, color: ink).frame(width: 26, height: 26)
                if let title { Text(title).font(.big(27)).foregroundStyle(ink) }
            }
            .frame(maxWidth: .infinity, minHeight: 58).background(color).contentShape(Rectangle())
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
            .background(FilmBase(shape: FilmShape(notched: mark.width < -110)))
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

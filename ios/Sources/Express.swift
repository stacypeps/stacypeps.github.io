import SwiftUI
import Photos

// MARK: - Nettoyer pour moi : Bazarde prépare le lot, la personne vérifie et valide

struct ExpressView: View {
    @Environment(Library.self) private var lib
    @Environment(\.dismiss) private var dismiss
    @State private var groups: [ExpressGroup] = []
    @State private var selection: [String: Set<String>] = [:]
    @State private var deleting = false
    @State private var freed: Int64?
    @State private var failed = false
    @State private var lighter: Lighter?

    /// Ce qu'on garde, en plus léger
    enum Lighter: String, Identifiable { case cut, compress, live; var id: String { rawValue } }

    private var selectedIds: Set<String> { selection.values.reduce(into: Set<String>()) { $0.formUnion($1) } }
    private var selectedBytes: Int64 { groups.reduce(0) { sum, g in let s = selection[g.id] ?? []; return sum + g.items.reduce(0) { $0 + (s.contains($1.id) ? $1.size : 0) } } }
    private var nothing: Bool { groups.isEmpty && lib.cuttable.isEmpty && lib.home.compressGain == 0 && lib.home.tiles[.live] == nil }
    /// Ce que Bazarde n'a pas encore regardé
    private var looking: String? {
        let parts = [lib.analysisProgress.map { "photos \(Int($0 * 100)) %" }, lib.videoProgress.map { "vidéos \(Int($0 * 100)) %" }, lib.shotProgress.map { "captures \(Int($0 * 100)) %" }].compactMap { $0 }
        return parts.isEmpty ? nil : "Bazarde regarde encore : " + parts.joined(separator: ", ")
    }

    var body: some View {
        NavigationStack {
            Group {
                if let freed {
                    SuccessView(bytes: freed) { dismiss() }
                } else if nothing {
                    TriEmpty(title: looking == nil ? "Rien à nettoyer" : "Encore un instant", text: looking.map { $0 + "." } ?? "Pas de doublons, de ratés ni de vieilles captures. Ta galerie est propre !")
                } else {
                    content
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).background(TableBackground())
            .navigationTitle("Nettoyer pour moi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { TriClose { dismiss() } }
            .alert("Suppression annulée", isPresented: $failed) { Button("OK") {} } message: {
                Text("Rien n'a été supprimé.")
            }
        }
        .onAppear(perform: refresh)
        .onChange(of: looking) { refresh() }
        .fullScreenCover(item: $lighter, onDismiss: refresh) { l in
            switch l {
            case .cut: CutsView()
            case .compress: CompressAllView(preselected: Set(lib.compressible.map(\.id)))
            case .live: LiveView()
            }
        }
    }

    /// L'analyse avance pendant qu'on regarde : le lot grandit, mais ce qui a été décoché le reste
    private func refresh() {
        let known = Set(groups.flatMap(\.items).map(\.id)), chosen = selectedIds
        groups = lib.expressGroups()
        selection = Dictionary(uniqueKeysWithValues: groups.map { g in
            (g.id, Set(g.items.map(\.id).filter { chosen.contains($0) || g.preselected && !known.contains($0) }))
        })
    }

    private var content: some View {
        let sure = groups.filter(\.preselected), doubt = groups.filter { !$0.preselected }, picked = selectedIds
        return ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if !groups.isEmpty {
                        VStack(alignment: .leading, spacing: 0) {
                            BigSize(bytes: picked.isEmpty ? groups.reduce(0) { $0 + $1.bytes } : selectedBytes, size: 128).animation(.snappy, value: selectedBytes)
                            Text(picked.isEmpty ? "à examiner. Ouvre un groupe pour choisir." : "dans ton lot, \(Fmt.items(picked.count))").font(.subheadline).foregroundStyle(.triText2)
                            if let looking { Text(looking).font(.edge).foregroundStyle(.triText2).padding(.top, 6) }
                        }
                        .padding(.top, 18)
                    }
                    if !sure.isEmpty {
                        TriSectionHeader(title: "Sûr", subtitle: "Déjà dans ton lot.")
                        ForEach(sure) { ExpressRow(group: $0, selection: binding(for: $0.id)) }
                    }
                    if !doubt.isEmpty {
                        TriSectionHeader(title: "À vérifier", subtitle: "Ouvre un groupe : ce qui semble inutile est barré, libère ce que tu gardes.")
                        ForEach(doubt) { ExpressRow(group: $0, selection: binding(for: $0.id)) }
                    }
                    keepLighter
                    SafetyNet(items: groups.flatMap(\.items).filter { picked.contains($0.id) }) { it in
                        for g in groups { selection[g.id]?.remove(it.id) }
                    }
                    Text((lib.unseenVideos > 0 ? "\(Fmt.items(lib.unseenVideos, "vidéo est restée", "vidéos sont restées")) sur iCloud : Bazarde ne les télécharge pas pour les regarder. " : "") + "Tes favoris ne sont jamais proposés.")
                        .font(.footnote).foregroundStyle(.triText2)
                    Color.clear.frame(height: 130)
                }
                .padding(.horizontal, TriTheme.margin)
            }
            if !groups.isEmpty {
                BottomAction(title: picked.isEmpty ? "Ton lot est vide" : "Supprimer \(Fmt.items(picked.count))", subtitle: "iOS te demandera de confirmer. Récupérable 30 jours dans « Supprimés récemment ».",
                             busy: deleting, disabled: picked.isEmpty) { Task { await run() } }
            }
        }
    }

    @ViewBuilder private var keepLighter: some View {
        let cuts = lib.cuttable, live = lib.home.tiles[.live], videos = lib.compressible
        if !cuts.isEmpty || live != nil || !videos.isEmpty {
            TriSectionHeader(title: "À garder, en plus léger", subtitle: "Aucun souvenir perdu.")
            if !videos.isEmpty {
                StripRow(title: "Compresser des vidéos", detail: "\(Fmt.items(videos.count, "vidéo", "vidéos")), gain estimé", count: videos.count, bytes: lib.home.compressGain, covers: Array(videos.prefix(1))) { lighter = .compress }
            }
            if !cuts.isEmpty {
                StripRow(title: "Couper les bouts ratés", detail: "\(Fmt.items(cuts.count, "vidéo", "vidéos")), début ou fin", count: cuts.count,
                         bytes: cuts.reduce(0) { sum, v in sum + (lib.cut(for: v).map { Library.saved(v, $0) } ?? 0) }, covers: Array(cuts.prefix(1))) { lighter = .cut }
            }
            if let live {
                StripRow(title: "Live Photos", detail: "Garder l'image, enlever le petit film", count: live.count, bytes: live.bytes, covers: live.covers) { lighter = .live }
            }
        }
    }

    private func binding(for id: String) -> Binding<Set<String>> {
        Binding(get: { selection[id] ?? [] }, set: { selection[id] = $0 })
    }

    private func run() async {
        deleting = true
        let r = await lib.delete(selectedIds)
        deleting = false
        if r.ok {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            withAnimation(.spring) { freed = r.bytes }
        } else {
            failed = true
        }
    }
}

struct ExpressRow: View {
    let group: ExpressGroup
    @Binding var selection: Set<String>
    var body: some View {
        let some = !selection.isEmpty
        VStack(spacing: 0) {
            NavigationLink { ReviewScreen(group: group, selection: $selection) } label: {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(group.title).font(.headline)
                        Spacer()
                        Text(Fmt.size(group.bytes)).font(.edge).foregroundStyle(.triText2)
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                    }
                    Color.clear.frame(height: 80)
                        .overlay(alignment: .leading) { FilmStrip(items: Array(group.items.prefix(8)), height: 80, crossed: selection) }
                    Text(group.subtitle).font(.footnote).foregroundStyle(.triText2)
                }
                .foregroundStyle(TriTheme.text)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            HStack {
                Text(some ? "\(Fmt.count(selection.count)) sur \(Fmt.count(group.items.count)) dans ton lot" : Fmt.items(group.items.count))
                    .font(.footnote.weight(.semibold)).foregroundStyle(some ? Color.triDanger : TriTheme.text2)
                Spacer()
                if some {
                    Button("Retirer du lot") {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.snappy) { selection = [] }
                    }
                    .font(.footnote.weight(.semibold)).frame(minHeight: 44)
                }
            }
            .frame(minHeight: 44)
        }
    }
}

/// La planche d'un groupe : tout est barré d'avance, mais rien ne rejoint le lot sans le bouton du bas
struct ReviewScreen: View {
    let group: ExpressGroup
    @Binding var selection: Set<String>
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Set<String>
    init(group: ExpressGroup, selection: Binding<Set<String>>) {
        self.group = group; _selection = selection
        _draft = State(initialValue: selection.wrappedValue.isEmpty ? group.suggested : selection.wrappedValue)
    }
    var body: some View {
        PickGridScreen(title: group.title, items: group.items, selection: $draft, hint: "\(group.careful ? "Touche ce que tu veux jeter." : "Touche ce que tu veux garder.") Appui long pour voir en grand. Rien n'est supprimé ici.",
                       commitTitle: "Mettre dans le lot") { selection = draft; dismiss() }
    }
}

/// Un conseil du bilan : la planche, puis un seul bouton. iOS demande toujours de confirmer.
struct GroupView: View {
    let group: ExpressGroup
    @Environment(Library.self) private var lib
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Set<String>
    @State private var freed: Int64?
    @State private var failed = false
    @State private var busy = false
    init(group: ExpressGroup) { self.group = group; _draft = State(initialValue: group.suggested) }
    var body: some View {
        NavigationStack {
            Group {
                if let freed { SuccessView(bytes: freed) { dismiss() } } else {
                    PickGridScreen(title: group.title, items: group.items, selection: $draft,
                                   hint: "\(group.subtitle). \(group.careful ? "Touche ce que tu veux jeter." : "Touche ce que tu veux garder.") Appui long pour voir en grand.",
                                   commitTitle: "Supprimer") {
                        guard !busy else { return }
                        busy = true
                        Task {
                            let r = await lib.delete(draft)
                            busy = false
                            if r.ok { UINotificationFeedbackGenerator().notificationOccurred(.success); withAnimation(.snappy) { freed = r.bytes } } else { failed = true }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).background(TableBackground())
            .toolbar { TriClose { dismiss() } }
            .alert("Suppression annulée", isPresented: $failed) { Button("OK") {} } message: { Text("Rien n'a été supprimé.") }
        }
    }
}

/// Vidéos dont le début ou la fin est raté
struct CutsView: View {
    @Environment(Library.self) private var lib
    @Environment(\.dismiss) private var dismiss
    @State private var item: MediaItem?
    var body: some View {
        let list = lib.cuttable
        NavigationStack {
            Group {
                if list.isEmpty { TriEmpty(title: "Rien à couper", text: "Les originaux des vidéos coupées attendent dans la corbeille de Bazarde.") } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 18) {
                            Text("Ces vidéos commencent ou finissent dans le noir, dans le flou ou derrière un doigt. Ouvre-les pour vérifier le passage gardé.").font(.subheadline).foregroundStyle(.triText2)
                            ForEach(list) { v in
                                if let r = lib.cut(for: v) {
                                    StripRow(title: Fmt.date(v.date), detail: "\(Fmt.duration(v.duration)), gardé \(Fmt.duration((r.upperBound - r.lowerBound) * v.duration))", count: 1, bytes: Library.saved(v, r), covers: [v]) { item = v }
                                }
                            }
                        }
                        .padding(TriTheme.margin)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).background(TableBackground())
            .navigationTitle("Couper les bouts ratés").navigationBarTitleDisplayMode(.inline)
            .toolbar { TriClose { dismiss() } }
        }
        .sheet(item: $item) { CompressSheet(item: $0, suggestCut: true) }
    }
}

// MARK: - Filet de sécurité avant suppression

struct SafetyNet: View {
    @Environment(Library.self) private var lib
    let items: [MediaItem]
    let keep: (MediaItem) -> Void
    var body: some View {
        let list = items.compactMap { it in lib.caution(for: it).map { (it: it, why: $0) } }
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(list.count == 1 ? "1 élément à revérifier" : "\(Fmt.count(list.count)) éléments à revérifier").font(.headline)
                Text("\(list.count == 1 ? "Il est compté" : "Ils sont comptés") dans les \(Fmt.items(items.count)) à supprimer. Touche pour garder.").font(.footnote).foregroundStyle(.triText2)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 10) {
                        ForEach(list, id: \.it.id) { e in
                            Button { withAnimation(.snappy) { keep(e.it) } } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    AssetImage(asset: e.it.asset, target: CGSize(width: 96, height: 96)).frame(width: 96, height: 96)
                                    Text(e.why).font(.caption2).foregroundStyle(.triText2).lineLimit(1)
                                }
                                .frame(width: 96)
                            }
                            .buttonStyle(PressStyle())
                            .accessibilityLabel("\(e.why), \(Fmt.date(e.it.date)). Garder")
                        }
                    }
                }
                .frame(height: 122)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .triBlock()
        }
    }
}

// MARK: - Grille de sélection (réutilisée partout)

struct PickGridScreen: View {
    let title: String
    let items: [MediaItem]
    @Binding var selection: Set<String>
    /// Ce que veut dire cocher : une croix pour jeter, un cercle pour garder
    var kind = ChoiceMark.Kind.delete
    /// Ce que cocher fait gagner
    var weight: (MediaItem) -> Int64 = \.size
    var hint = "Touche une photo, ou barre toute une rangée d'un trait. Appui long pour voir en grand."
    var commitTitle: String? = nil
    var onCommit: (() -> Void)? = nil

    // Le trait groupé : un glissement horizontal barre (ou libère) toutes les vues traversées
    @GestureState private var stroke: [CGPoint] = []
    @State private var strokeStart: CGPoint?
    @State private var strokeEnd = CGPoint.zero
    @State private var adding = true
    @State private var side: CGFloat = 0
    private static let gap: CGFloat = 3
    /// Peu d'éléments : de grandes vues plutôt qu'un écran vide
    private var columns: Int { items.count == 1 ? 1 : items.count <= 6 ? 2 : 3 }
    private func measure(_ w: CGFloat) { side = (w - Self.gap * CGFloat(columns - 1)) / CGFloat(columns) }

    /// Vues touchées entre deux points du trait, même si le doigt va vite
    static func crossed(from a: CGPoint, to b: CGPoint, side: CGFloat, count: Int, columns: Int) -> [Int] {
        guard side > 0 else { return [] }
        let step = side + gap, n = max(1, Int(hypot(b.x - a.x, b.y - a.y) / (side / 3)))
        var out: [Int] = []
        for i in 0...n {
            let t = CGFloat(i) / CGFloat(n), x = a.x + (b.x - a.x) * t, y = a.y + (b.y - a.y) * t
            guard x >= 0, y >= 0 else { continue }
            let c = Int(x / step), k = Int(y / step) * columns + c
            if c < columns, k < count, out.last != k { out.append(k) }
        }
        return out
    }
    private var pencil: some Gesture {
        DragGesture(minimumDistance: 16)
            .updating($stroke) { v, pts, _ in
                guard horizontal(v) || !pts.isEmpty else { return }
                if pts.isEmpty { pts.append(v.startLocation) }
                pts.append(v.location)
            }
            .onChanged { v in
                if strokeStart != v.startLocation {
                    guard horizontal(v), let first = Self.crossed(from: v.startLocation, to: v.startLocation, side: side, count: items.count, columns: columns).first else { return }
                    strokeStart = v.startLocation; strokeEnd = v.startLocation
                    adding = !selection.contains(items[first].id)
                }
                for k in Self.crossed(from: strokeEnd, to: v.location, side: side, count: items.count, columns: columns) where selection.contains(items[k].id) != adding {
                    UISelectionFeedbackGenerator().selectionChanged()
                    if adding { selection.insert(items[k].id) } else { selection.remove(items[k].id) }
                }
                strokeEnd = v.location
            }
    }
    private func horizontal(_ v: DragGesture.Value) -> Bool { abs(v.translation.width) > abs(v.translation.height) * 1.2 }

    private var bytes: Int64 { items.filter { selection.contains($0.id) }.reduce(0) { $0 + weight($1) } }
    private var ink: Color { kind == .delete ? TriTheme.danger : TriTheme.accent }

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    VStack(alignment: .leading, spacing: 0) {
                        BigSize(bytes: selection.isEmpty ? items.reduce(0) { $0 + weight($1) } : bytes, size: 96).animation(.snappy, value: bytes)
                        Text(selection.isEmpty ? "en tout, \(Fmt.items(items.count))" : "choisis, \(Fmt.items(selection.count))").font(.subheadline.weight(.semibold))
                        Text(hint).font(.footnote).foregroundStyle(.triText2).padding(.top, 8).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, TriTheme.margin).padding(.bottom, 6)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: columns), spacing: 3) {
                        ForEach(items) { it in
                            PickTile(item: it, target: 390 / CGFloat(columns), selected: selection.contains(it.id), kind: kind, weight: weight(it)) {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                if selection.contains(it.id) { selection.remove(it.id) } else { selection.insert(it.id) }
                            }
                        }
                    }
                    .background { GeometryReader { g in Color.clear.onAppear { measure(g.size.width) }.onChange(of: g.size.width) { _, w in measure(w) } } }
                    .overlay {
                        Path { p in if stroke.count > 1 { p.addLines(stroke) } }
                            .stroke(adding ? ink : TriTheme.text2, style: StrokeStyle(lineWidth: 11, lineCap: .round, lineJoin: .round))
                            .allowsHitTesting(false)
                    }
                    .simultaneousGesture(pencil)
                    Color.clear.frame(height: onCommit == nil ? 20 : 120)
                }
            }
            .scrollDisabled(!stroke.isEmpty)
            if let onCommit {
                BottomAction(title: selection.isEmpty ? (commitTitle ?? "Valider") : "\(commitTitle ?? "Valider") · \(Fmt.size(bytes))",
                             subtitle: nil, busy: false, disabled: selection.isEmpty, color: ink, action: onCommit)
            }
        }
        .background(TableBackground())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            TriBarText(title: selection.count == items.count ? "Aucun" : "Tout") {
                withAnimation(.snappy) { selection = selection.count == items.count ? [] : Set(items.map(\.id)) }
            }
        }
    }
}

struct PickTile: View {
    let item: MediaItem
    var target: CGFloat = 130
    let selected: Bool
    var kind = ChoiceMark.Kind.delete
    let weight: Int64
    let toggle: () -> Void
    var body: some View {
        Button(action: toggle) {
            Color.clear.aspectRatio(1, contentMode: .fit)
                .overlay(AssetImage(asset: item.asset, target: CGSize(width: target, height: target)))
                .clipped().contentShape(Rectangle())   // une image large ne prend pas les touches de sa voisine
                .overlay(alignment: .bottomLeading) {
                    EdgePrint(item.isVideo ? "\(Fmt.size(weight)) · \(Fmt.duration(item.duration))" : Fmt.size(weight)).padding(4)
                }
                .overlay { if selected && kind == .delete { Color.black.opacity(0.35) } }
                .overlay(alignment: .bottomTrailing) { ChoiceMark(kind: kind, amount: selected ? 1 : 0).padding(5).animation(.easeOut(duration: 0.25), value: selected) }
                .accessibilityElement()
                .accessibilityLabel("\(item.isVideo ? "Vidéo" : "Photo") du \(Fmt.date(item.date)), \(Fmt.size(item.size))")
                .accessibilityAddTraits(selected ? .isSelected : [])
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(kind == .delete ? (selected ? "Garder" : "Supprimer") : (selected ? "Laisser telle quelle" : "Choisir"), systemImage: kind == .delete && !selected ? "trash" : "checkmark", action: toggle)
        } preview: {
            Group {
                if item.motion > 0 { LivePlayer(asset: item.asset) }
                else { AssetImage(asset: item.asset, target: CGSize(width: 360, height: 480), fill: false) }
            }
            .frame(width: 360, height: 480)
        }
    }
}

// MARK: - Éléments communs

struct BottomAction: View {
    let title: String
    let subtitle: String?
    let busy: Bool
    let disabled: Bool
    var color = TriTheme.danger
    let action: () -> Void
    var body: some View {
        VStack(spacing: 8) {
            TriPrimaryButton(title: title, color: color, busy: busy, action: action)
                .disabled(disabled || busy)
            if let subtitle {
                Text(subtitle).font(.footnote).foregroundStyle(.triText2).multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, TriTheme.margin).padding(.vertical, 12)
        .background(TriTheme.background.ignoresSafeArea()).overlay(alignment: .top) { Rule() }
    }
}

/// Après une suppression confirmée par iOS
struct SuccessView: View {
    let bytes: Int64
    var phone: Int64? = nil
    var doneTitle = "Terminé"
    let done: () -> Void
    var body: some View {
        TriEndScreen(bytes: bytes, title: "de moins dans ta galerie",
                     message: (phone.map { "Environ \(Fmt.size($0)) sur cet iPhone, le reste sur iCloud. " } ?? "") + "Ces éléments restent 30 jours dans « Supprimés récemment ». Pour récupérer la place tout de suite, vide cet album dans Photos.") {
            TriPrimaryButton(title: doneTitle, action: done)
        }
    }
}

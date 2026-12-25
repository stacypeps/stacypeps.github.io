import SwiftUI
import Photos

// MARK: - Nettoyage express : tout ce qui est sûr, en un seul bouton

struct ExpressView: View {
    @Environment(Library.self) private var lib
    @Environment(\.dismiss) private var dismiss
    @State private var groups: [ExpressGroup] = []
    @State private var selection: [String: Set<String>] = [:]
    @State private var deleting = false
    @State private var freed: Int64?
    @State private var failed = false

    private var selectedIds: Set<String> { selection.values.reduce(into: Set<String>()) { $0.formUnion($1) } }
    private var selectedBytes: Int64 {
        let ids = selectedIds   // ensemble unique : un élément présent dans 2 groupes compte une fois
        return lib.items.filter { ids.contains($0.id) }.reduce(0) { $0 + $1.size }
    }

    var body: some View {
        NavigationStack {
            Group {
                if let freed {
                    SuccessView(bytes: freed) { dismiss() }
                } else if groups.isEmpty {
                    TriEmpty(title: "Rien à nettoyer", text: "Pas de doublons, de rafales ni de vieilles captures. Ta galerie est propre !")
                } else {
                    content
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).background(TableBackground())
            .navigationTitle("Nettoyage rapide")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { TriClose { dismiss() } }
            .alert("Suppression annulée", isPresented: $failed) { Button("OK") {} } message: {
                Text("Rien n'a été supprimé.")
            }
        }
        .onAppear {
            guard groups.isEmpty else { return }
            groups = lib.expressGroups()
            for g in groups { selection[g.id] = g.preselected ? Set(g.items.map(\.id)) : [] }
        }
    }

    private var content: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 0) {
                        BigSize(bytes: selectedIds.isEmpty ? groups.flatMap(\.items).reduce(0) { $0 + $1.size } : selectedBytes, size: 128).animation(.snappy, value: selectedBytes)
                        Text(selectedIds.isEmpty ? "à examiner. Coche ce que tu veux supprimer." : "à libérer, \(Fmt.items(selectedIds.count))").font(.subheadline).foregroundStyle(.triText2)
                    }
                    .padding(.vertical, 18)
                    ForEach(groups) { g in
                        ExpressRow(group: g, selection: binding(for: g.id))
                    }
                    SafetyNet(items: groups.flatMap(\.items).filter { selectedIds.contains($0.id) }) { it in
                        for g in groups { selection[g.id]?.remove(it.id) }
                    }
                    Text("Seuls les doublons prouvés identiques sont cochés d'office. Touche un groupe pour voir chaque photo. Tes favoris ne sont jamais proposés.")
                        .font(.footnote).foregroundStyle(.triText2)
                    Color.clear.frame(height: 130)
                }
                .padding(.horizontal, TriTheme.margin)
            }
            BottomAction(title: selectedIds.isEmpty ? "Rien de coché" : "Supprimer \(Fmt.items(selectedIds.count))", subtitle: "iOS te demandera de confirmer. Récupérable 30 jours dans « Supprimés récemment ».",
                         busy: deleting, disabled: selectedIds.isEmpty) { Task { await run() } }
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
        let all = selection.count == group.items.count
        let some = !selection.isEmpty
        VStack(spacing: 0) {
            NavigationLink {
                PickGridScreen(title: group.title, items: group.items, selection: $selection)
            } label: {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(group.title).font(.headline)
                        Spacer()
                        Text(Fmt.size(group.bytes)).font(.edge).foregroundStyle(.triText2)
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
                Text(some ? "\(Fmt.count(selection.count)) sur \(Fmt.count(group.items.count)) à supprimer" : "Rien de coché")
                    .font(.footnote.weight(.semibold)).foregroundStyle(some ? Color.triDanger : TriTheme.text2)
                Spacer()
                Button(all ? "Tout décocher" : "Tout cocher") {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.snappy) { selection = all ? [] : Set(group.items.map(\.id)) }
                }
                .font(.footnote.weight(.semibold)).frame(minHeight: 44)
            }
        }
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

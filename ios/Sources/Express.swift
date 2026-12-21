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
                    ContentUnavailableView("Rien à nettoyer", systemImage: "sparkles",
                                           description: Text("Pas de doublons, de rafales ni de vieilles captures. Ta galerie est propre !"))
                } else {
                    content
                }
            }
            .navigationTitle("Examiner le nettoyage")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Fermer") { dismiss() } } }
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
                VStack(spacing: 12) {
                    VStack(spacing: 6) {
                        Text(Fmt.size(selectedBytes)).font(.system(size: 46, weight: .heavy, design: .rounded))
                            .foregroundStyle(LinearGradient(colors: [.triAccent, .triMint], startPoint: .leading, endPoint: .trailing))
                            .contentTransition(.numericText()).animation(.snappy, value: selectedBytes)
                        Text("à libérer · \(Fmt.count(selectedIds.count)) éléments").font(.subheadline).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 18)
                    ForEach(groups) { g in
                        ExpressRow(group: g, selection: binding(for: g.id))
                    }
                    Text("Seuls les doublons vérifiés et les rafales non choisies sont cochés d'office. Touche une ligne pour voir chaque photo. Tes favoris ⭐ ne sont jamais proposés.")
                        .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal, 20).padding(.top, 4)
                    Color.clear.frame(height: 130)
                }
                .padding(.horizontal, 16)
            }
            BottomAction(title: "Supprimer \(Fmt.size(selectedBytes))", subtitle: "iOS te demandera de confirmer. Récupérable 30 jours dans « Supprimés récemment ».",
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
        HStack(spacing: 12) {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(.snappy) { selection = all ? [] : Set(group.items.map(\.id)) }
            } label: {
                Image(systemName: all ? "checkmark.circle.fill" : some ? "minus.circle.fill" : "circle")
                    .font(.system(size: 26)).foregroundStyle(some ? Color.triAccent : Color.secondary)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            NavigationLink {
                PickGridScreen(title: group.title, items: group.items, selection: $selection)
            } label: {
                HStack(spacing: 12) {
                    ThumbStack(items: Array(group.items.prefix(3)))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(group.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                        Text(group.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        Text(some && !all ? "\(Fmt.count(selection.count)) sur \(Fmt.count(group.items.count))" : "\(Fmt.count(group.items.count)) éléments")
                            .font(.caption2).foregroundStyle(.tertiary)
                    }
                    Spacer(minLength: 4)
                    Text(Fmt.size(group.bytes)).font(.subheadline.bold()).foregroundStyle(some ? .primary : .secondary)
                    Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
                }
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20).fill(Color.triSurface))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(some ? group.tint.opacity(0.35) : .white.opacity(0.06)))
    }
}

struct ThumbStack: View {
    let items: [MediaItem]
    var body: some View {
        ZStack {
            ForEach(Array(items.enumerated().reversed()), id: \.element.id) { i, it in
                AssetImage(asset: it.asset, target: CGSize(width: 50, height: 50))
                    .frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 9))
                    .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.black, lineWidth: 1.5))
                    .rotationEffect(.degrees(Double(i) * 7)).offset(x: CGFloat(i) * 5)
            }
        }
        .frame(width: 58, height: 50)
    }
}

// MARK: - Grille de sélection (réutilisée partout)

struct PickGridScreen: View {
    let title: String
    let items: [MediaItem]
    @Binding var selection: Set<String>
    var commitTitle: String? = nil
    var onCommit: (() -> Void)? = nil

    private var bytes: Int64 { items.filter { selection.contains($0.id) }.reduce(0) { $0 + $1.size } }

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Touche pour cocher. Appui long pour voir en grand.").font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 16).padding(.top, 6)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 3), spacing: 3) {
                        ForEach(items) { it in
                            PickTile(item: it, selected: selection.contains(it.id)) {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                if selection.contains(it.id) { selection.remove(it.id) } else { selection.insert(it.id) }
                            }
                        }
                    }
                    Color.clear.frame(height: onCommit == nil ? 20 : 120)
                }
            }
            if let onCommit {
                BottomAction(title: selection.isEmpty ? (commitTitle ?? "Valider") : "\(commitTitle ?? "Valider") · \(Fmt.size(bytes))",
                             subtitle: nil, busy: false, disabled: selection.isEmpty, action: onCommit)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(selection.count == items.count ? "Aucun" : "Tout") {
                    withAnimation(.snappy) { selection = selection.count == items.count ? [] : Set(items.map(\.id)) }
                }
            }
        }
    }
}

struct PickTile: View {
    let item: MediaItem
    let selected: Bool
    let toggle: () -> Void
    var body: some View {
        Button(action: toggle) {
            Color.clear.aspectRatio(1, contentMode: .fit)
                .overlay(AssetImage(asset: item.asset, target: CGSize(width: 130, height: 130)))
                .clipped()
                .overlay(selected ? Color.red.opacity(0.22) : Color.clear)
                .overlay(alignment: .bottomLeading) {
                    HStack {
                        Text(Fmt.size(item.size)).font(.caption2.bold())
                        Spacer()
                        if item.isVideo { Text(Fmt.duration(item.duration)).font(.caption2) }
                    }
                    .padding(6).background(LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .top, endPoint: .bottom))
                }
                .overlay(alignment: .topTrailing) {
                    Image(systemName: selected ? "xmark.circle.fill" : "circle")
                        .font(.title3).symbolRenderingMode(.palette)
                        .foregroundStyle(.white, selected ? Color.red : Color.black.opacity(0.3))
                        .padding(5)
                }
                .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(selected ? Color.red : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(selected ? "Garder" : "Supprimer", systemImage: selected ? "checkmark" : "trash", action: toggle)
        } preview: {
            AssetImage(asset: item.asset, target: CGSize(width: 360, height: 480), fill: false)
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
    let action: () -> Void
    var body: some View {
        VStack(spacing: 8) {
            Button(action: action) {
                HStack(spacing: 10) {
                    if busy { ProgressView().tint(.white) } else { Image(systemName: "trash.fill") }
                    Text(title).font(.headline).contentTransition(.numericText())
                }
                .frame(maxWidth: .infinity).padding(.vertical, 18)
                .background(disabled ? Color(white: 0.2) : Color.red, in: RoundedRectangle(cornerRadius: 18))
                .foregroundStyle(.white)
            }
            .disabled(disabled || busy)
            if let subtitle {
                Text(subtitle).font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(.ultraThinMaterial)
    }
}

struct SuccessView: View {
    let bytes: Int64
    let done: () -> Void
    @State private var pop = false
    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            ZStack {
                Circle().fill(.triAccent.opacity(0.15)).frame(width: 170, height: 170).scaleEffect(pop ? 1 : 0.4)
                Image(systemName: "sparkles").font(.system(size: 70, weight: .bold)).foregroundStyle(.triAccent)
                    .symbolEffect(.bounce, value: pop)
            }
            Text(Fmt.size(bytes)).font(.system(size: 50, weight: .heavy, design: .rounded)).foregroundStyle(.triAccent)
            Text("supprimés de ta galerie").font(.title2.bold())
            Text("Ils sont dans « Supprimés récemment » pendant 30 jours. Pour récupérer la place tout de suite : Photos › Albums › Supprimés récemment › Tout supprimer.")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal, 30)
            Spacer()
            Button(action: done) {
                Text("Terminé").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 18)
                    .background(.white, in: RoundedRectangle(cornerRadius: 18)).foregroundStyle(.black)
            }
            .padding(.horizontal, 24).padding(.bottom, 20)
        }
        .onAppear { withAnimation(.spring(duration: 0.6)) { pop = true } }
    }
}

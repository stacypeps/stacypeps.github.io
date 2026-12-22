import SwiftUI
import Photos

// MARK: - Comparer les photos similaires / rafales et garder la meilleure

struct CompareView: View {
    let category: Category
    @Environment(Library.self) private var lib
    @Environment(\.dismiss) private var dismiss
    @State private var groups: [[MediaItem]] = []
    @State private var index = 0
    @State private var keep: Set<String> = []
    @State private var focus: MediaItem?
    @State private var binned = 0

    private var group: [MediaItem] { index < groups.count ? groups[index] : [] }

    var body: some View {
        NavigationStack {
            Group {
                if groups.isEmpty {
                    ContentUnavailableView("Rien à comparer", systemImage: "square.on.square",
                                           description: Text("Aucun groupe pour l'instant."))
                } else if index >= groups.count {
                    TriEndScreen(title: "Tous les groupes sont triés",
                                 message: binned == 0 ? "Tu as tout gardé." : "\(Fmt.items(binned, "photo mise", "photos mises")) dans la corbeille de Tri. Rien n'est supprimé tant que tu ne l'as pas vidée.") {
                        TriPrimaryButton(title: "Terminé") { lib.saveState(); dismiss() }
                    }
                } else {
                    content
                }
            }
            .background(TableBackground())
            .navigationTitle(category.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Fermer") { lib.saveState(); dismiss() } } }
        }
        .onAppear {
            guard groups.isEmpty else { return }
            groups = lib.compareGroups(for: category)
            prepare()
        }
    }

    private var content: some View {
        VStack(spacing: 12) {
            Text("Groupe \(index + 1) sur \(groups.count) · \(Fmt.items(group.count, "photo", "photos"))").font(.footnote).foregroundStyle(.triText2)
            if let f = focus ?? group.first {
                // La marque reste dans un coin : la photo doit se comparer sans rien devant
                CardView(item: f, live: false, stamp: keep.contains(f.id) ? .circle : .cross)
                    .padding(.horizontal, 14)
                    .contentShape(Rectangle())
                    .onTapGesture { toggle(f) }
                    .id(f.id)
                Text("\(Fmt.dateTime(f.date)) · \(f.resolution) · \(Fmt.size(f.size))").font(.caption).foregroundStyle(.triText2)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(group) { it in thumb(it) }
                }
                .padding(.horizontal, TriTheme.margin)
            }
            .frame(height: 96)
            Text(category == .scenes ? "Elles se ressemblent, à toi de voir. Touche la grande photo pour la barrer."
                 : "Touche une miniature pour la voir, touche la grande photo pour la garder ou non. « Conseil » : la plus nette selon Tri.")
                .font(.caption).foregroundStyle(.triText2).multilineTextAlignment(.center).padding(.horizontal, TriTheme.margin)
            HStack(spacing: 10) {
                TriSecondaryButton(title: "Tout garder") { commit(keepAll: true) }
                TriPrimaryButton(title: toBin == 0 ? "Suivant" : "Jeter \(toBin)") { commit(keepAll: false) }
            }
            .padding(.horizontal, TriTheme.margin).padding(.bottom, 8)
        }
        .padding(.top, 8)
    }

    private var toBin: Int { group.filter { !keep.contains($0.id) && !$0.isProtected }.count }
    private var best: String? {
        group.max { (lib.qualityScore($0) ?? -1) < (lib.qualityScore($1) ?? -1) }.flatMap { lib.qualityScore($0) == nil ? nil : $0.id }
    }

    private func thumb(_ it: MediaItem) -> some View {
        let kept = keep.contains(it.id)
        return Button { withAnimation(.snappy) { focus = it } } label: {
            AssetImage(asset: it.asset, target: CGSize(width: 90, height: 90))
                .frame(width: 80, height: 80)
                .overlay { GreaseMark(kind: kept ? .circle : .cross, width: 5).padding(10) }
                .padding(4)
                .background(focus?.id == it.id ? TriTheme.film : .clear)
                .overlay(alignment: .topLeading) {
                    if category == .scenes { EdgePrint(it.date.formatted(.dateTime.month(.twoDigits).year(.twoDigits))).padding(6) }
                    else if it.id == best { EdgePrint("Conseil").padding(6) }
                    else if it.isProtected { Image(systemName: "heart.fill").font(.caption).foregroundStyle(.white).padding(5) }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Photo du \(Fmt.dateTime(it.date)), \(kept ? "gardée" : "dans la corbeille")")
    }

    private func toggle(_ it: MediaItem) {
        guard !it.isProtected else { return }   // un favori reste toujours gardé
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(.snappy) {
            if keep.contains(it.id) {
                // On garde toujours au moins une photo du groupe
                if keep.count > 1 { keep.remove(it.id) }
            } else { keep.insert(it.id) }
        }
    }

    /// Par défaut : on garde la meilleure suggestion, les favoris et les photos choisies de la rafale
    private func prepare() {
        guard index < groups.count else { return }
        var k = Set(group.filter { $0.isProtected || lib.decisions[$0.id] == .keep || lib.decisions[$0.id] == .favorite }.map(\.id))
        if category == .bursts {
            k.formUnion(group.filter { !lib.burstExtras.contains($0.id) }.map(\.id))
        }
        if category == .scenes { k = Set(group.map(\.id)) }   // des jours différents : tout est gardé, tu barres ce que tu veux
        if k.isEmpty { k.insert(best ?? group[0].id) }
        keep = k
        focus = group.first
    }

    private func commit(keepAll: Bool) {
        var bin = Set<String>()
        for it in group where lib.decisions[it.id] == nil {
            if keepAll || keep.contains(it.id) || it.isProtected { lib.decide(it, .keep) } else { bin.insert(it.id) }
        }
        if !bin.isEmpty { lib.moveToBin(bin); binned += bin.count }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        withAnimation(.snappy) { index += 1 }
        prepare()
    }
}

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
    /// Visages du groupe affiché
    @State private var faces: [String: FaceNote] = [:]
    @State private var touched = false

    private var group: [MediaItem] { index < groups.count ? groups[index] : [] }

    var body: some View {
        NavigationStack {
            Group {
                if groups.isEmpty {
                    if let p = lib.analysisProgress {
                        TriEmpty(title: "Recherche en cours", text: "\(Int(p * 100)) % de tes photos comparées. Continue à trier, les groupes arriveront ici.")
                    } else {
                        TriEmpty(title: "Rien à comparer", text: "Bazarde n'a pas trouvé de photos presque pareilles. Il regarde aussi celles que tu ajoutes.")
                    }
                } else if index >= groups.count {
                    TriEndScreen(title: "Tous les groupes sont triés",
                                 message: binned == 0 ? "Tu as tout gardé." : "\(Fmt.items(binned, "photo mise", "photos mises")) dans la corbeille de Bazarde. Rien n'est supprimé tant que tu ne l'as pas vidée.") {
                        TriPrimaryButton(title: "Terminé") { lib.saveState(); dismiss() }
                    }
                } else {
                    content
                }
            }
            .background(TableBackground())
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)   // la photo reste visible en très grand texte
            .navigationTitle(category.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { TriClose { lib.saveState(); dismiss() } }
        }
        .onAppear {
            guard groups.isEmpty else { return }
            groups = lib.compareGroups(for: category)
            prepare()
        }
        .task(id: "\(index)-\(groups.count)") { await readFaces() }
    }

    private var content: some View {
        VStack(spacing: 12) {
            Text("Groupe \(index + 1) sur \(groups.count) · \(Fmt.items(group.count, "photo", "photos"))").font(.footnote).foregroundStyle(.triText2)
            if let f = focus ?? group.first {
                // La marque reste dans un coin : la photo doit se comparer sans rien devant
                CardView(item: f, live: false, stamp: keep.contains(f.id) ? .keep : .delete)
                    .padding(.horizontal, 14)
                    .contentShape(Rectangle())
                    .onTapGesture { toggle(f) }
                    .id(f.id)
                Text("\(Fmt.dateTime(f.date)) · \(f.resolution) · \(Fmt.size(f.size))").font(.footnote).foregroundStyle(.triText2)
                Text(faces[f.id]?.sentence ?? " ").font(.subheadline.weight(.semibold))
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(group) { it in thumb(it) }
                }
                .padding(.horizontal, TriTheme.margin)
            }
            .frame(height: 96)
            Text(category == .scenes ? "Elles se ressemblent, à toi de voir. Touche la grande photo pour la jeter ou la garder."
                 : "Touche une miniature pour la voir, touche la grande photo pour la garder ou non. « Conseil » : \(mostFaces > 0 ? "yeux ouverts, sourire et netteté" : "la plus nette") selon Bazarde.")
                .font(.footnote).foregroundStyle(.triText2).multilineTextAlignment(.center).padding(.horizontal, TriTheme.margin)
            HStack(spacing: 10) {
                TriSecondaryButton(title: "Tout garder") { commit(keepAll: true) }
                TriPrimaryButton(title: toBin == 0 ? "Suivant" : "Jeter \(toBin)") { commit(keepAll: false) }
            }
            .padding(.horizontal, TriTheme.margin).padding(.bottom, 8)
        }
        .padding(.top, 8)
    }

    private var toBin: Int { group.filter { !keep.contains($0.id) && !$0.isProtected && lib.decisions[$0.id] != .favorite }.count }
    private var best: String? {
        group.max { score($0) < score($1) }.flatMap { lib.qualityScore($0) == nil && mostFaces == 0 ? nil : $0.id }
    }
    private var mostFaces: Int { group.compactMap { faces[$0.id]?.count }.max() ?? 0 }
    private func score(_ it: MediaItem) -> Float {
        (lib.qualityScore(it) ?? (mostFaces > 0 ? 0 : -1)) + (faces[it.id]?.bonus(most: mostFaces) ?? 0)
    }

    /// Lit les visages du groupe, puis ajuste le conseil si tu n'as encore rien touché
    private func readFaces() async {
        faces = [:]
        guard index < groups.count, category != .scenes else { return }
        let list = group
        let work = Task.detached(priority: .userInitiated) { () -> [String: FaceNote] in
            var out: [String: FaceNote] = [:]
            for it in list where !Task.isCancelled { autoreleasepool { if let n = FaceReader.read(it.asset) { out[it.id] = n } } }
            return out
        }
        let found = await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
        guard !Task.isCancelled else { return }
        withAnimation(.snappy) { faces = found; if !touched { prepare() } }
    }

    private func thumb(_ it: MediaItem) -> some View {
        let kept = keep.contains(it.id)
        return Button { withAnimation(.snappy) { focus = it; touched = true } } label: {
            AssetImage(asset: it.asset, target: CGSize(width: 90, height: 90))
                .frame(width: 80, height: 80)
                .overlay { if !kept { Color.black.opacity(0.4) } }
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(alignment: .bottomTrailing) { ChoiceMark(kind: kept ? .keep : .delete).padding(4) }
                .padding(4)
                .overlay { if focus?.id == it.id { RoundedRectangle(cornerRadius: 11).strokeBorder(TriTheme.accent, lineWidth: 2.5) } }
                .overlay(alignment: .topLeading) {
                    if category == .scenes { EdgePrint(it.date.formatted(.dateTime.month(.twoDigits).year(.twoDigits))).padding(6) }
                    else if it.id == best { EdgePrint("Conseil").padding(6) }
                    else if it.isProtected { Image(systemName: it.asset.isFavorite ? "heart.fill" : "star.fill").font(.caption).foregroundStyle(.white).padding(5) }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Photo du \(Fmt.dateTime(it.date)), \(kept ? "gardée" : "dans la corbeille")")
    }

    private func toggle(_ it: MediaItem) {
        guard !it.isProtected else { return }   // un favori reste toujours gardé
        touched = true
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
        focus = group.first { $0.id == best } ?? group.first
    }

    private func commit(keepAll: Bool) {
        var bin = Set<String>()
        // Ce que montre l'écran l'emporte, même sur un choix d'avant : une photo reprise ici sort de la corbeille
        for it in group where !it.isProtected && lib.decisions[it.id] != .favorite {
            if !keepAll, !keep.contains(it.id) { bin.insert(it.id) }
            else if lib.decisions[it.id] != .keep { lib.decide(it, .keep) }
        }
        if !bin.isEmpty { lib.moveToBin(bin); binned += bin.count }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        faces = [:]; touched = false
        withAnimation(.snappy) { index += 1 }
        prepare()
    }
}

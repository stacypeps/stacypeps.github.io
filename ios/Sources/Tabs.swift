import SwiftUI
import Photos

// MARK: - Trois envies : trier, faire de la place, revoir

enum TriTab: String, CaseIterable, Identifiable {
    case sort = "Trier", space = "Place", memories = "Souvenirs"
    var id: String { rawValue }
}

/// Trois mots posés au bord de la table, plus discrets que les choix du tri
struct TriTabBar: View {
    @Binding var tab: TriTab
    var body: some View {
        HStack(spacing: 0) {
            ForEach(TriTab.allCases) { t in
                let on = t == tab
                Button { if !on { UISelectionFeedbackGenerator().selectionChanged(); tab = t } } label: {
                    Text(t.rawValue).font(.subheadline.weight(on ? .bold : .medium)).foregroundStyle(on ? TriTheme.text : TriTheme.text2)
                        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .overlay(alignment: .bottom) { if on { Rectangle().fill(TriTheme.text).frame(width: 22, height: 3).offset(y: -4) } }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .background { TriTheme.surface2.opacity(0.55).ignoresSafeArea(edges: .bottom) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Onglets")
    }
}

/// En-tête commun : le nom, la corbeille avec son poids, les réglages
struct TabHeader: View {
    @Environment(Library.self) private var lib
    let title: String
    let bin: () -> Void, settings: () -> Void
    var body: some View {
        let n = lib.partial ? 0 : lib.binCount
        HStack(spacing: 6) {
            Text(title).font(.big(30)).accessibilityAddTraits(.isHeader)
            Spacer()
            Button(action: bin) {
                HStack(spacing: 6) {
                    if n > 0 { Text(Fmt.size(lib.binBytes)).font(.edge).dynamicTypeSize(...DynamicTypeSize.xxxLarge).contentTransition(.numericText()).foregroundStyle(.triDanger) }
                    Image(systemName: "trash").font(.system(size: 18, weight: .semibold)).foregroundStyle(n > 0 ? Color.triDanger : TriTheme.text)
                        .symbolEffect(.bounce, value: n)
                }
                .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                .animation(.snappy, value: n)
            }
            .accessibilityLabel(n > 0 ? "Corbeille de Tri, \(Fmt.items(n))" : "Corbeille de Tri, vide")
            CircleIcon(symbol: "gearshape", label: "Réglages", action: settings)
        }
        .padding(.horizontal, TriTheme.margin).padding(.trailing, -10)
    }
}

// MARK: Trier

/// L'app s'ouvre ici : la première photo est déjà posée
struct SortTab: View {
    @Environment(Library.self) private var lib
    let active: Bool
    let session: (SortSource) -> Void
    let twins: () -> Void
    @State private var kind = PileKind.recent
    @State private var round = 0
    @State private var choosing = false

    var body: some View {
        let kinds = lib.pileKinds
        VStack(spacing: 0) {
            chips(kinds)
            if lib.items.isEmpty {
                if lib.scanning { ScanningCard(progress: lib.scanProgress).padding(TriTheme.margin); Spacer() }
                else { TriEmpty(title: "Galerie vide", text: "Prends quelques photos et reviens : elles t'attendront ici.", back: false) }
            } else {
                SwipeSession(source: .pile(kind), deck: .init(active: active, next: next(kinds), go: go, choose: { choosing = true }))
                    .id("\(kind.rawValue)-\(round)")
            }
        }
        .confirmationDialog("Trier autrement", isPresented: $choosing, titleVisibility: .visible) {
            Button("Les plus lourds") { session(.category(.heaviest)) }
            Button("Toute la galerie") { session(.category(.all)) }
        }
    }

    /// Jamais deux fois le même sujet de suite s'il en reste un autre
    private func next(_ kinds: [PileKind]) -> PileKind? {
        let all = PileKind.allCases, at = all.firstIndex(of: kind) ?? 0
        let turn = (1...all.count).map { all[(at + $0) % all.count] }
        return turn.first { k in kinds.contains(k) && (k != .recent && k != kind || !lib.pile(k).isEmpty) }
    }
    private func go(_ k: PileKind) { withAnimation(.snappy) { kind = k; round += 1 } }

    private func chips(_ kinds: [PileKind]) -> some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 18) {
                    ForEach(PileKind.allCases.filter { kinds.contains($0) || $0 == kind }) { k in
                        word(k.title, on: k == kind) { if k != kind { go(k) } }.id(k)
                    }
                    if !lib.partial {
                        Rectangle().fill(TriTheme.text.opacity(0.3)).frame(width: 1, height: 18).accessibilityHidden(true)
                        word("60 secondes") { session(.sprint) }
                        word("Intelligent") { session(.smart) }
                        if !lib.compareGroups(for: .similar).isEmpty { word("Presque pareilles", action: twins) }
                    }
                }
                .padding(.horizontal, TriTheme.margin)
            }
            .onChange(of: kind) { _, k in withAnimation { reader.scrollTo(k, anchor: .center) } }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func word(_ t: String, on: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(t).font(.subheadline.weight(on ? .bold : .medium)).foregroundStyle(on ? TriTheme.text : TriTheme.text2)
                .frame(minHeight: 44)
                .overlay(alignment: .bottom) { if on { Rectangle().fill(TriTheme.text).frame(height: 3).offset(y: -6) } }
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: Place

struct SpaceTab: View {
    @Environment(Library.self) private var lib
    @Environment(\.dynamicTypeSize) private var typeSize
    let goal: () -> Void, express: () -> Void, studio: () -> Void, open: (Category) -> Void
    @State private var all = false

    var body: some View {
        let h = lib.home
        VStack(alignment: .leading, spacing: 26) {
            HeavyStrip { open(.heaviest) }
            VStack(alignment: .leading, spacing: 4) {
                BigSize(bytes: h.potential > 0 ? h.potential : h.photoBytes + h.videoBytes, size: 88)
                Text(h.potential > 0 ? "à examiner" : "de photos et de vidéos").font(.title3.weight(.semibold))
                Text("Sur \(Fmt.size(h.photoBytes + h.videoBytes)). Rien n'est supprimé sans toi.")
                    .font(.footnote).foregroundStyle(.triText2)
                if let p = lib.analysisProgress {
                    Text("Recherche des photos similaires et floues, \(Int(p * 100)) %").font(.edge).foregroundStyle(.triText2)
                } else if lib.hashing {
                    Text("Vérification des doublons…").font(.edge).foregroundStyle(.triText2)
                }
            }
            VStack(alignment: .leading, spacing: 16) {
                TriPrimaryButton(title: "Faire de la place", action: goal)
                    .accessibilityHint("Choisis combien de place il te faut, Tri te propose un plan")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 20, alignment: .topLeading), count: typeSize.isAccessibilitySize ? 1 : 2), alignment: .leading, spacing: 0) {
                    mode("Express", "Par groupes entiers", express)
                    mode("Studio vidéo", h.compressGain > 0 ? "Environ \(Fmt.size(h.compressGain)) à gagner" : "Coupe et compresse", studio)
                }
            }
            if lib.status == .limited { LimitedBanner() }
            // Ce qui rapporte le plus d'abord ; les très larges, qui contiennent tout, à la fin
            let wide: Set<Category> = [.old, .all]
            let list = Category.allCases.filter { $0 != .heaviest && $0 != .later && h.tiles[$0] != nil }
                .sorted { (wide.contains($0) ? 1 : 0, -(h.tiles[$0]?.bytes ?? 0)) < (wide.contains($1) ? 1 : 0, -(h.tiles[$1]?.bytes ?? 0)) }
            if !list.isEmpty {
                TriSectionHeader(title: "Ce qui pèse", subtitle: "Du plus lourd au plus léger.")
                ForEach(all ? list : Array(list.prefix(4))) { c in CategoryStrip(category: c) { open(c) } }
                if list.count > 4 {
                    TriSecondaryButton(title: all ? "Montrer moins" : Fmt.items(list.count - 4, "autre catégorie", "autres catégories")) { withAnimation(.snappy) { all.toggle() } }
                }
            }
            if !lib.history.isEmpty { HistoryCard() }
        }
    }

    private func mode(_ title: String, _ detail: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Rule().padding(.bottom, 12)
                Text(title).font(.big(28)).foregroundStyle(TriTheme.text).lineLimit(1).minimumScaleFactor(0.7)
                Text(detail).font(.footnote).foregroundStyle(.triText2)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: Souvenirs

struct MemoriesTab: View {
    @Environment(Library.self) private var lib
    let day: () -> Void, session: (SortSource) -> Void, year: (YearStat) -> Void

    var body: some View {
        let past = lib.thisDay.flatMap { g in g.items.map { (g.years, $0) } }
        let months = lib.home.months.values.filter { $0.done < $0.count }.sorted { $0.id > $1.id }.prefix(3)
        VStack(alignment: .leading, spacing: 26) {
            if let first = past.first {
                Button(action: day) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(Date().formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "fr_FR")))).font(.big(72)).lineLimit(1).minimumScaleFactor(0.5)
                        Text("\(ThisDayView.ago(first.0)), \(Fmt.items(past.count, "souvenir", "souvenirs"))").font(.subheadline).foregroundStyle(.triText2)
                        Color.clear.frame(height: 232).overlay(alignment: .leading) { FilmStrip(items: past.prefix(8).map(\.1), height: 200, whole: true).allowsHitTesting(false) }
                    }
                    .foregroundStyle(TriTheme.text).contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
                .accessibilityLabel("Ce jour-là, \(Fmt.items(past.count, "souvenir", "souvenirs")) des autres années")
            }
            if past.isEmpty && lib.home.moments.isEmpty && months.isEmpty {
                TriEmpty(title: "Tout est rangé", text: "Tes prochaines sorties et tes prochains mois apparaîtront ici.", back: false).padding(-TriTheme.margin)
            }
            MomentsRow { session(.moment($0)) }
            if !months.isEmpty {
                TriSectionHeader(title: "Mois par mois", subtitle: "Un mois, un chapitre.")
                ForEach(Array(months)) { m in
                    StripRow(title: "\(MonthStat.name(m.id)) \(m.year)", detail: m.done > 0 ? "\(Fmt.count(m.done)) sur \(Fmt.count(m.count)) triés" : nil,
                             count: m.count - m.done, bytes: m.bytes, covers: m.covers) { session(.month(m.id)) }
                }
            }
            YearRolls(open: year)
        }
    }
}

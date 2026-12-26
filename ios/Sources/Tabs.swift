import SwiftUI
import Photos

// MARK: - Trois envies : trier, faire de la place, revoir

enum TriTab: String, CaseIterable, Identifiable {
    case sort = "Trier", search = "Baz", space = "Place", memories = "Souvenirs"
    var symbol: String { self == .sort ? "photo.stack" : self == .search ? "magnifyingglass" : self == .space ? "internaldrive" : "calendar" }
    var id: String { rawValue }
}

/// Corbeille avec son poids, et réglages : en haut à droite de chaque onglet
struct TabTools: ToolbarContent {
    @Environment(Library.self) private var lib
    var ink = TriTheme.text
    let bin: () -> Void, settings: () -> Void
    var body: some ToolbarContent {
        let n = lib.partial ? 0 : lib.binCount
        ToolbarItemGroup(placement: .topBarTrailing) {
            // Le poids monte à chaque photo jetée : on voit ce qu'on gagne
            Button(action: bin) {
                HStack(spacing: 6) {
                    Image(systemName: n > 0 ? "trash.fill" : "trash").symbolEffect(.bounce, value: n)
                    if n > 0 { Text(Fmt.size(lib.binBytes)).font(.subheadline.weight(.semibold)).monospacedDigit().contentTransition(.numericText()).fixedSize() }
                }
                .animation(.snappy, value: n)
            }
                .foregroundStyle(n > 0 && ink == TriTheme.text ? TriTheme.danger : ink).tint(n > 0 && ink == TriTheme.text ? TriTheme.danger : ink)
                .accessibilityLabel(n > 0 ? "Corbeille de Bazarde, \(Fmt.items(n)), \(Fmt.size(lib.binBytes))" : "Corbeille de Bazarde, vide")
            Button(action: settings) { Image(systemName: "gearshape").foregroundStyle(ink) }.tint(ink).accessibilityLabel("Réglages")
        }
    }
}

// MARK: Trier

/// L'app s'ouvre ici : la première photo est déjà posée
struct SortTab: View {
    @Environment(Library.self) private var lib
    let active: Bool
    let session: (SortSource) -> Void
    let twins: () -> Void
    let express: () -> Void
    let analyze: () -> Void
    @State private var kind = PileKind.recent
    @State private var round = 0
    @State private var choosing = false

    var body: some View {
        let kinds = lib.pileKinds
        VStack(spacing: 0) {
            if lib.items.isEmpty {
                if lib.scanning { ScanningCard(progress: lib.scanProgress).padding(TriTheme.margin); Spacer() }
                else { TriEmpty(title: "Galerie vide", text: "Prends quelques photos et reviens : elles t'attendront ici.", back: false) }
            } else {
                WorkStrip(open: analyze)
                SwipeSession(source: .pile(kind), deck: .init(active: active, next: next(kinds), go: go, choose: { choosing = true }))
                    .id("\(kind.rawValue)-\(round)")
            }
        }
        .toolbar { ToolbarItem(placement: .topBarLeading) { picker(kinds) } }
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

    /// Quelle pile : un seul menu, à la place du titre
    private func picker(_ kinds: [PileKind]) -> some View {
        Menu {
            Picker("Pile", selection: Binding(get: { kind }, set: { if $0 != kind { go($0) } })) {
                ForEach(PileKind.allCases.filter { kinds.contains($0) || $0 == kind }) { Text($0.title).tag($0) }
            }
            if !lib.partial {
                Section("Autres façons de trier") {
                    if !lib.home.topics.isEmpty {
                        Menu("Par sujet", systemImage: "tag") {
                            ForEach(lib.home.topics.filter { !$0.topic.isAlike }.prefix(20)) { t in Button("\(t.topic.title) (\(Fmt.count(t.count)))") { session(.topic(t.topic)) } }
                        }
                    }
                    Button("Nettoyer pour moi", systemImage: "wand.and.stars", action: express)
                    Button("60 secondes", systemImage: "timer") { session(.sprint) }
                    Button("Intelligent", systemImage: "arrow.up.arrow.down") { session(.smart) }
                    if lib.hasTwins { Button("Presque pareilles", systemImage: "square.on.square", action: twins) }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Text(kind.title).font(.headline)
                Image(systemName: "chevron.down").font(.caption.bold()).foregroundStyle(.triText2)
            }
            .foregroundStyle(TriTheme.text).fixedSize()
        }
        .accessibilityLabel("Pile : \(kind.title)")
    }
}

// MARK: Place

struct SpaceTab: View {
    @Environment(Library.self) private var lib
    let analyze: () -> Void, goal: () -> Void, express: () -> Void, studio: () -> Void, open: (Category) -> Void
    @State private var all = false

    var body: some View {
        let h = lib.home
        VStack(alignment: .leading, spacing: 26) {
            VStack(alignment: .leading, spacing: 4) {
                BigSize(bytes: h.potential > 0 ? h.potential : h.photoBytes + h.videoBytes, size: 88)
                Text(h.potential > 0 ? "à examiner" : "de photos et de vidéos").font(.headline)
                Text("Sur \(Fmt.size(h.photoBytes + h.videoBytes)). Rien n'est supprimé sans toi.")
                    .font(.footnote).foregroundStyle(.triText2)
                if lib.working { WorkNote() }
            }
            VStack(alignment: .leading, spacing: 16) {
                VStack(spacing: 8) {
                    TriPrimaryButton(title: !lib.working ? "Voir mon bilan" : "Voir Baz travailler", action: analyze)
                    Text("Ce qui libère le plus de place, dans l'ordre.").font(.footnote).foregroundStyle(.triText2)
                }
                VStack(spacing: 0) {
                    mode("Nettoyer pour moi", "Baz prépare le lot, tu valides", "wand.and.stars", express)
                    Divider().padding(.leading, 44)
                    mode("Il me faut de la place", "Dis combien, Baz prépare le plan", "target", goal)
                    Divider().padding(.leading, 44)
                    mode("Alléger les vidéos", h.compressGain > 0 ? "Environ \(Fmt.size(h.compressGain)) à gagner en les gardant" : "Coupe et compresse", "video", studio)
                }
            }
            if lib.status == .limited { LimitedBanner() }
            // Ce qui rapporte le plus d'abord ; les très larges, qui contiennent tout, à la fin
            let wide: Set<Category> = [.old, .all]
            let list = Category.allCases.filter { $0 != .later && h.tiles[$0] != nil }
                .sorted { (wide.contains($0) ? 1 : 0, -(h.tiles[$0]?.bytes ?? 0)) < (wide.contains($1) ? 1 : 0, -(h.tiles[$1]?.bytes ?? 0)) }
            if !list.isEmpty {
                TriSectionHeader(title: "Ce qui pèse", subtitle: "Du plus lourd au plus léger.")
                ForEach(all ? list : Array(list.prefix(3))) { c in CategoryStrip(category: c) { open(c) } }
                if list.count > 3 {
                    TriSecondaryButton(title: all ? "Montrer moins" : Fmt.items(list.count - 3, "autre catégorie", "autres catégories")) { withAnimation(.snappy) { all.toggle() } }
                }
            }
            if !lib.history.isEmpty { HistoryCard() }
        }
    }

    private func mode(_ title: String, _ detail: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol).font(.title3).foregroundStyle(.triAccent).frame(width: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(TriTheme.text)
                    Text(detail).font(.footnote).foregroundStyle(.triText2)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .padding(.vertical, 10).contentShape(Rectangle())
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
                        Text(Date().formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "fr_FR")))).font(.title2.bold())
                        Text("\(ThisDayView.ago(first.0)), \(Fmt.items(past.count, "souvenir", "souvenirs"))").font(.subheadline).foregroundStyle(.triText2)
                        Color.clear.frame(height: 200).overlay(alignment: .leading) { FilmStrip(items: past.prefix(8).map(\.1), height: 200, whole: true).allowsHitTesting(false) }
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
                TriSectionHeader(title: "Mois par mois")
                ForEach(Array(months)) { m in
                    StripRow(title: "\(MonthStat.name(m.id)) \(m.year)", detail: m.done > 0 ? "\(Fmt.count(m.done)) sur \(Fmt.count(m.count)) triés" : nil,
                             count: m.count - m.done, bytes: m.bytes, covers: m.covers) { session(.month(m.id)) }
                }
            }
            YearRolls(open: year)
        }
    }
}

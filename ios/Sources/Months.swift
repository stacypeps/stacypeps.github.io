import SwiftUI
import Photos

// MARK: - Mois par mois, et « Ce jour-là »

/// Un mois de la galerie et ce qui y est déjà trié
struct MonthStat: Identifiable {
    /// année × 12 + mois (0 à 11)
    let id: Int
    var bytes: Int64 = 0
    var count = 0
    var done = 0
    /// Quelques vues encore à trier
    var covers: [MediaItem] = []
    var year: Int { id / 12 }
    static func key(_ d: Date) -> Int {
        let c = Calendar.current.dateComponents([.year, .month], from: d)
        return (c.year ?? 0) * 12 + (c.month ?? 1) - 1
    }
    static func name(_ id: Int) -> String {
        let s = DateFormatter.french.standaloneMonthSymbols[id % 12]
        return s.prefix(1).uppercased() + s.dropFirst()
    }
}

extension DateFormatter {
    static let french: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "fr_FR"); return f }()
}

/// Une année : douze longueurs de film, chacune se trie
struct YearView: View {
    let year: Int
    @Environment(Library.self) private var lib
    @Environment(\.dismiss) private var dismiss
    @State private var session: SortSource?
    @ScaledMetric(relativeTo: .caption) private var sizeRoom: CGFloat = 84

    var body: some View {
        let months = lib.home.months.values.filter { $0.year == year }.sorted { $0.id < $1.id }
        let left = months.reduce(0) { $0 + $1.count - $1.done }
        let top = Double(max(months.map(\.bytes).max() ?? 1, 1))
        NavigationStack {
            ZStack(alignment: .bottom) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        BigSize(bytes: months.reduce(0) { $0 + $1.bytes }, size: 96)
                        Text(left == 0 ? "Tout est trié." : "\(Fmt.items(left)) à trier. Touche un mois pour commencer.")
                            .font(.subheadline).foregroundStyle(.triText2).padding(.bottom, 22)
                        ForEach(months) { m in row(m, top: top) }
                        Color.clear.frame(height: 130)
                    }
                    .padding(.horizontal, TriTheme.margin)
                }
                BottomAction(title: left == 0 ? "Tout est trié" : "Revoir toute l'année", subtitle: left == 0 ? nil : "Tu décides pour chaque photo.", busy: false, disabled: left == 0, color: TriTheme.accent) { session = .year(year) }
            }
            .background(TableBackground())
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)   // aussi pour la place réservée au poids
            .navigationTitle(String(year)).navigationBarTitleDisplayMode(.inline)
            .toolbar { TriClose { dismiss() } }
        }
        .fullScreenCover(item: $session) { SwipeSession(source: $0) }
    }

    private func row(_ m: MonthStat, top: Double) -> some View {
        let finished = m.done == m.count
        return Button { session = .month(m.id) } label: {
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(MonthStat.name(m.id)).foregroundStyle(finished ? TriTheme.text2 : TriTheme.text)
                        Text(finished ? "Trié" : m.done == 0 ? Fmt.items(m.count) : "\(Fmt.count(m.done)) sur \(Fmt.count(m.count)) triés").font(.subheadline).foregroundStyle(.triText2)
                    }
                    Spacer()
                    Text(Fmt.size(m.bytes)).font(.subheadline).monospacedDigit().foregroundStyle(.triText2)
                    Image(systemName: finished ? "checkmark" : "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                }
                if m.done > 0, !finished { ProgressView(value: Double(m.done), total: Double(max(m.count, 1))) }
                Divider()
            }
            .padding(.top, 10).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle()).disabled(finished)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("\(MonthStat.name(m.id)), \(Fmt.items(m.count)), \(Fmt.size(m.bytes)), \(finished ? "trié" : "\(m.done) déjà triés")")
    }
}

/// Les photos prises à cette date les autres années : on regarde d'abord, on trie si on veut
struct ThisDayView: View {
    @Environment(Library.self) private var lib
    @Environment(\.dismiss) private var dismiss
    @State private var viewing: MediaItem?
    @State private var session: SortSource?

    static func ago(_ n: Int) -> String { n == 1 ? "Il y a 1 an" : "Il y a \(n) ans" }

    var body: some View {
        let list = lib.thisDay
        let left = lib.queue(for: .list(title: "", items: list.flatMap(\.items))).count
        NavigationStack {
            ZStack(alignment: .bottom) {
                if list.isEmpty {
                    TriEmpty(title: "Rien ce jour-là", text: "Aucune photo prise à cette date les autres années.")
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 30) {
                            Text(Date().formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "fr_FR")))).font(.title2.bold())
                            ForEach(list, id: \.years) { g in
                                VStack(alignment: .leading, spacing: 10) {
                                    HStack(alignment: .firstTextBaseline) {
                                        Text(Self.ago(g.years)).font(.headline).accessibilityAddTraits(.isHeader)
                                        Spacer()
                                        Text(Fmt.items(g.items.count)).font(.edge).foregroundStyle(.triText2)
                                    }
                                    ScrollView(.horizontal, showsIndicators: false) {
                                        LazyHStack(spacing: 3) {
                                            ForEach(g.items) { it in
                                                let w = 220 * min(1.6, max(0.6, Double(it.asset.pixelWidth) / Double(max(it.asset.pixelHeight, 1))))
                                                Button { viewing = it } label: {
                                                    AssetImage(asset: it.asset, target: CGSize(width: w, height: 220)).frame(width: w, height: 220).clipShape(RoundedRectangle(cornerRadius: TriTheme.radius, style: .continuous))
                                                        .contentShape(Rectangle())
                                                }
                                                .buttonStyle(.plain)
                                                .accessibilityLabel("\(it.isVideo ? "Vidéo" : "Photo") du \(Fmt.dateTime(it.date))")
                                            }
                                        }
                                        
                                    }
                                    .scrollClipDisabled()
                                }
                            }
                            Color.clear.frame(height: 110)
                        }
                        .padding(TriTheme.margin)
                    }
                    BottomAction(title: left == 0 ? "Tout est trié" : "Trier \(Fmt.items(left))", subtitle: nil, busy: false, disabled: left == 0, color: TriTheme.accent) {
                        session = .list(title: "Ce jour-là", items: list.flatMap(\.items))
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(TableBackground())
            .navigationTitle("Ce jour-là").navigationBarTitleDisplayMode(.inline)
            .toolbar { TriClose { dismiss() } }
        }
        .fullScreenCover(item: $viewing) { MediaViewer(item: $0) }
        .fullScreenCover(item: $session) { SwipeSession(source: $0) }
    }
}

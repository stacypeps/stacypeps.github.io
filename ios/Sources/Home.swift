import SwiftUI
import Photos

// MARK: - Premier lancement

struct OnboardingView: View {
    @Environment(Library.self) private var lib

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 20)
            LessonStrip().padding(.horizontal, -24)
            VStack(alignment: .leading, spacing: -10) {
                Text("Fais de la place.")
                Text("Garde l'essentiel.")
            }
            .font(.big(60)).lineLimit(1).minimumScaleFactor(0.6).padding(.top, 30)
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            Text("Tes photos une par une. Tu décides, d'un geste.")
                .font(.title3).foregroundStyle(.triText2).padding(.top, 10)
            Spacer(minLength: 20)
            VStack(spacing: 12) {
                TriPrimaryButton(title: "Commencer") { Task { await lib.requestAccess() } }
                Text("Tes photos restent sur ton iPhone. Rien n'est supprimé sans ton accord. Choisis l'accès complet pour tout revoir.")
                    .font(.footnote).foregroundStyle(.triText2).multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 24).padding(.bottom, 12)
        .background(TableBackground())
    }
}

/// Tout le principe en trois vues : les marques se tracent l'une après l'autre
struct LessonStrip: View {
    @State private var step = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let views: [(kind: GreaseMark.Kind, word: String, arrow: String, color: Color, ink: Color)] = [
        (.cross, "Jeter", "arrow.left", TriTheme.deleteFill, .white), (.star, "Favori", "arrow.up", TriTheme.star, Color(hex: 0x111316)), (.circle, "Garder", "arrow.right", TriTheme.keepFill, .white),
    ]
    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(Self.views.enumerated()), id: \.offset) { i, v in
                VStack(spacing: 12) {
                    GreaseMark(kind: v.kind, amount: step > i || reduceMotion ? 1 : 0, width: 7, color: v.ink).frame(width: 58, height: 58)
                    Label(v.word, systemImage: v.arrow).font(.headline).foregroundStyle(v.ink)
                }
                .frame(maxWidth: .infinity, minHeight: 150).background(v.color)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(.vertical, 18).padding(.horizontal, 4)
        .background(FilmBase())
        .task {
            for i in 1...3 {
                try? await Task.sleep(for: .milliseconds(i == 1 ? 350 : 450))
                withAnimation(.easeOut(duration: 0.4)) { step = i }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Glisse à gauche pour jeter, vers le haut pour mettre en favori, à droite pour garder.")
    }
}

struct DeniedView: View {
    var body: some View {
        VStack(spacing: 0) {
            TriEmpty(title: "Autorise l'accès à tes photos", text: "Tri doit les voir pour t'aider à les trier. Elles restent sur ton iPhone. Dans Réglages, touche Photos, puis « Accès complet ».", back: false)
            TriPrimaryButton(title: "Ouvrir les Réglages") {
                if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
            }
            .padding(.horizontal, TriTheme.margin).padding(.bottom, 12)
        }
        .background(TableBackground())
    }
}

// MARK: - Accueil

struct MainView: View {
    @Environment(Library.self) private var lib
    @State private var session: SortSource?
    @State private var showBin = false
    @State private var showExpress = false
    @State private var showCompress = false
    @State private var showSettings = false
    @State private var showGoal = false
    @State private var showLive = false
    @State private var showShots = false
    @State private var showDay = false
    @State private var year: YearStat?
    @State private var tab = TriTab.sort
    private var router = Router.shared
    @State private var compare: Category?

    private var covered: Bool {
        session != nil || compare != nil || year != nil || showBin || showExpress || showCompress || showSettings || showGoal || showLive || showShots || showDay
    }

    var body: some View {
        VStack(spacing: 0) {
            TabHeader(title: tab == .sort ? "Tri" : tab.rawValue, bin: { showBin = true }, settings: { showSettings = true })
            ZStack {
                // La pile reste posée quand on change d'onglet
                SortTab(active: tab == .sort && !covered, session: { session = $0 }, twins: { compare = .similar })
                    .opacity(tab == .sort ? 1 : 0).allowsHitTesting(tab == .sort).accessibilityHidden(tab != .sort)
                if tab != .sort {
                    ScrollView {
                        Group {
                            if testScan || lib.partial { ScanningCard(progress: testScan ? 0.34 : lib.scanProgress) }
                            else if tab == .space { SpaceTab(goal: { showGoal = true }, express: { showExpress = true }, studio: { showCompress = true }, open: open) }
                            else { MemoriesTab(day: { showDay = true }, session: { session = $0 }, year: { year = $0 }) }
                        }
                        .padding(.horizontal, TriTheme.margin).padding(.top, 8).padding(.bottom, 40)
                    }
                    .refreshable { await lib.scan() }
                    .id(tab)
                }
            }
            .frame(maxHeight: .infinity)
            TriTabBar(tab: $tab)
        }
        .background(TableBackground())
        .fullScreenCover(item: $session) { s in SwipeSession(source: s) }
        .fullScreenCover(isPresented: $showExpress) { ExpressView() }
        .fullScreenCover(item: $compare) { c in CompareView(category: c) }
        .fullScreenCover(isPresented: $showCompress) { CompressAllView() }
        .fullScreenCover(isPresented: $showGoal) { GoalView() }
        .fullScreenCover(isPresented: $showLive) { LiveView() }
        .fullScreenCover(isPresented: $showShots) { ShotsView() }
        .fullScreenCover(isPresented: $showDay) { ThisDayView() }
        .fullScreenCover(item: $year) { YearView(year: $0.id) }
        .task(id: "\(router.request?.id ?? "")|\(lib.partial)") {
            // Raccourci Siri : attendre que la galerie soit lue
            guard let r = router.request, !lib.partial else { return }
            router.request = nil
            if session == nil { session = r }
        }
        .sheet(isPresented: $showBin) { BinView() }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .task(id: lib.partial) {
            // Captures automatiques pour la compilation dans le cloud
            guard !lib.partial, let s = ProcessInfo.processInfo.environment["TRI_SCREEN"] else { return }
            try? await Task.sleep(for: .seconds(2))
            switch s {
            case "place", "scan": tab = .space
            case "souvenirs": tab = .memories
            case "express": showExpress = true
            case "swipe", "viewer": session = .category(.heaviest)
            case "sprint": session = .sprint
            case "compress": session = .category(.videos)
            case "bin": showBin = true
            case "compressall": showCompress = true
            case "goal": showGoal = true
            case "live": showLive = true
            case "shots": showShots = true
            case "day": showDay = true
            case "year": year = lib.years.last
            case "month": session = lib.home.months.keys.min().map { .month($0) }
            case "faces": compare = .similar
            case "moment": session = lib.moments.first { $0.items.count == 8 }.map { .moment($0) }
            case "settings": showSettings = true
            case "compare": compare = lib.compareGroups(for: .bursts).isEmpty ? .similar : .bursts
            case "scenes": compare = .scenes
            default: break
            }
        }
    }

    private func open(_ c: Category) {
        if (c == .similar || c == .bursts || c == .scenes), !lib.compareGroups(for: c).isEmpty { compare = c }
        else if c == .live { showLive = true }
        else if c == .screenshots { showShots = true }
        else { session = .category(c) }
    }
}

/// Le simulateur analyse trop vite pour montrer cet écran
private var testScan: Bool {
    #if DEBUG
    ProcessInfo.processInfo.environment["TRI_SCREEN"] == "scan"
    #else
    false
    #endif
}

struct ScanningCard: View {
    let progress: Double
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Tri pèse\nta galerie").font(.big(72)).fixedSize(horizontal: false, vertical: true)
            TriProgress(value: progress).frame(height: 40)
            Text(progress < 0.01 ? "Tout se passe sur ton iPhone. La première fois, ça peut prendre une minute." : "\(Int(progress * 100)) %. Tout se passe sur ton iPhone.")
                .font(.subheadline).foregroundStyle(.triText2)
        }
        .animation(.snappy, value: progress)
        .accessibilityElement(children: .combine)
    }
}

/// La bande des plus lourds : la largeur de chaque image, c'est son poids
struct HeavyStrip: View {
    @Environment(Library.self) private var lib
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let open: () -> Void
    @State private var laid = false
    var body: some View {
        if let t = lib.home.tiles[.heaviest], !t.covers.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                ScrollView(.horizontal, showsIndicators: false) {
                    Button(action: open) { FilmStrip(items: t.covers, height: 210, weighted: true) }
                        .buttonStyle(.plain)
                }
                .scrollClipDisabled()
                .offset(x: laid || reduceMotion ? 0 : 500)
                .onAppear { withAnimation(.easeOut(duration: 0.8)) { laid = true } }   // la bande se pose sur la table
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel("Trier les plus lourds, \(Fmt.items(t.count))")
                .accessibilityAction(.default, open)
                Text("Tes fichiers les plus lourds. Touche pour les trier.").font(.footnote).foregroundStyle(.triText2)
            }
        }
    }
}

/// Une catégorie = une bande de ses vraies photos
struct CategoryStrip: View {
    @Environment(Library.self) private var lib
    let category: Category
    let action: () -> Void
    var body: some View {
        let s = lib.home.tiles[category] ?? .init()
        StripRow(title: category.title, hint: category.subtitle, count: s.count, bytes: s.bytes, covers: s.covers,
                 busy: category.needsAnalysis && lib.analysisProgress != nil, action: action)
    }
}

/// Un titre, un compte, et la bande des vraies photos
struct StripRow: View {
    let title: String
    var detail: String? = nil
    var hint = ""
    let count: Int
    let bytes: Int64
    let covers: [MediaItem]
    var busy = false
    var whole = false
    let action: () -> Void
    private var height: CGFloat { whole ? 150 : 72 }
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title).font(.headline)
                    Spacer()
                    if busy { ProgressView().controlSize(.mini) }
                    Text("\(Fmt.count(count)) · \(Fmt.size(bytes))").font(.edge).foregroundStyle(.triText2)
                }
                if let detail { Text(detail).font(.footnote).foregroundStyle(.triText2).multilineTextAlignment(.leading) }
                Color.clear.frame(height: height + 32)
                    .overlay(alignment: .leading) { FilmStrip(items: covers, height: height, whole: whole).allowsHitTesting(false) }   // la bande sort de l'écran à droite
            }
            .foregroundStyle(TriTheme.text)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("\(title), \(Fmt.items(count)), \(Fmt.size(bytes))")
        .accessibilityHint(detail ?? hint)
    }
}

/// Moments : une grande image par sortie, posée à même la table
struct MomentsRow: View {
    @Environment(Library.self) private var lib
    let open: (Moment) -> Void
    var body: some View {
        let list = lib.home.moments
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                TriSectionHeader(title: "Sorties et voyages", subtitle: "À revoir, et à trier d'un coup.")
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 24) {
                        ForEach(list) { e in
                            Button { open(e.moment) } label: { slide(e.moment.items[e.moment.items.count / 2], e.moment.title, "\(Fmt.count(e.count)) · \(Fmt.size(e.bytes))") }
                            .buttonStyle(PressStyle())
                            .accessibilityLabel("\(e.moment.title), \(Fmt.items(e.count)), \(Fmt.size(e.bytes))")
                        }
                    }
                }
                .scrollClipDisabled()
            }
        }
    }
    private func slide(_ it: MediaItem, _ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            AssetImage(asset: it.asset, target: CGSize(width: 210, height: 150)).frame(width: 210, height: 150)
            Text(title).font(.subheadline.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading)
            Text(detail).font(.edge).foregroundStyle(.triText2)
        }
        .foregroundStyle(TriTheme.text)
        .frame(width: 210)
    }
}

/// Une année = une longueur de pellicule
struct YearRolls: View {
    @Environment(Library.self) private var lib
    let open: (YearStat) -> Void
    @State private var all = false
    var body: some View {
        if !lib.years.isEmpty {
            let top = Double(max(lib.years.map(\.bytes).max() ?? 1, 1))
            VStack(alignment: .leading, spacing: 10) {
                TriSectionHeader(title: "Par année", subtitle: "La longueur de film, c'est le poids.")
                ForEach(lib.years.reversed().prefix(all ? 200 : 4)) { y in
                    Button { open(y) } label: {
                        HStack(spacing: 12) {
                            Text(String(y.id)).font(.big(34)).fixedSize().frame(width: 64, alignment: .leading)
                            GeometryReader { g in
                                FilmBase().frame(width: max(26, (g.size.width - 76) * Double(y.bytes) / top))
                                    .overlay(alignment: .trailing) {
                                        Text(Fmt.size(y.bytes)).font(.edge).foregroundStyle(.triText2).fixedSize().alignmentGuide(.trailing) { $0[.leading] - 8 }
                                    }
                            }
                            .frame(height: 34)
                        }
                        .foregroundStyle(TriTheme.text).frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityLabel("\(String(y.id)), \(Fmt.items(y.count)), \(Fmt.size(y.bytes))")
                }
                if lib.years.count > 4 {
                    TriSecondaryButton(title: all ? "Montrer moins" : "\(Fmt.items(lib.years.count - 4, "autre année", "autres années"))") { withAnimation(.snappy) { all.toggle() } }
                }
            }
        }
    }
}

struct LimitedBanner: View {
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.triDanger)
            VStack(alignment: .leading, spacing: 6) {
                Text("Accès limité").font(.subheadline.bold())
                Text("Tri ne voit que les photos que tu as choisies : les chiffres ne concernent pas toute ta photothèque.").font(.footnote).foregroundStyle(.triText2)
                Button("Autoriser toutes les photos") { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }.font(.footnote.bold())
            }
        }
        .triBlock()
    }
}

struct HistoryCard: View {
    @Environment(Library.self) private var lib
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TriSectionHeader(title: "Activité")
            VStack(spacing: 10) {
                HStack {
                    Text("Supprimé avec Tri").foregroundStyle(.triText2)
                    Spacer()
                    Text(Fmt.size(lib.freedTotal)).font(.headline).monospacedDigit()
                }
                ForEach(lib.history.prefix(5)) { h in
                    HStack {
                        Text(Fmt.date(h.date)).font(.footnote)
                        Spacer()
                        Text("\(Fmt.items(h.count)) · \(Fmt.size(h.bytes))").font(.footnote).foregroundStyle(.triText2)
                    }
                }
                Text("Ces éléments sont passés par « Supprimés récemment » de Photos.").font(.caption).foregroundStyle(.triText2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .triBlock()
        }
    }
}

// MARK: - Réglages

struct SettingsView: View {
    @Environment(Library.self) private var lib
    @Environment(\.dismiss) private var dismiss
    @State private var confirmReset = false
    @AppStorage("light") private var light = LightMode.table
    @AppStorage("sounds") private var sounds = true
    var body: some View {
        NavigationStack {
            List {
                Group {
                Section {
                    Picker("Lumière", selection: $light) { ForEach(LightMode.allCases) { Text($0.rawValue).tag($0) } }
                    Toggle("Sons du tri", isOn: $sounds).tint(TriTheme.text)
                } footer: { Text("La chambre noire passe l'app en rouge sombre, plus douce la nuit. Les sons se taisent avec le mode silencieux.") }
                Section("Accès aux photos") {
                    HStack {
                        Text("État")
                        Spacer()
                        Text(lib.status == .authorized ? "Accès complet" : lib.status == .limited ? "Accès limité" : "Refusé").foregroundStyle(.triText2)
                    }
                    Button("Modifier dans Réglages") { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }.foregroundStyle(.triAccent)
                }
                Section("Analyse") {
                    Button("Relancer l'analyse") { Task { await lib.scan() }; dismiss() }.foregroundStyle(.triAccent)
                    Button("Effacer mes décisions de tri", role: .destructive) { confirmReset = true }.foregroundStyle(.triDanger)
                }
                Section("Tes habitudes") {
                    let known = Trait.allCases.filter { lib.habits.outOfTen($0) != nil }
                    if known.isEmpty {
                        Text("Tri apprend de tes choix pour te montrer d'abord ce que tu jettes d'habitude. Encore quelques tris et tu verras tes tendances ici.").font(.footnote).foregroundStyle(.triText2)
                    }
                    ForEach(known, id: \.self) { t in
                        LabeledContent(t.plural.prefix(1).uppercased() + t.plural.dropFirst(), value: "\(lib.habits.outOfTen(t) ?? 0) sur 10 jetés")
                    }
                    if !known.isEmpty { Button("Oublier mes habitudes", role: .destructive) { lib.forgetHabits() }.foregroundStyle(.triDanger) }
                }
                Section("Confidentialité") {
                    Text("Tout se passe sur ton iPhone : les photos ne sont jamais envoyées. Tri garde seulement de petits fichiers (tailles, résultats d'analyse, tes décisions) dans son propre espace.")
                        .font(.footnote).foregroundStyle(.triText2)
                }
                Section("Bon à savoir") {
                    Text("Les favoris et les photos notées 4 ou 5 étoiles ne sont jamais proposés. Glisser à gauche met dans la corbeille de Tri : rien n'est supprimé avant ta confirmation dans iOS. Les éléments supprimés restent 30 jours dans Photos › Supprimés récemment.")
                        .font(.footnote).foregroundStyle(.triText2)
                }
                Section {
                    HStack { Text("Version"); Spacer(); Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—").foregroundStyle(.triText2) }
                }
                }
                .listRowBackground(Color.clear).listRowSeparatorTint(TriTheme.text.opacity(0.22))
            }
            .scrollContentBackground(.hidden)
            .listStyle(.grouped)
            .background(TableBackground())
            .navigationTitle("Réglages").navigationBarTitleDisplayMode(.inline)
            .toolbar { TriClose { dismiss() } }
            .confirmationDialog("Effacer toutes tes décisions ?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Effacer", role: .destructive) { lib.resetDecisions() }
            } message: { Text("Aucune photo n'est supprimée : elles redeviennent simplement « à trier ».") }
        }
    }
}

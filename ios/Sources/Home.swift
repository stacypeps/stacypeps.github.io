import SwiftUI
import Photos

// MARK: - Premier lancement

struct OnboardingView: View {
    @Environment(Library.self) private var lib

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    Text("Bienvenue dans Bazarde").font(.largeTitle.bold()).frame(maxWidth: .infinity).multilineTextAlignment(.center)
                        .padding(.top, 72).padding(.bottom, 20).accessibilityAddTraits(.isHeader)
                    line(nil, "Baz trie avec toi", "C'est l'IA de Bazarde. Elle reconnaît tes photos, trouve ce qui prend de la place et apprend de tes choix.")
                    line("hand.draw", "Glisse, c'est trié", "À gauche tu jettes, à droite tu gardes, vers le haut c'est un favori.")
                    line("arrow.uturn.backward", "Rien n'est supprimé sans toi", "Les photos jetées attendent dans une corbeille. C'est toi qui la vides.")
                    line("lock", "Tout reste sur ton iPhone", "Tes photos ne sont jamais envoyées.")
                }
                .padding(.horizontal, 32)
            }
            .scrollBounceBehavior(.basedOnSize)
            VStack(spacing: 12) {
                Text("Choisis l'accès complet pour voir toute ta galerie.")
                    .font(.footnote).foregroundStyle(.triText2).multilineTextAlignment(.center)
                TriPrimaryButton(title: "Commencer") { Task { await lib.requestAccess() } }
            }
            .padding(.horizontal, 24).padding(.vertical, 12)
        }
        .background(TableBackground())
    }

    private func line(_ symbol: String?, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 18) {
            Group { if let symbol { Image(systemName: symbol).font(.title).foregroundStyle(.triAccent) } else { BazMark(size: 38) } }.frame(width: 40).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(.triText2).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct DeniedView: View {
    var body: some View {
        VStack(spacing: 0) {
            TriEmpty(title: "Autorise l'accès à tes photos", text: "Bazarde doit les voir pour t'aider à les trier. Elles restent sur ton iPhone. Dans Réglages, touche Photos, puis « Accès complet ».", back: false, symbol: "lock")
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
    /// Le logo joue encore : rien ne s'ouvre par-dessus
    var opening = false
    @Environment(Library.self) private var lib
    @State private var session: SortSource?
    @State private var showBin = false
    @State private var showExpress = false
    @State private var showAnalyze = false
    /// L'analyse s'ouvre toute seule la première fois, et quand l'IA a changé
    @AppStorage("analysisSeen") private var analysisSeen = 0
    @State private var showCompress = false
    @State private var showSettings = false
    @State private var showGoal = false
    @State private var showLive = false
    @State private var showShots = false
    @State private var showDay = false
    @State private var year: YearStat?
    @State private var tab = TriTab.sort
    /// L'en-tête est posé sur le jaune de Baz : il s'écrit en noir
    @State private var onSun = false
    private var router = Router.shared
    @State private var compare: Category?

    private var covered: Bool {
        session != nil || compare != nil || year != nil || showBin || showExpress || showAnalyze || showCompress || showSettings || showGoal || showLive || showShots || showDay
    }

    var body: some View {
        TabView(selection: $tab) {
            page(.sort) {
                SortTab(active: tab == .sort && !covered, session: { session = $0 }, twins: { compare = .similar }, express: { showExpress = true }, analyze: { showAnalyze = true })
                    .navigationBarTitleDisplayMode(.inline)
            }
            page(.search) { SearchTab(analyze: { showAnalyze = true }, goal: { showGoal = true }, bin: { showBin = true }, bright: { onSun = $0 }).navigationTitle(onSun ? "" : "Baz") }
            page(.space) {
                scroll { SpaceTab(analyze: { showAnalyze = true }, goal: { showGoal = true }, express: { showExpress = true }, studio: { showCompress = true }, open: open) }.navigationTitle("Place")
            }
            page(.memories) {
                scroll { MemoriesTab(day: { showDay = true }, session: { session = $0 }, year: { year = $0 }) }.navigationTitle("Souvenirs")
            }
        }
        .fullScreenCover(item: $session) { s in SwipeSession(source: s) }
        .fullScreenCover(isPresented: $showExpress) { ExpressView() }
        .fullScreenCover(isPresented: $showAnalyze) { AnalyzeView() }
        .task(id: opening) {
            let env = ProcessInfo.processInfo.environment
            guard !opening, analysisSeen != Analyzer.version, env["TRI_BENCH"] == nil, env["TRI_SCREEN"] == nil else { return }
            analysisSeen = Analyzer.version; showAnalyze = true
        }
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
            case "chercher": tab = .search
            case "express": showExpress = true
            case "analyse": showAnalyze = true
            case "relire": lib.analyseAgain(); showAnalyze = true
            case "swipe", "viewer": session = .category(.heaviest)
            case "sprint": session = .sprint
            case "tout": session = .category(.all)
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

    private func page<V: View>(_ t: TriTab, @ViewBuilder _ content: () -> V) -> some View {
        NavigationStack {
            content().background(TableBackground())
                .toolbar { TabTools(ink: t == .search && onSun ? Color(white: 0.07) : TriTheme.text, bin: { showBin = true }, settings: { showSettings = true }) }
        }
        .tabItem { if t == .search { Label { Text(t.rawValue) } icon: { Image(uiImage: BazMark.icon) } } else { Label(t.rawValue, systemImage: t.symbol) } }.tag(t)
    }

    private func scroll<V: View>(@ViewBuilder _ content: () -> V) -> some View {
        ScrollView {
            Group { if testScan || lib.partial { ScanningCard(progress: testScan ? 0.34 : lib.scanProgress) } else { content() } }
                .padding(.horizontal, TriTheme.margin).padding(.top, 8).padding(.bottom, 40)
        }
        .refreshable { await lib.scan() }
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
            Text("Bazarde regarde ta galerie").font(.title2.bold())
            TriProgress(value: progress)
            Text(progress < 0.01 ? "Tout se passe sur ton iPhone. La première fois, ça peut prendre une minute." : "\(Int(progress * 100)) %. Tout se passe sur ton iPhone.")
                .font(.subheadline).foregroundStyle(.triText2)
        }
        .animation(.snappy, value: progress)
        .accessibilityElement(children: .combine)
    }
}

struct CategoryStrip: View {
    @Environment(Library.self) private var lib
    let category: Category
    let action: () -> Void
    var body: some View {
        let s = lib.home.tiles[category] ?? .init()
        StripRow(title: category.title, hint: category.subtitle, count: s.count, bytes: s.bytes, covers: s.covers,
                 busy: category.needsAnalysis && lib.working, action: action)
    }
}

/// Une ligne de liste : une vraie photo, un titre, un poids
struct StripRow: View {
    let title: String
    var detail: String? = nil
    var hint = ""
    let count: Int
    let bytes: Int64
    let covers: [MediaItem]
    var busy = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Group {
                    if let c = covers.first { AssetImage(asset: c.asset, target: CGSize(width: 90, height: 90)) } else { TriTheme.surface2 }
                }
                .frame(width: 60, height: 60).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).foregroundStyle(TriTheme.text).multilineTextAlignment(.leading)
                    Text(detail ?? Fmt.items(count)).font(.subheadline).foregroundStyle(.triText2)
                }
                Spacer(minLength: 8)
                if busy { ProgressView().controlSize(.mini) }
                Text(Fmt.size(bytes)).font(.subheadline).monospacedDigit().foregroundStyle(.triText2)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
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
                TriSectionHeader(title: "Sorties et voyages")
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 14) {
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
            AssetImage(asset: it.asset, target: CGSize(width: 210, height: 150)).frame(width: 210, height: 150).clipShape(RoundedRectangle(cornerRadius: TriTheme.radius, style: .continuous))
            Text(title).font(.subheadline.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading)
            Text(detail).font(.edge).foregroundStyle(.triText2)
        }
        .foregroundStyle(TriTheme.text)
        .frame(width: 210)
    }
}

struct YearRolls: View {
    @Environment(Library.self) private var lib
    let open: (YearStat) -> Void
    var body: some View {
        if !lib.years.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                TriSectionHeader(title: "Par année").padding(.bottom, 6)
                ForEach(lib.years.reversed()) { y in
                    Button { open(y) } label: {
                        HStack(spacing: 8) {
                            Text(String(y.id)).foregroundStyle(TriTheme.text)
                            Spacer()
                            Text("\(Fmt.items(y.count)) · \(Fmt.size(y.bytes))").font(.subheadline).monospacedDigit().foregroundStyle(.triText2)
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                        }
                        .frame(minHeight: 48).contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityLabel("\(String(y.id)), \(Fmt.items(y.count)), \(Fmt.size(y.bytes))")
                    if y.id != lib.years.first?.id { Divider() }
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
                Text("Bazarde ne voit que les photos que tu as choisies : les chiffres ne concernent pas toute ta photothèque.").font(.footnote).foregroundStyle(.triText2)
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
                    Text("Supprimé avec Bazarde").foregroundStyle(.triText2)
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
    @AppStorage("light") private var light = LightMode.auto
    var body: some View {
        NavigationStack {
            List {
                Group {
                Section {
                    Picker("Apparence", selection: $light) { ForEach(LightMode.allCases) { Text($0.rawValue).tag($0) } }
                }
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
                        Text("Baz apprend de tes choix pour te montrer d'abord ce que tu jettes d'habitude. Encore quelques tris et tu verras tes tendances ici.").font(.footnote).foregroundStyle(.triText2)
                    }
                    ForEach(known, id: \.self) { t in
                        LabeledContent(t.plural.prefix(1).uppercased() + t.plural.dropFirst(), value: "\(lib.habits.outOfTen(t) ?? 0) sur 10 à la corbeille")
                    }
                    if let n = lib.guess.outOfTen {
                        LabeledContent("Quand Baz dit « à jeter »", value: "juste \(n) fois sur 10")
                    }
                    if Taste.shared.count > 0 { LabeledContent("Choix dont Baz apprend", value: Fmt.count(Taste.shared.count)) }
                    let said = (lib.habits.answers ?? [:]).keys.sorted()
                    ForEach(said, id: \.self) { g in
                        Picker(g, selection: Binding(get: { lib.habits.answers?[g] }, set: { lib.answer(g, bins: $0) })) {
                            Text("Je les jette").tag(Bool?.some(true)); Text("Je les garde").tag(Bool?.some(false)); Text("Me redemander").tag(Bool?.none)
                        }
                    }
                    if !known.isEmpty || !said.isEmpty || Taste.shared.count > 0 { Button("Oublier mes habitudes", role: .destructive) { lib.forgetHabits() }.foregroundStyle(.triDanger) }
                }
                Section("Confidentialité") {
                    Text("Tout se passe sur ton iPhone : les photos ne sont jamais envoyées. Baz, l'IA rangée dans l'app, repère les photos ratées, les tickets, les mèmes, les prix ou les documents. Quand une photo semble floue, l'IA d'Apple installée dans ton iPhone, s'il en a une, la regarde une deuxième fois, sans internet. Bazarde garde seulement de petits fichiers (tailles, résultats d'analyse, tes décisions, un résumé en chiffres de tes derniers choix) dans son propre espace.")
                        .font(.footnote).foregroundStyle(.triText2)
                }
                Section("Bon à savoir") {
                    Text("Les favoris et les photos notées 4 ou 5 étoiles ne sont jamais proposés. Une photo de carte d'identité ou de passeport reconnue non plus, sauf si elle est en double. Glisser à gauche met dans la corbeille de Bazarde : rien n'est supprimé avant ta confirmation dans iOS. Les éléments supprimés restent 30 jours dans Photos › Supprimés récemment.")
                        .font(.footnote).foregroundStyle(.triText2)
                }
                Section {
                    HStack { Text("Version"); Spacer(); Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—").foregroundStyle(.triText2) }
                    Text("Baz est construit sur SigLIP 2 de Google (licence Apache 2.0), modifié et entraîné pour Bazarde.").font(.footnote).foregroundStyle(.triText2)
                }
                }
                
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Réglages").navigationBarTitleDisplayMode(.inline)
            .toolbar { TriClose { dismiss() } }
            .confirmationDialog("Effacer toutes tes décisions ?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Effacer", role: .destructive) { lib.resetDecisions() }
            } message: { Text("Aucune photo n'est supprimée : elles redeviennent simplement « à trier ».") }
        }
    }
}

import SwiftUI
import Photos

// MARK: - Premier lancement

struct OnboardingView: View {
    @Environment(Library.self) private var lib

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 20)
            TriLogo().frame(width: 124, height: 96)
            Text("Fais de la place.\nGarde l'essentiel.")
                .font(.big(64)).padding(.top, 26)
            Text("Tri analyse ta photothèque directement sur ton iPhone et te montre ce qui prend de la place. C'est toujours toi qui décides.")
                .font(.body).foregroundStyle(.triText2).padding(.top, 12)
            VStack(alignment: .leading, spacing: 20) {
                Benefit(symbol: "scalemass", title: "Repère les gros fichiers", text: "Vidéos lourdes, enregistrements d'écran, vieilles captures.")
                Benefit(symbol: "doc.on.doc", title: "Retrouve les doublons", text: "Les copies exactes sont vérifiées fichier par fichier.")
                Benefit(symbol: "hand.raised", title: "Rien sans ton accord", text: "Tu vérifies tout, et iOS te redemande avant chaque suppression.")
            }
            .padding(.top, 34)
            Spacer(minLength: 20)
            VStack(spacing: 12) {
                TriPrimaryButton(title: "Analyser ma photothèque") { Task { await lib.requestAccess() } }
                Text("iOS va te demander l'accès à tes photos. Choisis « Autoriser l'accès complet » pour que Tri voie toute la photothèque. L'analyse se fait uniquement sur l'iPhone : aucune photo n'est envoyée.")
                    .font(.footnote).foregroundStyle(.triText2).multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 24).padding(.bottom, 12)
        .background(TableBackground())
    }
}

struct Benefit: View {
    let symbol: String; let title: String; let text: String
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol).font(.system(size: 20, weight: .semibold)).foregroundStyle(TriTheme.text).frame(width: 30, height: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(.triText2)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct TriLogo: View {
    @State private var drawn = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        FilmBase().overlay { Rectangle().fill(TriTheme.tableLight).padding(.vertical, 16).padding(.horizontal, 8) }
            .overlay { GreaseMark(kind: .circle, amount: drawn || reduceMotion ? 1 : 0, width: 8).padding(-6) }
            .onAppear { withAnimation(.easeInOut(duration: 0.8).delay(0.3)) { drawn = true } }
            .accessibilityHidden(true)
    }
}

struct DeniedView: View {
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "photo.badge.exclamationmark").font(.system(size: 56)).foregroundStyle(.triText2)
            Text("Tri n'a pas accès à tes photos").font(.title2.bold()).multilineTextAlignment(.center)
            Text("Pour trouver ce qui prend de la place, Tri doit pouvoir lire ta photothèque. Tu peux l'autoriser dans Réglages › Tri › Photos.")
                .foregroundStyle(.triText2).multilineTextAlignment(.center)
            TriPrimaryButton(title: "Ouvrir les Réglages") {
                if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
            }
        }
        .padding(.horizontal, 28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
    @State private var allCategories = false
    private var router = Router.shared
    @State private var compare: Category?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    topBar
                    if testScan {
                        ScanningCard(progress: 0.34)
                    } else if lib.home.tiles.isEmpty && (lib.scanning || lib.home.photoCount + lib.home.videoCount < lib.items.count) {
                        ScanningCard(progress: lib.scanProgress)
                    } else {
                        StorageSummary()
                        HeavyStrip { session = .category(.heaviest) }
                        MainActions(goal: { showGoal = true }, express: { showExpress = true }, smart: { session = .smart },
                                    sprint: { session = .sprint }, studio: { showCompress = true })
                        if lib.status == .limited { LimitedBanner() }
                        MomentsRow(day: { showDay = true }) { session = .moment($0) }
                        YearRolls { year = $0 }
                        let filled = CategorySection.allCases.map { s in (section: s, cats: s.categories.filter { $0 != .heaviest && lib.home.tiles[$0] != nil }) }.filter { !$0.cats.isEmpty }
                        let more = filled.dropFirst().reduce(0) { $0 + $1.cats.count }
                        ForEach(filled, id: \.section) { section, cats in
                            // Les autres catégories attendent qu'on les demande : l'accueil reste court
                            if section == filled.first?.section || allCategories {
                                TriSectionHeader(title: section.title)
                                ForEach(cats) { c in CategoryStrip(category: c) { open(c) } }
                            }
                        }
                        if more > 0 {
                            TriSecondaryButton(title: allCategories ? "Montrer moins" : "\(more) autre\(more > 1 ? "s" : "") catégorie\(more > 1 ? "s" : "")") { withAnimation(.snappy) { allCategories.toggle() } }
                        }
                        if !lib.history.isEmpty { HistoryCard() }
                    }
                }
                .padding(.horizontal, TriTheme.margin).padding(.bottom, 40)
            }
            .background(TableBackground())
            .toolbar(.hidden, for: .navigationBar)
            .refreshable { await lib.scan() }
        }
        .fullScreenCover(item: $session) { s in SwipeSession(source: s) }
        .fullScreenCover(isPresented: $showExpress) { ExpressView() }
        .fullScreenCover(item: $compare) { c in CompareView(category: c) }
        .fullScreenCover(isPresented: $showCompress) { CompressAllView() }
        .fullScreenCover(isPresented: $showGoal) { GoalView() }
        .fullScreenCover(isPresented: $showLive) { LiveView() }
        .fullScreenCover(isPresented: $showShots) { ShotsView() }
        .fullScreenCover(isPresented: $showDay) { ThisDayView() }
        .fullScreenCover(item: $year) { YearView(year: $0.id) }
        .task(id: "\(router.request?.id ?? "")|\(lib.items.isEmpty)") {
            // Raccourci Siri : attendre que la galerie soit lue
            guard let r = router.request, !lib.items.isEmpty else { return }
            router.request = nil
            if session == nil { session = r }
        }
        .sheet(isPresented: $showBin) { BinView() }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .task(id: lib.items.count) {
            // Captures automatiques pour la compilation dans le cloud
            guard !lib.items.isEmpty, let s = ProcessInfo.processInfo.environment["TRI_SCREEN"] else { return }
            try? await Task.sleep(for: .seconds(2))
            switch s {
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

    private var topBar: some View {
        HStack(spacing: 6) {
            Text("Tri").font(.big(30))
            Spacer()
            Button { showBin = true } label: {
                HStack(spacing: 6) {
                    if lib.binCount > 0 { Text(Fmt.size(lib.binBytes)).font(.edge).dynamicTypeSize(...DynamicTypeSize.xxxLarge).foregroundStyle(.triDanger) }
                    Image(systemName: "trash").font(.system(size: 18, weight: .semibold)).foregroundStyle(lib.binCount > 0 ? Color.triDanger : TriTheme.text)
                }
                .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(lib.binCount > 0 ? "Corbeille de Tri, \(Fmt.items(lib.binCount))" : "Corbeille de Tri, vide")
            CircleIcon(symbol: "gearshape", label: "Réglages") { showSettings = true }
        }
        .padding(.bottom, -14)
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

// MARK: Synthèse

struct StorageSummary: View {
    @Environment(Library.self) private var lib
    var body: some View {
        let h = lib.home
        VStack(alignment: .leading, spacing: 4) {
            BigSize(bytes: h.photoBytes + h.videoBytes, size: 132)
                .padding(.top, -14).padding(.bottom, -4)
            Text("\(Fmt.items(h.photoCount, "photo", "photos")), \(Fmt.size(h.photoBytes)). \(Fmt.items(h.videoCount, "vidéo", "vidéos")), \(Fmt.size(h.videoBytes)).")
                .font(.subheadline).foregroundStyle(.triText2)
            if let p = lib.analysisProgress {
                Text("Recherche des photos similaires et floues, \(Int(p * 100)) %").font(.edge).foregroundStyle(.triText2)
            } else if lib.hashing {
                Text("Vérification des doublons…").font(.edge).foregroundStyle(.triText2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
                    Button(action: open) { FilmStrip(items: t.covers, height: 168, weighted: true) }
                        .buttonStyle(.plain)
                }
                .scrollClipDisabled()
                .offset(x: laid || reduceMotion ? 0 : 500)
                .onAppear { withAnimation(.easeOut(duration: 0.8)) { laid = true } }   // la bande se pose sur la table
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel("Trier les plus lourds, \(Fmt.items(t.count))")
                .accessibilityAction(.default, open)
                Text("Plus c'est large, plus c'est lourd. Touche pour trier.").font(.footnote).foregroundStyle(.triText2)
            }
        }
    }
}

struct MainActions: View {
    @Environment(Library.self) private var lib
    let goal: () -> Void, express: () -> Void, smart: () -> Void, sprint: () -> Void, studio: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var drawn = false
    var body: some View {
        let potential = lib.home.potential
        VStack(alignment: .leading, spacing: 16) {
            if potential > 0 {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        BigSize(bytes: potential, size: 64)
                            .overlay(alignment: .bottom) { GreaseMark(kind: .line, amount: drawn || reduceMotion ? 1 : 0, width: 5).frame(height: 12).offset(y: 5) }
                        Text("à examiner").font(.title3.weight(.semibold))
                    }
                    Text("Au maximum. Rien n'est supprimé sans toi.").font(.footnote).foregroundStyle(.triText2).padding(.top, 8)
                }
                .onAppear { withAnimation(.easeOut(duration: 0.7).delay(0.7)) { drawn = true } }
            }
            TriPrimaryButton(title: "Faire de la place", action: goal)
                .accessibilityHint("Choisis combien de place il te faut, Tri te propose un plan")
            // Quatre façons de trier, deux par deux ; l'une sous l'autre en très grand texte
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 20, alignment: .topLeading), count: typeSize.isAccessibilitySize ? 1 : 2), alignment: .leading, spacing: 0) {
                mode("Express", "Par groupes", express)
                mode("60 secondes", "Contre la montre", sprint)
                mode("Intelligent", "Selon tes habitudes", smart)
                mode("Studio vidéo", "Coupe et compresse", studio)
            }
        }
    }
    private func mode(_ title: String, _ detail: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Rule().padding(.bottom, 12)
                Text(title).font(.big(28)).foregroundStyle(TriTheme.text).lineLimit(1).minimumScaleFactor(0.7)
                Text(detail).font(.footnote).foregroundStyle(.triText2)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .combine)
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

/// Moments : des diapositives sous cadre blanc
struct MomentsRow: View {
    @Environment(Library.self) private var lib
    let day: () -> Void
    let open: (Moment) -> Void
    var body: some View {
        let list = lib.home.moments
        if !list.isEmpty || !lib.thisDay.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                TriSectionHeader(title: "Moments", subtitle: "Trie une sortie ou un voyage d'un coup.")
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 12) {
                        if let g = lib.thisDay.first {
                            let n = lib.thisDay.reduce(0) { $0 + $1.items.count }
                            Button(action: day) { slide(g.items[g.items.count / 2], "Ce jour-là, \(ThisDayView.ago(g.years).lowercased())", Fmt.items(n, "souvenir", "souvenirs")) }
                                .buttonStyle(PressStyle())
                                .accessibilityLabel("Ce jour-là, \(Fmt.items(n, "souvenir", "souvenirs")) des autres années")
                        }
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
            AssetImage(asset: it.asset, target: CGSize(width: 160, height: 112)).frame(width: 160, height: 112)
            Text(title).font(.subheadline.weight(.semibold)).lineLimit(2, reservesSpace: true).multilineTextAlignment(.leading)
            Text(detail).font(.edge).foregroundStyle(.triText2)
        }
        .foregroundStyle(TriTheme.text)
        .frame(width: 160).padding(14)
        .background(TriTheme.tableLight).overlay(Rectangle().strokeBorder(TriTheme.text.opacity(0.18)))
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
                TriSectionHeader(title: "Mois par mois", subtitle: "Choisis une année, puis un mois. La longueur de film, c'est le poids.")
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
    var body: some View {
        NavigationStack {
            List {
                Group {
                Section {
                    Picker("Lumière", selection: $light) { ForEach(LightMode.allCases) { Text($0.rawValue).tag($0) } }
                } footer: { Text("La chambre noire passe l'app en rouge sombre, plus douce la nuit.") }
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

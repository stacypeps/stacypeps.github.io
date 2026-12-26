import SwiftUI
import Photos

// MARK: - L'analyse, en direct, puis le bilan : ce qui libère le plus, du plus rentable au moins rentable

struct AnalyzeView: View {
    @Environment(Library.self) private var lib
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var group: ExpressGroup?
    @State private var studio: Advice?
    @State private var lives: Advice?
    @State private var express = false
    @State private var topic: SortSource?
    @State private var heavy = false
    @State private var again = false
    /// Trois questions au plus par bilan : c'est l'IA qui travaille, pas toi
    @State private var asked = 0
    /// Le bilan attend que les totaux soient calculés : jamais de « propre » affiché avant d'avoir regardé
    @State private var settled = false

    var body: some View {
        let work = settled ? nil : lib.workProgress ?? (lib.home.advice.isEmpty ? 0 : 0.99), advice = lib.home.advice
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if let work { live(work) } else { verdict(advice) }
                    if work == nil, asked < 3, let q = lib.question { ask(q) }
                    if !lib.partial { list(advice, done: work == nil) }
                    if work == nil { census; foot }
                    Color.clear.frame(height: 90)
                }
                .padding(.horizontal, TriTheme.margin).padding(.top, 8)
            }
            .overlay(alignment: .bottom) { action(work, advice) }
            .background(TableBackground())
            .navigationTitle(work == nil ? "Ton bilan" : "Analyse").navigationBarTitleDisplayMode(.inline)
            .toolbar { TriClose { dismiss() } }
            .animation(reduceMotion ? nil : .snappy, value: work == nil)
        }
        .task(id: lib.workProgress == nil) {
            guard lib.workProgress == nil else { settled = false; return }
            try? await Task.sleep(for: .milliseconds(700))
            if !Task.isCancelled { settled = true }
        }
        .onAppear { awake(work != nil) }
        .onChange(of: work == nil) { _, done in
            awake(!done)
            if done { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        }
        .onDisappear { awake(false) }
        .fullScreenCover(item: $group) { GroupView(group: $0) }
        .fullScreenCover(item: $studio) { a in CompressAllView(preselected: Set(a.items.map(\.id))) }
        .fullScreenCover(item: $lives) { a in LiveView(preselected: Set(a.items.map(\.id))) }
        .fullScreenCover(isPresented: $express) { ExpressView() }
        .fullScreenCover(item: $topic) { SwipeSession(source: $0) }
        .fullScreenCover(isPresented: $heavy) { SwipeSession(source: .category(.heaviest)) }
        .confirmationDialog("Tout relire depuis le début ?", isPresented: $again, titleVisibility: .visible) {
            Button("Tout relire") { lib.analyseAgain() }
        } message: { Text("Tes choix de tri ne changent pas. Les nouvelles photos sont déjà analysées toutes seules.") }
    }

    /// iOS met l'app en pause quand l'écran s'éteint : il reste allumé tant qu'on regarde l'analyse
    private func awake(_ on: Bool) { UIApplication.shared.isIdleTimerDisabled = on }

    // MARK: Pendant

    private func live(_ p: Double) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            wall
            VStack(alignment: .leading, spacing: 8) {
                // Ce qui est déjà trouvé d'abord : on peut commencer sans attendre la fin
                if !lib.partial, lib.home.potential > 0 {
                    BigSize(bytes: lib.home.potential, size: 128)
                    Text("déjà trouvés. Tu peux commencer.").font(.headline).padding(.bottom, 6)
                } else { BigPercent(value: p) }
                TriProgress(value: p)
                HStack(alignment: .firstTextBaseline) {
                    Text(now)
                    Spacer(minLength: 12)
                    if let t = lib.workLeft { Text(left(t)).fixedSize() }
                }
                .font(.subheadline).foregroundStyle(.triText2).monospacedDigit()
            }
        }
    }

    /// Les vraies photos en train d'être regardées
    private var wall: some View {
        let seen = lib.watched.isEmpty ? Array(lib.items.prefix(8)) : lib.watched
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 4), spacing: 4) {
            ForEach(0..<8, id: \.self) { i in
                Color.clear.aspectRatio(1, contentMode: .fit)
                    .overlay {
                        if seen.indices.contains(i) {
                            AssetImage(asset: seen[i].asset, target: CGSize(width: 90, height: 90), spinner: false).id(seen[i].id).transition(.opacity)
                        } else { TriTheme.surface2 }
                    }
                    .overlay(alignment: .bottomLeading) {
                        if seen.indices.contains(i), let word = lib.seen(seen[i]) {
                            Text(word).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(.white)
                                .padding(.horizontal, 6).padding(.vertical, 3).background(.black.opacity(0.65), in: Capsule()).padding(4)
                                .transition(.scale(scale: 0.6, anchor: .bottomLeading).combined(with: .opacity))
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: seen.map(\.id))
        .accessibilityHidden(true)
    }

    private var now: String {
        if lib.partial { return "Lecture de ta galerie" }
        if lib.stages[.photos]?.done == 0 { return "L'IA se prépare" }   // son premier chargement prend quelques secondes
        func n(_ s: Library.Stage, _ one: String, _ many: String) -> String? { lib.stages[s].map { "\(Fmt.count($0.done)) sur \(Fmt.items($0.total, one, many))" } }
        return n(.photos, "photo", "photos") ?? n(.shots, "capture", "captures") ?? n(.videos, "vidéo", "vidéos")
            ?? (lib.stages[.compare] != nil ? "Comparaison des photos qui se ressemblent" : lib.hashing ? "Vérification des doublons" : "Calcul du bilan")
    }
    private func left(_ t: TimeInterval) -> String {
        t < 50 ? "Moins d'une minute" : "Environ \(Int((t / 60).rounded(.up))) min"
    }

    // MARK: Après

    /// L'IA hésite sur tout un genre d'images : une réponse, et elle sait quoi en faire
    private func ask(_ q: TopicPile) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(q.topic.isScreen ? "Tes captures « \(q.topic.title) », tu les jettes d'habitude ?" : "Tes photos « \(q.topic.title) », tu les jettes d'habitude ?")
                    .font(.title3.bold()).fixedSize(horizontal: false, vertical: true)
                Text("\(Fmt.items(q.count)), \(Fmt.size(q.bytes)). Rien n'est supprimé en répondant.").font(.footnote).foregroundStyle(.triText2)
            }
            HStack(spacing: 4) {
                ForEach(q.covers) { c in
                    Color.clear.aspectRatio(1, contentMode: .fit).overlay { AssetImage(asset: c.asset, target: CGSize(width: 120, height: 120)) }
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
            .accessibilityHidden(true)
            HStack(spacing: 10) {
                TriSecondaryButton(title: "Non, je garde") { reply(q, false) }
                TriSecondaryButton(title: "Oui, montre-les") { reply(q, true) }
            }
        }
        .id(q.id).transition(.opacity)
    }

    private func reply(_ q: TopicPile, _ bins: Bool) {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let pile = lib.asked(q)
        withAnimation(reduceMotion ? nil : .snappy) { asked += 1; lib.answer(q.topic.title, bins: bins) }
        // Rien n'est coché d'avance : c'est toi qui choisis, ou tout d'un coup
        if bins { group = ExpressGroup(id: "taste", title: q.topic.title, subtitle: "Les plus récentes d'abord", items: pile, preselected: false) }
    }

    @ViewBuilder private func verdict(_ advice: [Advice]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if advice.isEmpty {
                Text("Ta galerie est propre").font(.largeTitle.bold())
                Text("Rien d'inutile trouvé pour l'instant.").foregroundStyle(.triText2)
            } else {
                BigSize(bytes: lib.home.potential, size: 128)
                Text("à récupérer au maximum, si tu suis tout.").font(.headline)
                Text("Sur \(Fmt.size(lib.home.photoBytes + lib.home.videoBytes)). Rien n'est supprimé sans toi.").font(.footnote).foregroundStyle(.triText2)
            }
        }
        .padding(.top, 10)
    }

    @ViewBuilder private func list(_ advice: [Advice], done: Bool) -> some View {
        if !advice.isEmpty {
            TriSectionHeader(title: done ? "Commence par là" : "Déjà trouvé", subtitle: done ? "Ce qui libère le plus de place d'abord." : "Touche une ligne pour commencer. Le reste arrive.")
            ForEach(Array(advice.prefix(3).enumerated()), id: \.element.id) { i, a in card(i + 1, a) }
            if advice.count > 3 {
                TriSectionHeader(title: "Ensuite")
                ForEach(advice.dropFirst(3)) { a in
                    StripRow(title: a.title, detail: "\(Fmt.items(a.items.count)). \(a.detail)", count: a.items.count, bytes: a.gain, covers: Array(a.items.prefix(1))) { open(a) }
                }
            }
        }
        if done, let t = lib.home.tiles[.heaviest], let first = t.covers.first {
            let top = t.covers.prefix(10)
            TriSectionHeader(title: "Tes plus gros fichiers")
            StripRow(title: "Les \(top.count) plus lourds", detail: "Souvent le plus rapide pour gagner de la place", count: top.count, bytes: top.reduce(0) { $0 + $1.size }, covers: [first]) { heavy = true }
        }
    }

    private func card(_ n: Int, _ a: Advice) -> some View {
        Button { open(a) } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(n)").font(.headline).foregroundStyle(.triText2)
                    Text(a.title).font(.headline).multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    Text(Fmt.size(a.gain)).font(.headline).monospacedDigit().contentTransition(.numericText()).fixedSize()
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                }
                Color.clear.frame(height: 84).overlay(alignment: .leading) { FilmStrip(items: Array(a.items.prefix(8)), height: 84).allowsHitTesting(false) }.clipped()
                Text("\(Fmt.items(a.items.count)). \(a.detail).").font(.footnote).foregroundStyle(.triText2).multilineTextAlignment(.leading)
            }
            .foregroundStyle(TriTheme.text).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
        .accessibilityLabel("Conseil \(n) : \(a.title), \(Fmt.items(a.items.count)), \(Fmt.size(a.gain))").accessibilityHint(a.detail)
    }

    private func open(_ a: Advice) {
        switch a.way {
        case .group(let g): group = g
        case .compress: studio = a
        case .live: lives = a
        }
    }

    /// Chaque sujet reconnu est une pile prête à trier
    @State private var all = false
    @ViewBuilder private var census: some View {
        let known = lib.home.topics.filter { !$0.topic.isAlike }
        if !known.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                TriSectionHeader(title: "Trie par sujet", subtitle: "Ce que l'IA a reconnu, sur ton iPhone, sans internet.").padding(.bottom, 6)
                ForEach(all ? known : Array(known.prefix(8))) { k in
                    Button { topic = .topic(k.topic) } label: {
                        HStack(spacing: 12) {
                            if let c = k.covers.first { AssetImage(asset: c.asset, target: CGSize(width: 44, height: 44)).frame(width: 40, height: 40).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous)) }
                            Text(k.topic.title).foregroundStyle(TriTheme.text)
                            Spacer(minLength: 8)
                            Text(Fmt.count(k.count)).font(.subheadline).monospacedDigit().foregroundStyle(.triText2)
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                        }
                        .frame(minHeight: 56).contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle()).accessibilityLabel("Trier : \(k.topic.title), \(Fmt.items(k.count))")
                    Divider()
                }
                if known.count > 8 { TriSecondaryButton(title: all ? "Montrer moins" : "Voir les \(known.count) sujets") { withAnimation(.snappy) { all.toggle() } }.padding(.top, 14) }
            }
        }
    }

    private var foot: some View {
        let away = lib.unseenPhotos + lib.unseenVideos
        return VStack(alignment: .leading, spacing: 12) {
            Text("\(Fmt.items(lib.home.photoCount, "photo", "photos")) et \(Fmt.items(lib.home.videoCount, "vidéo", "vidéos")) dans ta galerie. "
                 + (away > 0 ? "\(Fmt.items(away, "est restée", "sont restées")) sur iCloud : Bazarde ne les télécharge pas, donc ne les a pas regardées. " : "")
                 + "Les tailles viennent d'iOS, les gains de compression sont estimés. Tes favoris ne sont jamais proposés.")
                .font(.footnote).foregroundStyle(.triText2)
            Button("Tout relire depuis le début") { again = true }.font(.subheadline.weight(.semibold)).frame(minHeight: 44)
        }
    }

    @ViewBuilder private func action(_ work: Double?, _ advice: [Advice]) -> some View {
        let ready = work == nil && !advice.isEmpty
        VStack(spacing: 0) {
            Rule()
            TriPrimaryButton(title: ready ? "Nettoyer pour moi" : work == nil ? "Fermer" : "Trier en attendant") { if ready { express = true } else { dismiss() } }
                .padding(.horizontal, TriTheme.margin).padding(.vertical, 12)
        }
        .background(TriTheme.background)
    }
}

/// Une ligne en haut du tri tant que l'IA travaille : on voit qu'elle avance, et ce qu'elle a trouvé
struct WorkStrip: View {
    @Environment(Library.self) private var lib
    let open: () -> Void
    var body: some View {
        if let p = lib.workProgress, !lib.items.isEmpty {
            Button(action: open) {
                    HStack {
                        Text("L'IA regarde ta galerie, \(Int(p * 100)) %").contentTransition(.numericText())
                        Spacer(minLength: 8)
                        if !lib.partial, lib.home.potential > 0 { Text("\(Fmt.size(lib.home.potential)) trouvés").foregroundStyle(TriTheme.text).contentTransition(.numericText()) }
                        Image(systemName: "chevron.right").font(.caption2.weight(.bold))
                    }
                    .font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(.triText2)
                    .padding(.horizontal, TriTheme.margin).frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(PressStyle()).accessibilityElement(children: .combine)
            .transition(.opacity)
        }
    }
}

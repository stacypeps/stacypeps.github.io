import SwiftUI

// MARK: - L'onglet de Baz : il parle, on lui parle, et il montre ce qu'il a reconnu

/// Des photos choisies ensemble : on coche dans la grille, ou on les trie une par une
struct Pick: Identifiable { let title: String; let items: [MediaItem]; var topic: Topic? = nil; var id: String { title } }

struct PickSheet: View {
    @Environment(Library.self) private var lib
    @Environment(\.dismiss) private var dismiss
    let pick: Pick
    var done: (Int) -> Void = { _ in }
    @State private var selection: Set<String> = []
    @State private var gone: Set<String> = []
    @State private var one: SortSource?
    @State private var asking = false
    @State private var learned: String?
    private func teach() {
        guard let t = pick.topic else { return }
        let n = lib.correct(Array(selection), t), more = n - selection.count
        gone.formUnion(selection); selection = []
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        learned = "C'est retenu." + (more > 0 ? " \(Fmt.items(more, "autre photo presque pareille est corrigée", "autres photos presque pareilles sont corrigées")) aussi." : "")
        gone.formUnion(pick.items.filter { Senses.shared.isRefused($0.id, t.title) }.map(\.id))
    }
    var body: some View {
        let left = pick.items.filter { !gone.contains($0.id) && lib.isOpen($0) }
        NavigationStack {
            Group {
                if left.isEmpty { TriEmpty(title: "Tout est trié", text: "Il ne reste rien à regarder ici.") } else {
                    PickGridScreen(title: pick.title, items: left, selection: $selection, commitTitle: "Mettre à la corbeille") {
                        let n = selection.count
                        lib.moveToBin(selection); gone.formUnion(selection); selection = []
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        done(n)
                    }
                    .toolbar {
                        if let t = pick.topic, !t.isAlike {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button { if selection.isEmpty { learned = "Touche d'abord les photos qui ne sont pas « \(t.title) », puis reviens ici." } else { asking = true } } label: { Image(uiImage: BazMark.icon) }
                                    .accessibilityLabel("Baz s'est trompé")
                            }
                        }
                        ToolbarItem(placement: .topBarTrailing) {
                            Button { one = .list(title: pick.title, items: left) } label: { Image(systemName: "rectangle.stack") }.accessibilityLabel("Trier une par une")
                        }
                    }
                }
            }
            .toolbar { TriClose { dismiss() } }
            .confirmationDialog("Pas « \(pick.title) » ?", isPresented: $asking, titleVisibility: .visible) {
                Button("Corriger Baz") { teach() }
            } message: { Text("\(Fmt.items(selection.count, "photo sort", "photos sortent")) de cette pile. Rien n'est supprimé.") }
            .alert("Baz", isPresented: Binding(get: { learned != nil }, set: { if !$0 { learned = nil } })) { Button("OK") {} } message: { Text(learned ?? "") }
        }
        .fullScreenCover(item: $one) { SwipeSession(source: $0) }
    }
}

struct TopicTile: View {
    let pile: TopicPile
    let open: () -> Void
    var body: some View {
        Button(action: open) {
            Color.clear.aspectRatio(0.92, contentMode: .fit)
                .overlay {
                    HStack(spacing: 2) {
                        picture(0)
                        if pile.covers.count > 2 { VStack(spacing: 2) { picture(1); picture(2) }.containerRelativeFrame(.horizontal) { w, _ in w * 0.15 } }
                    }
                }
                .overlay { LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom) }
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(pile.topic.title).font(.headline).lineLimit(2).multilineTextAlignment(.leading)
                        Text("\(Fmt.count(pile.count)) · \(Fmt.size(pile.bytes))").font(.footnote.weight(.medium)).monospacedDigit().opacity(0.85)
                    }
                    .foregroundStyle(.white).padding(12)
                }
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous)).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
        .accessibilityLabel("Sujet : \(pile.topic.title), \(Fmt.items(pile.count)), \(Fmt.size(pile.bytes))")
    }
    private func picture(_ i: Int) -> some View {
        Color.clear.overlay { if i < pile.covers.count { AssetImage(asset: pile.covers[i].asset, target: i == 0 ? CGSize(width: 200, height: 220) : CGSize(width: 110, height: 110)) } }.clipped()
    }
}

struct SearchTab: View {
    let analyze: () -> Void, goal: () -> Void, bin: () -> Void, bright: (Bool) -> Void
    @Environment(Library.self) private var lib
    @State private var talk: [Exchange] = []
    @State private var pick: Pick?
    @State private var group: ExpressGroup?
    @State private var studio: Advice?
    @State private var lives: Advice?
    /// Sections dépliées : huit sujets suffisent pour commencer
    @State private var wide: Set<String> = []
    private static let ideas = ["Libère 5 Go", "Quoi jeter ?", "Mes photos ratées", "Mes vidéos les plus lourdes", "Captures Snapchat", "Chien", "Plage"]
    private static let columns = [GridItem(.flexible(), spacing: 12, alignment: .top), GridItem(.flexible(), spacing: 12, alignment: .top)]

    var body: some View {
        ScrollViewReader { page in
            ScrollView {
                if lib.items.isEmpty { TriEmpty(title: "Galerie vide", text: "Prends quelques photos et reviens.", back: false) }
                else if talk.isEmpty { home }
                else {
                    LazyVStack(spacing: 30) { ForEach(talk) { ExchangeRow(one: $0, act: act).id($0.id) } }
                        .padding(.horizontal, TriTheme.margin).padding(.vertical, 20)
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .onChange(of: talk.last?.reply?.text) { if let l = talk.last { withAnimation(.snappy) { page.scrollTo(l.id, anchor: .top) } } }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { if !lib.items.isEmpty { BazField(send: ask) } }
        .toolbar { if !talk.isEmpty { ToolbarItem(placement: .topBarLeading) { Button { withAnimation(.snappy) { talk = [] } } label: { Image(systemName: "chevron.left") }.tint(TriTheme.text).accessibilityLabel("Fin de la discussion") } } }
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $pick) { PickSheet(pick: $0) }
        .fullScreenCover(item: $group) { GroupView(group: $0) }
        .fullScreenCover(item: $studio) { a in CompressAllView(preselected: Set(a.items.map(\.id))) }
        .fullScreenCover(item: $lives) { a in LiveView(preselected: Set(a.items.map(\.id))) }
    }

    private func ask(_ t: String) {
        let one = Exchange(said: t)
        withAnimation(.snappy) { talk.append(one) }
        Task {
            let r = await lib.reply(to: t)
            if let i = talk.firstIndex(where: { $0.id == one.id }) { talk[i].reply = r }
        }
    }
    private func act(_ a: Reply.Act) {
        switch a {
        case .pick(let p): pick = p
        case .report: analyze()
        case .goal: goal()
        case .bin: bin()
        case .say(let t): ask(t)
        case .advice(let a):
            switch a.way {
            case .group(let g): group = g
            case .compress: studio = a
            case .live: lives = a
            }
        }
    }
    private func reply(_ q: TopicPile, _ bins: Bool) {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let pile = lib.asked(q)
        withAnimation(.snappy) { lib.answer(q.topic.title, bins: bins) }
        if bins { pick = Pick(title: q.topic.title, items: pile, topic: q.topic) }
    }

    @ViewBuilder private var home: some View {
        let piles = lib.home.topics, screens = piles.filter(\.topic.isScreen), photos = piles.filter { !$0.topic.isScreen && !$0.topic.isAlike }, alike = piles.filter(\.topic.isAlike)
        let fixed = Senses.shared.corrections, chosen = Taste.shared.count
        VStack(alignment: .leading, spacing: 28) {
            BazHero(act: act, bright: bright)
            VStack(alignment: .leading, spacing: 28) {
                ideas
                if !lib.working, let q = lib.question { BazQuestion(pile: q) { reply(q, $0) }.id(q.id).transition(.opacity) }
                section("Dans tes photos", photos)
                section("Captures et images d'écran", screens)
                section("Se ressemblent", Array(alike.prefix(20)), "Baz n'a pas de mot pour elles, mais elles vont ensemble.")
                if piles.isEmpty, !lib.working { Text("Tout est trié, ou je n'ai rien reconnu.").foregroundStyle(.triText2) }
                Text(chosen + fixed == 0 ? "Baz apprend quand tu tries. S'il se trompe de sujet, ouvre la pile et corrige-le."
                     : "Appris de toi : " + [chosen > 0 ? Fmt.items(chosen, "choix", "choix") : nil, fixed > 0 ? Fmt.items(fixed, "photo corrigée", "photos corrigées") : nil].compactMap { $0 }.joined(separator: ", ") + ".")
                    .font(.footnote).foregroundStyle(.triText2)
            }
            .padding(.horizontal, TriTheme.margin)
        }
        .padding(.bottom, 30)
    }

    private var ideas: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Self.ideas, id: \.self) { w in
                    Button(w) { ask(w) }.font(.subheadline.weight(.semibold)).buttonStyle(PressStyle()).foregroundStyle(TriTheme.text)
                        .padding(.horizontal, 16).frame(minHeight: 44).background(TriTheme.surface2, in: Capsule())
                }
            }
        }
        .scrollClipDisabled()
    }

    @ViewBuilder private func section(_ title: String, _ piles: [TopicPile], _ detail: String? = nil) -> some View {
        if !piles.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                TriSectionHeader(title: title, subtitle: detail)
                LazyVGrid(columns: Self.columns, spacing: 12) {
                    ForEach(wide.contains(title) ? piles : Array(piles.prefix(8))) { p in TopicTile(pile: p) { pick = Pick(title: p.topic.title, items: lib.kin(p.topic), topic: p.topic) } }
                }
                if piles.count > 8, !wide.contains(title) { TriSecondaryButton(title: "Voir les \(piles.count)") { withAnimation(.snappy) { _ = wide.insert(title) } }.accessibilityLabel("Tout voir : \(title)") }
            }
        }
    }
}

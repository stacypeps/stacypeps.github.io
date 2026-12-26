import SwiftUI

// MARK: - Chercher : ce que l'IA a reconnu, et tout ce qu'on peut lui demander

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
            VStack(alignment: .leading, spacing: 6) {
                Color.clear.aspectRatio(1.25, contentMode: .fit)
                    .overlay {
                        HStack(spacing: 2) {
                            ForEach(pile.covers.prefix(pile.covers.count > 2 ? 3 : 1)) { c in
                                Color.clear.overlay(AssetImage(asset: c.asset, target: CGSize(width: 120, height: 150))).clipped()
                            }
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                Text(pile.topic.title).font(.subheadline.weight(.semibold)).foregroundStyle(TriTheme.text).lineLimit(2).multilineTextAlignment(.leading)
                Text("\(Fmt.count(pile.count)) · \(Fmt.size(pile.bytes))").font(.footnote).monospacedDigit().foregroundStyle(.triText2)
            }
            .frame(maxHeight: .infinity, alignment: .top).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
        .accessibilityLabel("Sujet : \(pile.topic.title), \(Fmt.items(pile.count)), \(Fmt.size(pile.bytes))")
    }
}

struct SearchTab: View {
    let analyze: () -> Void
    @Environment(Library.self) private var lib
    @State private var text = ""
    @State private var found: [MediaItem] = []
    @State private var understood: (words: [Int], others: [Int]) = ([], [])
    @State private var busy = false
    @State private var pick: Pick?
    private static let ideas = ["chien", "plage", "selfie", "voiture", "snapchat", "pizza", "bébé", "chaussures"]
    private static let columns = [GridItem(.flexible(), spacing: 14, alignment: .top), GridItem(.flexible(), spacing: 14, alignment: .top)]

    private var asked: Bool { !text.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                if lib.items.isEmpty { TriEmpty(title: "Galerie vide", text: "Prends quelques photos et reviens.", back: false) }
                else if asked { results } else { home }
            }
            .padding(.horizontal, TriTheme.margin).padding(.top, 8).padding(.bottom, 40)
        }
        .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: "Demande à Baz : chien, Snapchat…")
        .autocorrectionDisabled()
        .scrollDismissesKeyboard(.immediately)
        .task(id: text) { await search() }
        .sheet(item: $pick) { PickSheet(pick: $0) }
    }

    private func search() async {
        guard asked else { found = []; understood = ([], []); return }
        try? await Task.sleep(for: .milliseconds(200))
        guard !Task.isCancelled else { return }
        busy = true
        let q = text
        let r = await Task.detached(priority: .userInitiated) { () -> (([Int], [Int]), [String]) in
            Senses.shared.load()
            let u = Vocabulary.shared.understand(q)
            return (u, Senses.shared.search(u.words))
        }.value
        guard !Task.isCancelled else { return }
        understood = r.0; found = lib.open(r.1); busy = false
    }

    @ViewBuilder private var results: some View {
        if !understood.others.isEmpty {
            chips(understood.others.prefix(8).map { Vocabulary.shared.words[$0].names[0] })
        }
        if !found.isEmpty {
            let title = understood.words.map { Self.capital(Vocabulary.shared.words[$0].names[0]) }.joined(separator: " et ")
            VStack(alignment: .leading, spacing: 12) {
                Button { pick = Pick(title: title, items: found) } label: {
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(title).font(.title3.bold()).foregroundStyle(TriTheme.text)
                            Text("\(Fmt.items(found.count)), \(Fmt.size(found.reduce(0) { $0 + $1.size })). Les plus sûres d'abord.").font(.footnote).foregroundStyle(.triText2)
                        }
                        Spacer()
                        Text("Trier").font(.subheadline.weight(.semibold)).foregroundStyle(.triAccent)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle()).accessibilityLabel("Trier : \(title), \(Fmt.items(found.count))")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 3), spacing: 3) {
                    ForEach(found) { it in
                        Button { pick = Pick(title: title, items: found) } label: {
                            Color.clear.aspectRatio(1, contentMode: .fit).overlay(AssetImage(asset: it.asset, target: CGSize(width: 130, height: 130))).clipped().contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).accessibilityLabel("Photo du \(Fmt.date(it.date))")
                    }
                }
            }
        } else if busy { ProgressView().frame(maxWidth: .infinity).padding(.top, 40) }
        else {
            VStack(alignment: .leading, spacing: 8) {
                Text(understood.words.isEmpty ? "Je ne connais pas ce mot" : "Rien de sûr").font(.title3.bold())
                Text(understood.words.isEmpty ? "Essaie plus simple : un objet, un lieu, un animal, un plat, une app." : lib.workProgress == nil ? "Aucune photo à trier ne correspond. Tes favoris et ce que tu as déjà trié n'apparaissent pas." : "Baz regarde encore ta galerie, réessaie dans un instant.").font(.subheadline).foregroundStyle(.triText2)
            }
            chips(Self.ideas)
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
        chips(Self.ideas)
        BazHeader(report: analyze)
        if lib.workProgress == nil, let q = lib.question { BazQuestion(pile: q) { reply(q, $0) }.id(q.id).transition(.opacity) }
        section("Dans tes photos", photos)
        section("Captures et images d'écran", screens)
        section("Se ressemblent", Array(alike.prefix(20)), "Baz n'a pas de mot pour elles, mais elles vont ensemble.")
        if piles.isEmpty, lib.workProgress == nil { TriEmpty(title: "Rien à ranger", text: "Tout est trié, ou Baz n'a rien reconnu.", back: false) }
    }

    @ViewBuilder private func section(_ title: String, _ piles: [TopicPile], _ detail: String? = nil) -> some View {
        if !piles.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                TriSectionHeader(title: title, subtitle: detail)
                LazyVGrid(columns: Self.columns, spacing: 20) {
                    ForEach(piles) { p in TopicTile(pile: p) { pick = Pick(title: p.topic.title, items: lib.kin(p.topic), topic: p.topic) } }
                }
            }
        }
    }

    private func chips(_ words: [String]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(words, id: \.self) { w in
                    Button(Self.capital(w)) { text = w }.font(.subheadline).buttonStyle(.bordered).buttonBorderShape(.capsule).tint(TriTheme.text)
                }
            }
        }
        .scrollClipDisabled()
    }
    private static func capital(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }
}

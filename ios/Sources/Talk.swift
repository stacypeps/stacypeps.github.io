import SwiftUI
import Photos

// MARK: - Parler à Baz : une phrase normale, une réponse avec tes vraies photos, et un bouton pour agir

/// Ce que la phrase demande. Rien n'est deviné : une date, un poids, un genre de fichier, une demande connue, et le reste sert à chercher.
struct Ask: Equatable {
    enum Wish: Equatable { case space(Int64?), waste, twins, blurry, compress, bin, who, safe, thanks }
    enum Only: Equatable { case shots, videos }
    var wish: Wish?
    var year: Int?
    var month: Int?
    var only: Only?
    var heavy = false, old = false
    /// Les mots qui restent, à chercher dans les images
    var words = ""
    var filtered: Bool { year != nil || month != nil || only != nil || heavy || old }

    private static let months = ["janvier", "fevrier", "mars", "avril", "mai", "juin", "juillet", "aout", "septembre", "octobre", "novembre", "decembre"]
    private static let small: Set<String> = ["montre", "montrer", "affiche", "trouve", "trouver", "cherche", "chercher", "donne", "voir", "veux", "voudrais", "peux", "peut", "moi", "toi", "je", "tu", "il", "me", "te", "se", "mes", "mon", "ma", "tes", "les", "la", "le", "des", "de", "du", "un", "une", "au", "aux", "en", "dans", "sur", "sous", "avec", "et", "ou", "est", "sont", "ce", "ces", "cette", "que", "qui", "quoi", "quelles", "quels", "quelle", "quel", "toutes", "tous", "tout", "toute", "photo", "photos", "image", "images", "stp", "svp", "plait", "baz", "hey", "salut", "bonjour", "ai", "as", "ya", "y", "a", "l", "d", "j", "s", "t", "m", "c", "qu", "n", "ne", "pas", "pour", "datant", "prises", "pris", "annee", "derniere", "dernier", "fait", "faire", "trie", "trier", "vieux", "vieilles", "vieille", "anciennes", "anciens", "ancienne", "lourd", "lourde", "lourds", "lourdes", "grosses", "gros", "plus", "mois"]

    init(_ text: String, now: Date = Date()) {
        let q = Vocabulary.plain(text), all = q.split { !$0.isLetter && !$0.isNumber && $0 != "," && $0 != "." }.map(String.init)
        let tokens = q.split { !$0.isLetter && !$0.isNumber }.map(String.init), has = { (l: [String]) in tokens.contains { t in l.contains { t.hasPrefix($0) } } }
        let this = Calendar.current.component(.year, from: now)
        year = tokens.compactMap { Int($0) }.first { (1990...this).contains($0) } ?? (q.contains("annee derniere") ? this - 1 : q.contains("cette annee") ? this : nil)
        month = Self.months.firstIndex { tokens.contains($0) }.map { $0 + 1 }
        if has(["capture", "screen"]) { only = .shots } else if has(["video", "film"]) { only = .videos }
        heavy = has(["lourd", "gros"]); old = has(["vieux", "vieil", "ancien"])
        // « 5 go », « 2,5 gigas »
        var bytes: Int64?
        let joined = all.joined(separator: " ")
        if let r = joined.range(of: #"(\d+([.,]\d+)?) ?(go|giga|gigas|gb|mo|mb)\b"#, options: .regularExpression) {
            let hit = joined[r], n = Double(hit.prefix { $0.isNumber || $0 == "," || $0 == "." }.replacingOccurrences(of: ",", with: ".")) ?? 0
            bytes = Int64(n * (hit.contains("m") ? 1_000_000 : 1_000_000_000))
        }
        let left = tokens.filter { t in !Self.small.contains(t) && Int(t) == nil && !Self.months.contains(t) && !["capture", "screen", "video", "film"].contains { t.hasPrefix($0) } }
        words = left.joined(separator: " ")
        if let bytes, bytes > 0 { wish = .space(bytes) }
        else if has(["double", "doublon", "identique", "pareil", "copies"]) { wish = .twins }
        else if has(["floue", "flou", "rate"]) { wish = .blurry }
        else if has(["compress", "allege"]) { wish = .compress }
        else if has(["corbeille", "poubelle"]) { wish = .bin }
        else if has(["inutile", "supprim", "jeter", "jette", "nettoie", "nettoyer", "menage", "sert"]) { wish = .waste }
        else if has(["place", "espace", "stockage", "libere", "giga", "sature", "plein"]) { wish = .space(nil) }
        else if has(["internet", "prive", "envoi", "envoy", "securi", "donnees"]) { wish = .safe }
        else if q.contains("qui es") || q.contains("t'es qui") || q.contains("tu es qui") || has(["ia"]) && left.count <= 2 { wish = .who }
        else if has(["merci"]) { wish = .thanks }
    }
    /// La phrase demande un tri de dates ou de fichiers, pas un sujet
    func keeps(_ it: MediaItem, _ cal: Calendar, _ limit: Date) -> Bool {
        if only == .shots, !it.isScreenshot { return false }
        if only == .videos, !it.isVideo { return false }
        if old, it.date > limit { return false }
        if year != nil || month != nil {
            let d = cal.dateComponents([.year, .month], from: it.date)
            if let year, d.year != year { return false }
            if let month, d.month != month { return false }
        }
        return true
    }
}

/// Une réponse de Baz : ce qu'il dit, ce qu'il montre, ce qu'on peut faire
struct Reply {
    enum Act { case pick(Pick), advice(Advice), report, goal, bin, say(String) }
    struct Choice: Identifiable { let title: String; let act: Act; var id: String { title } }
    var text: String
    var shows: [MediaItem] = []
    var choices: [Choice] = []
}

extension Library {
    /// Baz répond avec ce qu'il sait vraiment. S'il ne sait pas, il le dit.
    func reply(to text: String) async -> Reply {
        let a = Ask(text), advice = home.advice, wait = working ? " Je regarde encore, il y en aura peut-être plus." : ""
        func first(_ ids: String...) -> Advice? { ids.lazy.compactMap { id in advice.first { $0.id == id } }.first }
        func low(_ t: String) -> String { t.prefix(1).lowercased() + t.dropFirst() }
        func about(_ l: Advice?, _ none: String) -> Reply {
            guard let l else { return Reply(text: none + wait, choices: [.init(title: "Autre chose à jeter ?", act: .say("Quoi jeter ?"))]) }
            return Reply(text: "J'en ai trouvé \(Fmt.count(l.items.count)), pour \(Fmt.size(l.gain)). \(l.title) : \(low(l.detail)).\(wait)", shows: l.items, choices: [.init(title: "Regarder", act: .advice(l))])
        }
        switch a.wish {
        case .space(let need?):
            let steps = plan(need: need), got = steps.reduce(Int64(0)) { $0 + $1.gain }
            guard !steps.isEmpty else { return Reply(text: "Je n'ai rien trouvé à alléger pour l'instant.\(wait)") }
            let how = steps.prefix(3).map { "\(low($0.title)) (\(Fmt.size($0.gain)))" }.joined(separator: ", puis ")
            UserDefaults.standard.set(Int(need), forKey: "goalBytes"); UserDefaults.standard.set(Int(netFreed), forKey: "goalBase")
            return Reply(text: (got >= need ? "\(Fmt.size(need)), c'est faisable. Je ferais dans cet ordre : " : "Je n'arrive qu'à environ \(Fmt.size(got)), même en faisant tout : ") + how + (steps.count > 3 ? ", et la suite dans le plan." : "."),
                         shows: Array(steps.flatMap(\.items).prefix(6)), choices: [.init(title: "Voir le plan", act: .goal)])
        case .space(nil), .waste:
            guard let top = advice.first else { return Reply(text: "Rien d'inutile trouvé pour l'instant.\(wait)") }
            return Reply(text: "Le plus gros morceau : \(low(top.title)), \(Fmt.size(top.gain)). En tout, il y a \(Fmt.size(home.potential)) à regarder.\(wait)", shows: top.items,
                         choices: [.init(title: "Commencer par là", act: .advice(top)), .init(title: "Voir tout le bilan", act: .report)])
        case .twins: return about(first("dup", "copy", "sim", "burst"), "Je n'ai pas trouvé de doublons.")
        case .blurry: return about(a.only == .videos ? first("video") : first("blur", "video"), "Je n'ai pas trouvé de photos ratées.")
        case .compress: return about(first("compress"), "Aucune vidéo ne vaut le coup d'être compressée.")
        case .bin:
            return Reply(text: binCount == 0 ? "Ta corbeille est vide." : "\(Fmt.items(binCount)) dans la corbeille, \(Fmt.size(binBytes)). La place se libère quand tu la vides.", shows: binItems, choices: binCount == 0 ? [] : [.init(title: "Ouvrir la corbeille", act: .bin)])
        case .who: return Reply(text: "Je suis Baz, l'IA de Bazarde. Je reconnais ce qu'il y a sur tes photos, je repère ce qui ne sert plus et j'apprends de tes choix. Je propose, tu décides.", choices: [.init(title: "Tu envoies mes photos ?", act: .say("Tu envoies mes photos ?"))])
        case .safe: return Reply(text: "Non, jamais. Je tourne dans ton iPhone, sans internet. Tes photos n'en sortent pas.")
        case .thanks: return Reply(text: "Avec plaisir. On continue ?", choices: [.init(title: "Quoi jeter ?", act: .say("Quoi jeter ?"))])
        case nil: return await find(a, wait)
        }
    }

    private func find(_ a: Ask, _ wait: String) async -> Reply {
        let left = items.filter(isOpen), byId = Dictionary(left.map { ($0.id, $0) }, uniquingKeysWith: { x, _ in x }), limit = Self.threeYearsAgo
        let (title, known, found) = await Task.detached(priority: .userInitiated) { () -> (String, Bool, [MediaItem]) in
            var pool = left, names: [String] = []
            if !a.words.isEmpty {
                Senses.shared.load()
                let u = Vocabulary.shared.understand(a.words).words
                guard !u.isEmpty else { return ("", false, []) }
                names = u.map { Vocabulary.shared.words[$0].names[0] }
                pool = Senses.shared.search(u).compactMap { byId[$0] }
            } else if !a.filtered { return ("", false, []) }
            let cal = Calendar.current
            var l = pool.filter { a.keeps($0, cal, limit) }
            if a.heavy { l.sort { $0.size > $1.size }; if a.words.isEmpty { l = Array(l.prefix(50)) } }
            var t = names.joined(separator: " et ")
            if let o = a.only { t = (o == .shots ? "captures " : "vidéos ") + t }
            if t.isEmpty { t = "photos" }
            if a.heavy { t += " les plus lourdes" }
            if a.old { t += " de plus de 3 ans" }
            if let m = a.month { t += " " + cal.monthSymbols[m - 1] }
            if let y = a.year { t += " \(y)" }
            t = t.split(separator: " ").joined(separator: " ")
            return (t.prefix(1).uppercased() + t.dropFirst(), true, l)
        }.value
        guard known else { return Reply(text: "Je ne connais pas ce mot. Essaie un objet, un lieu, un animal, un plat, une app, une année ou un poids comme « 5 Go ».") }
        guard !found.isEmpty else { return Reply(text: "Rien de sûr pour « \(title) ». Je ne montre pas tes favoris ni ce que tu as déjà trié.\(wait)") }
        return Reply(text: "J'en ai \(a.heavy ? "sorti" : "trouvé") \(Fmt.count(found.count)), pour \(Fmt.size(found.reduce(0) { $0 + $1.size })).\(a.words.isEmpty || a.heavy ? "" : " Les plus sûres d'abord.")\(wait)",
                     shows: found, choices: [.init(title: "Trier : \(title)", act: .pick(Pick(title: title, items: found)))])
    }
}

// MARK: - Baz vivant

/// La couleur de Baz : un soleil qui bouge tout seul derrière lui. Des dégradés simples, sans flou à recalculer.
struct BazSky: View {
    @State private var on = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                BazLight.sun
                blob(Color(red: 1, green: 0.33, blue: 0.42), w * 1.5).position(x: on ? w * 0.05 : w * 0.5, y: h * (on ? 1.02 : 1.08))
                blob(Color(red: 1, green: 0.55, blue: 0.1), w * 1.3).position(x: on ? w * 0.75 : w * 1.05, y: h * (on ? 0.5 : 0.85))
                blob(Color(red: 1, green: 0.55, blue: 0.85), w * 1.1).position(x: on ? w * 1.05 : w * 0.7, y: h * (on ? 1.05 : 0.95))
                blob(Color(red: 1, green: 0.97, blue: 0.6), w * 0.9).position(x: on ? w * 0.4 : w * 0.1, y: h * (on ? 0.35 : 0.6))
            }
        }
        .drawingGroup()
        .onAppear { if !reduceMotion { withAnimation(.easeInOut(duration: 5).repeatForever(autoreverses: true)) { on = true } } }
        .accessibilityHidden(true)
    }
    private func blob(_ c: Color, _ d: CGFloat) -> some View {
        RadialGradient(colors: [c, c.opacity(0.6), c.opacity(0)], center: .center, startRadius: 0, endRadius: d / 2).frame(width: d, height: d)
    }
}

/// Baz au repos mâchouille de temps en temps ; il parle quand il écrit ; il croque quand on le touche
struct BazAlive: View {
    var size: CGFloat = 132
    var color = Color(white: 0.07)
    let talking: Bool
    var bite = 0
    @State private var angle = 14.0
    @State private var sway = false
    @State private var squash = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        BazFace(angle: angle).fill(color).frame(width: size, height: size)
            .scaleEffect(x: squash ? 1.12 : 1, y: squash ? 0.86 : 1, anchor: .bottom)
            .rotationEffect(.degrees(sway ? 3 : -3), anchor: .bottom)
            .task(id: talking) {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.9).repeatForever(autoreverses: true)) { sway = true }
                while !Task.isCancelled {
                    if talking { await move(.random(in: 20...34), 0.09); await move(6, 0.09) }
                    else {
                        try? await Task.sleep(for: .seconds(.random(in: 1.8...3.6)))
                        await move(30, 0.14); await move(4, 0.1); await move(20, 0.1); await move(14, 0.16)
                    }
                }
            }
            .onChange(of: bite) {
                guard !reduceMotion else { return }
                Task {
                    await move(46, 0.12)
                    withAnimation(.easeIn(duration: 0.07)) { angle = 0; squash = true }
                    try? await Task.sleep(for: .milliseconds(90))
                    withAnimation(.spring(duration: 0.4, bounce: 0.55)) { angle = 14; squash = false }
                }
            }
            .accessibilityHidden(true)
    }
    private func move(_ a: Double, _ t: Double) async {
        guard !Task.isCancelled else { return }
        withAnimation(.easeInOut(duration: t)) { angle = a }
        try? await Task.sleep(for: .seconds(t))
    }
}

/// Un texte qui s'écrit mot à mot. La place est prise d'avance : rien ne saute autour.
struct Spoken: View {
    let text: String
    var speaks: (Bool) -> Void = { _ in }
    @State private var shown = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        let words = text.replacingOccurrences(of: #"(?<=\d) (?=\S)| (?=[:?!»])|(?<=«) "#, with: "\u{a0}", options: .regularExpression).split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        words.enumerated().reduce(Text("")) { t, w in
            let part = Text((w.offset == 0 ? "" : " ") + w.element)
            return t + (w.offset < shown ? part : part.foregroundColor(.clear))
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement().accessibilityLabel(text)
        .task(id: text) {
            guard !reduceMotion else { shown = words.count; return }
            shown = 0; speaks(true)
            // Jamais plus d'une seconde et demie : la réponse est déjà prête
            let pause = min(0.055, 1.5 / Double(max(words.count, 1)))
            for i in 1...max(words.count, 1) {
                try? await Task.sleep(for: .seconds(pause))
                if Task.isCancelled { break }
                withAnimation(.easeOut(duration: 0.18)) { shown = i }
            }
            shown = words.count; speaks(false)
        }
    }
}

/// Baz t'accueille : il dit ce qu'il a trouvé, une chose à la fois, avec le bouton qui va avec
struct BazHero: View {
    let act: (Reply.Act) -> Void
    /// Vrai tant que le jaune est sous l'en-tête
    let bright: (Bool) -> Void
    @Environment(Library.self) private var lib
    @AppStorage("bazMet") private var met = false
    @State private var turn = 0
    @State private var bite = 0
    @State private var talking = false
    private struct Line { let text: String; var choice: Reply.Choice? = nil }

    private var lines: [Line] {
        let h = lib.home, top = h.topics.filter { !$0.topic.isAlike }
        var l: [Line] = []
        if lib.working { l.append(Line(text: "Je suis en train de regarder tes photos.", choice: .init(title: "Regarde-moi travailler", act: .report))) }
        else if h.potential > 0 { l.append(Line(text: "\(met ? "" : "Salut, moi c'est Baz. ")J'ai trouvé \(Fmt.size(h.potential)) à regarder dans ta galerie.", choice: .init(title: "Voir mon bilan", act: .report))) }
        else { l.append(Line(text: "Ta galerie est propre. Bien joué.", choice: .init(title: "Voir mon bilan", act: .report))) }
        if let a = h.advice.first { l.append(Line(text: "Commence par ça : \(a.title.prefix(1).lowercased() + a.title.dropFirst()). \(Fmt.items(a.items.count)), \(Fmt.size(a.gain)).", choice: .init(title: "Montre-moi", act: .advice(a)))) }
        if let t = top.first { l.append(Line(text: "J'ai reconnu \(top.count) sujets chez toi. Le plus présent : « \(t.topic.title) », \(Fmt.items(t.count)).", choice: .init(title: "Voir « \(t.topic.title) »", act: .pick(Pick(title: t.topic.title, items: lib.kin(t.topic), topic: t.topic))))) }
        if Taste.shared.count > 0 { l.append(Line(text: "Tu m'as déjà appris \(Fmt.items(Taste.shared.count, "choix", "choix")). Plus tu tries, mieux je devine.")) }
        l.append(Line(text: "Je suis une IA, et je vis dans ton iPhone. Tes photos n'en sortent jamais."))
        return l
    }

    var body: some View {
        let all = lines, line = all[turn % all.count]
        VStack(spacing: 18) {
            Button(action: next) { BazAlive(size: 148, talking: talking, bite: bite) }
                .buttonStyle(.plain).accessibilityLabel("Baz").accessibilityHint("Touche pour qu'il dise autre chose")
            Spoken(text: line.text) { talking = $0 }
                .font(.title2.bold()).multilineTextAlignment(.center).frame(maxWidth: .infinity, minHeight: 92, alignment: .top)
            HStack(spacing: 10) {
                if let c = line.choice {
                    Button { bite += 1; act(c.act) } label: { Text(c.title).foregroundStyle(BazLight.sun).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 20).frame(minHeight: 48).background(Color(white: 0.07), in: Capsule()) }
                }
                Button(action: next) { Text("Et sinon ?").padding(.horizontal, 18).frame(minHeight: 48).background(.white.opacity(0.45), in: Capsule()) }
            }
            .font(.headline).buttonStyle(PressStyle())
            if lib.working { WorkNote(ink: Color(white: 0.07)) }
        }
        .foregroundStyle(Color(white: 0.07))
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.horizontal, TriTheme.margin).padding(.top, 6).padding(.bottom, 26)
        .background { UnevenRoundedRectangle(bottomLeadingRadius: 36, bottomTrailingRadius: 36, style: .continuous).fill(.clear).overlay { BazSky() }.clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 36, bottomTrailingRadius: 36, style: .continuous)).padding(.top, -420) }
        .background { GeometryReader { g in let on = g.frame(in: .global).maxY > 100; Color.clear.onAppear { bright(on) }.onChange(of: on) { bright(on) } } }
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.8), trigger: bite)
        .onDisappear { met = true; bright(false) }
    }
    private func next() { bite += 1; turn += 1 }
}

// MARK: - La discussion

struct Exchange: Identifiable { let id = UUID(); let said: String; var reply: Reply? }

struct ExchangeRow: View {
    let one: Exchange
    let act: (Reply.Act) -> Void
    @State private var talking = false
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(one.said).foregroundStyle(Color(white: 0.07)).padding(.horizontal, 16).padding(.vertical, 10)
                .background(LinearGradient(colors: [BazLight.sun, .orange], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .frame(maxWidth: .infinity, alignment: .trailing).padding(.leading, 60)
            HStack(alignment: .top, spacing: 12) {
                BazAlive(size: 34, color: TriTheme.accent, talking: talking || one.reply == nil)
                if let r = one.reply { answer(r).transition(.opacity) }
            }
        }
        .animation(.snappy, value: one.reply == nil)
    }
    private func answer(_ r: Reply) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Spoken(text: r.text) { talking = $0 }.font(.body.weight(.medium)).padding(.top, 5)
            if !r.shows.isEmpty {
                let more = r.shows.count - 6
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 3), spacing: 4) {
                    ForEach(Array(r.shows.prefix(6).enumerated()), id: \.element.id) { i, it in
                        Color.clear.aspectRatio(1, contentMode: .fit).overlay(AssetImage(asset: it.asset, target: CGSize(width: 130, height: 130))).clipped()
                            .overlay { if i == 5, more > 0 { Color.black.opacity(0.5).overlay(Text("+\(Fmt.count(more))").font(.headline).foregroundStyle(.white)) } }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous)).contentShape(Rectangle())
                .onTapGesture { if let c = r.choices.first { act(c.act) } }.accessibilityHidden(true)
            }
            ForEach(Array(r.choices.enumerated()), id: \.element.id) { i, c in
                if i == 0, !r.shows.isEmpty { TriPrimaryButton(title: c.title) { act(c.act) } } else { TriSecondaryButton(title: c.title) { act(c.act) } }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Le champ pour lui parler, toujours sous le pouce
struct BazField: View {
    let send: (String) -> Void
    @State private var text = ""
    @FocusState private var on: Bool
    private var ready: Bool { !text.trimmingCharacters(in: .whitespaces).isEmpty }
    var body: some View {
        HStack(spacing: 8) {
            TextField("Demande à Baz", text: $text).focused($on).submitLabel(.send).autocorrectionDisabled().onSubmit(go).frame(minHeight: 50)
            Button(action: go) {
                Image(systemName: "arrow.up").font(.headline).foregroundStyle(Color(white: 0.07)).frame(width: 38, height: 38)
                    .background(BazLight.sun, in: Circle()).opacity(ready ? 1 : 0.35)
            }
            .disabled(!ready).accessibilityLabel("Envoyer")
        }
        .padding(.leading, 20).padding(.trailing, 6)
        .background(TriTheme.surface2, in: Capsule())
        .overlay { Capsule().strokeBorder(AngularGradient(colors: [BazLight.sun, .orange, Color(red: 1, green: 0.33, blue: 0.42), Color(red: 1, green: 0.55, blue: 0.85), BazLight.sun], center: .center), lineWidth: on ? 3 : 2) }
        .animation(.snappy, value: on)
        .padding(.horizontal, TriTheme.margin).padding(.bottom, 8).padding(.top, 20)
        .background { LinearGradient(colors: [TriTheme.background.opacity(0), TriTheme.background], startPoint: .top, endPoint: .center).allowsHitTesting(false).ignoresSafeArea() }
    }
    private func go() { guard ready else { return }; let t = text; text = ""; on = false; send(t) }
}

#if DEBUG
extension Ask {
    /// Des phrases comme on les écrit vraiment
    static func check() -> [String] {
        let now = DateComponents(calendar: .current, year: 2026, month: 12, day: 27).date!
        let all: [(String, Wish?, Int?, Int?, Only?, String)] = [
            ("libère moi 5 go stp", .space(5_000_000_000), nil, nil, nil, "libere"), ("jai besoin de 2,5 gigas", .space(2_500_000_000), nil, nil, nil, ""), ("500 mo", .space(500_000_000), nil, nil, nil, ""),
            ("montre-moi mes photos de chien de 2023", nil, 2023, nil, nil, "chien"), ("la plage en août 2024", nil, 2024, 8, nil, "plage"), ("mes captures snapchat", nil, nil, nil, .shots, "snapchat"),
            ("vidéos les plus lourdes", nil, nil, nil, .videos, ""), ("photos de l'année dernière", nil, 2025, nil, nil, ""), ("mes photos floues", .blurry, nil, nil, nil, ""), ("j'ai des doublons ?", .twins, nil, nil, nil, ""),
            ("quoi jeter ?", .waste, nil, nil, nil, ""), ("mon tel est plein", .space(nil), nil, nil, nil, ""), ("t'es qui", .who, nil, nil, nil, ""), ("tu envoies mes photos ?", .safe, nil, nil, nil, ""), ("coucher de soleil", nil, nil, nil, nil, "coucher soleil"), ("pizza", nil, nil, nil, nil, "pizza")]
        return all.map { t, w, y, m, o, left in
            let a = Ask(t, now: now), ok = a.wish == w && a.year == y && a.month == m && a.only == o && (w != nil || a.words == left)
            return "\(ok ? "ok" : "RATE") phrase : \(t)" + (ok ? "" : " -> \(a)")
        }
    }
}
#endif

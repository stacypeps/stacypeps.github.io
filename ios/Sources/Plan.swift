import SwiftUI
import Photos

// MARK: - Objectif : « j'ai besoin de 5 Go », Tri propose le plan qui touche le moins de souvenirs

struct PlanStep: Identifiable {
    enum Kind: String { case duplicates, compress, live, bursts, recordings, screenshots, blurry, heavy }
    let kind: Kind
    let items: [MediaItem]
    let gain: Int64
    var id: String { kind.rawValue }

    var title: String {
        switch kind {
        case .duplicates: return "Retirer les doublons exacts"
        case .compress: return "Compresser des vidéos"
        case .live: return "Garder l'image des Live Photos"
        case .bursts: return "Alléger les rafales"
        case .recordings: return "Revoir les enregistrements d'écran"
        case .screenshots: return "Revoir les captures d'écran"
        case .blurry: return "Revoir ce qui semble raté"
        case .heavy: return "Trier les plus lourds"
        }
    }
    var note: String {
        switch kind {
        case .duplicates: return "Aucun souvenir perdu, une copie reste"
        case .compress: return "Tu gardes toutes les vidéos, en plus léger"
        case .live: return "La photo reste intacte, son petit film disparaît"
        case .bursts: return "La photo choisie de chaque rafale reste"
        default: return "Tu décides pour chacun"
        }
    }
    /// Du moins douloureux au plus douloureux ; on s'arrête dès que le but est atteint.
    static func plan(need: Int64, items: [MediaItem], marks: Marks, compressed: Set<String>) -> [PlanStep] {
        var left = need, used = Set<String>(), steps: [PlanStep] = []
        func add(_ kind: Kind, _ pool: [MediaItem], gain: (MediaItem) -> Int64) {
            guard left > 0 else { return }
            var picked: [MediaItem] = [], sum: Int64 = 0
            let ranked = pool.filter { !used.contains($0.id) }.map { ($0, gain($0)) }.filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }
            for (it, g) in ranked where left > 0 { picked.append(it); used.insert(it.id); sum += g; left -= g }
            if !picked.isEmpty { steps.append(PlanStep(kind: kind, items: picked, gain: sum)) }
        }
        add(.duplicates, items.filter { marks.duplicateExtras.contains($0.id) }) { $0.size }
        add(.compress, items.filter { Compressor.worthIt($0, done: compressed) }) { $0.size - Compressor.estimate($0) }
        add(.live, items) { $0.motion }
        add(.bursts, items.filter { marks.burstExtras.contains($0.id) }) { $0.size }
        add(.blurry, items.filter { marks.blurry.contains($0.id) || marks.failedVideos.contains($0.id) }) { $0.size }
        add(.recordings, items.filter(\.isScreenRecording)) { $0.size }
        add(.screenshots, items.filter(\.isScreenshot)) { $0.size }
        add(.heavy, items) { $0.size }
        return steps
    }
}

enum DeviceSpace {
    /// Espace que l'iPhone peut encore offrir (iOS y compte ce qu'il sait vider tout seul)
    static var free: Int64? {
        try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage
    }
}

struct GoalView: View {
    @Environment(Library.self) private var lib
    @Environment(\.dismiss) private var dismiss
    @AppStorage("goalBytes") private var goal = 0
    @AppStorage("goalBase") private var base = 0
    @State private var steps: [PlanStep] = []
    @State private var session: SortSource?
    @State private var studio: PlanStep?
    @State private var lives: PlanStep?
    @State private var showBin = false
    private static let choices = [1, 2, 5, 10, 20, 50].map { $0 * 1_000_000_000 }

    /// Vraiment supprimé depuis le choix de l'objectif
    private var freed: Int64 { max(0, lib.netFreed - Int64(base)) }
    /// Avec ce qui attend dans la corbeille de Tri : sert à calculer ce qui manque
    private var done: Int64 { max(0, freed + lib.binNetBytes) }
    /// Éléments que le plan te demande de revoir (ni doublon, ni vidéo que tu gardes en plus léger)
    private var touched: Int { steps.filter { ![.duplicates, .compress, .live].contains($0.kind) }.reduce(0) { $0 + $1.items.count } }
    private var reachable: Int64 { done + steps.reduce(0) { $0 + $1.gain } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Combien de place veux-tu ?").font(.title2.bold())
                    if let free = DeviceSpace.free {
                        Text("Ton iPhone a environ \(Fmt.size(free)) de libre.").font(.subheadline).foregroundStyle(.triText2)
                    }
                    Picker("Objectif", selection: Binding(get: { goal }, set: { choose($0) })) {
                        ForEach(Self.choices, id: \.self) { Text("\($0 / 1_000_000_000) Go").tag($0) }
                    }
                    .pickerStyle(.segmented)
                    if goal > 0 { plan } else {
                        Text("Choisis un chiffre. Bazarde te propose le plan qui touche le moins de souvenirs : les copies identiques d'abord, puis les vidéos à alléger, et tes photos en dernier.")
                            .font(.subheadline).foregroundStyle(.triText2)
                    }
                }
                .padding(TriTheme.margin)
            }
            .background(TableBackground())
            .navigationTitle("Objectif").navigationBarTitleDisplayMode(.inline)
            .toolbar { TriClose { dismiss() } }
        }
        .onAppear(perform: refresh)
        .fullScreenCover(item: $session, onDismiss: refresh) { SwipeSession(source: $0) }
        .fullScreenCover(item: $studio, onDismiss: refresh) { s in CompressAllView(preselected: Set(s.items.map(\.id))) }
        .fullScreenCover(item: $lives, onDismiss: refresh) { s in LiveView(preselected: Set(s.items.map(\.id))) }
        .sheet(isPresented: $showBin, onDismiss: refresh) { BinView() }
    }

    private func choose(_ g: Int) {
        UISelectionFeedbackGenerator().selectionChanged()
        if goal != g { base = Int(lib.netFreed) }
        withAnimation(.snappy) { goal = g }
        refresh()
    }

    @ViewBuilder private var plan: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(freed >= Int64(goal) ? "Objectif atteint" : "\(Fmt.size(freed)) sur \(Fmt.size(Int64(goal)))")
                .font(.big(40))
                .contentTransition(.numericText())
            ProgressView(value: min(Double(freed), Double(goal)), total: Double(max(goal, 1))).accessibilityHidden(true)
            if lib.binCount > 0 {
                Text("\(Fmt.size(lib.binNetBytes)) de plus t'attendent dans la corbeille de Bazarde : vide-la pour récupérer la place.").font(.footnote).foregroundStyle(.triText2)
                TriSecondaryButton(title: "Ouvrir la corbeille") { showBin = true }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .triBlock()
        if done < Int64(goal) {
            TriSectionHeader(title: "Le plan", subtitle: reachable >= Int64(goal)
                ? "Dans cet ordre, tu touches le moins de souvenirs possible. Gains estimés."
                : "Même en faisant tout, ta galerie ne donnerait qu'environ \(Fmt.size(reachable)). Gains estimés.")
            Text(touched == 0 ? "Aucun souvenir à sacrifier." : "\(Fmt.items(touched)) à revoir, tu décides pour chacun.").font(.subheadline.weight(.semibold))
            ForEach(Array(steps.enumerated()), id: \.element.id) { i, s in row(i + 1, s) }
        }
    }

    private func row(_ n: Int, _ s: PlanStep) -> some View {
        Button { open(s) } label: {
            VStack(alignment: .leading, spacing: 10) {
                Rule()
                HStack(alignment: .top, spacing: 14) {
                    Text("\(n)").font(.headline).foregroundStyle(.triText2).frame(width: 18, alignment: .leading)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(s.title).font(.headline).multilineTextAlignment(.leading)
                        Text("\(Fmt.items(s.items.count)). \(s.note).").font(.footnote).foregroundStyle(.triText2).multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                    Text("≈ \(Fmt.size(s.gain))").font(.subheadline).monospacedDigit().foregroundStyle(.triText2).fixedSize()
                }
                Color.clear.frame(height: 64).overlay(alignment: .leading) { FilmStrip(items: Array(s.items.prefix(8)), height: 64).allowsHitTesting(false) }
            }
            .foregroundStyle(TriTheme.text).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
    }

    private func open(_ s: PlanStep) {
        if s.kind == .compress { studio = s } else if s.kind == .live { lives = s } else { session = .list(title: s.title, items: s.items) }
    }

    private func refresh() {
        guard goal > 0 else { return }
        steps = lib.plan(need: Int64(goal) - done)
    }
}

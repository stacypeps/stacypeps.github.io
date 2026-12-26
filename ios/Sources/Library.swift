import Foundation
import Photos
import Vision
import UIKit
import SwiftUI
import CryptoKit

// MARK: - Modèle

enum Decision: String, Codable { case keep, delete, favorite }

struct MediaItem: Identifiable, Hashable {
    let id: String
    let asset: PHAsset
    let size: Int64
    let filename: String
    /// Poids du petit film d'une Live Photo qu'on peut séparer sans rien perdre de l'image ; 0 sinon
    var motion: Int64 = 0

    var isVideo: Bool { asset.mediaType == .video }
    var date: Date { asset.creationDate ?? .distantPast }
    var isScreenshot: Bool { asset.mediaSubtypes.contains(.photoScreenshot) }
    var isLive: Bool { asset.mediaSubtypes.contains(.photoLive) }
    var isScreenRecording: Bool {
        guard isVideo else { return false }
        let n = filename.lowercased()
        return n.hasPrefix("rpreplay") || n.contains("screenrecording") || n.contains("screen recording")
    }
    /// Un ralenti ou une Live Photo ne compte pas : seules les vraies vidéos de moins de 3 s
    var isShortVideo: Bool { isVideo && duration > 0 && duration < 3 && !isScreenRecording }
    /// Ralenti ou cinématique : une copie fige l'effet
    var losesEffect: Bool { asset.mediaSubtypes.contains(.videoHighFrameRate) || asset.mediaSubtypes.contains(.videoCinematic) }
    var isProtected: Bool { asset.isCherished }
    var duration: TimeInterval { asset.duration }
    var resolution: String { "\(asset.pixelWidth) × \(asset.pixelHeight)" }

    static func == (a: MediaItem, b: MediaItem) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

enum Category: String, CaseIterable, Identifiable {
    case later, heaviest, videos, live, duplicates, bursts, similar, copies, scenes, blurry, failedVideos, screenshots, saved, memes, notes, utility, screenRecordings, shortVideos, old, all
    var id: String { rawValue }

    var title: String {
        switch self {
        case .later: return "À revoir"
        case .heaviest: return "Les plus lourds"
        case .videos: return "Vidéos volumineuses"
        case .live: return "Live Photos"
        case .duplicates: return "Doublons exacts"
        case .copies: return "Copies en plus petit"
        case .saved: return "Images enregistrées"
        case .memes: return "Mèmes et images avec texte"
        case .notes: return "Prix et étiquettes"
        case .bursts: return "Rafales"
        case .similar: return "Photos similaires"
        case .scenes: return "Même scène, autre jour"
        case .blurry: return "Photos ratées"
        case .failedVideos: return "Vidéos ratées"
        case .screenshots: return "Captures d'écran"
        case .utility: return "Papiers et écrans"
        case .screenRecordings: return "Enregistrements d'écran"
        case .shortVideos: return "Vidéos très courtes"
        case .old: return "Plus de 3 ans"
        case .all: return "Toute la galerie"
        }
    }
    var subtitle: String {
        switch self {
        case .later: return "Ce que tu as mis de côté"
        case .heaviest: return "Les fichiers qui prennent le plus de place"
        case .videos: return "Les plus lourdes d'abord"
        case .live: return "Garde l'image, jette le petit film"
        case .duplicates: return "Copies identiques au fichier près, une est gardée"
        case .copies: return "Tu as la même en meilleure qualité"
        case .saved: return "Reçues dans une app ou téléchargées"
        case .memes: return "Blagues, citations, affiches, cartes de vœux"
        case .notes: return "Rayons, codes-barres, numéros de série, colis"
        case .bursts: return "Les photos non choisies de tes rafales"
        case .similar: return "Prises à la suite, à comparer"
        case .scenes: return "La même chose, photographiée à des moments différents"
        case .blurry: return "Floues, noires, vides ou un doigt devant, à vérifier"
        case .failedVideos: return "Noires, floues, cachées ou sans rien qui bouge"
        case .screenshots: return "Rangées par usage : codes, billets, colis, conversations"
        case .utility: return "Tickets, documents, tableaux, photos d'un écran"
        case .screenRecordings: return "Souvent très lourds"
        case .shortVideos: return "Moins de 3 secondes, peut-être lancées par erreur"
        case .old: return "Fais le tri dans tes souvenirs"
        case .all: return "De la plus récente à la plus ancienne"
        }
    }
    /// Catégories qui dépendent de l'analyse d'image (en arrière-plan)
    var needsAnalysis: Bool { self == .similar || self == .copies || self == .scenes || self == .blurry || self == .failedVideos || self == .utility || self == .memes || self == .notes }
}

final class HashBox: @unchecked Sendable {
    private var h = SHA256()
    private let lock = NSLock()
    func update(_ d: Data) { lock.lock(); h.update(data: d); lock.unlock() }
    func hex() -> String { lock.lock(); defer { lock.unlock() }; return h.finalize().map { String(format: "%02x", $0) }.joined() }
}

struct ExpressGroup: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let items: [MediaItem]
    let preselected: Bool
    /// Peut contenir des souvenirs ou des papiers utiles : rien n'est choisi d'avance
    /// Captures qui peuvent servir encore : banque, billets, cours, messages
    var delicate = false
    var careful: Bool { delicate || id == "saved" || id == "paper" || id == "taste" }
    var suggested: Set<String> { careful ? [] : Set(items.map(\.id)) }
    var bytes: Int64 { items.reduce(0) { $0 + $1.size } }
}

/// Une soirée, une sortie, un voyage
struct Moment: Identifiable, Hashable {
    let id: String
    let title: String
    let items: [MediaItem]
}

/// Ce que l'analyse a repéré
struct Marks {
    var later: Set<String> = []
    var duplicateExtras: Set<String> = []
    var burstExtras: Set<String> = []
    var similarExtras: Set<String> = []
    var scenes: Set<String> = []
    var blurry: Set<String> = []
    var failedVideos: Set<String> = []
    var utility: Set<String> = []
    /// Copies en plus petit d'une photo présente en meilleure qualité
    var copies: Set<String> = []
    /// Venues d'une app ou d'internet
    var saved: Set<String> = []
    var voidShots: Set<String> = []
    var memes: Set<String> = []
    var notes: Set<String> = []
    /// Ce que montre chaque photo reconnue
    var topics: [Topic: Set<String>] = [:]
    /// Papiers d'identité et cartes : jamais proposés
    var identity: Set<String> = []
    /// Sujets que tu jettes au moins 8 fois sur 10, ou que tu as dit jeter
    var disliked: Set<String> = []
    /// Genres que tu as dit garder : plus jamais proposés, sauf en double ou ratés
    var spared: Set<String> = []
    /// Photos dont le sujet principal est un objet, sans personne reconnue dessus
    var objects: Set<String> = []
    /// Genres sur lesquels tu as déjà répondu
    var answered: Set<String> = []
    var errorShots: Set<String> = []

    func matches(_ it: MediaItem, _ c: Category, old: Date) -> Bool {
        switch c {
        case .later: return later.contains(it.id)
        case .heaviest, .all: return true
        case .videos: return it.isVideo
        case .live: return it.motion > 0
        case .duplicates: return duplicateExtras.contains(it.id)
        case .copies: return copies.contains(it.id)
        case .saved: return saved.contains(it.id)
        case .memes: return memes.contains(it.id)
        case .notes: return notes.contains(it.id)
        case .bursts: return burstExtras.contains(it.id)
        case .similar: return similarExtras.contains(it.id)
        case .scenes: return scenes.contains(it.id)
        case .blurry: return blurry.contains(it.id)
        case .failedVideos: return failedVideos.contains(it.id)
        case .screenshots: return it.isScreenshot
        case .utility: return utility.contains(it.id)
        case .screenRecordings: return it.isScreenRecording
        case .shortVideos: return it.isShortVideo
        case .old: return it.date < old
        }
    }
}

/// Tous les chiffres de l'accueil, calculés en un seul passage sur la galerie
struct HomeStats {
    struct Tile { var count = 0; var bytes: Int64 = 0; var covers: [MediaItem] = [] }
    struct PendingMoment: Identifiable { let moment: Moment; let count: Int; let bytes: Int64; var id: String { moment.id } }
    var tiles: [Category: Tile] = [:]
    var photoCount = 0, videoCount = 0
    var photoBytes: Int64 = 0, videoBytes: Int64 = 0
    var potential: Int64 = 0
    var compressGain: Int64 = 0
    /// Conseils du plus rentable au moins rentable. Un élément n'est compté qu'une fois.
    var advice: [Advice] = []
    var moments: [PendingMoment] = []
    /// Photos à trier par sujet, les plus nombreuses d'abord
    var topics: [TopicPile] = []
    /// Le prochain genre d'images sur lequel l'IA a besoin de ton avis : le plus lourd, assez nombreux, et rien que des images dont elle ne sait pas encore quoi faire
    var question: TopicPile?
    var months: [Int: MonthStat] = [:]

    init() {}
    init(items: [MediaItem], decisions: [String: Decision], marks: Marks, moments all: [Moment], monthOf: [String: Int], compressed: Set<String>) {
        let old = Library.threeYearsAgo
        var pending: [String: Int64] = [:]
        for it in items {
            if it.isVideo { videoCount += 1; videoBytes += it.size } else { photoCount += 1; photoBytes += it.size }
            let open = decisions[it.id] == nil && !it.isProtected
            if let k = monthOf[it.id] {
                var m = months[k] ?? MonthStat(id: k)
                m.count += 1; m.bytes += it.size; if !open { m.done += 1 } else if m.covers.count < 8 { m.covers.append(it) }
                months[k] = m
            }
            guard open else { continue }
            pending[it.id] = it.size
            for c in Category.allCases where marks.matches(it, c, old: old) {
                var t = tiles[c] ?? Tile()
                t.count += 1; t.bytes += c == .live ? it.motion : it.size
                if t.covers.count < 8 { t.covers.append(it) }
                tiles[c] = t
            }
            compressGain += Compressor.worthIt(it, done: compressed) ? it.size - Compressor.estimate(it) : 0
        }
        // Les plus récentes d'abord ; un sujet vu une ou deux fois n'est pas une pile
        let rank = Dictionary(items.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { a, _ in a })
        func pile(_ t: Topic, _ ids: Set<String>) -> TopicPile {
            let at = ids.compactMap { pending[$0] == nil ? nil : rank[$0] }.sorted()
            return TopicPile(topic: t, count: at.count, bytes: at.reduce(0) { $0 + items[$1].size }, covers: at.prefix(3).map { items[$0] })
        }
        topics = marks.topics.map(pile).filter { $0.count >= 3 }.sorted { ($0.count, $1.id) > ($1.count, $0.id) }
        let settled = marks.spared.union(marks.disliked)
        question = topics.filter { $0.topic.canAsk && !marks.answered.contains($0.topic.title) }
            .map { pile($0.topic, marks.topics[$0.topic, default: []].subtracting(settled)) }
            .filter { $0.count >= Library.askFrom }.max { ($0.bytes, $1.id) < ($1.bytes, $0.id) }
        advice = Advice.all(items: items.filter { pending[$0.id] != nil }, marks: marks, compressed: compressed)
        potential = advice.reduce(0) { $0 + $1.gain }
        // La grande bande de l'accueil : les fichiers les plus lourds, du plus gros au plus petit
        tiles[.heaviest]?.covers = Array(items.filter { pending[$0.id] != nil }.sorted { $0.size > $1.size }.prefix(14))
        moments = Array(all.compactMap { m -> PendingMoment? in
            let left = m.items.compactMap { pending[$0.id] }
            return left.isEmpty ? nil : PendingMoment(moment: m, count: left.count, bytes: left.reduce(0, +))
        }.sorted { $0.bytes > $1.bytes }.prefix(20))
    }
}

struct YearStat: Identifiable {
    let id: Int
    let bytes: Int64
    let count: Int
}

/// Ce que l'on trie en swipant
enum SortSource: Identifiable, Hashable {
    case category(Category), moment(Moment), year(Int), month(Int), list(title: String, items: [MediaItem]), smart, sprint, pile(PileKind), topic(Topic)
    var id: String {
        switch self {
        case .category(let c): return c.rawValue
        case .moment(let m): return "m-" + m.id
        case .year(let y): return "y-\(y)"
        case .month(let m): return "mo-\(m)"
        case .list(let t, _): return "l-" + t
        case .smart: return "smart"
        case .sprint: return "sprint"
        case .pile(let k): return "p-" + k.rawValue
        case .topic(let f): return "t-" + f.id
        }
    }
    var title: String {
        switch self {
        case .category(let c): return c.title
        case .moment(let m): return m.title
        case .year(let y): return "Année \(y)"
        case .month(let m): return "\(MonthStat.name(m)) \(m / 12)"
        case .list(let t, _): return t
        case .smart: return "Tri intelligent"
        case .sprint: return "Tri de 60 secondes"
        case .pile(let k): return k.title
        case .topic(let f): return f.title
        }
    }
}

struct HistoryEntry: Codable, Identifiable {
    var id = UUID()
    let date: Date
    let count: Int
    let bytes: Int64
}

// MARK: - Bibliothèque

@MainActor
@Observable
final class Library {
    var status: PHAuthorizationStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    var items: [MediaItem] = [] { didSet { byId = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }); binCache = nil; itemsTurn += 1; homeChanged() } }
    @ObservationIgnored private var itemsTurn = 0
    @ObservationIgnored private var byId: [String: MediaItem] = [:]
    var scanning = false { didSet { note() } }
    /// Seules les dernières photos sont lues : on peut déjà trier, pas encore compter
    private(set) var partial = true { didSet { note() } }
    var scanProgress: Double = 0
    /// Où en est chaque partie de l'analyse
    private(set) var stages: [Stage: (done: Int, total: Int)] = [:] {
        didSet {
            if stages.isEmpty { workStart = nil; if !oldValue.isEmpty { finish() } } else if workStart == nil { workStart = Date() }
            note()
        }
    }
    @ObservationIgnored private var workStart: Date?
    /// Baz travaille-t-il ? Ne change que deux fois : un écran qui n'a pas besoin du pourcentage ne se redessine pas à chaque photo lue.
    private(set) var working = true
    private func note() { let on = workProgress != nil; if on != working { working = on } }
    /// Tout est lu, il reste à compter : le bilan ne s'ouvre pas avec de vieux totaux
    private var closing = false { didSet { note() } }
    private func finish() {
        closing = true
        Task { await settle(); if stages.isEmpty { closing = false } }
    }
    /// Les photos que Bazarde regarde en ce moment
    private(set) var watched: [MediaItem] = []
    /// Restées sur iCloud, sans même une petite version ici
    private(set) var unseenPhotos = 0
    enum Stage: CaseIterable { case photos, compare, shots, videos
        /// Temps que prend un élément par rapport à une photo, mesuré à la louche : sert seulement à la barre
        var weight: Double { switch self { case .photos, .shots, .compare: return 1; case .videos: return 6 } }
    }
    private func ratio(_ s: Stage) -> Double? { stages[s].map { Double($0.done) / Double(max(1, $0.total)) } }
    var analysisProgress: Double? { ratio(.photos) ?? ratio(.compare) }
    var shotProgress: Double? { ratio(.shots) }
    var videoProgress: Double? { ratio(.videos) }
    /// Tout confondu, lecture de la galerie comprise. Vide : plus rien à regarder.
    var workProgress: Double? {
        if partial { return scanProgress * 0.1 }
        guard !stages.isEmpty else { return hashing || scanning || closing ? 0.99 : nil }
        let all = stages.reduce(0) { $0 + Double($1.value.total) * $1.key.weight }, done = stages.reduce(0) { $0 + Double($1.value.done) * $1.key.weight }
        return 0.1 + 0.89 * done / max(all, 1)
    }
    /// Temps restant d'après la vitesse réelle, une fois lancée
    var workLeft: TimeInterval? {
        guard let t = workStart, let p = workProgress, p > 0.15, p < 0.99 else { return nil }
        let spent = Date().timeIntervalSince(t)
        return spent > 4 ? spent * (0.99 - p) / (p - 0.1) : nil
    }
    private func stage(_ s: Stage, _ done: Int, _ total: Int, _ seen: [MediaItem] = []) {
        if done < total { closing = false; stages[s] = (done, total) } else if stages[s] != nil { stages[s] = nil }
        if !seen.isEmpty { watched = Array(seen.suffix(8)) }
    }
    var decisions: [String: Decision] = [:] { didSet { binCache = nil; homeChanged() } }
    var freedTotal: Int64 = 0
    var history: [HistoryEntry] = []
    /// Vidéos créées par la compression : on ne les propose plus
    var compressedIds: Set<String> = [] { didSet { Compressor.done = compressedIds; homeChanged() } }

    // Résultats de détection
    private var marks = Marks() { didSet { homeChanged() } }
    var duplicateExtras: Set<String> { marks.duplicateExtras }
    var similarGroups: [[MediaItem]] = []
    var sceneGroups: [[MediaItem]] = []
    var burstGroups: [[MediaItem]] = []
    var duplicateOriginal: [String: String] = [:]
    /// Copie en plus petit : la même en meilleure qualité
    private var copyOf: [String: String] = [:]
    /// Celles qui justifient de proposer les autres : si tu en jettes une, on recalcule
    @ObservationIgnored private var keepers: Set<String> = []
    /// Album d'app d'où vient l'image, s'il y en a un
    private var savedFrom: [String: String] = [:]
    var burstExtras: Set<String> { marks.burstExtras }
    var similarExtras: Set<String> { marks.similarExtras }
    var blurry: Set<String> { marks.blurry }
    var utility: Set<String> { marks.utility }

    // Vue d'ensemble, recalculée à chaque scan
    private(set) var home = HomeStats()
    private(set) var moments: [Moment] = [] {
        didSet {
            momentOf = Dictionary(moments.enumerated().flatMap { i, m in m.items.map { ($0.id, i) } }, uniquingKeysWith: { a, _ in a })
            homeChanged()
        }
    }
    @ObservationIgnored private var momentOf: [String: Int] = [:]
    @ObservationIgnored private var monthOf: [String: Int] = [:]
    /// Photos prises à la date d'aujourd'hui, les autres années
    private(set) var thisDay: [(years: Int, items: [MediaItem])] = []
    @ObservationIgnored private var overviewDay = Date.distantPast
    /// Usage de chaque capture d'écran (le texte lu n'est jamais gardé)
    private(set) var shots: [String: ShotInfo] = [:]
    @ObservationIgnored private var shotTask: Task<Void, Never>?
    /// Ce que Bazarde a vu dans chaque vidéo
    private(set) var looks: [String: VideoLook] = [:]
    /// Vidéos restées sur iCloud : on ne les télécharge pas pour les regarder
    private(set) var unseenVideos = 0
    @ObservationIgnored private var videoTask: Task<Void, Never>?
    @ObservationIgnored private var watching: [String] = []
    private(set) var years: [YearStat] = []
    private var averagePhoto: Int64 = 0
    /// Seules photos ou vidéos de leur journée
    private var lonely: Set<String> = []
    private(set) var habits = Habits()
    /// Ce qui a été appris pendant cette session, pour pouvoir l'oublier si le choix est annulé
    @ObservationIgnored private var learned: [String: (trait: Trait, binned: Bool)] = [:]
    /// Taille des copies compressées, par vidéo d'origine : le vrai gain est la différence
    private var copies: [String: Int64] = [:]
    /// Total supprimé moins les copies ajoutées
    private(set) var netFreed: Int64 = 0

    private(set) var analysisCache: [String: AnalysisResult] = [:]
    private var analysisTask: Task<Void, Never>?
    /// Photos de l'analyse en cours : si elles n'ont pas changé, on la laisse finir
    @ObservationIgnored private var analysing: [String] = []
    @ObservationIgnored private var reading: [String] = []
    private var observer: ChangeObserver?
    private var lastScan = Date.distantPast

    init() {
        #if DEBUG
        let clock = Date(); defer { Bench.cost("lecture au demarrage", clock) }
        #endif
        loadState()
    }
    /// Ce que Baz sait déjà : plusieurs Mo à relire, donc pas pendant que l'app s'ouvre
    @ObservationIgnored private var recalled = false
    private func recall() async {
        guard !recalled else { return }
        async let a = Task.detached(priority: .userInitiated) { Store.load([String: AnalysisResult].self, "analysis.json") ?? [:] }.value
        async let b = Task.detached(priority: .userInitiated) { Store.load([String: ShotInfo].self, "shots.json") ?? [:] }.value
        async let c = Task.detached(priority: .userInitiated) { Store.load([String: VideoLook].self, "videos.json") ?? [:] }.value
        async let d = Task.detached(priority: .userInitiated) { Store.load([String: String].self, "hashes.json") ?? [:] }.value
        (analysisCache, shots, looks, hashCache) = await (a, b, c, d)
        recalled = true
    }

    // MARK: Autorisation

    func requestAccess() async {
        status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        if canRead { observeChanges(); await scan() }
    }
    var canRead: Bool { status == .authorized || status == .limited }

    func start() async {
        status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard canRead else { return }
        Task.detached(priority: .userInitiated) { _ = Vocabulary.shared; _ = Taste.shared; Family.warmUp() }
        observeChanges()
        if items.isEmpty { await scan() }
    }

    /// iCloud signale sans arrêt des changements qui n'en sont pas (un original rangé ou téléchargé) :
    /// on ne relit la galerie que pour un ajout, une suppression ou une vraie modification.
    private func matters(_ c: ChangeObserver.Change) -> Bool {
        c.listChanged || c.edited.contains { a in
            guard let old = byId[a.localIdentifier]?.asset else { return true }
            return old.modificationDate != a.modificationDate || old.isCherished != a.isCherished || old.isFavorite != a.isFavorite || old.creationDate != a.creationDate
        }
    }

    private func observeChanges() {
        guard observer == nil else { return }
        let o = ChangeObserver { [weak self] c in
            Task { @MainActor in if self?.matters(c) != false { self?.requestRescan() } }
        }
        PHPhotoLibrary.shared().register(o)
        observer = o
    }

    // MARK: Scan

    private var rescanPending = false
    private var rescanTask: Task<Void, Never>?

    /// Regroupe les notifications rapprochées de Photos ; aucune n'est perdue pendant un scan.
    func requestRescan() {
        rescanTask?.cancel()
        rescanTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard let self, !Task.isCancelled else { return }
            if self.scanning { self.rescanPending = true } else { await self.scan() }
        }
    }

    /// Poids et nom d'un élément, relus seulement s'il a changé
    nonisolated private static func weigh(_ a: PHAsset, _ cache: [String: SizeInfo]) -> SizeInfo {
        let mod = a.modificationDate?.timeIntervalSince1970 ?? 0
        if let c = cache[a.localIdentifier], c.mod == mod, c.motion != nil || !a.mediaSubtypes.contains(.photoLive) { return c }
        // Taille = somme des ressources originales (photo, vidéo de la Live Photo, version modifiée).
        // Si elle manque, la taille vaut 0 = inconnue (jamais classée doublon).
        // C'est une estimation : iOS peut garder des versions optimisées ou des caches en plus.
        let res = PHAssetResource.assetResources(for: a)
        var size: Int64 = 0, motion: Int64 = 0
        for r in res {
            guard let v = r.bytes else { continue }
            size += v
            if r.type == .pairedVideo { motion += v }
        }
        // Séparer une Live Photo modifiée ou doublée d'un RAW perdrait la retouche ou le RAW : on n'y touche pas
        if a.hasAdjustments || res.contains(where: { $0.type == .alternatePhoto }) { motion = 0 }
        return SizeInfo(size: size, name: res.first?.originalFilename ?? "", mod: mod, motion: motion)
    }

    /// De quoi remplir la première pile, sans attendre que toute la galerie soit lue
    nonisolated private static func latest(_ r: PHFetchResult<PHAsset>, _ cache: [String: SizeInfo], skip: Set<String>) -> [MediaItem] {
        var out: [MediaItem] = [], real = 0
        for i in 0..<min(r.count, 1500) where real < PileKind.size + 5 {
            let a = r.object(at: i)
            guard !skip.contains(a.localIdentifier), !a.isCherished else { continue }
            if a.mediaSubtypes.contains(.photoScreenshot) { if out.count - real >= PileKind.size { continue } } else { real += 1 }
            let w = weigh(a, cache)
            out.append(MediaItem(id: a.localIdentifier, asset: a, size: w.size, filename: w.name, motion: w.motion ?? 0))
        }
        return out
    }

    func scan() async {
        guard canRead, !scanning else { return }
        scanning = true
        scanProgress = 0
        lastScan = Date()
        let (result, cache) = await Task.detached(priority: .userInitiated) { () -> (PHFetchResult<PHAsset>, [String: SizeInfo]) in
            let opts = PHFetchOptions()
            opts.includeAllBurstAssets = true
            opts.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
            opts.predicate = NSPredicate(format: "mediaType == %d OR mediaType == %d", PHAssetMediaType.image.rawValue, PHAssetMediaType.video.rawValue)
            return (PHAsset.fetchAssets(with: opts), Store.load([String: SizeInfo].self, "sizes.json") ?? [:])
        }.value
        observer?.watch(result)
        let total = result.count

        if items.isEmpty, total > 0 {
            let seen = Set(decisions.keys).union(marks.later)
            items = await Task.detached(priority: .userInitiated) { Self.latest(result, cache, skip: seen) }.value
        }
        await recall()
        let built: [MediaItem] = await Task.detached(priority: .userInitiated) { [weak self] in
            var out: [MediaItem] = []
            out.reserveCapacity(total)
            var fresh: [String: SizeInfo] = [:]
            // Lire le poids d'un fichier est lent la première fois : plusieurs à la fois
            for start in stride(from: 0, to: total, by: 800) {
                let n = min(800, total - start), found = Found<[(PHAsset, SizeInfo)]>()
                await Lanes.run((n + 99) / 100, width: 4, rush: true) { k in
                    found.set(k, (start + k * 100..<start + min(n, (k + 1) * 100)).map { let a = result.object(at: $0); return (a, Self.weigh(a, cache)) })
                }
                for (_, part) in found.all.sorted(by: { $0.key < $1.key }) {
                    for (a, info) in part {
                        fresh[a.localIdentifier] = info
                        out.append(MediaItem(id: a.localIdentifier, asset: a, size: info.size, filename: info.name, motion: info.motion ?? 0))
                    }
                }
                let p = Double(start + n) / Double(max(total, 1))
                await MainActor.run { self?.scanProgress = p }
            }
            Store.save(fresh, "sizes.json")
            #if DEBUG
            if Bench.times > 1 { return out.flatMap { it in (0..<Bench.times).map { k in k == 0 ? it : MediaItem(id: "\(it.id)#\(k)", asset: it.asset, size: it.size + Int64(k), filename: it.filename, motion: it.motion) } } }
            #endif
            return out
        }.value

        let from = await Task.detached(priority: .userInitiated) { Origin.albums() }.value
        items = built
        savedFrom = from
        partial = false
        // On oublie les décisions de photos qui n'existent plus
        let ids = Set(built.map(\.id))
        marks.later.formIntersection(ids)
        decisions = decisions.filter { ids.contains($0.key) }
        computeGroups()
        applyAnalysisCache(); await sorter.done()
        scanning = false
        scanProgress = 1
        saveState()
        startAnalysis()
        readShots()
        watchVideos()
        await computeOverview()
        if rescanPending {
            rescanPending = false
            requestRescan()
        }
    }

    // MARK: Moments et années

    private func computeOverview() async {
        let source = items
        overviewDay = Date()
        let (m, y, avg, alone, byMonth, today) = await Task.detached(priority: .userInitiated) { () -> ([Moment], [YearStat], Int64, Set<String>, [String: Int], [(years: Int, items: [MediaItem])]) in
            let shots = source.filter { $0.asset.creationDate != nil && !$0.isScreenshot && !$0.isScreenRecording }.sorted { $0.date < $1.date }
            let segments = MomentSplitter.split(shots.map { .init(date: $0.date, location: $0.asset.location) })
            let moments = segments.map { s in
                let group = Array(shots[s.range])
                return Moment(id: group[0].id, title: MomentSplitter.title(from: group[0].date, to: group[group.count - 1].date, trip: s.trip), items: group)
            }
            var perYear: [Int: (Int64, Int)] = [:], byMonth: [String: Int] = [:]
            for it in source where it.asset.creationDate != nil {
                let k = MonthStat.key(it.date), e = perYear[k / 12] ?? (0, 0)
                byMonth[it.id] = k
                perYear[k / 12] = (e.0 + it.size, e.1 + 1)
            }
            let now = Calendar.current.dateComponents([.year, .month, .day], from: Date())
            let same = shots.filter {
                let c = Calendar.current.dateComponents([.year, .month, .day], from: $0.date)
                return c.month == now.month && c.day == now.day && c.year! < now.year!
            }
            let today = Dictionary(grouping: same) { now.year! - Calendar.current.component(.year, from: $0.date) }.map { (years: $0.key, items: $0.value) }.sorted { $0.years < $1.years }
            var perDay: [Date: [String]] = [:]
            for it in shots { perDay[Calendar.current.startOfDay(for: it.date), default: []].append(it.id) }
            let alone = Set(perDay.values.filter { $0.count == 1 }.map { $0[0] })
            let photos = source.filter { !$0.isVideo }
            let avg = photos.isEmpty ? 0 : photos.reduce(Int64(0)) { $0 + $1.size } / Int64(photos.count)
            return (moments, perYear.map { YearStat(id: $0.key, bytes: $0.value.0, count: $0.value.1) }.sorted { $0.id < $1.id }, avg, alone, byMonth, today)
        }.value
        monthOf = byMonth; thisDay = today
        moments = m; years = y; averagePhoto = avg; lonely = alone
    }

    /// L'app est restée ouverte pendant la nuit : « Ce jour-là » change de date
    func refreshDay() {
        if !items.isEmpty, !scanning, !Calendar.current.isDateInToday(overviewDay) { Task { await computeOverview() } }
    }

    private func isPending(_ it: MediaItem) -> Bool { decisions[it.id] == nil && !it.isProtected }
    /// Encore dans la galerie et pas encore trié
    func isOpen(_ it: MediaItem) -> Bool { byId[it.id] != nil && isPending(it) }

    // MARK: Doublons et rafales (instantané)

    private func computeGroups() {
        #if DEBUG
        let clock = Date(); defer { Bench.cost("doublons et rafales", clock) }
        #endif
        var dupExtras = Set<String>(), original = [String: String]()
        // 1) Préfiltre par métadonnées (type, taille, dimensions, durée)
        var bySig: [String: [MediaItem]] = [:]
        for it in items where it.size > 0 {
            let k = "\(it.asset.mediaType.rawValue)-\(it.size)-\(it.asset.pixelWidth)x\(it.asset.pixelHeight)-\(Int(it.duration))"
            bySig[k, default: []].append(it)
        }
        // 2) Preuve par empreinte SHA-256 du contenu réel : sans empreinte, pas de doublon
        var confirmedGroups: [[MediaItem]] = []
        var missing: [MediaItem] = []
        for g in bySig.values where g.count > 1 {
            var byHash: [String: [MediaItem]] = [:]
            for it in g {
                if let h = hashCache[Self.hashKey(it)] {
                    if !h.isEmpty { byHash[h, default: []].append(it) }
                } else {
                    missing.append(it)
                }
            }
            confirmedGroups += byHash.values.filter { $0.count > 1 }
        }
        if !missing.isEmpty { startHashing(missing) }
        for g in confirmedGroups {
            // Le plus ancien (ou le favori) est considéré comme l'original
            let sorted = g.sorted { a, b in
                if a.isProtected != b.isProtected { return a.isProtected }
                return a.date < b.date
            }
            for x in sorted.dropFirst() { dupExtras.insert(x.id); original[x.id] = sorted[0].id }
        }
        marks.duplicateExtras = dupExtras
        duplicateOriginal = original

        var bursts: [String: [MediaItem]] = [:]
        for it in items { if let b = it.asset.burstIdentifier { bursts[b, default: []].append(it) } }
        var be = Set<String>()
        for g in bursts.values where g.count > 1 {
            let picked = g.filter { $0.asset.representsBurst || !$0.asset.burstSelectionTypes.isEmpty || $0.isProtected }
            let keep = picked.isEmpty ? [g[0].id] : picked.map(\.id)
            for x in g where !keep.contains(x.id) { be.insert(x.id) }
        }
        marks.burstExtras = be
        burstGroups = bursts.values.filter { $0.count > 1 }.map { $0.sorted { $0.date < $1.date } }.sorted { $0[0].date > $1[0].date }
    }

    // MARK: Analyse d'image (en arrière-plan)

    // MARK: Empreintes de contenu (doublons exacts)

    private var hashCache: [String: String] = [:]
    private var hashTask: Task<Void, Never>? { didSet { note() } }
    var hashing: Bool { hashTask != nil }

    nonisolated static func hashKey(_ it: MediaItem) -> String {
        "\(it.id)|\(it.asset.modificationDate?.timeIntervalSince1970 ?? 0)"
    }

    private func startHashing(_ todo: [MediaItem]) {
        guard hashTask == nil else { return }
        let list = todo.map { (asset: $0.asset, key: Self.hashKey($0)) }
        hashTask = Task.detached(priority: .utility) { [weak self] in
            var out: [String: String] = [:]
            for e in list {
                await Compressor.work.giveWay()
                if Task.isCancelled { break }
                out[e.key] = await Library.contentHash(e.asset) ?? ""   // "" = impossible à prouver
            }
            let result = out
            await MainActor.run {
                guard let self else { return }
                self.hashCache.merge(result) { $1 }
                Store.save(self.hashCache, "hashes.json")
                self.hashTask = nil
                self.computeGroups()
                self.applyAnalysisCache()
            }
        }
    }

    /// SHA-256 de toutes les ressources de l'élément, lues par blocs (rien n'est téléchargé d'iCloud).
    nonisolated static func contentHash(_ asset: PHAsset) async -> String? {
        let resources = PHAssetResource.assetResources(for: asset).sorted { $0.type.rawValue < $1.type.rawValue }
        guard !resources.isEmpty else { return nil }
        let hasher = HashBox()
        let opts = PHAssetResourceRequestOptions()
        opts.isNetworkAccessAllowed = false
        for r in resources {
            hasher.update(Data("\(r.type.rawValue)|".utf8))
            let ok: Bool = await withCheckedContinuation { c in
                PHAssetResourceManager.default().requestData(for: r, options: opts, dataReceivedHandler: { d in
                    hasher.update(d)
                }, completionHandler: { err in
                    c.resume(returning: err == nil)
                })
            }
            if !ok { return nil }
        }
        return hasher.hex()
    }

    // Le classement complet lit chaque élément plusieurs fois : sur 16 000, c'est un quart de seconde ou plus.
    // Il se fait donc à côté, sur une copie, et l'écran ne reçoit que le résultat.
    private struct Sorted { var marks: Marks; var similar: [[MediaItem]]; var keepers: Set<String>; var recognised: Int }
    private struct Sorting {
        let items: [MediaItem], byId: [String: MediaItem], analysisCache: [String: AnalysisResult], shots: [String: ShotInfo], looks: [String: VideoLook]
        let decisions: [String: Decision], compressedIds: Set<String>, copyOf: [String: String], duplicateOriginal: [String: String], savedFrom: [String: String]
        let kindred: Senses.Kindred, guess: Taste.Guess, habits: Habits, marks: Marks

        func run() -> Sorted {
            var b = Set<String>(), u = Set<String>(), topics: [Family: Set<String>] = [:], piles: [Topic: Set<String>] = [:], guarded = Set<String>()
            let labels = Senses.shared.all, burstExtras = marks.burstExtras, duplicateExtras = marks.duplicateExtras
            for (i, p) in kindred.piles.enumerated() { piles[.alike(i)] = Set(p.filter { byId[$0] != nil && labels[$0]?.guarded != true }) }
            for it in items where !it.isVideo {
                guard let l = labels[it.id] else { continue }
                if l.guarded { guarded.insert(it.id) }
                else if let s = l.screen, it.isScreenshot || l.looksLikeScreen { piles[.screen(s), default: []].insert(it.id) }
                else if !it.isScreenshot { for s in l.subjects.isEmpty ? kindred.names[it.id].map({ [$0] }) ?? [] : l.subjects { piles[.subject(s), default: []].insert(it.id) } }
            }
            for it in items where !it.isVideo {
                guard let r = analysisCache[it.id] else { continue }
                if r.isBlurry, r.family != .identite { b.insert(it.id) }
                guard let f = r.family, !it.isScreenshot || f == .identite, f == .identite || !Senses.shared.isRefused(it.id, f.plural) else { continue }
                topics[f, default: []].insert(it.id)
                if f.isPaper { u.insert(it.id) }
            }
            // Copie en plus petit : la même photo existe en mieux
            var better: [String: String] = [:]
            for (small, big) in copyOf {
                let best = duplicateOriginal[big] ?? big
                if byId[small] != nil, byId[best] != nil, decisions[best] != .delete, !duplicateExtras.contains(small), !compressedIds.contains(small) { better[small] = best }
            }
            // Groupes de photos similaires : suites de photos proches dans le temps et visuellement.
            // Une copie faite par Tri ressemble forcément à son original : ne jamais proposer de la jeter.
            func aside(_ id: String) -> Bool { burstExtras.contains(id) || duplicateExtras.contains(id) || compressedIds.contains(id) || better[id] != nil }
            let photos = items.filter { !$0.isVideo && !$0.isScreenshot }.sorted { $0.date < $1.date }
            var groups: [[MediaItem]] = [], cur: [MediaItem] = []
            for p in photos {
                let follows = analysisCache[p.id]?.similarToPrevious == true && !cur.isEmpty
                if aside(p.id) {
                    if !follows { if cur.count > 1 { groups.append(cur) }; cur = [] }
                    continue
                }
                if follows { cur.append(p) } else {
                    if cur.count > 1 { groups.append(cur) }
                    cur = [p]
                }
            }
            if cur.count > 1 { groups.append(cur) }
            // La meilleure de chaque groupe reste, pas la première : favorite, déjà gardée, puis non ratée et la mieux notée
            var s = Set<String>(), kept = Set(better.values)
            for g in groups {
                func rank(_ it: MediaItem) -> Float {
                    (decisions[it.id] == .delete ? -100 : 0) + (it.isProtected || decisions[it.id] != nil ? 10 : 0) + (b.contains(it.id) ? -5 : 0) + (analysisCache[it.id]?.score ?? -1)
                }
                let best = g.max { rank($0) < rank($1) }?.id
                if let best { kept.insert(best) }
                s.formUnion(g.map(\.id).filter { $0 != best })
            }
            var m = marks
            m.failedVideos = Set(items.filter { $0.isVideo && !compressedIds.contains($0.id) && looks[$0.id]?.miss != nil }.map(\.id))
            m.blurry = b; m.utility = u; m.similarExtras = s
            // Une copie n'est proposée que si la bonne version n'est pas proposée elle aussi
            m.copies = Set(better.filter { !s.contains($0.value) && !burstExtras.contains($0.value) && !b.contains($0.value) }.keys)
            m.saved = Set(items.filter { !$0.isScreenshot && !$0.isScreenRecording && !$0.isLive && !compressedIds.contains($0.id) && (savedFrom[$0.id] != nil || Origin.looksSaved($0.filename)) }.map(\.id))
            topics[.autre] = nil
            let recognised = topics.values.reduce(piles.reduce(into: Set<String>()) { if !$1.key.isAlike { $0.formUnion($1.value) } }) { $0.union($1) }.union(guarded).count
            for (f, ids) in topics { piles[.family(f)] = ids }
            m.topics = piles
            m.memes = topics[.image] ?? []; m.notes = (topics[.prix] ?? []).union(topics[.etiquette] ?? []); m.identity = guarded.union(topics[.identite] ?? [])
            // Les personnes ne sont jamais proposées, même si tu en jettes beaucoup
            m.disliked = topics.reduce(into: []) { if let t = Library.topic($1.key), t != .gens, (habits.outOfTen(t) ?? 0) >= 8 { $0.formUnion($1.value) } }
            // Deviné d'après tes choix. Ni les personnes, ni ce qui peut servir (banque, billets, cours, messages).
            func harmless(_ id: String) -> Bool {
                guard byId[id] != nil, !m.identity.contains(id), analysisCache[id]?.family != .gens, let l = labels[id], !l.guarded else { return false }
                if let s = l.screen, Topic.screen(s).isDelicate { return false }
                return !l.subjects.contains { Vocabulary.shared.photos[$0].people }
            }
            m.disliked.formUnion(guess.likely.filter(harmless))
            // Tes réponses passent avant ce que l'IA devine, et un « je les garde » passe avant tout
            for (t, ids) in piles where t.canAsk {
                switch habits.answers?[t.title] {
                case true?: m.disliked.formUnion(ids.filter(harmless))
                case false?: m.spared.formUnion(ids)
                case nil: break
                }
            }
            for it in items where !it.isVideo && !it.isScreenshot {
                guard let l = labels[it.id], !l.looksLikeScreen, let s = l.subjects.first ?? kindred.names[it.id] else { continue }
                if Topic.subject(s).isObject, harmless(it.id) { m.objects.insert(it.id) }
            }
            m.disliked.subtract(m.spared); m.answered = Set((habits.answers ?? [:]).keys)
            m.voidShots = Set(shots.filter { $0.value.miss == .black || $0.value.miss == .empty }.keys)
            m.errorShots = Set(shots.filter { $0.value.miss != nil }.keys)
            return Sorted(marks: m, similar: groups.reversed(), keepers: kept, recognised: recognised)
        }
    }
    private var sorting: Sorting {
        Sorting(items: items, byId: byId, analysisCache: analysisCache, shots: shots, looks: looks, decisions: decisions, compressedIds: compressedIds, copyOf: copyOf,
                duplicateOriginal: duplicateOriginal, savedFrom: savedFrom, kindred: kindred, guess: guess, habits: habits, marks: marks)
    }
    private func adopt(_ r: Sorted) {
        #if DEBUG
        let clock = Date(); defer { Bench.cost("résultat du classement", clock) }
        #endif
        var m = r.marks
        // Ceux-là ont pu changer pendant le calcul, et ne viennent pas de lui
        m.later = marks.later; m.scenes = marks.scenes; m.duplicateExtras = marks.duplicateExtras; m.burstExtras = marks.burstExtras
        similarGroups = r.similar; keepers = r.keepers; recognised = r.recognised; marks = m; sortedTurn += 1
    }
    /// Change à chaque nouveau classement : les écrans qui en dépendent se remettent à jour là, et seulement là
    private(set) var sortedTurn = 0
    @ObservationIgnored private let sorter = Latest()
    @ObservationIgnored private var sortedAt = Date.distantPast
    @ObservationIgnored private var sortSoon: Task<Void, Never>?
    private func applyAnalysisCache() {
        sorter.run { [weak self] in
            guard let self else { return }
            let before = self.itemsTurn, input = self.sorting
            let r = await Task.detached(priority: .userInitiated) { input.run() }.value
            guard before == self.itemsTurn else { return self.applyAnalysisCache() }   // galerie changée entre-temps : on recommence
            self.sortedAt = Date(); self.adopt(r)
        }
    }
    /// Pendant l'analyse : trois lectures avancent ensemble, un seul classement toutes les 3 secondes pour toutes
    private func applySoon() {
        guard sortSoon == nil else { return }
        sortSoon = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, 3 - Date().timeIntervalSince(self?.sortedAt ?? .distantPast))))
            self?.sortSoon = nil; self?.applyAnalysisCache()
        }
    }
    /// Classement et totaux vraiment à jour
    private func settle() async { applyAnalysisCache(); await sorter.done(); await homeWork.done() }
    #if DEBUG
    /// Pour les vérifications : tout de suite
    private func applyNow() { adopt(sorting.run()) }
    #endif

    /// Restées sur iCloud à la dernière lecture : revérifiées à chaque lancement, mais après le reste et sans barre d'attente
    @ObservationIgnored private lazy var away: Set<String> = Store.load(Set<String>.self, "away.json") ?? []
    private func remember(tried: [String], missing: [String]) {
        away.subtract(tried); away.formUnion(missing)
        Store.save(away, "away.json")
    }

    /// Photos récentes d'abord, par paquets. Rien de ce qui est déjà fait n'est refait.
    private func startAnalysis() {
        #if DEBUG
        let clock = Date(); defer { Bench.cost("départ photos", clock) }
        #endif
        let photos = items.filter { !$0.isVideo && !$0.isScreenshot }.sorted { $0.date < $1.date }, ids = photos.map(\.id)
        if !ids.isEmpty, analysing == ids { return }
        analysing = ids
        let before = analysisTask
        before?.cancel()
        analysisTask = Task.detached(priority: .userInitiated) { [weak self] in
            await before?.value   // l'analyse interrompue enregistre d'abord ce qu'elle a trouvé
            guard !Task.isCancelled, var results = await self?.analysisCache else { return }
            var prints = Prints.load(), sketches = Sketches.load()
            Senses.shared.load()
            prints.keepOnly(Set(ids)); sketches.keepOnly(Set(ids))   // les photos supprimées n'ont plus d'empreinte
            let far = await self?.away ?? [], left = photos.indices.reversed().filter { results[photos[$0].id]?.isUpToDate != true || !sketches.has(photos[$0].id) }
            let fresh = left.filter { !far.contains(photos[$0].id) }, todo = fresh + left.filter { far.contains(photos[$0].id) }
            func close(_ i: Int) -> Bool { i > 0 && i < photos.count && photos[i].date.timeIntervalSince(photos[i - 1].date) < 120 }
            let missing = photos.indices.reversed().filter { !prints.has(photos[$0].id) }
            await self?.stage(.compare, 0, missing.filter { close($0) || close($0 + 1) }.count / 2)   // les autres se comparent en silence
            await self?.stage(.photos, 0, fresh.count)

            // 1. Coup d'œil : notre IA, la netteté et la lumière. C'est ce qui trouve, donc ça passe d'abord.
            let batch = 48
            var unseen = 0, gone: [String] = [], told = Date.distantPast
            for cut in Lanes.cuts(todo.count, batch) {
                let start = cut.lowerBound
                await Compressor.work.giveWay()
                if Task.isCancelled { break }
                let part = Array(todo[cut]), found = Found<AnalysisOutput>()
                await Lanes.run(part.count, width: 4) { i in if let a = Analyzer.shared.analyze(photos[part[i]].asset) { found.set(part[i], a) } }
                for (i, a) in found.all {
                    let id = photos[i].id, old = results[id]
                    if let s = a.sketch { sketches.set(id, s) }
                    results[id] = AnalysisResult(lum: a.lum, quality: old?.quality, similarToPrevious: old?.similarToPrevious ?? false, soft: a.soft,
                                                 aiBlurry: old?.soft == a.soft ? old?.aiBlurry : nil, kind: a.kind, family: a.family, seen: Analyzer.version, blank: a.blank, light: a.light)
                }
                unseen += part.count - found.all.count
                gone += part.filter { found.all[$0] == nil }.map { photos[$0].id }
                let end = min(start + part.count, fresh.count), seen = part.filter { found.all[$0] != nil }.map { photos[$0] }, away = unseen
                await MainActor.run { if !Task.isCancelled { self?.unseenPhotos = away; self?.stage(.photos, end, fresh.count, seen) } }
                if Date().timeIntervalSince(told) > 3 { await self?.publish(results); told = Date() }   // compter coûte cher sur une grosse galerie
                if (start / batch) % 25 == 24 { await self?.keep(results, prints, sketches) }
            }
            if !todo.isEmpty { await self?.keep(results, prints, sketches) }   // interrompue : on reprendra d'ici
            if Task.isCancelled { return }
            await self?.remember(tried: todo.map { photos[$0].id }, missing: gone)

            await self?.arrange(ids.reversed())
            await self?.guessSoon(.zero)
            if Task.isCancelled { return }

            // 2. La même photo renvoyée en plus petit
            let sizes = photos.map { (id: $0.id, w: $0.asset.pixelWidth, h: $0.asset.pixelHeight) }, all = sketches
            let twins = await Self.cancellable { all.copies(sizes) }
            if Task.isCancelled { return }
            await self?.foundCopies(twins)

            // 3. Comparer : d'abord les photos prises à la suite, puis le reste pour retrouver les mêmes scènes.
            // Baz a déjà vu que certaines n'ont rien à voir : elles attendent le second tour. Mesuré sur 6 998 paires : 44 % de moins à relire, aucune ressemblance perdue, même à 0,85.
            func alike(_ i: Int) -> Bool { close(i) && Senses.shared.likeness(photos[i].id, photos[i - 1].id) ?? 1 > 0.75 }
            let near = missing.filter { alike($0) || alike($0 + 1) }, soon = Set(near), alone = missing.filter { !soon.contains($0) }
            await self?.stage(.compare, 0, near.count)
            var compared = 0
            for (n, list) in [near, alone].enumerated() {
                for start in stride(from: 0, to: list.count, by: batch) {
                    await Compressor.work.giveWay()
                    if Task.isCancelled { break }
                    let part = Array(list[start..<min(start + batch, list.count)]), found = Found<[Float]>()
                    await Lanes.run(part.count, width: 4) { i in if let v = Analyzer.shared.print(photos[part[i]].asset) { found.set(part[i], v) } }
                    let fresh = found.all
                    for (i, v) in fresh { prints.set(photos[i].id, v) }
                    for i in Set(fresh.keys).union(fresh.keys.map { $0 + 1 }) where close(i) {
                        if let d = prints.distance(photos[i].id, photos[i - 1].id) { results[photos[i].id]?.similarToPrevious = d < Analyzer.similarThreshold }
                    }
                    compared += part.count
                    let done = compared, seen = part.filter { fresh[$0] != nil }.map { photos[$0] }
                    await MainActor.run { if !Task.isCancelled { self?.stage(.compare, min(done, near.count), near.count, n == 0 ? seen : []) } }
                    if n == 0, (start / batch) % 5 == 0 { await self?.publish(results) }
                    if (start / batch) % 25 == 24 { await self?.keep(results, prints, sketches) }
                }
                if !list.isEmpty { await self?.keep(results, prints, sketches) }
                if Task.isCancelled { return }
                if n == 0 { results = await self?.rate(results) ?? results }
            }
            await self?.stage(.compare, 0, 0)
            await self?.findScenes(photos, prints)
            await self?.askAI(photos)
            await MainActor.run { if !Task.isCancelled { self?.analysing = [] } }
        }
    }
    nonisolated private static func cancellable<T: Sendable>(_ f: @escaping @Sendable () -> T) async -> T {
        let t = Task.detached(priority: .userInitiated, operation: f)
        return await withTaskCancellationHandler { await t.value } onCancel: { t.cancel() }
    }
    /// Ce que l'IA comprend en comparant les photos entre elles
    @ObservationIgnored private var kindred = Senses.Kindred()
    private func arrange(_ ids: [String]) async {
        let k = await Self.cancellable { Senses.shared.kindred(ids) }
        guard !Task.isCancelled, k != kindred else { return }
        kindred = k; applyAnalysisCache()
    }
    /// Ce que l'IA devine de tes goûts, d'après tes choix passés
    private(set) var guess = Taste.Guess()
    @ObservationIgnored private var guessing: Task<Void, Never>?
    /// Pendant que tu tries on attend une pause : un swipe ne doit jamais ralentir
    private func guessSoon(_ wait: Duration = .milliseconds(1500)) {
        guessing?.cancel()
        guessing = Task { [weak self] in
            try? await Task.sleep(for: wait)
            guard let self, !Task.isCancelled else { return }
            let ids = self.items.filter { !$0.isVideo && self.isPending($0) }.map(\.id)
            let g = await Self.cancellable { Taste.shared.save(); return Taste.shared.guess(ids) }
            guard !Task.isCancelled, g != self.guess else { return }
            self.guess = g; self.applyAnalysisCache()
        }
    }
    private func foundCopies(_ c: [String: String]) { copyOf = c; applyAnalysisCache() }
    private func publish(_ r: [String: AnalysisResult]) { analysisCache = r; applySoon() }
    /// La note d'Apple coûte cher et ne sert qu'à choisir la meilleure photo d'un groupe : calculée seulement là
    private func rate(_ r: [String: AnalysisResult]) async -> [String: AnalysisResult] {
        analysisCache = r; applyAnalysisCache(); await sorter.done()
        let list = Array(Set((similarGroups + burstGroups).joined())).filter { r[$0.id] != nil && r[$0.id]?.quality == nil }
        guard !list.isEmpty else { return r }
        let found = Found<Float>()
        await Lanes.run(list.count, width: 4) { i in if let q = Analyzer.shared.quality(list[i].asset) { found.set(i, q) } }
        var out = r
        for (i, q) in found.all { out[list[i].id]?.quality = q }
        let done = out
        await Task.detached { Store.save(done, "analysis.json") }.value
        publish(out)
        return out
    }
    /// Tout relire depuis le début, à la demande
    func analyseAgain() {
        let old = [analysisTask, shotTask, videoTask]
        old.forEach { $0?.cancel() }
        stage(.photos, 0, max(1, items.filter { !$0.isVideo && !$0.isScreenshot }.count))   // on voit tout de suite que ça repart
        Task {
            // Une analyse arrêtée enregistre d'abord ce qu'elle savait : oublier avant elle, c'était tout retrouver « déjà lu »
            for t in old { await t?.value }
            analysisCache = analysisCache.mapValues { var r = $0; r.seen = nil; return r }
            shots = shots.mapValues { var s = $0; s.seen = nil; return s }; Senses.shared.forget()
            looks = [:]; away = []
            analysing = []; reading = []; watching = []
            startAnalysis(); readShots(); watchVideos()
        }
    }

    /// L'IA d'Apple, dans l'iPhone et sans internet, relit les photos où la mesure hésite. Absente ou occupée : la mesure suffit.
    private func askAI(_ photos: [MediaItem]) async {
        guard #available(iOS 27.0, *), SecondLook.available else { return }
        let doubtful = photos.reversed().filter { p in
            guard let r = analysisCache[p.id], let s = r.soft, !r.isDark, r.aiBlurry == nil else { return false }
            return SecondLook.doubt.contains(s) || r.kind == .floue
        }.prefix(SecondLook.perRun)
        var results = analysisCache, n = 0
        for p in doubtful {
            await Compressor.work.giveWay()
            if Task.isCancelled || ProcessInfo.processInfo.isLowPowerModeEnabled || ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue { break }
            guard let blurry = await SecondLook.isBlurry(p.asset) else { continue }
            results[p.id]?.aiBlurry = blurry; n += 1
        }
        guard n > 0 else { return }
        let r = results
        await Task.detached(priority: .utility) { Store.save(r, "analysis.json") }.value
        analysisCache = r
        applyAnalysisCache()
    }
    private func keep(_ r: [String: AnalysisResult], _ p: Prints, _ k: Sketches) async {
        await Task.detached(priority: .userInitiated) { Store.save(r, "analysis.json"); p.save(); k.save(); Senses.shared.save() }.value
        publish(r)
    }

    /// Le travail que personne n'attend s'arrête si l'iPhone chauffe ou économise sa batterie
    nonisolated private static var tired: Bool { let p = ProcessInfo.processInfo; return p.isLowPowerModeEnabled || p.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue }
    /// Lit les nouvelles captures, les plus récentes d'abord. Reprend là où elle en était.
    private func readShots() {
        #if DEBUG
        let clock = Date(); defer { Bench.cost("départ captures", clock) }
        #endif
        let all = items.filter(\.isScreenshot), ids = all.map(\.id)
        if !ids.isEmpty, reading == ids { return }
        reading = ids
        let before = shotTask
        before?.cancel()
        shotTask = Task.detached(priority: .utility) { [weak self] in
            await before?.value
            guard !Task.isCancelled, let known = await self?.shots else { return }
            let alive = Set(ids)
            var out = known.filter { alive.contains($0.key) }
            // 0. L'IA regarde chaque capture et la range : c'est la seule étape qu'on attend. Une capture vide est vérifiée aussitôt.
            Senses.shared.load()
            if let kept = await self?.items { Senses.shared.keepOnly(Set(kept.map(\.id))) }   // les images supprimées sont oubliées
            let hidden = await self?.away ?? [], unseen = all.filter { !Senses.shared.has($0.id) }, near = unseen.filter { !hidden.contains($0.id) }, look = near + unseen.filter { hidden.contains($0.id) }
            await self?.stage(.shots, 0, near.count)
            var told = Date.distantPast
            for cut in Lanes.cuts(look.count, 48) {
                let start = cut.lowerBound
                await Compressor.work.giveWay()
                if Task.isCancelled { break }
                let part = Array(look[cut]), found = Found<ShotInfo>()
                await Lanes.run(part.count, width: 4) { i in if let info = Analyzer.shared.see(part[i].asset) { found.set(i, info) } }
                for (i, info) in found.all { out[part[i].id] = info }
                let snap = out, end = min(start + part.count, near.count), last = start + part.count == look.count, step = start / 48, seen = part.filter { Senses.shared.has($0.id) }
                if last || step % 25 == 24 { Senses.shared.save(); Store.save(snap, "shots.json") }
                let tell = last || Date().timeIntervalSince(told) > 3
                if tell { told = Date() }
                await MainActor.run {
                    guard !Task.isCancelled, let self else { return }
                    if tell { self.shots = snap; self.applySoon() }
                    self.stage(.shots, end, near.count, seen)
                }
            }
            if Task.isCancelled { Senses.shared.save(); return }
            await self?.remember(tried: look.map(\.id), missing: look.map(\.id).filter { !Senses.shared.has($0) })
            // 1. Le texte d'un coup d'œil (codes, billets passés). 2. Le texte avec précision. Les deux en silence, une fois que plus personne n'attend.
            for quick in [true, false] {
                let far = await self?.away ?? [], left = all.filter { quick ? out[$0.id]?.seen != ShotSorter.version : out[$0.id]?.rough == true }, size = quick ? 24 : 8
                let fresh = left.filter { !far.contains($0.id) }, todo = fresh + left.filter { far.contains($0.id) }
                do { while await self?.stages.isEmpty == false, !Task.isCancelled { try? await Task.sleep(for: .seconds(1)) } }
                for start in stride(from: 0, to: todo.count, by: size) {
                    await Compressor.work.giveWay()
                    if !quick { while Self.tired, !Task.isCancelled { try? await Task.sleep(for: .seconds(10)) } }
                    if Task.isCancelled { let snap = out; Store.save(snap, "shots.json"); await MainActor.run { self?.shots = snap }; return }
                    let part = Array(todo[start..<min(start + size, todo.count)]), found = Found<ShotInfo>()
                    await Lanes.run(part.count, width: 2) { i in if let info = quick ? ShotSorter.glance(part[i].asset) : ShotSorter.read(part[i].asset) { found.set(i, info) } }
                    for (i, info) in found.all { out[part[i].id] = info }
                    let snap = out, end = start + part.count, save = start % (size * 20) == 0 || end == todo.count
                    if save { Store.save(snap, "shots.json") }
                    await MainActor.run {
                        guard !Task.isCancelled, let self else { return }
                        if save { self.shots = snap; self.applySoon() }
                    }
                }
                if quick { await self?.remember(tried: todo.map(\.id), missing: todo.map(\.id).filter { out[$0]?.seen != ShotSorter.version }) }
            }
            await MainActor.run { if !Task.isCancelled { self?.reading = [] } }
        }
    }

    /// Regarde les vidéos en même temps que les photos, deux à la fois, les plus lourdes d'abord : ce sont elles qui rapportent. Reprend là où elle en était.
    private func watchVideos() {
        #if DEBUG
        let clock = Date(); defer { Bench.cost("départ vidéos", clock) }
        #endif
        let all = items.filter { $0.isVideo && !$0.isScreenRecording && $0.duration > 0 }.sorted { $0.size > $1.size }, ids = all.map(\.id)
        if !ids.isEmpty, watching == ids { return }
        watching = ids
        let before = videoTask
        before?.cancel()
        videoTask = Task.detached(priority: .utility) { [weak self] in
            await before?.value
            guard !Task.isCancelled, let known = await self?.looks else { return }
            func mod(_ it: MediaItem) -> Double { it.asset.modificationDate?.timeIntervalSince1970 ?? 0 }
            let far = await self?.away ?? [], alive = Set(ids), left = all.filter { known[$0.id]?.version != VideoEye.version || known[$0.id]?.mod != mod($0) }
            let fresh = left.filter { !far.contains($0.id) }, todo = fresh + left.filter { far.contains($0.id) }
            var out = known.filter { alive.contains($0.key) }, unseen = 0
            await self?.stage(.videos, 0, fresh.count)
            for start in stride(from: 0, to: todo.count, by: 4) {
                await Compressor.work.giveWay()
                if Task.isCancelled { break }
                let part = Array(todo[start..<min(start + 4, todo.count)]), found = Found<VideoLook>()
                await Lanes.run(part.count, width: 2) { i in
                    if let a = VideoEye.local(part[i].asset), let l = VideoEye.look(a, duration: part[i].duration, mod: mod(part[i])) { found.set(i, l) }
                }
                for (i, l) in found.all { out[part[i].id] = l }
                unseen += part.count - found.all.count
                let snap = out, missing = unseen, end = start + part.count, show = start % 60 == 0 || end == todo.count, seen = found.all.keys.sorted().map { part[$0] }
                if show { Store.save(snap, "videos.json") }
                await MainActor.run {
                    guard !Task.isCancelled, let self else { return }
                    if show { self.looks = snap; self.applySoon() }
                    self.unseenVideos = missing; self.stage(.videos, min(end, fresh.count), fresh.count, seen)
                }
            }
            if Task.isCancelled { let snap = out; Store.save(snap, "videos.json"); await MainActor.run { self?.looks = snap }; return }
            await self?.remember(tried: todo.map(\.id), missing: todo.map(\.id).filter { out[$0] == nil })
            await MainActor.run { self?.watching = [] }
        }
    }

    /// Passage à garder, de 0 à 1, quand le début ou la fin d'une vidéo est raté
    func cut(for it: MediaItem) -> ClosedRange<Double>? { looks[it.id].flatMap { Self.cut(it, $0) } }
    nonisolated private static func cut(_ it: MediaItem, _ l: VideoLook) -> ClosedRange<Double>? {
        guard l.miss == nil, let a = l.from, let b = l.to, it.duration > 0 else { return nil }
        let r = max(0, a / it.duration)...min(1, max(a, b) / it.duration)
        return r == 0...1 ? nil : r
    }
    /// Vidéos à raccourcir, celles qui rapportent le plus d'abord
    var cuttable: [MediaItem] { Self.cuttable(studioVideos, looks, compressedIds) }
    nonisolated private static func cuttable(_ left: [MediaItem], _ looks: [String: VideoLook], _ done: Set<String>) -> [MediaItem] {
        left.filter { $0.isVideo && !done.contains($0.id) }.compactMap { v in looks[v.id].flatMap { cut(v, $0) }.map { (v, saved(v, $0)) } }.sorted { $0.1 > $1.1 }.map(\.0)
    }
    nonisolated static func saved(_ it: MediaItem, _ r: ClosedRange<Double>) -> Int64 { Int64(Double(it.size) * (1 - (r.upperBound - r.lowerBound))) }

    /// Captures à trier, par usage. Celles qui n'ont pas pu être lues restent dans « toutes les captures ».
    /// D'abord ce que seul le texte peut dire (code, billet passé), puis ce que l'IA voit.
    /// Calculé à côté : avec des milliers de captures, l'écran s'ouvre sans attendre. `left` : il en reste, même pas encore rangées.
    func shelves() async -> (groups: [ShotGroup], left: Bool) {
        let list = queue(for: Category.screenshots), shots = shots
        return (await Task.detached(priority: .userInitiated) { Self.shelves(list, shots) }.value, !list.isEmpty)
    }
    nonisolated private static func shelves(_ list: [MediaItem], _ shots: [String: ShotInfo]) -> [ShotGroup] {
        let labels = Senses.shared.all
        var read: [ShotKind: [MediaItem]] = [:], seen: [Int: [MediaItem]] = [:]
        for it in list {
            let k = shots[it.id]?.current()
            if let k, [.missed, .past, .code, .ticket].contains(k) { read[k, default: []].append(it) }
            else if let s = labels[it.id]?.screen { seen[s, default: []].append(it) }
            else if let k { read[k, default: []].append(it) }
        }
        let first = [ShotKind.missed, .past, .code, .ticket], groups = seen.map { ShotGroup(title: Topic.screen($0.key).title, detail: nil, items: $0.value) }.sorted { $0.items.count > $1.items.count }
        func text(_ l: [ShotKind]) -> [ShotGroup] { l.compactMap { k in read[k].map { ShotGroup(title: k.title, detail: k.subtitle, items: $0) } } }
        return text(first) + groups + text(ShotKind.allCases.filter { !first.contains($0) })
    }

    /// Dernière étape de l'analyse : retrouver les mêmes scènes à des jours différents
    private func findScenes(_ photos: [MediaItem], _ prints: Prints) async {
        guard !Task.isCancelled else { return }
        let skip = blurry.union(duplicateExtras)   // deux photos noires se ressemblent toujours
        let list = photos.filter { !skip.contains($0.id) }.map { (id: $0.id, date: $0.date) }
        let work = Task.detached(priority: .utility) { Scenes.groups(list, prints: prints) }
        let found = await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
        guard !Task.isCancelled else { return }
        sceneGroups = found.map { $0.compactMap { byId[$0] } }.filter { $0.count > 1 }.sorted { $0.last!.date > $1.last!.date }
        marks.scenes = Set(found.joined())
    }

    // MARK: Files de tri

    /// Ce qui est mis de côté passe en dernier
    func queue(for s: SortSource) -> [MediaItem] {
        let all = pendingQueue(for: s), later = marks.later
        return all.filter { !later.contains($0.id) } + all.filter { later.contains($0.id) }
    }
    private func pendingQueue(for s: SortSource) -> [MediaItem] {
        switch s {
        case .category(let c): return queue(for: c)
        case .moment(let m): return m.items.filter { byId[$0.id] != nil && isPending($0) }   // un élément supprimé depuis ne revient pas
        case .list(_, let l): return l.filter { byId[$0.id] != nil && isPending($0) }
        case .year(let y):
            return items.filter { isPending($0) && $0.asset.creationDate != nil && Calendar.current.component(.year, from: $0.date) == y }.sorted { $0.size > $1.size }
        case .month(let m): return items.filter { isPending($0) && monthOf[$0.id] == m }.sorted { $0.date < $1.date }
        case .sprint: return smartOrder(80)
        case .smart: return smartOrder(300)
        case .pile(let k): return pile(k)
        case .topic(let f): return kin(f)
        }
    }

    /// Le sujet le plus précis d'une image. Vide pour les papiers d'identité et ce que l'IA n'a pas reconnu.
    func topic(of it: MediaItem) -> Topic? {
        guard !marks.identity.contains(it.id) else { return nil }
        if let l = Senses.shared.label(it.id) {
            if let s = l.screen, it.isScreenshot || l.looksLikeScreen { return .screen(s) }
            if !it.isScreenshot, let s = l.subjects.first ?? kindred.names[it.id] { return .subject(s) }
        }
        return family(it).flatMap { $0 == .autre ? nil : .family($0) }
    }
    /// Ces images-là, dans cet ordre, sauf ce qui est déjà trié ou protégé
    func open(_ ids: [String]) -> [MediaItem] { ids.compactMap { byId[$0] }.filter(isPending) }
    func alike(_ it: MediaItem) async -> [MediaItem] {
        let id = it.id
        return open(await Task.detached(priority: .userInitiated) { Senses.shared.alike(id) }.value)
    }
    func family(_ it: MediaItem) -> Family? { it.isScreenshot ? nil : analysisCache[it.id]?.family.flatMap { $0 != .identite && Senses.shared.isRefused(it.id, $0.plural) ? nil : $0 } }
    /// Les photos pas encore triées qui montrent la même chose, récentes d'abord
    func kin(_ f: Topic) -> [MediaItem] {
        let ids = marks.topics[f] ?? []
        return items.filter { ids.contains($0.id) && isPending($0) }
    }

    /// Ce que tu as le plus de chances de jeter et qui libère le plus de place, d'abord
    private func smartOrder(_ n: Int) -> [MediaItem] {
        func score(_ it: MediaItem) -> Double {
            if marks.spared.contains(it.id) { return Double(it.size) * 0.02 }
            let habit = trait(for: it).map { $0.isTopic && habits.outOfTen($0) == nil ? 0.2 : habits.tendency($0) } ?? 0.2
            return Double(it.size) * (guess.odds[it.id].map { (habit + Double($0)) / 2 } ?? habit)
        }
        return Array(items.filter { isPending($0) && !marks.later.contains($0.id) }.map { ($0, score($0)) }.sorted { $0.1 > $1.1 }.prefix(n).map(\.0))
    }

    func plan(need: Int64) -> [PlanStep] {
        PlanStep.plan(need: need, items: items.filter(isPending), marks: marks, compressed: compressedIds)
    }

    func queue(for c: Category) -> [MediaItem] {
        let m = marks, old = Self.threeYearsAgo
        let list = items.filter { isPending($0) && m.matches($0, c, old: old) }
        switch c {
        case .heaviest, .videos, .duplicates, .copies, .saved, .memes, .blurry, .failedVideos, .screenRecordings: return list.sorted { $0.size > $1.size }
        case .live: return list.sorted { $0.motion > $1.motion }
        case .bursts, .similar, .scenes, .shortVideos: return list.sorted { $0.date > $1.date }
        case .later, .screenshots, .utility, .notes, .old: return list.sorted { $0.date < $1.date }
        case .all: return list
        }
    }

    nonisolated static var threeYearsAgo: Date { Calendar.current.date(byAdding: .year, value: -3, to: Date()) ?? .distantPast }

    // MARK: Chiffres de l'accueil

    @ObservationIgnored private let homeWork = Latest()
    /// Recalcul groupé, un seul à la fois et hors du fil principal : un swipe ne doit jamais attendre l'accueil.
    private func homeChanged() {
        homeWork.run { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard let self else { return }
            let (items, decisions, marks, moments, months, done) = (self.items, self.decisions, self.marks, self.moments, self.monthOf, self.compressedIds)
            self.home = await Task.detached(priority: .userInitiated) {
                HomeStats(items: items, decisions: decisions, marks: marks, moments: moments, monthOf: months, compressed: done)
            }.value
        }
    }

    /// Ce que l'IA a reconnu sur une photo, en un mot
    func seen(_ it: MediaItem) -> String? {
        if marks.identity.contains(it.id) { return Family.identite.name }
        if analysisCache[it.id]?.isBlurry == true { return "Ratée" }
        guard let t = topic(of: it) else { return nil }
        if case .family(let f) = t { return f.name }
        return t.title
    }
    /// Pourquoi Tri propose cet élément, en une phrase. Un indice, jamais un verdict.
    func reason(for it: MediaItem) -> String? {
        if let m = emptied(by: it) { return "La dernière qu'il te reste de ce moment : \(m.title.prefix(1).lowercased() + m.title.dropFirst())" }
        if marks.disliked.contains(it.id), guess.likely.contains(it.id), trait(for: it).map(\.isTopic) ?? true { return "Ressemble à ce que tu jettes d'habitude" }
        if let t = trait(for: it) {
            let why = sentence(t, it)
            if t.isTopic { return habits.outOfTen(t).flatMap { $0 >= 6 ? "\(why). Tu en jettes \($0) sur 10" : nil } }
            guard let n = habits.outOfTen(t), n >= 6 else { return why }
            return "\(why). Tu en jettes \(n) sur 10"
        }
        if let r = cut(for: it) {
            let start = r.lowerBound > 0, end = r.upperBound < 1
            return "\(start && end ? "Le début et la fin semblent ratés" : start ? "Le début semble raté" : "La fin semble ratée"). Tu peux couper au lieu de jeter"
        }
        guard averagePhoto > 0, it.size > averagePhoto * 10 else { return nil }
        return "Prend autant de place que \(Fmt.count(Int(it.size / averagePhoto))) photos"
    }

    /// Le moment dont cet élément est le dernier survivant : tout le reste est déjà à jeter
    private func emptied(by it: MediaItem) -> Moment? {
        guard let i = momentOf[it.id], moments.indices.contains(i) else { return nil }
        let others = moments[i].items.filter { $0.id != it.id && byId[$0.id] != nil }
        return !others.isEmpty && others.allSatisfy { decisions[$0.id] == .delete && copies[$0.id] == nil } ? moments[i] : nil   // une copie allégée compte comme gardée
    }

    private func trait(for it: MediaItem) -> Trait? {
        if marks.duplicateExtras.contains(it.id) { return .duplicate }
        if marks.copies.contains(it.id) { return .copy }
        if marks.burstExtras.contains(it.id) { return .burst }
        if marks.blurry.contains(it.id) { return .blurry }
        if marks.failedVideos.contains(it.id) { return .failedVideo }
        if marks.similarExtras.contains(it.id) { return .similar }
        if it.isScreenRecording { return .recording }
        if it.isScreenshot { return .screenshot }
        if it.isShortVideo { return .short }
        if marks.utility.contains(it.id) { return .document }
        if marks.memes.contains(it.id) { return .meme }
        if marks.notes.contains(it.id) { return .note }
        if marks.saved.contains(it.id) { return .saved }
        return family(it).flatMap(Self.topic)
    }
    /// Le simple sujet d'une photo, s'il compte dans les habitudes
    nonisolated private static func topic(_ f: Family) -> Trait? { Trait(rawValue: f.rawValue).flatMap { $0.isTopic ? $0 : nil } }

    private func sentence(_ t: Trait, _ it: MediaItem) -> String {
        switch t {
        case .duplicate: return "Copie identique d'un fichier que tu gardes"
        case .copy: return "Tu as la même en meilleure qualité"
        case .saved: return savedFrom[it.id].map { "Rangée dans ton album \($0)" } ?? "Reçue ou téléchargée, d'après son nom de fichier"
        case .burst: return "Une autre photo de cette rafale est gardée"
        case .blurry:
            guard let r = analysisCache[it.id] else { return "Semble floue, à vérifier" }
            return r.isDark ? "Très sombre, peut-être prise par erreur" : r.blank == true ? "Presque vide, une seule couleur" : r.kind == .doigt ? "Un doigt devant l'objectif, on dirait" : "Semble floue, à vérifier"
        case .failedVideo:
            switch looks[it.id]?.miss {
            case .noire: return "Vidéo noire du début à la fin. Écoute le son avant de jeter"
            case .doigt: return "Un doigt devant l'objectif presque tout le temps"
            case .immobile: return "Rien ne bouge dans cette vidéo"
            default: return "Vidéo floue presque du début à la fin"
            }
        case .similar: return "Presque la même qu'une autre, prise au même moment"
        case .recording: return "Enregistrement d'écran"
        case .screenshot:
            if let m = shots[it.id]?.miss { return m.reason }
            guard let s = shots[it.id], [.code, .ticket, .past].contains(s.kind) else { return topic(of: it).map { "Capture, \($0.title.prefix(1).lowercased() + $0.title.dropFirst())" } ?? "Capture d'écran" }
            if let d = s.last { return "Capture, billet ou rendez-vous. Dernière date lue : \(Fmt.date(d))" }
            return "Capture, rangée dans \(s.kind.title.prefix(1).lowercased() + s.kind.title.dropFirst())"
        case .meme: return "Image avec du texte, sans doute pas une de tes photos"
        case .note: return analysisCache[it.id]?.family == .prix ? "Photo d'un prix ou d'un rayon" : "Photo d'une étiquette ou d'un numéro"
        case .plat: return "Photo d'un plat"
        case .animal: return "Photo d'un animal"
        case .lieu: return "Photo d'un lieu"
        case .gens: return "Photo de personnes"
        case .vehicule: return "Photo d'un véhicule"
        case .plante: return "Photo d'une plante"
        case .dessin: return "Dessin"
        case .short: return "Moins de 3 secondes, peut-être lancée par erreur"
        case .document:
            switch analysisCache[it.id]?.family {
            case .ticket: return "Ressemble à un ticket de caisse"
            case .ecran: return "Photo d'un écran"
            case .tableau: return "Photo d'un tableau ou d'une présentation"
            case .capture: return "Ressemble à une capture d'écran"
            default: return "Ressemble à un document"
            }
        }
    }

    // MARK: Filet de sécurité

    /// Pourquoi cet élément mérite un dernier regard. Peu d'alertes, sinon plus personne ne les lit.
    func caution(for it: MediaItem) -> String? {
        if marks.duplicateExtras.contains(it.id) || marks.copies.contains(it.id) || marks.burstExtras.contains(it.id) || it.isScreenshot || it.isScreenRecording { return nil }
        if copies[it.id] != nil { return nil }   // la copie reste dans la galerie
        // Une seule alerte par moment, pas une par photo
        if decisions[it.id] == .delete, let m = emptied(by: it) { return m.items.first?.id == it.id ? "Moment vidé" : nil }
        if marks.utility.contains(it.id) { return "Document ?" }
        if lonely.contains(it.id) { return "Seul de ce jour" }
        return nil
    }

    // MARK: Décisions

    /// Un élément mis en favori après coup sort de la corbeille
    var binItems: [MediaItem] { bin.sorted { $0.size > $1.size } }
    private var bin: [MediaItem] { binNow.items }
    var binBytes: Int64 { binNow.bytes }
    var binCount: Int { binNow.items.count }
    /// Lue plusieurs fois par geste, recalculée une seule fois par choix
    @ObservationIgnored private var binCache: (items: [MediaItem], bytes: Int64)?
    private var binNow: (items: [MediaItem], bytes: Int64) {
        _ = items; _ = decisions   // le cache n'est pas observé : on dépend de ses sources
        if let c = binCache { return c }
        let l = decisions.compactMap { $0.value == .delete ? byId[$0.key] : nil }.filter { !$0.isProtected }
        let c = (items: l, bytes: l.reduce(Int64(0)) { $0 + $1.size })
        binCache = c
        return c
    }
    var totalBytes: Int64 { items.reduce(0) { $0 + $1.size } }
    var reviewedCount: Int { decisions.count }

    /// `learn` : faux quand ce n'est pas un vrai choix de tri (original remplacé par sa copie compressée)
    func decide(_ it: MediaItem, _ d: Decision?, learn: Bool = true) {
        if learn { self.learn(it, d) }
        let wasFavorite = decisions[it.id] == .favorite
        if let d { decisions[it.id] = d; setLater(it, false) } else { decisions.removeValue(forKey: it.id) }
        if d == .delete, keepers.contains(it.id) { applyAnalysisCache() }
        if wasFavorite != (d == .favorite) {   // annuler un favori le retire aussi de Photos
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest(for: it.asset).isFavorite = d == .favorite
            }, completionHandler: nil)
        }
        saveStateSoon()
    }

    func isLater(_ it: MediaItem) -> Bool { marks.later.contains(it.id) }
    /// Mettre de côté : ni gardé ni jeté, à revoir plus tard
    func setLater(_ it: MediaItem, _ on: Bool) {
        guard marks.later.contains(it.id) != on else { return }
        if on { marks.later.insert(it.id) } else { marks.later.remove(it.id) }
        saveStateSoon()
    }

    private func learn(_ it: MediaItem, _ d: Decision?) {
        if let old = learned.removeValue(forKey: it.id) { habits.learn(old.trait, binned: old.binned, undo: true) }
        Taste.shared.learn(it.id, d.map { $0 == .delete }); guessSoon()
        guard let d, let t = trait(for: it) else { return }
        habits.learn(t, binned: d == .delete)
        learned[it.id] = (t, d == .delete)
    }
    /// Les totaux arrivent un instant après une réponse : la question à laquelle on vient de répondre disparaît tout de suite
    var question: TopicPile? { home.question.flatMap { habits.answers?[$0.topic.title] == nil ? $0 : nil } }
    /// Les images de la question, sans celles dont le sort est déjà connu : autant que le nombre annoncé
    func asked(_ q: TopicPile) -> [MediaItem] { kin(q.topic).filter { !marks.spared.contains($0.id) && !marks.disliked.contains($0.id) } }
    #if DEBUG
    nonisolated static let askFrom = ProcessInfo.processInfo.environment["TRI_ASK"].flatMap { Int($0) } ?? 12
    #else
    nonisolated static let askFrom = 12
    #endif
    /// Ce que Baz a su nommer dans ta galerie
    private(set) var recognised = 0
    /// « Baz s'est trompé » : rend le nombre d'images corrigées
    func correct(_ ids: [String], _ t: Topic) -> Int {
        let n = Senses.shared.refuse(ids, t.title)
        kindred.names = kindred.names.filter { !Senses.shared.isRefused($0.key, Vocabulary.shared.photos[$0.value].name) }
        applyAnalysisCache()
        return n
    }
    /// `nil` : Baz redemandera
    func answer(_ genre: String, bins: Bool?) {
        var a = habits.answers ?? [:]; a[genre] = bins
        habits.answers = a.isEmpty ? nil : a
        applyAnalysisCache(); saveState()
    }
    func forgetHabits() { habits = Habits(); learned = [:]; guessing?.cancel(); Taste.shared.forget(); guess = Taste.Guess(); applyAnalysisCache(); saveState() }

    func restoreAll() {
        for it in binItems { learn(it, nil) }
        decisions = decisions.filter { $0.value != .delete }
        saveState()
    }

    /// Ce que vider la corbeille ferait vraiment gagner, copies compressées déduites
    var binNetBytes: Int64 { bin.reduce(0) { $0 + $1.size - (copies[$1.id] ?? 0) } }

    /// Supprime les éléments de la corbeille. iOS affiche sa propre confirmation ;
    /// les photos vont dans « Supprimés récemment » (récupérables 30 jours).
    func emptyBin() async -> (ok: Bool, bytes: Int64, count: Int) {
        await delete(Set(binItems.map(\.id)))
    }

    /// Supprime pour de vrai une sélection (iOS demande confirmation).
    func delete(_ ids: Set<String>) async -> (ok: Bool, bytes: Int64, count: Int) {
        // On relit l'état actuel dans Photos : ni élément disparu, ni favori ajouté entre-temps
        var fresh: [PHAsset] = []
        PHAsset.fetchAssets(withLocalIdentifiers: Array(ids), options: nil).enumerateObjects { a, _, _ in if !a.isCherished { fresh.append(a) } }
        let assets = fresh, bin = assets.compactMap { byId[$0.localIdentifier] }
        guard !bin.isEmpty else { return (false, 0, 0) }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(assets as NSArray)
            }
        } catch {
            return (false, 0, 0)
        }
        let bytes = bin.reduce(0) { $0 + $1.size }
        let gone = Set(bin.map(\.id))
        items.removeAll { gone.contains($0.id) }
        netFreed += bin.reduce(0) { $0 + $1.size - (copies[$1.id] ?? 0) }
        for id in gone { copies.removeValue(forKey: id) }
        decisions = decisions.filter { !gone.contains($0.key) }
        freedTotal += bytes
        history.insert(HistoryEntry(date: Date(), count: bin.count, bytes: bytes), at: 0)
        computeGroups(); applyAnalysisCache(); await sorter.done()
        saveState()
        return (true, bytes, bin.count)
    }

    /// La copie est dans Photos : l'original va dans la corbeille de Tri
    func replace(_ original: MediaItem, by copy: (size: Int64, newId: String?), compressed: Bool = true) {
        if compressed, let id = copy.newId { compressedIds.insert(id) }
        copies[original.id] = copy.size
        decide(original, .delete, learn: false)
        saveState()
    }

    /// Toutes les vidéos que le studio peut traiter : ni favorites, ni déjà compressées, ni déjà triées
    var studioVideos: [MediaItem] { items.filter { $0.isVideo && $0.duration > 0 && isPending($0) && !compressedIds.contains($0.id) } }

    /// Vidéos qui valent la peine d'être compressées, les plus rentables d'abord
    nonisolated private static func compressible(_ left: [MediaItem], _ done: Set<String>) -> [MediaItem] {
        left.filter { Compressor.worthIt($0, done: done) }.map { ($0, $0.size - Compressor.estimate($0)) }.sorted { $0.1 > $1.1 }.map(\.0)
    }

    var hasTwins: Bool { similarGroups.contains { g in g.contains { decisions[$0.id] == nil && !$0.isProtected } } }

    /// Groupes à comparer, sans ceux déjà entièrement triés
    func compareGroups(for c: Category) -> [[MediaItem]] {
        #if DEBUG
        // Le simulateur ne calcule pas les ressemblances : on compare des photos qui se suivent
        if ProcessInfo.processInfo.environment["TRI_SCREEN"] == "faces" {
            let p = items.filter { !$0.isVideo && !$0.isScreenshot }.prefix(12)
            return stride(from: 0, to: p.count, by: 4).map { Array(p.dropFirst($0).prefix(4)) }
        }
        #endif
        let src = c == .bursts ? burstGroups : c == .scenes ? sceneGroups : similarGroups
        return src.filter { g in g.contains { decisions[$0.id] == nil && !$0.isProtected } }
    }

    /// Note de qualité pour suggérer la meilleure photo (aide, pas un verdict)
    func qualityScore(_ it: MediaItem) -> Float? {
        analysisCache[it.id]?.score
    }

    #if DEBUG
    /// Sur trois photos : la mieux notée reste ; si on la jette, une autre reste ; une copie ne part jamais avec sa bonne version. Rien n'est enregistré.
    func checkChoice() -> [String] {
        let p = items.filter { !$0.isVideo && !$0.isScreenshot && !$0.isProtected && !duplicateExtras.contains($0.id) && !burstExtras.contains($0.id) && !compressedIds.contains($0.id) }.sorted { $0.date < $1.date }.prefix(3).map(\.id)
        guard p.count == 3 else { return ["pas assez de photos"] }
        let old = (analysisCache, copyOf, decisions, habits)
        defer { (analysisCache, copyOf, decisions, habits) = old; applyNow() }
        var out: [String] = []
        func note(_ q: Float, _ close: Bool) -> AnalysisResult { AnalysisResult(lum: 100, quality: q, similarToPrevious: close, soft: 0.1, aiBlurry: nil, kind: nil, seen: Analyzer.version, blank: false, light: false) }
        func expect(_ t: String, _ sim: Set<Int>, _ cop: Set<Int>) {
            applyNow()
            let s = Set(p.indices.filter { marks.similarExtras.contains(p[$0]) }), c = Set(p.indices.filter { marks.copies.contains(p[$0]) })
            out.append("\(s == sim && c == cop ? "ok" : "RATE \(s) \(c)") \(t)")
        }
        decisions = [:]; copyOf = [:]
        analysisCache = [p[0]: note(0.1, false), p[1]: note(0.9, true), p[2]: note(0.3, true)]
        expect("la meilleure reste, pas la premiere", [0, 2], [])
        decisions = [p[1]: .delete]
        expect("la meilleure jetee, la suivante reste", [0, 1], [])
        decisions = [:]; copyOf = [p[0]: p[1]]
        expect("la petite copie part, sa bonne version reste", [2], [0])
        analysisCache[p[2]]?.quality = 1
        expect("la bonne version est proposee, donc pas sa copie", [1], [])
        // Papiers d'identité et goûts, à travers les vrais groupes du bilan
        func groups(_ f: Family, blurry: Bool = false) -> [String] {
            for i in p { analysisCache[i] = note(0.5, false); analysisCache[i]?.family = f; if blurry { analysisCache[i]?.kind = .floue } }
            applyNow()
            return expressGroups().filter { g in g.items.contains { p.contains($0.id) } }.map(\.id)
        }
        func check(_ t: String, _ ok: Bool, _ g: [String]) { out.append("\(ok ? "ok" : "RATE \(g)") \(t)") }
        copyOf = [:]; habits = Habits()
        var g = groups(.autre, blurry: true); check("une photo floue est proposee", !g.isEmpty, g)
        g = groups(.identite, blurry: true); check("une carte d'identite floue ne l'est jamais", g.isEmpty, g)
        g = groups(.plat); check("sans habitude, un plat n'est pas propose", !g.contains("taste"), g)
        for t in [Trait.plat, .gens] { for _ in 0..<8 { habits.learn(t, binned: true) } }
        g = groups(.plat); check("8 plats jetes : les plats sont proposes", g.contains("taste"), g)
        g = groups(.gens); check("8 personnes jetees : les gens ne le sont pas", !g.contains("taste"), g)
        habits.learn(.plat, binned: false); habits.learn(.plat, binned: false); habits.learn(.plat, binned: false)
        g = groups(.plat); check("trop de plats gardes : on arrete", !g.contains("taste"), g)
        // Tes réponses à la question de l'IA
        habits = Habits(); habits.answers = [Family.plat.plural: true]
        g = groups(.plat); check("oui je les jette : proposes, jamais coches", g.contains("taste") && expressGroups().first { $0.id == "taste" }?.suggested.isEmpty == true, g)
        g = groups(.gens); check("la reponse sur les plats ne touche pas les personnes", !g.contains("taste"), g)
        habits.answers = [Family.gens.plural: true]
        g = groups(.gens); check("meme avec un oui, les personnes ne sont pas proposees", !g.contains("taste"), g)
        habits.answers = [Family.plat.plural: false]; for _ in 0..<10 { habits.learn(.plat, binned: true) }
        g = groups(.plat); check("non je les garde : passe avant les habitudes", !g.contains("taste"), g)
        g = groups(.plat, blurry: true); check("non je les garde : une ratee reste signalee", g.contains("blur") || g.contains("sim"), g)
        let anciens = try? JSONDecoder().decode(Habits.self, from: Data(#"{"tallies":{"plat":{"kept":1,"binned":9}}}"#.utf8))
        check("les habitudes deja enregistrees se relisent", anciens?.outOfTen(.plat) == 9 && anciens?.answers == nil, [])
        // Tout ce que l'IA a vraiment reconnu ici comme papier d'identité
        (analysisCache, copyOf, decisions, habits) = old; applyNow()
        let real = items.filter { analysisCache[$0.id]?.family == .identite }.map(\.id)
        g = expressGroups().filter { g in g.items.contains { real.contains($0.id) && !duplicateExtras.contains($0.id) } }.map(\.id)
        let things = expressGroups().filter { $0.id.hasPrefix("thing") }, seen = things.flatMap(\.items), limit = Date().addingTimeInterval(-179 * 86_400)
        let wrong = things.filter { !$0.suggested.isEmpty }.map(\.title) + seen.filter { $0.date > limit || $0.isProtected || marks.identity.contains($0.id) || Senses.shared.label($0.id)?.subjects.contains { Vocabulary.shared.photos[$0].people } == true }.map(\.id)
        check("\(marks.objects.count) photo(s) d'objets, \(seen.count) de plus de 6 mois proposee(s), sans personne ni favori, jamais cochees", wrong.isEmpty, wrong)
        check("\(real.count) papier(s) d'identite reconnu(s) dans la galerie, aucun propose", g.isEmpty, g)
        return out
    }
    #endif

    func resetDecisions() { decisions = [:]; saveState() }

    /// Met plusieurs éléments à la corbeille d'un coup (rien n'est supprimé ici)
    func moveToBin(_ ids: Set<String>) {
        for id in ids { if let it = byId[id] { learn(it, .delete) } }
        decisions.merge(ids.map { ($0, .delete) }) { $1 }
        if !keepers.isDisjoint(with: ids) { applyAnalysisCache() }
        marks.later.subtract(ids)
        saveState()
    }

    // MARK: Nettoyage express

    /// Le lot préparé par « Nettoyer pour moi »
    func expressGroups() -> [ExpressGroup] { ExpressGroup.all(items.filter(isPending), marks) }
    struct Lot { var groups: [ExpressGroup] = []; var cuts: [MediaItem] = []; var videos: [MediaItem] = [] }
    /// Le même, avec ce qu'on peut alléger, calculé à côté : l'écran s'ouvre sans attendre
    func lot() async -> Lot {
        let (items, decisions, marks, looks, done) = (items, decisions, marks, looks, compressedIds)
        return await Task.detached(priority: .userInitiated) {
            let left = items.filter { decisions[$0.id] == nil && !$0.isProtected }
            return Lot(groups: ExpressGroup.all(left, marks), cuts: Self.cuttable(left, looks, done), videos: Self.compressible(left, done))
        }.value
    }

    // MARK: Sauvegarde

    private var saveTask: Task<Void, Never>?
    private func saveStateSoon() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            if Task.isCancelled { return }
            self?.saveState()
        }
    }
    /// Écrit hors du fil principal, dans l'ordre. `wait` : l'app va être suspendue, on attend la fin de l'écriture.
    func saveState(wait: Bool = false) {
        #if DEBUG
        if Bench.frozen { return }   // essais sur une vraie galerie : aucun choix n'est écrit
        #endif
        let s = SavedState(decisions: decisions, freedTotal: freedTotal, history: history, compressed: Array(compressedIds), habits: habits, copies: copies, netFreed: netFreed, later: Array(marks.later))
        Self.writer.async { Store.save(s, "state.json") }
        if wait { Self.writer.sync {} }
    }
    nonisolated private static let writer = DispatchQueue(label: "tri.state", qos: .userInitiated)
    private func loadState() {
        if let s = Store.load(SavedState.self, "state.json") {
            decisions = s.decisions; freedTotal = s.freedTotal; history = s.history; compressedIds = Set(s.compressed ?? [])
            habits = s.habits ?? Habits(); copies = s.copies ?? [:]; netFreed = s.netFreed ?? 0; marks.later = Set(s.later ?? [])
            #if DEBUG
            if ProcessInfo.processInfo.environment["TRI_ASK"] != nil { habits.answers = nil }   // l'essai repart sans réponse
            #endif
        }
    }
}

// MARK: - Persistance (petits fichiers JSON, aucune photo stockée)

struct SizeInfo: Codable { let size: Int64; let name: String; let mod: Double; var motion: Int64? = nil }
struct AnalysisResult: Codable {
    let lum: Float
    /// Note d'Apple, seulement pour les photos d'un groupe à comparer
    var quality: Float?
    var similarToPrevious: Bool
    /// 0,5 = très net, 0,9 = flou. Vide : seule une trop petite version est sur l'iPhone, on ne juge pas.
    var soft: Float? = nil
    /// Avis de l'IA de l'iPhone, demandé seulement quand la mesure hésite
    var aiBlurry: Bool? = nil
    /// Ce que l'IA de Bazarde a reconnu, et sa version
    var kind: PhotoAI.Kind? = nil
    var family: Family? = nil
    var seen: Int? = nil
    /// Une seule couleur partout : mur, poche, plafond
    var blank: Bool? = nil
    /// Un point clair dans le noir : la lune, une bougie, un concert
    var light: Bool? = nil
    var isDark: Bool { light != true && (lum < 18 || kind == .noire) }
    var isBlurry: Bool { isDark || blank == true || kind == .doigt || (aiBlurry ?? (kind == .floue || (soft ?? 0) >= Analyzer.blurThreshold)) }
    var isUpToDate: Bool { seen == Analyzer.version }
    var score: Float { quality ?? 1 - (soft ?? 1) }
}
struct SavedState: Codable { let decisions: [String: Decision]; let freedTotal: Int64; let history: [HistoryEntry]; var compressed: [String]? = nil; var habits: Habits? = nil; var copies: [String: Int64]? = nil; var netFreed: Int64? = nil; var later: [String]? = nil }

enum Store {
    static var dir: URL {
        var u = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        #if DEBUG
        if Bench.times > 1 { u.append(path: "gros") }   // la fausse grosse galerie ne se mélange jamais à la vraie
        #endif
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
    static func save<T: Encodable>(_ v: T, _ name: String) {
        if let d = try? JSONEncoder().encode(v) { try? d.write(to: dir.appendingPathComponent(name), options: .atomic) }
    }
    static func load<T: Decodable>(_ t: T.Type, _ name: String) -> T? {
        guard let d = try? Data(contentsOf: dir.appendingPathComponent(name)) else { return nil }
        return try? JSONDecoder().decode(t, from: d)
    }
}

final class ChangeObserver: NSObject, PHPhotoLibraryChangeObserver, @unchecked Sendable {
    struct Change { let listChanged: Bool; let edited: [PHAsset] }
    private let onChange: (Change) -> Void
    private let lock = NSLock()
    private var watched: PHFetchResult<PHAsset>?
    init(_ f: @escaping (Change) -> Void) { onChange = f }
    func watch(_ r: PHFetchResult<PHAsset>) { lock.withLock { watched = r } }
    func photoLibraryDidChange(_ changeInstance: PHChange) {
        let d: PHFetchResultChangeDetails<PHAsset>? = lock.withLock {
            guard let w = watched, let d = changeInstance.changeDetails(for: w) else { return nil }
            watched = d.fetchResultAfterChanges
            return d
        }
        guard let d else { return }
        let list = !d.hasIncrementalChanges || d.insertedIndexes?.isEmpty == false || d.removedIndexes?.isEmpty == false
        if list || !d.changedObjects.isEmpty { onChange(Change(listChanged: list, edited: d.changedObjects)) }
    }
}

// MARK: - Analyse d'une photo (100 % locale)

struct AnalysisOutput {
    let soft: Float?
    let lum: Float
    let kind: PhotoAI.Kind?
    let family: Family?
    let blank: Bool
    let light: Bool
    let sketch: Data?
}

extension VNFeaturePrintObservation {
    var floats: [Float]? {
        guard elementType == .float, elementCount == Prints.length else { return nil }
        return data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    }
}

/// Travail lourd et bloquant sur de vrais fils : dans les tâches Swift, plusieurs appels bloquants à Photos peuvent se figer entre eux
/// Un seul calcul à la fois. Demandé dix fois pendant qu'il tourne, il ne repart qu'une fois, avec les dernières valeurs.
@MainActor
final class Latest {
    private var again = false, task: Task<Void, Never>?
    func run(_ work: @escaping @MainActor () async -> Void) {
        again = true
        guard task == nil else { return }
        task = Task { while again { again = false; await work() }; task = nil }
    }
    func done() async { while let t = task { await t.value } }
}

enum Lanes {
    /// Des paquets de `size`, mais les premiers tout petits : la première photo lue se voit tout de suite, pas après 48
    static func cuts(_ n: Int, _ size: Int) -> [Range<Int>] {
        let edges = [0, size / 6, size / 2] + Array(stride(from: size, to: n, by: size))
        return edges.filter { $0 < n }.enumerated().map { i, a in a..<min(n, i + 1 < edges.count ? edges[i + 1] : n) }
    }
    /// L'écran d'analyse est affiché : toute la puissance. Sinon la personne trie : Baz lui laisse un peu de place.
    nonisolated(unsafe) static var watched = false
    static func run(_ n: Int, width: Int, rush: Bool = false, _ work: @escaping @Sendable (Int) -> Void) async {
        guard n > 0 else { return }
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            let q = OperationQueue()
            // Quelqu'un attend, et iOS ralentit déjà la puce tout seul. Se brider en plus triple l'attente : seulement si l'iPhone est brûlant.
            let heat = ProcessInfo.processInfo.thermalState
            let full = rush || watched
            q.maxConcurrentOperationCount = heat == .critical ? 1 : heat == .serious ? min(2, width) : full ? width : min(3, width)
            q.qualityOfService = heat == .critical || !full ? .utility : .userInitiated
            for i in 0..<n { q.addOperation { autoreleasepool { work(i) } } }
            q.addBarrierBlock { c.resume() }
        }
    }
}

/// Résultats rangés depuis plusieurs fils
final class Found<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var d: [Int: T] = [:]
    func set(_ i: Int, _ v: T) { lock.withLock { d[i] = v } }
    var all: [Int: T] { lock.withLock { d } }
}

final class Analyzer: @unchecked Sendable {
    static let shared = Analyzer()
    /// Change quand l'analyse ou le modèle change : les photos déjà vues sont relues une fois
    static let version = PhotoAI.version * 10 + 2
    static let blurThreshold: Float = 0.82
    static let similarThreshold: Float = 0.32
    private let manager = PHImageManager.default()
    private let opts: PHImageRequestOptions = {
        let o = PHImageRequestOptions()
        o.isSynchronous = true
        o.deliveryMode = .highQualityFormat
        o.resizeMode = .fast
        o.isNetworkAccessAllowed = false   // on ne télécharge rien depuis iCloud
        return o
    }()

    func image(_ asset: PHAsset, side: CGFloat = 512) -> CGImage? {
        var cg: CGImage?
        manager.requestImage(for: asset, targetSize: CGSize(width: side, height: side), contentMode: .aspectFit, options: opts) { img, _ in
            cg = img?.cgImage
        }
        return cg
    }

    /// La meilleure version déjà sur l'iPhone. Avec « Optimiser le stockage », il ne reste parfois qu'une petite image.
    func local(_ asset: PHAsset) -> CGImage? {
        if let g = image(asset) { return g }
        let o = PHImageRequestOptions()
        o.isSynchronous = true; o.deliveryMode = .fastFormat; o.resizeMode = .fast; o.isNetworkAccessAllowed = false
        var cg: CGImage?
        manager.requestImage(for: asset, targetSize: CGSize(width: 512, height: 512), contentMode: .aspectFit, options: o) { img, _ in cg = img?.cgImage }
        return cg.flatMap { max($0.width, $0.height) >= 100 ? $0 : nil }
    }

    /// Le coup d'œil : ce qui suffit pour trouver
    func analyze(_ asset: PHAsset) -> AnalysisOutput? {
        guard let cg = local(asset) else { return nil }
        let (soft, lum) = Sharpness.measure(cg), empty = Blank.photo(cg), small = max(cg.width, cg.height) < 400, px = PhotoAI.pixels(cg)
        var kind = PhotoAI.kind(px)
        if small, kind == .floue { kind = nil }   // une vignette agrandie paraît toujours floue
        if kind?.isMiss == false { kind = nil }   // ce que montre la photo, c'est le Cerveau qui le dit
        // Sur une photo ratée, seule compte la protection des papiers d'identité
        let saw = empty.blank ? nil : Family.look(cg, px), family = saw?.family.flatMap { kind == nil || $0 == .identite ? $0 : nil }
        if let saw, kind == nil { Senses.shared.set(asset.localIdentifier, saw.sense, guarded: saw.family == .identite) }
        return AnalysisOutput(soft: small ? nil : soft, lum: lum, kind: kind, family: family, blank: empty.blank, light: empty.light, sketch: Sketches.draw(cg))
    }
    /// Range une capture. Rend quelque chose seulement si elle semble vide : là, son texte est lu tout de suite pour en être sûr.
    func see(_ asset: PHAsset) -> ShotInfo? {
        guard let cg = local(asset), let saw = Family.look(cg) else { return nil }
        Senses.shared.set(asset.localIdentifier, saw.sense, guarded: saw.family == .identite)
        return Blank.isBlank(cg, trim: 0.08).blank ? ShotSorter.read(asset) : nil
    }
    /// Empreinte de Vision : lente, sert seulement à comparer
    func print(_ asset: PHAsset) -> [Float]? {
        guard let cg = local(asset) else { return nil }
        let r = VNGenerateImageFeaturePrintRequest()
        try? VNImageRequestHandler(cgImage: cg, options: [:]).perform([r])
        return r.results?.first?.floats
    }
    func quality(_ asset: PHAsset) -> Float? {
        guard #available(iOS 18.0, *), let cg = local(asset) else { return nil }
        let r = VNCalculateImageAestheticsScoresRequest()
        try? VNImageRequestHandler(cgImage: cg, options: [:]).perform([r])
        return r.results?.first?.overallScore
    }
}

// MARK: - Formatage

enum Fmt {
    static func size(_ b: Int64) -> String {
        let f = ByteCountFormatter()
        f.countStyle = .file
        f.allowedUnits = [.useKB, .useMB, .useGB, .useTB]
        f.allowsNonnumericFormatting = false   // « 0 ko », pas « Zéro ko »
        return f.string(fromByteCount: b)
    }
    /// « 195,9 » et « Mo »
    static func parts(_ b: Int64) -> (value: String, unit: String) {
        let s = size(b)
        guard let i = s.lastIndex(where: \.isWhitespace) else { return (s, "") }
        return (String(s[..<i]), String(s[s.index(after: i)...]))
    }
    static func date(_ d: Date) -> String {
        d.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "fr_FR")))
    }
    static func dateTime(_ d: Date) -> String {
        d.formatted(.dateTime.weekday(.abbreviated).day().month(.wide).year().hour().minute().locale(Locale(identifier: "fr_FR")))
    }
    static func duration(_ t: TimeInterval) -> String {
        let s = Int(t.rounded())
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s % 3600 / 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
    static func count(_ n: Int) -> String { n.formatted(.number.locale(Locale(identifier: "fr_FR"))) }
    /// « 1 élément », « 12 éléments »
    static func items(_ n: Int, _ singular: String = "élément", _ plural: String = "éléments") -> String {
        "\(count(n)) \(n > 1 ? plural : singular)"
    }
}

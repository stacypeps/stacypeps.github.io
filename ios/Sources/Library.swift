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
    case later, heaviest, videos, live, duplicates, bursts, similar, scenes, blurry, failedVideos, screenshots, utility, screenRecordings, shortVideos, old, all
    var id: String { rawValue }

    var title: String {
        switch self {
        case .later: return "À revoir"
        case .heaviest: return "Les plus lourds"
        case .videos: return "Vidéos volumineuses"
        case .live: return "Live Photos"
        case .duplicates: return "Doublons exacts"
        case .bursts: return "Rafales"
        case .similar: return "Photos similaires"
        case .scenes: return "Même scène, autre jour"
        case .blurry: return "Photos ratées"
        case .failedVideos: return "Vidéos ratées"
        case .screenshots: return "Captures d'écran"
        case .utility: return "Tickets, docs, notes"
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
        case .bursts: return "Les photos non choisies de tes rafales"
        case .similar: return "Prises à la suite, à comparer"
        case .scenes: return "La même chose, photographiée à des moments différents"
        case .blurry: return "Floues, noires, vides ou un doigt devant, à vérifier"
        case .failedVideos: return "Noires, floues, cachées ou sans rien qui bouge"
        case .screenshots: return "Rangées par usage : codes, billets, colis, conversations"
        case .utility: return "Photos de reçus, papiers, écrans"
        case .screenRecordings: return "Souvent très lourds"
        case .shortVideos: return "Moins de 3 secondes, peut-être lancées par erreur"
        case .old: return "Fais le tri dans tes souvenirs"
        case .all: return "De la plus récente à la plus ancienne"
        }
    }
    /// Catégories qui dépendent de l'analyse d'image (en arrière-plan)
    var needsAnalysis: Bool { self == .similar || self == .scenes || self == .blurry || self == .failedVideos || self == .utility }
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

    func matches(_ it: MediaItem, _ c: Category, old: Date) -> Bool {
        switch c {
        case .later: return later.contains(it.id)
        case .heaviest, .all: return true
        case .videos: return it.isVideo
        case .live: return it.motion > 0
        case .duplicates: return duplicateExtras.contains(it.id)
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
    var moments: [PendingMoment] = []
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
            let gain = Compressor.worthIt(it, done: compressed) ? it.size - Compressor.estimate(it) : 0
            compressGain += gain
            let flagged = it.isScreenshot || it.isScreenRecording || marks.duplicateExtras.contains(it.id) || marks.burstExtras.contains(it.id)
                || marks.similarExtras.contains(it.id) || marks.blurry.contains(it.id) || marks.failedVideos.contains(it.id)
            potential += flagged ? it.size : gain + it.motion
        }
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
    case category(Category), moment(Moment), year(Int), month(Int), list(title: String, items: [MediaItem]), smart, sprint, pile(PileKind)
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
    var items: [MediaItem] = [] { didSet { byId = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }); binCache = nil; homeChanged() } }
    @ObservationIgnored private var byId: [String: MediaItem] = [:]
    var scanning = false
    /// Seules les dernières photos sont lues : on peut déjà trier, pas encore compter
    private(set) var partial = true
    var scanProgress: Double = 0
    var analysisProgress: Double? = nil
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
    private(set) var shots: [String: ShotInfo] = Store.load([String: ShotInfo].self, "shots.json") ?? [:]
    private(set) var shotProgress: Double?
    @ObservationIgnored private var shotTask: Task<Void, Never>?
    /// Ce que Bazarde a vu dans chaque vidéo
    private(set) var looks: [String: VideoLook] = Store.load([String: VideoLook].self, "videos.json") ?? [:]
    private(set) var videoProgress: Double?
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
        loadState()
        analysisCache = Store.load([String: AnalysisResult].self, "analysis.json") ?? [:]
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
        let opts = PHFetchOptions()
        opts.includeAllBurstAssets = true
        opts.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        opts.predicate = NSPredicate(format: "mediaType == %d OR mediaType == %d", PHAssetMediaType.image.rawValue, PHAssetMediaType.video.rawValue)
        let result = PHAsset.fetchAssets(with: opts)
        observer?.watch(result)
        let cache = Store.load([String: SizeInfo].self, "sizes.json") ?? [:]
        let total = result.count

        if items.isEmpty, total > 0 {
            let seen = Set(decisions.keys).union(marks.later)
            items = await Task.detached(priority: .userInitiated) { Self.latest(result, cache, skip: seen) }.value
        }
        let built: [MediaItem] = await Task.detached(priority: .userInitiated) { [weak self] in
            var out: [MediaItem] = []
            out.reserveCapacity(total)
            var fresh: [String: SizeInfo] = [:]
            for i in 0..<total {
                let a = result.object(at: i)
                let info = Self.weigh(a, cache)
                fresh[a.localIdentifier] = info
                out.append(MediaItem(id: a.localIdentifier, asset: a, size: info.size, filename: info.name, motion: info.motion ?? 0))
                if i % max(20, min(400, total / 100)) == 0 {
                    let p = Double(i) / Double(max(total, 1))
                    await MainActor.run { self?.scanProgress = p }
                }
            }
            Store.save(fresh, "sizes.json")
            return out
        }.value

        items = built
        partial = false
        // On oublie les décisions de photos qui n'existent plus
        let ids = Set(built.map(\.id))
        marks.later.formIntersection(ids)
        decisions = decisions.filter { ids.contains($0.key) }
        computeGroups()
        applyAnalysisCache()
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

    private var hashCache: [String: String] = Store.load([String: String].self, "hashes.json") ?? [:]
    private var hashTask: Task<Void, Never>?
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

    private func applyAnalysisCache() {
        var b = Set<String>(), u = Set<String>(), s = Set<String>()
        for it in items where !it.isVideo {
            guard let r = analysisCache[it.id] else { continue }
            if r.isBlurry { b.insert(it.id) }
            if r.isPaper && !it.isScreenshot { u.insert(it.id) }
            // Une copie faite par Tri ressemble forcément à son original : ne jamais proposer de la jeter
            if r.similarToPrevious && !duplicateExtras.contains(it.id) && !burstExtras.contains(it.id) && !compressedIds.contains(it.id) { s.insert(it.id) }
        }
        var m = marks
        m.failedVideos = Set(items.filter { $0.isVideo && !compressedIds.contains($0.id) && looks[$0.id]?.miss != nil }.map(\.id))
        m.blurry = b; m.utility = u; m.similarExtras = s
        marks = m
        // Groupes de photos similaires : suites de photos proches dans le temps et visuellement
        let photos = items.filter { !$0.isVideo && !$0.isScreenshot }.sorted { $0.date < $1.date }
        var groups: [[MediaItem]] = [], cur: [MediaItem] = []
        for p in photos {
            if let r = analysisCache[p.id], r.similarToPrevious, !cur.isEmpty, !burstExtras.contains(p.id), !duplicateExtras.contains(p.id), !compressedIds.contains(p.id) {
                cur.append(p)
            } else {
                if cur.count > 1 { groups.append(cur) }
                cur = [p]
            }
        }
        if cur.count > 1 { groups.append(cur) }
        similarGroups = groups.reversed()
    }

    /// Photos récentes d'abord, par paquets. Rien de ce qui est déjà fait n'est refait.
    private func startAnalysis() {
        let photos = items.filter { !$0.isVideo && !$0.isScreenshot }.sorted { $0.date < $1.date }, ids = photos.map(\.id)
        if !ids.isEmpty, analysing == ids { return }
        analysing = ids
        let before = analysisTask
        before?.cancel()
        analysisTask = Task.detached(priority: .utility) { [weak self] in
            await before?.value   // l'analyse interrompue enregistre d'abord ce qu'elle a trouvé
            guard !Task.isCancelled, var results = await self?.analysisCache else { return }
            var prints = Prints.load()
            prints.keepOnly(Set(ids))   // les photos supprimées n'ont plus d'empreinte
            let todo = photos.indices.reversed().filter { results[photos[$0].id]?.isUpToDate != true || !prints.has(photos[$0].id) }
            if !todo.isEmpty { await MainActor.run { self?.analysisProgress = 0 } }
            var unsaved = 0
            for start in stride(from: 0, to: todo.count, by: 64) {
                await Compressor.work.giveWay()
                if Task.isCancelled { break }
                let part = Array(todo[start..<min(start + 64, todo.count)]), found = Found<AnalysisOutput>()
                await Lanes.run(part.count, width: 4) { i in
                    if let a = Analyzer.shared.analyze(photos[part[i]].asset) { found.set(part[i], a) }
                }
                let fresh = found.all
                for (i, a) in fresh {
                    if let v = a.print?.floats { prints.set(photos[i].id, v) }
                    let old = results[photos[i].id]
                    results[photos[i].id] = AnalysisResult(lum: a.lum, quality: a.quality, utility: a.utility, similarToPrevious: old?.similarToPrevious ?? false, soft: a.soft,
                                                           aiBlurry: old?.soft == a.soft ? old?.aiBlurry : nil, kind: a.kind, seen: Analyzer.version, blank: a.blank, light: a.light)
                }
                // Chaque photo se compare à la précédente, dès que les deux empreintes sont là
                for i in Set(fresh.keys).union(fresh.keys.map { $0 + 1 }) where i > 0 && i < photos.count && photos[i].date.timeIntervalSince(photos[i - 1].date) < 120 {
                    if let d = prints.distance(photos[i].id, photos[i - 1].id) { results[photos[i].id]?.similarToPrevious = d < Analyzer.similarThreshold }
                }
                unsaved += part.count
                let last = start + 64 >= todo.count, p = Double(start + part.count) / Double(todo.count)
                await MainActor.run { if !Task.isCancelled { self?.analysisProgress = p } }
                if last || start == 0 || unsaved >= 1024 {   // regrouper toute la galerie coûte cher : pas à chaque paquet
                    unsaved = 0
                    await self?.keep(results, prints)
                }
            }
            if unsaved > 0 { await self?.keep(results, prints) }   // interrompue : on reprendra d'ici
            await self?.findScenes(photos, prints)
            await self?.askAI(photos)
            await MainActor.run { if !Task.isCancelled { self?.analysing = [] } }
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
    private func keep(_ r: [String: AnalysisResult], _ p: Prints) async {
        await Task.detached(priority: .utility) { Store.save(r, "analysis.json"); p.save() }.value
        analysisCache = r
        applyAnalysisCache()
    }

    /// Lit les nouvelles captures, les plus récentes d'abord. Reprend là où elle en était.
    private func readShots() {
        let all = items.filter(\.isScreenshot), ids = all.map(\.id)
        if !ids.isEmpty, reading == ids { return }
        reading = ids
        let before = shotTask
        before?.cancel()
        shotTask = Task.detached(priority: .utility) { [weak self] in
            await before?.value
            guard !Task.isCancelled, let known = await self?.shots else { return }
            let alive = Set(ids), todo = all.filter { known[$0.id]?.seen != ShotSorter.version }
            var out = known.filter { alive.contains($0.key) }
            await MainActor.run { self?.shotProgress = todo.isEmpty ? nil : 0 }
            for start in stride(from: 0, to: todo.count, by: 32) {
                await Compressor.work.giveWay()
                if Task.isCancelled { let snap = out; Store.save(snap, "shots.json"); await MainActor.run { self?.shots = snap }; return }
                let part = Array(todo[start..<min(start + 32, todo.count)]), found = Found<ShotInfo>()
                await Lanes.run(part.count, width: 2) { i in if let info = ShotSorter.read(part[i].asset) { found.set(i, info) } }
                for (i, info) in found.all { out[part[i].id] = info }
                let snap = out, p = Double(start + part.count) / Double(todo.count), save = start % 256 == 0 || p >= 1
                if save { Store.save(snap, "shots.json") }
                await MainActor.run { if !Task.isCancelled { if save { self?.shots = snap }; self?.shotProgress = p < 1 ? p : nil } }
            }
            await MainActor.run { if !Task.isCancelled { self?.reading = [] } }
        }
    }

    /// Regarde les vidéos en même temps que les photos, une à la fois, les plus lourdes d'abord : ce sont elles qui rapportent. Reprend là où elle en était.
    private func watchVideos() {
        let all = items.filter { $0.isVideo && !$0.isScreenRecording && $0.duration > 0 }.sorted { $0.size > $1.size }, ids = all.map(\.id)
        if !ids.isEmpty, watching == ids { return }
        watching = ids
        let before = videoTask
        before?.cancel()
        videoTask = Task.detached(priority: .utility) { [weak self] in
            await before?.value
            guard !Task.isCancelled, let known = await self?.looks else { return }
            func mod(_ it: MediaItem) -> Double { it.asset.modificationDate?.timeIntervalSince1970 ?? 0 }
            let alive = Set(ids), todo = all.filter { known[$0.id]?.version != VideoEye.version || known[$0.id]?.mod != mod($0) }
            var out = known.filter { alive.contains($0.key) }, unseen = 0
            await MainActor.run { self?.videoProgress = todo.isEmpty ? nil : 0 }
            for start in stride(from: 0, to: todo.count, by: 8) {
                await Compressor.work.giveWay()
                if Task.isCancelled { break }
                let part = Array(todo[start..<min(start + 8, todo.count)]), found = Found<VideoLook>()
                await Lanes.run(part.count, width: 1) { i in
                    if let a = VideoEye.local(part[i].asset), let l = VideoEye.look(a, duration: part[i].duration, mod: mod(part[i])) { found.set(i, l) }
                }
                for (i, l) in found.all { out[part[i].id] = l }
                unseen += part.count - found.all.count
                let snap = out, missing = unseen, p = Double(start + part.count) / Double(todo.count), show = start % 64 == 0 || p >= 1
                if show { Store.save(snap, "videos.json") }
                await MainActor.run {
                    guard !Task.isCancelled, let self else { return }
                    if show { self.looks = snap; self.applyAnalysisCache() }
                    self.unseenVideos = missing; self.videoProgress = p < 1 ? p : nil
                }
            }
            if Task.isCancelled { let snap = out; Store.save(snap, "videos.json"); await MainActor.run { self?.looks = snap }; return }
            await MainActor.run { self?.watching = [] }
        }
    }

    /// Passage à garder, de 0 à 1, quand le début ou la fin d'une vidéo est raté
    func cut(for it: MediaItem) -> ClosedRange<Double>? {
        guard let l = looks[it.id], l.miss == nil, let a = l.from, let b = l.to, it.duration > 0 else { return nil }
        let r = max(0, a / it.duration)...min(1, max(a, b) / it.duration)
        return r == 0...1 ? nil : r
    }
    /// Vidéos à raccourcir, celles qui rapportent le plus d'abord
    var cuttable: [MediaItem] { studioVideos.compactMap { v in cut(for: v).map { (v, Self.saved(v, $0)) } }.sorted { $0.1 > $1.1 }.map(\.0) }
    static func saved(_ it: MediaItem, _ r: ClosedRange<Double>) -> Int64 { Int64(Double(it.size) * (1 - (r.upperBound - r.lowerBound))) }

    /// Captures à trier, par usage. Celles qui n'ont pas pu être lues restent dans « toutes les captures ».
    var shotGroups: [(kind: ShotKind, items: [MediaItem])] {
        let by = Dictionary(grouping: queue(for: Category.screenshots).filter { shots[$0.id] != nil }) { shots[$0.id]!.current() }
        return ShotKind.allCases.compactMap { k in by[k].map { (k, $0) } }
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
        analysisProgress = nil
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
        }
    }

    /// Ce que tu as le plus de chances de jeter et qui libère le plus de place, d'abord
    private func smartOrder(_ n: Int) -> [MediaItem] {
        func score(_ it: MediaItem) -> Double { Double(it.size) * (trait(for: it).map(habits.tendency) ?? 0.2) }
        return Array(items.filter { isPending($0) && !marks.later.contains($0.id) }.map { ($0, score($0)) }.sorted { $0.1 > $1.1 }.prefix(n).map(\.0))
    }

    func plan(need: Int64) -> [PlanStep] {
        PlanStep.plan(need: need, items: items.filter(isPending), marks: marks, compressed: compressedIds)
    }

    func queue(for c: Category) -> [MediaItem] {
        let m = marks, old = Self.threeYearsAgo
        let list = items.filter { isPending($0) && m.matches($0, c, old: old) }
        switch c {
        case .heaviest, .videos, .duplicates, .blurry, .failedVideos, .screenRecordings: return list.sorted { $0.size > $1.size }
        case .live: return list.sorted { $0.motion > $1.motion }
        case .bursts, .similar, .scenes, .shortVideos: return list.sorted { $0.date > $1.date }
        case .later, .screenshots, .utility, .old: return list.sorted { $0.date < $1.date }
        case .all: return list
        }
    }

    nonisolated static var threeYearsAgo: Date { Calendar.current.date(byAdding: .year, value: -3, to: Date()) ?? .distantPast }

    // MARK: Chiffres de l'accueil

    @ObservationIgnored private var homeTask: Task<Void, Never>?
    /// Recalcul groupé et hors du fil principal : un swipe ne doit jamais attendre l'accueil.
    private func homeChanged() {
        homeTask?.cancel()
        homeTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard let self, !Task.isCancelled else { return }
            let (items, decisions, marks, moments, months, done) = (self.items, self.decisions, self.marks, self.moments, self.monthOf, self.compressedIds)
            let h = await Task.detached(priority: .userInitiated) {
                HomeStats(items: items, decisions: decisions, marks: marks, moments: moments, monthOf: months, compressed: done)
            }.value
            if !Task.isCancelled { self.home = h }
        }
    }

    /// Pourquoi Tri propose cet élément, en une phrase. Un indice, jamais un verdict.
    func reason(for it: MediaItem) -> String? {
        if let m = emptied(by: it) { return "La dernière qu'il te reste de ce moment : \(m.title.prefix(1).lowercased() + m.title.dropFirst())" }
        if let t = trait(for: it) {
            let why = sentence(t, it)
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
        if marks.burstExtras.contains(it.id) { return .burst }
        if marks.blurry.contains(it.id) { return .blurry }
        if marks.failedVideos.contains(it.id) { return .failedVideo }
        if marks.similarExtras.contains(it.id) { return .similar }
        if it.isScreenRecording { return .recording }
        if it.isScreenshot { return .screenshot }
        if it.isShortVideo { return .short }
        if marks.utility.contains(it.id) { return .document }
        return nil
    }

    private func sentence(_ t: Trait, _ it: MediaItem) -> String {
        switch t {
        case .duplicate: return "Copie identique d'un fichier que tu gardes"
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
        case .similar: return "Presque la même que la photo prise juste avant"
        case .recording: return "Enregistrement d'écran"
        case .screenshot:
            if let m = shots[it.id]?.miss { return m.reason }
            guard let s = shots[it.id], s.kind != .picture, s.kind != .text else { return "Capture d'écran" }
            if let d = s.last { return "Capture, billet ou rendez-vous. Dernière date lue : \(Fmt.date(d))" }
            return "Capture, rangée dans \(s.kind.title.prefix(1).lowercased() + s.kind.title.dropFirst())"
        case .short: return "Moins de 3 secondes, peut-être lancée par erreur"
        case .document:
            switch analysisCache[it.id]?.kind {
            case .ticket: return "Ressemble à un ticket de caisse"
            case .ecran: return "Photo d'un écran"
            case .capture: return "Ressemble à une capture d'écran"
            default: return "Ressemble à un document"
            }
        }
    }

    // MARK: Filet de sécurité

    /// Pourquoi cet élément mérite un dernier regard. Peu d'alertes, sinon plus personne ne les lit.
    func caution(for it: MediaItem) -> String? {
        if marks.duplicateExtras.contains(it.id) || marks.burstExtras.contains(it.id) || it.isScreenshot || it.isScreenRecording { return nil }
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
        guard let d, let t = trait(for: it) else { return }
        habits.learn(t, binned: d == .delete)
        learned[it.id] = (t, d == .delete)
    }
    func forgetHabits() { habits = Habits(); learned = [:]; saveState() }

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
        computeGroups(); applyAnalysisCache()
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
    var compressible: [MediaItem] {
        items.filter { decisions[$0.id] == nil && Compressor.worthIt($0) }
            .sorted { ($0.size - Compressor.estimate($0)) > ($1.size - Compressor.estimate($1)) }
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
        guard let r = analysisCache[it.id] else { return nil }
        return r.quality ?? 1 - (r.soft ?? 1)
    }

    func resetDecisions() { decisions = [:]; saveState() }

    /// Met plusieurs éléments à la corbeille d'un coup (rien n'est supprimé ici)
    func moveToBin(_ ids: Set<String>) {
        for id in ids { if let it = byId[id] { learn(it, .delete) } }
        decisions.merge(ids.map { ($0, .delete) }) { $1 }
        marks.later.subtract(ids)
        saveState()
    }

    // MARK: Nettoyage express

    /// Le lot préparé par « Nettoyer pour moi ». Un élément n'apparaît que dans un groupe. Seuls les groupes sûrs sont cochés.
    func expressGroups() -> [ExpressGroup] {
        let month = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? .distantPast
        var left = items.filter { decisions[$0.id] == nil && !$0.isProtected }, out: [ExpressGroup] = []
        func g(_ id: String, _ t: String, _ sub: String, sure: Bool = false, _ f: (MediaItem) -> Bool) {
            let l = left.filter(f)
            guard !l.isEmpty else { return }
            let taken = Set(l.map(\.id)); left.removeAll { taken.contains($0.id) }
            out.append(ExpressGroup(id: id, title: t, subtitle: sub, items: l.sorted { $0.size > $1.size }, preselected: sure))
        }
        g("dup", "Doublons exacts", "Copies identiques, une de chaque reste", sure: true) { self.duplicateExtras.contains($0.id) }
        g("void", "Captures noires ou vides", "Rien dessus, à part l'heure", sure: true) { it in self.shots[it.id].map { $0.miss == .black || $0.miss == .empty } ?? false }
        g("lock", "Captures par erreur", "Écran verrouillé ou écran d'accueil") { self.shots[$0.id]?.miss != nil }
        g("video", "Vidéos ratées", "Noires, floues, cachées ou sans rien qui bouge") { self.marks.failedVideos.contains($0.id) }
        g("blur", "Photos ratées", "Floues, noires, vides ou un doigt devant") { self.blurry.contains($0.id) && !self.burstExtras.contains($0.id) }
        g("burst", "Rafales non choisies", "La photo choisie de chaque rafale reste") { self.burstExtras.contains($0.id) }
        g("sim", "Presque identiques", "Prises à quelques secondes d'écart") { self.similarExtras.contains($0.id) }
        g("short", "Vidéos très courtes", "Moins de 3 secondes") { $0.isShortVideo }
        g("rec", "Enregistrements d'écran", "Souvent très lourds") { $0.isScreenRecording }
        g("shots", "Vieilles captures d'écran", "Plus d'un mois") { $0.isScreenshot && $0.date < month }
        return out.filter(\.preselected) + out.filter { !$0.preselected }.sorted { $0.bytes > $1.bytes }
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
        }
    }
}

// MARK: - Persistance (petits fichiers JSON, aucune photo stockée)

struct SizeInfo: Codable { let size: Int64; let name: String; let mod: Double; var motion: Int64? = nil }
struct AnalysisResult: Codable {
    let lum: Float
    let quality: Float?
    let utility: Bool
    var similarToPrevious: Bool
    /// 0,5 = très net, 0,9 = flou. Vide : photo analysée par une ancienne version, à refaire.
    var soft: Float? = nil
    /// Avis de l'IA de l'iPhone, demandé seulement quand la mesure hésite
    var aiBlurry: Bool? = nil
    /// Ce que l'IA de Bazarde a reconnu, et sa version
    var kind: PhotoAI.Kind? = nil
    var seen: Int? = nil
    /// Une seule couleur partout : mur, poche, plafond
    var blank: Bool? = nil
    /// Un point clair dans le noir : la lune, une bougie, un concert
    var light: Bool? = nil
    var isDark: Bool { light != true && (lum < 18 || kind == .noire) }
    var isBlurry: Bool { isDark || blank == true || kind == .doigt || (aiBlurry ?? (kind == .floue || (soft ?? 0) >= Analyzer.blurThreshold)) }
    var isPaper: Bool { utility || kind?.isPaper == true }
    var isUpToDate: Bool { soft != nil && seen == Analyzer.version }
}
struct SavedState: Codable { let decisions: [String: Decision]; let freedTotal: Int64; let history: [HistoryEntry]; var compressed: [String]? = nil; var habits: Habits? = nil; var copies: [String: Int64]? = nil; var netFreed: Int64? = nil; var later: [String]? = nil }

enum Store {
    static var dir: URL {
        let u = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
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
    let soft: Float
    let lum: Float
    let quality: Float?
    let utility: Bool
    let kind: PhotoAI.Kind?
    let blank: Bool
    let light: Bool
    let print: VNFeaturePrintObservation?
}

extension VNFeaturePrintObservation {
    var floats: [Float]? {
        guard elementType == .float, elementCount == Prints.length else { return nil }
        return data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    }
}

/// Travail lourd et bloquant sur de vrais fils : dans les tâches Swift, plusieurs appels bloquants à Photos peuvent se figer entre eux
enum Lanes {
    static func run(_ n: Int, width: Int, _ work: @escaping @Sendable (Int) -> Void) async {
        guard n > 0 else { return }
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            let q = OperationQueue()
            // L'app est ouverte et quelqu'un attend ; mais si l'iPhone chauffe, on ralentit
            let hot = ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue
            q.maxConcurrentOperationCount = hot ? min(2, width) : width; q.qualityOfService = hot ? .utility : .userInitiated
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
    static let version = PhotoAI.version * 10 + 1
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

    func analyze(_ asset: PHAsset) -> AnalysisOutput? {
        guard let cg = image(asset) else { return nil }
        let (soft, lum) = Sharpness.measure(cg), empty = Blank.photo(cg)
        let handler = VNImageRequestHandler(cgImage: cg, options: [:])
        let fpReq = VNGenerateImageFeaturePrintRequest()
        // Chaque mesure est indépendante : si l'une échoue, les autres restent valables
        try? handler.perform([fpReq])
        var quality: Float? = nil
        var utility = false
        if #available(iOS 18.0, *) {
            let aes = VNCalculateImageAestheticsScoresRequest()
            try? handler.perform([aes])
            if let o = aes.results?.first { quality = o.overallScore; utility = o.isUtility }
        }
        return AnalysisOutput(soft: soft, lum: lum, quality: quality, utility: utility, kind: PhotoAI.kind(cg), blank: empty.blank, light: empty.light, print: fpReq.results?.first)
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

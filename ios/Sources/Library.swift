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

    var isVideo: Bool { asset.mediaType == .video }
    var date: Date { asset.creationDate ?? .distantPast }
    var isScreenshot: Bool { asset.mediaSubtypes.contains(.photoScreenshot) }
    var isLive: Bool { asset.mediaSubtypes.contains(.photoLive) }
    var isScreenRecording: Bool {
        guard isVideo else { return false }
        let n = filename.lowercased()
        return n.hasPrefix("rpreplay") || n.contains("screenrecording") || n.contains("screen recording")
    }
    var isProtected: Bool { asset.isFavorite }
    var duration: TimeInterval { asset.duration }
    var resolution: String { "\(asset.pixelWidth) × \(asset.pixelHeight)" }

    static func == (a: MediaItem, b: MediaItem) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

enum Category: String, CaseIterable, Identifiable {
    case heaviest, videos, duplicates, bursts, similar, blurry, screenshots, utility, screenRecordings, old, all
    var id: String { rawValue }

    var title: String {
        switch self {
        case .heaviest: return "Les plus lourds"
        case .videos: return "Vidéos volumineuses"
        case .duplicates: return "Doublons exacts"
        case .bursts: return "Rafales"
        case .similar: return "Photos similaires"
        case .blurry: return "Flou potentiel"
        case .screenshots: return "Captures d'écran"
        case .utility: return "Tickets, docs, notes"
        case .screenRecordings: return "Enregistrements d'écran"
        case .old: return "Plus de 3 ans"
        case .all: return "Toute la galerie"
        }
    }
    var subtitle: String {
        switch self {
        case .heaviest: return "Les fichiers qui prennent le plus de place"
        case .videos: return "Les plus lourdes d'abord"
        case .duplicates: return "Copies identiques au fichier près, une est gardée"
        case .bursts: return "Les photos non choisies de tes rafales"
        case .similar: return "Prises à la suite, à comparer"
        case .blurry: return "Peut-être floues ou trop sombres, à vérifier"
        case .screenshots: return "Souvent inutiles après coup"
        case .utility: return "Photos de reçus, papiers, écrans"
        case .screenRecordings: return "Souvent très lourds"
        case .old: return "Fais le tri dans tes souvenirs"
        case .all: return "De la plus récente à la plus ancienne"
        }
    }
    var symbol: String {
        switch self {
        case .heaviest: return "scalemass.fill"
        case .videos: return "video.fill"
        case .duplicates: return "doc.on.doc.fill"
        case .bursts: return "square.stack.3d.down.right.fill"
        case .similar: return "square.on.square.dashed"
        case .blurry: return "camera.aperture"
        case .screenshots: return "iphone"
        case .utility: return "doc.text.fill"
        case .screenRecordings: return "record.circle"
        case .old: return "clock.arrow.circlepath"
        case .all: return "photo.stack.fill"
        }
    }
    var tint: Color {
        switch self {
        case .heaviest: return .orange
        case .videos: return .pink
        case .duplicates: return .yellow
        case .bursts: return .mint
        case .similar: return .cyan
        case .blurry: return .purple
        case .screenshots: return .blue
        case .utility: return .teal
        case .screenRecordings: return .red
        case .old: return .indigo
        case .all: return .gray
        }
    }
    /// Catégories qui dépendent de l'analyse d'image (en arrière-plan)
    var needsAnalysis: Bool { self == .similar || self == .blurry || self == .utility }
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
    let symbol: String
    let tint: Color
    let items: [MediaItem]
    let preselected: Bool
    var bytes: Int64 { items.reduce(0) { $0 + $1.size } }
}

enum CategorySection: CaseIterable {
    case priority, sort, other
    var title: String {
        switch self {
        case .priority: return "À examiner en priorité"
        case .sort: return "Pour faire du tri"
        case .other: return "Autres éléments"
        }
    }
    var categories: [Category] {
        switch self {
        case .priority: return [.videos, .duplicates, .screenshots]
        case .sort: return [.similar, .bursts, .blurry]
        case .other: return [.screenRecordings, .utility, .old, .all]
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
    var items: [MediaItem] = []
    var scanning = false
    var scanProgress: Double = 0
    var analysisProgress: Double? = nil
    var decisions: [String: Decision] = [:]
    var freedTotal: Int64 = 0
    var history: [HistoryEntry] = []
    /// Vidéos créées par la compression : on ne les propose plus
    var compressedIds: Set<String> = [] { didSet { Compressor.done = compressedIds } }

    // Résultats de détection
    var duplicateExtras: Set<String> = []
    var similarGroups: [[MediaItem]] = []
    var burstGroups: [[MediaItem]] = []
    var duplicateOriginal: [String: String] = [:]
    var burstExtras: Set<String> = []
    var similarExtras: Set<String> = []
    var blurry: Set<String> = []
    var utility: Set<String> = []

    private var analysisCache: [String: AnalysisResult] = [:]
    private var analysisTask: Task<Void, Never>?
    private var observer: ChangeObserver?
    private var lastScan = Date.distantPast

    init() {
        loadState()
        analysisCache = Store.load([String: AnalysisResult].self, "analysis.json") ?? [:]
    }

    // MARK: Autorisation

    func requestAccess() async {
        status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        if canRead { await scan() }
    }
    var canRead: Bool { status == .authorized || status == .limited }

    func start() async {
        status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if canRead && items.isEmpty { await scan() }
        if observer == nil, canRead {
            let o = ChangeObserver { [weak self] in
                Task { @MainActor in self?.requestRescan() }
            }
            PHPhotoLibrary.shared().register(o)
            observer = o
        }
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
        let cache = Store.load([String: SizeInfo].self, "sizes.json") ?? [:]
        let total = result.count

        let built: [MediaItem] = await Task.detached(priority: .userInitiated) { [weak self] in
            var out: [MediaItem] = []
            out.reserveCapacity(total)
            var fresh: [String: SizeInfo] = [:]
            for i in 0..<total {
                let a = result.object(at: i)
                let mod = a.modificationDate?.timeIntervalSince1970 ?? 0
                let info: SizeInfo
                if let c = cache[a.localIdentifier], c.mod == mod {
                    info = c
                } else {
                    // Taille = somme des ressources originales (photo, vidéo de la Live Photo, version modifiée).
                    // PhotoKit n'expose pas de propriété publique pour la taille : on lit « fileSize » (KVC),
                    // méthode largement utilisée ; si elle manque, la taille vaut 0 = inconnue (jamais classée doublon).
                    // C'est une estimation : iOS peut garder des versions optimisées ou des caches en plus.
                    let res = PHAssetResource.assetResources(for: a)
                    var size: Int64 = 0
                    for r in res {
                        if let v = r.value(forKey: "fileSize") as? CLong { size += Int64(v) }
                    }
                    info = SizeInfo(size: size, name: res.first?.originalFilename ?? "", mod: mod)
                }
                fresh[a.localIdentifier] = info
                out.append(MediaItem(id: a.localIdentifier, asset: a, size: info.size, filename: info.name))
                if i % 400 == 0 {
                    let p = Double(i) / Double(max(total, 1))
                    await MainActor.run { self?.scanProgress = p }
                }
            }
            Store.save(fresh, "sizes.json")
            return out
        }.value

        items = built
        // On oublie les décisions de photos qui n'existent plus
        let ids = Set(built.map(\.id))
        decisions = decisions.filter { ids.contains($0.key) }
        computeGroups()
        applyAnalysisCache()
        scanning = false
        scanProgress = 1
        saveState()
        startAnalysis()
        if rescanPending {
            rescanPending = false
            requestRescan()
        }
    }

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
        duplicateExtras = dupExtras
        duplicateOriginal = original

        var bursts: [String: [MediaItem]] = [:]
        for it in items { if let b = it.asset.burstIdentifier { bursts[b, default: []].append(it) } }
        var be = Set<String>()
        for g in bursts.values where g.count > 1 {
            let picked = g.filter { $0.asset.representsBurst || !$0.asset.burstSelectionTypes.isEmpty || $0.isProtected }
            let keep = picked.isEmpty ? [g[0].id] : picked.map(\.id)
            for x in g where !keep.contains(x.id) { be.insert(x.id) }
        }
        burstExtras = be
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
            if r.utility && !it.isScreenshot { u.insert(it.id) }
            if r.similarToPrevious && !duplicateExtras.contains(it.id) && !burstExtras.contains(it.id) { s.insert(it.id) }
        }
        blurry = b; utility = u; similarExtras = s
        // Groupes de photos similaires : suites de photos proches dans le temps et visuellement
        let photos = items.filter { !$0.isVideo && !$0.isScreenshot }.sorted { $0.date < $1.date }
        var groups: [[MediaItem]] = [], cur: [MediaItem] = []
        for p in photos {
            if let r = analysisCache[p.id], r.similarToPrevious, !cur.isEmpty, !burstExtras.contains(p.id), !duplicateExtras.contains(p.id) {
                cur.append(p)
            } else {
                if cur.count > 1 { groups.append(cur) }
                cur = [p]
            }
        }
        if cur.count > 1 { groups.append(cur) }
        similarGroups = groups.reversed()
    }

    private func startAnalysis() {
        analysisTask?.cancel()
        // Ordre chronologique : on compare chaque photo à la précédente
        let photos = items.filter { !$0.isVideo && !$0.isScreenshot }.sorted { $0.date < $1.date }
        let todo = photos.filter { analysisCache[$0.id] == nil }
        guard !todo.isEmpty else { analysisProgress = nil; return }
        analysisProgress = 0
        let cacheSnapshot = analysisCache
        analysisTask = Task.detached(priority: .utility) { [weak self] in
            let analyzer = Analyzer()
            var results = cacheSnapshot
            var prevPrint: VNFeaturePrintObservation? = nil
            var prevDate = Date.distantPast
            var done = 0
            let total = todo.count
            let todoIds = Set(todo.map(\.id))
            for p in photos {
                if Task.isCancelled { break }
                let needs = todoIds.contains(p.id)
                // Pour comparer à la précédente, il faut son empreinte : on la recalcule si besoin
                let closeToPrev = p.date.timeIntervalSince(prevDate) < 120
                if !needs && !closeToPrev { prevPrint = nil; prevDate = p.date; continue }
                guard let a = analyzer.analyze(p.asset) else {
                    if needs { done += 1 }
                    prevPrint = nil; prevDate = p.date; continue
                }
                if needs {
                    var sim = false
                    if closeToPrev, let pp = prevPrint, let fp = a.print {
                        var d: Float = 0
                        if (try? fp.computeDistance(&d, to: pp)) != nil { sim = d < Analyzer.similarThreshold }
                    }
                    results[p.id] = AnalysisResult(blur: a.blur, lum: a.lum, quality: a.quality, utility: a.utility, similarToPrevious: sim)
                    done += 1
                    if done % 25 == 0 || done == total {
                        let snap = results
                        let prog = Double(done) / Double(total)
                        await MainActor.run {
                            guard let self else { return }
                            self.analysisCache = snap
                            self.analysisProgress = prog
                            self.applyAnalysisCache()
                        }
                        if done % 200 == 0 { Store.save(snap, "analysis.json") }
                    }
                }
                prevPrint = a.print
                prevDate = p.date
            }
            let snap = results
            Store.save(snap, "analysis.json")
            await MainActor.run {
                guard let self else { return }
                self.analysisCache = snap
                self.applyAnalysisCache()
                self.analysisProgress = nil
            }
        }
    }

    // MARK: Files de tri

    func queue(for c: Category) -> [MediaItem] {
        let base = items.filter { decisions[$0.id] == nil && !$0.isProtected }
        let threeYears = Calendar.current.date(byAdding: .year, value: -3, to: Date()) ?? .distantPast
        switch c {
        case .heaviest: return base.sorted { $0.size > $1.size }
        case .videos: return base.filter(\.isVideo).sorted { $0.size > $1.size }
        case .duplicates: return base.filter { duplicateExtras.contains($0.id) }.sorted { $0.size > $1.size }
        case .bursts: return base.filter { burstExtras.contains($0.id) }.sorted { $0.date > $1.date }
        case .similar: return base.filter { similarExtras.contains($0.id) }.sorted { $0.date > $1.date }
        case .blurry: return base.filter { blurry.contains($0.id) }.sorted { $0.size > $1.size }
        case .screenshots: return base.filter(\.isScreenshot).sorted { $0.date < $1.date }
        case .utility: return base.filter { utility.contains($0.id) }.sorted { $0.date < $1.date }
        case .screenRecordings: return base.filter(\.isScreenRecording).sorted { $0.size > $1.size }
        case .old: return base.filter { $0.date < threeYears }.sorted { $0.date < $1.date }
        case .all: return base
        }
    }
    /// Même filtre que queue(for:), sans tri : appelé souvent par l'accueil
    func stats(for c: Category) -> (count: Int, bytes: Int64) {
        let match = matcher(for: c)
        var n = 0, b: Int64 = 0
        for it in items where decisions[it.id] == nil && !it.isProtected && match(it) { n += 1; b += it.size }
        return (n, b)
    }

    /// Quelques éléments pour la vignette d'une catégorie (sans trier toute la galerie)
    func sample(for c: Category, _ n: Int = 3) -> [MediaItem] {
        let match = matcher(for: c)
        return Array(items.lazy.filter { self.decisions[$0.id] == nil && !$0.isProtected && match($0) }.prefix(n))
    }

    func matcher(for c: Category) -> (MediaItem) -> Bool {
        let threeYears = Calendar.current.date(byAdding: .year, value: -3, to: Date()) ?? .distantPast
        let match: (MediaItem) -> Bool
        switch c {
        case .heaviest, .all: match = { _ in true }
        case .videos: match = { $0.isVideo }
        case .duplicates: match = { self.duplicateExtras.contains($0.id) }
        case .bursts: match = { self.burstExtras.contains($0.id) }
        case .similar: match = { self.similarExtras.contains($0.id) }
        case .blurry: match = { self.blurry.contains($0.id) }
        case .screenshots: match = { $0.isScreenshot }
        case .utility: match = { self.utility.contains($0.id) }
        case .screenRecordings: match = { $0.isScreenRecording }
        case .old: match = { $0.date < threeYears }
        }
        return match
    }

    func tags(for it: MediaItem) -> [String] {
        var t: [String] = []
        if duplicateExtras.contains(it.id) { t.append("Doublon") }
        if burstExtras.contains(it.id) { t.append("Rafale") }
        if similarExtras.contains(it.id) { t.append("Presque identique") }
        if blurry.contains(it.id) { t.append("Floue / ratée") }
        if it.isScreenshot { t.append("Capture d'écran") }
        if it.isScreenRecording { t.append("Enregistrement d'écran") }
        if utility.contains(it.id) { t.append("Document") }
        if it.isLive { t.append("Live") }
        return t
    }

    // MARK: Décisions

    var binItems: [MediaItem] { items.filter { decisions[$0.id] == .delete }.sorted { $0.size > $1.size } }
    var binBytes: Int64 { binItems.reduce(0) { $0 + $1.size } }
    var binCount: Int { decisions.values.filter { $0 == .delete }.count }
    var totalBytes: Int64 { items.reduce(0) { $0 + $1.size } }
    var reviewedCount: Int { decisions.count }

    func decide(_ it: MediaItem, _ d: Decision?) {
        if let d { decisions[it.id] = d } else { decisions.removeValue(forKey: it.id) }
        if d == .favorite {
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest(for: it.asset).isFavorite = true
            }, completionHandler: nil)
        }
        saveStateSoon()
    }

    func restoreAll() {
        for (k, v) in decisions where v == .delete { decisions.removeValue(forKey: k) }
        saveState()
    }

    /// Supprime les éléments de la corbeille. iOS affiche sa propre confirmation ;
    /// les photos vont dans « Supprimés récemment » (récupérables 30 jours).
    func emptyBin() async -> (ok: Bool, bytes: Int64, count: Int) {
        await delete(Set(binItems.map(\.id)))
    }

    /// Supprime pour de vrai une sélection (iOS demande confirmation).
    func delete(_ ids: Set<String>) async -> (ok: Bool, bytes: Int64, count: Int) {
        let bin = items.filter { ids.contains($0.id) }
        guard !bin.isEmpty else { return (false, 0, 0) }
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: bin.map(\.id), options: nil)
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(assets)
            }
        } catch {
            return (false, 0, 0)
        }
        let bytes = bin.reduce(0) { $0 + $1.size }
        let gone = Set(bin.map(\.id))
        items.removeAll { gone.contains($0.id) }
        for id in gone { decisions.removeValue(forKey: id) }
        freedTotal += bytes
        history.insert(HistoryEntry(date: Date(), count: bin.count, bytes: bytes), at: 0)
        computeGroups(); applyAnalysisCache()
        saveState()
        return (true, bytes, bin.count)
    }

    func markCompressed(_ newId: String?) {
        if let newId { compressedIds.insert(newId); saveState() }
    }

    /// Vidéos qui valent la peine d'être compressées, les plus rentables d'abord
    var compressible: [MediaItem] {
        items.filter { decisions[$0.id] == nil && Compressor.worthIt($0) }
            .sorted { ($0.size - Compressor.estimate($0)) > ($1.size - Compressor.estimate($1)) }
    }

    /// Groupes à comparer, sans ceux déjà entièrement triés
    func compareGroups(for c: Category) -> [[MediaItem]] {
        let src = c == .bursts ? burstGroups : similarGroups
        return src.filter { g in g.contains { decisions[$0.id] == nil && !$0.isProtected } }
    }

    /// Note de qualité pour suggérer la meilleure photo (aide, pas un verdict)
    func qualityScore(_ it: MediaItem) -> Float? {
        guard let r = analysisCache[it.id] else { return nil }
        if let q = r.quality { return q }
        return min(r.blur / 1000, 1)
    }

    func resetDecisions() { decisions = [:]; saveState() }

    /// Met plusieurs éléments à la corbeille d'un coup (rien n'est supprimé ici)
    func moveToBin(_ ids: Set<String>) {
        for id in ids { decisions[id] = .delete }
        saveState()
    }

    // MARK: Nettoyage express

    /// Groupes proposés par le nettoyage express. Les plus sûrs sont pré-cochés.
    func expressGroups() -> [ExpressGroup] {
        let base = items.filter { decisions[$0.id] == nil && !$0.isProtected }
        let month = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? .distantPast
        func g(_ id: String, _ t: String, _ sub: String, _ sym: String, _ tint: Color, _ pre: Bool, _ f: (MediaItem) -> Bool) -> ExpressGroup {
            ExpressGroup(id: id, title: t, subtitle: sub, symbol: sym, tint: tint, items: base.filter(f).sorted { $0.size > $1.size }, preselected: pre)
        }
        return [
            g("dup", "Doublons exacts", "Vérifiées au fichier près, une copie est gardée", "doc.on.doc.fill", .yellow, true) { self.duplicateExtras.contains($0.id) },
            g("burst", "Rafales non choisies", "Tu gardes la photo choisie de chaque rafale", "square.stack.3d.down.right.fill", .mint, true) { self.burstExtras.contains($0.id) },
            g("shots", "Vieilles captures d'écran", "Plus d'un mois, à vérifier", "iphone", .blue, false) { $0.isScreenshot && $0.date < month },
            g("rec", "Enregistrements d'écran", "Souvent très lourds", "record.circle", .red, false) { $0.isScreenRecording },
            g("blur", "Photos floues ou ratées", "À vérifier d'un coup d'œil", "camera.aperture", .purple, false) { self.blurry.contains($0.id) && !self.duplicateExtras.contains($0.id) && !self.burstExtras.contains($0.id) },
            g("sim", "Presque identiques", "Prises à quelques secondes d'écart", "square.on.square.dashed", .cyan, false) { self.similarExtras.contains($0.id) && !self.blurry.contains($0.id) },
        ].filter { !$0.items.isEmpty }
    }

    /// Ce que le nettoyage express libère avec les choix par défaut
    var expressDefaultBytes: Int64 {
        let ids = expressGroups().filter(\.preselected).reduce(into: Set<String>()) { s, g in s.formUnion(g.items.map(\.id)) }
        return items.filter { ids.contains($0.id) }.reduce(0) { $0 + $1.size }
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
    func saveState() {
        Store.save(SavedState(decisions: decisions, freedTotal: freedTotal, history: history, compressed: Array(compressedIds)), "state.json")
    }
    private func loadState() {
        if let s = Store.load(SavedState.self, "state.json") {
            decisions = s.decisions; freedTotal = s.freedTotal; history = s.history; compressedIds = Set(s.compressed ?? [])
        }
    }
}

// MARK: - Persistance (petits fichiers JSON, aucune photo stockée)

struct SizeInfo: Codable { let size: Int64; let name: String; let mod: Double }
struct AnalysisResult: Codable {
    let blur: Float
    let lum: Float
    let quality: Float?
    let utility: Bool
    let similarToPrevious: Bool
    var isBlurry: Bool {
        if lum < 18 { return true }
        if let q = quality, q < -0.35 { return true }
        return blur < Analyzer.blurThreshold
    }
}
struct SavedState: Codable { let decisions: [String: Decision]; let freedTotal: Int64; let history: [HistoryEntry]; var compressed: [String]? = nil }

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

final class ChangeObserver: NSObject, PHPhotoLibraryChangeObserver {
    let onChange: () -> Void
    init(_ f: @escaping () -> Void) { onChange = f }
    func photoLibraryDidChange(_ changeInstance: PHChange) { onChange() }
}

// MARK: - Analyse d'une photo (100 % locale)

struct AnalysisOutput {
    let blur: Float
    let lum: Float
    let quality: Float?
    let utility: Bool
    let print: VNFeaturePrintObservation?
}

final class Analyzer {
    static let blurThreshold: Float = 35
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

    func analyze(_ asset: PHAsset) -> AnalysisOutput? {
        var cg: CGImage?
        manager.requestImage(for: asset, targetSize: CGSize(width: 320, height: 320), contentMode: .aspectFit, options: opts) { img, _ in
            cg = img?.cgImage
        }
        guard let cg else { return nil }
        let (blur, lum) = Analyzer.sharpness(cg)
        let handler = VNImageRequestHandler(cgImage: cg, options: [:])
        let fpReq = VNGenerateImageFeaturePrintRequest()
        var reqs: [VNRequest] = [fpReq]
        var quality: Float? = nil
        var utility = false
        if #available(iOS 18.0, *) {
            let aes = VNCalculateImageAestheticsScoresRequest()
            reqs.append(aes)
            do { try handler.perform(reqs) } catch { return nil }
            if let o = aes.results?.first { quality = o.overallScore; utility = o.isUtility }
        } else {
            do { try handler.perform(reqs) } catch { return nil }
        }
        return AnalysisOutput(blur: blur, lum: lum, quality: quality, utility: utility, print: fpReq.results?.first)
    }

    /// Variance du laplacien sur une image 256 px en niveaux de gris (+ luminosité moyenne)
    static func sharpness(_ img: CGImage) -> (Float, Float) {
        let W = 256
        let H = max(8, Int(Double(W) * Double(img.height) / Double(max(img.width, 1))))
        var px = [UInt8](repeating: 0, count: W * H)
        let ok: Bool = px.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: W, height: H))
            return true
        }
        guard ok else { return (999, 128) }
        var sum: Double = 0
        for v in px { sum += Double(v) }
        var m: Double = 0, m2: Double = 0, n: Double = 0
        for y in 1..<(H - 1) {
            for x in 1..<(W - 1) {
                let i = y * W + x
                let l = Double(px[i - 1]) + Double(px[i + 1]) + Double(px[i - W]) + Double(px[i + W]) - 4 * Double(px[i])
                m += l; m2 += l * l; n += 1
            }
        }
        let variance = n > 0 ? m2 / n - (m / n) * (m / n) : 0
        return (Float(variance), Float(sum / Double(W * H)))
    }
}

// MARK: - Formatage

enum Fmt {
    static func size(_ b: Int64) -> String {
        let f = ByteCountFormatter()
        f.countStyle = .file
        f.allowedUnits = [.useKB, .useMB, .useGB, .useTB]
        return f.string(fromByteCount: b)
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

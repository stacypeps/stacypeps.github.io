import SwiftUI
import Photos
import AudioToolbox

// MARK: - Les piles : vingt photos qui vont ensemble
// Trier vingt fois la même chose ennuie. Chaque pile a donc un sujet, et la suivante en change.

enum PileKind: String, CaseIterable, Identifiable {
    case recent, day, random, moment, videos, shots, later
    var id: String { rawValue }
    static let size = 20
    var title: String {
        switch self {
        case .recent: return "Récentes"
        case .day: return "Ce jour-là"
        case .random: return "Au hasard"
        case .moment: return "Une sortie"
        case .videos: return "Vidéos lourdes"
        case .shots: return "Captures"
        case .later: return "À revoir"
        }
    }
}

extension Library {
    /// Piles qui ont quelque chose à montrer. « Récentes » est toujours là : c'est elle qui s'ouvre.
    var pileKinds: [PileKind] {
        PileKind.allCases.filter { k in
            switch k {
            case .recent: return true
            case .day: return thisDay.contains { $0.items.contains(where: isOpen) }
            case .random: return !partial && (home.tiles[.all]?.count ?? 0) > PileKind.size
            case .moment: return !home.moments.isEmpty
            case .videos: return home.tiles[.videos] != nil && !partial
            case .shots: return home.tiles[.screenshots] != nil && !partial
            case .later: return home.tiles[.later] != nil
            }
        }
    }

    func pile(_ k: PileKind) -> [MediaItem] {
        let n = PileKind.size
        switch k {
        case .recent:
            // Les captures ont leur pile ; sans autre photo, elles reviennent ici
            let real = items.lazy.filter { self.isOpen($0) && !self.isLater($0) && !$0.isScreenshot }.prefix(n)
            return real.isEmpty ? Array(items.lazy.filter { self.isOpen($0) && !self.isLater($0) }.prefix(n)) : Array(real)
        case .day: return Array(thisDay.flatMap(\.items).filter(isOpen).prefix(n))
        case .random: return Array(items.filter { isOpen($0) && !isLater($0) && !$0.isScreenshot }.shuffled().prefix(n))
        case .moment: return Array((home.moments.first?.moment.items ?? []).filter(isOpen).prefix(n))
        case .videos: return Array(queue(for: Category.videos).filter { !isLater($0) }.prefix(n))
        case .shots:
            // D'abord celles qui ont le plus de chances de ne plus servir
            func rank(_ it: MediaItem) -> Int { switch shots[it.id]?.current() { case .past: return 0; case .code: return 1; default: return 2 } }
            return Array(queue(for: Category.screenshots).map { ($0, rank($0)) }.sorted { ($0.1, $0.0.date) < ($1.1, $1.0.date) }.map(\.0).filter { !isLater($0) }.prefix(n))
        case .later: return Array(queue(for: Category.later).prefix(n))
        }
    }

    /// Une photo d'une autre année, glissée dans la pile récente : la surprise fait lever la tête
    func surprise(notIn ids: Set<String>) -> MediaItem? {
        let year = Date().addingTimeInterval(-365 * 86400)
        func ok(_ it: MediaItem) -> Bool { isOpen(it) && !it.isScreenshot && !it.isScreenRecording && !ids.contains(it.id) }
        if let it = thisDay.flatMap(\.items).filter(ok).randomElement() { return it }
        for _ in 0..<40 { if let it = items.randomElement(), it.date < year, it.date != .distantPast, ok(it) { return it } }
        return nil
    }
}

// MARK: - Le toucher et le son du tri

/// Vibreurs gardés prêts : créés au moment du geste, ils répondraient en retard
@MainActor
enum Feel {
    private static let light = UIImpactFeedbackGenerator(style: .light), soft = UIImpactFeedbackGenerator(style: .soft)
    private static let rigid = UIImpactFeedbackGenerator(style: .rigid), medium = UIImpactFeedbackGenerator(style: .medium)
    /// Cinq versions presque pareilles de chaque bruit (marque/sons_app.py), jouées à tour de rôle : cent fois le même son fatigue
    private static var sounds: [String: [SystemSoundID]] = [:]
    private static var turn = 0

    static func ready() {
        for g in [light, soft, rigid, medium] { g.prepare() }
        guard sounds.isEmpty else { return }
        for n in ["garder", "jeter", "favori"] {
            sounds[n] = (1...5).compactMap { k in
                guard let u = Bundle.main.url(forResource: "\(n)\(k)", withExtension: "wav") else { return nil }
                var id: SystemSoundID = 0
                return AudioServicesCreateSystemSoundID(u as CFURL, &id) == kAudioServicesNoError ? id : nil
            }
        }
    }
    /// Le choix est pris : on peut lâcher
    static func edge() { light.impactOccurred(intensity: 0.6); light.prepare() }
    static func choose(_ d: Decision?) {
        switch d {
        case .delete: rigid.impactOccurred(); play("jeter")
        case .keep: soft.impactOccurred(intensity: 0.9); play("garder")
        case .favorite:
            medium.impactOccurred(); play("favori")
            Task { try? await Task.sleep(for: .milliseconds(75)); light.impactOccurred() }
        case nil: soft.impactOccurred(intensity: 0.5)
        }
        ready()
    }
    /// Les sons du système se taisent avec le bouton silencieux de l'iPhone
    private static func play(_ n: String) {
        guard UserDefaults.standard.object(forKey: "sounds") as? Bool ?? true, let list = sounds[n], !list.isEmpty else { return }
        turn += 1
        AudioServicesPlaySystemSound(list[turn % list.count])
    }
}

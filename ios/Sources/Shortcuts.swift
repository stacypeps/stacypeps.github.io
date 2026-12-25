import AppIntents
import Observation

// MARK: - Siri et Raccourcis : « Lance un tri avec Tri »

/// Ce qu'un raccourci demande d'ouvrir ; l'accueil le lit dès que la galerie est prête
@MainActor
@Observable
final class Router {
    static let shared = Router()
    var request: SortSource?
}

struct SprintIntent: AppIntent {
    static let title: LocalizedStringResource = "Tri de 60 secondes"
    static let description = IntentDescription("Ouvre Bazarde et lance un tri rapide. Rien n'est supprimé sans toi.")
    static let openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult {
        Router.shared.request = .sprint
        return .result()
    }
}

struct HeaviestIntent: AppIntent {
    static let title: LocalizedStringResource = "Voir les plus lourds"
    static let description = IntentDescription("Ouvre Bazarde sur les photos et vidéos les plus lourdes.")
    static let openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult {
        Router.shared.request = .category(.heaviest)
        return .result()
    }
}

struct TriShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: SprintIntent(), phrases: ["Lance un tri avec \(.applicationName)", "Fais de la place avec \(.applicationName)"],
                    shortTitle: "Tri de 60 secondes", systemImageName: "timer")
        AppShortcut(intent: HeaviestIntent(), phrases: ["Montre les plus lourds dans \(.applicationName)"],
                    shortTitle: "Les plus lourds", systemImageName: "scalemass")
    }
}

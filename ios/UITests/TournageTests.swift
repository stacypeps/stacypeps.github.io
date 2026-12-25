import XCTest

/// Joue l'app pour la filmer (photos de démonstration déjà dans le simulateur). Rien n'est enregistré.
final class TournageTests: XCTestCase {
    private func shot(_ name: String) {
        guard let d = ProcessInfo.processInfo.environment["SHOTS"] else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: d).appendingPathComponent("\(name).png"))
    }
    private func open(_ screen: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["TRI_BENCH"] = "gestes"; app.launchEnvironment["TRI_SCREEN"] = screen
        app.launchArguments = ["-swipeHintSeen", "3", "-light", "Sombre"]
        app.launch(); return app
    }
    func testTri() throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["SHOTS"] == nil, "tournage seulement")
        let app = open(); sleep(4)
        for left in [true, true, true, true, false, true] {
            let a = app.coordinate(withNormalizedOffset: CGVector(dx: left ? 0.72 : 0.28, dy: 0.5)), b = app.coordinate(withNormalizedOffset: CGVector(dx: left ? 0.2 : 0.8, dy: 0.47))
            a.press(forDuration: 0, thenDragTo: b, withVelocity: 700, thenHoldForDuration: 0); usleep(900_000)
        }
        sleep(1); app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Corbeille de")).firstMatch.tap(); sleep(3); shot("t-corbeille")
    }
    func testVideo() throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["SHOTS"] == nil, "tournage seulement")
        let app = open("compressall"); sleep(5); shot("t-videos")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Vidéo du")).firstMatch.tap(); sleep(1)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Couper ou tester")).firstMatch.tap(); sleep(6); shot("t-alleger")
    }
}

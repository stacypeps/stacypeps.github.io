import XCTest

/// De vrais glissements : chacun doit compter, même quand le doigt s'est posé un instant avant.
/// `TRI_BENCH=gestes` : aucun choix n'est enregistré.
final class GestesTests: XCTestCase {
    func testAucunGestePerdu() {
        let app = XCUIApplication()
        app.launchEnvironment["TRI_BENCH"] = "gestes"
        app.launchArguments = ["-swipeHintSeen", "3"]
        app.launch()
        let counter = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "[0-9]+ sur [0-9]+")).firstMatch
        XCTAssertTrue(counter.waitForExistence(timeout: 15), "Compteur introuvable")
        func at() -> Int { Int(counter.label.split(separator: " ").first ?? "") ?? -1 }
        var lost: [String] = []
        for i in 0..<16 {
            let before = at(), hold = [0.0, 0.2, 0.35, 0.45][i % 4], left = i % 2 == 0
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: left ? 0.75 : 0.25, dy: 0.45))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: left ? 0.15 : 0.85, dy: 0.45))
            from.press(forDuration: hold, thenDragTo: to, withVelocity: .fast, thenHoldForDuration: 0)
            let end = Date().addingTimeInterval(1.5)
            while at() != before + 1, Date() < end { usleep(50_000) }
            if at() != before + 1 { lost.append("n°\(i + 1), posé \(hold) s : \(before) -> \(at())") }
        }
        print("GESTES perdus \(lost.count) sur 16 \(lost)")
        XCTAssertTrue(lost.isEmpty, "\(lost)")
    }

    /// Dès que la première photo est là, le doigt peut partir
    func testPremierGeste() {
        var lost: [Int] = []
        for i in 0..<5 {
            let app = XCUIApplication()
            app.launchEnvironment["TRI_BENCH"] = "gestes"
            app.launchArguments = ["-swipeHintSeen", "3"]
            app.launch()
            let second = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "2 sur ")).firstMatch
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.45)).press(forDuration: 0, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.45)), withVelocity: .fast, thenHoldForDuration: 0)
            if second.waitForExistence(timeout: 2) { continue }
            if second.waitForExistence(timeout: 15) { print("GESTES premier n°\(i + 1) en retard, mais compté") } else { lost.append(i + 1) }
        }
        print("GESTES premiers perdus \(lost.count) sur 5 \(lost)")
        XCTAssertTrue(lost.isEmpty, "\(lost)")
    }
}

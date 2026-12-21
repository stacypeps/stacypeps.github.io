import XCTest

/// Utilisé seulement dans le cloud : accepte l'accès aux photos sur le simulateur.
final class GrantTests: XCTestCase {
    func testGrantPhotos() {
        let app = XCUIApplication()
        app.launchEnvironment["TRI_SCREEN"] = "grant"
        app.launch()
        let sb = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let labels = ["Allow Full Access", "Allow Access to All Photos", "Autoriser l’accès complet", "Autoriser l'accès complet"]
        var tapped = false
        for _ in 0..<3 where !tapped {
            for l in labels {
                let b = sb.buttons[l]
                if b.waitForExistence(timeout: 4) { b.tap(); tapped = true; break }
            }
        }
        sleep(4)
        XCTAssertTrue(tapped, "Bouton d'autorisation introuvable")
    }
}

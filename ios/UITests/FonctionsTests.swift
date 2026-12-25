import XCTest

/// Parcourt les fonctions et relève les défauts d'accessibilité. `gestes` : aucun choix de tri n'est enregistré.
/// Supprime une photo : simulateur seulement.
final class FonctionsTests: XCTestCase {
    private func open(_ screen: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["TRI_BENCH"] = "gestes"
        if let screen { app.launchEnvironment["TRI_SCREEN"] = screen }
        app.launchArguments = ["-swipeHintSeen", "3"]
        app.launch()
        return app
    }
    /// Garde l'image de l'écran dans le dossier `SHOTS` du Mac, s'il est donné
    private func shot(_ name: String) {
        guard let d = ProcessInfo.processInfo.environment["SHOTS"] else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: d).appendingPathComponent("\(name).png"))
    }
    private func button(_ app: XCUIApplication, _ start: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch }

    func testEcrans() {
        for s in ["compare", "scenes", "day", "live", "shots", "year", "month", "settings", "goal"] {
            let app = open(s); sleep(4); shot(s)
            XCTAssertEqual(app.state, .runningForeground, "\(s) s'est fermée")
            do { try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion, .textClipped]) { i in
                print("ACCES \(s) : \(i.compactDescription) | \(i.element?.label ?? "?") | \(i.element?.frame ?? .zero)"); return true
            } } catch { print("ACCES \(s) : audit impossible") }
        }
    }

    func testCorbeille() throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["SIMULATOR_UDID"] == nil, "supprime une photo")
        let app = open()
        let bin = button(app, "Corbeille de Bazarde")
        XCTAssertTrue(bin.waitForExistence(timeout: 10)); sleep(2)
        if !bin.label.hasSuffix("vide") {
            bin.tap(); button(app, "Tout restaurer").tap(); sleep(1)
            app.buttons.matching(identifier: "Tout restaurer").allElementsBoundByIndex.last?.tap(); sleep(1); shot("corbeille-restauree")
            button(app, "Fermer").tap(); sleep(1)
        }
        XCTAssertTrue(bin.label.hasSuffix("vide"), bin.label)
        button(app, "Mettre dans la corbeille de Bazarde").tap(); sleep(1)
        XCTAssertTrue(bin.label.contains("1 élément"), bin.label)
        bin.tap(); sleep(2); shot("corbeille-1")
        button(app, "Supprimer 1").tap()
        let sb = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let yes = NSPredicate(format: "label IN %@", ["Delete", "Supprimer"])
        // iOS affiche la question dans un autre processus, parfois en retard : on retente
        let done = app.staticTexts["de moins dans ta galerie"]
        for _ in 0..<6 where !done.exists {
            sleep(3); shot("corbeille-ios")
            let a = sb.buttons.matching(yes).firstMatch, b = app.buttons.matching(yes).firstMatch
            if a.exists { a.tap() } else if b.exists { b.tap() }
            else if !done.exists { sb.coordinate(withNormalizedOffset: CGVector(dx: 0.67, dy: 0.691)).tap() }
        }
        shot("corbeille-videe"); XCTAssertTrue(done.exists, "la photo n'a pas été supprimée")
        XCTAssertFalse(button(app, "Supprimer 1").exists)
    }

    func testAlbumEtCoupe() {
        var app = open()
        XCTAssertTrue(button(app, "Plus d'options").waitForExistence(timeout: 10)); sleep(1)
        button(app, "Plus d'options").tap(); sleep(1); shot("menu")
        button(app, "Ranger dans un album").tap(); sleep(2); shot("album")
        app = open("compressall"); sleep(4)
        button(app, "Vidéo du").tap(); sleep(1); shot("videos")
        button(app, "Couper ou tester").tap(); sleep(5); shot("coupe-avant")
        let start = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Début du passage gardé")).firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 5), "poignée introuvable")
        let was = start.value as? String
        start.press(forDuration: 0.1, thenDragTo: app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Fin du passage gardé")).firstMatch)
        sleep(1); shot("coupe-apres"); XCTAssertNotEqual(was, start.value as? String)
    }

    func testComparer() {
        let app = open("faces")
        func group(_ n: Int) -> XCUIElement { app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Groupe \(n) sur")).firstMatch }
        XCTAssertTrue(group(1).waitForExistence(timeout: 12)); sleep(3); shot("comparer")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Photo du")).element(boundBy: 1).tap(); sleep(1)
        button(app, "Tout garder").tap()
        XCTAssertTrue(group(2).waitForExistence(timeout: 3)); sleep(2)
        button(app, "Jeter").tap()
        XCTAssertTrue(group(3).waitForExistence(timeout: 3)); sleep(1)
        button(app, "Tout garder").tap(); sleep(1); shot("comparer-fin")
        XCTAssertTrue(button(app, "Terminé").exists)
        XCTAssertFalse(app.staticTexts["Tu as tout gardé."].exists, "Le bilan oublie les photos jetées")
    }

    /// À lancer après avoir refusé l'accès aux photos
    func testAccesRefuse() throws {
        let app = open(); sleep(3); shot("refus")
        try XCTSkipIf(button(app, "Plus d'options").exists, "l'accès n'est pas refusé")
        XCTAssertTrue(app.buttons.firstMatch.exists, "Aucune sortie possible")
    }

    /// Demande des photos prises le même jour d'une autre année
    func testCeJourLa() throws {
        let app = open("day"); sleep(4); shot("jour")
        try XCTSkipIf(app.staticTexts["Rien ce jour-là"].exists, "aucune photo à cette date")
        XCTAssertTrue(app.buttons.count > 1, "rien à toucher")
    }
}

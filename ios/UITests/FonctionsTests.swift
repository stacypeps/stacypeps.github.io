import XCTest

/// Parcourt les fonctions et relève les défauts d'accessibilité. `gestes` : aucun choix de tri n'est enregistré.
/// Supprime une photo : simulateur seulement.
final class FonctionsTests: XCTestCase {
    private func open(_ screen: String? = nil, clean: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["TRI_BENCH"] = "gestes"
        if let screen { app.launchEnvironment["TRI_SCREEN"] = screen }
        if clean { app.launchEnvironment["TRI_OUBLI"] = "1" }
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
        for s in ["analyse", "compare", "scenes", "day", "live", "shots", "year", "month", "settings", "goal"] {
            let app = open(s); sleep(4); shot(s)
            XCTAssertEqual(app.state, .runningForeground, "\(s) s'est fermée")
            do { try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion, .textClipped]) { i in
                print("ACCES \(s) : \(i.compactDescription) | \(i.element?.label ?? "?") | \(i.element?.frame ?? .zero)"); return true
            } } catch { print("ACCES \(s) : audit impossible") }
        }
    }

    /// La première fois, l'analyse s'ouvre toute seule ; elle finit par un bilan dont chaque conseil mène quelque part
    /// Baz pose sa question, la réponse agit et se change dans les réglages
    func testQuestion() {
        let app = XCUIApplication()
        app.launchArguments = ["-swipeHintSeen", "3", "-analysisSeen", "0"]
        app.launchEnvironment["TRI_ASK"] = "3"
        app.launch()
        let end = app.navigationBars["Ton bilan"]
        XCTAssertTrue(end.waitForExistence(timeout: 180)); sleep(1)
        let q = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "tu les jettes d'habitude"))
        XCTAssertTrue(q.firstMatch.waitForExistence(timeout: 5), "aucune question"); shot("question-1")
        let first = q.firstMatch.label
        button(app, "Non, je garde").tap(); sleep(1); shot("question-2")
        XCTAssertNotEqual(q.firstMatch.exists ? q.firstMatch.label : "", first, "la même question revient")
        if q.firstMatch.exists {
            let said = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Rien n'est supprimé en répondant")).firstMatch.label.components(separatedBy: ",")[0]
            button(app, "Oui, montre-les").tap(); XCTAssertTrue(button(app, "Fermer").waitForExistence(timeout: 5)); sleep(1); shot("question-pile")
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", said)).firstMatch.exists, "la pile ne montre pas les \(said) annoncés")
            XCTAssertFalse(app.buttons["Supprimer"].exists && app.buttons["Supprimer"].isEnabled, "des photos sont cochées d'avance")
            button(app, "Fermer").tap(); sleep(1)
        }
        if q.firstMatch.exists { button(app, "Non, je garde").tap(); sleep(1) }
        XCTAssertFalse(q.firstMatch.exists, "plus de trois questions"); shot("question-fin")
    }

    func testAnalyse() {
        let app = XCUIApplication()
        app.launchArguments = ["-swipeHintSeen", "3", "-analysisSeen", "0"]
        app.launchEnvironment["TRI_ASK"] = "12"   // repart sans réponse déjà donnée
        app.launch()
        let live = app.navigationBars["Analyse"], end = app.navigationBars["Ton bilan"]
        XCTAssertTrue(live.waitForExistence(timeout: 10) || end.exists, "l'analyse ne s'ouvre pas au premier lancement"); shot("analyse-1")
        XCTAssertTrue(end.waitForExistence(timeout: 180), "l'analyse ne finit pas"); sleep(1); shot("analyse-bilan")
        let first = button(app, "Conseil 1"); XCTAssertTrue(first.exists)
        first.tap(); sleep(3); shot("analyse-conseil"); button(app, "Fermer").tap(); sleep(1)
        let copies = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Copies en plus petit")).firstMatch
        for _ in 0..<8 where !(copies.exists && copies.frame.maxY < app.frame.height * 0.8) { app.swipeUp(velocity: 600); sleep(1) }
        for t in ["Mèmes et images avec texte", "Vieux prix et étiquettes"] {
            XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", t)).firstMatch.exists, "\(t) : rien trouvé")
        }
        shot("analyse-suite"); XCTAssertTrue(copies.exists, "la photo renvoyée en plus petit n'est pas trouvée")
        copies.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()
        XCTAssertTrue(app.navigationBars["Copies en plus petit"].waitForExistence(timeout: 5)); sleep(1); shot("analyse-copies")
        XCTAssertTrue(button(app, "Supprimer").exists); button(app, "Fermer").tap(); sleep(1)
        let known = app.staticTexts["Trie par sujet"]
        for _ in 0..<6 where !(known.exists && known.frame.maxY < app.frame.height * 0.45) { app.swipeUp(velocity: 600); sleep(1) }
        shot("analyse-reconnu"); XCTAssertTrue(known.exists)
        button(app, "Trier : Montagne").tap(); XCTAssertTrue(app.staticTexts["Montagne"].waitForExistence(timeout: 5)); sleep(1); shot("sujet-montagne")
        button(app, "Fermer").tap(); sleep(1)
        let redo = app.buttons["Tout relire depuis le début"]
        for _ in 0..<4 where !(redo.exists && redo.frame.maxY < app.frame.height * 0.85) { app.swipeUp(velocity: 600); sleep(1) }
        redo.tap(); app.buttons["Tout relire"].firstMatch.tap()
        XCTAssertTrue(live.waitForExistence(timeout: 10)); app.swipeDown(velocity: 2500); sleep(3); shot("analyse-relit")
        XCTAssertTrue(end.waitForExistence(timeout: 180)); sleep(1)
        button(app, "Nettoyer pour moi").tap(); XCTAssertTrue(app.navigationBars["Nettoyer pour moi"].waitForExistence(timeout: 5))
    }

    /// Le lot se remplit seulement par un vrai choix, et chaque photo libérée n'y entre pas
    func testSujets() {
        // Depuis l'onglet Trier
        var app = open(); sleep(3)
        button(app, "Pile : ").tap(); sleep(1); shot("sujets-menu"); button(app, "Par sujet").tap(); sleep(1); shot("sujets-liste")
        button(app, "Animaux").tap(); XCTAssertTrue(app.staticTexts["Animaux"].waitForExistence(timeout: 5))
        // Deux photos du même genre jetées : les autres sont proposées, rien n'est choisi d'avance
        app = open("tout"); sleep(5)
        let bin = button(app, "Mettre dans la corbeille"), more = button(app, "Voir les ")
        for _ in 0..<70 where !more.exists {
            let next = button(app, "Planche suivante")
            if next.exists { next.tap(); sleep(1) } else { bin.tap() }
        }
        XCTAssertTrue(more.exists, "aucune photo du même genre proposée"); sleep(1); shot("genre-propose"); print("GESTES genre \(more.label)")
        more.tap(); sleep(2); shot("genre-grille")
        app.buttons["Tout"].firstMatch.tap(); sleep(1); shot("genre-tout")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Mettre à la corbeille")).firstMatch.tap(); sleep(1); shot("genre-fini")
        XCTAssertFalse(more.exists)
    }

    /// On montre à Baz une photo mal rangée : elle quitte la pile, rien n'est supprimé, et il s'en souvient après un redémarrage
    func testCorrigerBaz() {
        var app = open("chercher", clean: true); XCTAssertTrue(app.tabBars.buttons["Baz"].exists); sleep(4)
        func pile() -> XCUIElement {
            let t = button(app, "Sujet : Fleurs"), all = button(app, "Tout voir : Dans tes photos")
            for _ in 0..<14 where !(t.exists && t.frame.maxY < app.frame.height * 0.8) { if all.exists, all.frame.maxY < app.frame.height * 0.8 { all.tap() } else { app.swipeUp(velocity: 600) }; sleep(1) }
            t.tap(); sleep(2); return button(app, "Photo du ")
        }
        let first = pile(), all = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Photo du ")), n = all.count
        button(app, "Baz s'est trompé").tap(); sleep(1); shot("baz-aide"); XCTAssertTrue(app.alerts["Baz"].exists); app.alerts.buttons["OK"].tap(); sleep(1)
        let who = first.label; first.tap(); button(app, "Baz s'est trompé").tap(); sleep(1); shot("baz-corrige")
        app.buttons["Corriger Baz"].firstMatch.tap(); sleep(2); shot("baz-retenu"); XCTAssertTrue(app.alerts["Baz"].exists); app.alerts.buttons["OK"].tap(); sleep(1); shot("baz-apres")
        XCTAssertLessThan(all.count, n, "la photo est restée dans la pile")
        app.terminate(); app = open("chercher"); sleep(4); shot("baz-appris")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Appris de toi")).firstMatch.exists)
        _ = pile(); XCTAssertFalse(app.buttons[who].exists, "la correction est oubliée")
    }

    /// Un mot tapé ramène les bonnes photos ; un mot inconnu le dit ; une photo ramène celles du même genre
    func testChercher() {
        let app = open("chercher"); sleep(4); shot("chercher-accueil")
        XCTAssertTrue(app.staticTexts["Dans tes photos"].waitForExistence(timeout: 90), "aucun sujet"); sleep(1); shot("chercher-sujets")
        let field = app.textFields["Demande à Baz"]
        func say(_ w: String) { field.tap(); field.typeText(w + "\n"); sleep(4); shot("chercher-\(w.replacingOccurrences(of: " ", with: "-"))") }
        func answer(_ t: String) -> Bool { app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", t)).firstMatch.exists }
        say("montre-moi mes photos de fleurs"); XCTAssertTrue(button(app, "Trier : Fleur").exists, "fleurs : rien trouvé")
        say("cascade"); XCTAssertTrue(button(app, "Trier : Cascade").exists, "cascade : rien trouvé")
        say("zzzz"); XCTAssertTrue(answer("Je ne connais pas ce mot"))
        say("libère 5 Go"); XCTAssertTrue(button(app, "Voir le plan").exists)
        say("mes vidéos les plus lourdes"); XCTAssertTrue(button(app, "Trier : Vidéos les plus lourdes").exists)
        say("mes photos floues"); XCTAssertTrue(answer("Photos ratées"))
        button(app, "Regarder").tap(); XCTAssertTrue(button(app, "Fermer").waitForExistence(timeout: 5)); button(app, "Fermer").tap(); sleep(1)
        button(app, "Fin de la discussion").tap(); sleep(1); XCTAssertTrue(app.staticTexts["Dans tes photos"].exists)
        app.terminate()
        let one = open("chercher"), tile = button(one, "Sujet : Montagne"); sleep(4)
        for _ in 0..<8 where !(tile.exists && tile.frame.maxY < one.frame.height * 0.8) { one.swipeUp(velocity: 600); sleep(1) }
        tile.tap(); sleep(1); shot("genre-planche"); button(one, "Trier une par une").tap(); sleep(3)
        button(one, "Plus d'options").tap(); sleep(1); button(one, "Voir celles du même genre").tap()
        XCTAssertTrue(one.navigationBars["Du même genre"].waitForExistence(timeout: 5)); sleep(1); shot("genre-voisines")
    }

    func testNettoyer() {
        let app = open("express")
        XCTAssertTrue(app.staticTexts["Nettoyer pour moi"].waitForExistence(timeout: 12))
        let wait = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Bazarde regarde encore")).firstMatch
        for _ in 0..<40 where wait.exists { sleep(1) }
        sleep(2); shot("nettoyer-1")
        func lot() -> Int { let l = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Supprimer ")).firstMatch; return l.exists ? Int(l.label.filter(\.isNumber)) ?? 0 : 0 }
        let before = lot(), group = button(app, "Captures par erreur")
        for _ in 0..<6 where !(group.exists && group.isHittable) { app.swipeUp(velocity: 600); sleep(1) }
        XCTAssertTrue(group.exists, "aucune capture par erreur trouvée"); shot("nettoyer-2")
        group.tap(); sleep(2); shot("nettoyer-planche")
        app.navigationBars.buttons.firstMatch.tap(); sleep(1)
        XCTAssertEqual(lot(), before, "revenir en arrière ne doit rien ajouter")
        group.tap(); sleep(1)
        let tiles = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Photo du")), n = tiles.count
        tiles.firstMatch.tap(); button(app, "Mettre dans le lot").tap(); sleep(2)
        XCTAssertEqual(lot(), before + n - 1); shot("nettoyer-3")
        let cut = button(app, "Couper les bouts")
        for _ in 0..<12 where !(cut.exists && cut.isHittable && cut.frame.maxY < app.frame.height * 0.8) { app.swipeUp(velocity: 600); sleep(1) }
        shot("nettoyer-4"); XCTAssertTrue(cut.exists, "aucun bout à couper trouvé")
        cut.tap(); sleep(2); shot("coupes")
        app.scrollViews.buttons.firstMatch.tap(); sleep(4); shot("coupe-proposee")
        XCTAssertTrue(button(app, "Couper").exists)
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

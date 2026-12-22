# Reprise du projet Tri (note de passation)

App iOS « Tri » : nettoyer la galerie photos/vidéos (swipe, doublons, similaires, rafales, flou,
captures, compression vidéo). SwiftUI + PhotoKit, iOS 17, tout en local, rien n'est envoyé.

## Règles
- Travailler uniquement sur la branche `ios-app` de stacypeps/stacypeps.github.io. Ne toucher à aucun autre projet.
- Ne jamais supprimer sans confirmation (la corbeille de Tri, puis la confirmation d'iOS).
- Les photos ne quittent jamais l'iPhone.
- Les favoris ne sont jamais proposés ni compressés.

## Structure
- `ios/project.yml` (XcodeGen) : cible Tri (com.stacypeps.tri) et TriUITests.
- `ios/Sources/` :
  - Theme.swift (palette et composants)
  - Home.swift (accueil, onboarding, réglages)
  - SwipeSession.swift
  - Express.swift (examiner le nettoyage)
  - Compare.swift (similaires et rafales)
  - Compress.swift
  - BinView.swift
  - Library.swift (analyse et état)
  - Viewer.swift (visionneuse plein écran)
  - Moments.swift (découpage en sorties et voyages, sans dépendance à Photos)
  - Views.swift
- `.github/workflows/ios.yml` : build cloud, captures simulateur dans `dist/shots/`, IPA non signée dans `dist/Tri.ipa`.
- Sur Mac avec Xcode : `brew install xcodegen && cd ios && xcodegen` puis ouvrir Tri.xcodeproj et lancer sur l'iPhone
  (signature : son Apple ID gratuit, à réinstaller tous les 7 jours).

## Où on en est (v2.0)
**Design « La table lumineuse »** (validé avec ChatGPT, l'utilisateur ne veut plus du look « IA vert ») :
- Pellicule = vraies photos seulement. Crayon gras = un choix seulement (cercle bleu garder, croix vermillon jeter, étoile jaune favori).
- Table claire le jour, « Chambre noire » rouge la nuit (Réglages > Lumière). Chiffres en SF compressé, jamais de texte long.
- Interdit : cartes arrondies, dégradés de texte, halos, flou, fausses textures. Composants dans `Table.swift` et `Theme.swift`.

**Fonctions ajoutées** : tri intelligent (`Habits.swift`), objectif de place (`Plan.swift`), Siri (`Shortcuts.swift`), studio vidéo et
test de qualité (`QualityLab.swift`), couper une vidéo sur la pellicule, sans perte possible (`Trimmer.swift`), trait groupé dans les
grilles (`Express.swift`), « Même scène, autre jour » (`Scenes.swift`, empreintes Vision, seuil 0,42 mesuré), loupe en appui long.

**Vérifié au simulateur** : accueil, tri par gestes, trait groupé, corbeille et vraie suppression, coupe sans perte (4K, 5 s, 71,9 -> 40,4 Mo),
même scène, comparaison, objectif, express, réglages, thème nuit.

**Pas encore vérifié** :
- Vraie compression et test de qualité.
- Planche-contact de fin de tri.
- Loupe après sa dernière correction (la photo ne doit plus glisser avec).
- Gestes enchaînés vite : sur 6 faits d'affilée en 60 secondes, 3 choix seulement ont été comptés. À reproduire en premier.
- Visionneuse, Siri, texte très grand, VoiceOver, vrai iPhone.

**Simulateur** : Vision n'y marche pas (pas d'empreintes), donc « similaires » et « même scène » se testent sur iPhone.
Écrans directs avec `SIMCTL_CHILD_TRI_SCREEN=<nom>` : home, swipe, sprint, goal, express, scenes, compare, compressall, bin, settings.

## À faire ensuite
1. Finir la liste « Pas encore vérifié ».
2. Montrer les captures à ChatGPT pour une dernière critique.
3. Analyse la nuit en charge (BGProcessingTask) pour les grosses galeries.
4. Plus tard : version Pro, fiche App Store, page de confidentialité.

Les idées discutées avec ChatGPT, gardées ou écartées, sont dans `IDEES.md`.

L'utilisateur parle français, de façon familière, et préfère recevoir des mises à jour groupées plutôt que des compilations fréquentes.

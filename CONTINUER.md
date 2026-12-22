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
  - Shots.swift (captures d'écran rangées par usage)
  - Stills.swift (Live Photos en image seule)
  - Months.swift (mois par mois, « Ce jour-là »)
  - Faces.swift (sourires et yeux fermés, pour le conseil du comparateur)
  - Albums.swift (ranger dans un album)
  - Share.swift (partager l'original, avec ou sans le lieu)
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

**Captures par usage** (`Shots.swift`) : texte lu sur l'iPhone puis oublié, `shots.json` ne garde que le rangement et la dernière date.
Une date sans année n'est jamais devinée. **Live Photos en image seule** (`Stills.swift`) : le fichier photo est recopié octet pour octet,
l'original attend dans la corbeille ; les photos retouchées, favorites ou avec RAW ne sont pas proposées.
**Dernière du moment** : alerte dans le tri, puis « Moment vidé » (une fois par moment) dans la corbeille.

**Ajouts après comparaison avec 7 apps concurrentes** : mois par mois (`SortSource.month`), « Ce jour-là », visages dans le comparateur,
ranger dans un album (= garder, annulable), partage, « À revoir » (glisser vers le bas, `Marks.later`, passe en dernier dans les files).
Pièges mesurés : retirer le lieu sans redonner les métadonnées fait perdre date et orientation à un JPEG et laisse le lieu dans un HEIC ;
un PNG garde son lieu, donc Tri refuse de le partager « sans le lieu ». Les yeux fermés sont un indice (« peut-être »), un regard baissé trompe.

**Vérifié au simulateur** (iPhone 18 Pro Max) : accueil, tri par gestes, trait groupé, corbeille et vraie suppression, coupe sans perte,
loupe, test de qualité, vraie compression (90,4 -> 8,3 Mo), planche de fin, zoom de la visionneuse, objectif, express, réglages, texte très
grand, thème nuit, 9 captures de test bien rangées, 2 Live Photos séparées avec image identique (md5), alerte du dernier souvenir.
Gestes rapides : 8 sur 8 à trois par seconde. Deux fois, un geste s'est perdu juste après une installation (simulateur à froid, blocages
jusqu'à 0,9 s) ; une première analyse rejouée n'a montré aucun blocage de plus de 92 ms. À confirmer sur un vrai iPhone.

**Règles d'interface** : croix à gauche partout (`TriClose`, sans bulle de verre), choix en cases carrées (`TriSegments`), avancement en pellicule
(`TriProgress`), écran vide en grand (`TriEmpty`), marges de 20, textes alignés à gauche. L'accueil tient sur un écran, les catégories moins
urgentes sont derrière un bouton. Toute vignette recadrée prend `.contentShape(Rectangle())`, sinon elle vole les touches de sa voisine.

**Pas encore vérifié** : Siri, VoiceOver, vrai iPhone, vraies captures d'apps (les 9 de test sont fabriquées), vraies Live Photos d'iPhone,
copie dans les albums de l'original, très grosse galerie, visages sur de vraies photos de groupe, partage d'une vidéo ou d'une HEIC
depuis l'app (la méthode a été testée sur Mac), écrans vides.

**Simulateur** : Vision n'y calcule pas d'empreintes, donc « similaires » et « même scène » se testent sur iPhone. La lecture de texte y marche.
Écrans directs avec `SIMCTL_CHILD_TRI_SCREEN=<nom>` : home, swipe, sprint, goal, express, scenes, compare, compressall, bin, settings, shots, live, moment, viewer, compress,
day, year, month, faces (compare les photos de « Ce jour-là »), scan (écran d'analyse).

## À faire ensuite
1. Essayer sur un vrai iPhone (liste ci-dessus).
2. Bilan mensuel et « rouleau silencieux », gardés avec ChatGPT pour plus tard.
3. Analyse la nuit en charge (BGProcessingTask) pour les grosses galeries.
4. Plus tard : version Pro, fiche App Store, page de confidentialité.

Les idées discutées avec ChatGPT, gardées ou écartées, sont dans `IDEES.md`.

L'utilisateur parle français, de façon familière, et préfère recevoir des mises à jour groupées plutôt que des compilations fréquentes.

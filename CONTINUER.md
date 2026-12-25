# Reprise du projet Bazarde (ancien nom : Tri)

App iOS « Bazarde » (nom proposé le 25 décembre 2026, marque dans `marque/`) : nettoyer la galerie photos/vidéos (swipe, doublons, similaires, rafales, flou,
captures, compression vidéo). SwiftUI + PhotoKit, iOS 17, tout en local, rien n'est envoyé.

## Règles
- Travailler uniquement sur la branche `ios-app` de stacypeps/stacypeps.github.io. Ne toucher à aucun autre projet.
- Ne jamais supprimer sans confirmation (la corbeille de Tri, puis la confirmation d'iOS).
- Les photos ne quittent jamais l'iPhone.
- Les favoris et les photos notées 4 ou 5 étoiles ne sont jamais proposés ni compressés (`PHAsset.isCherished`).

## Structure
- `ios/project.yml` (XcodeGen) : cible Tri (com.stacypeps.tri) et TriUITests.
- `ios/Sources/` :
  - Theme.swift (palette et composants)
  - Home.swift (accueil, onboarding, réglages)
  - SwipeSession.swift
  - Express.swift (examiner le nettoyage)
  - Compare.swift (similaires et rafales)
  - Compress.swift (studio vidéo, téléchargement iCloud, annulation), Encoder.swift (encodage HEVC à débit fixé)
  - Care.swift (étoiles, légendes, mots-clés, taille des fichiers, place iPhone ou iCloud)
  - Bench.swift (mesures, Debug seulement : `TRI_BENCH=vitesse|qualite|galerie|notes`)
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

## Où on en est (v3.0)
**Refonte du parcours** : testée 3 minutes par l'utilisateur, la 2.0 était « pas assez rapide, simple, fun ». Audit de Swipewipe, Slidebox et
Cleanup, puis avis de ChatGPT : l'app s'ouvre sur le tri, plus sur un chiffre. Toutes les fonctions sont gardées.
- `Tabs.swift` : trois onglets. **Trier** (la pile est déjà posée, sujets en haut), **Place** (ce qui pèse, objectif, express, studio),
  **Souvenirs** (ce jour-là, sorties, mois, années). L'onglet Trier reste vivant quand on change d'onglet (`Deck.active`).
- `Piles.swift` : piles de 20, chacune a un sujet, la suivante change de sujet. Vibrations et sons dans `Feel` (Réglages > Sons du tri).
- `SwipeSession(source:deck:)` : le même tri, posé dans l'onglet ou en plein écran. Photo retrouvée d'une autre année en 7e place.
- `Library.partial` : vrai tant que seule la première poignée de photos est chargée. Tout ce qui compte ou totalise attend `!partial`.
- `publication/` : fiche App Store et politique de confidentialité, pas encore en ligne.

**Design actuel, 25 décembre : sobre, comme une app d'Apple.** L'utilisateur a rejeté la « table lumineuse » (blocs de couleur, pellicule,
crayon gras, titres géants, boutons découpés, fond rouge) : « horrible », « codé par IA ». Ne pas y revenir. Règles :
- La photo est le design. Autour : couleurs, police, `TabView`, menus, listes et contrôles standards d'iOS, clair et sombre.
- Pas de décor, de métaphore, de dégradé ni de gros aplats. Rouge = jeter, bleu = garder et action principale, cœur = favori.
- Trois boutons ronds partout (`ChoiceButtons`), une pastille dans un coin pour un choix (`ChoiceMark`). Le sujet de la pile est un menu en haut.
- La carte de tri a toujours la même taille : photo entière, elle-même floue derrière (`Backdrop`) ; remplie si moins de 10 % à rogner. Un fond de couleur
  unie a été essayé et retiré : c'est encore un « bloc ».
- Le poids de la corbeille monte en haut à chaque photo jetée. Place : un bouton, deux outils nommés par leur résultat, trois catégories puis le reste.
- Vitesse : `TRI_BENCH=tri` (simulateur) simule 16 000 photos ; seul arrêt visible, 70 à 140 ms à l'affichage de la fin de pile. Ne mesurer que Mac au repos.
- Mesuré sur l'iPhone 16 Pro (15 933 éléments, compilé optimisé) : `CADisableMinimumFrameDurationOnPhone` fait passer le tri de 60 à 120 images/s,
  pire arrêt 54 -> 17 ms ; première photo nette en 0,25 à 0,32 s. À refaire avec `TRI_BENCH=vrai` (`TRI_TEMPO` = ms entre deux choix) : n'écrit aucun choix.
- Gestes : la loupe avalait un glissement après 0,3 s d'appui, corrigé. `UITests/GestesTests.swift` (mode `gestes`, rien d'enregistré) : deux pertes au
  lancement, Mac saturé (fin du geste arrivée d'un coup, loupe déjà sortie), corrigé ; puis 0 sur 63, trois démarrages à froid, Mac saturé. Reste à lancer sur l'iPhone, déverrouillé. `FonctionsTests.swift` : corbeille, comparer, album, coupe, accès refusé.
- Comparer : ce que montre l'écran l'emporte sur un choix d'avant (une photo reprise sort de la corbeille).
- `TriTheme` garde les couleurs, `Font.big` renvoie aux tailles d'iOS, `TriEmpty` est l'écran vide d'iOS.

**3.0 vérifiée au simulateur** : premier lancement, pile de 20 complète, annulation, planche corrigée, corbeille et vraie suppression, pile
suivante, objectif, express, studio, Live Photos, nuit, très grand texte. **Pas encore** : vrai iPhone (vitesse, sons, vibrations), petit
écran (17e), « Ce jour-là » avec de vraies années.

**Piège du Mac** : le projet est sur le Bureau, donc dans iCloud. Quand le disque est presque plein, iCloud retire les fichiers du Mac et
git, grep ou Xcode se figent. Chercher avec `find . -flags +dataless`, faire revenir avec `brctl download <fichier>`.

## Socle (v2.0)
**Fonctions ajoutées** : tri intelligent (`Habits.swift`), objectif de place (`Plan.swift`), Siri (`Shortcuts.swift`), studio vidéo et
test de qualité (`QualityLab.swift`), couper une vidéo, sans perte possible (`Trimmer.swift`), trait groupé dans les
grilles (`Express.swift`), « Même scène, autre jour » (`Scenes.swift`, empreintes Vision, seuil 0,42 mesuré), loupe en appui long.

**Captures par usage** (`Shots.swift`) : texte lu sur l'iPhone puis oublié, `shots.json` ne garde que le rangement et la dernière date.
Une date sans année n'est jamais devinée. **Live Photos en image seule** (`Stills.swift`) : le fichier photo est recopié octet pour octet,
l'original attend dans la corbeille ; les photos retouchées, favorites ou avec RAW ne sont pas proposées.
**Dernière du moment** : alerte dans le tri, puis « Moment vidé » (une fois par moment) dans la corbeille.

**Ajouts après comparaison avec 7 apps concurrentes** : mois par mois (`SortSource.month`), « Ce jour-là », visages dans le comparateur,
ranger dans un album (= garder, annulable), partage, « À revoir » (glisser vers le bas, `Marks.later`, passe en dernier dans les files).
Pièges mesurés : retirer le lieu sans redonner les métadonnées fait perdre date et orientation à un JPEG et laisse le lieu dans un HEIC ;
un PNG garde son lieu, donc Tri refuse de le partager « sans le lieu ». Les yeux fermés sont un indice (« peut-être »), un regard baissé trompe.

**Compression refaite** : la quasi-totalité des vidéos d'une vraie galerie sont seulement sur iCloud, l'ancienne version les téléchargeait
sans le dire et « Annuler » ne marchait pas. Maintenant : téléchargement affiché, annulation immédiate, vidéos locales d'abord, la suivante se
télécharge pendant l'encodage. `Encoder` fixe le débit (gain annoncé = gain obtenu) et réduit l'image dès la lecture. Mesuré sur iPhone 16 Pro
(extraits de 10 s, vers 1080p) : 2208×2944 HDR 30 i/s x3,4 → x5,2 ; 4K 120 i/s x1,36. Deux encodages en parallèle ne gagnent rien.

**Planches** (24 en plein écran, 20 dans l'onglet Trier) (`SwipeSession.sheetSize`) : pause avec la planche-contact, un reste de 8 ou moins rejoint la planche précédente, pas de
planche pendant les 60 secondes. **Live Photos** : 4 à la fois, arrêt immédiat, abandon si iCloud se tait 45 s.
API iOS 27 derrière `#if compiler(>=6.4)` : le build GitHub utilise un Xcode plus ancien.

**Analyse refaite après mesure sur une vraie galerie (15 866 éléments)** : elle ne finissait jamais. Trois causes : iCloud signale sans arrêt de faux
changements et chacun relançait tout (`Library.matters` filtre, une analyse en cours n'est plus relancée si les photos sont les mêmes) ;
les photos déjà faites étaient recalculées (les empreintes gardées servent maintenant) ; 95 % des captures n'étaient jamais lues, car
seule leur version 600 px est sur l'iPhone (`ShotSorter.read` descend à 600 puis 500, même rangement 60 fois sur 60).
Travail bloquant sur `Lanes` (vrais fils) : dans les tâches Swift, 6 appels synchrones à Photos se figent entre eux.

**Vérifié au simulateur** (iPhone 18 Pro Max) : accueil, tri par gestes, trait groupé, corbeille et vraie suppression, coupe sans perte,
loupe, test de qualité, vraie compression (90,4 -> 8,3 Mo), planche de fin, zoom de la visionneuse, objectif, express, réglages, texte très
grand, thème nuit, 9 captures de test bien rangées, 2 Live Photos séparées avec image identique (md5), alerte du dernier souvenir.
Gestes rapides : 8 sur 8 à trois par seconde. Deux fois, un geste s'est perdu juste après une installation (simulateur à froid, blocages
jusqu'à 0,9 s) ; une première analyse rejouée n'a montré aucun blocage de plus de 92 ms. À confirmer sur un vrai iPhone.

**Règles d'interface** : croix à gauche partout (`TriClose`, sans bulle de verre), choix en `Picker` segmenté (`TriSegments`), barre d'avancement
d'iOS (`TriProgress`), écran vide (`TriEmpty`), marges de 20, textes alignés à gauche. L'accueil tient sur un écran, les catégories moins
urgentes sont derrière un bouton. Toute vignette recadrée prend `.contentShape(Rectangle())`, sinon elle vole les touches de sa voisine.

**Pas encore vérifié** : Siri, VoiceOver, vrai iPhone, vraies captures d'apps (les 9 de test sont fabriquées), vraies Live Photos d'iPhone,
copie dans les albums de l'original, très grosse galerie, visages sur de vraies photos de groupe, partage d'une vidéo ou d'une HEIC
depuis l'app (la méthode a été testée sur Mac), écrans vides.

**Simulateur** : Vision n'y calcule pas d'empreintes, donc « similaires » et « même scène » se testent sur iPhone. La lecture de texte y marche.
Écrans directs avec `SIMCTL_CHILD_TRI_SCREEN=<nom>` : home, swipe, sprint, goal, express, scenes, compare, compressall, bin, settings, shots, live, moment, viewer, compress,
place, souvenirs, day, year, month, faces (compare les photos de « Ce jour-là »), scan (écran d'analyse).

## À faire ensuite
1. Essayer sur un vrai iPhone (liste ci-dessus).
2. Bilan mensuel et « rouleau silencieux », gardés avec ChatGPT pour plus tard.
3. Publier : compte Apple Developer payant, politique de confidentialité en ligne, captures d'écran (voir `publication/`).

Les idées discutées avec ChatGPT, gardées ou écartées, sont dans `IDEES.md`.

L'utilisateur parle français, de façon familière, et préfère recevoir des mises à jour groupées plutôt que des compilations fréquentes.

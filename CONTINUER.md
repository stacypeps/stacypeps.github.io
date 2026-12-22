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
  - Views.swift
- `.github/workflows/ios.yml` : build cloud, captures simulateur dans `dist/shots/`, IPA non signée dans `dist/Tri.ipa`.
- Sur Mac avec Xcode : `brew install xcodegen && cd ios && xcodegen` puis ouvrir Tri.xcodeproj et lancer sur l'iPhone
  (signature : son Apple ID gratuit, à réinstaller tous les 7 jours).

## Où on en est (v1.4)
Fait :
- refonte design (thème vert sombre) ;
- doublons prouvés par SHA-256 ;
- comparateur ;
- compression avec choix de qualité et annulation ;
- examiner le nettoyage ;
- pluriels corrigés (`Fmt.items`).

## À faire ensuite (retours de l'utilisateur : « pas optimale, moche, il manque plein d'améliorations »)
1. **Bug signalé :** « quand je quitte, ça met les détails ». Toucher la carte du swipe ouvre une feuille Détails moche
   (une List système). La remplacer par une visionneuse plein écran soignée (zoom, infos dans un panneau, boutons Garder et Corbeille),
   et vérifier qu'aucun geste de sortie ne l'ouvre par erreur.
2. **Swipe :**
   - en-tête plus simple (la grille va dans un menu « … ») ;
   - fond flouté aussi pour les vidéos ;
   - l'aide n'est plus une bulle posée sur la photo ;
   - pastille Compresser aux couleurs du thème (elle est bleue) ;
   - boutons plus grands, avec un fond teinté.
3. **Écrans de fin** (DoneView, BinView, SuccessView) : un seul composant au thème, sans emoji 🎉 ni bouton système.
4. Pluriels restants : « N photos », « N vidéos » quand N vaut 1 (Compare, Compress, Home).
5. Discuter du design avec ChatGPT via Claude in Chrome (l'utilisateur le souhaite) et appliquer le meilleur, au niveau App Store.
6. Plus tard : version Pro (StoreKit 2), fiche App Store, page de confidentialité.

L'utilisateur parle français, de façon familière, et préfère recevoir des mises à jour groupées plutôt que des compilations fréquentes.

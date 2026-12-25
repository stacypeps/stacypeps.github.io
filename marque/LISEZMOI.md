# Marque Bazarde

- Nom : Bazarde. Le mot est l'ordre qu'on se donne. Rien à voir avec l'identifiant technique, qui reste `com.stacypeps.tri`.
- Signe : deux photos l'une sur l'autre font un B, celle du dessus part. Fichiers `logo-*.svg`.
- Couleurs : jaune #FFD60A, noir #111111, blanc, rouge #FF3B30 seulement pour jeter.
- Police : Bricolage Grotesque (Google Fonts, licence libre OFL) pour la communication. Dans l'app : celle d'iOS.
- Mouvement : tout part à gauche ou à droite, comme le geste de l'app. Pas de fondu décoratif.
- Ton : on parle comme à un pote, phrases courtes, aucun chiffre inventé.

## Le film (18 s, 1080 x 1920, 60 images par seconde)
Dans `film/` : `npm install`, `python3 son.py`, puis `npx remotion render Film ../bazarde-film.mp4 --crf=16`.
Les écrans viennent de l'app (`UITests/TournageTests.swift`), les photos sont dessinées par `Photos.tsx`,
le son est calculé par `son.py` : aucun droit à payer pour les images ni la musique.

# Marque Bazarde

- Nom : Bazarde. Le mot est l'ordre qu'on se donne. Rien à voir avec l'identifiant technique, qui reste `com.stacypeps.tri`.
- Signe : deux photos l'une sur l'autre font un B, celle du dessus part. Fichiers `logo-*.svg`.
- Couleurs : jaune #FFD60A, noir #111111, blanc, rouge #FF3B30 seulement pour jeter.
- Police : Bricolage Grotesque (Google Fonts, licence libre OFL) pour la communication. Dans l'app : celle d'iOS.
- Mouvement : tout part à gauche ou à droite, comme le geste de l'app. Pas de fondu décoratif.
- Ton : on parle comme à un pote, phrases courtes, aucun chiffre inventé.

## Le film : « l'enquête » (26,6 s, 1080 x 1920, 60 images par seconde)
Faux documentaire criminel sur une galerie trop pleine. Un seul décor en 3D (three.js) : les pièces à conviction, le suspect (ton pouce), puis l'app, et le dossier jaune qui se referme en logo.
Dans `film/` : `npm install`, puis (Python avec numpy et scipy)
`ffmpeg -i voix.mp3 -af atempo=1.05 -ar 48000 -ac 1 voix.wav`, `python3 son.py voix.wav public/son3.wav`,
`npx remotion render Enquete ../bazarde-film.mp4 --props='{"n":18}' --crf=17`. `n` = qualité : 3 pour un brouillon, 18 pour le final.
Les images sont calées sur la voix : si on change la voix, refaire les instants `V` dans `son.py` et `T` dans `src/Enquete.tsx`.
Voix : ElevenLabs, « Dossier grave vive ». Avant une pub, vérifier que la formule ElevenLabs permet l'usage commercial.
Musique et bruitages : composés par `son.py`. Écrans : ceux de l'app. Photos : dessinées. « 66 Mo » est l'estimation affichée par l'app.

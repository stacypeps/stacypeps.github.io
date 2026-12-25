# Marque Bazarde

- Nom : Bazarde. Le mot est l'ordre qu'on se donne. Rien à voir avec l'identifiant technique, qui reste `com.stacypeps.tri`.
- Signe : deux photos l'une sur l'autre font un B, celle du dessus part. Fichiers `logo-*.svg`.
- Couleurs : jaune #FFD60A, noir #111111, blanc, rouge #FF3B30 seulement pour jeter.
- Police : Bricolage Grotesque (Google Fonts, licence libre OFL) pour la communication. Dans l'app : celle d'iOS.
- Mouvement : tout part à gauche ou à droite, comme le geste de l'app. Pas de fondu décoratif.
- Ton : on parle comme à un pote, phrases courtes, aucun chiffre inventé.

## Le film : « l'enquête » (33 s, 1080 x 1920, 60 images par seconde)
Un iPhone plein, une avalanche de photos, trois preuves, un coupable (ton pouce), puis l'app : jeter ou garder, ce qu'elle retrouve, la vidéo allégée, 38 Go récupérés, rien ne sort de l'iPhone.
Un seul décor en 3D (three.js). Sous-titres : `DITS` dans `src/Enquete.tsx`. `HORLOGE` relie le temps du film au temps propre des scènes.
Dans `film/` : `npm install`, puis (Python avec numpy et scipy)
`ffmpeg -i voix.mp3 -af atempo=1.08 -ar 48000 -ac 1 voix.wav`, `python3 son.py voix.wav public/son4.wav`,
`npx remotion render Enquete ../bazarde-film.mp4 --props='{"n":18}' --crf=18`. `n` = qualité : 3 pour un brouillon, 18 pour le final.
Voix : ElevenLabs v4, « Dossier grave vive », avec la consigne `[very deep, dark, falling tone]` devant chaque bloc et des phrases courtes finies par un point. Sans cette consigne, la voix sort bien plus aiguë. Avant une pub, vérifier que la formule ElevenLabs permet l'usage commercial.
Musique et bruitages : composés par `son.py`. Écrans : ceux de l'app.
Chiffres : « 38 Go », « 12 000 photos » et ceux des écrans Place et Nettoyage rapide sont un exemple inventé (mention à l'image). À remplacer par un vrai cas mesuré avant une pub payante. « 1,2 Go » suit le calcul d'estimation de l'app pour une vidéo 4K de 4 Go et 6 min.

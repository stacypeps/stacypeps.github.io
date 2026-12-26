# Baz, l'IA de Bazarde

Baz est le nom que voit la personne : le début de Bazarde, avec la bouche du logo pour visage (`ios/Sources/Baz.swift`, `BazStage.swift`).

Deux IA rangées dans l'app iPhone, sans internet :
- **Bazarde** (4,2 Mo, la nôtre, décrite plus bas) dit si une photo est ratée. Ce qu'elle dit du sujet ne sert plus sur iPhone, seulement pour les vidéos et Android.
- **Cerveau** (66 Mo) dit ce que montre la photo.

## Cerveau
- `ios/Resources/Cerveau.mlpackage`, utilisé par `ios/Sources/Family.swift`.
- Base : SigLIP 2 ViT-B/16-256 de Google, licence Apache 2.0 (citée dans les réglages de l'app). Nous avons entraîné les deux dernières couches sur 23 860 photos publiques, des mèmes fabriqués et 886 photos difficiles corrigées à la main, dont 221 rues, vitrines et enseignes. Cinq petites couches votent. Puis nous avons réduit les poids à 6 bits.
- Entrée : photo entière étirée en 256 × 256, RVB. Sortie : 17 notes qui font 1, dans l'ordre de `Family` (`image … autre, vehicule, plante, dessin`).
- Règle : papiers + prix > 0,8 (ou prix + étiquette > 0,6), alors la plus forte ; sinon la famille dont la note dépasse 0,7 ; sinon rien. Un « ticket » ou un « document » sous 0,95 doit en plus avoir du texte lisible.
- Examen sur 309 photos pièges, jamais apprises, version 3 puis 4 : justes 200 → 199, rangées à tort en papier, prix ou mème 29 → 19, utiles trouvées 132 → 123 sur 170. Rues et vitrines prises pour un papier : 17 → 7 sur 46. Sur les 6 encore prises pour un ticket ou un document, la vérification du texte en retire 5. Au hasard : 18/1 800. Plus prudente, elle en trouve donc un peu moins.
- À savoir : le réglage final a été choisi sur ces mêmes photos pièges, donc le vrai score est sans doute un peu plus bas. Les mèmes d'essai sont fabriqués. Les prix et étiquettes restent la famille la plus faible.
- Papiers d'identité : dès 0,12 la photo est protégée, même floue ou en capture. Jamais proposée, sauf une copie exacte en trop.
- Code, à lancer dans l'ordre : `entrainement/cerveau/` `conv.py`, `vec.py`, `mots.py`, `tete.py`, puis `hesite.py` et `planche2.py` (planches de photos hésitantes), `main.py` (réponses corrigées à la main), `rue.py` (rues et enseignes), `tete4.py`, `texte.swift` (texte lisible), `id4.py` (papiers d'identité), `final4.py`. `tete4.npz` : les couches entraînées, `tete3.npz` : la version d'avant.
- Android : export ONNX à faire.

## Les sujets et la recherche (version 5 du Cerveau)
- Le Cerveau donne en plus 768 nombres (`sens`), gardés sur l'iPhone pour chaque photo et chaque capture (769 octets). `ios/Resources/Sujets.bin` et `Sujets.json` : 659 phrases déjà traduites en nombres, soit 115 sujets de photos, 14 genres de captures et 537 mots à chercher. On peut en ajouter sans tout relire.
- Règle d'un sujet : note au-dessus de son seuil (-4, ou -3 pour les sujets où l'IA se trompe plus) et nettement plus haute que sur des photos quelconques ; ou un peu en dessous, mais exceptionnellement haute. Les sujets trop souvent faux sur les planches publiques ont été retirés des piles (coiffure, clés, meuble, désert…), ils restent dans la recherche.
- Sujets appris (`apprend.py`, après `exporte.py`) : 97 sujets ont leur petit modèle, entraîné en deux passes sur 23 401 photos publiques, jamais sur celles d'une galerie personnelle. Jugé avec les titres écrits par les photographes, sur des photos jamais vues : 45 % des photos au titre utilisable retrouvées, contre 14 % avec les phrases seules. Un titre est un juge sévère (« dog » peut titrer une photo sans chien) : c'est l'écart qui compte. Les 18 autres sujets n'avaient pas assez d'exemples publics et se reconnaissent encore aux phrases.
- Seuil réglé sujet par sujet (`PAR` dans `apprend.py`), en regardant des photos limites (`planches4.py`, `planches5.py`) : plus bas pour les voitures, fleurs, animaux sauvages ou plats, plus haut pour « Danse », « Colis » ou « Place de parking ».
- Leçons (`maitre.py`, `corrige.py`, `lecon2.py`, `verites.json`) : 797 photos publiques vérifiées à l'œil une par une, dont 160 gardées pour l'examen. Elles comptent six fois plus que les réponses automatiques.
- Certitude (`certain` dans `Sujets.json`, lu par `Vocabulary.label`) : six indices disent si le premier mot est sûr. À 0,65, Baz parle sur 80 % des photos de l'examen (63 % avant) et a raison environ 94 fois sur 100. Sur 149 autres photos publiques tirées au hasard : il parle sur 83 %, 4 à 6 erreurs sur 124. Le juge est celui qui a corrigé les leçons, et la certitude finale a été réglée avec l'examen compris : sur une vraie galerie, le score peut être plus bas.
- L'app répond comme l'entraînement (`parite.py`, puis `TRI_BENCH=sujets`) : même premier mot sur 3 999 photos sur 4 000, et 3 969 avec les nombres arrondis comme dans l'app.
- Examen par deux juges, 120 photos publiques nommées, jamais apprises ni déjà montrées (`juge.py`) : 5 fausses selon ChatGPT, environ 7 selon nous, donc autour de 94 %. ChatGPT s'est trompé sur plusieurs photos aux deux tours. Les photos limites et l'examen viennent de la même base : sur une vraie galerie, le score peut être plus bas. L'IA reste muette sur environ 4 photos publiques sur 10. Après cet examen, 8 sujets ont encore été assouplis, vérifiés sur planche seulement.
- Ton goût (`Taste.swift`, réglé avec `gout.py`) : pour chaque photo, l'app regarde les 15 choix passés les plus ressemblants. Elle ne propose un groupe que si elle aurait eu raison au moins 8 fois sur 10 sur les anciens choix. Sur des utilisateurs simulés, 91 à 96 % juste une fois activée, souvent après plusieurs centaines de choix ; jamais activée pour quelqu'un qui jette au hasard.
- Par ressemblance (`Senses.kindred`) : une photo sans sujet prend celui de ses voisines (au moins 4 sur ses 15 plus proches, et 60 % d'entre elles). 96 % d'accord sur 737 photos publiques dont le sujet était déjà sûr, donc plutôt faciles. Le reste est mis en piles ; une pile entière peut recevoir un nom, sinon elle s'appelle « Se ressemblent ».
- « Du même genre » : images à plus de 0,75 de ressemblance.
- Vérifié à l'œil sur des photos publiques seulement. Pas de pourcentage de bonnes réponses : il n'y a pas de vraies captures d'iPhone dans la base publique, donc le rangement des captures n'est pas mesuré.
- Code : `entrainement/sujets/` (`liste.py`, `plus.py`, `exporte.py`, `strict.py`, `proches.py`, `nouveaux.py`, `voisins.py`, `piles.py`) et `entrainement/cerveau/final5.py`.

Une petite IA rangée dans l'app. Elle regarde une photo et dit deux choses : ce qu'elle montre (photo normale, ticket, document, capture d'écran, photo d'un écran) et si elle est ratée (nette, floue, doigt devant l'objectif, noire). Rien ne sort du téléphone. Elle propose, la personne décide.

## Fichiers
- iPhone : `ios/Resources/Bazarde.mlpackage` (4,2 Mo), utilisé par `ios/Sources/PhotoAI.swift`.
- Android : `android/bazarde.onnx` (8,1 Mo), à lire avec ONNX Runtime. Pas encore d'app Android, seule l'IA est prête.
- `entrainement/` : le code, dans l'ordre `prof.py` (trie les photos), `liste.py`, `donnees.py`, `entraine.py`, `bilan.py`, `exporte.py`. `petite.pt` : les poids, pour reprendre l'entraînement.

## S'en servir (iPhone et Android, même règle)
1. Photo entière étirée en 256 × 256, couleurs RVB de 0 à 255 (ONNX : `1×3×256×256`, nombres à virgule).
2. Sortie : 9 notes. `normale, ticket, document, capture, ecran` puis `nette, floue, doigt, noire`.
3. Ratée si floue + doigt + noire dépasse 0,9. Sinon papier si ticket + document + capture + ecran dépasse 0,8 (un papier est seulement rangé, jamais accusé). Le nom est la note la plus haute de la famille.
4. « Ticket » se confirme en lisant le texte : au moins deux montants et un mot comme total ou TVA. Sinon c'est un document.

## La base de photos
17 132 photos libres de droits, aucune photo d'utilisateur ni de l'auteur de l'app : 13 409 pour apprendre, 1 220 pour régler, 2 503 pour l'examen.
- Open Images (CC BY 2.0) : auteurs et liens dans `credits.csv`.
- CORD v2, tickets de caisse (CC BY 4.0, Clova AI).
- Étiquettes gardées seulement quand l'humain et une grande IA (SigLIP 2, Apache 2.0) sont d'accord.
- Les flous, les doigts et les photos noires sont fabriqués à partir de ces photos.

Départ : MobileNetV3 déjà entraîné sur ImageNet (Apache 2.0), puis 12 passages sur notre base et 5 avec des cas plus durs.

## Résultats sur 2 503 photos jamais vues
- Papiers et écrans trouvés : 88 %. Photos normales prises pour un papier : 0,3 %.
- Flou fabriqué trouvé : 93 %, doigt et photo noire : 99 %. Photos nettes accusées : 0,2 %.
- Second essai, 62 autres images abîmées autrement : fort bougé et nuit floue sont mieux vus qu'avec la mesure seule, le flou léger reste mieux vu par la mesure. L'app garde donc les deux.

## Limites
- Les ratés de l'examen sont fabriqués comme ceux de l'entraînement : sur de vrais ratés, le score sera plus bas.
- Un doigt dessiné autrement a été vu comme « flou », pas comme « doigt ».
- L'examen a servi deux fois (avant et après les cas durs) : chiffres un peu optimistes.
- Pas encore essayée sur une vraie galerie.

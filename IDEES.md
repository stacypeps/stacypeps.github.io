# Idées pour Tri (discussion avec ChatGPT, décembre 2026)

Discussion : dossier « Tri - App iOS » dans ChatGPT.
Règle retenue : Tri ne décide jamais à la place de l'utilisateur, il lui donne de meilleures raisons de décider.

## Gardées et codées
| Idée | Ce qui a été fait |
|---|---|
| Moments | Sorties et voyages. Pause de 6 h = nouveau moment ; les jours se recollent à plus de 80 km de la zone habituelle |
| Tri de 60 secondes | Le plus gros gain d'abord, le chrono part au premier geste, se met en pause, rien n'est supprimé à la fin |
| Pourquoi | Une phrase par suggestion |
| Vidéos très courtes | Catégorie « à vérifier », jamais précochée |
| Mois par mois | Une année s'ouvre sur ses mois, la partie triée du film s'estompe. Remplace « Par année » |
| Signature du swipe | Un contour se trace et se referme quand le choix est validé, avec un halo |
| Accueil | Une carte vedette, tuiles photo en 2 colonnes |
| Tri intelligent | Apprend tes habitudes, phrase affichée après 8 choix |
| Objectif de place | Plan qui touche le moins de souvenirs possible |
| Couper au lieu de jeter | Deux traits sur la pellicule, sans perte si on veut |
| Trait groupé | Un trait barre plusieurs photos, rien n'est supprimé directement |
| Même scène, autre jour | Ressemblances à des jours différents, tout est gardé par défaut |
| Table lumineuse | Essayée puis retirée : décor rejeté par l'utilisateur, remplacée par le style standard d'iOS |
| Captures par usage | Codes, billets, colis, conversations, date passée. Le texte lu n'est jamais gardé |
| Live Photos : l'image seule | La photo reste identique, l'original attend dans la corbeille |
| Dernier souvenir d'un moment | Une phrase dans le tri, une alerte dans la corbeille |
| Fin de tri | Le bouton principal vérifie, supprimer passe en second |
| Ce jour-là | Les photos de la même date les autres années : on regarde, on trie si on veut |
| Visages | Sourires et yeux peut-être fermés, pour conseiller la meilleure photo d'un groupe |
| Albums | Ranger pendant le tri, le dernier album utilisé est proposé directement |
| Partage | L'original, avec ou sans le lieu |
| À revoir | Glisser vers le bas : ni gardé ni jeté |
| Planches de 24 | Le tri a une vraie fin toutes les 24 photos, chaque choix se corrige d'un toucher sur la planche |
| Étoiles, légendes, mots-clés (iOS 27) | 4 ou 5 étoiles = protégée comme une favorite, les copies gardent tout |
| Place iPhone / iCloud | Dites séparément dans la corbeille, jamais additionnées |
| Reçu | Originaux, copies, gain réel, après une compression ou des Live Photos |

| Ouvrir sur le tri | La première photo est déjà posée, aucun écran avant |
| Piles de 20 à thème | Contre l'ennui : jamais 100 décisions identiques, le sujet change à chaque pile |
| Photo retrouvée | Une photo d'une autre année glissée dans la pile récente |
| Trois sons, trois vibrations | Garder, jeter, favori se reconnaissent sans regarder ; se coupent dans les réglages |
| « À récupérer » puis « libérés » | On ne confond jamais ce qui est choisi et ce qui est supprimé |

## Photos floues : nouvelle mesure (25 décembre 2026)
`Sharpness.swift`. L'ancienne règle (laplacien + note esthétique) ratait le flou moyen et accusait les photos sombres et les portraits.
Essai sur 62 images, floutées exprès : flou net à l'œil trouvé 62 fois sur 62 (avant 25), photo nette accusée 0 fois (avant 2), portrait à fond flou accusé 0 fois (avant 25), photo de nuit nette accusée 0 fois (avant 11).
Limites : photo de nuit floue avec beaucoup de grain, toujours ratée (avant 13 sur 62) ; fort flou de bougé, 14 sur 62 (avant 34, mais avec des photos nettes accusées à tort) ; pas encore essayé sur une vraie galerie.
L'IA d'Apple (iOS 27, Apple Intelligence, dans l'iPhone) relit les cas douteux : elle peut innocenter une photo ou trancher quand il n'y a aucun contour, jamais accuser une photo mesurée nette. Sans elle, l'app marche pareil.

## Notre propre IA dans l'app
Une petite IA (4,2 Mo) entraînée par nous sur 13 409 photos libres de droits, avec des ratés fabriqués. Elle reconnaît tickets, documents, captures, photos d'écran, flou, doigt et photo noire, sur tous les iPhone. Même IA prête pour Android (`ia/android/bazarde.onnx`). Détails, chiffres et limites : `ia/LISEZMOI.md`.
Choisie contre deux autres sur un entraînement court : MobileNetV4 small (moins juste) et EfficientNet-Lite0 (trop gourmande en mémoire pour finir l'essai).
Règle : on additionne les notes d'une même famille et on exige 90 %. Papiers trouvés 88 % (77 % avec la note la plus haute et 80 %), photos normales dérangées 0,3 %.
Elle s'ajoute à la mesure de netteté et à l'IA d'Apple, elle ne les remplace pas. À faire : l'essayer sur une vraie galerie.

## Bruits du balayage refaits
Les anciens grésillaient : « jeter » était du souffle brut (38 % de l'énergie au-dessus de 3 kHz), « garder » claquait au départ. Vu avec ChatGPT : un objet qu'on touche, pas un bip. Une photo cartonnée qu'on pose, un carton qu'on écarte, deux coups de crayon.
Pris : 5 variantes par geste, pas de notes qui montent. Refusé : le souffle qu'il proposait encore dans « jeter ». Tout est calculé par `marque/sons_app.py`, qui sait aussi faire « bois » et « bulle ».

Pas validés : l'utilisateur les trouve mauvais. Gemini a écouté à l'aveugle 4 familles fabriquées par calcul (carte 6,5/10, goutte 6, billes 5, clavier 3,5) : « trop synthèse, il manque la vraie matière ». Sur TikTok, ce qui marche est toujours un vrai enregistrement (clavier, petits objets qui claquent, cire). Suite : partir de vrais enregistrements libres de droits, 3 à 5 prises par geste, et faire choisir à l'oreille avant de les mettre dans l'app.

Décision : les vrais enregistrements ne plaisent pas non plus. L'app est donc muette pendant le tri, avec seulement les vibrations. À reprendre un jour avec un exemple de bruit que l'utilisateur aime (les essais sont dans l'historique).

## L'IA regarde aussi les vidéos et les captures (26 décembre 2026)
`VideoEye.swift` : jusqu'à 24 images par vidéo, jamais la vidéo entière, rien n'est téléchargé d'iCloud. Trouve les vidéos noires, floues, cachées par un doigt ou sans aucun mouvement, et les débuts ou fins ratés à couper.
Essai sur 256 clips de 8 s fabriqués avec 16 photos libres, plus 5 vraies vidéos Apple : noires, poche, floues et immobiles 80 sur 80 ; doigt 11 sur 16 ; fins noires et débuts flous à couper 32 sur 32 ; fins avec un doigt 13 sur 16. Vidéos correctes accusées : 1 sur 112 (un portrait à fond flou). Feu d'artifice, nuit et pied fixe avec un passant : jamais accusés.
Limites : clips fabriqués, avec les mêmes flous et doigts que l'entraînement de l'IA. À essayer sur de vraies vidéos ratées.
La mesure de netteté ne marche pas sur une image tirée d'une vidéo (la compression dessine de faux contours) : l'IA décide, la mesure peut seulement innocenter.

Captures ratées (`Shots.swift`) : noires, vides, écran verrouillé, écran d'accueil. Essai : noires et vides 24 sur 24, accueil 24 sur 25, verrouillé 23 sur 25 (22 et 18 sur 25 avec la petite version gardée sur l'iPhone). Un mot, un code ou un numéro seul au milieu du vide n'est jamais accusé.
Photos vides ou noires : 40 fabriquées trouvées sur 40, 0 photo normale accusée sur 1 800. Un point clair dans le noir protège la photo : le premier essai accusait une photo de la lune.
368 captures normales : la seule signalée montre bien un écran d'accueil.

« Nettoyer pour moi » remplace « Nettoyage rapide » : un seul lot, « Sûr » (doublons exacts, captures noires ou vides) déjà coché, « À vérifier » jamais coché sans que la planche ait été ouverte et validée, puis « À garder, en plus léger » (compresser, couper, Live Photos).

## L'analyse refaite : rapide, visible, et qui conseille (26 décembre 2026)
Retour d'essai réel : des textes rangés en « tickets de caisse », rien qui libère vraiment de la place, aucune impression d'analyse, pas d'écran de chargement.

Cause des faux tickets : la règle d'Apple (`isUtility`), ajoutée à la nôtre, prenait 20 photos normales sur 150 pour un papier. Elle est retirée. Avec notre IA seule, au seuil de 0,8 : 17 sur 1 800. « Ticket » demande en plus deux montants et un total lus sur la photo : 54 vrais tickets confirmés sur 70, 0 document sur 2 ; les autres restent « document ».
Captures : mots entiers et plusieurs preuves exigées. Sinon « Autres textes ». Nouvelle bande « Réseaux sociaux ».

Ordre de l'analyse : d'abord ce qui trouve (notre IA, netteté, lumière), puis les copies, puis la comparaison, et la note d'Apple seulement dans les groupes. Calcul par photo dans la première passe : environ 4 ms contre 14, mesuré sur Mac. Pas encore mesuré sur iPhone.

Gardées :
- L'analyse s'ouvre au premier lancement : photos regardées, avancement, temps restant, trouvailles. Puis un bilan classé par Go, avec 3 conseils en tête. Un élément n'est compté qu'une fois.
- « Copies en plus petit » : la même photo renvoyée par message. Sur 700 photos, une copie reste au-dessus de 0,997, deux photos différentes sous 0,90 ; seuil 0,992.
- « Images enregistrées » : albums d'apps et noms de fichier. Jamais présenté comme certain, rien de coché d'avance.

Défaut corrigé : « Presque identiques » gardait la première photo de la série, pas la meilleure. Maintenant la mieux notée reste, et si tu la jettes, une autre est gardée. Une petite copie n'est jamais proposée en même temps que sa bonne version.

Écartées : trente catégories, affirmer qu'une image vient de WhatsApp sans son album, retirer l'analyse des vidéos ou des doigts pour aller plus vite.

## Écartées
- Marge de 84 pt en bas des listes : le contenu coupé par la barre, c'est le défilement normal ; tout est visible en bas de page.
- Gros chiffre en page d'accueil : une statistique ne donne pas envie de commencer. Il est dans l'onglet Place.
- Limite de gestes, pub ou abonnement : c'est le premier reproche fait à Swipewipe.
- Photo limitée à 55 % de l'écran : la photo est le sujet, elle prend toute la place.
- Vouvoiement : Tri tutoie.
- Pause de 18 h pour les Moments : quelqu'un qui photographie tous les jours aurait un seul moment géant.
- « Gros mangeurs » : c'est déjà « Les plus lourds ».
- Photo inclinée en permanence : seulement pendant le geste.
- Nom de la ville dans les Moments : il faudrait envoyer la position à un service de cartes.
- Séries de jours et récompenses : elles poussent à trier vite, pas bien.
- Retirer d'office de la suppression les éléments « à revérifier » : ils ont été choisis un par un, l'alerte suffit.
- État de synchronisation iCloud : iOS ne le donne pas aux apps, on n'affiche rien qu'on ne sait pas.
- Analyse promise « pendant la nuit » : iOS ne garantit rien. L'analyse reprend où elle s'était arrêtée.
- Alléger les photos 48 Mpx : trop de risque pour un petit gain.

## Pour plus tard
- Widget « Ce jour-là », compression des photos, version anglaise.
- Bilan mensuel et « rouleau silencieux ».
- Annoncer « Original sur iCloud » quand le réseau manque.

## Grosse IA et ouverture (26 décembre 2026)
- Fait : une IA bien plus forte dans l'app (17 familles : mèmes, prix, étiquettes, tableaux, tickets, plats, animaux…), le mot affiché sur chaque photo pendant l'analyse, « Trie par sujet » dans le bilan et dans l'onglet Trier.
- Fait : papiers d'identité protégés, jamais proposés.
- Fait : « Ce que tu jettes d'habitude », dès 8 choix et 8 sur 10 jetés. Jamais coché d'avance, jamais les photos de personnes.
- Fait : ouverture animée, le logo avale quatre photos et claque.
- Écarté : deviner les goûts photo par photo (1 proposition juste sur 3), famille « accident » (n'importe quoi).
- Fait : deux photos du même genre jetées, l'app propose les autres d'un coup (« Voir les 17 autres »). Rien n'est choisi d'avance, une fois par genre, jamais les personnes ni les papiers d'identité.
- Fait : l'analyse ne fait plus attendre. Les gains déjà connus s'affichent tout de suite, les captures sont lues d'un coup d'œil, le rangement précis se fait en silence.
- Fait : une rue pleine d'enseignes n'est plus prise pour un ticket (photos corrigées à la main, et texte vérifié).
- Fait : onglet « Chercher ». On tape « chien », « plage », « Snapchat »… l'IA ramène les images, sans internet. Dessous, une pile par sujet, avec son poids.
- Fait : les captures sont rangées par ce que l'IA voit (Snapchat et stories, messages, achats, jeux…) et plus seulement par leur texte. Banque, billets, cours et messages ne sont jamais barrés d'avance.
- Fait : « Voir celles du même genre » depuis n'importe quelle photo.
- Fait : nouveaux sujets (vêtements, produits, immeubles…) et rangement par ressemblance. Une photo que l'IA ne sait pas nommer prend le sujet de ses voisines, le reste forme des piles « Se ressemblent ».
- Fait : 79 sujets entraînés sur des photos publiques (trois fois plus de photos retrouvées) et une IA qui apprend de chaque choix pour mettre devant ce que tu jettes.
- À faire : 23 sujets manquent d'exemples (tenue, sac, salle de sport, jouet…). Il faut une base publique de plus.

## ChatGPT teste l'IA (26 décembre 2026)
Premier test, 120 photos publiques nommées et 40 sans mot. Il en jugeait 10 fausses, dont 3 à tort (il a corrigé), et en avait raté 2. Second test après corrections : 5 fausses selon lui, environ 7 selon nous.
- Fait : 14 sujets de plus (conférence, instruments, ferme, reptiles, course, camions, parking, meubles, Noël, valise, danse, militaires, cartes, dessins), « Personnes debout » retiré, un seuil par sujet.
- Fait : l'IA pose une question dans le bilan : « Tes captures « Snapchat et stories », tu les jettes d'habitude ? ». Oui ouvre la pile, rien n'est coché. Non : plus jamais proposées, sauf en double ou ratées. Trois questions au plus, seulement sur ce qu'on accumule (captures, colis, vêtements, plats), jamais sur les personnes, papiers, messages ou souvenirs, jamais deux fois sur les mêmes photos. La réponse se change dans les réglages.
- Fait : « Vieilles photos d'objets », plus de 6 mois, une pile par genre dès 40. Jamais cochées d'avance.
- Écarté : regrouper les captures presque identiques. Mesuré : 43 sur 6 077.
- Écarté : une confirmation « Appliquer aux 80 photos » (rien n'est supprimé en répondant), nommer soi-même les piles, note esthétique sur toutes les photos, assistant qui discute, descriptions longues.
- À suivre : Go libérés par minute, sans regret. C'est la mesure qui compte, plus que le nombre de sujets reconnus.

## L'IA s'appelle Baz (26 décembre 2026)
- Fait : un nom et un visage, la bouche du logo. Baz a son onglet (à la place de « Chercher »), se présente à l'ouverture, pose ses questions, et dit ce qu'il voit sous chaque photo à trier.
- Fait : « Baz s'est trompé ». On lui montre la photo mal rangée, elle quitte la pile, et les presque pareilles aussi. Gardé sur l'iPhone, rien n'est supprimé.
- Fait : l'analyse se regarde. Les vraies photos défilent, Baz les scanne, dit le mot et les avale. La lumière autour de l'écran prend la couleur de la photo avalée. Les nombres montent en direct, le total monte à la fin.
- Règle : on ne montre que des photos vraiment lues. Pas de fausse attente ajoutée à l'analyse.
- Respecte « Réduire les animations ». Vibration légère sur les douze premières bouchées seulement.
- Écarté : « Fouine » (fait curieux), un assistant qui discute, le halo d'Apple recopié.

## Baz plus rapide, et plus satisfaisant à regarder (26 décembre 2026)
Vitesse, à résultat égal :
- Vidéos : début, fin et milieu d'abord ; dès que ces images prouvent que la vidéo est bonne, on s'arrête. Deux à la fois au lieu d'une. 21 vidéos d'essai : 25 s -> 12 s, 0 verdict différent.
- Comparaison : deux photos prises à la suite ne sont comparées avant le bilan que si Baz les trouve proches (0,75). Sur 6 998 paires, 44 % de moins, et aucune des 934 paires semblables perdue, même à 0,85. Les autres passent ensuite, en silence.
- Netteté : un tiers de temps en moins, notes identiques sur 397 photos. Une seule réduction d'image pour les deux IA. Les totaux se recalculent toutes les 3 s, plus à chaque paquet. La lecture du texte des captures attend la fin du bilan.
- Relecture complète sur simulateur (137 photos, 21 vidéos) : 44 à 49 s -> 31 s, mêmes conseils ligne par ligne. Le simulateur n'a pas de puce d'IA : durée sur iPhone à mesurer. Sur Mac, Baz prend environ 6 ms par photo : c'est lui qui fixe la durée, le reste se fait en parallèle.

Défaut corrigé : « Tout relire » lancé pendant une comparaison silencieuse ne relisait pas les photos ; l'analyse arrêtée réécrivait ses anciens résultats par-dessus.

À regarder : premiers paquets de 8 puis 16 (première photo en 3 s environ au lieu de 10), une photo sur quatre regardée en détail et les autres avalées vite, une onde de la couleur de chaque photo, son sujet qui s'allume, « + 14 Mo » quand Baz trouve de la place, une vague de lumière à la fin. Seulement des photos vraiment lues et de vrais gains, aucune attente ajoutée. Rien de tout ça ne bouge avec « Réduire les animations ».

Mesure : `TRI_BENCH=relecture` (relit tout, n'écrit que des nombres).

**Mesuré sur un vrai iPhone 16 Pro** (26 décembre 2026, version optimisée, iPhone déjà chaud) : tout relire, soit 8 772 photos, 6 443 captures
et 759 vidéos, prend 4 min 14. Captures finies en 3 min 05, vidéos en 1 min 04. Sur 30 vidéos, s'arrêter dès que c'est sûr : 20,7 s → 7,2 s,
aucun verdict différent. Pas de mesure « avant » sur le même iPhone. La fluidité et les vibrations restent à juger en main.

## Fini les blocages, et on parle à Baz (27 décembre 2026)
Cause des blocages : tout le classement se refaisait sur le fil de l'écran à chaque paquet de photos lu. Les essais se faisaient sur 158 éléments : invisible.
Les mesures se font maintenant avec 19 300 éléments (`TRI_BENCH=gros`, simulateur seulement).
- Classement, lecture des fichiers au lancement, lot de « Nettoyer pour moi » et rangement des captures : calculés à côté, l'écran n'attend plus.
- Le pourcentage et la lumière se redessinent seuls, pas l'écran entier. Le flou de la lumière est dessiné une fois, plus à chaque image.
- Pendant qu'on trie, l'analyse passe après le doigt. Écran d'analyse ouvert : toute la puissance.
- Mêmes conseils et mêmes sujets qu'avant.

L'onglet Baz : retour de l'utilisateur, « c'est gris, c'est sec, on ne sait pas qu'il y a une IA ».
- Baz en grand sur un soleil qui bouge. Il dit ses trouvailles une par une, avec de vrais chiffres et un bouton. On le touche, il croque.
- On lui écrit : « libère 5 Go », « mes photos ratées », « chien 2023 », « mes vidéos les plus lourdes ». Il répond avec les photos et un bouton. S'il ne sait pas, il le dit.
- Il ne supprime rien depuis la discussion : chaque réponse mène à une planche où l'on choisit.
- Revient sur « écarté : un assistant qui discute ». Ce n'est pas un modèle de langage : dates, poids, genres de fichiers, demandes connues et mots reconnus dans les images. Tout est sur l'iPhone.

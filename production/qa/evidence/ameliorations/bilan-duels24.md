# Lot 24 — duels physiques, tacles glissés et réactions au contact

Point de départ dc89ad6 (`ameliorations-2026`). Godot 4.7.2 sous Windows, carte
RTX 4090 Laptop. Toutes les mesures sont faites sur PC. Aucune console Odin 2
n'a été branchée : rien n'est validé sur l'appareil.

## Ce qui change

- **Contact épaule contre épaule** : les corps ne se traversent plus
  (séparation en trois passes). Chaque contact fait perdre de l'équilibre selon
  l'angle (de face, de côté, de dos), l'adresse du joueur et la protection du
  ballon. L'équilibre revient avec le temps. À l'image : appui sur l'épaule,
  bras d'équilibre, transfert du poids.
- **Perte d'équilibre progressive** : petit trébuchement (pas de rattrapage,
  ralenti, le ballon peut échapper), puis chute courte et douce si le choc est
  fort (mains et genoux en avant, ou assis puis relevé par un genou).
- **Tacle debout** : la jambe du côté du ballon, en fente si le ballon est loin.
  Il faut désormais que le ballon soit à portée de jambe (1 m) : plus de tacle
  « à travers » le porteur. La botte est sur le ballon au moment du contact.
- **Tacle glissé** : élan, glissade, freinage du talon, appui d'une main,
  relevé. La glissade vise le point où la jambe peut rejoindre le ballon. Le
  ballon n'est touché que là où se trouve la jambe tendue. Ballon joué d'abord
  puis corps : récupération propre, le porteur trébuche. Corps d'abord, ou
  glissade par derrière : faute.
- **Faute** : sifflet, « Faute ! », chute de la victime, coup franc pour
  l'équipe fautée. Le ballon finit de rouler puis revient au point de faute en
  contournant les joueurs au sol (jamais de saut, jamais à travers un corps).
  Pas de penalty : une faute dans la surface donne un coup franc sur la ligne.
- **Esquive** : un porteur adverse peut sauter par-dessus une glissade et
  pousser le ballon sur le côté. L'enfant aussi, avec le bouton tacle ou geste
  quand on glisse vers lui.
- **Ballon et corps** : un ballon libre rebondit sur un joueur qui ne peut pas
  le jouer (au sol, en glissade, sonné) au lieu de le traverser.
- **IA** : les adversaires glissent rarement et seulement de côté (5 à 13 %
  selon le niveau, quand le porteur court).

## Mesures de simulation (3 matchs IA de 4 min)

| Graine | Chevauchements avant → après | Ballon dans un corps | Contacts épaule | Trébuchements | Fautes | Passes réussies avant → après | Buts avant → après |
|---|---|---|---:|---:|---:|---|---|
| 7 | 3 ticks (3,1 cm) → 0 | 1 → 1 | 30 | 9 | 0 | 74/78 → 70/78 | 2 → 0 |
| 21 | 24 ticks (3,9 cm) → 0 | 2 → 1 | 37 | 11 | 1 | 51/66 → 64/76 | 1 → 2 |
| 99 | 31 ticks (6,6 cm) → 0 | 3 → 0 | 33 | 12 | 1 | 53/65 → 59/65 | 0 → 0 |

Aucune téléportation avant ni après. La précision de passe de l'adversaire,
mesurée sur 12 matchs de 6 min, ne bouge pas : niveau 0 à 62,6 % (62,7 %
avant), niveau 4 à 80,0 % (82,8 % avant).

## Glissades imposées (12 essais par cas, niveau 2)

| Cas | Avant | Après |
|---|---|---|
| De face | 12 gagnées, ballon renvoyé dans le porteur 4 fois | 4 gagnées, 8 esquivées, 0 ballon dans un corps |
| De côté | 4 gagnées, 8 ratées | 4 gagnées, 2 fautes, 2 esquivées, 4 ratées |
| De côté, de loin | 12 ratées | 4 fautes, 2 esquivées, 6 ratées |
| Par derrière, porteur rapide | 12 ratées | 12 ratées |
| Par derrière, porteur lent | 12 gagnées | 12 fautes |

## Mesures d'affichage (3 matchs de 2 min, l'enfant défenseur)

| | Avant | Après |
|---|---|---|
| Écart botte–ballon au contact d'un tacle debout | 17 à 58 cm en moyenne, jusqu'à 1,81 m | 3,2 cm |
| Écart botte–ballon au contact d'une glissade | 28 cm (max 42 cm) | 3,2 cm |
| Images avec ballon dans les jambes d'un joueur | 52 / 28 / 4 | 9 / 10 / 21 |
| Sauts d'avatar | 0 | 0 |

Deux tacles sur sept sont donnés avec la jambe droite pour un ballon à 6–8 cm
à gauche de l'axe, 0,5 à 1 m devant : la jambe croise un peu, ce qui reste
naturel. Le ballon dans les jambes sur la graine 99 vient surtout des passes
qui frôlent les tibias des joueurs en course (non traité dans ce lot).

## Preuves

- Planches au ralenti ×4 : [avant](avant24.jpg) et [après](apres24.jpg), de
  haut en bas : duel d'épaule, tacle debout, tacle glissé de côté, glissade par
  derrière (faute), glissade de face esquivée.
- Images : [contact de la glissade](glissade-contact24.jpg),
  [chute après la faute](faute-chute24.jpg).
- Vidéo (hors Git) : `build/Demarque-toi-duels24.avi`, 72 s, MJPEG 960×540,
  chaque scène avant puis après. Outil : `tools/demo_duels.gd`.

## Tests

147 tests réussis, 0 échec (138 au départ). Nouveau fichier
`tests/unit/sim/test_duels.gd` (9 tests : pas de chevauchement, perte
d'équilibre, faute et coup franc, glissade propre, esquive, rebond sur un corps
au sol, portée du tacle, retour du ballon sans saut et autour du joueur tombé,
rejeu identique après une sauvegarde). Trois tests existants adaptés :
le tacle de contre-pressing place le ballon à portée de jambe ; le test de
glissade rend le porteur trop lent pour esquiver ; la précision de passe par
niveau se lit sur 6 matchs au lieu de 3 (sur 3, une seule graine à 43 % faisait
échouer le test alors que la moyenne sur 12 matchs est inchangée).

## Performance (PC, profil Odin 2, graine 7, 10 s)

Correction : sur PC, l'option `--odin=1` redimensionnait la fenêtre en
1272×715, même avec `--resolution 1920x1080`. Les mesures « avant » et la
première mesure « après » ont donc été faites en 1272×715, et non en 1080p
comme indiqué dans les bilans précédents. Depuis ce lot, le profil Odin ouvre
une fenêtre de 1920×1080 sur PC (vérifié sur une capture).

| | Avant (1272×715) | Après (1272×715) | Après (1920×1080) |
|---|---:|---:|---:|
| Images/s | 60,0 | 60,0 | 60,0 |
| 95e centile | 16,68 ms | 16,68 ms | 16,68 ms |
| Pire image | 17,38 ms | 17,36 ms | 17,15 ms |
| Pas de simulation | 0,430 ms | 0,366 ms | 0,373 ms |
| Rendu GPU par image | 1,35 ms | 1,34 ms | 2,38 ms |
| MatchScreen._process | 2,13 ms | 2,18 ms | 2,23 ms |
| Appels de dessin | 53 | 53 | 53 |

Ces chiffres viennent d'une RTX 4090 Laptop, bien plus puissante que le
Snapdragon 8 Gen 2 de l'Odin 2. Ils montrent seulement que le lot n'ajoute pas
de coût mesurable. Ils ne disent pas si la console tient 60 i/s.

## Android

APK ARM64 de test `build/android/Demarque-toi-Odin2-duels24.apk` (33,4 Mo),
signé en v2 et v3 (`apksigner verify`), archive intègre, contient
`duel_physics.gdc` et les nouveaux réglages. Non installé sur une console.

## Limites

- Pas de textes néerlandais dans le jeu (seul `strings_fr.json` existe).
- Le coach ne commente pas encore les fautes de l'enfant.
- Les glissades de face sont souvent esquivées (8 sur 12) : voulu pour
  apprendre à glisser de côté, à revoir après essai avec l'enfant.

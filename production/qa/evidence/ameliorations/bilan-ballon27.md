# Lot 27 — Physique du ballon — bilan

Branche `ameliorations-2026`. Mesures sur PC (Windows) uniquement : rien n'a
été vérifié sur une Odin 2 réelle.

## Défauts constatés (départ : commit 155bdfb)

Outil : `tools/measure_ball.gd`, 12 matchs IA de 240 s (graines 3, 7, 11,
21, 33, 42, 57, 64, 77, 88, 99, 123), niveau 2.

- **Pas de poteaux ni de barre** : un tir était but s'il passait entre les
  poteaux sous la barre, sinon il sortait. 4 tirs sur 97 ont traversé la
  ligne à moins de 20 cm du cadre : comptés comme but ou sortie, sans rebond.
- **Effet des frappes au hasard** : chaque tir recevait un effet tiré au
  hasard entre -0,25 et 0,25 rad/s. Aucune frappe enroulée volontaire.
- Ce qui était déjà correct et n'a pas changé :
  - le roulement (une passe à 10 m/s roule 22,9 m en 5,1 s) ;
  - les rebonds (un ballon levé à 12 m/s retombe à 13,2 m, rebondit 4 fois
    et s'arrête à 26,2 m) ;
  - la traînée dans l'air ;
  - les déviations sur les joueurs (contres, tacles glissés, lot 24).

## Ce qui change

- **Poteaux et barre transversale** (`BallPhysics._hit_frame`). Ce sont des
  barres rondes de 5 cm de rayon, aux deux buts, et le ballon fait 10,5 cm
  de rayon. Le choc est calculé au moment exact du contact dans le pas de
  simulation. La vitesse vers le cadre est renvoyée et amortie
  (`frame_restitution` 0,65, `frame_friction` 0,85).
  - Un tir sur le poteau revient en jeu.
  - Un tir qui frôle l'intérieur du poteau rentre.
  - Un tir sur la barre revient.
  - La prédiction de trajectoire, utilisée par les gardiens et les
    interceptions, voit aussi le cadre.
- **Événement `woodwork`** (poteau ou barre), avec le lieu et la hauteur du
  choc :
  - un son métallique fabriqué par calcul (`post.wav`, ajouté en dernier
    dans `tools/make_sounds.gd` : les autres sons restent identiques octet
    pour octet), suivi du « ooh » du public ;
  - un petit nuage de poussière au point de contact.
- **Frappes enroulées** (`BallActions.curl_for`). Depuis un côté (à plus de
  2,5 m de l'axe), vers le poteau opposé, un joueur adroit enroule une
  frappe sur deux en moyenne (chance 0,5 × adresse). Le ballon part à
  l'extérieur du but, l'effet le ramène vers la cible et la trajectoire
  s'écarte d'environ 1 m de la ligne droite. Le tir porte `curl` dans son
  événement.

## Mesures avant / après (12 matchs)

| Mesure | Avant | Après (cadre) | Après (cadre + enroulées) |
|---|---|---|---|
| Tirs | 97 | 100 | 107 |
| Frappes enroulées | 0 | 0 | 15 |
| Poteaux touchés | 0 (impossible) | 7 | 5 |
| Barre touchée | 0 | 0 | 0 |
| Tirs passés à moins de 20 cm du cadre | 4 | 0 | 0 |
| Buts | 11 | 7 | 10 |
| Arrêts | 51 | 61 | 62 |

Lecture honnête : aucun tir n'a touché la barre en match. Les tirs de l'IA
volent rarement aussi haut (levée maximale `shot_lift_max`). Les tests
prouvent que la barre fonctionne.

## Tests

- Nouveau `tests/unit/sim/test_ball_frame.gd` (8 tests) :
  - tir sur le poteau qui revient ;
  - tir qui frôle l'intérieur du poteau et rentre ;
  - barre (le ballon revient, et passe au-dessus si plus haut) ;
  - tir à ras de terre sans contact ;
  - prédiction qui voit le poteau ;
  - événement et rejeu identique ;
  - roulement et lob crédibles ;
  - frappe enroulée (arrive à 26 cm de la cible, trajectoire courbée de
    1,01 m).
- Suite complète : **177 réussis, 0 échec**.

## Performance (profil Odin 2, sur PC)

60 i/s, p95 16,67 ms, GPU 2,39 ms. Le pas de simulation passe de 0,365 à
0,453 ms : le contrôle du cadre ne se fait qu'à moins de 0,5 m d'une ligne
de but, mais les prédictions de trajectoire refont beaucoup de pas. Cela
reste très loin du budget de 33,3 ms.

## Preuves

- `poteau27.jpg` : tir sur le poteau en 3D (graine 1, 223 s), avec le nuage
  de poussière au contact.
- APK de test : `build/android/Demarque-toi-Odin2-ballon27.apk` (33,4 Mo,
  signature v2 et v3 vérifiée, archive intacte, contient `post.wav`, non
  installé sur une console).
- Pas de vidéo pour ce lot : un choc sur le poteau ne dure que quelques
  images et la vue de dessus ne le montre pas mieux que la capture.

## Reste ouvert

- Pas d'effet coupé ou lifté sur les rebonds ; le filet ne bouge que sur
  les buts (déjà en place).
- Le rendu lisse la position entre deux pas de simulation : au choc sur le
  poteau, la trajectoire affichée coupe le coin sur moins d'un pas (33 ms).

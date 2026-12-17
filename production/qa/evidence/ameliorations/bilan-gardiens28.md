# Lot 28 — Gardiens — bilan

Branche `ameliorations-2026`. Mesures sur PC (Windows) uniquement : rien n'a
été vérifié sur une Odin 2 réelle.

## Ce qui existait déjà (relevé avant le lot)

- Plongeons :
  - le gardien lit la trajectoire une fois puis s'engage, sans pouvoir
    changer de côté en vol ;
  - il a un temps de réflexe ;
  - il capte ou repousse sur le côté, et le second ballon reste disputé ;
  - sur un tir repoussé qui finit au fond, le but revient au tireur.
- Sortie dans les pieds face à un attaquant seul dans la surface.
- Relances à la main (passe roulée jusqu'à 12 m) et dégagement long.
- Placement de soutien des défenseurs quand le gardien a le ballon.

## Défauts constatés (départ : commit c166031)

Outil : `tools/measure_keepers.gd`, 12 matchs IA de 240 s (graines 3, 7,
11, 21, 33, 42, 57, 64, 77, 88, 99, 123), niveau 2.

- **Angle mal fermé** : la distance du gardien à sa ligne ne dépendait que
  de la distance du ballon (au plus 2 m).
  - Face à un porteur adverse à moins de 12 m, le gardien laissait en
    moyenne 28,2 % du but hors de sa portée de base (0,78 m).
  - De face à 8 m, il en laissait 31 %.
- **Pas de sortie aérienne** : le gardien ne venait jamais chercher un
  ballon haut dans sa surface. Il ne pouvait le prendre que s'il arrivait
  sur lui, à moins de 1,52 m de hauteur.

## Ce qui change

- **Fermer l'angle** (`AIPlayerController.keeper_depth`). Le gardien
  avance sur la ligne entre le centre du but et le ballon. Il va assez loin
  pour que sa portée couvre le but vu du ballon, sans dépasser 35 % de la
  distance au ballon ni 2,6 m.
  - Ballon à 3 m : 1,05 m de sa ligne.
  - Ballon à 6 m : 2,10 m.
  - Ballon à 9 m ou plus : 2,60 m.
  - De face à 8 m, il ne laisse plus que 22 % du but ouvert (31 % avant).
- **Sorties aériennes et lecture des centres**
  (`MatchManager._claim_cross`). Pour un ballon haut de l'adversaire
  (entre 0,9 m et 2,3 m), le gardien regarde la trajectoire prévue sur
  1,4 s. Si le ballon retombe à moins de 5 m de son but, dans sa surface,
  et qu'il peut y être à temps, il s'engage : événement `claim_go`.
  - Pendant la sortie, il attrape jusqu'à 2,3 m de haut et à 1 m autour
    de lui.
  - Il capte (`claim`, chance 0,84 + 0,08 × adresse), sinon il boxe le
    ballon loin du but (`punch`).
  - Un ballon qu'il ne peut pas atteindre à temps le laisse dans son but.

## Mesures avant / après (12 matchs)

| Mesure | Avant | Après |
|---|---|---|
| Part du but laissée ouverte (porteur à moins de 12 m) | 28,2 % | 25,2 % |
| Ballons hauts entrés dans la surface | 7 | 16 |
| ... captés par le gardien | 4 | 12 |
| ... gagnés par l'attaque | 0 | 0 |
| Tirs | 107 | 99 |
| Buts | 10 | 8 |
| Arrêts (dont captés) | 62 (31) | 61 (28) |
| Arrêts / (arrêts + buts) | 86 % | 88 % |
| Relances suivies de 4 s de possession | 49 / 66 (74 %) | 39 / 62 (63 %) |

Lecture honnête :

- L'angle est mieux fermé, et le gardien capte trois fois plus de ballons
  hauts.
- **Les relances gardées par l'équipe baissent nettement** (74 → 63 %).
  Le code des relances n'a pas changé. Explication probable : le gardien
  récupère maintenant des ballons au milieu des attaquants (centres
  captés). À reprendre ; inscrit dans les points ouverts.
- Les gardiens arrêtent beaucoup (88 %) : c'est un réglage de difficulté à
  revoir au lot 32 (progression), pas un défaut de comportement.
- Il n'y a pas de geste propre à la sortie aérienne : le gardien joue le
  geste d'arrêt existant.

## Tests

- Nouveau `tests/unit/sim/test_keeper_play.gd` (6 tests) :
  - distance à la ligne selon la distance du ballon, et moins de but
    ouvert à 8 m (22 % contre 31 %) ;
  - mesure du but ouvert juste aux deux bouts ;
  - centre capté ou boxé ;
  - ballon hors de portée : il reste dans son but ;
  - 17 centres captés sur 20 ;
  - rejeu identique.
- Suite complète : **183 réussis, 0 échec**.

## Performance (profil Odin 2, sur PC)

60 i/s, p95 16,68 ms, pas de simulation 0,418 ms, GPU 2,37 ms.

## Preuves

- `gardien-plongeon28.jpg` : plongeon et prise de balle, bien sorti de sa
  ligne (graine 7, 8,7 s).
- `gardien-angle28.jpg` : placement du gardien au moment d'un tir (graine
  7, 8,6 s).
- Aucune sortie aérienne n'a pu être capturée en 3D : aucune n'est arrivée
  dans les 300 premières secondes des graines 1 à 5. Les tests la prouvent
  dans la simulation.
- APK de test : `build/android/Demarque-toi-Odin2-gardiens28.apk` (signature
  v2 et v3 vérifiée, archive intacte, non installé sur une console).

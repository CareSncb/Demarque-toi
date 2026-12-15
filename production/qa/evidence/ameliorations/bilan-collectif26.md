# Lot 26 — IA collective (première partie) — bilan

Branche `ameliorations-2026`. Mesures sur PC (Windows) uniquement : rien n'a
été vérifié sur une Odin 2 réelle.

## Défauts constatés (mesure de départ, commit ace1888)

Outil : `tools/measure_team.gd`, 3 matchs de 240 s (graines 7, 21, 99),
niveau 2, d'abord IA contre IA, puis avec un enfant attaquant joué par un
robot qui suit exactement les conseils de placement du jeu.

- Quand son équipe a le ballon, l'attaquant de l'IA n'est dans le camp
  adverse que 54 à 68 % du temps : le soutien au porteur le fait redescendre.
- Les appels en profondeur visent toujours le même couloir (droit devant) :
  pas de course en diagonale.
- Une passe était jugée là où se trouve le receveur, pas là où elle sera
  jouée (dans sa course) : l'IA ratait des passes dans la course et en
  tentait d'autres dans des lignes coupées.
- Ce qui n'est pas un défaut : le porteur a presque toujours au moins une
  passe possible (2,7 en moyenne, 0 à 1 % du temps sans solution), et les
  regroupements de trois joueurs autour du ballon restent rares (4 à 9 %).

## Ce qui change

- **Ligne de l'attaquant** (`TacticalEngine.forward_line`,
  `support_search`) : quand son équipe a le ballon, l'attaquant tient une
  ligne au moins 3 m dans le camp adverse, 2 m devant le ballon, et pas plus
  près que 4 m de la ligne de but. Le conseil donné à l'enfant attaquant
  utilise la même règle (même fonction).
- **Appels droits ou croisés** (`run_point`) : le joueur choisi par l'équipe
  compare un appel droit dans son couloir et un appel en diagonale (4 m vers
  l'axe ou l'autre côté), garde le meilleur et tient ce couloir jusqu'à la
  fin de la course (`run_lane`, `run_lane_until`). Événement `depth_run`.
- **Passes jugées à leur vrai point d'arrivée** : `score_options` évalue la
  ligne de passe vers le point que `BallActions.delivery` visera réellement
  (course du receveur), et non sa position actuelle.
- Réglages dans `data/sim_tuning.json` : `cross_run_shift`, `fwd_min_depth`,
  `fwd_ahead`, `fwd_goal_gap`, `fwd_line_slack`.
- Vue de dessus de débogage : capture d'une suite d'images
  (`--frames=<n> --every=<s>`) pour fabriquer la vidéo.

## Mesures avant / après (graines 7 / 21 / 99)

IA contre IA :

| Mesure | Avant | Après |
|---|---|---|
| Attaquant dans le camp adverse (équipe au ballon) | 65 / 54 / 68 % | 75 / 75 / 64 % |
| Attaquant devant le porteur | 93 / 92 / 92 % | 93 / 90 / 87 % |
| Appels en profondeur droits / croisés | — | 24/14, 23/14, 17/21 |
| Passes réussies / tentées | 40/61, 59/76, 54/65 | 45/56, 55/65, 45/63 |
| Réussite des passes | 66 / 78 / 83 % | 80 / 85 / 71 % |
| Tirs | 10 / 8 / 9 | 9 / 11 / 6 |
| Regroupement de 3 autour du ballon | 6,5 / 4,6 / 3,7 % | 6,2 / 3,7 / 7,3 % |
| Porteur sans solution de passe | 0 / 0 / 0 % | 1 / 0 / 0 % |

Avec l'enfant attaquant (robot qui suit les conseils) :

| Mesure | Avant | Après |
|---|---|---|
| Enfant dans le camp adverse (équipe au ballon) | 66 / 81 / 50 % | 78 / 70 / 55 % |
| Ballons reçus par l'enfant | 8 / 6 / 6 | 9 / 5 / 8 |
| Enfant démarqué (ligne de passe ouverte) | 96 / 70 / 84 % | 76 / 77 / 85 % |

Lecture honnête :

- Gain net pour l'attaquant de l'IA sur deux matchs sur trois ; le
  troisième baisse un peu (68 → 64 %).
- Pour l'enfant, le résultat est mitigé (mieux sur deux matchs, moins bien
  sur un). Le robot de mesure ne tire pas et ne dribble pas : les ballons
  reçus s'arrêtent dans ses pieds, d'où moins de tirs de son équipe.
- La réussite des passes monte sur deux matchs (66 → 80 %, 78 → 85 %) et
  baisse sur le troisième (83 → 71 %).
- Pressing, couverture et marquage n'ont pas été modifiés dans ce lot : les
  écarts mesurés viennent du déroulement différent des matchs.

## Tests

- Nouveau `tests/unit/sim/test_team_play.gd` (6 tests) : ligne de
  l'attaquant selon la position du ballon, conseil de l'enfant attaquant
  dans le camp adverse, couloir d'appel choisi puis gardé, appels droits et
  croisés présents en match, passe jugée à son point d'arrivée, rejeu
  identique après une sauvegarde.
- Suite complète : **165 réussis, 0 échec**.

## Performance (profil Odin 2, sur PC)

`--screen=match --measure=10 --odin=1 --seed=7` : 60 i/s, p95 16,67 ms,
pas de simulation 0,367 ms (budget 33,3 ms), GPU 2,36 ms, 53 appels de
dessin. Identique au lot 25.

## Preuves

- `avant26.jpg`, `apres26.jpg` : même instant (62 s, graine 7) en 3D.
- `vue-dessus-avant26.png`, `vue-dessus-apres26.png` : vue de dessus avec
  les rôles de chaque joueur.
- Vidéo : `build/Demarque-toi-collectif26.avi` (45 s, vue de dessus, non
  versionnée).
- APK de test : `build/android/Demarque-toi-Odin2-collectif26.apk` (33,4 Mo,
  signature v2 et v3 vérifiée, archive intacte, non versionné, non installé
  sur une console).

## Reste à faire pour l'IA collective

Une-deux et triangles plus fréquents, pressing à deux et couverture plus
serrée, marquage plus proche, transitions plus rapides, variété selon les
équipes et la difficulté. Voir `docs/suivi-ameliorations.md`.

---

# Lot 26b — IA collective (deuxième partie) — bilan

## Ce qui change

- **Styles d'équipe** (`data/sim_tuning.json` → `team_styles`) : `equilibre`,
  `pressing`, `possession`, `bloc`. Chaque style règle la largeur en attaque
  (`width`), le goût des passes vers l'avant (`directness`), le goût des
  une-deux et du troisième homme (`combine`), la hauteur du pressing
  (`press_from`) et la distance de marquage (`mark`).
- **Selon la difficulté** (`data/difficulty.json`, champ `styles`) : chaque
  niveau propose des styles d'adversaire ; le style du match est choisi par
  la graine (même graine, même style, rejeu identique). Débutant : bloc ou
  équilibré ; expert : pressing ou possession. L'équipe de l'enfant joue
  toujours « équilibre ».
- **Défense en bloc** : une équipe `bloc` ne court pas sur un porteur encore
  dans son propre camp ; le joueur qui presse attend à `block_gap` (5 m)
  entre le ballon et son but.
- **Marquage stable** (`TeamBrain._assign_defence`) : un marqueur garde son
  adversaire, sauf si un coéquipier est nettement plus proche
  (`mark_keep_margin` 2 m). Mesure sur 120 s : 1 689 instants gardés, 6
  changements.
- Outils : `measure_team.gd` accepte `--seeds`, `--part=ai|child`,
  `--away_style` ; la vue de dessus accepte `--away_style`.

## Mesures

Moyenne de 12 matchs IA contre IA de 240 s (graines 3, 7, 11, 21, 33, 42,
57, 64, 77, 88, 99, 123), avant (commit db92ebc) et après :

| Mesure | Avant | Après |
|---|---|---|
| Attaquant dans le camp adverse | 72,8 % | 70,3 % |
| Porteur couvert par un 2e défenseur | 54,6 % | 57,1 % |
| Attaquants marqués de près (3 m, côté but) | 34,5 % | 33,6 % |
| Une-deux par match | 7,3 | 7,8 |
| Triangles par match | 3,0 | 1,8 |
| Réussite des passes | 76,4 % | 73,4 % |
| Buts par match | 0,33 | 0,92 |
| Regroupement de 3 autour du ballon | 4,6 % | 4,6 % |

Style imposé à l'adversaire, 4 matchs de 180 s chacun (graines 7, 21, 42, 99) :

| Style | Distance du presseur au porteur | Largeur des ailiers en attaque | Passes réussies |
|---|---|---|---|
| équilibre | 2,87 m | 5,42 m | 12,5 |
| pressing | 2,80 m | 5,47 m | 17,8 |
| possession | 2,52 m | 5,77 m | 14,5 |
| bloc | 3,17 m | 5,46 m | 14,5 |

Lecture honnête :

- Les styles se distinguent (le bloc presse de plus loin, la possession
  écarte le jeu, le pressing fait plus de passes), mais les écarts sont
  modestes.
- Sur la moyenne de 12 matchs, le jeu collectif ne change presque pas : le
  marquage plus stable ne rapproche pas les marqueurs (34,5 → 33,6 %).
- Les triangles baissent (3,0 → 1,8 par match). Les buts montent
  (0,33 → 0,92), surtout contre les adversaires plus offensifs.

## Tests

- 4 tests de plus dans `test_team_play.gd` : chaque niveau donne un style
  connu (et les 4 styles apparaissent), une équipe en bloc attend à sa
  ligne, la possession écarte les ailiers, un marqueur garde son adversaire.
- `test_match_statistics` : le test de fin de match jouait 85 s en
  supposant au moins 60 s de jeu effectif ; avec un adversaire en bloc, il
  y a plus d'arrêts de jeu (55 s). Il joue maintenant jusqu'à 62 s de jeu
  effectif (au plus 150 s).
- Suite complète : **169 réussis, 0 échec**.

## Performance (profil Odin 2, sur PC)

60 i/s, p95 16,68 ms, pas de simulation 0,365 ms, GPU 2,37 ms : inchangé.

## Preuves

- `style-bloc-26.png`, `style-possession-26.png` (vue de dessus, graine 7,
  48 s, style de l'adversaire imposé).
- APK de test : `build/android/Demarque-toi-Odin2-collectif26b.apk`
  (signature v2 et v3 vérifiée, archive intacte, non installé sur une
  console).

## Reste ouvert

Triangles plus fréquents, marquage plus serré, transitions plus rapides
(5 s en moyenne pour gagner 6 m après la récupération) : pas d'amélioration
mesurée dans ce lot.

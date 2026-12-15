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

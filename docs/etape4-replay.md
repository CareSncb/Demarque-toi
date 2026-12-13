# Étape 4 — Revoir et rejouer une situation

## Ce qui est fait

### Sauvegarder un instant du match (`src/sim/match_snapshot.gd`)
- `MatchSnapshot.capture(manager)` copie **tout** le match à un instant :
  - joueurs, ballon, cerveaux des deux équipes ;
  - possession, remise en jeu en cours, passe ou tir en l'air ;
  - horloge, score ;
  - état du tirage aléatoire ;
  - contrôle de l'enfant.

  Les variables sont trouvées automatiquement, donc un champ ajouté plus tard ne sera jamais oublié.
- `MatchSnapshot.restore(snap)` crée un **nouveau match** dans cet état exact. Comme la simulation est déterministe, ce match rejoue exactement les mêmes actions si l'enfant fait les mêmes gestes.

### Garder les dernières secondes (`src/analysis/replay_recorder.gd`)
- **Ce qui est gardé** : une copie complète du match toutes les 0,5 s, et les gestes de l'enfant à chaque pas de simulation, sur les 40 dernières secondes. La mémoire reste bornée.
- **Le clip de chaque erreur** commence un peu avant le début de l'erreur, au plus 7 s avant le moment où le coach l'a signalée. Il finit 2 s après l'erreur, ou après sa conséquence (le tir adverse…).
- **Chaque erreur reçoit son clip** une fois que plus rien ne peut changer. Le mode Replay et l'espace parent pourront ainsi revoir n'importe quelle erreur du match.

### Revoir, la solution, rejouer (`src/analysis/replay_session.gd`)
La situation se joue dans un match séparé. **Le vrai match n'est jamais modifié** : il attend, puis reprend exactement où il était.

| Bouton | Ce qui se passe |
|---|---|
| **Revoir** | Ce qui s'est vraiment passé, au ralenti (×0,45), avec les gestes enregistrés de l'enfant. La bonne place est entourée au sol et suit le jeu. Pour une erreur avec le ballon, c'est le copain libre qui est entouré. La phrase d'explication s'affiche en bas. |
| **La solution** | Le même moment, mais le joueur de l'enfant fait ce que le coach recommande : c'est l'IA de l'équipe qui le conduit. Les 9 autres joueurs réagissent vraiment à ce nouveau déplacement, ce n'est pas une animation préparée. |
| **Rejouer** | L'enfant rejoue le moment lui-même, à vitesse normale, avec le joystick et les boutons. Le coach le suit comme en match, mais sans carte. |
| **J'ai compris** | Retour au match. |

- **Après « Rejouer »**, la carte revient avec un résultat :
  - « Bravo ! Cette fois, tu as trouvé la bonne place. » si la même erreur ne revient pas et s'il a été bien placé au moins 60 % du temps ;
  - sinon « Presque ! Regarde la solution, puis réessaie. ».
- **Les tentatives sont comptées** (`replays`, `replays_fixed`) dans les statistiques du coach, et marquées sur l'erreur elle-même. Ce sont de vraies données pour les étapes 6 à 8.
- **Pendant un replay**, un bandeau dit ce qu'on regarde, et un bouton « Passer » ramène à la carte. Les boutons de jeu n'apparaissent que pour « Rejouer ».

## Tests

`52 passed, 0 failed` (46 avant + 6 nouveaux).

| Test | Ce qu'il prouve |
|---|---|
| `test_a_saved_instant_plays_exactly_the_same_match` | Un instant restauré redonne le même match, à l'identique, 15 s plus tard |
| `test_recorded_inputs_replay_what_the_child_did` | Avec un enfant qui bouge et tacle, « Revoir » reproduit exactement ce qui s'est passé |
| `test_old_moments_are_forgotten` | La mémoire reste bornée à 40 s |
| `test_playing_the_situation_again_tells_fixed_from_repeated` | Sur deux vraies erreurs : rester planté échoue, aller à la bonne place réussit |
| `test_the_solution_puts_the_child_where_the_coach_says` | Dans « La solution », le joueur est bien placé 93 % du temps, contre 17 % dans ce qui s'est passé |
| `test_the_card_moment_can_be_replayed_while_the_match_waits` | Les boutons lancent le replay, « Passer » revient à la carte, le résultat s'affiche, et le vrai match n'a pas bougé |

Les mesures de l'IA des étapes précédentes sont inchangées.

## Captures (`production/qa/evidence/step4/`)
| Fichier | Contenu |
|---|---|
| `card_with_replay.png` | La carte avec Revoir, La solution, Rejouer, J'ai compris |
| `watch.png` | « Revoir au ralenti » : le copain libre entouré, une flèche, l'explication en bas |
| `solution.png` | « La bonne solution » : la passe a été faite, le ballon est chez le copain |
| `play.png` | « À toi ! Rejoue la situation », avec le joystick et les boutons |
| `play_result.png` | Retour à la carte avec le résultat (« Presque ! … » pour un enfant resté planté) |

## Performance
- Garder les dernières secondes coûte environ 0,07 ms par pas de simulation. Le match reste à 60 images par seconde.
- Une copie complète du match coûte 0,95 ms toutes les 0,5 s. Recréer un match pour un replay prend 1,5 ms.

## Problèmes restants
- **Le replay ne s'ouvre que depuis la carte** (erreurs de niveau 3). Les autres erreurs ont aussi leur clip, mais on ne peut les revoir qu'avec le mode Replay (étape 5) et l'espace parent (étape 8).
- **Les clips sont en mémoire seulement** : ils disparaissent quand on quitte le match. Les garder sur le téléphone se fera avec la sauvegarde de l'étape 6.
- **« Rejouer » commence tout de suite** : pas encore de compte à rebours 3-2-1. À voir avec ton enfant.
- **Pas de voix** (étape 9).

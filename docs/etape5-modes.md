# Étape 5 — Modes de jeu, situations et niveaux

## Ce qui est fait

### Des situations tirées du vrai jeu (`data/situations.json`, `src/modes/situation_generator.gd`)
- **18 situations de départ**, rangées en familles :

  | Famille | Situations | Ce que l'enfant doit faire |
  |---|---|---|
  | A — notre défenseur ou gardien a le ballon | A1, A2 | Se montrer : ne pas rester caché ni collé |
  | C — un copain attaque | C1, C2, R1 | S'écarter, proposer une solution, faire un appel |
  | Avec le ballon | O1 | Passer à un copain libre sous la pression |
  | D — contre-attaque | D1, D2 | Foncer devant le ballon |
  | B — ballon perdu | B1, B2 | Revenir vite derrière le ballon |
  | E — défense | E1, E2 | Marquer son joueur du bon côté, ne pas regarder que le ballon |
  | Pressing | P1, P2 | Aller gêner le porteur, sans être deux dessus |
  | Ballon libre | L1 | Aller le chercher avant l'adversaire |
  | Gardien | K1, K2, K3 | Se placer entre le ballon et le but |

- **Comment une situation est construite** : rien n'est écrit coordonnée par coordonnée.
  1. Le ballon est mis dans une zone choisie au hasard, selon la graine.
  2. Les dix joueurs prennent **la place que l'IA de l'équipe leur donne** pour ce ballon.
  3. Le porteur, le presseur et la place de départ de l'enfant suivent la règle de la situation : caché derrière un adversaire, resté devant après la perte, du mauvais côté de son joueur…
  4. Ensuite le match continue tout seul et réagit à ce que fait l'enfant.
- **Toujours différent, mais rejouable** : chaque graine donne une autre situation, et la même graine redonne exactement la même. Ça fait des centaines de combinaisons (18 situations × graines × postes × 5 niveaux).
- **Chaque poste a ses situations** : le gardien a les siennes, et l'attaquant ne reçoit pas une situation de défenseur central.

### Des étoiles fondées sur ce qui s'est vraiment passé (`src/modes/situation_judge.gd`)
De 0 à 3 étoiles par situation, à partir de trois choses :
- **le temps bien placé** selon le coach, après son temps de réaction ;
- **l'objectif de la situation**, lu dans le journal du match : il a reçu le ballon, l'équipe l'a récupéré, aucun tir encaissé, il a pressé le porteur, il est passé derrière le dernier défenseur, la passe est arrivée… ;
- **les erreurs** : une erreur de niveau 2 coûte une étoile ; une erreur de niveau 3 ou un but encaissé limite à une étoile.

### Cinq niveaux qui s'adaptent (`data/difficulty.json`, `src/modes/difficulty.gd`)
- **Les 5 niveaux** : Débutant, Débutant confirmé, Intermédiaire, Avancé, Expert.
- **Ce qui change d'un niveau à l'autre** : l'adresse et la vitesse des adversaires, la pression dans les situations, la vitesse de tout le jeu, le temps laissé avant une correction et le temps pour décider dans les défis.

  | Réglage | Débutant | Expert |
  |---|---|---|
  | Vitesse du jeu | 75 % | 100 % |
  | Temps pour décider dans un défi | 9 s | 3,5 s |

- **Le niveau monte** quand la moyenne des 4 derniers exercices atteint 2,3 étoiles, et **descend** quand elle tombe à 1 étoile ou moins. Rejouer une situation ne compte pas une deuxième fois.
- **Le niveau vaut partout**, y compris en match amical : adversaires, vitesse du jeu et délai du coach suivent le niveau.

### Les modes (`src/modes/exercise_session.gd`, `src/ui/exercise_panel.gd`)
Sur l'accueil, un grand bouton **MATCH AMICAL** et quatre boutons de mode.

| Mode | Ce que fait l'enfant |
|---|---|
| **Apprendre** | 6 leçons dans l'ordre (le gardien a sa propre leçon) : Être libre, S'écarter, Revenir, Marquer, Presser, Contre-attaque. Chacune a 3 situations. Une leçon s'ouvre quand la précédente a au moins 1 étoile par situation en moyenne. Le meilleur résultat est gardé. |
| **S'entraîner** | Un thème au choix (Attaquer, Les appels, Défendre, Presser, Gardien) : 5 situations à son niveau. |
| **Défis** | 6 situations. Le jeu se fige et l'enfant touche le terrain là où il irait, ou le copain à qui il passerait, avant la fin de la barre de temps. Seule la qualité de la décision donne des étoiles : une bonne réponse prise après réflexion vaut 3 étoiles, une réponse rapide mais mauvaise n'en vaut pas. Trop tard : 0 étoile, et le jeu le dit. |
| **Mes erreurs** | Les erreurs importantes (niveau 2 et 3) des derniers matchs, gardées sur le téléphone avec leur clip (`src/core/moment_store.gd`, 12 au plus). On rouvre la carte « Regarde bien », avec Revoir, La solution et Rejouer. |
| **Match amical** | Le match complet de l'étape 4, au niveau de l'enfant. En quittant ou à la fin du match, ses erreurs importantes sont gardées pour « Mes erreurs ». |

**Le déroulé d'une situation** :
1. **l'objectif** en une phrase et le bouton « C'est parti ! » ;
2. **le jeu**, avec le coach dans les leçons et l'entraînement. Il se tait dans les défis, pour ne pas souffler la réponse ;
3. **les étoiles**, puis quatre boutons : **Revoir** (au ralenti), **La solution** (l'IA place son joueur), **Rejouer** (même départ) et **Suivant** ;
4. **à la fin de la série**, le total d'étoiles et le niveau : il monte, il descend ou il reste.

Après un défi, le cercle vert montre la meilleure place pendant que le joueur va là où l'enfant a touché.

### Améliorations du moteur faites en chemin
- **Contre-attaque** : un milieu ou l'attaquant cherche maintenant sa place **devant le ballon**. Avant, l'IA pouvait juger « bonne » une place sûre derrière le ballon. Le coach applique la même règle : rester derrière en contre-attaque est signalé (« no_counter »).
- **Trop loin** : une place à plus de 18 m du porteur n'est plus jugée bonne, même si elle est libre (« too_far »).
- **Défis** : la place touchée est jugée en posant un instant le joueur à cet endroit (`PositionAnalyzer.judge_point`). En attaque, l'écart avec la meilleure place est lu plus sévèrement qu'en match. Sur un ballon libre, c'est la distance au bon point qui compte.

## Tests
- **12 nouveaux tests**, 64 au total, tous réussis :
  - **démarrage des situations** : chacune démarre dans la bonne famille, ballon en jeu, sur 3 graines. Celles qui placent l'enfant mal exprès le placent vraiment mal (2 graines sur 3 au moins) ;
  - **graines** : même graine, même départ ; autre graine, autre départ ;
  - **niveaux** : les adversaires Expert sont nettement meilleurs que les Débutant, le jeu est plus lent pour les débutants, et le coach leur laisse plus de temps ;
  - **une série jouée en entier** :

    | Thème | Enfant qui ne bouge pas | Enfant qui fait ce que l'équipe demande |
    |---|---|---|
    | Attaque | 4 étoiles sur 15 | 12 sur 15 |
    | Défense | 2 étoiles sur 15 | 11 sur 15 |

  - **adaptation du niveau** : il monte, il descend, il reste, avec des bornes en bas et en haut. Il est gardé sur le téléphone sans effacer le prénom ;
  - **leçons** : elles s'ouvrent dans l'ordre et le meilleur résultat est gardé ;
  - **défis** : sur 3 situations, la bonne place vaut 3 étoiles même après une longue réflexion, une mauvaise place 0 ou 1, et trop tard 0. Pour une passe, le copain le mieux placé vaut plus que le pire ;
  - **écrans** : l'accueil ouvre chaque mode (6 leçons pour un milieu, 1 pour le gardien, 4 thèmes). Une leçon se joue avec ses panneaux (La solution, Rejouer, Suivant, fin) et sa progression est enregistrée. Un défi se fige, le temps passe, toucher répond et le temps écoulé donne 0. Une erreur gardée est relue à l'identique et peut être revue depuis l'accueil.
- **Situation A2 corrigée** : un enfant immobile à côté de son gardien pouvait avoir 3 étoiles. Un adversaire presse maintenant le gardien, comme en vrai. Sur 8 graines : 2 étoiles pour l'enfant immobile, 16 pour celui qui bouge.
- **L'IA reste cohérente** après le changement de contre-attaque. Moins d'un joueur par équipe près du ballon en moyenne (0,75 à 0,88), entre 0,9 et 3,7 % du temps avec 3 coéquipiers ou plus sur le ballon, environ 7 m entre coéquipiers, et des gardiens toujours devant leur but.
- **Performance sur le PC** : 60 images par seconde, 0,39 ms par pas de simulation.
- **Captures** dans `production/qa/evidence/step5/` :
  - accueil : `home_modes`, `home_lessons`, `home_moments` ;
  - leçon : `lesson_intro`, `lesson_play`, `lesson_result`, `lesson_done` ;
  - défi : `challenge_decide`, `challenge_outcome`, `challenge_result` ;
  - erreurs gardées : `match_card_kept`, `moment_card`.

## Problèmes restants
- **Championnat** : il arrivera avec les trophées à l'étape 7. Il n'a pas de bouton pour l'instant, pour ne pas montrer un bouton qui ne marche pas.
- **Étoiles parfois trop sévères ou trop généreuses.** Elles restent bruitées d'une graine à l'autre, surtout quand le coach a peu de temps pour juger (une situation finie très vite par un tir). C'est à régler en jouant avec l'enfant, dans `data/situations.json` (`stars`) et `data/difficulty.json` (`adapt`).
- **Ce que le coach ne voit pas** : quand l'enfant ne touche à rien, l'IA joue son joueur, et le coach ne juge pas ce temps-là. Les étoiles reposent alors seulement sur l'objectif.
- **Les erreurs gardées** gardent leurs phrases telles qu'elles étaient : si on change plus tard les phrases du coach, les anciennes erreurs ne changent pas. Un changement de la simulation pourrait aussi rendre d'anciens clips inexacts : le fichier porte un numéro de version, qu'il faudra changer à ce moment-là.
- **Pas encore essayé sur iPhone**, ni la voix (étape 9).

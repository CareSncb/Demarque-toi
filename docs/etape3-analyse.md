# Étape 3 — L'analyse du placement et les corrections

## Ce qui est fait

### L'analyse (`src/analysis/`, sans affichage)
- **SituationReader** nomme la situation de l'enfant à chaque instant, à partir du match réel :
  - A : notre défenseur ou notre gardien a le ballon ;
  - B : on vient de perdre le ballon ;
  - C : un copain attaque avec le ballon ;
  - D : contre-attaque, on vient de récupérer le ballon ;
  - E : un adversaire arrive avec le ballon ;
  - ballon libre, arrêt de jeu.

  Une passe en l'air appartient toujours à l'équipe qui l'a jouée.
- **PositionAnalyzer** juge la place de l'enfant, avec ou sans ballon.
  - La place recommandée est celle qu'un coéquipier IA prendrait pour la même mission. L'IA et l'analyse partagent le même calcul (`AIPlayerController.target_for`).
  - Elle bouge avec le jeu ; ce n'est jamais une coordonnée fixe.
  - En attaque, on compare des **valeurs** : ligne de passe, espace, distance, progression, copains trop près.
  - Les autres choix valables sont acceptés :
    - un appel en profondeur ;
    - marquer un autre adversaire libre ;
    - couvrir quand un copain presse déjà ;
    - être déjà en train de courir vers la bonne place.
- **DecisionAnalyzer** juge les choix avec le ballon contre les options que l'IA note au même moment (`score_options`). Il attend le résultat de l'action :
  - une passe risquée qui arrive est un **risque réussi**, sans reproche ;
  - la même passe interceptée, alors qu'un copain était libre, est une erreur.
- **EducationalFeedback** est le coach : il décide quand parler et comment.

### Les 18 erreurs reconnues
| Code | Niveau de base | Ce que l'enfant entend (court) |
|---|---|---|
| `too_close_carrier` | 1 | Éloigne-toi ! |
| `too_close_mate` | 1 | Écarte-toi ! |
| `hidden` | 1 | Démarque-toi ! |
| `too_far` | 1 | Rapproche-toi ! |
| `better_spot` | 1 | Va dans l'espace ! |
| `no_counter` | 2 | Fonce devant ! |
| `not_pressing` | 2 | Va le gêner ! |
| `double_press` | 2 | Couvre ton copain ! |
| `no_cover` | 2 | Derrière ton copain ! |
| `man_free` | 2 | Suis ton adversaire ! |
| `wrong_side` | 1 | Entre lui et le but ! |
| `left_zone` | 1 | Garde ta zone ! |
| `no_recovery` | 2 | Reviens défendre ! |
| `not_chasing` | 2 | Va chercher le ballon ! |
| `keeper_place` | 1 | Devant ton but ! |
| `pass_blocked` | 2 | Regarde avant de passer ! |
| `keep_too_long` | 2 | Passe plus tôt ! |
| `shot_too_far` | 1 | Trop loin pour tirer ! |

Chaque erreur a aussi une phrase complète d'explication et une félicitation (`data/strings_fr.json > coach`).

### Le rythme, pour ne pas couper le match toutes les cinq secondes
- **Le temps de réagir.** Après chaque changement de situation (ballon gagné, perdu, libre), l'enfant a 1 s. Ensuite, chaque erreur doit durer de 1,2 à 3 s avant qu'on la montre : il a le temps de se corriger seul.
- **Niveau 1, petite erreur de placement** :
  - un cercle vert au sol sur la bonne place, une flèche depuis son joueur et 2 ou 3 mots en bas de l'écran ;
  - le jeu continue ;
  - la phrase complète ne vient que si la même erreur revient 3 fois.
- **Niveau 2, mauvaise décision tactique** : un cercle orange et la phrase complète, au maximum une phrase toutes les 10 s.
- **Niveau 3, l'erreur a coûté à l'équipe** : son adversaire a tiré ou marqué, ou personne n'est revenu et l'autre équipe a tiré.
  - Il faut que la conséquence arrive dans les 6 secondes.
  - Au prochain arrêt de jeu, le match se met en pause et une carte « Regarde bien » s'affiche :
    - la situation vue de dessus au moment de l'erreur ;
    - sa place, la meilleure place (ou le copain libre) et une flèche ;
    - la phrase, et ce que l'erreur a causé ;
    - un bouton « J'ai compris ».
  - Au maximum une carte par minute.
- **Félicitations** quand il corrige sa place après le cercle (« Super, tu t'es démarqué ! »), et parfois après une belle passe.
- **Pas de jugement sur le pilote automatique.** Avant que l'enfant touche les contrôles, son joueur est conduit par l'IA. Ces choix ne sont pas les siens, donc ils ne sont ni jugés ni comptés.

### Données gardées pour la suite
- Chaque erreur est gardée avec une **photo du terrain** : position de tous les joueurs, du ballon et de la place recommandée. C'est ce qui sert à la carte, et ce qui servira au replay (étape 4) et à la carte des erreurs de l'espace parent (étape 8).
- Le coach compte aussi :
  - le temps jugé et le temps bien placé, au total et par situation ;
  - les bons déplacements, les bonnes décisions et les risques réussis ;
  - les erreurs par niveau.

  Ce sont de vraies mesures, pour les statistiques de l'étape 6.

### Correction dans le jeu
- **Le match ne reste plus bloqué** quand l'enfant doit faire une remise en jeu et ne bouge pas. Son joueur va maintenant seul au ballon, et l'enfant reprend la main une fois le ballon dans les pieds.

## Tests

`46 passed, 0 failed` (23 avant + 23 nouveaux).

| Test | Ce qu'il prouve |
|---|---|
| `test_situations_are_read_from_the_match` | Les situations A à E, ballon libre et arrêt de jeu sont reconnues |
| `test_hiding_behind_an_opponent_is_found_and_the_ideal_is_open` | Caché derrière un adversaire : erreur trouvée, et la place proposée a une ligne de passe ouverte |
| `test_a_different_spot_that_is_nearly_as_good_is_not_an_error` | Une place à plus de 3 m de l'idéale mais presque aussi bonne est acceptée |
| `test_standing_next_to_the_carrier_is_found` | Trop près du copain qui a le ballon |
| `test_counter_attack_asks_to_go_forward_quickly` | Rester derrière pendant une contre-attaque = erreur ; foncer devant = bien |
| `test_after_losing_the_ball_staying_up_front_…` | Rester devant après la perte = erreur ; revenir en courant = bien |
| `test_marking_on_the_wrong_side_…` | Mauvais côté, adversaire laissé seul, et bon marquage |
| `test_marking_another_free_opponent_is_accepted` | Un autre choix défendable n'est pas puni |
| `test_two_players_on_the_ball_is_found` | Deux joueurs sur le ballon : couvrir au lieu de presser |
| `test_keeper_out_of_position` | Gardien hors de sa ligne |
| `test_nothing_is_judged_when_the_ball_is_out_of_play` | Rien n'est jugé pendant les arrêts de jeu |
| `test_a_blocked_pass_is_an_error_only_when_it_is_intercepted` | Passe interceptée = erreur, la même passe réussie = risque |
| `test_a_safe_pass_to_the_free_teammate_is_a_good_decision` | Bonne décision reconnue |
| `test_losing_the_ball_with_a_free_teammate_is_keep_too_long` | Garder trop longtemps, mais seulement sous pression |
| `test_the_coach_waits_then_shows_the_place_then_praises_the_fix` | Le coach attend, montre la place, puis félicite |
| `test_no_judgement_while_the_child_has_not_taken_control` | Pilote automatique non jugé |
| `test_level_3_when_the_free_man_shoots_then_a_card_at_the_next_stoppage` | Niveau 3 seulement sur conséquence réelle, et carte au prochain arrêt |
| `test_an_error_without_consequence_stays_at_its_level` | Pas de niveau 3 sans lien avec l'erreur |
| `test_every_error_has_its_texts` | Chaque erreur a ses phrases |
| `test_a_child_who_helps_his_team_is_judged_better_than_one_who_stands_still` | Sur de vrais matchs de 2 min (voir ci-dessous) |
| `test_the_coach_never_talks_all_the_time` | Rythme des messages et des cartes respecté |
| `test_the_coach_draws_its_corrections_on_the_pitch` | Le cercle se dessine à la bonne place et le message s'affiche |
| `test_the_card_pauses_the_game_until_understood` | La carte met en pause, « J'ai compris » relance le match |

**Sur de vrais matchs de 2 minutes**, deux enfants simulés :

| Graine | Enfant planté | Enfant qui fait ce dont l'équipe a besoin |
|---|---|---|
| 5 | bien placé 52 %, 9 erreurs, 6 phrases, 1 carte | bien placé 83 %, 0 erreur |
| 17 | bien placé 37 %, 6 erreurs, 3 phrases, 1 carte | bien placé 89 %, 0 erreur |

L'analyse est donc d'accord avec le bon football, et même un enfant qui ne bouge pas reçoit au plus une phrase toutes les 20 s environ.

Le comportement des 10 joueurs est inchangé : les mesures de l'étape 1 sont identiques à la décimale près, car l'IA a seulement été réorganisée pour partager ses calculs.

## Captures (`production/qa/evidence/step3/`)
| Fichier | Contenu |
|---|---|
| `hint_seed5.png` | Cercle orange et flèche de Léa vers l'adversaire qu'elle laisse seul, « Suis ton adversaire ! » |
| `explain_seed3.png`, `explain_seed5.png`, `explain_seed21.png` | Phrases complètes en bas de l'écran, entre le joystick et les boutons |
| `card.png` | Carte « Regarde bien » : garder le ballon trop longtemps, copain libre montré, « Et l'autre équipe a pu tirer. » |

## Performance
- Une analyse de placement en soutien coûte 2,3 ms sur le PC (0,02 ms pour un marquage). Elle tourne 5 fois par seconde. Le match reste à 60 images par seconde.
- Sur iPhone, ce coût pourrait créer une petite saccade toutes les 0,2 s, à mesurer. Si besoin, on étalera la recherche de la meilleure place sur plusieurs images.

## Problèmes restants
- **Pas de voix** : les phrases sont écrites, et un enfant de 7 ans lit encore lentement. La voix est prévue à l'étape 9 et serait utile plus tôt.
- **« Rejouer la situation » n'est pas encore là** : c'est l'étape 4. La carte n'a donc qu'un bouton « J'ai compris », pour qu'aucun bouton ne soit factice.
- **Les seuils viennent de matchs simulés** et doivent être confirmés avec ton enfant : délais, nombre de messages, sévérité. Ils sont tous dans `data/analysis_tuning.json`.
- **Le coach ne parle que des erreurs de placement les plus nettes.** Il ne dit rien sur les dribbles réussis ou ratés : ce sera pour les statistiques.
- **Remises en jeu** : le joueur de l'enfant va seul au ballon. Choisir où se placer pendant une remise en jeu sera un exercice de l'étape 5.

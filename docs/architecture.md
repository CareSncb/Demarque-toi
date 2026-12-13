# Architecture — Demarque-toi

## Principe

Le match est une **simulation à pas fixe (30 pas par seconde), sans affichage**, écrite
en GDScript pur (`RefCounted`). L'affichage (match 3D en paysage, vue de dessus de contrôle)
lit l'état et ne décide de rien. Avantages :

- le moteur tactique et l'IA se testent sans écran (`tests/unit/sim/`) ;
- une graine donnée rejoue exactement le même match (replay, situations à rejouer) ;
- l'analyse pédagogique utilise les mêmes calculs que l'IA, donc une correction
  s'explique toujours par une mesure du terrain.

## Systèmes

| Système | Fichier | Rôle | Étape |
|---|---|---|---|
| SimConfig | `src/sim/sim_config.gd` | Règles du format (`data/rules_5v5.json`) et réglages (`data/sim_tuning.json`) | 1 ✔ |
| MatchState | `src/sim/match_state.gd` | État à un instant : joueurs, ballon, possession, score, horloge, journal d'événements | 1 ✔ |
| BallPhysics | `src/sim/ball_physics.gd` | Roulement, frottement, air, gravité, rebonds, effet ; prédiction de trajectoire | 1 ✔ |
| SimPlayer | `src/sim/sim_player.gd` | Corps d'un joueur : accélération limitée, virages, temps de réaction | 1 ✔ |
| TacticalEngine | `src/sim/tactical_engine.gd` | Lecture du terrain : qui arrive où en premier, lignes de passe, valeur d'un appui, qualité d'un tir | 1 ✔ |
| TeamBrain | `src/sim/team_brain.gd` | Rôles collectifs : 1 porteur / appuis / 1 appel ; 1 presseur / 1 couverture / marquage ; 1 seul sur un ballon libre | 1 ✔ |
| AIPlayerController | `src/sim/ai_player_controller.gd` | Transforme un rôle en déplacement ; choix du porteur (passe, conduite, tir, protection) | 1 ✔ |
| BallActions | `src/sim/ball_actions.gd` | Passe, tir, touche de conduite, tacle : mêmes règles pour l'IA et l'enfant | 1 ✔ |
| PlayerController | `src/sim/player_controller.gd` | Intentions de l'enfant, quel que soit l'appareil ; pilote auto quand il ne touche à rien | 1 ✔ (clavier) / 2 ✔ (tactile) |
| MatchManager | `src/sim/match_manager.gd` | Boucle du match, contacts, sorties, remises en jeu, buts, mi-temps | 1 ✔ |
| SnapshotBuffer | `src/view/snapshot_buffer.gd` | Garde les derniers pas de la simulation ; l'écran montre le passé de 0,15 s, interpolé | 2 ✔ |
| ActionAnimator | `src/view/action_animator.gd` | Choisit le geste (passe, tir, contrôle, tacle, arrêt, plongeon…) et le cale pour que le pied touche le ballon au moment exact de la simulation | 2 ✔ |
| MatchAvatar + MangaRig | `src/view/match_avatar.gd`, `src/characters/` | Personnages 3D (corps Quaternius CC0, shaders toon), mélange arrêt/trot/sprint selon la vitesse | 2 ✔ |
| MatchCamera | `src/view/match_camera.gd` | Caméra de côté qui suit le ballon et l'enfant ; convertit le joystick en direction sur le terrain | 2 ✔ |
| TouchControls | `src/view/touch_controls.gd` | Joystick flottant, boutons PASSE / TIR / TACLE, toucher un copain pour lui passer | 2 ✔ |
| MatchScreen | `src/view/match_screen.gd` | Écran du match : terrain, joueurs, anneau, score, pause | 2 ✔ |
| HomeScreen + PositionPicker | `src/ui/` | Accueil portrait : prénom, choix du poste sur un mini-terrain | 2 ✔ |
| SaveSystem (profil) | `src/core/save_system.gd` | Sauvegarde locale versionnée, écrite dans un fichier temporaire puis renommée | 2 ✔ (profil) / 8 ✔ (historique, trophées, championnat, code parent) |
| SituationReader | `src/analysis/situation_reader.gd` | Nomme la situation vécue par l'enfant (A construction, B ballon perdu, C copain qui attaque, D contre-attaque, E défense, ballon libre) | 3 ✔ |
| PositionAnalyzer | `src/analysis/position_analyzer.gd` | Place idéale = la cible qu'un coéquipier IA prendrait pour la même mission (`AIPlayerController.target_for`) ; jugement par la valeur tactique, autres choix valables acceptés | 3 ✔ |
| DecisionAnalyzer | `src/analysis/decision_analyzer.gd` | Compare le choix avec ballon aux options notées par l'IA (`score_options`) ; un risque qui passe n'est pas une erreur | 3 ✔ |
| EducationalFeedback | `src/analysis/educational_feedback.gd` | Le coach : délai de réaction, 3 niveaux, rythme, félicitations, journal des erreurs avec positions | 3 ✔ (voix : 9) |
| CoachMarker, CoachBubble, CoachCard, SituationDiagram | `src/view/`, `src/ui/` | Cercle et flèche au sol, message en bas, carte « Regarde bien » vue de dessus au prochain arrêt de jeu | 3 ✔ |
| MatchSnapshot | `src/sim/match_snapshot.gd` | Copie complète d'un instant du match et nouveau match restauré à l'identique | 4 ✔ |
| ReplayRecorder | `src/analysis/replay_recorder.gd` | 40 dernières secondes (copie toutes les 0,5 s + gestes de l'enfant à chaque pas), clip de chaque erreur | 4 ✔ |
| ReplaySession | `src/analysis/replay_session.gd` | Revoir (ralenti), la solution (le coach conduit le joueur), rejouer (l'enfant rejoue, avec résultat) | 4 ✔ |
| SituationGenerator, SituationJudge | `src/modes/` | 18 situations (A–E, pressing, ballon libre, gardien) construites à partir des places de l'IA, puis jouées librement ; 0 à 3 étoiles d'après le placement, l'objectif et les erreurs | 5 ✔ |
| Difficulty, ProgressionManager | `src/modes/` | 5 niveaux (adversaires, vitesse du jeu, délai du coach, temps des défis) adaptés aux derniers résultats ; leçons ouvertes dans l'ordre | 5 ✔ |
| ExerciseSession, ExercisePanel, MomentStore | `src/modes/`, `src/ui/`, `src/core/` | Modes Apprendre, S'entraîner, Défis, Mes erreurs (erreurs gardées sur le téléphone) ; panneaux objectif, étoiles, fin | 5 ✔ (Championnat : 7 ✔) |
| MatchStatistics, MatchHistory | `src/stats/` | Statistiques et score tactique tirés du journal d'événements (seulement quand l'enfant joue), historique des 100 derniers matchs ; écrans fin de match et « Mes progrès » | 6 ✔ |
| TrophyManager, Championship | `src/modes/`, `src/ui/` | Trophées, médailles, badges, titres tirés des vrais résultats ; vitrine ; 3 coupes de 6 équipes dont les autres matchs sont simulés IA contre IA, classement, titres | 7 ✔ |
| ParentGate, ParentReport, ParentScreen | `src/parent/`, `src/ui/` | PIN modifiable (empreinte salée, blocage après 5 essais), bilan automatique, points forts/faibles, situations, réactions, semaines, carte de chaleur et des erreurs, chaque erreur avec la position de tous et son replay 3D | 8 ✔ |
| AudioManager (autoload `Audio`) | `src/audio/`, `assets/audio/`, `tools/make_sounds.gd` | Sons fabriqués par calcul (ballon, sifflet, ambiance, acclamations, pas, coach, récompenses, musique), joués quand l'événement est vu ; voix du coach par la synthèse vocale du téléphone ; réglages Oui/Non | 9 ✔ |
| Export iOS + CI | `export_presets.cfg`, `.github/workflows/ios.yml` | Tests sur Linux puis IPA non signé publié en « ipa-latest » à chaque push sur `main` | 9 ✔ |

## Le calcul central : qui arrive le premier

```
temps(p, x) = réaction + |x − (p.pos + p.vitesse × réaction)| / vitesse_max
contrôle(x, équipe) = sigmoïde((temps_adversaires − temps_équipe) / douceur)
sécurité_passe = Π sur les adversaires (1 − 0,95 × sigmoïde((t_ballon − t_adversaire) / douceur))
```

La valeur d'un appui combine, avec des poids réglables :

- la ligne de passe ouverte (ne pas être caché derrière un adversaire) ;
- l'espace libre ;
- la bonne distance du porteur ;
- l'avancée vers le but et le danger créé ;
- les pénalités : être trop près d'un coéquipier (même zone), coller la ligne de touche, trop s'éloigner de son poste.

Chaque partie est gardée : l'analyse s'en sert pour dire **pourquoi** une place est meilleure (caché derrière un adversaire, même zone qu'un copain, trop près, trop loin…).

## L'analyse de l'enfant (étape 3)

- **Même cerveau que l'IA.** `TeamBrain` donne à l'enfant la mission dont l'équipe a besoin (presser, couvrir, marquer, se démarquer, faire un appel, garder sa zone, aller au ballon). La place recommandée est celle qu'un coéquipier IA prendrait : elle bouge avec le ballon, les copains et les adversaires. Aucune coordonnée fixe.
- **Juger la valeur, pas la distance.** En attaque on compare la valeur de sa place (ligne de passe, espace, distance, progression, copains trop près) à celle de la meilleure place. Une autre place presque aussi bonne n'est pas une erreur. Seule exception : être caché derrière un adversaire alors qu'une place visible existe.
- **Les autres choix valables sont acceptés** : un appel en profondeur au lieu d'un soutien, marquer un autre adversaire dangereux que personne ne marque, couvrir quand un copain presse déjà, courir vers la bonne place.
- **Le temps de réagir.** Après chaque changement de situation (ballon gagné, perdu, libre), l'enfant a `reaction_allowance` secondes, puis chaque erreur a son propre délai (`grace`). Ce temps n'est compté ni en bien ni en mal.
- **Erreur ou risque.** Une passe dans une ligne fermée n'est une erreur que si une passe sûre et meilleure existait ET qu'elle est interceptée. Si elle passe, c'est un risque réussi (compté, sans reproche).
- **Niveau 3 = conséquence réelle.** Une erreur passe au niveau 3 seulement si ce qu'elle permettait arrive dans les `consequence_window` secondes : son adversaire tire ou marque, l'équipe adverse tire après un repli manqué, etc.

Tous les seuils sont dans `data/analysis_tuning.json` et les phrases dans `data/strings_fr.json > coach`.

## Coordonnées

x va de but à but (l'équipe 0 attaque vers +x). y va d'une ligne de touche à l'autre. L'unité est le mètre. Le terrain par défaut fait 35 × 25 m, avec des buts de 3 × 2 m. Tout cela se règle dans `data/rules_5v5.json`.

## Orientation

Les menus sont en portrait et le match en paysage (décision du 12/12/2026). `ScreenOrientation` change l'orientation et la taille de référence (390 × 844 ou 844 × 390) en passant d'un écran à l'autre.

## Ce que voit l'enfant et ce que calcule la simulation

L'écran affiche la simulation avec 0,15 s de retard. Ce petit décalage permet de connaître chaque geste avant qu'il apparaisse : le joueur arme sa jambe avant le moment où la simulation frappe le ballon, et le pied touche le ballon à l'instant exact du tir. Un geste n'est jamais accéléré au-delà d'un réglage (`min_action_speedup`). Pendant un geste, le corps reste tourné dans la direction de la passe ou du tir.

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
| SaveSystem (profil) | `src/core/save_system.gd` | Sauvegarde locale versionnée, écrite dans un fichier temporaire puis renommée | 2 ✔ (profil) / 8 (complet) |
| PositionAnalyzer | `src/analysis/` | Zone et position idéales de l'enfant, calculées par `TacticalEngine.best_support_point` et les rôles de `TeamBrain` | 3 |
| DecisionAnalyzer | `src/analysis/` | Compare le choix de l'enfant aux options notées ; distingue erreur et risque défendable | 3 |
| EducationalFeedback | `src/analysis/` | 3 niveaux, rythme adapté (ballon arrêté), cercle au sol, flèche, phrase, voix | 3 |
| ReplayBuffer | `src/analysis/` | Instantanés 10 fois par seconde ; revoir et rejouer une situation | 4 |
| Situations + ProgressionManager | `src/modes/` | Situations A–E générées, 5 niveaux adaptatifs, modes de jeu | 5 |
| MatchStatistics | `src/stats/` | Statistiques et score tactique tirés du journal d'événements | 6 |
| TrophyManager | `src/progress/` | Trophées, médailles, badges, titres, championnat | 7 |
| ParentDashboard + SaveSystem | `src/parent/` | PIN modifiable, cartes, erreurs à revoir, bilan, sauvegarde locale versionnée | 8 |
| Audio | `src/audio/` | Ambiance, ballon, sifflet, voix des corrections | 9 |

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

Chaque partie est gardée : l'étape 3 s'en servira pour dire **pourquoi** une place est meilleure.

## Coordonnées

x va de but à but (l'équipe 0 attaque vers +x). y va d'une ligne de touche à l'autre. L'unité est le mètre. Le terrain par défaut fait 35 × 25 m, avec des buts de 3 × 2 m. Tout cela se règle dans `data/rules_5v5.json`.

## Orientation

Les menus sont en portrait et le match en paysage (décision du 12/12/2026). `ScreenOrientation` change l'orientation et la taille de référence (390 × 844 ou 844 × 390) en passant d'un écran à l'autre.

## Ce que voit l'enfant et ce que calcule la simulation

L'écran affiche la simulation avec 0,15 s de retard. Ce petit décalage permet de connaître chaque geste avant qu'il apparaisse : le joueur arme sa jambe avant le moment où la simulation frappe le ballon, et le pied touche le ballon à l'instant exact du tir. Un geste n'est jamais accéléré au-delà d'un réglage (`min_action_speedup`). Pendant un geste, le corps reste tourné dans la direction de la passe ou du tir.

# Suivi des améliorations (branche `ameliorations-2026`)

Fichier de reprise : une autre IA ou un autre développeur doit pouvoir continuer
à partir d'ici sans relire l'historique de la conversation.

## Règles du chantier

- Travail sur `ameliorations-2026` uniquement. Pas de push forcé, pas de
  suppression de branche, pas de fusion dans `main` sans accord.
- Aucun binaire lourd dans Git : APK, vidéos et images de travail restent dans
  `build/` (ignoré). Seules les planches de preuve vont dans
  `production/qa/evidence/ameliorations/`.
- La simulation (`src/sim/`) reste déterministe (un seul générateur
  `MatchState.rng`) et ne dépend d'aucun affichage. L'affichage ne modifie
  jamais un résultat de match. Tous les nombres de jeu sont dans `data/`.
- Mesures de performance faites sur PC (RTX 4090 Laptop) avec le profil Odin 2 :
  `--path . --disable-vsync -- --screen=match --measure=10 --odin=1 --seed=7`.
  Ce profil reproduit l'écran de l'Odin 2 (paysage, 1920×1080, rendu Mobile),
  pas sa puissance. Jusqu'au lot 23 la fenêtre faisait en réalité 1272×715 ;
  corrigé au lot 24. Rien n'a été mesuré sur une console Odin 2 réelle.

## Méthode par lot

1. Analyse et mesure de départ (outil dans `tools/`, graines 7, 21 et 99).
2. Correction, tests automatiques (`tests/unit/`), suite complète.
3. Planches avant/après au ralenti, vidéo dans `build/`.
4. Mesure de performance profil Odin sur PC.
5. APK ARM64 de test signé, vérifié avec `apksigner verify`.
6. Bilan `production/qa/evidence/ameliorations/bilan-<sujet>.md`, ce fichier
   mis à jour, commit Conventional Commits, push sur `ameliorations-2026`.

Pour une capture « avant » : `git worktree add --detach <dossier> <commit>`,
copier `.godot/` puis l'outil de démonstration, importer, lancer.

## État des lots

| Lot | Sujet | État | Bilan |
|---|---|---|---|
| 1–23 | Voir les bilans existants | Fait | `bilan*.md` |
| 24 | Duels physiques, tacles glissés, réactions au contact | Fait | `bilan-duels24.md` |
| 25 | Dribbles, gestes techniques, réactions des défenseurs | Fait | `bilan-dribbles25.md` |
| 26 | IA collective — partie 1 (attaquant, appels, passes dans la course) | Fait | `bilan-collectif26.md` |
| 26b | IA collective — partie 2 (styles d'équipe selon la difficulté, bloc, marquage stable) | Fait (gains limités) | `bilan-collectif26.md` |
| 27 | Physique du ballon (poteaux, barre, frappes enroulées) | Fait | `bilan-ballon27.md` |
| 28 | Gardiens (fermer l'angle, sorties aériennes, boxer) | Fait (relances en baisse) | `bilan-gardiens28.md` |
| 29 | Graphismes — partie 1 (public animé, entraîneurs) | Fait | `bilan-graphismes29.md` |
| 29b | Graphismes — partie 2 (tissus, crampons, éclairage, pelouse, gestes des entraîneurs) | À faire | — |
| 30 | Caméra (ralentis but/poteau, ouverture, présentation des équipes) | Fait | `bilan-camera30.md` |
| 31 | Audio (cris des coéquipiers, ambiance dynamique, rebonds, applaudissements) | Fait | `bilan-audio31.md` |
| 32 | Progression (défi du jour, Mon joueur, récompenses cosmétiques) | Fait | `bilan-progression32.md` |
| 33 | Finitions (fuite mémoire, buts contre son camp de l'aide, limiteur audio, manette, chargements, endurance) | Fait | `bilan-finitions33.md` |

## Lot 24 — repères techniques

- `src/sim/duel_physics.gd` (`DuelPhysics`) : équilibre, trébuchement, chute,
  fautes et coup franc, contacts des jambes en glissade, esquive (saut par-dessus
  la glissade), rebond du ballon sur un corps qui ne peut pas le jouer.
  Réglages : section `duels` de `data/sim_tuning.json`.
- `MatchManager` : séparation des corps en 3 passes, coup franc
  (`_whistle_foul`, ballon ramené en roulant au point de faute), tacle debout
  seulement si le ballon est à portée de jambe (`tackle_ball_reach`).
- Affichage : `FootballPose.slide/fall/stumble/hurdle/shoulder_duel`,
  `MatchAvatar.tackle_contact` (botte sur le ballon au contact),
  réactions en surcouche (`plan.overlay`).
- Outils : `tools/measure_duels.gd` (`--part=sim` ou `--part=view`),
  `tools/demo_duels.gd` (ralenti, rendu fenêtré, pas en `--headless`).
- Tests : `tests/unit/sim/test_duels.gd`.

## Lot 25 — repères techniques

- `src/sim/dribble_moves.gd` (`DribbleMoves`, créé par `attach_duels`) :
  pied de chaque touche (`next_foot`, champ `touch_foot`), force de la touche
  selon l'espace et la vitesse (`touch_push`), direction qui fait passer le
  ballon d'un pied à l'autre (`touch_direction`), gestes de l'IA en un contre
  un (`consider`, `choose`, `start`, `step`, `_release`), lecture ou non par
  le défenseur (`reads`, `fool`), petit pont (`_nutmeg`, `legs_open_until`
  pour que `DuelPhysics.deflect` laisse passer le ballon). Champs `move_*`
  dans `SimPlayer`. Réglages : section `dribble_moves`.
- `MatchManager` : `moves.consider/step` après `_think` ; un joueur de l'IA en
  plein geste ne repense pas ; `_guide_ball` donne le pied des touches de
  l'enfant (foulée), seulement ballon devant (`touch_front`).
- `AIPlayerController._press` : recul face à un porteur lancé, fermeture de
  l'axe, pas de tacle pendant la préparation d'un geste. `score_options` :
  après `hold_patience` s de protection, options de demi-tour.
- `ReplaySession` : joue au moins jusqu'au moment de l'erreur ; réussite
  « ballon reçu » (`replay_min_with_ball`) si peu de temps jugé.
- Affichage : `FootballPose.touch` (surcouche de course, aussi sur réception,
  protection et feinte : `MatchAvatar.TOUCH_OVER`), poses `nutmeg`,
  `body_feint`, `hook_in` / `hook_out` dans `FootballPose.duel`, clips dans
  `duel_variants` de `data/view_tuning.json`.
- Outils : `tools/measure_dribbles.gd` (`--part=sim` ou `--part=view`,
  `--verbose=1`), `tools/demo_dribbles.gd` (fenêtré, `--only=<scène>`).
- Tests : `tests/unit/sim/test_dribbles.gd`,
  `test_screens.test_dribble_touch_boot_meets_the_ball`,
  `test_replay.test_a_replay_starting_on_a_restart_is_played_out`.

## Lot 26 — repères techniques

- Ligne de l'attaquant : `TacticalEngine.forward_line(ball_from, team)` ;
  `support_search` renvoie pour le FWD `home` sur cette ligne et un
  `min_ahead` qui l'empêche de redescendre. Le conseil de l'enfant passe par
  la même fonction (via `AIPlayerController.target_for`).
- Appels : `run_point` compare `depth` et `cross` ; `TeamBrain` enregistre le
  couloir choisi (`SimPlayer.run_lane`, `run_lane_until`) et l'événement
  `depth_run` ; ensuite `run_point` renvoie `kind = "held"`.
- `score_options` évalue la passe vers `actions.delivery(p, mate).aim`.
- Mesure : `tools/measure_team.gd` (`--level`, `--seconds`), métriques de
  l'enfant comptées à part (`child_fwd_*`). Le robot enfant ne tire pas.
- Vidéo de la vue de dessus : `sim_debug_view.tscn -- --capture=<f.png>
  --frames=<n> --every=<s>` puis assemblage MJPEG.

- Styles : `team_styles` dans `sim_tuning.json`, `styles` par niveau dans
  `difficulty.json` (→ `tuning.away_styles`), `MatchManager.team_style`
  (graine modulo la liste), `SimPlayer.style` copié par les sauvegardes.
  Forcer un style : `tuning.team_style_home` / `team_style_away`.
- Mesures longues : `measure_team.gd -- --part=ai --seeds=3,7,...` ; les
  résultats d'une seule graine varient beaucoup, comparer sur 12 matchs.

## Lot 27 — repères techniques

- Cadre : `BallPhysics._hit_frame` (appelé dans `step` près des lignes de
  but), `_first_contact` (cercle contre point mobile). Compteurs
  `frame_hits` / `last_frame` sur le ballon ; `MatchManager` logue
  `woodwork`. Réglages `ball_radius`, `frame_radius`, `frame_restitution`,
  `frame_friction`.
- Enroulées : `BallActions.curl_for(origin, aim, speed, skill, roll)` ;
  réglages `curl_min_width`, `curl_chance`, `curl_amount`.
- Son `post` : `tools/make_sounds.gd` (toujours ajouter les nouveaux sons en
  dernier pour ne pas changer les tirages des autres).
- Mesure : `tools/measure_ball.gd -- --seeds=...`.

## Lot 28 — repères techniques

- Placement : `AIPlayerController.keeper_depth(distance)` ; réglages
  `keeper_min_depth`, `keeper_max_depth`, `keeper_depth_share`.
- Sorties aériennes : `MatchManager._claim_cross` (après `_guard_goal`,
  gardiens de l'IA seulement), champs `SimPlayer.claim_until` /
  `claim_point` ; événements `claim_go`, `claim`, `punch`. Réglages
  `claim_horizon`, `claim_range`, `claim_min_height`, `claim_reach`,
  `claim_catch`, `punch_speed`, `punch_lift`.
- Mesure : `tools/measure_keepers.gd` (`open_fraction` est aussi utilisée
  par les tests).

## Lot 29 — repères techniques

- Public : `academy.gd` met les spectateurs (`_parent`) en surface 1 du
  maillage `Academy` avec `crowd.gdshader` (UV.x = phase, UV.y = 1) ;
  `FieldEffects` règle `excitement` (buts : `_cheer_at`, occasions :
  `_ooh_at`).
- Entraîneurs : `academy.coach(teinte, peau)` (sphères basse définition !),
  placés par `PitchBuilder.build` (`CoachLeft`, `CoachRight`, méta `home`),
  bougés par `FieldEffects._move_coaches`.
- Les captures `--capture=*.jpg` sont en réalité du PNG ; pour recadrer,
  charger avec `load_png_from_buffer`.

## Lot 30 — repères techniques

- Ralenti automatique : `MatchScreen._goal_replay` (posé sur l'événement
  `goal` ou `woodwork`), lancé par `_start_goal_replay` via
  `start_replay("goal", ...)`. `ReplaySession` accepte le mode "goal"
  (rejoue les commandes comme "watch", sans guide). Caméra :
  `MatchCamera.replay_view`, coupe franche avec `cut()`. La fin d'un
  ralenti "goal" revient au match sans carte.
- Ouverture : `MatchCamera.start_intro` / `_blend_intro`, au premier
  `lineup` si l'horloge est < 0,5 s.
- **Police des grands textes à contour** : utiliser une copie MSDF de
  Barlow Condensed (voir `_banner`). Une police normale en grand avec contour
  coûte des dizaines de Mo de mémoire vidéo ; Andika en MSDF abîme les
  « e ».

## Lot 31 — repères techniques

- Cris : `TeammateCalls.react(event, state, child_id)` → sons
  `{t, type: "call", call, pitch}` insérés dans `_sound_queue` par
  `MatchScreen._queue_sound` (file triée par temps). `AudioManager.shout`
  joue `assets/audio/calls/<id>.ogg`, jamais si `is_speaking()`.
  **Ne pas appeler une méthode `call`** : c'est une méthode de `Object`.
- Textes et réglages : `data/audio.json` (`calls`, `call_*`,
  `ambience_swing_db`, `bounce_db`).
- Refaire les cris : `python tools/make_calls.py <piper.exe> <fr.onnx>
  <ffmpeg.exe> <lib>` (Piper dans `build/voice14/`, ffmpeg avec libvorbis :
  `C:/Program Files/DownloadHelper CoApp/ffmpeg.exe`).
- Preuve sonore : `--record_audio=<wav absolu>` avec `--capture`.
- Le mode `--write-movie` de Godot s'arrête quand l'écran passe en paysage :
  ne pas l'utiliser pour le match.

## Lot 32 — repères techniques

- Défi du jour : `DailyChallenge` (date locale → graine, série dans le
  profil `daily`), `MatchScreen.is_daily()` pour l'option `daily:<date>`,
  longueur `daily_length` dans `data/situations.json`.
- Apparence : `PlayerLook.merged(base, profile, trophées, jours)` est la
  seule porte d'entrée (écran et match). Récompenses dans
  `data/rewards.json`.
- `PlayerScreen` : un personnage remplacé est retiré de la scène, puis
  libéré dans `_exit_tree` (le libérer tout de suite donne des erreurs
  « material is null »).
- Les nombres lus en JSON reviennent en flottants (`2.0`) : convertir avant
  de comparer.

## Lot 33 — repères techniques

- **Pas de cycle entre objets à comptage de références** : un lien retour se
  fait en `WeakRef`, comme `DribbleMoves.actions`. Vérifier avec
  `tools/soak.gd` (objets stables d'un match à l'autre).
- Une demande de passe à moins de `min_pass_distance` (1,5 m) du porteur est
  ignorée par la simulation.
- `follow_team` (tests, captures) : avec le ballon, le joueur avance vers le
  but adverse.
- Limiteur sur le bus principal (`master_ceiling_db`, -1 dB) ajouté par
  `AudioManager._ready`.

## Version web (après le lot 33)

- `.github/workflows/web.yml` : à chaque push sur `ameliorations-2026` ou
  `main`, Godot (Linux) exporte le préréglage « Web » (sans threads, donc sans
  en-têtes serveur spéciaux) et le publie sur GitHub Pages :
  https://caresncb.github.io/Demarque-toi/ . Le site montre la dernière
  branche poussée.
- Le web utilise le rendu Compatibility (WebGL 2) : couleurs ramenées vers
  le rendu mobile par `compatibility_colour` (`view_tuning.json`).
- Sans threads, les autres matchs de la journée de championnat avancent à
  chaque image (`OtherMatches`, `other_matches_steps`), mêmes résultats
  qu'en thread (testé).
- Sur un écran tactile, une carte demande de tourner le téléphone
  (`src/ui/rotate_hint.gd`) ; dans un navigateur d'ordinateur, les menus
  gardent leur forme (bandes sur les côtés). `--web=1` reproduit cette mise en
  page sur PC.
- Sur le web, Godot joue les sons en mode « samples » : les effets de bus
  (limiteur) ne s'appliquent pas.

## Contenu attendu des lots suivants (cahier des charges)

- **26 IA collective** : déplacements des dix joueurs, respect strict du poste,
  attaquant vraiment en attaque, solutions de passe, appels en profondeur et
  croisés, une-deux, triangles, pressing et couverture, marquage et
  démarquage, transitions rapides, soutien au porteur, décisions selon les
  espaces, meilleure prise en compte de l'enfant (passes qui anticipent sa
  course), pas de regroupement autour du ballon, variété selon équipes et
  difficultés.
- **27 Physique du ballon** : roulement et frottement, rebonds, rotation,
  frappes enroulées, trajectoires aériennes, déviations, contres, poteaux et
  filets, synchronisation simulation/rendu.
- **28 Gardiens** : sorties dans les pieds, face-à-face, fermeture des angles,
  réflexes, double parade, sorties aériennes, lecture des centres, relances à
  la main, dégagements au pied, repositionnement.
- **29 Graphismes** : visages variés, cheveux, expressions, proportions
  d'enfants, tissus et plis des maillots, crampons, gants, ombres de contact,
  éclairage, pelouse, filets dynamiques, bancs, entraîneurs, spectateurs
  animés, ambiance d'académie.
- **30 Caméra** : retransmission dynamique, suivi joueur/ballon, zoom selon le
  contexte, ralentis après les buts, replays, célébrations collectives,
  entrée des joueurs, présentation des équipes, habillage.
- **31 Audio** (gratuit, local, licences compatibles) : stade, public, pas,
  impacts de ballon, sifflets, appels, encouragements, voix française et
  néerlandaise, commentaires pédagogiques.
- **32 Progression** : académie, entraînements techniques, exercices de
  placement, défis du jour locaux, progression, championnat, coupes,
  personnalisation, récompenses, statistiques, évaluation après match,
  sauvegarde.
- **33 Finitions** : bugs, collisions, animations, CPU/GPU, mémoire, menus,
  chargements, manette, stabilité, version Android installable.

## Points ouverts

- Gardiens : relances gardées en baisse (74 → 63 % sur 12 matchs) depuis
  le lot 28 ; pas de geste propre à la sortie aérienne ; taux d'arrêt élevé
  (88 %) à régler avec la difficulté.

- IA collective : triangles, marquage serré et transitions rapides sans
  gain mesuré (lot 26b) ; à reprendre si le temps le permet.

- Pas de fichier de textes néerlandais (`data/strings_nl.json` absent) : le
  texte « Faute ! » n'existe qu'en français.
- Les performances et le son restent à vérifier sur une Odin 2 réelle.
- Voix et textes néerlandais : un modèle Piper flamand (par exemple
  nl_BE-nathalie-medium, environ 60 Mo) serait à télécharger, avec
  l'accord du propriétaire du projet.
- La mémoire statique monte d'environ 2 Mo par match complet (lot 33) ;
  les objets, eux, sont stables.
- Le coach ne commente pas encore les fautes de l'enfant.
- Petits ponts rares en match ; gestes de l'IA joués avec des clips existants
  et des poses calculées (pas de capture de mouvement dédiée).
- Au demi-tour brusque de l'enfant, le corps affiché tourne après la
  simulation : quelques touches ne sont pas montrées (7 sur 171 mesurées).
  À reprendre avec la caméra et les animations (lots 30 et 33).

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
| 25 | Dribbles et feintes | À faire | — |
| 26 | IA collective | À faire | — |
| 27 | Physique du ballon | À faire | — |
| 28 | Gardiens | À faire | — |
| 29 | Graphismes | À faire | — |
| 30 | Caméra | À faire | — |
| 31 | Audio | À faire | — |
| 32 | Progression | À faire | — |
| 33 | Finition et optimisation | À faire | — |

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

## Points ouverts

- Pas de fichier de textes néerlandais (`data/strings_nl.json` absent) : le
  texte « Faute ! » n'existe qu'en français.
- Les performances et le son restent à vérifier sur une Odin 2 réelle.
- Le coach ne commente pas encore les fautes de l'enfant.

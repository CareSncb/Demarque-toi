# Demarque-toi — notes pour Claude

- Parle français avec l'utilisateur.
- Jeu Godot 4.7 (GDScript), simulateur pédagogique de foot à 5 pour un enfant de 7 ans.
  Nouveau jeu, séparé de Find the Space (dépôt CareSncb/Findthespace, à ne pas modifier ici).
- Dépôt officiel : https://github.com/CareSncb/Demarque-toi, branche `main`. Jamais de push forcé,
  jamais de suppression de branche sans accord.
- Menus en portrait, match en paysage.
- Architecture et plan : `docs/architecture.md`. Bilan de chaque étape : `docs/etapeN-*.md`.
- Chantier `ameliorations-2026` : reprise et état des lots dans `docs/suivi-ameliorations.md`, bilans dans `production/qa/evidence/ameliorations/`.
- La simulation (`src/sim/`), l'analyse (`src/analysis/`) et les stats (`src/stats/`) ne dépendent d'aucun affichage. Tous les nombres de jeu sont dans `data/`.
- Godot : `C:/Users/perce/Downloads/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe`.
  Mettre `APPDATA` sur `.godot/appdata` (Godot ne peut pas écrire dans le vrai %APPDATA%).
  - Après avoir ajouté un `class_name` : `--headless --path . --import`.
  - Tests : `--headless --path . -s res://tests/unit/run_unit_tests.gd`.
  - Capture : `--path . -- --screen=home|progress|showcase|championship|pin|parent|match --capture=<png> [--seconds=<n>] [--seed=<n>] [--role=FWD]`
    `[--until=<événement> --after=<s> --close_up=1] [--pause=1] [--until_coach=hint|explain|praise|card --still=1] [--replay=watch|solution|play --replay_at=<s>] [--keep_moments=1] [--panel=learn|train|moments] [--mode=learn|train|challenge|moment --option=<id> --exercise=intro|play|decide|outcome|result|done --answer=ideal|far|late] [--follow=1 --leave=1] [--cup=<id> --play_rounds=<n>] [--mode=league --option=<coupe>] [--tab=report|maps|errors|matches|code --open=<n> --replay3d=1 --scroll=<px>] [--pin_try=<code>]` (voir l'en-tête de `src/app.gd`).
  - Vue de dessus : `--path . --resolution 1266x585 res://src/debug/sim_debug_view.tscn -- --capture=<png> --seconds=<n>`.
  - Performance : `--path . --disable-vsync -- --screen=match --measure=<s>` (avec la vsync, l'écran du PC plafonne à 30 i/s).
- `production/` a un `.gdignore` : les captures ne sont pas importées par Godot.
- Sons : `tools/make_sounds.gd` (fabriqués par calcul) ; icône : `tools/make_icon.gd`. Le son passe par l'autoload `Audio` (`AudioManager.find(node)`) ; le lanceur de tests rend la voix muette.
- iPhone : chaque push sur `main` lance `.github/workflows/ios.yml` (tests Linux, puis IPA non signé publié en « ipa-latest »).
- Chaque étape visible se prouve par une capture gardée dans `production/qa/evidence/`.

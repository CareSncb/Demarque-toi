# Demarque-toi — notes pour Claude

- Parle français avec l'utilisateur.
- Jeu Godot 4.7 (GDScript), simulateur pédagogique de foot à 5 pour un enfant de 7 ans.
  Nouveau jeu, séparé de Find the Space (dépôt CareSncb/Findthespace, à ne pas modifier ici).
- Dépôt officiel : https://github.com/CareSncb/Demarque-toi, branche `main`. Jamais de push forcé,
  jamais de suppression de branche sans accord.
- Menus en portrait, match en paysage.
- Architecture et plan : `docs/architecture.md`. Bilan de chaque étape : `docs/etapeN-*.md`.
- La simulation (`src/sim/`) ne dépend d'aucun affichage. Tous les nombres de jeu sont dans `data/`.
- Godot : `C:/Users/perce/Downloads/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe`.
  Mettre `APPDATA` sur `.godot/appdata` (Godot ne peut pas écrire dans le vrai %APPDATA%).
  - Après avoir ajouté un `class_name` : `--headless --path . --import`.
  - Tests : `--headless --path . -s res://tests/unit/run_unit_tests.gd`.
  - Capture : `--path . --resolution 1266x585 -- --capture=<png> --seconds=<n> --seed=<n>`.
- Chaque étape visible se prouve par une capture gardée dans `production/qa/evidence/`.

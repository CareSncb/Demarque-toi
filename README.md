# Demarque-toi

Simulateur pédagogique de football à 5 pour un enfant de 7 ans, fait avec **Godot 4.7**.
L'enfant joue un des cinq joueurs ; les neuf autres sont pilotés par une intelligence
artificielle tactique. Le jeu analyse en continu son placement et ses décisions, et
lui montre où il aurait dû être, avec des mots simples.

## État

**Étape 2 sur 9 terminée** : le match en 3D, en paysage, avec dix personnages animés
branchés sur la simulation, le contrôle tactile du joueur de l'enfant et un écran
d'accueil en portrait (prénom, choix du poste). Voir
[docs/etape2-match-3d.md](docs/etape2-match-3d.md),
[docs/etape1-simulation.md](docs/etape1-simulation.md) et le plan dans
[docs/architecture.md](docs/architecture.md).

## Lancer

Ouvrir le dossier dans Godot 4.7 et lancer la scène principale (`src/app.tscn`).
L'accueil s'ouvre en portrait ; JOUER lance le match en paysage.

| Sur téléphone | Au clavier | Action |
|---|---|---|
| Glisser le pouce à gauche | Flèches / WASD (physique) | Courir (ton joueur a l'anneau jaune et son prénom) |
| PASSE | Espace | Passe au copain le mieux placé dans ta direction |
| Toucher un copain | Clic sur un copain | Passe à ce copain |
| Toucher l'herbe | Clic sur l'herbe | Passe dans l'espace |
| TIR | F | Tir |
| TACLE | E | Tacle debout (quand un adversaire a le ballon près de toi) |
| II | Échap | Pause, reprendre ou quitter |

La vue de dessus de contrôle reste dans `src/debug/sim_debug_view.tscn`.

## Tests

```
<Godot console> --headless --path . -s res://tests/unit/run_unit_tests.gd
```

Captures (preuves visuelles) :

```
<Godot console> --path . -- --screen=home --capture=<fichier.png>
<Godot console> --path . -- --screen=match --capture=<fichier.png> --seconds=6 --seed=11 --role=LEFT
<Godot console> --path . -- --screen=match --capture=<fichier.png> --until=shot --after=0 --close_up=1 --seed=11
```

Performance : `<Godot console> --path . --disable-vsync -- --screen=match --measure=6 --seed=11`.

## Organisation

- `src/sim/` — la simulation, indépendante de tout affichage.
- `src/view/` — le match en 3D (terrain, personnages, caméra, contrôles tactiles).
- `src/ui/` — les menus (accueil, choix du poste).
- `src/core/` — données, sauvegarde, orientation de l'écran.
- `src/characters/`, `src/shaders/`, `assets/` — personnages 3D et polices (licences dans les dossiers).
- `src/debug/` — la vue de dessus de contrôle.
- `data/` — règles du foot à 5, réglages, équipes, textes (aucun nombre de jeu dans le code).
- `tests/unit/` — les tests sans affichage.
- `production/qa/evidence/` — les captures qui prouvent chaque étape.

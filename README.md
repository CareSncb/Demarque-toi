# Demarque-toi

Simulateur pédagogique de football à 5 pour un enfant de 7 ans, fait avec **Godot 4.7**.
L'enfant joue un des cinq joueurs ; les neuf autres sont pilotés par une intelligence
artificielle tactique. Le jeu analyse en continu son placement et ses décisions, et
lui montre où il aurait dû être, avec des mots simples.

## État

**Étape 1 sur 9 terminée** : la simulation sans affichage (terrain, ballon, 10 joueurs
autonomes) et une vue de dessus pour la vérifier. Voir
[docs/etape1-simulation.md](docs/etape1-simulation.md) et le plan dans
[docs/architecture.md](docs/architecture.md).

## Lancer

Ouvrir le dossier dans Godot 4.7 et lancer la scène principale (vue de dessus).

| Touche | Action |
|---|---|
| Flèches / ZQSD (WASD physique) | Courir (ton joueur a l'anneau jaune) |
| Clic | Passe vers ce point |
| Espace | Tir |
| E | Tacle debout |
| Tab | Pilote automatique / manuel |
| T | Montrer les cibles de chaque joueur |
| P | Pause |
| R | Nouveau match |

## Tests

```
<Godot console> --headless --path . -s res://tests/unit/run_unit_tests.gd
```

Capture de la vue de dessus (preuve visuelle) :

```
<Godot console> --path . --resolution 1266x585 -- --capture=<fichier.png> --seconds=45 --seed=11
```

## Organisation

- `src/sim/` — la simulation, indépendante de tout affichage.
- `src/debug/` — la vue de dessus de contrôle.
- `data/` — les règles du foot à 5 et tous les réglages (aucun nombre de jeu dans le code).
- `tests/unit/` — les tests sans affichage.
- `production/qa/evidence/` — les captures qui prouvent chaque étape.

# Demarque-toi

Simulateur pédagogique de football à 5 pour un enfant de 7 ans, fait avec **Godot 4.7**.
L'enfant joue un des cinq joueurs ; les neuf autres sont pilotés par une intelligence
artificielle tactique. Le jeu analyse en continu son placement et ses décisions, et
lui montre où il aurait dû être, avec des mots simples.

## État

**Les 9 étapes sont terminées.** Étape 9 : le **son** (19 sons fabriqués par calcul, la musique
des menus, l'ambiance du terrain), la **voix du coach** (la voix française du téléphone lit ses
conseils) et la **version iPhone**. À chaque push sur `main`, GitHub lance les tests, puis construit
un IPA non signé et le publie dans la version « ipa-latest ». Voir
[docs/etape9-son-iphone.md](docs/etape9-son-iphone.md).

Étape 8 : l'**espace parent / coach**, protégé par un code à 4 chiffres
(0000 au départ, modifiable, jamais gardé en clair). Il propose un bilan automatique tiré des vrais
matchs, les points forts et faibles, le temps bien placé par situation, les réactions, l'évolution
par semaine, la carte de chaleur et celle des erreurs, et chaque erreur avec la position de tous les
joueurs et son replay 3D. Voir [docs/etape8-espace-parent.md](docs/etape8-espace-parent.md).

Étape 7 : le **Championnat** (3 coupes de 6 équipes ; les autres matchs de
chaque journée sont vraiment simulés, IA contre IA) et **Ma vitrine** (28 trophées, médailles,
badges et titres, gagnés seulement avec de vrais résultats). Voir
[docs/etape7-trophees-championnat.md](docs/etape7-trophees-championnat.md).

À la fin d'un match, l'enfant voit ses vraies statistiques et son
**score tactique** (Placement, Vision du jeu, Défense, Sans ballon, Décisions rapides, Jeu
collectif), et **Mes progrès** montre son évolution match après match. Voir
[docs/etape6-stats.md](docs/etape6-stats.md).

En plus du match amical, l'accueil propose **Apprendre**
(6 leçons dans l'ordre), **S'entraîner** (un thème), **Défis** (le jeu se fige, l'enfant
touche où il irait) et **Mes erreurs** (les erreurs importantes des derniers matchs, à revoir).
Les situations sont construites à partir des places de l'IA puis jouées librement ; les
étoiles viennent de ce qui s'est vraiment passé, et le niveau (Débutant à Expert) s'adapte
aux résultats. Pendant le match, le coach montre la bonne place au sol et l'explique, et la
carte « Regarde bien » permet de revoir, voir la solution ou rejouer. Voir
[docs/etape5-modes.md](docs/etape5-modes.md), [docs/etape4-replay.md](docs/etape4-replay.md),
[docs/etape3-analyse.md](docs/etape3-analyse.md), [docs/etape2-match-3d.md](docs/etape2-match-3d.md),
[docs/etape1-simulation.md](docs/etape1-simulation.md) et le plan dans
[docs/architecture.md](docs/architecture.md).
## Choisir sa partie

Depuis l’accueil, toucher **Difficulté** pour choisir Débutant, Débutant confirmé, Intermédiaire, Avancé ou Expert. Auto suit les progrès en exercice. Le niveau fixe garde le niveau Auto en mémoire. En championnat, le niveau fixe règle les adversaires du joueur. Les autres rencontres gardent les forces prévues par la coupe.

**Manuel** laisse le contrôle à l’enfant dès le début du match. Un partenaire prend les remises en jeu. **Assisté** joue avant la première commande puis reprend après 2,5 secondes au repos. Les exercices gardent leurs propres règles pour que l’enfant réalise lui-même l’objectif.

Les [18 clubs de la D1 belge](https://www.proleague.be/jpl-clubs) de 2026–2027 sont disponibles en amical. Les noms sont utilisés avec les tenues originales du jeu. Les trois coupes de cinq adversaires gardent leur calendrier et le club choisi au début de la saison. Ce sont des coupes fictives.

## AYN Odin 2

L’export Android ARM64 fonctionne en paysage avec commandes tactiles et manette. Les boutons suivent la disposition logique de la manette Android.

| Action | Commande |
|---|---|
| Déplacer le pointeur dans les menus et les défis | Stick gauche ou croix |
| Faire défiler une liste | Stick droit vertical |
| Valider une option ou un poste | A |
| Fermer une liste de l’accueil | B |
| Courir pendant un match | Stick gauche |
| Passe / tir / tacle | A / X / B |
| Pause et reprise | Start |

Le prénom peut être saisi au clavier tactile. Toucher un partenaire ou un espace reste possible. L’iPhone conserve ses menus verticaux.

Avec Godot 4.7.2, son modèle Android debug, un JDK 17 et le SDK Android configurés, créer le dossier `build/android` puis lancer depuis la racine du jeu.

```sh
godot --headless --editor --path . --import --quit
godot --headless --path . -s res://tests/unit/run_unit_tests.gd
godot --headless --path . --export-debug "Android Odin 2" build/android/Demarque-toi-Odin2.apk
```

Pour afficher la disposition 16:9 sur ordinateur, lancer `godot --path . -- --odin=1`. Le profil de signature de test reste local. La publication sur un magasin demanderait une clé de production.

## Lancer

Ouvrir le dossier dans Godot 4.7 et lancer la scène principale (`src/app.tscn`).
L'accueil s'ouvre en portrait ; MATCH AMICAL ou un mode lance le jeu en paysage.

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
<Godot console> --path . -- --screen=match --capture=<fichier.png> --until_coach=hint --still=1 --after=0.8 --seed=5
<Godot console> --path . -- --screen=match --capture=<fichier.png> --until_coach=card --still=1 --seed=11
<Godot console> --path . -- --screen=match --capture=<fichier.png> --until_coach=card --still=1 --seed=11 --replay=watch --replay_at=3
<Godot console> --path . -- --screen=home --panel=learn|train|moments --capture=<fichier.png>
<Godot console> --path . -- --screen=match --mode=learn --option=free --exercise=intro|play|result|done --capture=<fichier.png> --seed=4
<Godot console> --path . -- --screen=match --mode=challenge --exercise=decide|outcome|result --answer=ideal|far|late --capture=<fichier.png> --seed=5
<Godot console> --path . -- --screen=match --mode=moment --option=0 --capture=<fichier.png>
<Godot console> --path . -- --screen=match --seconds=240 --follow=1 --leave=1 --capture=<fichier.png> --seed=8
<Godot console> --path . -- --screen=progress --capture=<fichier.png>
<Godot console> --path . -- --screen=showcase --capture=<fichier.png>
<Godot console> --path . -- --screen=championship --cup=bronze --play_rounds=2 --capture=<fichier.png>
<Godot console> --path . -- --screen=match --mode=league --option=bronze --seconds=500 --follow=1 --capture=<fichier.png>
<Godot console> --path . -- --screen=pin --pin_try=1234 --capture=<fichier.png>
<Godot console> --path . -- --screen=parent --tab=report|maps|errors|matches|code [--open=0 --replay3d=1 --scroll=700] --capture=<fichier.png>
<Godot console> --headless --path . -s res://tools/parent_demo.gd -- --out=user://history.json   (8 vrais matchs datés sur 4 semaines, captures seulement)
<Godot console> --headless --path . -s res://tools/make_sounds.gd   (refait les 19 sons de assets/audio/)
<Godot console> --headless --path . -s res://tools/make_icon.gd     (refait l'icône assets/icon-1024.png)
```

Performance : `<Godot console> --path . --disable-vsync -- --screen=match --measure=6 --seed=11`.

## Organisation

- `src/sim/` — la simulation, indépendante de tout affichage.
- `src/modes/` — situations, étoiles, niveaux, séries d'exercices, trophées et championnat (sans affichage).
- `src/stats/` — statistiques du match, score tactique et historique (sans affichage).
- `src/analysis/` — le coach : situations, placement, décisions, rythme des corrections (sans affichage).
- `src/view/` — le match en 3D (terrain, personnages, caméra, contrôles tactiles, cercle du coach).
- `src/ui/` — les menus (accueil, choix du poste, Mes progrès, Ma vitrine, Championnat), le message et la carte du coach, la fin du match.
- `src/core/` — données, sauvegarde, orientation de l'écran.
- `src/characters/`, `src/shaders/`, `assets/` — personnages 3D et polices (licences dans les dossiers).
- `src/debug/` — la vue de dessus de contrôle.
- `data/` — règles du foot à 5, réglages, équipes, textes (aucun nombre de jeu dans le code).
- `tests/unit/` — les tests sans affichage.
- `production/qa/evidence/` — les captures qui prouvent chaque étape.

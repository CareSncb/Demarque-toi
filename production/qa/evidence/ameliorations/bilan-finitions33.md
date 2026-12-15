# Lot 33 — Finitions et optimisation — bilan

Branche `ameliorations-2026`. **Toutes les mesures sont faites sur PC
(Windows), avec le profil Odin 2 du jeu. Rien n'a été mesuré ni installé sur
une Odin 2 réelle.**

## Défauts trouvés et corrigés

### 1. Fuite de mémoire à chaque simulation (corrigée)

- **Constat.** Un nouvel outil d'endurance (`tools/soak.gd`) enchaîne des
  matchs complets de 20 minutes dans le vrai écran de match. Le nombre
  d'objets montait de 175 à 319 après chaque match.
- **Cause.** `BallActions` et `DribbleMoves` se tenaient l'un l'autre. Deux
  objets à comptage de références qui se tiennent ne sont jamais libérés.
  On perdait 18 objets par simulation créée, et chaque match en crée
  plusieurs (le match, chaque ralenti, chaque exercice).
- **Correction.** Le lien de `DribbleMoves` vers `BallActions` devient une
  référence faible (`WeakRef`).
- **Résultat.**
  - 5 simulations créées puis lâchées : +90 objets avant, **+0** après.
  - Endurance sur 4 matchs complets :

    | Après le match | 1 | 2 | 3 | 4 |
    |---|---|---|---|---|
    | Objets, avant correction | 1907 | 2082 | 2311 | — |
    | Objets, après correction | 1754 | 1772 | 1783 | 1789 |
    | Mémoire statique, après correction | 62,8 Mo | 64,8 Mo | 68,0 Mo | 69,4 Mo |

    Après correction, il reste +6 à +18 objets par match. Ce sont des caches
    (coiffures, sons déjà chargés). La mémoire statique monte encore
    d'environ 2 Mo par match ; ce point reste à suivre.
  - Les 4 matchs se jouent jusqu'au bout sans erreur de script. Aucun nœud
    n'est laissé orphelin.

### 2. Buts contre son camp en boucle avec l'aide automatique (corrigé)

- **Constat.** Pendant l'endurance, un match a fini 3-28. Le défenseur de
  l'enfant recevait la passe d'engagement, puis l'emmenait dans son propre
  but, toutes les 6 secondes.
- **Cause.** L'aide qui fait jouer l'enfant automatiquement
  (`follow_team`, utilisée par les tests et les captures) continuait de le
  faire courir vers sa place de défenseur, ballon au pied. Un vrai enfant
  ne joue pas ainsi.
- **Correction.**
  - Avec le ballon, l'aide avance vers le but adverse.
  - Dans la simulation, une demande de passe à moins de 1,5 m du porteur est
    ignorée et il garde le ballon. Avant, il se faisait des petites touches
    à lui-même (`min_pass_distance` dans `sim_tuning.json`).
- **Résultat.** Le même match (graine 1074, défenseur) finit 6-0, sans but
  contre son camp.

### 3. Son saturé au moment des buts (corrigé)

- **Constat.** Pic à 0 dB, déjà présent avant le lot 31.
- **Correction.** Un limiteur (`AudioEffectHardLimiter`, plafond -1 dB) est
  placé sur le bus principal.
- **Résultat.** Même match enregistré (graine 3) : pic **-1,0 dB** au lieu
  de 0 dB. Niveau moyen inchangé (-19,9 dB contre -19,7 dB).

## Vérifications

- **Manette.** Nouveau test : le pointeur de la manette ouvre « Mon
  joueur », ouvre la liste des défis et choisit une coiffure. Les boutons
  de match à la manette étaient déjà testés.
- **Temps de chargement** (`tools/load_times.gd`, avec rendu, PC) :

  | Écran | Première fois | Fois suivantes |
  |---|---|---|
  | Accueil | 65 ms | 19 ms |
  | Mon joueur | 279 ms | 80 ms |
  | Match | 699 ms | 417 ms |

  Les temps sont courts sur PC, je n'ai rien optimisé de plus. Sur une
  console, la première ouverture du match sera plus longue (compilation des
  shaders) : à mesurer sur la machine.
- **Performance** (profil Odin 2, PC, 20 s) :
  - 60 i/s, p95 16,69 ms, pire image 17,07 ms ;
  - CPU de rendu 0,32 ms, GPU 2,48 ms, simulation 0,46 ms par pas ;
  - 59 appels de dessin, 111 436 triangles, 175 Mo de mémoire vidéo.
- **APK Android.** `build/android/Demarque-toi-Odin2-finitions33.apk`
  (33,5 Mo) : ARM64 (`lib/arm64-v8a`), signature v2 et v3 vérifiée,
  archive intacte. Il n'a pas été installé sur une console.

## Tests

Suite complète : **197 réussis, 0 échec** (1 test manette ajouté).

## Outils ajoutés

- `tools/soak.gd` : matchs complets enchaînés, mémoire, objets et nœuds
  après chacun.

  ```
  --headless --path . -s res://tools/soak.gd -- --matches=4 [--first=n --goals]
  ```
- `tools/load_times.gd` : temps d'ouverture des écrans, avec rendu.

## Non fait dans ce lot (à faire sur la console ou plus tard)

- Mesures sur une **Odin 2 réelle** : performance, chaleur, batterie, son,
  manette physique.
- Animations hors caméra et niveaux de détail : la caméra montre presque
  tout le terrain, le gain attendu est faible. Non mesuré.
- Relances du gardien en baisse depuis le lot 28 (voir le suivi).
- La mémoire statique monte d'environ 2 Mo par match : à suivre.

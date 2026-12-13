# Étape 9 — Son, voix et version iPhone

## Ce qui est fait

### Les sons (`tools/make_sounds.gd`, `assets/audio/`)
- **19 sons fabriqués de zéro** par un petit outil de synthèse : rien n'est enregistré ni copié.
  Relancer l'outil redonne exactement les mêmes fichiers.
  - **Le ballon** : passe, frappe, contact, tacle, arrêt du gardien.
  - **L'arbitre** : un coup de sifflet pour l'engagement et les buts, deux à la mi-temps, trois
    (le dernier long) à la fin.
  - **Le terrain** : une ambiance douce de parents et d'enfants qui tourne en boucle pendant le match,
    une acclamation pour un but, un « oh ! » pour un tir raté, les pas du joueur de l'enfant.
  - **Le coach** : une petite note pour un conseil, un carillon pour un bravo, deux notes pour la
    carte « Regarde bien ».
  - **Les récompenses** : une étoile, une fanfare pour 3 étoiles ou un trophée, un clic pour chaque
    bouton.
  - **La musique des menus** : un air joyeux de 16 s qui tourne en boucle (Do, Sol, La mineur, Fa).
- **Total** : 1,5 Mo.

### Où on les entend (`src/audio/audio_manager.gd`, `data/audio.json`)
- **Un gestionnaire de son**, chargé au démarrage du jeu (`Audio`).
- **La musique** joue sur les écrans en portrait. **L'ambiance du terrain** la remplace pendant un
  match.
- **Les sons du match viennent des vrais événements** de la simulation (passe, tir, arrêt, but,
  remise en jeu…). Ils sont joués **quand on les voit à l'écran**, pas avant : l'affichage a un
  petit retard sur la simulation.
- **Les pas** : seulement pour le joueur de l'enfant, quand il court.
- **Un clic pour chaque bouton** du jeu, sans avoir à modifier chaque écran.
- **Tous les volumes et les sons de chaque événement** sont réglables dans `data/audio.json`.

### La voix du coach
- **La voix du téléphone** (synthèse vocale du système, en français) **lit ce que le coach
  affiche** : les petits conseils (« Démarque-toi ! »), les explications, les bravos, et la carte
  « Regarde bien » avec sa conséquence.
- Elle parle **un peu plus lentement** que la normale, pour un enfant de 7 ans (`voice_rate`).
- Une nouvelle phrase coupe la précédente. La voix se tait à la pause et quand on quitte le match.
- **Sur iPhone**, c'est la voix française installée avec iOS. Sur ce PC, j'ai trouvé 3 voix
  françaises (Hortense, Julie, Paul).

### Les réglages (espace parent, onglet « Réglages »)
- **Trois boutons Oui / Non** : musique des menus, sons du match, voix du coach.
- Ils sont gardés sur le téléphone (`user://settings.json`).
- L'onglet dit si le téléphone n'a pas de voix française.

### La version iPhone (`export_presets.cfg`, `.github/workflows/ios.yml`)
- **Une icône originale** (`tools/make_icon.gd`) : le terrain, le joueur bleu dans son anneau jaune
  et le cercle vert de la bonne place, avec sa flèche.
- **Le réglage d'export iOS** :
  - l'identifiant de l'app est `com.caresncb.demarquetoi` ;
  - le portrait et le paysage sont autorisés (menus en portrait, match en paysage) ;
  - les fichiers `data/*.json` sont inclus.
- **À chaque push sur `main`, GitHub** :
  1. lance les tests sur Linux ;
  2. si les tests passent, construit l'app sur un Mac ;
  3. publie l'IPA non signé dans la version « ipa-latest » du dépôt.
  - L'IPA porte une signature vide. Un service comme Signulous ou ESign la remplace avant de
    l'installer, comme pour Find the Space.

## Tests
- **4 nouveaux tests** (`tests/unit/audio/test_audio.gd`), 83 tests en tout, tous passent :
  - chaque son existe et se charge, et la musique dure assez pour tourner en boucle ;
  - un but donne le sifflet et l'acclamation, l'engagement donne un coup de sifflet, une touche n'en
    donne pas ;
  - un bravo a son carillon, une explication n'en a pas ;
  - couper les sons ou la voix rend le jeu muet, et le choix reste après une relance ;
  - dans un vrai match :
    - on entend le sifflet de l'engagement et les passes ;
    - une passe ne s'entend qu'une fois vue à l'écran ;
    - la voix dit les messages du coach, et la pause la coupe ;
  - dans l'espace parent, un bouton coupe la musique, dit « Non » et le garde.
- **Pendant les tests, la voix est remplacée par une fausse voix muette.**
- **Toujours 60 images par seconde sur le PC**, avec le son.
- **Captures** dans `production/qa/evidence/step9/` : l'onglet Réglages, et un match arrêté sur un
  conseil du coach (lu à voix haute pendant la capture).

## Problèmes restants
- **Je n'ai pas pu écouter les sons.** Ils sont fabriqués par calcul et je ne les ai pas entendus.
  Le sifflet, l'ambiance et la musique sont à écouter. Ils sont faciles à refaire en changeant les
  réglages de `tools/make_sounds.gd`.
- **Les joueurs ne crient pas**, pas de « Ici ! » par exemple. Il faudrait de vraies voix
  enregistrées.
- **La construction iPhone n'a pas encore tourné sur GitHub** au moment d'écrire ce bilan. Je la
  vérifie juste après le push.
- **Pas encore essayé sur un vrai iPhone** :
  - le passage du portrait au paysage ;
  - la voix française d'iOS ;
  - la fluidité, avec environ 300 000 triangles à l'écran.

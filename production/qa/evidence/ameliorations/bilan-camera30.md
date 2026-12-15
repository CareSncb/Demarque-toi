# Lot 30 — Caméra et retransmission — bilan

Branche `ameliorations-2026`. Mesures sur PC (Windows) uniquement : rien n'a
été vérifié sur une Odin 2 réelle.

## Ce qui existait déjà

- Caméra de côté, « comme à la télévision », qui suit un point entre le
  ballon et le joueur de l'enfant (`MatchCamera.follow`).
- Zoom selon le contexte : enfant près du ballon, duel, tir, et but (avec
  le jeu ralenti à 54 % juste après le but).
- Gros plan (`close_up`) pour les captures.
- Ralentis pédagogiques des erreurs (« Revoir au ralenti », « La bonne
  solution », « À toi ! ») à partir des enregistrements de
  `ReplayRecorder`.
- Joueurs qui se replacent au coup d'envoi, célébrations individuelles.

## Défauts constatés

- Aucun ralenti après un but ni après une belle action.
- Le match commençait directement sur la caméra de jeu, sans présenter les
  équipes.

## Ce qui change

- **Ralenti du but.**
  - 2,4 s après un but (temps affiché), le but est rejoué à demi-vitesse.
    Il part de 3,5 s avant le but et s'arrête 0,8 s après.
  - La caméra coupe net, comme à la télévision, vers un angle bas derrière
    la ligne de but, du côté du but marqué, à l'intérieur de l'enceinte. Elle
    suit ensuite le ballon.
  - Le bandeau affiche « Le but au ralenti ». Le bouton « Passer » permet
    de le sauter.
  - Le rejeu utilise le mécanisme existant : un instantané de la simulation
    et les commandes enregistrées de l'enfant, dans un match séparé. Le vrai
    match attend sans être modifié (le test compare l'empreinte de l'état
    avant et après), puis reprend au coup d'envoi, sans carte de
    l'entraîneur.
- **Ralenti des belles actions** : un tir sur le poteau ou la barre est
  rejoué de la même façon (« Sur le poteau ! Au ralenti »). Si le ballon
  entre ensuite, seul le ralenti du but est montré.
- **Ouverture du match et présentation des équipes.**
  - Au premier coup d'envoi, la caméra part d'un plan large en hauteur
    (24 m, avec une légère rotation) et plonge vers la caméra de jeu en 2 s.
  - Le bandeau annonce « Club Brugge contre Standard de Liège ».
  - Tout se passe pendant l'attente du coup d'envoi, qui existait déjà
    (2 s) : la simulation n'est ni retardée ni modifiée.
- **Habillage** : les bandeaux du match (« BUT ! », présentation, ralentis)
  utilisent la police sportive Barlow Condensed du menu.
- Aucun ralenti automatique pendant les exercices ni en mode « moment », ni
  quand le match est fini ou qu'une carte de l'entraîneur est ouverte.
- Tous les réglages sont dans `data/view_tuning.json` (`replay_camera_*`,
  `intro_*`, `versus_font_size`) et `data/analysis_tuning.json`
  (`goal_replay_*`, `replay_goal_speed`).
- Nouvelle option de capture `--until=goal --in_replay=<s>`.

## Problème trouvé et corrigé : mémoire vidéo

Le grand bandeau de présentation faisait passer la mémoire vidéo de 169 à
244 Mo. Chaque nouvelle lettre, en grand et avec un contour épais, est
dessinée dans le cache de la police.

- Une police à champ de distance (MSDF) dessine chaque lettre une seule fois
  pour toutes les tailles et tous les contours. Les bandeaux et l'étiquette
  des ralentis l'utilisent maintenant.
- Andika en MSDF laissait des défauts dans les « e » ; Barlow Condensed
  s'affiche proprement.

| Mesure (profil Odin 2, PC) | Avant (lot 29) | Après |
|---|---|---|
| Images/s, p95 | 60, 16,68 ms | 60, 16,68 ms |
| GPU par image | 2,36 ms | 2,45 ms |
| Mémoire vidéo, 10 s (graine 7) | 169 Mo | 173 Mo |
| Mémoire vidéo, 30 s avec but et ralenti (graine 3) | 171 Mo (20 s, sans ralenti) | 179 Mo |
| Simulation par pas | 0,43 ms | 0,43 ms |

## Tests

- Suite complète : **185 réussis, 0 échec**.
- Nouveau fichier `tests/unit/view/test_goal_replay.gd`.
  - Un but déclenche le ralenti, à vitesse inférieure à 1. Le ralenti
    contient le but, se passe derrière la ligne de but, montre le même but
    (1 but dans le rejeu) et se termine seul. Le vrai match attend, est
    intact (même horloge, même empreinte), puis repart, sans carte.
  - Le plan d'ouverture commence au-dessus de la caméra de jeu, nomme le
    club, descend et se termine avant le coup d'envoi (fini à 1,97 s).

## Preuves

- `ouverture30_0.4.jpg`, `ouverture30_1.3.jpg` : plan large puis descente,
  avec le bandeau de présentation.
- `ralenti30.jpg` : ralenti du but (graine 3, le score affiche encore
  0-0 : on est juste avant le but).
- `poteau-ralenti30.jpg` : ralenti d'un tir sur le poteau (graine 4).
- `bandeau-but30.jpg` : bandeau « BUT ! » dans la nouvelle police.
- APK de test : `build/android/Demarque-toi-Odin2-camera30.apk`
  (signature v2 et v3 vérifiée, archive intacte, non installé sur une
  console).

## Reste à faire

- Célébrations collectives (les joueurs qui se rejoignent autour du
  buteur) : il faudrait que la simulation les déplace pendant la pause du
  but. Non fait, pour ne pas toucher aux résultats.
- Entrée des joueurs depuis le tunnel : non fait, les joueurs sont déjà
  placés au coup d'envoi.
- Ralenti des beaux arrêts : non fait. Les arrêts sont trop fréquents
  (environ 5 par match) pour les rejouer tous ; il faudrait choisir les
  plongeons spectaculaires.
- Néerlandais : les nouveaux textes (`versus`, `replay_banner_goal`,
  `replay_banner_woodwork`) n'existent qu'en français, comme tout le jeu.
- Une sortie de Godot signale « 9 resources still in use at exit ». Ce
  message existait déjà avant ce lot.

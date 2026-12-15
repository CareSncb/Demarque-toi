# Lot 25 — Dribbles, gestes techniques et réactions des défenseurs

Branche `ameliorations-2026`, base de comparaison : commit `ccc5686` (fin du
lot 24). Mesures faites sur PC (Windows 11, RTX 4090 Laptop). Aucune console
Odin 2 n'a été utilisée.

## Défauts constatés au départ

- Aucune notion de pied : chaque touche de balle poussait le ballon droit
  devant, sans pied gauche ni pied droit.
- Aucune touche n'était animée : le ballon partait seul, la botte restait à
  21–36 cm en moyenne du ballon (jusqu'à 54 cm) au moment de la touche.
- Les joueurs de l'IA n'avaient aucun geste en un contre un : ils couraient
  sur le défenseur et le perdaient. Sur 8 situations filmées, le défenseur
  immobile récupère le ballon 8 fois (planche `avant25.jpg`).
- Même poussée de balle en conduite serrée, en trottinant et en sprint.
- Les défenseurs plongeaient sur le porteur sans attendre, sans reculer face
  à un joueur lancé, sans fermer l'axe.
- Défaut trouvé en cours de lot (déjà présent avant) : un porteur de l'IA
  coincé dans un coin protégeait le ballon indéfiniment si l'enfant restait
  à côté sans tacler (match bloqué plus de 40 s sur la graine 7).

## Ce qui a été fait

Simulation (`src/sim/`, réglages section `dribble_moves` de
`data/sim_tuning.json`) :

- Nouveau module `DribbleMoves` (`src/sim/dribble_moves.gd`) :
  - **Touches des deux pieds** : chaque touche choisit le pied du côté du
    ballon, sinon l'autre pied ; la touche renvoie le ballon juste de l'autre
    côté de la ligne de course, prêt pour l'autre pied. Les touches rapides
    (moins de 0,5 s) changent de pied sauf si le ballon est franchement d'un
    côté.
  - **Conduite rapprochée** près d'un adversaire (poussée × 0,55), **touches
    plus douces en trottinant**, **ballon poussé dans l'espace** en sprint
    quand personne n'est devant à moins de 5 m.
  - **Gestes en un contre un** pour l'IA : crochet intérieur, crochet
    extérieur, passement de jambe, roulette, feinte de corps, petit pont,
    changement de rythme. Le geste est choisi selon la position du défenseur
    (de face, de côté, jambes ouvertes en pleine course) et l'espace ; sa
    fréquence dépend du niveau de difficulté et de la technique du joueur.
    Chaque approche a sa propre distance de déclenchement.
  - **Réaction du défenseur** : face au porteur et stable, il peut lire le
    geste (événement `skill_read`, il reste équilibré) ; sinon il est mis
    sur le mauvais pied (`dribble_beat`, poids du mauvais côté, temps de
    réaction, pas de tacle immédiat). Dos tourné, il ne lit jamais. Un enfant
    qui défend n'est jamais « trompé » automatiquement.
  - **Petit pont** : le ballon passe entre les jambes sans rebondir dessus,
    le porteur contourne et le reprend ; si le défenseur lit le geste, il
    ferme les jambes et le ballon est arrêté.
- Gestes de l'enfant : le bouton de geste fait un petit pont quand un
  défenseur arrive lancé droit devant ; les gestes de l'enfant mettent aussi
  le défenseur de l'IA sur le mauvais pied s'il ne les lit pas. Les touches
  de l'enfant sont celles de sa foulée (gauche, droite), affichées seulement
  quand le ballon est devant lui.
- Défenseurs de l'IA (`AIPlayerController._press`) : reculent face à un
  porteur lancé, ferment l'intérieur pour pousser vers la ligne, ne plongent
  pas pendant la préparation d'un geste.
- Porteur de l'IA : après 2,5 s de protection sans solution, il cherche à
  se retourner (dribble vers l'arrière ou passe) au lieu de rester bloqué.
- Rejeu d'une situation (`ReplaySession`), défauts trouvés par la suite de
  tests : une situation qui commençait par une touche ou un corner s'arrêtait
  au bout d'une seconde sans rien juger et comptait comme réussie. Le rejeu
  va maintenant au moins jusqu'au moment de l'erreur ; rien de jugé n'est
  plus une réussite ; un enfant qui a eu le ballon (au moins 1 s, moins de
  2 s jugées sur son placement) réussit s'il ne refait pas l'erreur.

Affichage (aucun effet sur la simulation) :

- Touche de balle animée en surcouche de la course (`FootballPose.touch`) :
  la botte du pied choisi par la simulation rejoint le côté du ballon au
  moment exact de la touche, puis le relâche. Aussi pendant une réception,
  une protection ou une feinte.
- Gestes : crochet intérieur (clip de Cruyff), crochet extérieur (élastico),
  passement, roulette, feinte de corps (épaule et appui), petit pont (pointe
  du pied).

## Mesures

`tools/measure_dribbles.gd`, graines 7, 21, 99.

Simulation, 240 s par graine, sans enfant :

| | Avant | Après |
|---|---:|---:|
| Gestes de l'IA en un contre un (3 matchs) | 0 | 22 |
| Défenseur mis sur le mauvais pied par un geste | 0 | 17 |
| Geste lu par le défenseur | 0 | 4 |
| Ballon gardé 1,5 s après le geste | — | 16 sur 18 |
| Touches qui changent de pied (moins de 1,2 s d'écart) | pas de pied | 34 sur 46 |
| Ballon devant les pieds 0,3 s après une touche, au trot | 0,56–0,59 m | 0,40–0,47 m |
| Même mesure, en sprint | 0,98–1,09 m | 1,21–1,24 m |
| Passes réussies (3 matchs) | 193 / 219 | 203 / 237 |
| Tirs / buts (3 matchs) | 25 / 2 | 20 / 5 |

Les touches qui gardent le même pied sont surtout des changements de
direction (même pied pour tourner).

Un contre un mis en scène (porteur de l'IA lancé sur un défenseur de l'IA à
3,5 m, 20 essais, niveau 2) : avant, aucun geste ; après, 7 gestes, 8 fois le
défenseur est passé, 9 fois il récupère le ballon.

Affichage, 120 s par graine (match réel à l'écran, enfant inactif) :

| | Avant | Après |
|---|---:|---:|
| Touches de balle vues | 24 | 171 |
| Écart botte–ballon à la touche, moyenne | 21–36 cm | 0,3–1,6 cm |
| Écart botte–ballon à la touche, pire cas | 54 cm | 6,6 cm |
| Pied affiché = pied choisi par la simulation | — | 170 sur 171 |
| Touches successives qui changent de pied (à l'écran, pied le plus proche) | 9 sur 11 | 131 sur 132 |
| Touches non montrées (ballon encore derrière le corps qui tourne) | — | 7 |

Résultats identiques d'une exécution à l'autre (empreintes d'état égales) ;
un instantané pris au milieu d'un geste rejoue le même match.

## Tests

`tests/unit/sim/test_dribbles.gd` (10 tests) : alternance des pieds et ballon
devant le coureur, poussée en sprint plus longue qu'en conduite serrée,
défenseur trompé par un passement, feinte lue de face, défenseur de dos qui ne
lit jamais, petit pont qui passe entre les jambes puis repris, petit pont lu
et arrêté, défenseur qui ne plonge pas pendant la préparation, petit pont de
l'enfant face à un défenseur lancé, rejeu identique après un instantané.
`test_screens.test_dribble_touch_boot_meets_the_ball` vérifie sur le vrai
squelette que la botte prévue est au ballon.

Suite complète : **159 réussis, 0 échec**.

Tests adaptés : `test_view_logic` (la touche est une surcouche de la course,
plus « aucun clip ») ; le test de rejeu échouait sur la graine 17 parce que le
« bon élève » simulé recevait le ballon et n'était presque plus jugé (0,6 s) :
règle de réussite corrigée (voir plus haut). Sur 24 graines, ce bot corrige
l'erreur 23 fois (22 avant le lot). Nouveau test
`test_replay.test_a_replay_starting_on_a_restart_is_played_out`.

## Preuves

- `avant25.jpg` / `apres25.jpg` : planches ralenties (8 situations × 6 moments).
  Dans les situations à geste, la lecture du défenseur est forcée (jamais, ou
  toujours pour « Feinte lue ») pour montrer chaque geste nommé.
- `touche-pied25.jpg` : touche du pied gauche en conduite.
- `crochet25.jpg` : crochet intérieur, défenseur sur le mauvais pied.
- `petit-pont25.jpg` : ballon ressorti derrière le défenseur après le petit pont.
- Vidéo `build/Demarque-toi-dribbles25.avi` (58 s, 960×540, ralenti × 3,
  non versionnée).

## Performance (PC, profil Odin 2 en 1920×1080, graine 7, 10 s)

| | Avant | Après |
|---|---:|---:|
| Images/s | 60,0 | 60,0 |
| 95e centile | 16,68 ms | 16,68 ms |
| Pire image | 16,86 ms | 17,16 ms |
| Pas de simulation | 0,367 ms | 0,411 ms |
| Rendu GPU par image | 2,40 ms | 2,38 ms |
| MatchScreen._process | 2,21 ms | 2,20 ms |
| Appels de dessin | 53 | 53 |

Le pas de simulation coûte 0,04 ms de plus (choix des gestes). Ces chiffres
viennent d'un PC bien plus puissant que l'Odin 2 ; ils ne disent pas si la
console tient 60 i/s.

## Android

APK ARM64 de test `build/android/Demarque-toi-Odin2-dribbles25.apk`
(33,4 Mo), signé v2 et v3 (`apksigner verify`), archive intègre, contient
`dribble_moves.gdc` et les nouveaux réglages. Non installé sur une console.

## Limites

- Les petits ponts restent rares en match (aucun réussi sur les 3 matchs
  mesurés) : il faut un défenseur lancé droit sur le porteur, jambes
  ouvertes. Visible dans les situations mises en scène.
- Les gestes de l'IA sont joués avec les clips existants (Cruyff, élastico,
  passement, roulette) et des poses calculées : pas de capture de mouvement
  dédiée.
- Les touches pendant un demi-tour brusque de l'enfant ne sont pas montrées
  (7 sur 171) tant que le corps affiché n'a pas fini de tourner.
- Toujours pas de textes néerlandais ; validation sur console à faire.

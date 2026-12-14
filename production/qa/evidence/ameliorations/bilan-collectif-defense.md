# Défendre pendant la passe et ressortir du camp

[Avant](press15-before.png) et [après](press15-after.png) sur la même diagonale mise en scène, une seconde après le départ de la passe. [Premier but du match 7](collectif-tir.jpg) extrait de la simulation.

Un joueur attaque la trajectoire, deux partenaires au maximum suivent les courses menaçantes et un joueur garde sa zone. La défense lit le mouvement du ballon et des adversaires. Elle ignore l'identité du destinataire prévu. Les retours qui risquent de traverser le but sont remplacés dans les choix de l'IA par un dégagement latéral. Près de sa ligne, le gardien IA oriente sa première touche de pied vers le terrain. Les tirs sont visés depuis le ballon, avec une vitesse de référence de 16 m/s au lieu de 14.

## Trois matchs IA de quatre minutes avant et après

| Match | Proches par équipe | Trois proches ou plus | Écart moyen | Gardien à moins de 8 m | Passes réussies | Tirs | Buts |
|---|---|---|---|---|---|---|---|
| 7 | 0,81 → 0,97 | 1,1 → 2,9 % | 6,9 → 6,7 m | 100 → 100 % | 74/81 → 62/72 | 6 → 12 | 1 → 2 |
| 21 | 0,82 → 0,86 | 1,7 → 2,2 % | 6,8 → 7,1 m | 100 → 100 % | 81/92 → 76/84 | 6 → 6 | 1 → 1 |
| 99 | 0,94 → 0,85 | 2,6 → 2,1 % | 6,7 → 6,8 m | 100 → 100 % | 64/74 → 69/84 | 7 → 9 | 0 → 0 |

Les trois buts suivent des tirs. Aucun contre son camp dans cet échantillon. Le regroupement augmente sur deux matchs et reste sous le seuil de 8 %. La réussite des passes passe de 88,7 % à 86,3 %. Sur trois matchs de six minutes par niveau, les adversaires réussissent 86/152 passes au niveau 0 et 86/104 au niveau 4.

## Validation

Godot 4.7.2, RTX 4090 Laptop, rendu mobile, 481 images à 60 i/s, 95e centile à 16,71 ms, 62 appels de dessin et 202 000 primitives. Le budget graphique de 120 000 reste à atteindre. APK Android ARM64 de test signé et vérifié. Performances sur appareil à mesurer.

126 tests réussis, aucun échec. Écart pied-ballon mesuré de 3,5 à 3,6 cm sur les trois contacts. La suite mesure les contacts sur une fenêtre maximale de trois minutes de simulation, compare six rencontres par adversaire en championnat et coupe le son global hors tests audio.

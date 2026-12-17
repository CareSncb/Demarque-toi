# Lot 2 — Gestes et rendu mobile

Les gestes suivent désormais la même horloge que le ballon affiché. La pose ajuste le pied de frappe, les appuis et le buste à partir des animations existantes. Les niveaux de détail et le regroupement des ombres de contact réduisent la charge de rendu. La simulation reste inchangée.

## Contrôles sous Godot 4.7.2

90 tests réussis, aucun échec. À la fermeture du banc de tests, Godot signale encore 4 objets et 2 ressources en mémoire.

Sur la trame du contact, le repère du pied se trouve à 3,8 cm de la surface du ballon pour la passe, 3,7 cm pour le contrôle et 3,2 cm pour le tir. Le seuil du test est de 8 cm. Ce relevé ponctuel ne mesure ni toute la chaussure ni le glissement sur la durée du geste.

Trois matchs simulés de quatre minutes donnent les mêmes résultats que lors du lot précédent.

| Graine | Passes réussies | Interceptions | Tacles | Tirs | Buts |
| --- | --- | --- | --- | --- | --- |
| 7 | 70/78 | 3 | 9 | 14 | 4 |
| 21 | 83/89 | 3 | 7 | 5 | 0 |
| 99 | 83/93 | 4 | 5 | 6 | 1 |

Sur PC avec une RTX 4090 Laptop, en qualité moyenne, la scène passe de 175 à 95 appels de dessin et de 306 824 à 55 296 primitives. Sur 8 secondes avec la graine 7, le jeu maintient 60 images/s et la simulation prend 0,425 ms contre 0,475 ms avant.

Les captures avant2 et apres2 comparent la passe, le contrôle, le tir et le tacle. La capture odin-lot2 montre le format paysage sur PC. La signature de l’APK ARM64 est vérifiée. Le confort des commandes et la fluidité sur une AYN Odin 2 physique restent à vérifier.

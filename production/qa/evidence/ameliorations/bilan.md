# Lot 1 — choix de partie et Odin 2

Point de départ ed6e0d6 sur main. Godot 4.7.2 sous Windows, carte RTX 4090 Laptop. Captures et mesures effectuées sur PC. Aucune mesure sur appareil. Les captures avant et après match utilisent la graine 7 et l’option --seconds=6. Les captures Android utilisent --odin=1.

## Tests

83 tests de départ et 5 nouveaux tests réussis, aucun échec. Contrôles supplémentaires sur les options, les 18 clubs, la manette simulée, le pointeur simulé et la restauration du match avec difficulté et assistance. Correction de la collision au coup d’envoi manuel. Godot signale à la fermeture de la suite 8 objets et 3 ressources encore en mémoire.

Trois matchs de quatre minutes IA contre IA. Les chiffres ci-dessous sont identiques avant et après. Les distances concernent les joueurs de champ et le plus proche partenaire. Les gardiens sont mesurés séparément.

| Graine | Joueurs à moins de 4 m par équipe | Écart | Au moins trois autour du ballon | Gardien à moins de 8 m | Passes réussies | Buts |
|---|---:|---:|---:|---:|---:|---:|
| 7 | 0,88 | 6,9 m | 1,7 % | 100 % | 70/78 | 4 |
| 21 | 0,84 | 6,9 m | 3,7 % | 100 % | 83/89 | 0 |
| 99 | 0,75 | 7,4 m | 0,9 % | 100 % | 83/93 | 1 |

## Mesures

Graine 7, huit secondes, synchronisation verticale désactivée. Les mesures après modification ont utilisé le pilote audio Dummy à la suite d’un arrêt du processus lors de la première capture. Le son reste à vérifier sur appareil.

| Format sur PC | Images/s | Simulation | 10 animations | Appels de dessin | Primitives |
|---|---:|---:|---:|---:|---:|
| Avant | 60 | 0,387 ms | 0,35 ms | 175 | 306 844 |
| Après, format iPhone | 60 | 0,475 ms | 0,36 ms | 175 | 306 824 |
| Après, format Odin | 60 | 0,386 ms | 0,35 ms | 170 | 312 980 |

Le budget graphique reste dépassé. La refonte du terrain, des personnages et des animations reste à réaliser.

## Android

APK debug ARM64 exporté, signature v2 et v3 vérifiée par apksigner. L’outil aapt2 indique une référence résiduelle à themed_icon.xml. Le journal Godot confirme que son contenu a été intégré dans icon.xml. L’archive contient les données des clubs, le masque monochrome et les commandes de manette. Sur la console, vérifier le lancement, la saisie du prénom, les deux sticks, les boutons, un défi, le son et la reprise après mise en veille. Aucun appareil Odin détecté pendant la vérification.

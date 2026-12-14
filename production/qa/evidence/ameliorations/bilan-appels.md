# Lot 6 — Courses sans ballon

Les joueurs démarrent pendant le trajet de la première passe. Un partenaire peu pressé peut attendre jusqu’à 1,12 seconde. Il vise la course si la ligne de passe est libre. L’enfant conserve ses commandes. Le coach reconnaît le dédoublement quand le joueur parti derrière dépasse le point prévu de réception du partenaire par l’extérieur. Le contre-appel exige un recul d’au moins 55 cm puis un gain de 70 cm par rapport au départ. Le ballon doit être reçu du partenaire prévu dans le temps imparti.

## Six matchs de six minutes

Même protocole que le lot 4, deux équipes pilotées par la simulation. Les passes concernent les adversaires. Les courses terminées par une réception comptent pour les deux équipes.

| Niveau | Graine | Dédoublements | Appels et contre-appels |
| --- | --- | --- | --- |
| Débutant | 7 | 0 | 0 |
| Débutant | 21 | 1 | 0 |
| Débutant | 99 | 2 | 3 |
| Expert | 7 | 1 | 3 |
| Expert | 21 | 1 | 1 |
| Expert | 99 | 0 | 1 |

Cinq dédoublements et huit contre-appels contre un et zéro au lot 4. La reconnaissance des trajectoires a aussi changé. Les résultats restent variables et une partie peut ne présenter aucun des deux gestes. Les adversaires réussissent 95 passes sur 140 en débutant (67,9 %) et 121 sur 145 en expert (83,4 %).

## Contrôle du placement à dix en intermédiaire

Trois matchs de quatre minutes. Les résultats de référence du lot 4 précèdent ceux du lot 6.

| Graine | Passes réussies | Regroupement | Espacement | Ballon immobile | Tirs |
| --- | --- | --- | --- | --- | --- |
| 7 | 45/72 → 41/61 | 0,9 → 1,9 % | 6,8 → 6,7 m | 23 → 17 % | 9 → 16 |
| 21 | 53/72 → 44/56 | 2,5 → 1,9 % | 6,8 → 6,7 m | 18 → 18 % | 11 → 12 |
| 99 | 50/65 → 51/63 | 1,0 → 2,6 % | 6,5 → 6,4 m | 16 → 15 % | 13 → 11 |

Les gardiens sont restés dans leur zone pendant 100 % des relevés. Le nombre de passes baisse. Les seuils de cohérence restent respectés.

## Vérification

101 tests réussis, dont le contrôle des deux directions de jeu et le replay pendant une course. Godot signale un avertissement de taille des boutons dans le banc de tests. Les captures en mode assisté montrent les réceptions, avec les ressources existantes du jeu. Pour les reproduire, utiliser le rôle FWD avec --until=combination et --after=0.1. La graine 21 avec --pattern=overlap donne le dédoublement à 29,97 s. La graine 12 avec --pattern=double_run donne le contre-appel à 53,33 s.

Sur PC avec une RTX 4090 Laptop, graine 7, huit secondes en qualité moyenne, 60 images/s, 45 appels de dessin et 68 998 primitives. La simulation prend en moyenne 0,341 ms par étape. APK de débogage ARM64 signé et vérifié. Aucun essai physique sur Odin 2 ou iPhone.

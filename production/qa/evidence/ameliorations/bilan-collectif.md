# Lot 4 — Jeu collectif

Les profils des dix joueurs modulent la lecture, la réaction, la précision, le risque, l’endurance et le pied préféré. Le champ de vision limite les choix de passe, avec un coup d’œil avant la réception. Le placement défensif continue de connaître la position du ballon. Les exercices C1, C2, A1, D2, R1, P1 et P2 utilisent les sept schémas de jeu. Le coach peut féliciter l’enfant après une action collective.

## Six matchs de six minutes

Godot 4.7.2, graines 7, 21 et 99. Le test test_team_play_six_minutes compte les passes réussies de l’équipe adverse et les types de combinaison des deux équipes.

| Niveau | Passes réussies | Graine 7 | Graine 21 | Graine 99 |
| --- | --- | --- | --- | --- |
| Débutant | 86 sur 141 (61 %) | 6 types | 5 types | 5 types |
| Expert | 99 sur 123 (80,5 %) | 5 types | 5 types | 4 types |

Le seuil de trois types est franchi dans chaque match. Le jeu reconnaît les enchaînements offensifs à la réception et les pressings selon la proximité du défenseur et de sa couverture. Il ne faut pas interpréter chaque pressing comme une récupération réussie. Sur cet échantillon, aucun appel / contre-appel ne s’est terminé par une réception comptabilisée. Le dédoublement a été relevé une fois. Les deux captures montrent une passe au troisième joueur avec les ressources existantes du projet.

## Comparaison de trois matchs de quatre minutes

Même réglage intermédiaire, avec puis sans les nouveaux profils et règles collectives. Les deux équipes sont pilotées par la simulation. Les colonnes indiquent les résultats avant puis après activation.

| Graine | Passes réussies | Regroupement | Espacement | Remises en jeu | Tirs |
| --- | --- | --- | --- | --- | --- |
| 7 | 57/75 → 45/72 | 2,5 → 0,9 % | 6,6 → 6,8 m | 17 → 18 | 13 → 9 |
| 21 | 82/90 → 53/72 | 1,5 → 2,5 % | 7,0 → 6,8 m | 16 → 23 | 10 → 11 |
| 99 | 90/99 → 50/65 | 1,8 → 1,0 % | 7,1 → 6,5 m | 14 → 18 | 7 → 13 |

Les gardiens restent dans leur zone au moins 99 % du temps mesuré. Les phases de ballon immobile augmentent, jusqu’à 23 % sur la graine 7. Le seuil du test est de 25 %.

## Vérifications

96 tests réussis en suite complète. Après correction du bouton de protection, les sept tests d’écran ont réussi, dont un nouveau test de non-chevauchement. Godot signale deux objets et une ressource en mémoire à la fermeture de la suite complète.

Sur une RTX 4090 Laptop, pendant huit secondes sur la graine 7, 60 images/s, 93 appels de dessin, 55 174 primitives et 0,418 ms par étape de simulation. APK Android ARM64 de débogage signé et vérifié. Les performances sur Odin 2 et iPhone restent à mesurer.

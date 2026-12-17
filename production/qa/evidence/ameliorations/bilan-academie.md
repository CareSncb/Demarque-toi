# Lot 5 — Académie du soleil

Les captures collectif7 et collectif21 du lot précédent se comparent à soleil7 et soleil21. Même attaquant, même graine et même instant après la première combinaison. Les captures tir5, visage5 et but5 montrent une frappe, un contrôle et le premier but. La capture odin5 utilise le format paysage de la console sur PC.

La pelouse utilise un shader avec bandes de tonte, grain, usure et lignes adoucies. Les bancs, spectateurs, barrières, filets pare-ballons, arbres et fanions forment un seul maillage statique. Les maillots ont des numéros contrastés, les visages des traits accentués. La caméra suit le porteur et l’enfant. La frappe, le tacle, le but et les trophées disposent d’effets distincts. Le ralenti du but modifie la vitesse de présentation du match en direct. Les règles et le pas fixe restent inchangés.

## Mesures

Godot 4.7.2, RTX 4090 Laptop, qualité moyenne, graine 7, huit secondes. Les valeurs sont des mesures PC.

| Mesure | Avant | Après |
| --- | --- | --- |
| Images par seconde | 60 | 60 |
| Appels de dessin | 93 | 45 |
| Primitives | 55 174 | 68 998 |
| Mémoire vidéo | 81 Mo | 81 Mo |
| Simulation par étape | 0,418 ms | 0,412 ms |

Les trois matchs de quatre minutes des graines 7, 21 et 99 reproduisent les résultats de référence sans niveau forcé. Passes réussies 70/78, 83/89 et 83/93. Regroupement 1,7 %, 3,7 % et 0,9 %. Les six matchs par niveau restent dans les seuils du lot 4.

## Validation

Le premier passage global a compté 99 succès mais un test avait chargé une version antérieure des commandes. Les 22 tests de la vue ont été rejoués dans un processus neuf, tous réussis sans erreur de script. Avec les 77 tests hors vue, cela représente 99 tests distincts. Le cadrage aux quatre coins, le retour à vitesse normale, le filet et la transparence des boutons sont couverts. Godot signale encore des ressources en mémoire à la fermeture des processus de test.

L’APK de débogage contient le moteur ARM64, les deux nouveaux scripts compilés et les réglages attendus. Signature et intégrité ZIP vérifiées. Ni la console réelle ni un iPhone n’ont servi aux mesures. Le profil de qualité élevé et les confettis en fin de saison restent à vérifier visuellement sur appareil.

# Duels, gardiens et profil mobile

[Arrêts avant](avant16.jpg) · [Arrêts après](apres16.jpg) · [Épaule contre épaule](duel16.jpg)

Les quatre tirs et la course croisée sont des situations mises en scène dans Godot. Les prises, déviations et impulsions sont calculées par la simulation. Les deux adversaires ont échangé 2,49 m/s chacun en sens opposés sur l'axe du choc. Les contacts glissants ne déclenchent pas une seconde impulsion. Les défenseurs gardent une posture décalée, les gardiens descendent sur les balles basses et replient la jambe au relevé. L'affichage rejoint les gants uniquement sur un arrêt validé.

## Trois matchs IA de quatre minutes avant et après

| Match | Proches par équipe | Trois proches ou plus | Écart moyen | Gardien à moins de 8 m | Passes réussies | Tirs | Buts |
|---|---|---|---|---|---|---|---|
| 7 | 0,97 → 0,98 | 2,9 → 3,4 % | 6,7 → 6,7 m | 100 → 100 % | 62/72 → 74/78 | 12 → 12 | 2 → 2 |
| 21 | 0,86 → 1,08 | 2,2 → 2,8 % | 7,1 → 6,5 m | 100 → 100 % | 76/84 → 51/66 | 6 → 12 | 1 → 1 |
| 99 | 0,85 → 1,04 | 2,1 → 3,2 % | 6,8 → 6,5 m | 100 → 100 % | 69/84 → 53/65 | 9 → 4 | 0 → 0 |

Les regroupements augmentent légèrement sur les trois matchs et restent sous le seuil de 8 %. Les trois buts suivent une frappe adverse.

## Vérification

Godot 4.7.2 sous Windows, rendu mobile, RTX 4090 Laptop. Sur 481 images avec la graine 7 en qualité moyenne, le nombre de primitives passe de 202 000 à 114 090 et les appels de dessin de 62 à 65. Fréquence moyenne de 60 images/s et 95e centile de 16,69 ms. Les ombres du stade utilisent une géométrie simplifiée. Le public et les arbres distants ont moins de détails. Ces mesures sur PC ne préjugent pas des performances sur console.

129 tests réussis. Après le dernier ajustement visuel de préparation au choc, les 31 tests d'écran et d'audio ont été rejoués avec succès. Signature et intégrité de l'APK de test ARM64 contrôlées. Aucune console détectée via ADB pour valider la latence, les performances et la chauffe en jeu prolongé.

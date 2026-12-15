# Fluidité en match

Le joueur commandé au stick avance visuellement pendant la fraction de pas restante entre deux calculs à 30 Hz. Le ballon tenu au pied suit le même décalage. Le déplacement réel et les données de replay restent inchangés. Sur une course contrôlée à 4 m/s, chacune des 90 images mesurées après 30 images de démarrage avance de 6,67 cm à 60 images/s. Le dernier bruit de pas se libère lorsque le banc de test laisse finir la lecture avant de quitter.

## Rendu

[Résolution native](scale18-0.png) · [3D à 80 %](scale18-2.png)

En mode Odin, la 3D passe de 100 % à 90 % puis à 80 % en cas de surcharge graphique prolongée. L'interface reste à la résolution de l'écran. Les seuils de test ont été temporairement abaissés en mémoire pour reproduire une surcharge. Les deux baisses, les deux remontées et le retour à l'échelle initiale en quittant le match ont été observés dans Godot. En l'absence de mesure GPU exploitable, aucune baisse n'est déclenchée.

Essai PC sous Windows, Godot 4.7.2, RTX 4090 Laptop, moteur mobile, interface Odin en 1920 × 1080 vérifiée, graine 7. Le réglage de synchronisation verticale propre à Windows fait passer le débit de 12,9 à 60 images/s. Après modification, 601 images en dix secondes et 16,68 ms au 95e centile. La limite de 60 images/s est conservée. Le réglage Windows ne s'applique pas à Android. Aucune Odin 2 détectée par ADB, donc la cadence et la chauffe en jeu prolongé restent à mesurer sur console.

## Validation

133 tests réussis, aucun échec. Comparaison avant et après identique sur les trois matchs IA de quatre minutes. Les gardiens restent à moins de 8 m dans 100 % des observations.

| Match | Proches par équipe | Trois proches ou plus | Écart moyen | Passes réussies | Tirs | Buts |
|---|---|---|---|---|---|---|
| 7 | 0,98 | 3,4 % | 6,7 m | 74/78 | 12 | 2 |
| 21 | 1,08 | 2,8 % | 6,5 m | 51/66 | 12 | 1 |
| 99 | 1,04 | 3,2 % | 6,5 m | 53/65 | 4 | 0 |

L'APK Android de test ARM64 est signé et vérifié. Il contient le script compilé de résolution adaptative, les réglages attendus et les 67 répliques françaises.

# Ballon, engagement et anticipation

Le roulement suit le déplacement du ballon affiché, à raison d’un radian par rayon parcouru au sol. En vol, la rotation est une approximation visuelle. Les corrections de position importantes ne font pas tourner le ballon.

Après le but, 0,8 s de célébration précèdent une coupe vers la formation d’engagement. Les dix joueurs gardent leur place pendant deux secondes. L’équipe qui a encaissé engage par une passe. Les défenseurs anticipent les appels sur 0,24 s avec une avance maximale de 1,05 m.

## Vérification sous Godot 4.7.2

- 110 tests réussis, aucun échec. Avertissements de taille des commandes tactiles et, à la fermeture de la suite, sept instances et trois ressources encore en mémoire.
- Matchs de quatre minutes, graines 7, 21 et 99. Respectivement 66 passes réussies sur 80, 57 sur 68 et 78 sur 88. Espacement moyen de 7,0 à 7,1 m. Cinq buts au total.
- Captures du moteur, graine 7, caméra de démonstration. Premier but à 76,23 s. Aucune ressource externe ajoutée.
- RTX 4090 Laptop, 481 images, 60 i/s et p95 de 16,68 ms. Simulation à 0,467 ms par pas. APK de débogage ARM64 signé et archive contrôlée. Console physique non testée.

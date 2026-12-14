# Gardiens, déplacements et accueil

Les gardiens lisent la trajectoire avant de s’engager et sortent sur les attaquants isolés. La hauteur du ballon et le côté de la frappe influencent la détente. Une prise sécurisée empêche les tacles et permet une relance courte à la main. Le relâchement sur le côté laisse une seconde chance aux attaquants.

Les joueurs de champ orientent leur corps vers le passeur, lèvent le bras à la demande du ballon, se replient au marquage et peuvent attaquer le second poteau. Les deux équipes utilisent ces comportements.

Le menu regroupe le choix des équipes, du niveau, du mode et du poste. L’affiche est une capture du jeu. Les pictogrammes sont dessinés en GDScript.

## Contrôles sous Godot 4.7.2

- 114 tests réussis, deux avertissements de taille dans le test des commandes tactiles. Navigation à la manette simulée. Accueil vérifié en portrait et au format Odin.
- Graines 7, 21 et 99 pendant quatre minutes chacune. 20 tirs, 12 arrêts consignés et 4 buts. Espacement moyen entre partenaires de 6,8 à 7,3 m.
- Quatre tirs de contrôle mis en scène dans le moteur. Détente 0,27 s avant la prise basse et 0,23 s avant la parade haute. Deuxième arrêt après interception de la relance. Rendu refait après ajustement final du suivi des gants.
- 60 images/s sur RTX 4090 Laptop, p95 de 16,68 ms, simulation à 0,487 ms par pas. APK ARM64 de débogage signé et contrôlé. Pas de test physique Odin 2.

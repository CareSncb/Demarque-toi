# Relance sous pression

Après une prise du gardien, les milieux prennent la largeur, le défenseur propose une diagonale et l’attaquant donne de la profondeur. Le gardien IA vérifie la trajectoire prévue et la disponibilité du destinataire, même après un appel. Après 2,45 s sans solution courte, il cherche un dégagement vers l’aile la moins exposée à sa prochaine décision.

## Vérification dans Godot 4.7.2

- 116 tests réussis, deux avertissements de taille des commandes tactiles. Les tests ajoutés couvrent les deux camps, la temporisation, le dégagement et la restauration du match.
- Sur la prise de balle de la vidéo précédente, la passe à la main part à 6,03 s et arrive au joueur 8 à 7,17 s. Dans la variante avec trois adversaires placés sur les lignes de passe, le gardien dégage à 6,97 s. Captures issues du moteur sans nouvel asset.
- Trois matchs de quatre minutes, graines 7, 21 et 99. Toutes phases confondues, 73 passes sur 82, 79 sur 91 et 61 sur 75 ont trouvé un partenaire.
- PC RTX 4090 Laptop, 60 images/s sur 481 images et 0,393 ms par pas de simulation. APK de débogage ARM64 signé et archive contrôlée. Pas de test physique Odin 2.

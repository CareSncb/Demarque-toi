# Visages, tenues et course

[Avant](before17.jpg) · [Après](after17.jpg) · [Course](course17.jpg)

Les gros plans sont mis en scène dans Godot avec les modèles du match. Les joueurs gardent un style illustré. Les paupières se ferment indépendamment, les yeux et les sourcils varient entre coéquipiers. Le relief des joues, les ombres, la coiffure et les proportions de la tête ont été retravaillés. Une texture partagée porte les dix chiffres des maillots. Les cols, les coutures et les écussons originaux utilisent le matériau existant. Les bras accompagnent la foulée, le buste se penche au démarrage et se redresse au freinage.

## Contrôles

131 tests réussis, puis 33 tests d'écran et d'audio rejoués après les retouches des tempes et des manches. APK Android ARM64 de test signé et contrôlé. Pas de console détectée via ADB.

Les trois simulations de quatre minutes donnent les mêmes résultats avant et après. Les gardiens restent à moins de 8 m dans 100 % des observations.

| Match | Proches par équipe | Trois proches ou plus | Écart moyen | Passes réussies | Tirs | Buts |
|---|---|---|---|---|---|---|
| 7 | 0,98 | 3,4 % | 6,7 m | 74/78 | 12 | 2 |
| 21 | 1,08 | 2,8 % | 6,5 m | 51/66 | 12 | 1 |
| 99 | 1,04 | 3,2 % | 6,5 m | 53/65 | 4 | 0 |

## Performances

Godot 4.7.2, RTX 4090 Laptop, moteur mobile. Le profil moyen passe de 114 090 à 113 936 primitives et reste à 65 appels de dessin. La mémoire vidéo mesurée passe de 119 à 123 Mo. Les mesures PC avec synchronisation verticale ont varié de 12,8 à 60 images/s. Le ralentissement s'est répété sans enregistrement. Sans synchronisation verticale, le même test a atteint 60 images/s. Un essai en mode Odin a signalé une ressource encore utilisée à la fermeture. Le journal détaillé d'un autre essai indique une erreur de chargement de ReShade sur PC. Aucun lien causal établi. Aucun réglage système ou de synchronisation de la console modifié.

Profil Odin sur PC sans synchronisation verticale, image vérifiée à 1920 × 1080, 601 images en dix secondes à 60 images/s. Le 95e centile atteint 16,69 ms. Les performances sur une Odin 2 physique restent à mesurer.

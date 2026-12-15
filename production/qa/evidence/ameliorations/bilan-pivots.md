# Transitions de course

Le transfert de poids se fait sur 160 ms pour une variation de vitesse maximale. La rotation est limitée à 10,5 rad/s hors geste dirigé. La position reste celle de la simulation. Les appuis se libèrent quand la foulée précédente s’oppose au déplacement.

## Mesures sur les douze premières images après un changement instantané à 5,2 m/s

Déplacement maximal en cm entre deux images à 60 Hz en coordonnées terrain, déplacement du joueur inclus. Chaque case donne la mesure avant puis après. Les [captures avant](avant20.jpg) et [après](apres20.jpg) suivent le même ordre.

| Mouvement | Pied | Main | Tête |
|---|---:|---:|---:|
| Arrêt | 24,6 → 9,3 | 23,5 → 20,1 | 36,1 → 5,4 |
| Départ | 40,8 → 22,5 | 57,6 → 24,0 | 42,8 → 13,1 |
| Demi-tour | 21,7 → 19,0 | 33,4 → 24,4 | 36,4 → 16,4 |
| Quart de tour | 26,2 → 14,9 | 22,3 → 20,5 | 20,0 → 15,1 |

135 tests réussis, dont les transitions à 30 et 60 Hz. Statistiques inchangées sur les graines 7, 21 et 99. APK ARM64 signé, archive et scripts modifiés vérifiés.

Deux mesures PC de 10 s en profil Odin à 1080p donnent 60 i/s et 16,68 ms au 95e centile. La première signale une ressource encore utilisée à la fermeture. Le second essai en mode détaillé ne reproduit pas ce signalement et relève un échec de chargement de ReShade sur le PC. Pas de mesure sur console.

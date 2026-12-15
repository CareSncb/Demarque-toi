# Contrôles et reprises de volée

Le rendu mesure la vitesse d’arrivée sur les deux positions précédant le contact. Le pied se retire davantage sur une passe rapide. La hauteur de la reprise détermine le recul du pied et le point de contact du ballon. La simulation reste inchangée.

## Vérification dans Godot à 60 Hz

[Avant](avant22.jpg) et [après](apres22.jpg), de haut en bas, contrôle, interception, reprise enroulée à 26 cm et reprise puissante à 49 cm. Les mesures portent sur la composante horizontale de la vitesse affichée en m/s, juste avant puis juste après le contact, sur des trajectoires imposées.

| Geste | Avant | Après |
|---|---:|---:|
| Contrôle | −6,45 → −0,90 | −6 → −1,01 |
| Interception | −6,31 → −1,05 | −6 → −1,01 |
| Reprise enroulée | −0,22 → 21,33 | −4 → 16 |
| Reprise puissante | +0,98 → 23,32 | −4 → 16 |

Pour la vidéo au ralenti, les deux passes arrivent à 3 et 10 m/s pour illustrer la différence d’amorti. Les tests couvrent les deux pieds à 30 et 60 Hz.

137 tests réussis. Statistiques inchangées pour les graines 7, 21 et 99. APK ARM64 de test signé et contrôlé. Profil Odin 2 sur PC à 1080p, 60 i/s sur 601 images, 16,68 ms au 95e centile. Aucune console connectée.

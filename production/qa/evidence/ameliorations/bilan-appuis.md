# Appuis et course

Le bassin suit les deux appuis du cycle. La durée de contact dépend de la distance parcourue et de la portée de la jambe. Les bras suivent la jambe opposée en course. En défense latérale ils restent écartés pour l’équilibre.

## Contrôle dans Godot 4.7.2

Quatre séquences de 150 images à 60 Hz. Écart horizontal maximal de la pointe par rapport à sa première position en appui après 15 images de stabilisation. La fenêtre suit l’appui animé, auparavant fixe à 31 % du cycle, désormais environ 21 % en sprint. Ces chiffres décrivent le squelette en déplacement contrôlé, sans collision ni frappe.

| Mouvement | Avant | Après |
|---|---:|---:|
| Marche à 1 m/s | 26,7 mm | < 1 mm |
| Sprint à 5,2 m/s | 111,4 mm | < 1 mm |
| Virage à 4 m/s | 84,5 mm | < 1 mm |
| Défense latérale à 2,4 m/s | 4 mm | < 1 mm |

En sprint, les bras et jambes opposés avancent ensemble sur 145 images sur 150 contre 97 auparavant. Les planches [avant](avant19.jpg) et [après](apres19.jpg) suivent cet ordre de haut en bas. Le cadrage après est élargi pour inclure les chaussures.

134 tests réussis, dont le contrôle à 30 et 60 Hz. Pour les graines 7, 21 et 99, les statistiques de simulation restent identiques au lot précédent avec 2, 1 et 0 buts.

Sur PC en profil Odin 2, 601 images en 1080p à 60 i/s, 95e centile à 16,68 ms, 53 appels de dessin. Aucun appareil connecté. APK de test ARM64 signé et archive vérifiée.

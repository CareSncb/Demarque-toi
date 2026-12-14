# Appuis et récupération du ballon

B sur manette, E au clavier ou Tacle au toucher. La demande reste active 0,58 s à moins de 2,6 m du ballon libre ou du porteur adverse. Le joueur se rapproche et tente un tacle debout à moins de 1,1 m. Une direction opposée annule la demande. Les chances de réussite et la récupération de 1,6 s sont inchangées.

Le squelette existant reçoit des corrections procédurales du talon, des bras, du pied d’appui et de la reprise après frappe. Captures issues de duels mis en scène dans Godot 4.7.2. Aucun nouvel asset externe.

## Contrôles

- Suite de 107 tests, 106 réussites et un échec tactile pendant les modifications. Après rechargement, les 16 tests de vue passent, y compris le déclenchement tactile. Test de récupération et restauration du match réussi.
- Trois matchs de quatre minutes avec les graines 7, 21 et 99. Respectivement 9, 7 et 5 tacles gagnés. Écart pied et surface du ballon de 3,4 cm au tir échantillonné.
- PC RTX 4090 Laptop, 481 images, 60 i/s, p95 de 16,68 ms et 47 appels de dessin. APK de débogage ARM64 signé et archive contrôlée. Pas de mesure sur Odin 2 physique.

# Lot 8 — Duels et frappes

## Commandes

Près du défenseur, pousser le stick et appuyer sur B ou FEINTE. Face au défenseur, le joueur effectue un passement de jambe. Si le défenseur vient de côté, il tente une roulette. À faible vitesse, la commande protège le ballon. Un changement rapide de direction au stick donne un double contact, ou un crochet arrière si on repart en sens inverse.

X ou TIR sélectionne automatiquement le mouvement. Une frappe en angle utilise le geste enroulé. Dans l’axe, le tir est placé à courte distance et à basse vitesse, puissant à partir de 5 m ou 2,3 m/s. La sélection est visuelle. Elle ne modifie pas les chances de marquer ni la courbure physique du ballon.

## Contrôles sous Godot 4.7.2

106 tests réussis, dont le choix des gestes, les trajectoires en replay et le calendrier des frappes. Au contact, l’écart mesuré entre le repère du pied et la surface du ballon est de 3,4 cm pour le tir échantillonné. Ce test ponctuel ne garantit pas des appuis parfaits à chaque image. Godot indique une ressource encore utilisée à la fermeture.

Les matchs de référence de quatre minutes sur les graines 7, 21 et 99 reproduisent les résultats du lot précédent. Les taux de regroupement sont de 1,7 %, 3,7 % et 0,9 %. Les trois équipes de référence à domicile et leurs adversaires cumulent respectivement 70 passes réussies sur 78, 83 sur 89 et 83 sur 93. Les six matchs de six minutes par niveau conservent 95/140 et 121/145 passes adverses réussies.

Sur PC avec une RTX 4090 Laptop en qualité moyenne sur huit secondes, 60 images/s, 47 appels de dessin et 69 120 primitives. Aucun essai sur console physique ou iPhone. APK de débogage ARM64 signé et vérifié.

Les quatre gros plans sont tirés de duels et de frappes mis en scène dans Godot pour visualiser le geste. La capture odin8 vient du premier tir d’un match en format paysage, graine 7 à 11,9 secondes.

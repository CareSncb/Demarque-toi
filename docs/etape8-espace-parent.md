# Étape 8 — Espace parent / coach

## Ce qui est fait

### L'entrée et le code PIN (`src/parent/parent_gate.gd`, `src/ui/pin_screen.gd`, `src/ui/pin_pad.gd`)
- **Un bouton discret « Espace parent »** sous les boutons de l'enfant, sur l'accueil.
- **Un code à 4 chiffres**, 0000 au départ, tapé sur un grand clavier.
  - Le code n'est **jamais gardé en clair** : seulement une empreinte SHA-256 avec un sel tiré au
    hasard, dans `user://parent.json`.
  - Un code faux dit combien d'essais il reste. Après **5 codes faux**, le clavier est bloqué
    **30 secondes**, même si on relance le jeu (`max_failures`, `lock_seconds`).
  - Tant que le code est 0000, l'écran du code et le Bilan demandent de le changer : 0000 n'est
    pas une vraie protection.
- **Changer le code** : onglet « Code », taper le nouveau code deux fois.

### L'espace parent (`src/ui/parent_screen.gd`), 5 onglets
- **Bilan**
  - un **bilan automatique** écrit à partir des vrais matchs (voir plus bas) ;
  - le **score tactique moyen** sur les 6 axes, avec les **points forts** (75 ou plus) et les
    **points faibles** (55 ou moins) ;
  - le **temps bien placé dans chaque situation** (notre défenseur a le ballon, un copain attaque,
    contre-attaque, on vient de perdre le ballon, l'adversaire attaque, ballon libre) ;
  - les **réactions** quand le ballon change d'équipe : combien de fois à temps, et le temps moyen ;
  - l'**évolution semaine après semaine** (courbe et lignes).
- **Cartes**
  - la **carte de chaleur** : où l'enfant a passé son temps ;
  - la **carte des erreurs** : un point par erreur, de la couleur de son niveau ;
  - les **zones à travailler** (le terrain coupé en 3 × 3).
  - Les deux cartes sont toujours tournées pour que l'équipe attaque vers la droite, même après la
    mi-temps (le côté gauche reste en haut).
- **Erreurs**
  - le nombre d'erreurs de placement et de mauvais choix avec le ballon, et les plus fréquentes ;
  - la liste des erreurs, la plus récente d'abord ;
  - **chaque erreur s'ouvre** : la position de l'enfant, de ses coéquipiers et des adversaires au
    moment de l'erreur, la place conseillée (ou le copain libre), la flèche, le niveau, la
    situation et l'explication que l'enfant a reçue ;
  - **« Revoir en 3D »** quand la vidéo de ce moment est encore gardée sur le téléphone (les 12
    dernières erreurs importantes, comme le mode « Mes erreurs »). On revient ensuite dans l'espace
    parent, sur l'onglet Erreurs.
- **Matchs** : les 15 derniers matchs ; chacun s'ouvre sur ses statistiques détaillées (passes,
  contrôles, dribbles, tirs, interceptions, récupérations, tacles, appels, bons déplacements,
  erreurs par niveau, mauvais choix, situations rejouées), son score tactique et ses erreurs.
- **Code** : changer le code.

### Le bilan automatique (`src/parent/parent_report.gd`, `data/parent.json`)
Il est construit uniquement à partir de l'historique des matchs. Une partie sans assez de données
est simplement laissée de côté.
- **Il faut au moins 2 matchs.** Avant, le bilan le dit simplement.
- **Ce que l'enfant comprend bien et ce qu'il doit travailler** :
  - d'abord par familles de situations : toutes les situations d'attaque bien jouées donnent « les
    déplacements offensifs », toutes celles de défense mal jouées donnent « son travail défensif » ;
  - puis situation par situation (au moins 20 s observées) ;
  - sinon avec les axes du score tactique.
  - Quand rien n'est vraiment faible, il nomme quand même ce qui est derrière (moins de 70 % du temps
    bien placé), sans jamais dire à la fois qu'une chose est forte et faible.
- **Les réactions** après une perte ou une récupération du ballon (au moins 3 observées).
- **La zone** où les erreurs se regroupent (au moins 2 erreurs, et 30 % des erreurs).
- **L'erreur la plus fréquente**, de placement et avec le ballon.
- **La tendance** sur les semaines : monte, baisse ou stable (5 points d'écart).
- **Les situations rejouées** et corrigées après une erreur.

Exemple, sur 8 vrais matchs de 3 minutes :
> Ton enfant comprend bien le démarquage quand notre défenseur a le ballon et les solutions offertes
> à un copain qui attaque, mais doit encore progresser dans son travail défensif.
> Après une perte de balle, ton enfant revient vite défendre (12 fois sur 20 à temps).
> Les erreurs de placement arrivent surtout au milieu du terrain, dans l'axe.
> Erreur de placement la plus fréquente : « Suis ton adversaire ! » (8 fois).
> Le score tactique monte : de 70 à 86 sur 4 semaines.

### Les erreurs gardées avec la position de chacun (`src/stats/match_statistics.gd`)
- Chaque erreur de l'historique garde maintenant :
  - la place conseillée ;
  - le sens d'attaque de l'équipe ;
  - la position des 10 joueurs et du ballon, arrondie à 10 cm.
- Ça fait environ 1,3 Ko par erreur. 100 matchs avec 5 erreurs chacun font donc environ 650 Ko.
- Les matchs enregistrés avant cette étape n'ont pas ces positions : leur erreur s'affiche sans
  dessin, avec une phrase qui l'explique.
- **Correction** : la carte de chaleur de l'étape 6 ne retournait que la longueur du terrain après
  la mi-temps. Les côtés gauche et droit s'inversaient. Elle tourne maintenant le terrain en entier.

## Tests
- **4 nouveaux tests** (`tests/unit/parent/test_parent_area.gd`), 79 tests en tout, tous passent :
  - **le code** :
    - 0000 ouvre au départ ;
    - un code faux n'ouvre pas et dit combien d'essais il reste ;
    - après 5 codes faux le clavier est bloqué, même après une relance, puis se rouvre ;
    - le changement de code marche, le nouveau code n'est pas écrit en clair, et 0000 n'ouvre plus ;
  - **le bilan** :
    - la phrase exacte de l'exemple du cahier des charges ;
    - les moyennes qui ignorent les axes non mesurés ;
    - la réaction tardive, la zone, l'erreur la plus fréquente, la semaine d'un dimanche, la
      tendance, les situations rejouées ;
    - une erreur vue après la mi-temps est bien retournée ;
  - **un vrai match** : une erreur garde les 10 joueurs, l'enfant, la place conseillée et le sens
    d'attaque, en moins de 1 200 caractères ;
  - **les écrans** :
    - un code faux puis 0000 ;
    - les 5 onglets ;
    - une erreur avec et une sans vidéo gardée, et « Revoir en 3D » qui demande le bon moment ;
    - le détail d'un match ;
    - le changement de code, avec deux codes différents puis deux codes identiques.
- **Captures** dans `production/qa/evidence/step8/` :
  - accueil, code PIN, code faux ;
  - Bilan (3 captures), Cartes (2), Erreurs, une erreur ;
  - Matchs, détail d'un match, Code ;
  - une erreur avec « Revoir en 3D », et le replay 3D ouvert depuis l'espace parent.
- **Les données des captures** viennent de `tools/parent_demo.gd`. L'outil joue 8 vrais matchs de
  3 minutes sans affichage : l'enfant suit le plan de l'équipe de plus en plus souvent, et reste
  immobile le reste du temps. **Seules les dates sont reculées** (une semaine par paire de matchs),
  pour montrer l'évolution par semaine. Un 9e match a été joué en vrai jusqu'à une carte du coach,
  puis quitté, pour avoir une erreur avec sa vidéo.
- **Performance sur le PC** : toujours 60 images par seconde, 0,39 ms par pas de simulation.

## Problèmes restants
- **Revenir d'un replay 3D ne redemande pas le code.** C'est l'adulte qui l'a lancé depuis l'espace
  parent. Mais si l'enfant prend le téléphone pendant le replay, il retombe dans l'espace parent.
- **Un adulte qui oublie son code ne peut plus entrer.** Il n'y a pas encore de réinitialisation
  (désinstaller le jeu efface tout). À décider : une question de secours, ou un code de secours.
- **Les seuils du bilan sont à régler** avec de vrais matchs de ton enfant (`data/parent.json`).
- **Le bilan dit « ton enfant »** : le jeu ne connaît pas encore le prénom de l'enfant côté parent.
  On peut l'ajouter facilement, puisque le prénom est dans le profil.
- **Les arguments de capture `--screen=parent` ouvrent l'espace sans code.** Ils ne servent qu'aux
  captures sur PC : on ne peut pas les passer à l'app sur iPhone.
- **Toujours pas d'essai sur iPhone ni de voix** : c'est l'étape 9.

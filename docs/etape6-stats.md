# Étape 6 — Statistiques, score tactique et historique

## Ce qui est fait

### Les statistiques de chaque match (`src/stats/match_statistics.gd`)
Tout vient de ce qui s'est vraiment passé : le journal d'événements de la simulation et ce que
le coach a observé. Rien n'est inventé ni tiré au hasard.

- **Seulement quand l'enfant joue lui-même.** Si l'enfant ne touche à rien, l'IA déplace son
  joueur : ces actions-là ne comptent pas pour lui (ni passes, ni temps bien placé).
- **Ce qui est compté** :
  - passes tentées et réussies ;
  - contrôles réussis et ratés ;
  - dribbles : seulement en courant avec le ballon ; protéger le ballon sur place ne compte pas ;
  - tirs et buts ;
  - interceptions, ballons récupérés, tacles gagnés, arrêts (pour le gardien) ;
  - appels : une course vers l'avant quand l'équipe demande un appel, et ceux qui ont été servis ;
  - venant du coach : temps bien placé, bons déplacements, erreurs de placement par niveau,
    mauvais choix avec le ballon ;
  - réactions quand le ballon change d'équipe : l'enfant part-il vers sa nouvelle place, et en
    combien de temps ? S'il était déjà bien placé, il n'y avait rien à réagir et ça ne compte pas ;
  - la carte de chaleur, toujours dessinée comme si l'équipe attaquait vers la droite ;
  - l'endroit de chaque erreur, qui servira à la carte des erreurs de l'espace parent.

### Le score tactique (6 notes sur 100)

| Note | D'où elle vient |
|---|---|
| Placement | La part du temps jugé où l'enfant était bien placé |
| Vision du jeu | Les passes qui arrivent, et les bons choix avec le ballon selon le coach |
| Défense | Le temps bien placé quand l'équipe défend, plus un bonus pour chaque ballon gagné (4 points, 15 au plus) |
| Sans ballon | Le temps bien placé quand l'équipe attaque, plus un bonus pour les bons déplacements et les appels (3 points, 15 au plus) |
| Décisions rapides | La part des changements de possession où il est reparti vers la bonne place assez vite |
| Jeu collectif | Être une solution pour les copains, réussir ses passes, et moins de points s'il se colle aux autres |

- **Pas de note inventée.** Une note n'est donnée que si le jeu en a assez vu, par exemple 20 s
  jugées pour le Placement, ou au moins 2 changements de possession pour les Décisions rapides.
  Sinon elle affiche « — ».
- Le score global est la moyenne des notes connues.
- Tous les seuils sont dans `data/stats_tuning.json`.

### L'historique (`src/stats/match_history.gd`)
- **Les 100 derniers matchs** sont gardés sur le téléphone, dans `user://history.json`.
- **Chaque match garde** : date, poste, niveau, prénom, score, résultat, statistiques, notes,
  carte de chaleur et erreurs.
- **Seuls les vrais matchs sont gardés** : il faut que l'enfant ait joué lui-même au moins
  60 s. Un match regardé en pilote automatique ou quitté tout de suite ne fausse pas les progrès.

### Les écrans
- **Fin du match** (`src/ui/match_summary.gd`) : à la fin du match, ou quand l'enfant quitte
  après avoir joué au moins une minute, le panneau montre :
  - le score et le temps joué ;
  - 11 statistiques ;
  - les 6 barres du score tactique : vert à partir de 70, orange à partir de 40, rouge en dessous ;
  - le score global ;
  - un bouton « Accueil ».
- **Mes progrès** (`src/ui/progress_screen.gd`, nouveau bouton de l'accueil) :
  - le score tactique sur les 10 derniers matchs, en courbe ;
  - le dernier match, avec la différence par rapport au match d'avant pour chaque note (+14, −4…) ;
  - les totaux depuis le début ;
  - la liste des derniers matchs ;
  - « Retour ».

## Tests
- **69 tests passent**, dont 5 nouveaux (`tests/unit/stats/test_match_statistics.gd`) :
  - les actions sont lues dans le journal ; rien n'est compté en pilote automatique ; le tir
    d'un copain ne compte pas pour l'enfant ; protéger le ballon sur place n'est pas un dribble ;
  - sans assez d'observations, toutes les notes valent « — » ; avec des chiffres connus, chaque
    formule donne la valeur attendue ;
  - sur un vrai match de 3 minutes, un enfant qui joue pour l'équipe a beaucoup plus qu'un enfant
    qui ne bouge pas : 95 contre 27 au score global ;
  - l'historique se relit, et seuls les plus récents sont gardés ;
  - match quitté après 30 s : retour direct à l'accueil, rien de gardé. Après plus d'une minute
    de jeu : le panneau s'ouvre, le match est gardé, « Accueil » ramène à l'accueil, et
    « Mes progrès » liste le match.
- **Essais sur deux graines** (matchs de 3 minutes, milieu gauche) :

  | Graine | Ne bouge pas | Joue pour l'équipe |
  |---|---|---|
  | 5 | 27 | 95 |
  | 17 | 42 | 86 |

- **Les 10 joueurs se comportent comme avant** : seule l'interface a changé, pas l'IA.
- **Performance sur le PC** : 60 images par seconde ; pas de simulation 0,38 ms. Les
  statistiques ne lisent que les nouveaux événements et un échantillon toutes les 0,5 s.
- **Captures** dans `production/qa/evidence/step6/` : `summary_first.png`, `summary_end.png`,
  `home_progress_button.png`, `progress.png`.

## Problèmes restants
- **La « Vision du jeu » est souvent « — »** : un enfant fait peu de passes en 3 minutes. C'est
  voulu, pour ne pas inventer de note.
- **Pas encore de stats dans les modes Apprendre, S'entraîner et Défis.** Ils ont déjà leurs
  étoiles ; l'historique ne garde que les matchs amicaux.
- **Pas encore de carte de chaleur ni de carte des erreurs à l'écran.** Les données sont
  gardées, et les cartes seront affichées dans l'espace parent (étape 8).
- **Seuils à régler en jouant avec l'enfant**, par exemple la vitesse qui compte comme
  « repartir vers sa place » (`closing_speed`).
- **Option de capture `--follow=1`** : pour les captures, le joueur de l'enfant est piloté comme
  un enfant qui fait ce que l'équipe demande. Elle sert uniquement aux preuves.

# Étape 7 — Trophées, vitrine et championnat

## Ce qui est fait

### Le championnat (`src/modes/championship.gd`, `data/championship.json`)
- **Trois coupes** : Bronze, Argent et Or, avec chacune 5 équipes adverses. Chaque équipe a :
  - un nom (les Renards, les Abeilles, les Tigres…) ;
  - un maillot ;
  - un niveau et une vitesse de joueurs.
- **5 journées** : les 6 équipes se rencontrent une fois. Le calendrier est construit pour que
  chaque équipe joue un seul match par journée.
- **Les autres matchs sont vraiment joués.** Pendant que l'enfant joue son match, les deux autres
  matchs de la journée sont simulés en entier, IA contre IA, dans un fil d'exécution à part, avec
  le niveau de chaque équipe. Le classement vient de ces vrais résultats, pas d'un tirage au hasard.
- **Le match de l'enfant** : l'adversaire porte son maillot et son nom s'affiche au tableau
  d'affichage. Un match de championnat dure 2 × 3 minutes, pour que les séances restent courtes
  (`half_seconds`).
- **Classement** : points, puis différence de buts, puis buts marqués.
- **Coupe suivante** : elle s'ouvre quand l'enfant finit dans les 3 premiers de la coupe d'avant.
  On peut recommencer une saison quand on veut.
- **Un match quitté avant la fin ne compte pas.** La journée pourra être rejouée.
- **Les titres de fin de championnat** :
  - « Meilleur passeur » ou « Meilleur défenseur » : l'enfant a le plus de passes réussies, ou de
    ballons gagnés, de tous les joueurs du championnat, comptés dans tous les matchs joués ;
  - « Meilleur placement » ou « Meilleur joueur collectif » : au moins 80 de moyenne sur la
    saison, dans au moins 3 matchs jugés. Le coach ne juge que l'enfant, donc on ne peut pas le
    comparer aux autres joueurs pour ces deux titres.
- **Équilibre** (les Bleus joués entièrement par l'IA, 2 matchs contre chaque équipe) :

  | Coupe | Points |
  |---|---|
  | Bronze | 30 sur 30 |
  | Argent | 17 sur 30 |
  | Or (après réglage) | 12 sur 30 |

  Au départ, la Coupe Or donnait 2 points sur 30 : je l'ai rendue un peu plus facile.

### Les trophées (`src/modes/trophy_manager.gd`, `data/trophies.json`)
28 récompenses, gardées sur le téléphone dans `user://trophies.json` :

| Sorte | Exemples |
|---|---|
| Badges | 10 bons déplacements, 5 interceptions, 5 appels, 10 bonnes actions en défense, 20 passes réussies, premier but, « Je corrige ! » (3 situations rejouées réussies), Roi des défis |
| Médailles | 10 matchs, 50 bons déplacements, match sans grosse erreur, Super placement, Super collectif, En progrès (+5 points de score tactique), niveau Intermédiaire, podiums des 3 coupes |
| Trophées | Coupes Bronze, Argent et Or, toutes les leçons, niveau Expert |
| Titres | Meilleur passeur, Meilleur défenseur, Meilleur placement, Meilleur joueur collectif |

- **Tout vient de vrais résultats** :
  - les totaux sont faits seulement avec les matchs que l'enfant a joués lui-même ;
  - une médaille de match demande au moins 60 s jugées par le coach ;
  - les trophées de progression lisent le vrai profil : niveau, leçons, défis ;
  - les coupes et les titres viennent du classement final.
- **Les « bonnes actions en défense »** comptent les bons replacements notés par le coach dans les
  situations défensives (le coach note maintenant dans quelle situation chaque bon déplacement a
  lieu), plus les ballons gagnés.
- **Une coupe ou un titre peut être gagné plusieurs fois.** La vitrine affiche alors « Gagné 2 fois ».

### Les écrans
- **Accueil** : « CHAMPIONNAT » à côté de « MATCH AMICAL », et « Ma vitrine » à côté de
  « Mes progrès ».
- **Championnat** (portrait) :
  - les onglets des 3 coupes, avec un cadenas expliqué ;
  - les équipes et leur niveau en étoiles ;
  - la journée et le prochain adversaire, avec le bouton « JOUER LE MATCH » ;
  - le classement et les résultats de la dernière journée ;
  - « Nouvelle saison » en fin de saison.
- **Fin d'un match de championnat** :
  - le résultat de la journée et la place au classement ;
  - les nouveaux trophées (2 noms au plus, puis « et N autres ») ;
  - le bouton « Classement ».
- **Fin d'une série d'exercices** : les nouveaux trophées s'affichent aussi.
- **Ma vitrine** (portrait) : chaque récompense est dessinée (coupe, médaille, badge, ruban).
  - Gagnée : en couleur, avec la date.
  - Pas encore gagnée : en gris, avec comment la gagner et où en est l'enfant (« 2 / 10 »).

### Corrigé en route
- **Bug de l'étape 6** : à la fin d'un match, le panneau de fin ne s'ouvrait jamais. Le temps du
  match s'arrête au coup de sifflet final, et l'attente était comptée avec ce temps-là. Elle est
  maintenant comptée en temps réel. Un test joue désormais un match jusqu'au sifflet final.
- **« Tirs 0 (1 but) »** : un ballon qui rentre après avoir touché l'enfant (déviation, passe)
  compte maintenant aussi comme un tir.
- **Tests qui écrivaient dans les vraies données** : un test de l'étape 6 ajoutait un match aux
  vrais trophées. Tous les tests d'écran utilisent maintenant leurs propres fichiers.

## Tests
- **75 tests passent**, dont 6 nouveaux (`tests/unit/modes/test_championship.gd`) :
  - le calendrier : 5 journées de 3 matchs ; chaque paire d'équipes se rencontre une seule fois,
    et personne ne joue deux fois la même journée ;
  - le classement, les points, la différence de buts, la fin de saison, les titres et
    l'ouverture de la Coupe Argent ;
  - un match simulé donne le vrai score de la simulation, et chaque passe réussie est comptée pour
    son joueur. Une simulation arrêtée ne donne rien. Une équipe faible (Renards) laisse plus de
    points aux Bleus qu'une forte (Tigres) ;
  - les trophées : pas de médaille de match avec 30 s jugées ; chaque médaille n'est gagnée qu'une
    fois ; la progression est bornée ; le podium sans la coupe ; une coupe peut être regagnée ; tout
    est sauvegardé ;
  - les écrans Championnat et Vitrine : Commencer, le classement de 6 équipes, JOUER, la coupe
    fermée, une carte par trophée avec sa progression ;
  - un vrai match de championnat joué jusqu'au sifflet final : maillot adverse, panneau de fin
    automatique, journée enregistrée avec les 3 matchs.
- **Performance sur le PC** : 60 images par seconde pendant un match de championnat, avec les
  deux autres matchs simulés en même temps. Le pas de simulation passe de 0,39 à 0,56 ms, sur un
  budget de 33 ms.
- **Captures** (`production/qa/evidence/step7/`, numérotées dans l'ordre) : une saison entière de
  Coupe Bronze.
  - Les journées 1, 2 et 4 sont simulées, avec les Bleus en pilote automatique, grâce à l'option
    de capture `--play_rounds`.
  - Les journées 3 et 5 sont jouées avec `--follow=1`.
  - On voit l'accueil, le championnat avant de commencer, le classement à la journée 3, un match
    contre les Hiboux, la fin de la journée 3, la journée 5, la fin de saison (1er, Coupe Bronze et
    podium gagnés), le classement final et la vitrine (9 récompenses sur 28).

## Problèmes restants
- **La durée des matchs** : 2 × 3 min en championnat, mais toujours 2 × 10 min en match amical,
  comme dans `data/rules_5v5.json`. C'est long pour un enfant de 7 ans. À décider ensemble.
- **Sur iPhone, les deux autres matchs pourraient prendre plus de temps à simuler** : environ
  1,5 à 4,6 s par match sur le PC. Si le match de l'enfant se termine avant, l'écran de fin attend
  la fin de leur simulation.
- **L'équilibre des coupes** est mesuré avec des Bleus joués par l'IA. Avec un enfant aux
  commandes, la Coupe Bronze sera sans doute moins facile. À régler en jouant.
- **Les titres « Meilleur placement » et « Meilleur joueur collectif »** sont des seuils (80 de
  moyenne), et non une comparaison, puisque seul l'enfant est jugé.
- **Deux captures de la même journée ne donnent pas toujours le même score** : le match joué avec
  `--follow=1` n'est pas reproductible d'un lancement à l'autre. La simulation seule l'est (même
  graine, même match).

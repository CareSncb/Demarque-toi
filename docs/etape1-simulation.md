# Étape 1 — Simulation 5 contre 5 sans affichage (12/12/2026)

## Réalisé

- **Terrain** de foot à 5 configurable (35 × 25 m, buts 3 × 2 m, zone du gardien 6 × 12 m,
  2 mi-temps de 10 min, tacles debout autorisés, tacles glissés interdits, pas de hors-jeu,
  rentrée au pied). Valeurs par défaut à vérifier avec le règlement du club.
- **Ballon** : roulement et frottement, résistance de l'air, gravité, rebonds amortis,
  effet qui courbe la trajectoire, prédiction de trajectoire (utilisée pour les interceptions).
- **10 joueurs autonomes** avec des corps crédibles : accélération limitée, virages plus
  lents à pleine vitesse, temps de réaction personnel, petites différences de niveau.
- **Jeu collectif** (`TeamBrain`) : un seul presseur et une seule couverture en défense,
  le marquage des adversaires les plus dangereux, un seul joueur sur un ballon libre, des
  appuis qui s'écartent des lignes de passe fermées, au plus un appel en profondeur.
- **Décisions du porteur** : chaque passe, conduite, tir ou protection est notée par le
  moteur tactique ; une petite erreur, qui dépend du niveau, rend les enfants imparfaits
  sans jamais les faire bouger au hasard.
- **Contacts** : contrôles réussis ou ratés selon la vitesse du ballon, interceptions,
  tacles (gagnés ou dribblés), arrêts du gardien (captés ou repoussés).
- **Règles** : touches, corners, sorties de but, buts, coup d'envoi, mi-temps et fin.
- **Journal d'événements** (passe, passe réussie, interception, tacle, dribble, tir, arrêt,
  but…), base des futures statistiques réelles.
- **Contrôle de l'enfant** : `PlayerController` (clavier dans la vue de dessus) ;
  pilote automatique quand il ne touche à rien.
- **Vue de dessus** (`src/debug/sim_debug_view.tscn`) pour voir et tester.

## Tests (16 réussis, 0 échec)

`tests/unit/sim/` :

- **Physique** : un ballon s'arrête ; une passe à 8 m/s roule 15,7 m ; la hauteur du premier rebond suit v²/2g ; les rebonds baissent ; l'effet courbe la trajectoire ; la prédiction correspond à la simulation.
- **Moteur tactique** :
  - le contrôle d'un point revient à l'équipe la plus proche ;
  - un adversaire dans la ligne de passe la ferme (sécurité 0,12 contre 0,99) ;
  - une place cachée derrière un adversaire vaut moins qu'une place visible (1,94 contre 2,90) ;
  - être collé à un coéquipier est pénalisé ;
  - le receveur sort de l'ombre de son marqueur ;
  - un tir central et proche vaut plus qu'un tir excentré.
- **Jeu collectif** : exactement un presseur et une couverture ; un seul joueur par équipe sur un ballon libre ; un porteur, au plus un appel, et les autres en soutien.
- **Cohérence sur des matchs entiers** : 3 graines × 4 minutes de jeu, tous les joueurs pilotés par l'IA.

| Mesure | Seuil | Graine 7 | Graine 21 | Graine 99 |
|---|---|---|---|---|
| Joueurs d'une équipe à moins de 4 m du ballon (moyenne) | ≤ 1,6 | 0,87 | 0,78 | 0,65 |
| 3 coéquipiers ou plus sur le ballon | < 8 % du temps | 0,7 % | 1,0 % | 0,3 % |
| Écart moyen au coéquipier le plus proche | ≥ 5 m | 6,9 m | 7,3 m | 7,6 m |
| Gardien à moins de 8 m de son but | > 85 % | 100 % | 100 % | 100 % |
| Passes (réussies) | ≥ 25, > 45 % | 84 (71) | 88 (75) | 102 (94) |
| Changements de possession | ≥ 6 | 18 | 32 | 13 |
| Tirs / buts | ≥ 2 tirs | 8 / 2 | 8 / 3 | 8 / 1 |

  En plus : pas de valeur invalide, personne ne sort des abords du terrain, la même graine rejoue le même match, et le joueur de l'enfant suit la manette.

## Preuves visuelles

`production/qa/evidence/step1/` : captures de la vue de dessus à 8 s, 45 s et 2 min
(graine 11). On y voit le porteur, un seul presseur, la couverture, le marquage, les
appuis écartés et la cible de chaque joueur (traits).

## Problèmes restants et limites

- **Le réalisme est à régler avec un vrai entraîneur.**
  - Les passes réussissent trop souvent (85 à 92 %) pour des enfants de 7 ans. Les buts sont nombreux (1 à 3 en 4 minutes).
  - Tout se règle dans `data/sim_tuning.json`, et le sera par niveau de difficulté à l'étape 5.
- **Le joueur de l'enfant n'a pas de contrôle tactile** : seulement le clavier et la souris dans la vue de dessus. Le tactile arrive à l'étape 2.
- **Les situations de jeu ne sont pas encore générées** : il s'agit pour l'instant d'un match continu.
- **Ce qui n'est pas encore là** : l'analyse pédagogique, les statistiques à l'écran, les trophées et l'espace parent (étapes 3 à 8).
- La vue de dessus est un outil de contrôle, pas l'écran final du jeu.
- Le script `tools/debug_support.gd` (affichage des valeurs d'appui) est un outil de débogage.

## Étape suivante (2)

- Le rendu 3D en paysage branché sur la simulation : les joueurs sont animés selon leur `action`, avec ballon, terrain et caméra.
- Le contrôle tactile de l'enfant.
- Un premier écran d'accueil en portrait.

# Étape 2 — Le match en 3D, le contrôle tactile, l'accueil

## Ce qui est fait

### Accueil en portrait (`src/ui/`)
- Titre, champ « Ton prénom », mini-terrain vertical avec les 5 postes (GB, DEF, MG, MD, ATT).
- Sous le terrain : le nom du poste et une phrase qui explique son rôle (`data/strings_fr.json`).
- JOUER enregistre le prénom et le poste (`user://profile.json`, sauvegarde versionnée écrite
  dans un fichier temporaire puis renommée), puis lance le match en paysage.

### Match en paysage (`src/view/`)
- Terrain de foot à 5 aux dimensions de `data/rules_5v5.json` : lignes, surfaces, rond central,
  buts avec filets, panneaux colorés, arbres, ciel et ombres.
- Dix personnages 3D animés (corps Quaternius CC0 et shaders toon repris de Find the Space),
  maillots bleus et rouges, gardiens dans leur couleur.
- Le joueur de l'enfant a un anneau jaune au sol et son prénom au-dessus de la tête.
- **Les gestes correspondent aux actions de la simulation** : passe → animation de passe,
  tir → frappe, contrôle, contrôle raté, tacle, arrêt, plongeon, joueur dribblé, joie après
  un but, déception. Une conduite de balle reste dans la course : pas de frappe pour une passe.
- **Synchronisation** : l'écran montre la simulation avec 0,15 s de retard. On connaît donc le geste
  avant qu'il apparaisse, et le pied touche le ballon à l'instant où la simulation le frappe
  (testé à 70 ms près). Pendant le geste, le corps reste tourné vers la passe ou le tir.
- Caméra de côté, comme à la télé, qui suit le ballon et garde l'enfant à l'écran.
- Score, chrono, bandeau « BUT ! », « Mi-temps », « Fin du match ».
- Pause (II) : Reprendre ou Quitter le match (retour à l'accueil en portrait).

### Contrôle de l'enfant
- **Joystick flottant** : on pose le pouce n'importe où dans la partie gauche de l'écran.
  Pousser vers le haut fait courir vers le haut de l'écran (test `test_joystick_follows_what_the_child_sees`).
- **PASSE** : passe au copain le plus libre dans la direction du joystick.
- **Toucher un copain** : passe à ce copain. **Toucher l'herbe** : passe dans l'espace.
- **TIR** quand il a le ballon, **TACLE** quand un adversaire avec le ballon est proche.
- Quand l'enfant ne touche à rien, son joueur garde sa place tout seul (pilote automatique),
  comme à l'étape 1.
- Les mêmes règles s'appliquent à l'enfant et à l'IA (`BallActions`).

### Corrections faites dans la simulation
- Un tir repoussé par le gardien qui finit au fond compte maintenant pour le tireur, et le
  journal note les buts contre son camp (`own_goal`), pour les statistiques de l'étape 6.
- Un tacle raté déclenche le geste « feinte » chez le porteur qui a gagné le duel.
- Le joueur qui passe ou tire est tourné dans la direction de son geste.

## Tests

`23 passed, 0 failed` (16 de l'étape 1 + 7 nouveaux) :

| Test | Ce qu'il vérifie |
|---|---|
| `test_snapshots_interpolate_between_steps` | L'écran se place exactement entre deux pas de simulation |
| `test_animation_contact_lands_on_the_action` | Une passe joue l'animation de passe ; le pied touche le ballon à 70 ms près ; un geste n'est jamais trop accéléré |
| `test_joystick_follows_what_the_child_sees` | Haut/droite du joystick = haut/droite de l'écran |
| `test_teams_and_texts_load` | Deux équipes de cinq, un joueur pour chaque poste, textes et réglages lus |
| `test_profile_survives_a_save_and_load` | Le profil revient après une sauvegarde ; fichier absent = profil neuf |
| `test_match_screen_builds_and_follows_the_simulation` | 10 personnages, poste choisi respecté, chaque personnage à sa place dans la simulation, anneau sous l'enfant, joystick qui prend le contrôle |
| `test_home_screen_saves_the_choice` | JOUER lance le match avec le prénom et le poste, et s'en souvient |

Après les changements, la cohérence des 10 joueurs (étape 1) reste bonne sur 3 matchs de 4 min :
environ 0,8 joueur par équipe près du ballon, 3 coéquipiers ou plus sur le ballon moins de 2 % du temps,
7 m entre coéquipiers, gardiens toujours dans leur zone.

## Captures (`production/qa/evidence/step2/`)

| Fichier | Contenu |
|---|---|
| `home.png` | Accueil en portrait, poste Milieu gauche choisi |
| `match_6s.png` | Match en paysage avec joystick et boutons PASSE / TIR |
| `match_shot.png` | Le jeu au moment d'un tir |
| `match_goal.png` | Bandeau « BUT ! » |
| `match_pause.png` | Menu pause |
| `closeup_pass.png`, `closeup_shot.png`, `closeup_tackle_won.png` | Gros plans (outil de contrôle) à l'instant d'une passe, d'un tir, d'un tacle |

## Performance (PC portable, RTX 4090, synchronisation verticale coupée)

- 60 images par seconde stables (la limite du projet).
- Un pas de simulation : 0,56 ms. Le budget à 30 pas par seconde est de 33 ms.
- La mise à jour de l'écran du match prend 0,36 ms, et les 10 animations 0,34 ms.
- Rendu : 0,5 ms côté processeur et 0,8 ms côté carte graphique, environ 175 appels de dessin et 290 000 triangles.
- Avec la synchronisation verticale de cet écran, la fenêtre tombait à 30 images par seconde.
  Ça vient de la présentation par Windows, pas du jeu.

## Problèmes restants

- **Pas encore essayé sur iPhone.** Il reste trois points à vérifier sur le téléphone :
  - le changement portrait / paysage ;
  - les 290 000 triangles, à surveiller : la plupart viennent des personnages et de leur contour ;
  - le joystick au vrai doigt.
- **Une partie des contrôles n'est vérifiée que par la logique.** Les tests contrôlent la logique
  du joystick et des passes, mais le geste du doigt lui-même n'a été vérifié qu'à la souris et
  avec un joystick simulé.
- **Une passe ne se voit pas bien figée.** Sur un arrêt sur image, la frappe se lit moins bien pour
  une passe courte que pour un tir. Ça bouge correctement, mais ça reste à améliorer avec des clips
  de passe plus marqués.
- **Le prénom est grand en gros plan.** Ça ne se produit que dans l'outil de gros plan ; à la
  distance normale de la caméra, il a la bonne taille.
- **Pas encore de son.** C'est l'étape 9.
- **Pas encore de correction pédagogique.** C'est l'étape 3, et c'est la prochaine.

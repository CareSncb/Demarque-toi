# Lot 32 — Progression et modes de jeu — bilan

Branche `ameliorations-2026`. Mesures sur PC uniquement, rien n'a été vérifié
sur une Odin 2 réelle.

## Ce qui existait déjà (inventaire)

| Demande du cahier des charges | État avant ce lot |
|---|---|
| Académie de football | Décor « Académie du soleil » et parcours d'apprentissage |
| Entraînements techniques | « S'entraîner » : thèmes attaquer, appels, défendre, presser, gardien |
| Exercices de placement | « Apprendre » : 6 à 7 leçons qui s'ouvrent l'une après l'autre |
| Défis | « Défis » : situations figées, l'enfant choisit où aller |
| Progression individuelle | Niveau automatique (débutant → expert), « Mes progrès » |
| Championnat, coupes | Championnat et coupes Bronze, Argent, Or |
| Récompenses | 28 trophées, médailles, badges et titres (« Ma vitrine ») |
| Statistiques détaillées | « Mes progrès » et espace parent (cartes, erreurs, matchs) |
| Évaluation après match | Résumé de match avec le bilan de l'entraîneur |
| Sauvegarde | Profil, historique, trophées, moments (fichiers locaux) |

**Manquants : défis quotidiens, personnalisation du joueur, récompenses
cosmétiques.**

## Ce qui change

- **Défi du jour.**
  - « Défis » ouvre une liste : « Défi du jour » ou « Défis libres » (la
    série de 6 situations d'avant).
  - Le défi du jour fait 3 situations, tirées d'après la date locale
    (20261215 pour le 15/12/2026). Ce sont les mêmes toute la journée, sans
    réseau.
  - Il compte s'il rapporte au moins 4 étoiles sur 9. On peut le rejouer ;
    la meilleure note du jour est gardée, mais il ne compte qu'une fois.
  - Série de jours : elle continue d'un jour au suivant et s'arrête si un
    jour est manqué. La meilleure série est gardée.
  - Le panneau de fin affiche « Défi du jour réussi ! Série : N jour(s) »
    ou combien d'étoiles il faut.
  - Code : `src/modes/daily_challenge.gd`, `ProgressionManager.finish_daily`,
    mode `challenge` avec l'option `daily:<date>`.
- **Mon joueur** (nouvel écran, bouton sur l'accueil).
  - Le joueur est montré en 3D, dans le maillot du club, avec un léger
    balancement.
  - On choisit : 9 coiffures, 9 couleurs de cheveux, 4 couleurs de peau,
    5 accessoires.
  - Le choix est gardé dans le profil (`look`) et le joueur de l'enfant le
    porte en match. Sans choix, il garde l'apparence du joueur de son poste,
    comme avant.
- **Récompenses cosmétiques** (`data/rewards.json`, `src/modes/player_look.gd`) :
  - accessoires : poignets (1 trophée), bande nez (2), brassard de
    capitaine (4) ;
  - couleurs de cheveux spéciales : rouge (1 défi du jour réussi), bleu (3),
    vert (5), jaune fluo (7).
  - Ce qui n'est pas encore gagné est grisé et ne peut pas être choisi. Un
    choix qui n'est plus permis n'est pas porté en match. Tout est
    cosmétique : rien ne change le jeu.
- Capture : `--screen=player [--look=hair:curly,skin:2 --rewards=<trophées>,<jours>]`,
  sur un profil séparé.

## Problème rencontré

Changer d'apparence reconstruit le personnage. Libérer l'ancien pendant que
l'aperçu se dessine laissait des matériaux orphelins (erreurs
« material is null »). L'ancien personnage est donc retiré de la scène tout
de suite et libéré quand on quitte l'écran. Les erreurs ont disparu (vérifié
en capture).

## Tests

- Suite complète : **196 réussis, 0 échec**.
- Nouveau fichier `tests/unit/modes/test_daily_and_look.gd` (6 tests) :
  - le défi est le même toute la journée et change le lendemain ;
  - série de jours : il faut assez d'étoiles, compte une fois par jour,
    meilleure note gardée, série cassée par un jour manqué, meilleure série
    gardée, passage de mois et d'année ;
  - les récompenses s'ouvrent avec les trophées et les jours ; un choix
    verrouillé ou inconnu est ignoré ;
  - l'écran garde les choix et refuse ce qui est verrouillé ;
  - **en match, le joueur de l'enfant porte ses choix** (coiffure, couleur
    et peau lues sur le personnage) ;
  - le défi du jour fait 3 situations, celles de la date, quelle que soit
    la graine du match.
- `test_mode_screens` est mis à jour : « Défis » ouvre maintenant la liste.

## Performance (profil Odin 2, PC)

Match inchangé : 60 i/s, p95 16,68 ms, GPU 2,43 ms, simulation 0,42 ms,
mémoire vidéo 173 Mo. L'écran « Mon joueur » n'a pas été mesuré à part ;
il affiche un seul personnage.

## Preuves

- `accueil32.jpg` : accueil avec le bouton « Mon joueur ».
- `defi-du-jour32.jpg` : liste des défis (défi du jour, série).
- `defi-du-jour-jeu32.jpg` : défi du jour en cours, « Situation 1 sur 3 ».
- `mon-joueur-defaut32.jpg` / `mon-joueur32.jpg` : joueur par défaut, puis
  cheveux bouclés bleus, peau foncée et brassard de capitaine (avec
  4 trophées et 3 défis du jour simulés sur un profil de capture).
- APK de test : `build/android/Demarque-toi-Odin2-progression32.apk`.
  Signature v2 et v3 vérifiée, archive intacte. Il n'a pas été installé sur
  une console.

## Reste à faire

- Les textes ne sont qu'en français (voir le point ouvert sur le
  néerlandais).
- Pas de couleur de chaussures ni de numéro au choix : le shader du corps
  ne sépare pas les chaussures. À voir au lot 33 si utile.
- La vitrine ne montre pas encore les récompenses cosmétiques à gagner :
  elles sont visibles, grisées, dans « Mon joueur ».

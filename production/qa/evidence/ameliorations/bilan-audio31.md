# Lot 31 — Audio — bilan

Branche `ameliorations-2026`. Tout est gratuit, local et libre : aucun
service en ligne, aucun téléchargement pendant ce lot. Mesures sur PC
uniquement, rien n'a été écouté sur une Odin 2 réelle.

**Je ne peux pas écouter les sons moi-même.** J'ai vérifié leur existence,
leur durée, leur niveau et le moment où ils sont joués. Il faut les écouter
(`son-apres31.ogg`) pour juger de leur qualité, en particulier les voix
d'enfants.

## Ce qui existait déjà

- 20 sons fabriqués par calcul : frappes, contrôles, tacles, arrêts, coup
  de sifflet court, double et long, ambiance, acclamation, « ooh », pas,
  carillons, musique du menu, poteau.
- Voix du coach : 67 répliques françaises enregistrées hors ligne (Piper),
  sinon la synthèse vocale du téléphone.

## Défauts constatés

- Les coéquipiers ne crient pas (point ouvert depuis l'étape 9).
- L'ambiance est une boucle au volume fixe, même sur une occasion.
- Chaque passe et chaque tir sonnent exactement pareil.
- Un ballon qui retombe après une passe en l'air ne fait aucun bruit.
- Un arrêt du gardien n'est pas applaudi.
- Les pas de l'enfant sont tous identiques.

## Ce qui change

- **Appels des coéquipiers** (`src/audio/teammate_calls.gd`).
  - Neuf cris : « Ici ! », « Je suis seul ! », « Devant ! », « Tire ! »,
    « Attention, derrière ! », « Bien joué ! », « Allez, on y va ! »,
    « Ouais ! But ! », « C'est pas grave, on continue ! ».
  - Voix d'enfant : la voix du coach (Piper), rendue plus aiguë. Chaque
    coéquipier a sa hauteur de voix (0,96 à 1,10).
  - Ils sont décidés à partir des événements du match, côté affichage, et
    rangés dans la file des sons pour être entendus au moment où on les
    voit :
    - un coéquipier lance un appel en profondeur : « Ici ! », ou
      « Devant ! » / « Je suis seul ! » si l'enfant a le ballon ;
    - l'enfant reçoit le ballon près du but : « Tire ! » ;
    - l'enfant reçoit le ballon avec un adversaire dans son dos :
      « Attention, derrière ! » ;
    - une passe de l'enfant est reçue : « Bien joué ! » ;
    - but marqué : « Ouais ! But ! » ; but encaissé :
      « C'est pas grave, on continue ! » ;
    - coup d'envoi de l'équipe : « Allez, on y va ! ».
  - Un seul cri toutes les 2,5 s, et des délais propres à certains cris
    (« Bien joué ! » 12 s). Jamais par-dessus la voix du coach, jamais
    pendant un ralenti.
  - Mesure sur 3 graines × 120 s : 33 cris, soit environ 5 par minute de
    jeu. Répartition : ici 11, devant 7, bravo 4, allez 3, derrière 3,
    seul 3, tire 2.
- **Ambiance dynamique** : le volume de la foule suit le jeu, de -4 dB au
  calme à +5 dB sur une occasion ou un but (ballon près d'un but,
  excitation du public du lot 29), avec un lissage de 1,5 s.
- **Impacts de ballon variés** : chaque passe et chaque tir a sa hauteur de
  son, de 0,92 à 1,08, fixée par son instant (pas de hasard).
- **Rebond** : un ballon qui retombe fait un bruit sourd, plus fort s'il
  tombe vite. Les déplacements de remise en jeu sont ignorés.
- **Applaudissements** sur chaque arrêt du gardien (son fabriqué par
  calcul).
- **Pas** : pied gauche et pied droit sonnent un peu différemment.
- Option de capture `--record_audio=<wav>` : enregistre tout ce que le jeu
  joue jusqu'à la capture.
- `tools/make_sounds.gd` : `bounce` et `applause` sont ajoutés à la fin.
  Les 20 autres fichiers sont identiques à l'octet près (vérifié par md5).
- `tools/make_calls.py` refait les cris à partir des textes de
  `data/audio.json`. Il utilise Piper et ffmpeg, déjà présents sur ce PC.

## Vérifications

- Les cris ne changent pas le match : même empreinte d'état après 40 s,
  avec ou sans cris (test).
- Enregistrement du son du même match (graine 3, jusqu'à 3 s après le but),
  niveau moyen par seconde :

  | Moment | Avant | Après |
  |---|---|---|
  | Calme (0–9 s) | -29 à -30 dB | -31 dB |
  | But et acclamation (12–16 s) | -18 à -16 dB | -17 à -15 dB |
  | Pic | 0 dB (12 échantillons) | 0 dB (11 échantillons) |

  Le pic à 0 dB vient de l'acclamation du but et existait déjà avant ce
  lot ; il est noté pour le lot 33 (mixage).
- Performance (profil Odin 2, PC) : 60 i/s, p95 16,67 ms, GPU 2,39 ms,
  simulation 0,42 ms par pas, mémoire vidéo 173 Mo. Inchangé.

## Tests

- Suite complète : **190 réussis, 0 échec**.
- Nouveau fichier `tests/unit/audio/test_teammate_calls.gd` (5 tests) :
  - cris au bon moment pour chaque cas, et jamais trop tôt après le
    précédent ;
  - au moins 3 sortes de cris, une fréquence raisonnable, des voix
    d'enfant ;
  - match inchangé avec ou sans cris ;
  - chaque cri a son fichier (0,2 à 2,5 s) ;
  - l'ambiance monte de plus de 6 dB sur une occasion (mesuré : -19 dB au
    calme, -10 dB sur une occasion).

## Preuves

- `son-avant31.ogg` / `son-apres31.ogg` : le son du même match (graine 3)
  jusqu'à 3 s après le premier but, avant et après ce lot.
- APK de test : `build/android/Demarque-toi-Odin2-audio31.apk`. Signature
  v2 et v3 vérifiée, archive intacte. Les cris, le rebond et les
  applaudissements sont dans l'APK. Il n'a pas été installé sur une console.

## Reste à faire

- **Voix néerlandaise** : le jeu n'a pas encore de textes en néerlandais.
  Pour les voix, il faudrait aussi télécharger un modèle Piper flamand
  (par exemple nl_BE-nathalie-medium, rhasspy/piper-voices, environ 60 Mo).
  Je ne l'ai pas téléchargé sans ton accord.
- Commentaires pédagogiques en plus du coach (par exemple « But de Léa ! ») :
  le prénom est tapé par l'enfant, donc seule la synthèse du téléphone
  pourrait le dire.
- Bruits de pas des autres joueurs : non ajoutés, pour garder le son
  lisible.
- Mixage : le pic du but à 0 dB est à reprendre au lot 33.

# Sources des ajouts de la branche ameliorations-2026

- `assets/odin-mask.png` — masque monochrome original pour Android, généré dans Godot par `tools/make_icon.gd -- --mask-only`. Création pour Démarque-toi, CC0 1.0. Le fichier `.import` est une métadonnée Godot.
- `data/clubs.json` — noms des clubs vérifiés sur la [liste de la Pro League](https://www.proleague.be/jpl-clubs), saison 2026–2027. Abréviations internes au jeu. Aucun logo, maillot officiel, portrait ou autre fichier graphique des clubs. Aucune licence sur les marques des clubs n’est revendiquée.
- `production/qa/evidence/ameliorations/*.png` — captures de contrôle réalisées sur PC avec le projet Godot. Elles reprennent les éléments du jeu et leurs licences existantes, dont les corps [Quaternius CC0](characters/quaternius/License_Standard.txt). Aucun nouvel élément graphique tiers.
- `src/view/pad_navigation.gd` et son identifiant Godot — code original du projet. Les documents de contrôle et les instructions de compilation sont rédigés pour ce projet.

## Gestes et contacts au sol

Les ajustements de pose et le shader de contact au sol ont été créés dans ce projet. Les captures du lot 2 montrent les ressources déjà intégrées, dont les modèles Quaternius sous CC0. Aucune nouvelle ressource tierce.

## Académie du soleil

Le décor de club, les figurants, les fanions, le motif solaire et les effets ont été produits par code pour ce jeu à partir de primitives Godot. Les shaders du terrain, du filet et du maillot et les expressions SVG adaptent les ressources du projet. Les captures utilisent les personnages Quaternius déjà répertoriés. Aucun logo officiel ou nouvel élément tiers.

## Duels et frappes

Les gestes du lot 8 réutilisent les animations de football et les modèles Quaternius déjà présents dans le projet. Les ajustements des jambes, des appuis, des bras et du buste sont réalisés par code. Les images de démonstration sont des captures du moteur, sans ressource externe supplémentaire.

## Accueil — kickoff.jpg

Capture originale dans Godot 4.7.2 du terrain et des personnages du projet, en pleine frappe. Le personnage utilise la base Quaternius documentée ci-dessus. Aucun logo officiel ni photo externe.

## Coach français — assets/audio/coach

67 répliques du jeu synthétisées hors ligne avec Piper TTS 1.9.1 et le modèle fr_FR-siwis-medium de rhasspy/piper-voices. Texte issu de data/strings_fr.json. Durée et intonation ajustées, conversion Ogg Vorbis 24 kHz. Aucun moteur de synthèse ni poids du modèle inclus dans le jeu.

- [Fiche du modèle SIWIS](https://huggingface.co/rhasspy/piper-voices/blob/main/fr/fr_FR/siwis/medium/MODEL_CARD)
- [The SIWIS French Speech Synthesis Database, University of Edinburgh](https://datashare.is.ed.ac.uk/handle/10283/2353), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)

## Appels des coéquipiers — assets/audio/calls

9 cris de coéquipiers (« Ici ! », « Tire ! »...), synthétisés hors ligne par `tools/make_calls.py` :

- texte : `data/audio.json` (« calls ») ;
- voix : Piper TTS 1.9.1 avec le modèle fr_FR-siwis-medium (même voix et même licence CC BY 4.0 que le coach, ci-dessus) ;
- traitement : voix rendue plus aiguë (voix d'enfant), silences retirés, encodage Ogg Vorbis 24 kHz par ffmpeg.

Aucun moteur de synthèse ni poids du modèle n'est inclus dans le jeu.

## Rebond et applaudissements — assets/audio/bounce.wav, applause.wav

Fabriqués par calcul dans `tools/make_sounds.gd`, comme les autres sons. Rien n'est enregistré ni copié.

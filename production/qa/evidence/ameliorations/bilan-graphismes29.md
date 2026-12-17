# Lot 29 — Graphismes (première partie) — bilan

Branche `ameliorations-2026`. Mesures sur PC (Windows) uniquement : rien n'a
été vérifié sur une Odin 2 réelle.

## Ce qui existait déjà (relevé avant le lot)

- Visages dessinés avec expressions (`FacePainter` : neutre, concentré,
  joie, cri...).
- Coiffures variées (`HairBuilder`).
- Silhouettes d'enfants et tailles variées.
- Gants du gardien.
- Ombres de contact sous les joueurs.
- Soleil avec ombres (selon la qualité).
- Pelouse rayée.
- Filets qui ondulent sur les buts.
- Bancs, tribunes avec parents, projecteurs, arbres, panneaux.

## Défauts constatés

- **Public figé** : les spectateurs sont fondus dans le décor (un seul
  maillage) et ne bougent jamais, même sur un but.
- **Pas d'entraîneurs** : les bancs sont vides.

## Ce qui change

- **Public animé** (`src/shaders/crowd.gdshader`).
  - Chaque spectateur porte sa propre phase, calculée d'après sa place et
    non tirée au hasard, pour que le décor reste identique.
  - Au repos, il se balance doucement (2 cm).
  - Sur un but, il saute (jusqu'à 26 cm) pendant environ 4 s.
  - Sur un tir manqué ou un poteau, un sursaut plus court.
  - Les spectateurs ont leur propre surface dans le maillage du décor ; le
    reste du décor garde le matériau d'origine.
  - L'excitation est calculée dans `FieldEffects.crowd_excitement`.
    Affichage seulement : la simulation n'est pas touchée.
- **Entraîneurs** : un adulte en survêtement, aux couleurs de son banc, se
  tient devant chaque banc, entre la ligne de touche et les panneaux. Il se
  déplace un peu le long de sa zone (±1,4 m) et se tourne vers le ballon.
- **Test instable corrigé** (`test_parent_area`) : il vérifiait que le
  texte « 2468 » n'apparaissait nulle part dans le fichier du code parental.
  Or le sel et l'empreinte sont du texte hexadécimal tiré au hasard, qui
  peut contenir ces chiffres (environ 1 fois sur 700). Il vérifie
  maintenant qu'aucune valeur enregistrée n'est le code et que l'empreinte
  est bien celle du code salé.

## Performance (profil Odin 2, sur PC)

| Mesure | Avant | Après |
|---|---|---|
| Images/s, p95 | 60, 16,68 ms | 60, 16,68 ms |
| GPU par image | 2,37 ms | 2,36 ms |
| Appels de dessin | 52 | 57 |
| Triangles | 112 894 | 111 436 |

Un premier essai coûtait 65 000 triangles de plus : les sphères des
entraîneurs étaient créées avec la finesse par défaut de Godot (environ
4 000 triangles chacune). Elles ont maintenant la même finesse basse que le
reste du décor.

## Tests

Suite complète : **183 réussis, 0 échec** (après la correction du test du
code parental). Le décor est vérifié par capture (pas de test automatique
de l'apparence).

## Preuves

- `tribune-avant29.jpg` / `tribune-apres29.jpg` : même but (graine 3,
  15,5 s, image prise 0,9 s après). Avant : public figé, bancs vides.
  Après : spectateurs à des hauteurs différentes (ils sautent), un
  entraîneur devant chaque banc.
- `apres29.jpg` : vue du match (graine 7, 20 s).
- APK de test : `build/android/Demarque-toi-Odin2-graphismes29.apk`
  (signature v2 et v3 vérifiée, archive intacte, non installé sur une
  console).

## Reste à faire (cahier des charges du lot 29)

- Plis des maillots et tissus.
- Crampons détaillés.
- Éclairage d'ambiance (heure, ciel).
- Usure de la pelouse.
- Entraîneurs qui gesticulent (pour l'instant ils suivent seulement le
  ballon des yeux).
- Remplaçants sur les bancs.

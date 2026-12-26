# KEMET — Paramètres Économiques et Équilibrage (`BALANCING.md`)

## 1. Philosophie d'équilibrage

- **Aucune stratégie unique dominante** : les recettes alternatives, la géographie (proximité du Nil vs gisements désertiques) et les moyens de transport (ouvriers, charrettes, bateaux, caravanes) offrent des arbitrages réels.
- **Zéro softlock** : les ressources de départ garantissent toujours la construction de la boucle initiale (Argile + Eau → Briques, Roseaux → Rouleaux de papyrus) et une réserve minimale de 25 briques est protégée avant la construction du premier Atelier de briques.
- **Zéro attente artificielle** : les coûts technologiques et monumentaux augmentent avec la capacité industrielle réelle du joueur.
- **Remboursement à 100 %** : la démolition de routes et bâtiments rembourse intégralement les matériaux dépensés, encourageant la réorganisation industrielle.

---

## 2. Paramètres globaux actuels (`data/balance.tres`)

### Main-d'œuvre et Transports
| Paramètre | Valeur | Unité / Notes |
|---|---:|---|
| Population de base (camp royal) | 10 | Ouvriers disponibles sans logement |
| Vitesse de base d'un ouvrier | 56.0 | px/s (≈ 0.875 tuile/s) |
| Multiplicateur Route en terre | 1.00× | Gratuit |
| Multiplicateur Route pavée | 1.75× | Coût : 2 Blocs taillés |
| Multiplicateur Route royale | 2.30× | Coût : 2 Blocs taillés + 1 Lingot de cuivre |
| Capacité ouvrier à pied | 1 | Unité / trajet |
| Capacité charrette | 4 | Unités / trajet |
| Chargement / déchargement ouvrier | 0.75 / 0.75 | Secondes |
| Chargement / déchargement charrette | 1.25 / 1.25 | Secondes |
| Bonus de vitesse des Rations | +50 % | Extensible à +75 % (Festins de Pharaon) |

### Stock de départ
| Ressource | Quantité initiale |
|---|---:|
| Brique | 65 |
| Autres ressources | 0 |

### Réserves par tuile de gisement (base)
| Gisement | Capacité de base / tuile | Échelle distance |
|---|---:|---|
| Argile | 220–260 | +1.5 % / tuile |
| Roseaux de papyrus | 220 | +1.5 % / tuile |
| Calcaire | 280 | +1.5 % / tuile |
| Minerai de cuivre | 220–320 | +1.5 % / tuile (min. 28 tuiles) |
| Minerai d'étain | 200–360 | +1.5 % / tuile (min. 56 tuiles) |
| Minerai d'or | 180–440 | +1.5 % / tuile (min. 88 tuiles) |
| Eau (Nil / Oasis) | Infini | Renouvelable |

---

## 3. Chaînes de production existantes (Socle v0)

| Bâtiment | Entrées | Sorties | Temps | Débit nominal |
|---|---|---|---:|---:|
| Extracteur d'argile | — | 1 Argile | 2.5 s | 24/min |
| Pompe à eau | — | 1 Eau | 2.0 s | 30/min |
| Récolteur de roseaux | — | 1 Roseau | 3.0 s | 20/min |
| Carrière de calcaire | — | 1 Calcaire | 3.2 s | 18.75/min |
| Champ de blé | — | 1 Blé | 3.5 s | 17.14/min |
| Atelier de briques (T1 / T2) | 1 Argile + 1 Eau | 1 Brique | 3.5 s / ~1.9 s | 17.1 / ~31/min |
| Tailleur de pierre (T1 / T2) | 2 Calcaire | 1 Bloc taillé | 4.0 s / ~2.2 s | 15.0 / ~27/min |
| Atelier de scribes (T1 / T2) | 2 Roseaux | 1 Rouleau | 4.5 s / ~2.5 s | 13.3 / ~24/min |
| Boulangerie (T1 / T2) | 2 Blé + 1 Eau | 1 Ration | 4.5 s / ~2.5 s | 13.3 / ~24/min |
| Fonderie de cuivre | 2 Minerai cuivre + 1 Eau | 1 Lingot cuivre | 5.0 s | 12/min |
| Fonderie de bronze | 2 Lingot cuivre + 1 Minerai étain | 1 Lingot bronze | 6.0 s | 10/min |
| Raffinerie d'or | 2 Minerai or + 1 Lingot bronze | 1 Lingot d'or | 7.0 s | 8.6/min |

*(Les nouvelles chaînes de la Phase 4 et les coûts technologiques de la Phase 5 seront documentés ici au fur et à mesure de leur implémentation.)*

---

## 4. Système de Recherche par Packs Scientifiques (Phase 1 — v0.8.0)

| Pack scientifique | Ère | Atelier | Recette standard | Recette alternative |
|---|---|---|---|---|
| Tablette de savoir (`science_tablet`) | I | Atelier de tablettes | 1 Argile + 1 Rouleau (8 s) | — |
| Manuscrit savant (`science_manuscript`) | II | Scriptorium savant | 1 Rouleau + 1 Bloc taillé + 1 Lingot de cuivre (10 s) | 1 Rouleau + 1 Encre + 1 Lingot de cuivre → 2 (9 s, *Comptabilité royale*) |
| Instrument scientifique (`science_instrument`) | III | Atelier d'instruments | 1 Lingot de bronze + 1 Planche + 1 Cordage (12 s) | — |
| Traité royal (`tech_treatise`) | IV | Académie royale | 2 Rouleaux + 1 Encre (12 s) | 2 Rouleaux + 1 Encre + 1 Lingot d'or → 2 (10 s, *Orfèvrerie*) |

- **Cadence des laboratoires** : *Maison de Vie* T1 = **12 packs/min** (1 pack / 5 s) ; *Grande Maison de Vie* T2 = **24 packs/min** (1 pack / 2,5 s). Cumulables en parallèle.
- **Coûts technologiques** : Ère I (`15–25` Tablettes), Ère II (`30–35` Tablettes + `20` Manuscrits), Ère III (`40–45` Tablettes + `30–35` Manuscrits + `20` Instruments), Ère IV (`55–84` Tablettes + `45–70` Manuscrits + `30–49` Instruments + `20–28` Traités royaux), avec passerelles sans cycle.

---

## Équilibrage — Refonte Boucle de Gameplay (v0.9)

- **Recherche scientifique** : `house_of_life` = 12 packs/min, `grand_house_of_life` = 24 packs/min ; 4 générations de packs (`science_tablet` → `science_manuscript` → `science_instrument` → `tech_treatise`) avec recettes alternatives haute productivité.
- **Prospérité & Menace** : seuil paisible initial < 100 pts ; 5 stades jusqu'à *Capitale impériale* (1 000+ pts) ; `peaceful_mode` verrouille la menace à 0 % et les camps à 0.
- **Défense automatisée** : `guard_post` (rayon 10, puissance 1,2), `watchtower` (rayon 12, surveillance 18), `barracks` (rayon 16, puissance 2,5, expéditions = 3 équipements), `fortified_wall` (rayon 4, puissance 0,6). **0 consommation passive d'équipement au repos**.
- **Crues & Météo** : saisons de 90 s (année = 360 s) : *Montée* ×1,15, *Crue* ×1,45, *Décrue* ×1,55, *Saison sèche* ×0,85 (`irrigation_canal` : ×1,30 sur 8 cases). `flood_dike` protège sur 7 cases.
- **Navigation fluviale** : Barque (cap. 20, 165 px/s), Cargo (cap. 45, 140 px/s), Barge (cap. 90, 115 px/s) ; courant aval ×1,12 / amont ×0,92.
- **Commerce extérieur** : cycles de 45 à 60 s (complète l'industrie sans court-circuiter les chaînes locales), +2,5 prospérité commerciale par échange.
- **Modes de jeu** : *Paisible* (menaces 0, crues ×0,75, gisements ×1,25), *Standard* (×1,0), *Difficile* (menaces ×1,5, crues ×1,35, gisements ×0,80, recherche ×1,25).

---

## Phase 1 (v0.9.2) — Équilibrage des 30 premières minutes

| Paramètre | Avant | Après | Raison |
|---|---|---|---|
| Stock initial (Entrepôt royal) | 65 briques (réserve 0) | **85 briques (réserve protégée 30)** | Empêche le Mastaba de vider les briques de construction initiales |
| `clay_extractor` / `water_pump` / `reed_harvester` | 6,5 s / 6,0 s / 7,0 s | **4,8 s / 5,0 s / 5,5 s** | Évite la famine des ateliers de briques et de scribes dès les 5 premières minutes |
| `brick_workshop` (T1 / T2) | 15 br. · 8,0 s / 4,4 s | **12 br. · 6,0 s / 3,3 s** | Premier flux visible à ~10 briques/min (T2 reste ×1,82 plus rapide) |
| `scribe_workshop` (T1 / T2) | 20 br. · 16,0 s / 8,8 s | **14 br. · 9,0 s / 5,0 s** | Corrige le déséquilibre 2:1 qui étranglait toute la recherche Ère I |
| `tablet_workshop` / `house_of_life` / `royal_depot` | 15 (8,0 s) / 15 / 18 br. | **12 (7,5 s) / 12 / 12 br.** | Permet d'investir dans science et commandes royales entre 10 et 20 min |
| `warehouse` | 30 br. + 20 pierres (`masonry`→`logistics`) | **20 briques (`logistics` racine)** | Débloque la logistique dès 5–10 min sans imposer la maçonnerie d'abord |
| Techs Ère I (`masonry` / `logistics` / `site_planning` / opt.) | 15 / 20 / 25 / 20–25 | **10 / 12 / 15 / 14–18** | 3 ouvertures parallèles dès le début (*Maçonnerie*, *Logistique*, *Tressage*) |
| Commandes royales Ère I | 40 br. / 25 roul. / 20 rations+25 br. | **25 br. / 12 roul. / 15 br.+8 roul.** | Toutes honorables en Ère I sans nécessiter les rations d'Ère II |

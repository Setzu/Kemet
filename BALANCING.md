# KEMET — Paramètres Économiques et Équilibrage (`BALANCING.md`)

## 1. Philosophie d'équilibrage

- **Aucune stratégie unique dominante** : les recettes alternatives, la géographie (proximité du Nil vs gisements désertiques) et les moyens de transport (ouvriers, charrettes, bateaux, caravanes) offrent des arbitrages réels.
- **Démarrage sans briques** — La première cabane d’extraction et le premier atelier de briques coûtent zéro. Les exemplaires supplémentaires coûtent respectivement 4 et 12 briques. La réserve de l’entrepôt initial est de 30 briques.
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
| Brique | 85 |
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
| Techs Ère I (`masonry` / `logistics` / `site_planning` / opt.) | 15 / 20 / 25 / 20–25 | **10 / 12 / 15 / 14–18** | Deux ouvertures (*Maçonnerie*, *Logistique*), puis *Tressage* après *Logistique* |
| Commandes royales Ère I | 40 br. / 25 roul. / 20 rations+25 br. | **25 br. / 12 roul. / 15 br.+8 roul.** | Toutes honorables en Ère I sans nécessiter les rations d'Ère II |

## Nouvelle progression du village

Cinq bâtiments sont disponibles dès le départ. Le joueur découvre le scribe après 30 briques, les tablettes après 10 rouleaux et la Maison de Vie après 6 tablettes. Les chiffres ci-dessous mesurent le placement des fondations et la fin de la première recherche. Chaque ligne représente une partie avec des décisions toutes les dix secondes. Les temps sont indiqués en minutes et secondes.

| Carte | Stock initial | Première brique | Scribe | Tablettes | Maison de Vie | Maçonnerie |
|---|---:|---:|---:|---:|---:|---:|
| 1337 | 85 | 1:20 | 7:50 | 16:50 | 22:40 | 30:30 |
| 4242 | 85 | 1:20 | 9:20 | 21:30 | 28:10 | 36:30 |
| 9001 | 85 | 1:00 | 6:10 | 11:30 | 16:20 | 23:00 |
| 1337 | 0 | 1:30 | 8:10 | 17:10 | 23:10 | 30:50 |
| 4242 | 0 | 1:30 | 9:20 | 22:30 | 29:10 | 37:40 |
| 9001 | 0 | 1:00 | 5:50 | 12:10 | 17:00 | 23:30 |

Le Mastaba atteint le palier 1 dans les trois essais avec 85 briques. Il reste au palier 0 lors de la première recherche dans les trois essais sans stock. Le stock standard est donc conservé. Le joueur peut entièrement reconstruire la chaîne de briques même après avoir épuisé sa réserve.

Le test révèle la zone initiale, prépare les routes, raccorde l’entrepôt, construit un bâtiment à la fois et laisse le Mastaba actif. Il utilise les gisements de la carte et les livraisons des ouvriers. Sur 9001, il prolonge la route isolée de la Maison de Vie. Dans une partie réelle, le joueur doit tracer ce raccordement. Le panneau du chantier signale le problème. L’écart entre les cartes justifie de conserver les seuils de production sans ajouter de délais obligatoires.

Pour reproduire les essais sous Godot 4.7.1, lancer depuis la racine du projet les commandes suivantes.

~~~text
godot --headless --path . --script tests/run_tests.gd
godot --headless --path . --script tests/zero_start.gd -- --extended --standard
godot --headless --path . --script tests/zero_start.gd -- --extended
~~~

Les journaux finaux se trouvent dans tests/bilan_30min/final_*.log. Cette mesure porte sur le plan débutant jusqu’à la première recherche, avec une limite de 45 minutes. Les autres branches et les ères suivantes sont couvertes par les tests fonctionnels et la validation du graphe, sans mesure de durée sur une campagne complète.

## Ordre des livraisons automatiques

Les routes dédiées sont examinées en premier. Les priorités manuelles, les fournisseurs autorisés, les filtres et les réserves sont conservés. À priorité égale, chaque source classe les destinations joignables pour chaque ressource disponible.

1. Les fondations et les améliorations sont servies par date de lancement, puis par identifiant en cas d’égalité. Les quantités en route sont déjà réservées. Un chantier en pause ou inaccessible ne bloque pas la file.
2. Les ateliers qui n’ont pas de quoi lancer leur prochaine recette et les laboratoires actifs sont servis par coût de trajet routier croissant. Les demandes du monument, des commandes et des autres services passent ensuite, avant le remplissage des stocks tampons des ateliers.
3. Le surplus va à l’entrepôt admissible le plus proche par la route. Les entrepôts réexpédient leurs stocks vers les bâtiments demandeurs sans se renvoyer automatiquement les marchandises entre eux.

Le classement s’applique au départ des ouvriers. Une livraison déjà partie poursuit son trajet. La réserve initiale de 30 briques est conservée. Le mode import uniquement interdit les sorties.

Les essais de tests/run_tests.gd couvrent le retrait depuis les entrepôts, les réservations, les chantiers successifs, les distances, les priorités, les filtres et les améliorations des bâtiments de recherche.

## P4 — Rythme, recherche et spécialisations

Ces mesures remplacent celles de la section « Nouvelle progression du village » pour la version actuelle. La carte ne contient plus de Mastaba au départ. Le simulateur utilise le dépôt de départ, trace les routes, construit un bâtiment à la fois avec les ouvriers du jeu et fonde le Mastaba en fin de plan. Il ne crée ni gisements ni marchandises supplémentaires. Les décisions ont lieu toutes les dix secondes. Les plans restent fixes, même en cas de congestion.

### Ouverture sur 30 minutes

Le scribe demande désormais 20 briques produites au lieu de 30, puis l’atelier de tablettes demande 6 rouleaux au lieu de 10 et la Maison de Vie 4 tablettes au lieu de 6. Seule la production cumulée compte. Le stock de départ reste inchangé.

| Mesure sur 5 profils × 3 cartes | Avant | Seuils et coûts seuls | Version finale |
|---|---:|---:|---:|
| Première recherche atteinte | 10/15 | 10/15 | 13/15 |
| Médiane de première recherche | 16 min 40 | 14 min 40 | 14 min 30 |
| Recherches terminées au total | 25 | 29 | 44 |
| Première commande honorée | 6/15 | 5/15 | 6/15 |
| Première étape du Mastaba | 7/15 | 7/15 | 7/15 |

La médiane correspond au huitième essai ordonné sur quinze, avec les jalons non atteints après les temps observés. Les files ne contiennent que quatre ou cinq recherches. Les résultats mesurent donc surtout le démarrage. Les commandes et le Mastaba restent à surveiller. Leurs taux de réussite sont inchangés.

Le moteur fait tourner les expéditeurs de même priorité lorsque les porteurs sont saturés. Les chantiers financés et les priorités explicites gardent la préséance. Les deux échecs restants se produisent pour le profil chercheur sur les cartes 1337 et 9001. Avec une route autour du dépôt reliant ses différentes entrées, les trois essais chercheur terminent une recherche en 11 min 50, 12 min et 13 min. Le guide indique désormais les stocks isolés. Sans briques initiales, le test de reconstruction atteint Maçonnerie en 16 min, 12 min 50 et 27 min 40.

Les données sont dans [le relevé des essais](tests/bilan_30min/p4_progression.csv). Les séries old, new, check et connected désignent respectivement la référence, les seuls coûts et seuils, la version finale et la variante routière. Les temps sont en secondes. −1 signifie que le jalon est hors de la fenêtre. Les profils décrivent des plans de construction, sans spécialisation active.

### Coûts scientifiques en mode standard

| Périmètre | Tablettes | Manuscrits | Instruments | Traités | Total |
|---|---:|---:|---:|---:|---:|
| Grande Pyramide, 24 recherches avant | 745 | 437 | 224 | 48 | 1 454 |
| Grande Pyramide, 24 recherches après | 434 | 270 | 174 | 48 | 926 |
| Arbre entier avant | 1 542 | 998 | 584 | 168 | 3 292 |
| Arbre entier après | 858 | 588 | 438 | 168 | 2 052 |

Les quatre ères demandent respectivement 48, 208, 292 et 378 unités sur le chemin critique. Le volume de traités est conservé pour maintenir le rôle de l’Académie. La réduction de 36,3 % du nombre d’unités sur ce chemin ne prédit pas la durée réelle de la campagne. Les matières premières, capacités des laboratoires et transports ont des coûts distincts.

### Rentabilité relative

Le modèle de [balance_model.gd](tests/balance_model.gd) mesure le gain de temps sur un travail fixe par rapport à Équilibre. Chaque activité représente une part du temps initial divisée par son multiplicateur. La composante commerciale prend la moyenne des rapports de quantité des six offres, arrondis inclus. Les commandes royales, stocks pleins, transports à vide, pénuries et travaux parallèles sont exclus. Un nombre négatif indique un ralentissement.

| Orientation | Activité dominante avant → après | Commerce | Alimentation | Chantiers | Fret | Mixte |
|---|---:|---:|---:|---:|---:|---:|
| Économie | 9,7 → 10,4 % | 10,4 % | −0,1 % | −3,4 % | −0,1 % | 0,9 % |
| Agriculture | 12,5 → 10,2 % | 1,1 % | 10,2 % | −0,2 % | −0,2 % | 0,9 % |
| Industrie | 10,1 → 9,1 % | 0,6 % | −9,2 % | 9,1 % | 1,5 % | 1,3 % |
| Logistique | 8,5 → 8,8 % | 1,9 % | 1,9 % | −1,4 % | 8,8 % | 1,8 % |

Les quatre choix sont les meilleurs chacun dans leur scénario. L’écart entre leurs gains spécialisés passe de 4 à 1,6 point. Ces projections ne remplacent pas un test de campagne. La durée d’engagement reste de trois minutes de simulation.

### Reproduire les mesures actuelles

Avec Godot 4.7.1, depuis la racine du projet, exécuter les commandes suivantes.

```powershell
godot --headless --path . --script res://tests/sim_pacing_benchmark.gd
godot --headless --path . --script res://tests/sim_pacing_benchmark.gd -- --connected --profile researcher
godot --headless --path . --script res://tests/zero_start.gd -- --extended
godot --headless --path . --script res://tests/balance_model.gd
```

## Commandes royales et Mastaba

La première commande facultative demande 12 briques sans délai. Elle rapporte 6 pierres taillées, 3 tablettes et 8 points de prospérité. Les contrats chronométrés attendent un Comptoir royal achevé et actif avant acceptation. Les livraisons royales passent après la construction et la production, avant le monument à priorité égale.

Les fondations passent de 60 à 30 briques. Le deuxième palier reste à 150 briques et 60 pierres taillées cumulées. Le chantier complet coûte toujours 300 briques, 150 pierres taillées et 50 rouleaux. Le deuxième palier demande donc 120 briques supplémentaires au lieu de 90.

Sur cinq profils et trois cartes (1337, 4242, 9001), en 30 minutes, les premières commandes terminées passent de 6 à 12 sur 15 et les fondations de 7 à 10. La première technologie reste atteinte dans 13 cas sur 15. Ces parcours automatisés ne mesurent ni la fin du chantier ni le comportement de joueurs humains. Voir [les relevés par parcours](tests/bilan_30min/royal_progression.csv), où -1 indique un jalon non atteint.

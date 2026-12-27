# KEMET — Journal des Modifications (`CHANGELOG.md`)

Toutes les modifications notables de la refonte majeure de Kemet sont consignées dans ce fichier, phase par phase.

## [0.9.10] — Polissage visuel (Argile, Sable, POI, Gardes, Poissons animés) & Équilibrage `×1`
- **Atmosphère vivante & Vie industrielle (`Main`, `WorldRenderer`, `HudController`)** :
  - **Traces de pas du personnage** (`footprint_sandal.png`) alternées gauche/droite, adaptées au sable et aux chemins de terre, s'effaçant doucement en 8 s.
  - **Vols d'ibis sacrés du Nil** survolant périodiquement la carte avec battement d'ailes et ombre projetée au sol, **ombres de nuages dérivantes** ultra-douces sur le désert, **reflets scintillants** sur le Nil, **sillage d'écume en V** derrière les bateaux en navigation et **poussières/étincelles de chantier** pendant les travaux.
  - **Plans de zone (`Ctrl+C` / `Ctrl+V`)** : glissez pour copier une zone entière de bâtiments (hors monuments) et de routes avec leurs recettes, priorités et configurations d'entrepôts, puis collez-la en fondations physiques avec prévisualisation fantôme en direct (vert/rouge).
  - **Particules d'activité diégétiques** : fumées légères sur les fours/fonderies/briqueteries/boulangeries actifs et poussières discrètes sur les extracteurs/ateliers en production.
- **Assets & Animations (`WorldRenderer`)** :
  - Nouveaux gisements d'**argile en relief 3D** (`rocks_clay.png` branché sur `ROCK_SHEETS`) et **sable v2** (`deposit_sand.png` normalisé `512×512`).
  - **6 sprites dédiés pour les POI d'exploration** (`assets/sprites/pois/*.png`) avec ombre portée, état fouillé et cartouche lapis-lazuli/or lisible.
  - **Expéditions royales animées** (`assets/sprites/guards/guard_walk.png`, cycle de marche 4 frames orienté) remplaçant définitivement le cercle cyan.
  - **Bancs de poissons animés façon *Age of Empires*** (`assets/tiles/fish_swim.png`) : 1 à 4 poissons (selon la réserve restante) nageant en orbite fluide avec ondulation de queue, ombre sous-marine et ronds dans l'eau.
  - **Aperçu des rayons de couverture au placement** pour les bâtiments défensifs (Poste de garde, Tour de guet, Caserne), la Pépinière et l'Obélisque de prospection.
- **Gisements équilibrés (`WorldGenConfig`, `WorldGenerator`)** :
  - Amas de départ compacts (`~6–12` tuiles, `~450–1 000` unités) incitant à l'exploration, avec gisements extérieurs plus compacts mais à richesse croissante avec la distance (`richness_distance_scale = 0,025`).
- **Rythme en vitesse `×1` pure (`Main`, `HudController`, `GameBalance`, `RiverLogisticsSystem`)** :
  - Suppression définitive des vitesses `×2` et `×3` et du bloc de boutons de vitesse en haut à droite du HUD.
  - Ouvriers plus vifs en `×1` (`worker_base_speed` `56 → 72 px/s`, chargement/déchargement `0,75 → 0,50 s`, charrettes `1,25 → 0,85 s`).
  - Flotte fluviale revalorisée pour la carte `160×112` (Barque `24` u. à `195 px/s`, Cargo `55` u. à `170 px/s`, Barge `110` u. à `145 px/s`).

## [0.9.9] — Réduction de la taille de la carte de 50 % & Optimisation HUD en vitesse ×3
- **Taille de carte réduite de 50 % (`WorldGenConfig`, `SectorManager`, `WorldGenerator`, `GameBalance`)** :
  - Grille réduite de `14×10` chunks (`224×160` = `35 840` tuiles) à `10×7` chunks (`160×112` = `17 920` tuiles — exactement **−50,0 % de surface**).
  - Distances de progression des gisements (cuivre `22`, étain `42`, or `64`), nombre de filons, oasis (`4`), branches secondaires du Nil et camps de bandits (`5`, distance min `26`) rééquilibrés proportionnellement pour conserver une exploration riche sur chaque graine.
  - Les anciennes sauvegardes en `224×160` restent pleinement compatibles grâce aux dimensions sérialisées.
- **Correctif majeur de lag en vitesse ×3 (`Main`)** :
  - Fusion (coalescing) des rafraîchissements `economy_changed` vers `HudController.refresh_economy_and_locks()` à une cadence maximale de `~6 Hz` (`0,16 s`), éliminant la reconstruction complète des pastilles du HUD (`queue_free()` + `.new()`) plusieurs fois par frame en vitesse accélérée.
- **Tests (`tests/run_tests.gd`)** : assertions de taille de carte et minimap ajustées à `160×112` (**58/58 tests verts**).

## [0.9.8] — Collisions terrestres & Contournement de l'eau pour les Brigands et Expéditions
- **Pathfinding & Collisions (`TerrainPathfinder`, `ThreatDefenseSystem`)** :
  - Ajout de `TerrainPathfinder.find_cell_path()` (A* terrestre contournant l'eau et les bâtiments solides).
  - Les pillards (`bandit_raiders`) et les expéditions de sécurité (`expeditions`) suivent désormais un véritable itinéraire terrestre et sont soumis aux **mêmes règles de collision que le joueur** (Nil strictement infranchissable, bâtiments solides avec marge Squeak Through de `13 px`, glissement sur les coins, fondations traversables).
- **Tests (`tests/run_tests.gd`)** : ajout de `test_bandits_respect_water_and_building_collisions` (**58/58 tests verts**).

## [0.9.7] — Indicateurs HUD : Saison du Nil, Jalon industriel repliable & Cloche de notifications
- **Barre supérieure & HUD (`HudController`)** :
  - Pastille compacte **Saison du Nil / Météo** (`🌊 Montée` / `🌊 Crue` / `🌿 Décrue` / `☀ Sèche` / `🌪 Tempête`) avec infobulle de prévision météo à 30 s et accès direct au Tableau de bord.
  - **Cloche de notifications (`🔔`)** affichant le compteur d'alertes regroupées (`NotificationManager`), ouvrant un panneau déroulant avec recentrage caméra (`◎`) et fermeture individuelle (`✕`).
  - **Encart repliable du Jalon industriel facultatif** sous la poche du personnage, avec bouton `−` / `+` et suivi en direct.
- **Tests (`tests/run_tests.gd`)** : ajout de `test_hud_season_milestone_and_notifications` (**57/57 tests verts**, validé en 720p/1080p/1440p).

## [0.9.6] — Équilibrage anti-famine des chaînes parallèles & Inspecteurs Ports / Chantier naval / Comptoir
- **Logistique équitable anti-famine (`SimulationEngine`)** : revalorisation du poids du niveau de stock interne (`load * 95`) et bonus de priorité naturelle (`-320` si stock vide, `-120` si 1 unité) entre consommateurs de même priorité, empêchant un atelier proche d'affamer une chaîne parallèle plus éloignée (ex. Argile entre Briqueterie et Atelier de tablettes).
- **Inspecteurs dédiés (`HudController`)** : ajout de contrôles interactifs directement dans l'inspecteur des **Ports fluviaux** (créer/supprimer des lignes fluviales, armer Barque/Cargo/Barge avec coût et état en direct), du **Chantier naval** (armer des navires sur les lignes actives) et du **Comptoir commercial** (contrats actifs et accès rapide aux offres étrangères).
- **Tests (`tests/run_tests.gd`)** : ajout de `test_fair_consumer_balancing_and_port_trade_inspector` (**56/56 tests verts**).

## [0.9.5] — Suppression de la mécanique de défrichage et des obstacles de décor
- **Génération & Sauvegardes (`WorldGenerator`, `SaveManager`)** : suppression complète de la génération des obstacles à défricher (palmiers, rochers, broussailles, ossements, débris) sur la carte ; les anciennes sauvegardes contenant des entrées `decor` sont chargées proprement sans les restaurer.
- **Interface & Contrôles (`HudController`, `Main`, `WorldRenderer`)** : retrait du bouton **« Défricher »** dans la barre d'outils, du raccourci `C`, de la ligne dédiée dans l'aide (`F1`) et des infobulles de défrichage.
- **Tests (`tests/run_tests.gd`)** : `test_terrain_clutter_and_clearing()` mis à jour pour garantir 0 obstacle à défricher à la génération et au chargement (**55/55 tests verts**).

## [0.9.4] — Codex / Wiki Interactif des Ressources et Bâtiments
- **Refonte de la fenêtre Ressources en Codex hyperlié** (`scripts/ui/resource_inventory_panel.gd`, `scripts/ui/hud_controller.gd`) :
  - Cliquer sur n'importe quelle ressource dans la fenêtre **Ressources** (`I`) — ou directement sur une pastille favorite dans la barre supérieure du HUD — ouvre sa fiche **Codex** détaillée sur le panneau droit.
  - **Fiche Ressource** : statistiques temps réel (stock, transit, prod/min, cons/min), sources naturelles et gisements, ateliers & recettes alternatives productrices, offres de commerce extérieur, ateliers consommateurs, bâtiments qui l'utilisent en construction/amélioration, technologies et monuments.
  - **Fiche Bâtiment** : illustration, catégorie, empreinte, règle de placement, technologie requise, coût de construction, amélioration T2, toutes ses recettes (ingrédients et sorties cliquables), capacité d'habitation/recherche/défense et étapes monumentales.
  - **Navigation hyperliée complète** : chaque ressource et chaque bâtiment affiché est cliquable, avec bouton **« ← Retour »** pour remonter l'historique de navigation.
- **Tests (`tests/run_tests.gd`)** : ajout de `test_resource_codex_wiki_navigation` (**55/55 tests verts**).

## [0.9.3] — Confort de déplacement : Squeak Through, Corner Sliding & Fondations traversables
- **Collisions fluides du personnage** (`scripts/player.gd`) :
  - **Squeak Through** : marge de collision de `13 px` par bord sur les bâtiments non monumentaux (dégageant un passage de `26 px` entre deux bâtiments collés pour un personnage de `20 px` de diamètre, tout en gardant le cœur des bâtiments, les monuments et le Nil strictement infranchissables).
  - **Glissement automatique sur les coins (*Corner Sliding*)** : aide directionnelle jusqu'à `22 px` pour s'engager fluidement dans les ruelles et interstices sans accrocher les angles.
  - **Fondations & petits décors traversables** : le personnage peut traverser librement les chantiers non terminés (`is_under_construction`) ainsi que les broussailles, ossements et petits débris (`scrub`, `bones`, `ruins`).
- **Tests (`tests/run_tests.gd`)** : ajout de `test_player_squeak_through_corner_slide_and_foundations` (**54/54 tests verts**).

## [0.9.2] — Phase 1 (Rythme & Boucle de Gameplay) : Rééquilibrage des 30 premières minutes & Jalons industriels
- **Suppression du goulot initial de briques et anti-blocage** (`balance.tres`, `game_balance.gd`, `simulation_engine.gd`) :
  - Stock initial de l'Entrepôt royal porté de `65` → `85` briques avec **réserve protégée par défaut de 30 briques** (`min_reserve[&"brick"] = 30`) empêchant le Mastaba d'absorber tout le capital de construction initial.
  - Coûts et cadences harmonisés pour les 30 premières minutes : `clay_extractor` (`6,5s` → `4,8s`), `water_pump` (`6,0s` → `5,0s`), `reed_harvester` (`7,0s` → `5,5s`), `brick_workshop` (`15` → `12` briques, `8,0s` → `6,0s` ; T2 `4,4s` → `3,3s`), `scribe_workshop` (`20` → `14` briques, `16,0s` → `9,0s` ; T2 `8,8s` → `5,0s`), `tablet_workshop` (`15` → `12` briques, `8,0s` → `7,5s`), `house_of_life` (`15` → `12` briques), `royal_depot` (`18` → `12` briques), `warehouse` (`30 briques + 20 pierres` → `20 briques`).
- **Déverrouillage parallèle de l'Ère I & Commandes royales accessibles** (`logistics.tres`, `tech_expansion.gd`, `royal_commission_system.gd`) :
  - **`Logistique`** (`logistics`) devient une technologie racine parallèle à **`Maçonnerie`** (`masonry`) sans prérequis obligatoire, permettant 3 ouvertures stratégiques dès l'Ère I (*Maçonnerie*, *Logistique*, *Tressage*).
  - Coûts scientifiques Ère I recalibrés (`masonry` 15→10, `logistics` 20→12, `site_planning` 25→15, branches optionnelles 20→14, avancées 25→18) et commandes royales Ère I accessibles sans ressources d'Ère II.
- **Jalons industriels intermédiaires (`IndustrialMilestoneSystem`)** (`scripts/core/systems/industrial_milestone_system.gd`, `industrial_dashboard_panel.gd`, `save_manager.gd`) :
  - 6 jalons facultatifs contextualisés (briqueterie auto, main-d'œuvre ≥ 16, chaîne scientifique, 1re technologie, 1re commande royale, fondations du Mastaba) avec suivi de progression non intrusif et persistance `SaveManager`.
- **Simulation 5 profils × 3 graines** (`tests/sim_pacing_benchmark.gd`) & **53/53 tests verts** (`tests/run_tests.gd`).

## [0.9.1] — Déplacement des structures construites (hors monuments principaux)
- **Simulation (`SimulationEngine`)** : ajout de `can_relocate_building_start()`, `can_relocate_building()` et `relocate_building()` permettant de repositionner gratuitement n'importe quel bâtiment achevé (y compris par décalage d'une seule case recouvrant son ancienne empreinte) en conservant intact son `id`, ses stocks internes, sa recette, ses priorités, ses routes logistiques/fluviales et ses contrats commerciaux, avec rappel propre des ouvriers en transit (zéro perte ni duplication).
- **Restrictions cohérentes** : interdit pour tous les monuments (`Category.MONUMENT` : Mastaba, Pyramides, Grand Temple, Palais, Obélisque monumental), les chantiers en cours de construction et les bâtiments en cours d'amélioration ; respecte strictement les règles de terrain, gisements, eau et brouillard.
- **Interface & contrôles (`HudController`, `Main`)** : ajout du bouton **« ⇄ Déplacer »** dans l'inspecteur, du raccourci **`M`** sur une structure sélectionnée, de l'aperçu fantôme avec validation en direct, et annulation propre par clic droit / `Échap`.
- **Tests (`tests/run_tests.gd`)** : ajout de `test_building_relocation_preserves_state_and_blocks_monuments` (**53/53 tests verts**).

## [0.9.0] — Phases 12 à 15 (Boucle de Gameplay) : Notifications Hiérarchisées, Équilibrage, Benchmarks & Validation Globale
- **Phase 12 — Centre de notifications hiérarchisées (`NotificationManager`)** (`scripts/core/systems/notification_manager.gd`) :
  - Hiérarchisation par gravité (`CRITICAL` > `WARNING` > `INFO`), regroupement automatique des alertes répétitives par `group_key` (anti-spam avec compteur), focus caméra direct (`world_pos`) et disparition automatique à la résolution (`resolve_group()`).
  - Raccordement unifié de toutes les alertes (`ThreatDefenseSystem`, `RoyalCommissionSystem`, `EnvironmentSystem`) dans `SimulationEngine`.
- **Phases 13 à 15 — Équilibrage, Benchmarks complets & Validation de bout en bout** (`tests/run_tests.gd`, documentation complète) :
  - Ajout de `test_phases12_to_15_long_run_notifications_and_benchmarks` : validation de la hiérarchie/regroupement des notifications, intégrité `SaveManager` sur 302 bâtiments avec les 11 sous-systèmes actifs, et benchmark réel mesuré :
    - **200 bâtiments + 20 améliorations simultanées** : `2,12 ms/tick` (20 ticks = 42,3 ms).
    - **302 bâtiments avec l'ensemble des 11 sous-systèmes actifs** : `1,48 ms/tick` (40 ticks = 59,0 ms).
  - **52/52 tests automatisés verts** (`ALL TESTS PASSED`, zéro fuite ObjectDB, audit exhaustif du catalogue de construction validé à 100 %).

## [0.8.10] — Phase 11 (Boucle de Gameplay) : Modes de Jeu & Personnalisation
- **Module `GameModeConfig`** (`scripts/data/game_mode_config.gd`) :
  - 3 préréglages complets (**Mode Paisible**, **Mode Standard**, **Mode Difficile**) + paramètres personnalisables (fréquence des menaces, événements naturels, sévérité des crues, abondance des gisements, multiplicateur de coût scientifique).
  - Sélecteur de mode intégré dans le Menu Principal (`main_menu.gd`) transmis via `SettingsManager.pending_game_mode` et persisté dans `SaveManager`.
  - Test `test_phase11_game_modes_peaceful_hard_and_save` validant la viabilité du mode paisible, le mode difficile et la persistance (**51/51 tests verts**).

## [0.8.9] — Phase 10 (Boucle de Gameplay) : Monuments de Grande Échelle & Projets Endgame
- **Nouveaux projets monumentaux multi-étapes** (`industrial_expansion.gd`, `data_registry.gd`, `hud_controller.gd`) :
  - **Obélisque monumental** (`grand_obelisk`, 3×3, 2 étapes, Ère III), **Grand Temple de Rê** (`solar_temple`, **5×5**, 3 étapes multi-filières, Ère IV), **Palais royal de Memphis** (`royal_palace`, **5×5**, 3 étapes endgame post-Grande Pyramide).
  - Périmètre multi-points de livraison (jusqu'à 20 cases adjacentes pour les monuments 5×5) ; coexistence propre avec la chaîne principale Mastaba → Pyramide à degrés → Grande Pyramide (`get_monument_building()` priorise `active_monument_id`).
- **Tests & assets** (`MISSING_ASSETS.md`, `tests/run_tests.gd`) : ajout de `test_phase10_monumental_scale_endgame_and_multi_delivery` (**50/50 tests verts**).

## [0.8.8] — Phase 9 (Boucle de Gameplay) : Expansion Territoriale & Spécialisation Régionale
- **Module `RegionalDistrictSystem`** (`scripts/core/systems/regional_district_system.gd`) :
  - Détection automatique des centres industriels par secteur et par composante de réseau routier (`RoadNetwork`), classification par spécialisation (*Capitale monumentale*, *Centre scientifique*, *Centre portuaire & commercial*, *Garnison frontalière*, *Avant-poste d'extraction*, *Complexe industriel*), calcul des débits locaux et des alertes locales.
  - Renommage personnalisé facultatif des régions, boutons de navigation caméra rapide **« Aller »** dans le Tableau de bord (onglet *Calques & Routes*), persistance `SaveManager`, et test `test_phase9_regional_districts_networks_and_save` (**49/49 tests verts**).

## [0.8.7] — Phase 8 (Boucle de Gameplay) : Commerce Extérieur & Contrats Automatisés
- **Module `TradeSystem`** (`scripts/core/systems/trade_system.gd`) :
  - 6 partenaires commerciaux évolutifs sur 4 Ères (*Nubie*, *Oasis de l'Ouest*, *Sinaï*, *Byblos*, *Pays de Pount*, *Royaume de Koush*).
  - Bâtiment **Comptoir commercial** (`trading_post`, catégorie *Logistique*, débloqué par `logistics`) et compatibilité native avec les **Ports fluviaux** (`river_port`).
  - Contrats d'échange automatisés respectant strictement la réserve minimale d'exportation (`min_export_reserve`) et le plafond d'importation (`max_import_cap`), cadence limitée par cycle de caravane (complète l'industrie sans la court-circuiter), et alimentation du `trade_prosperity_bonus`.
- **Interface, persistance & tests** (`industrial_dashboard_panel.gd`, `save_manager.gd`, `MISSING_ASSETS.md`, `tests/run_tests.gd`) :
  - Onglet **« Commandes & Commerce »** enrichi avec les offres étrangères et la création de contrats en un clic, persistance `SaveManager`, et test `test_phase8_external_trade_contracts_thresholds_and_save` (**48/48 tests verts**).

## [0.8.6] — Phase 7 (Boucle de Gameplay) : Navigation & Logistique Fluviale sur le Nil
- **Module `RiverLogisticsSystem`** (`scripts/core/systems/river_logistics_system.gd`) :
  - 3 catégories de navires construits à partir de véritables matériaux industriels (planches, cordages, voiles, poutres) : **Barque de transport** (cap. 20), **Bateau de marchandises** (cap. 45), **Grande barge du Nil** (cap. 90).
  - Lignes fluviales configurables entre **Ports fluviaux du Nil** (`river_port`, catégorie *Logistique*, bord du Nil) et **Chantier naval** (`shipyard`, produisant des `ship_parts`).
  - Influence réelle du courant du Nil (aval/amont) et de la météo (`EnvironmentSystem` : vents favorables, crues, tempêtes de sable) ; récupération physique en tas au sol si un port est supprimé pendant un trajet.
- **Rendu, calque, persistance & tests** (`world_renderer.gd`, `industrial_dashboard_panel.gd`, `save_manager.gd`, `MISSING_ASSETS.md`, `tests/run_tests.gd`) :
  - Rendu des navires sur le Nil, nouveau calque **`RIVER_ROUTES`** dans le Tableau de bord, persistance dans `SaveManager`, et test `test_phase7_river_ports_boats_multimodal_and_save` (**47/47 tests verts**).

## [0.8.5] — Phase 6 (Boucle de Gameplay) : Environnement Dynamique, Crues du Nil & Irrigation
- **Module `EnvironmentSystem`** (`scripts/core/systems/environment_system.gd`) :
  - Cycle prévisible des saisons du Nil (*Akhet — Montée des eaux* → *Crue du Nil* → *Peret — Décrue fertile* → *Shemou — Saison sèche*) influençant la fertilité agricole et la logistique sans destruction arbitraire.
  - Événements dynamiques positifs et négatifs avec prévision 30 s à l'avance : *Tempête de sable*, *Récolte exceptionnelle*, *Vents favorables du Nil*, *Caravane de passage*.
  - Nouvelles infrastructures : **Digue du Nil** (`flood_dike`, protection 7 cases contre les ralentissements de crue/tempête) et **Canal d'irrigation** (`irrigation_canal`, +30 % fertilité agricole sur 8 cases même en saison sèche).
- **Interface, persistance & tests** (`industrial_dashboard_panel.gd`, `save_manager.gd`, `MISSING_ASSETS.md`, `tests/run_tests.gd`) :
  - Affichage de la saison du Nil et des prévisions météo dans le Tableau de bord, persistance dans `SaveManager`, et test `test_phase6_nile_floods_irrigation_sandstorms_and_save` (**46/46 tests verts**).

## [0.8.4] — Phase 5 (Boucle de Gameplay) : Commandes Royales & Comptoir Royal
- **Module `RoyalCommissionSystem`** (`scripts/core/systems/royal_commission_system.gd`) :
  - Contrats royaux facultatifs évolutifs selon l'Ère (I à IV) : 3 offres disponibles, jusqu'à 2 commandes actives simultanément, délais optionnels sans sanction punitive en cas d'expiration ou d'abandon.
  - Bâtiment dédié **Comptoir royal** (`royal_depot`, catégorie *Logistique*, débloqué dès l'Ère I) qui configure automatiquement ses filtres d'importation (`IMPORT_ONLY`) sur les ressources requises par les commandes actives.
  - Livraisons 100 % physiques par les ouvriers (ou manuellement via `E`), récompenses physiques livrées au Comptoir (`salvage_piles`) et bonus de `trade_prosperity_bonus`.
- **Interface, persistance & tests** (`industrial_dashboard_panel.gd`, `save_manager.gd`, `MISSING_ASSETS.md`, `tests/run_tests.gd`) :
  - Nouvel onglet **« Commandes Royales »** dans le Tableau de bord industriel (offres, commandes en cours, progression, abandon).
  - Persistance dans `SaveManager` et test `test_phase5_royal_commissions_physical_delivery_and_save` (**45/45 tests verts**).

## [0.8.3] — Phase 4 (Boucle de Gameplay) : Exploration Physique & Points d'Intérêt Procéduraux
- **Module `ExplorationPoiSystem`** (`scripts/core/systems/exploration_poi_system.gd`) :
  - Génération déterministe de 6 types de points d'intérêt (*Ruines anciennes*, *Campement abandonné*, *Oasis cachée*, *Ancien village*, *Tombeau oublié*, *Temple oublié*).
  - Les vestiges avancés (*Tombeau oublié*, *Temple oublié*) requièrent des outils industriels (`copper_tools` / `bronze_tools`) ou la technologie correspondante.
  - Exploration physique avec la touche **`E`** (`player.gd`) : révèle la région environnante et dépose les récompenses physiquement au sol sous forme de tas récupérables (`salvage_piles`).
- **Rendu, persistance & tests** (`world_renderer.gd`, `save_manager.gd`, `tests/run_tests.gd`) : marqueurs visuels sur la carte, persistance complète dans `SaveManager`, et test `test_phase4_exploration_pois_tools_and_persistence` (**44/44 tests verts**).

## [0.8.2] — Phase 3 (Boucle de Gameplay) : Bandits, Industrie Militaire & Défense Automatisée
- **Industrie militaire & équipements** (`industrial_expansion.gd`, `data_registry.gd`) :
  - 4 équipements militaires réutilisant les chaînes existantes : **Bouclier en bois** (`wood_shield`), **Arme en cuivre** (`copper_weapon`), **Arme en bronze** (`bronze_weapon`), **Arc & flèches** (`bow_arrows`).
  - **Armurerie** (`armory`, 4 recettes sélectionnables par ère) + 4 infrastructures défensives dans le nouvel onglet **« Défense »** (`DOCK_CAT_DEFENSE`) : **Poste de garde** (débloqué dès le début, rayon 10), **Tour de surveillance** (débloquée dès le début, surveillance 18), **Caserne royale** (Ère II, expéditions automatisées), **Muraille de brique** (Ère I).
- **Module `ThreatDefenseSystem`** (`scripts/core/systems/threat_defense_system.gd`, `game_balance.gd`) :
  - Camps de bandits procéduraux dans le désert (à distance sûre du départ), découvrables par exploration ou Tour de surveillance.
  - Pillards ciblant les convois et infrastructures isolées selon la prospérité ; interception entièrement automatique par les postes de garde (**usure uniquement en cas d'interception réelle**, zéro consommation passive).
  - Expéditions de sécurité automatisées depuis la Caserne royale pour neutraliser durablement un camp et récupérer le butin au sol ; désactivation complète en `peaceful_mode`.
- **Rendu, calque, interfaces & Save v9** (`world_renderer.gd`, `hud_controller.gd`, `industrial_dashboard_panel.gd`, `save_manager.gd`) :
  - Rendu des camps découverts, pillards et expéditions + nouveau calque **`DEFENSE_COVERAGE`** (couverture verte + zones dangereuses rouges).
  - Inspecteur défensif dédié, suivi des camps avec boutons *Localiser* et *Expédition* dans le Tableau de bord, et persistance **`SaveManager` v9**.
  - Assets manquants consignés dans `MISSING_ASSETS.md` ; ajout de `test_phase3_bandits_defense_and_expeditions` (**43/43 tests verts**, 200 bât./20 amélio. = 2,01 ms/tick).

## [0.8.1] — Phase 2 (Boucle de Gameplay) : Prospérité et Attractivité du Royaume
- **Module `ProsperitySystem`** (`scripts/core/systems/prosperity_system.gd`) :
  - Calcul lissé (anti-pics exploitables) de la prospérité du royaume à partir de **7 facteurs réels** : population, infrastructures & niveaux, volume de production/min, richesses précieuses (plafonnées), monuments achevés, territoire exploré et activité commerciale (hook Phase 8).
  - **5 stades progressifs** (*Petit village*, *Colonie prospère*, *Centre industriel*, *Grande cité*, *Capitale impériale*) et calcul de la **menace / attractivité extérieure (0–100 %)** à la manière de la pollution de Factorio, avec support natif du `peaceful_mode` (0 % menace tout en conservant la prospérité).
- **Interface & persistance** (`hud_controller.gd`, `industrial_dashboard_panel.gd`, `save_manager.gd`) :
  - Pastille cliquable `✦ Prospérité` dans la barre supérieure (intégrée au calcul de largeur disponible en 720p/1080p/1440p) + nouvel onglet **« Prospérité & Menace »** dans le Tableau de bord industriel détaillant les 7 facteurs.
  - Persistance dans `SaveManager` v8 et test automatisé `test_phase2_prosperity_smoothing_tiers_and_ui` (**42/42 tests verts**).

## [0.8.0] — Phase 1 (Boucle de Gameplay) : Packs Scientifiques, Maisons de Vie Laboratoires & File d'Attente
- **4 ressources scientifiques progressives** (`industrial_expansion.gd`, `data_registry.gd`, `tech_expansion.gd`) :
  - Ère I : **Tablette de savoir** (`science_tablet`, *Atelier de tablettes* : `1 Argile + 1 Rouleau de papyrus`, débloqué dès le début).
  - Ère II : **Manuscrit savant** (`science_manuscript`, *Scriptorium savant* : `1 Rouleau + 1 Bloc taillé + 1 Lingot de cuivre`, + recette alternative à l'encre `×2`).
  - Ère III : **Instrument scientifique** (`science_instrument`, *Atelier d'instruments* : `1 Lingot de bronze + 1 Planche + 1 Cordage`).
  - Ère IV : **Traité royal** (`tech_treatise`, *Académie royale* : `2 Rouleaux + 1 Encre`, + recette dorée `×2` à l'or).
  - Rééquilibrage sans cycle des 40 technologies sur ces 4 packs multi-générations (les technologies avancées conservent l'utilité des anciennes chaînes).
- **Maisons de Vie laboratoires à cadence/min** (`building_data.gd`, `building_instance.gd`, `simulation_engine.gd`, `hud_controller.gd`) :
  - *Maison de Vie* (Niv. 1 : **12 packs/min**) et *Grande Maison de Vie* (Niv. 2 : **24 packs/min**, améliorable via *Comptabilité royale*).
  - Consommation progressive des packs physiquement livrés, parallélisation réelle sur plusieurs laboratoires, suspension automatique en cas de pénurie, et inspecteur affichant capacité, efficacité et réserve locale.
- **File d'attente des recherches & métriques** (`simulation_engine.gd`, `tech_tree_panel.gd`, `save_manager.gd`) :
  - Ajout avec prérequis automatiques en ordre topologique (`queue_research`), réorganisation respectant les dépendances (`move_research_in_queue`), retrait avec nettoyage des dépendants (`remove_from_research_queue`), pause/reprise sans perte de progression (`set_research_paused`), et enchaînement automatique.
  - Bandeau de file d'attente, débit scientifique (`réel / capacité packs/min`) et diagnostics de goulots intégrés dans l'Arbre des Savoirs ; persistance `SaveManager` v8.
- **Assets manquants** (`MISSING_ASSETS.md`) : 7 icônes/sprites dédiés listés explicitement sans génération PIL de substitution.
- **Tests** (`tests/run_tests.gd`) : ajout de `test_phase1_science_packs_labs_and_research_queue` (**41/41 tests verts**, 200 bât./20 amélio. = 1,99 ms/tick).

## [0.7.2] — Correctif Catalogue : Maison de Vie & Onglet « Savoirs »
- **Catalogue de construction & onglet « Savoirs »** (`hud_controller.gd`) : ajout de `BuildingData.Category.RESEARCH` dans `_rebuild_toolbar()` et `_tool_matches_dock_category()`, création du nouvel onglet dédié **« Savoirs »** (`DOCK_CAT_KNOWLEDGE`) regroupant la *Maison de Vie* et les ateliers du savoir (`scribe_workshop`, `ink_workshop`, `academy`).
- **Accessibilité début de partie** (`industrial_expansion.gd`) : *Maison de Vie* débloquée dès le début sans prérequis technologique, coût ajusté à **15 briques** (avec son sprite dédié `assets/sprites/buildings/house_of_life.png`).
- **Inspecteur de la Maison de Vie** (`hud_controller.gd`) : affichage de la recherche active, de sa progression globale et du détail par ressource (*livrées / réservées / en transit / manquantes*).
- **Avertissement explicite dans l'Arbre des Savoirs** (`tech_tree_panel.gd`) : bandeau d'alerte visible tant qu'aucune *Maison de Vie* opérationnelle n'est construite.
- **Audit exhaustif du catalogue & test nouvelle partie** (`tests/run_tests.gd`) : `test_new_game_maison_de_vie_catalog_to_first_research` vérifie que **100 % des bâtiments constructibles enregistrés** sont présents dans le catalogue, rattachés à un onglet dédié et dotés d'un sprite, et valide le parcours complet depuis une nouvelle partie (pose depuis le catalogue → raccordement routier → construction → première recherche débloquée par livraisons manuelles et automatiques ; **40/40 tests verts**).

## [0.7.1] — Correctifs de Cohérence Logistique (Améliorations Physiques, Proximité Maison de Vie & Réserves)
- **Améliorations physiques des bâtiments** (`building_instance.gd`, `simulation_index.gd`, `simulation_engine.gd`, `hud_controller.gd`, `main.gd`) :
  - Demander une amélioration génère désormais une demande logistique physique ; les ouvriers réservent et acheminent les matériaux requis tandis que le bâtiment **continue de produire normalement**.
  - Une fois les matériaux livrés, les bâtisseurs interviennent et la production est **temporairement suspendue** pendant les travaux, puis reprend automatiquement avec conservation intégrale des stocks internes, de la recette, des priorités, des charrettes et de la configuration logistique.
  - Annulation d'amélioration (`cancel_building_upgrade`) restituant 100 % des matériaux déjà livrés sous forme de tas physique au sol (zéro duplication/perte).
  - Inspecteur mis à jour avec suivi par matériau (*livrées / réservées / en transit / manquantes*), progression des travaux et bouton d'annulation.
- **Proximité Maison de Vie pour les contributions manuelles** (`simulation_engine.gd`, `tech_tree_panel.gd`) :
  - `is_player_near_research_building()` vérifie que le personnage est à portée d'une *Maison de Vie* opérationnelle avant d'autoriser `contribute_to_tech()`.
  - Le bouton de contribution manuelle de l'arbre des savoirs est désactivé à distance avec une infobulle explicative ; la sélection de recherche et l'approvisionnement automatique par les ouvriers restent accessibles depuis toute la carte.
- **Exception volontaire pour les routes & protection des réserves** (`simulation_engine.gd`) :
  - Les routes en terre restent gratuites et les routes pavées/royales restent instantanées par prélèvement sur le réseau connecté (exception de confort documentée), tout en respectant strictement `get_exportable_count()` (réserves minimales protégées `min_reserve` et mode `IMPORT_ONLY`).
- **Sécurisation des méthodes globales & migration des sauvegardes** (`save_manager.gd`) :
  - Persistance complète des améliorations en cours (`is_upgrading`, `upgrade_paid`, `upgrade_progress`) dans `SaveManager` v7.
  - Migration automatique des anciens `global_stock` abstraits (sauvegardes pré-v7) vers les entrepôts physiques ou tas récupérables.
- **Tests & performance** (`tests/run_tests.gd`) : ajout de `test_logistics_consistency_upgrades_research_and_reserves` couvrant les 12 scénarios + benchmark **200 bâtiments / 20 améliorations simultanées à 1,93 ms/tick** (**39/39 tests verts**).

## [0.7.0] — Consolidation Logistique Physique, Contrôles, Maison de Vie & Recyclage
- **Refonte des interactions et contrôles** (`main.gd`, `hud_controller.gd`, `player.gd`) :
  - Clic gauche en mode Sélection réservé strictement à l'inspection des bâtiments.
  - Touche `E` dédiée exclusivement aux interactions physiques du personnage (récolte, ramassage de matériaux, transferts manuels) ; nouveaux raccourcis `G` (*Économie & Diagnostics*) et `I` (*Inventaire global des ressources*).
  - Clic droit dédié à l'annulation d'outil, à la désélection et au déplacement de caméra (ne déclenche plus jamais de démolition). Suppression uniquement via l'outil dédié (`X` / `0` / `Suppr`) ou l'inspecteur.
- **Suppression de la téléportation des ressources** (`simulation_engine.gd`, `road_network.gd`) :
  - Suppression de la trésorerie abstraite téléportée au profit d'un **Entrepôt royal de départ physique** (65 briques) ; `get_global_stock()` devient un indicateur économique en lecture seule complété par `get_physical_stock_breakdown()` et `get_network_accessible_stock()`.
  - Routes pavées/royales, améliorations T2 et rations consomment exclusivement sur le réseau connecté local (ou la poche du joueur à portée).
- **Approvisionnement physique des chantiers & bâtisseurs topologiques** (`building_instance.gd`, `simulation_index.gd`, `terrain_pathfinder.gd`) :
  - Les fondations sont indexées comme destinations logistiques en $O(1)$ ; les ouvriers y acheminent physiquement les matériaux avant l'intervention des bâtisseurs.
  - Nouveau `TerrainPathfinder` A* garantissant que les bâtisseurs hors route respectent strictement le Nil, les bâtiments et les obstacles.
- **Construction à distance** (`tech_expansion.gd`, `main.gd`) : nouvelle technologie *Planification des chantiers* (`site_planning`, Ère I) débloquant le placement de fondations à distance dans tous les secteurs découverts.
- **Recherche physique via la Maison de Vie** (`industrial_expansion.gd`, `simulation_engine.gd`, `tech_tree_panel.gd`) :
  - Nouveau bâtiment **Maison de Vie** (`house_of_life`, `Category.RESEARCH`, sprite dédié `house_of_life.png`, constructible dès le début sans prérequis tech) recevant physiquement les livraisons de recherche par ouvriers ou manuellement via `E`.
  - L'arbre technologique distingue désormais les quantités **livrées**, **réservées / en transit** et **en poche**.
- **Démolition et recyclage physique** (`game_balance.gd`, `simulation_engine.gd`, `world_renderer.gd`) :
  - Coefficients configurables (`foundation_cancel_recovery_ratio = 1.0`, `finished_building_recovery_ratio = 0.70`, `road_dismantle_recovery_ratio = 0.75`) + récupération à 100 % des stocks internes sous forme de **tas de matériaux physiques au sol** (`salvage_piles`) ramassables via `E`.
- **Confort de construction & diagnostics** (`main.gd`, `world_renderer.gd`, `diagnostics_analyzer.gd`) : copie de configuration complète à la pipette/duplication (`export_building_template` / `apply_building_template` prêts pour les futurs blueprints), aperçu des connexions routières, annulation rapide `Ctrl+Z`, diagnostics de chantiers et de recherche.
- **Audit des chaînes industrielles** (`INDUSTRIAL_AUDIT.md`) : inventaire complet des 48 ressources, 47 bâtiments, 14 recettes et 40 technologies.
- **SaveManager v7 & tests** (`save_manager.gd`, `tests/run_tests.gd`) : persistance des `salvage_piles`, réservations, chantiers et recherches physiques + `test_physical_logistics_overhaul_all_scenarios` (38/38 tests verts).

## [0.6.2] — Refonte de la Disposition et de l'Ergonomie de l'Arbre Technologique
- **Algorithme DAG hiérarchique à largeur bornée** (`scripts/ui/tech_tree_panel.gd`) : refonte complète de la mise en page de la *Maison de Vie* pour une progression exclusivement verticale sur 3 à 4 colonnes adaptatives à l'espace disponible (aucun défilement horizontal requis), regroupement par affinité de branche et barycentre des prérequis, sans jamais modifier les dépendances réelles.
- **Routage orthogonal par couloirs sans traversée de cartes** (`_route_all_edges_corridors`) : tracés orthogonaux propres empruntant les couloirs horizontaux inter-rangées et verticaux inter-colonnes, zéro traversée de cartes, mise en évidence simultanée des prérequis (turquoise) et des technologies dépendantes (or) au survol ou à la sélection, avec forte atténuation (20 %) des connexions hors sujet.
- **Cartes compactes et lisibles** (`scripts/ui/tech_tree_card.gd`) : réduction des cartes à `226×90` (illustration `46×46`, titre multi-ligne sans troncature, pastille d'état, coûts compacts, barre de progression fine) ; descriptions et déblocages conservés dans le panneau de détails latéral.
- **Zoom, panoramique et panneau de détails repliable** : ajout du zoom réel (`55 %` à `135 %`, boutons `−`, `100 %`, `+`, `⇔ Ajuster`, `Ctrl+Molette`), déplacement par cliquer-glisser, vue d'ensemble de l'ère actuelle à l'ouverture, boutons d'accès direct aux 4 ères conservés, et panneau latéral de détails repliable (`Détails ▶` / `◀ Détails`).
- **Validation automatisée (39 à 150 technologies) & vérification visuelle** : ajout de `test_tech_tree_dag_layout_scaling_and_zoom` validant 39, 60, 100 et 150 technologies (0 chevauchement de cartes, 0 traversée de cartes par les arêtes, largeur bornée, monotonie verticale des ères, zoom et repli) + inspection visuelle sur captures réelles en 1280×720, 1920×1080 et 2560×1440 (37/37 tests verts).

## [0.6.1] — Refonte UI, Illustrations et Interfaces Complètes des Phases 2 à 4
- **Barre supérieure à favoris épinglés** (`hud_controller.gd`, `settings_manager.gd`) : remplacement de l'affichage exhaustif qui débordait par un système de ressources favorites épinglables, dynamiquement plafonné à l'espace disponible (`clip_contents` + recalcul sur redimensionnement) et persisté dans `user://settings.cfg`. Les indicateurs de population, vitesse et boutons restent toujours visibles.
- **Inventaire économique global** (`scripts/ui/resource_inventory_panel.gd`) : nouveau bouton « Ressources » ouvrant une fenêtre défilable organisée en 8 catégories (*Matières premières*, *Construction*, *Agriculture & Alimentation*, *Bois & Menuiserie*, *Textile*, *Métallurgie*, *Artisanat*, *Savoir & Administration*), avec icône spécifique, stock, en transit, prod/min, cons/min, recherche, filtres (*Masquer non découvertes*, *Masquer stock nul*) et bouton d'épinglage `★/☆`.
- **Catalogue de construction sans débordement** (`hud_controller.gd`) : ajout d'un `ScrollContainer` horizontal fluide (molette incluse), zone fixe indépendante pour *Sélection / Défricher / Supprimer*, barre de recherche de bâtiments et bornage strict de largeur garantissant zéro chevauchement avec la minimap et les boutons bas-droite même avec 100+ bâtiments.
- **53 illustrations dédiées** : création de 20 sprites zénithaux 90° (`256×256`) dans `assets/sprites/buildings/` et 33 icônes (`64×64`) dans `assets/icons/resources/` dans la palette chaleureuse Clanfolk / Égypte antique, avec fallback de chargement direct dans `AssetLibrary`.
- **Interfaces complètes des Phases 2 à 4** :
  - `scripts/ui/inspector_logistics_section.gd` : configuration complète d'entrepôt (modes, 5 préréglages, filtres/min/max/réserve par ressource), distribution Auto/Personnalisé, fournisseurs/destinations préférés, créateur/gestionnaire de routes logistiques, sélecteur de recettes alternatives et télémétrie individuelle du bâtiment.
  - `scripts/ui/industrial_dashboard_panel.gd` : tableau de bord à 3 onglets (Graphiques historiques 1m/5m/15m + débits, Diagnostics cliquables avec localisation caméra, et activation des 8 calques d'information de `WorldRenderer`).
- **Tests multi-résolutions & montée en charge UI** (`test_ui_resolutions_100_resources_100_buildings_and_assets`) : validation automatisée en **1280×720**, **1920×1080** et **2560×1440** avec **100 ressources épinglées et 100 bâtiments débloqués** + vérification de présence de 100 % des assets PNG (36/36 tests verts).

## [0.6.0] — Phase 5 : Refonte de la Progression Technologique
- **`TechData.branch`** & **`TechExpansion`** (`scripts/data/tech_expansion.gd`) : enrichissement de l'arbre vertical de 16 à **39 technologies** réparties sur les **4 Ères** (*Argile et Limon*, *Cuivre*, *Bronze*, *Âge d'Or*) et **8 branches interconnectées** (*Agriculture*, *Logistique*, *Métallurgie*, *Construction*, *Artisanat*, *Administration*, *Exploration*, *Navigation*), avec spécialisations optionnelles et déblocages industriels réels.
- **Validateur automatique de graphe DAG** (`TechExpansion.validate_tech_and_content_graph`) : vérifie l'absence de dépendances circulaires, la monotonie des ères, et la validité de toutes les références de ressources, bâtiments et recettes.
- Ajout de `test_phase5_tech_tree_dag_and_branches` (35/35 tests verts).

## [0.5.0] — Phase 4 : Expansion des Chaînes Industrielles
- **`RecipeData`** (`scripts/data/recipe_data.gd`) : système de recettes sélectionnables par atelier avec gestion sécurisée des coproduits (un coproduit saturé ne bloque jamais la production principale).
- **`IndustrialExpansion`** (`scripts/data/industrial_expansion.gd`) : passage de 15 à **48 ressources**, de 26 à **46 bâtiments** et **14 recettes alternatives / coproduits** couvrant les 6 filières : Construction (sable, briques cuites, pierre polie, granite, mortier, plâtre), Bois (bois brut, planches, poutres, charbon, menuiserie, roues, éléments navals), Textile (lin, fibres, cordages, tissus, voiles, paniers), Métallurgie (outils cuivre/bronze, composants, objets précieux), Alimentation (orge, farine, pain, dattes, poissons, huile) et Savoir (encre, documents, traités, archives).
- **`SaveManager`** : persistance de `active_recipe_id` par bâtiment.
- Ajout de `test_phase4_industrial_chains_recipes_and_coproducts` (34/34 tests verts).

## [0.4.0] — Phase 3 : Statistiques et Diagnostics Industriels
- **`StatisticsTracker`** (`scripts/core/systems/statistics_tracker.gd`) : suivi par ressource (production/min, consommation/min, net, transporté/min, en transit, stock, capacité), séries historiques échantillonnées toutes les 5 s sur fenêtres 1 min / 5 min / 15 min, heatmap de densité de trafic routier, et métriques individuelles par bâtiment (théorique vs réel, taux d'activité, manque d'entrées, saturation de sortie, efficacité logistique).
- **`DiagnosticsAnalyzer`** (`scripts/core/systems/diagnostics_analyzer.gd`) : détection automatique de 8 catégories de goulots d'étranglement (`MISSING_ROAD`, `NO_DESTINATION`, `MISSING_RAW_MATERIALS`, `INSUFFICIENT_TRANSPORT`, `STORAGE_SATURATED`, `WORKER_SHORTAGE`, `EXCESSIVE_DISTANCE`, `UNBALANCED_PRODUCTION`) avec coordonnées et ID de bâtiment pour focalisation directe.
- **`WorldRenderer` — Calques d'information** : 8 calques facultatifs (`GOODS_FLOW`, `TRAFFIC_DENSITY`, `UNDER_SUPPLIED`, `SATURATED`, `STORAGE_ZONES`, `LOGISTICS_NETWORK`, `FERTILITY`, `NATURAL_RESOURCES`).
- Ajout de `test_phase3_statistics_diagnostics_and_overlays` (33/33 tests verts).

## [0.3.0] — Phase 2 : Logistique Configurable
- **`LogisticsConfig`** (`scripts/core/systems/logistics_config.gd`) : configuration par entrepôt (modes *Bidirectionnel*, *Importation seule*, *Exportation seule*, ressources autorisées/interdites, stock minimal souhaité, plafond maximal, réserve minimale non exportable, priorités de réception/expédition, et 5 préréglages : `balanced`, `construction_depot`, `raw_materials`, `import_hub`, `export_hub`) et par bâtiment (mode *Auto* par défaut vs *Personnalisé*, fournisseurs/destinations préférés, objectifs de stockage).
- **`LogisticsRoute`** (`scripts/core/systems/logistics_route.gd`) : liaisons logistiques dédiées (origine, destination, ressources filtrées, quantité cible maintenue à destination, priorité, mode de transport *Auto/Ouvrier/Charrette*, condition de départ *Immédiat/Charge complète/Au-dessus de réserve*).
- **Prévention des problèmes logistiques** : blocage des routes circulaires inverses, respect strict des plafonds/réserves, nettoyage automatique des routes et préférences lors de la suppression d'un bâtiment.
- **`SaveManager` v6** : persistance complète de `LogisticsConfig` et `LogisticsRoute` avec rétrocompatibilité v1–v5.
- Ajout de `test_phase2_configurable_logistics_and_routes` (32/32 tests verts).

## [0.2.0] — Phase 1 : Consolidation Technique et Performances
- **`RoadNetwork`** : remplacement du Dijkstra $O(V^2)$ par un **A* à tas binaire min-heap** avec heuristique Manhattan admissible, ajout d'un calcul de **composantes connexes** rejetant les paires inatteignables en $O(1)$, et cache de chemins borné (8 192 entrées).
- **`SimulationIndex`** (`scripts/core/systems/simulation_index.gd`) : création d'un module d'indexation temps réel maintenant en $O(1)$ l'ordre de priorité des bâtiments, les consommateurs partitionnés par `(composante routière, ressource)`, les compteurs d'ouvriers/bâtisseurs, la population, les stocks agrégés, les comptes de bâtiments par type, les bonus technologiques et la disponibilité des gisements.
- **`WorldGrid` & `WorldRenderer`** : ajout d'un index spatial par chunks 16×16 (`deposits_by_chunk`, `roads_by_chunk`, `decor_by_chunk`) permettant au rendu de ne parcourir que les chunks visibles.
- **`SimulationEngine`** : élimination des tris par tick, backoff court sur les dispatches saturés, cadencement des statuts de diagnostic à 4 Hz (avec invalidation immédiate sur événement).
- **Benchmarks de montée en charge** (`tests/bench_scale.gd`) : scaling strictement linéaire $O(N)$ mesuré de 20 à 5 000 bâtiments (1 001 bâtiments / 1 745 ouvriers en 10,05 ms/tick ; 5 001 bâtiments / 8 745 ouvriers en 53,4 ms/tick).
- Ajout de `test_phase1_astar_components_and_spatial_index` (31/31 tests verts).

## [0.1.0] — Phase 0 : Audit, Documentation & Socle de Tests
- Audit complet du code existant (`SimulationEngine`, `RoadNetwork`, `WorldGrid`, `WorldGenerator`, `SectorManager`, `WorldRenderer`, `SaveManager`, `Minimap`, `HudController`, `TechTreePanel`, `tests/run_tests.gd`).
- Création de la documentation racine : `GAME_DESIGN.md`, `TECHNICAL_ARCHITECTURE.md`, `ROADMAP.md`, `BALANCING.md`, `CHANGELOG.md`.
- Modernisation de la suite de tests (`tests/run_tests.gd`) pour le monde procédural 224×160 : 30/30 tests passent à 100 %.

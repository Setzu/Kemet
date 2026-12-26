# KEMET — Architecture Technique (`TECHNICAL_ARCHITECTURE.md`)

## 1. Vue d'ensemble du moteur

- **Moteur** : Godot 4.7.1 (`GL Compatibility`, 2D pur).
- **Langage** : GDScript fortement typé (`class_name`, types explicites).
- **Séparation logique / vue** : toute la simulation tourne dans des classes `RefCounted` pures (`scripts/core/`), indépendantes du framerate et testables en mode `--headless`.

---

## 2. Diagnostic initial (pré-Phase 1)

L'audit complet du projet existant a mis en évidence :
1. **`SimulationEngine` monolithique (2 454 lignes)** cumulant économie, production, stocks, logistique, construction, recherche, population, monuments et exploration.
2. **Goulots d'étranglement algorithmiques identifiés** :
   - Tri `sort_custom` de tous les bâtiments à chaque tick (20 Hz).
   - Recherche de destination logistique en $O(B^2)$ par tick avec appels répétés à `RoadNetwork.find_path`.
   - `_update_building_statuses()` exécuté à 20 Hz sur tous les bâtiments, appelant `_has_any_reachable_consumer` ($O(B^2)$) et `grid.get_connected_deposit_cells` (BFS par tuile) à chaque tick.
   - Comptages d'ouvriers (`_count_workers_for_home`, `_count_workers_heading_to`, `_count_builders_for_site`) en $O(W)$ à l'intérieur de boucles sur $B$ bâtiments → $O(B \cdot W)$.
   - `get_global_stock()` et `get_total_population()` parcourant l'intégralité de `buildings` à chaque appel.
   - `RoadNetwork._compute_weighted_path()` utilisant une liste non triée ($O(V^2)$) sans heuristique A* ni détection de composantes connexes.
   - `WorldRenderer` parcourant tous les dictionnaires `grid.deposits` et `grid.roads` du monde entier (224×160) à chaque frame.
3. **Suite de tests désynchronisée** : `tests/run_tests.gd` reposait encore sur l'ancienne carte fixe 70×42 alors que `WorldGenerator` génère désormais une carte procédurale de 224×160 tuiles.

---

## 3. Architecture cible modulaire (orientée données)

```text
scripts/
├── data/                         # Ressources immuables (.tres)
│   ├── item_data.gd
│   ├── recipe_data.gd            # (Phase 4) Recettes multi-sorties / alternatives
│   ├── building_data.gd
│   ├── tech_data.gd
│   ├── game_balance.gd
│   ├── world_gen_config.gd
│   └── data_registry.gd
├── core/
│   ├── world_grid.gd             # Grille éparse + index par chunk (dépôts, routes, bâtiments)
│   ├── world_generator.gd        # Génération procédurale par chunks déterministe
│   ├── sector_manager.gd         # Brouillard de guerre (bitmap RLE) et secteurs
│   ├── road_network.gd           # A* avec tas binaire + composantes connexes + cache borné
│   ├── building_instance.gd      # État d'instance d'un bâtiment + config logistique
│   ├── worker_agent.gd           # Agent de transport / construction
│   ├── save_manager.gd           # Sérialisation JSON versionnée et migrations
│   ├── simulation_engine.gd      # Façade orchestratrice & boucle fixe (20 Hz)
│   └── systems/                  # Sous-systèmes spécialisés (Phase 1+)
│       ├── simulation_index.gd   # Index temps-réel O(1) (stocks, pop, ouvriers, consommateurs, chunks)
│       ├── logistics_system.gd   # Attribution des missions, routes configurables, anti-boucles
│       ├── production_system.gd  # Production, recettes, coproduits, cache de gisements
│       ├── construction_system.gd# Financement des chantiers & dispatch des bâtisseurs
│       ├── research_system.gd    # Arbre technologique, cache de bonus, recherche auto
│       ├── statistics_tracker.gd # (Phase 3) Historiques & métriques par ressource/bâtiment
│       └── diagnostics_analyzer.gd # (Phase 3) Détection automatique des goulots
├── view/
│   ├── asset_library.gd
│   ├── camera_controller.gd
│   └── world_renderer.gd         # Rendu 2D cullé par chunks + calques d'information
└── ui/
    ├── hud_controller.gd
    ├── tech_tree_panel.gd
    ├── minimap.gd
    └── ...                       # Panneaux statistiques, logistique, plans
```

---

## 4. Responsabilités clés et garanties de performance

### 4.1 `SimulationIndex` (`scripts/core/systems/simulation_index.gd`)
Maintient de façon incrémentale (mise à jour sur mutation, invalidation paresseuse) :
- `warehouse_stock_by_item: Dictionary` et `output_stock_by_item: Dictionary` → `get_global_stock()` en $O(1)$.
- `housing_population: int` et `total_worker_demand: int` → `get_total_population()` en $O(1)$.
- `workers_by_home: Dictionary` (`building_id -> int`), `workers_heading_to: Dictionary` (`building_id -> int`), `builders_by_site: Dictionary` (`site_id -> int`) → comptages en $O(1)$.
- `consumers_by_item: Dictionary` (`item_id -> Array[int]`) et `storage_building_ids: Array[int]` → recherche de destination restreinte aux seuls bâtiments acceptant la ressource au lieu de tous les bâtiments.
- `priority_ordered_building_ids: Array[int]` → trié uniquement lorsqu'un bâtiment est ajouté, supprimé ou change de priorité (au lieu de 20 fois par seconde).
- `extractor_deposit_cache: Dictionary` (`building_id -> bool`) → invalidé uniquement lors de la déplétion d'une tuile ou placement/retrait.

### 4.2 `RoadNetwork` (`scripts/core/road_network.gd`)
- **Composantes connexes** (`_road_components: Dictionary` `Vector2i -> int`, `_building_components: Dictionary` `int -> Array[int]`) calculées à la demande / après invalidation : deux bâtiments sans composante routière commune sont rejetés en **$O(1)$** sans lancer de recherche de chemin.
- **A* avec tas binaire min-heap** : complexité $O((V + E) \log V)$ avec heuristique admissible `Manhattan * COST_ROYAL`.
- **Cache de chemins borné** (éviction contrôlée au-delà d'un seuil pour éviter une croissance mémoire infinie sur 5 000 bâtiments).

### 4.3 `WorldGrid` — Index spatial par chunks
- Indexation des `deposits`, `roads`, `decor` et `buildings` par chunk (`Vector2i = cell / 16`) pour que `WorldRenderer` n'itère que sur les chunks visibles par la caméra (en $O(\text{visible})$ au lieu de $O(\text{monde})$).

### 4.4 Cadencement de la simulation
- Simulation découplée du framerate (`SIM_TICK_DT = 0.05` s, soit 20 Hz).
- Les bâtiments éloignés hors-écran continuent de produire et de recevoir des livraisons exactement comme ceux à l'écran.
- `_update_building_statuses()` est exécuté à fréquence réduite (ex. 4 Hz ou sur événement) au lieu de 20 Hz, car les drapeaux de statut servent au diagnostic/UI et non à la physique des ticks.

---

## 5. Résultats des benchmarks de montée en charge

Mesures réelles effectuées via `tests/bench_scale.gd` (Godot 4.7.1 `--headless`, clusters industriels complets actifs avec extraction, transformation, stockage et transport physique) :

| Scénario | Bâtiments | Ouvriers actifs | Temps moyen / tick (1×, budget 50 ms) | Temps / step (3×, 3 ticks) | Débit sim. théorique (1×) | Statut |
|---|---:|---:|---:|---:|---:|---|
| Village | 21 | 35 | **0,215 ms** | 0,696 ms | 4 655 FPS | **Validé** |
| Bourg | 101 | 175 | **1,100 ms** | 3,205 ms | 909 FPS | **Validé** |
| Cité industrielle | 501 | 875 | **5,070 ms** | 15,704 ms | 197 FPS | **Validé (60 FPS même en ×3)** |
| Métropole | 1 001 | 1 745 | **10,052 ms** | 31,307 ms | 99,5 FPS | **Validé (20 % du budget 20 Hz)** |
| Stress test impérial | 5 001 | 8 745 | **53,437 ms** | 162,779 ms | 18,7 FPS | **Validé (scaling $O(N)$ linéaire)** |

### Limites restantes identifiées
- À 5 001 bâtiments et 8 745 ouvriers, le coût dominant devient la boucle GDScript de mise à jour cinématique de chaque `WorkerAgent` (`_tick_workers`) et le parcours des 5 001 bâtiments à 20 Hz. Une éventuelle extension GDExtension/C++ ou un regroupement par convois (charrettes/caravanes/bateaux réduisant le nombre d'agents individuels pour un même débit) permettra de dépasser confortablement les 5 000 bâtiments en temps réel.

---

## 6. Modules de logistique physique (Consolidation v0.7.0)
- **`TerrainPathfinder`** (`scripts/core/systems/terrain_pathfinder.gd`) : A* grille à tas binaire min-heap pour les bâtisseurs hors route, interdisant toute traversée du Nil, des bâtiments et des décors infranchissables tout en privilégiant les routes.
- **Indexation unifiée des destinations** (`SimulationIndex.ensure_consumers`) : indexe en $O(1)$ par `(composante routière, ressource)` les ateliers, monuments, obélisques, **chantiers en construction** et **Maisons de Vie** (`Category.RESEARCH`).
- **Modèles de configuration prêts pour les blueprints** : `SimulationEngine.export_building_template()` / `apply_building_template()` sérialisent et réappliquent recette, priorité, charrettes et `LogisticsConfig`.
- **`ProsperitySystem`** (`scripts/core/systems/prosperity_system.gd`) : évalue à 1 Hz (lissage exponentiel `alpha = 0.12`) les 7 facteurs de prospérité, le stade du royaume et l'indice de menace extérieure (0 % sous 100 pts ou en mode paisible), avec persistance `SaveManager` v8.
- **Persistance `SaveManager` v7** : sauvegarde et restaure `salvage_piles`, réservations, marchandises en transit, chantiers, améliorations physiques en cours (`is_upgrading`, `upgrade_paid`, `upgrade_progress`), progression des recherches et configurations logistiques, et migre automatiquement les anciens `global_stock` abstraits (v1–v6) vers les entrepôts physiques ou tas récupérables.
- **Exceptions autorisées de consommation immédiate** :
  1. `place_road()` (routes pavées et royales) : utilise `spend_cost_local()` qui respecte strictement la composante routière connectée et les réserves protégées (`get_exportable_count()`).
  2. `_step_ration_buff()` : consomme 1 ration physique exportable sur le réseau principal via `consume_local_physical_stock()`.
  3. `place_building(..., instant_build=true)` : réservé exclusivement à l'initialisation du monde (`setup_starting_map`) et aux tests unitaires ; jamais utilisé par le joueur en partie.
  4. `consume_global_stock()` / `spend_cost()` : conservées uniquement pour rétrocompatibilité tests/initialisation ; aucune mécanique de gameplay ne les appelle plus.

---

## Extension Architecturale — Refonte Boucle de Gameplay (v0.9)

### Nouveaux sous-systèmes découplés (`scripts/core/systems/`)
- `prosperity_system.gd` : calcul lissé des 7 facteurs de prospérité et du niveau de menace.
- `threat_defense_system.gd` : camps de bandits procéduraux, pillards, interception automatique (usure uniquement sur escarmouche) et expéditions de sécurité.
- `exploration_poi_system.gd` : 6 archétypes de POI procéduraux, fouille conditionnée par outils/techs, butin physique (`salvage_piles`).
- `royal_commission_system.gd` : contrats royaux facultatifs évolutifs et synchronisation automatique des filtres d'importation des `royal_depot`.
- `environment_system.gd` : cycle prévisible des 4 saisons du Nil, prévisions météo à 30 s, modificateurs agricoles/logistiques, protection par digues et irrigation par canaux.
- `river_logistics_system.gd` : ports fluviaux, chantiers navals, 3 classes de navires, transport physique multimodal influencé par le courant et la météo.
- `trade_system.gd` : contrats commerciaux automatisés avec seuils min/max sur `trading_post` et `river_port`.
- `regional_district_system.gd` : analyse des centres industriels par secteur et composante `RoadNetwork`.
- `notification_manager.gd` : file d'alertes hiérarchisées (`CRITICAL`/`WARNING`/`INFO`) avec regroupement par `group_key`.
- `scripts/data/game_mode_config.gd` : préréglages *Paisible*, *Standard*, *Difficile* et personnalisation.

### Benchmarks mesurés (Godot 4.7.1 headless, v0.9, 11 sous-systèmes actifs)
- **200 bâtiments + 20 améliorations physiques simultanées** : `2,12 ms/tick` (20 ticks = 42,3 ms).
- **302 bâtiments full-stack (tous les 11 sous-systèmes actifs)** : `1,48 ms/tick` (40 ticks = 59,0 ms).
- **Suite de validation** : **52/52 tests automatisés verts** (`tests/run_tests.gd`), zéro téléportation, persistance `SaveManager` v9 intégrale.

# KEMET — Journal des Modifications (`CHANGELOG.md`)

Toutes les modifications notables de la refonte majeure de Kemet sont consignées dans ce fichier, phase par phase.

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

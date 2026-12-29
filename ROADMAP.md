# KEMET — Feuille de Route (`ROADMAP.md`)

## Vue d'ensemble et graphe de dépendances

```text
[Socle & Docs + Réparation Tests]
        │
        ▼
[Phase 1 : Consolidation Technique & Performances]
        │
        ├──────────────────────────────┐
        ▼                              ▼
[Phase 2 : Logistique Configurable]  [Phase 3 : Statistiques & Diagnostics]
        │                              │
        └──────────────┬───────────────┘
                       ▼
        [Phase 4 : Expansion Chaînes Industrielles]
                       │
                       ▼
        [Phase 5 : Refonte Progression Technologique]
                       │
        ┌──────────────┼──────────────────────┐
        ▼              ▼                      ▼
[Phase 6 : Nil]  [Phase 7 : Irrigation]  [Phase 8 : Plans & Auto-Construction]
        │              │                      │
        └──────────────┼──────────────────────┘
                       ▼
        [Phase 9 : Exploration & Districts]
                       │
                       ▼
        [Phase 10 : Population & Travail]
                       │
                       ▼
        [Phase 11 : Monuments & Endgame]
                       │
                       ▼
        [Phase 12 : Rejouabilité & Personnalisation]
                       │
                       ▼
        [Phase 13 : Direction Artistique & Audio]
                       │
                       ▼
        [Phase 14 : Équilibrage & Validation Globale]
```

---

## État d'avancement des phases

### Socle technique et logistique physique (Terminé — v0.1 → v0.7.2)

| Phase | Intitulé | Dépendances | Statut | Notes |
|---|---|---|---|---|
| S0 | Analyse, Documentation & Réparation des tests | — | **Terminée** | 5 documents créés + suite de tests sur monde procédural 224×160 |
| S1 | Consolidation technique & performances | S0 | **Terminée** | Index O(1) (`SimulationIndex`), A* tas binaire + composantes connexes, rendu cullé par chunks, benchmarks 20→5000 en scaling linéaire (1 000 bât. = 10,05 ms) |
| S2 | Logistique configurable | S1 | **Terminée** | Entrepôts configurables (`LogisticsConfig` + 5 préréglages), préférences bâtiments, routes logistiques dédiées (`LogisticsRoute`), anti-boucles, persistance v6 |
| S3 | Statistiques & diagnostics industriels | S1, S2 | **Terminée** | `StatisticsTracker` (1m/5m/15m, stats bâtiments, heatmap trafic), `DiagnosticsAnalyzer` (8 causes cliquables), 8 calques dans `WorldRenderer` |
| S4 | Expansion des chaînes industrielles | S1, S2 | **Terminée** | 48 ressources, 47 bâtiments, `RecipeData` (14 recettes alternatives & coproduits sans blocage) sur 6 filières industrielles |
| S5 | Arbre technologique DAG vertical, HUD & Logistique physique intégrale | S4 | **Terminée** | 40 techs sur 4 Ères / 8 branches, arbre DAG vertical compact + zoom/pan, zéro téléportation, chantiers & améliorations physiques, `TerrainPathfinder`, *Maison de Vie*, recyclage physique (`salvage_piles`), Save v7, 40/40 tests verts |

---

### Refonte majeure de la boucle de gameplay (Phases 1 à 15)

| Phase | Intitulé | Dépendances | Statut | Notes |
|---|---|---|---|---|
| 1 | Refonte du système de recherche | Socle S5 | **Terminée** | 4 packs scientifiques (Ères I–IV) + 3 ateliers dédiés, Maisons de Vie laboratoires (12 & 24 packs/min) en parallèle, file d'attente complète avec prérequis auto + pause/reprise + UI, Save v8, 41/41 tests verts |
| 2 | Prospérité et attractivité du royaume | Phase 1 | **Terminée** | `ProsperitySystem` (7 facteurs lissés, 5 stades, menace extérieure 0–100 %, support `peaceful_mode`), pastille HUD + onglet *Prospérité & Menace* dans le Dashboard, Save v8, 42/42 tests verts |
| 3 | Bandits, industrie militaire et défense automatisée | Phase 2 | **Terminée** | `ThreatDefenseSystem` (camps procéduraux, interception auto sans usure passive, expéditions Caserne, mode paisible), 4 équipements + Armurerie + 4 bâtiments défensifs, onglet *Défense*, calque `DEFENSE_COVERAGE`, Save v9, 43/43 tests verts |
| 4 | Exploration physique et découvertes (POI) | Socle S5, Phase 3 | **Terminée** | `ExplorationPoiSystem` (6 types de POI procéduraux : ruines, camps, oasis, villages, tombeaux/temples à outils cuivre/bronze), fouille via `E`, récompenses physiques au sol + révélation de carte, Save v9, 44/44 tests verts |
| 5 | Commandes royales et objectifs secondaires | Phase 1, 2 | **Terminée** | `RoyalCommissionSystem` (contrats évolutifs Ères I–IV, zéro sanction punitive), bâtiment **Comptoir royal** (`royal_depot`) à livraison physique auto-filtrée, onglet *Commandes Royales* dans le Dashboard, Save v9, 45/45 tests verts |
| 6 | Environnement dynamique et imprévus | Phase 2 | **Terminée** | `EnvironmentSystem` (cycle prévisible des 4 saisons du Nil, tempêtes de sable + événements positifs avec prévision 30 s), bâtiments **Digue du Nil** & **Canal d'irrigation**, affichage Dashboard, Save v9, 46/46 tests verts |
| 7 | Navigation et logistique fluviale sur le Nil | Phase 1, 6 | **Terminée** | `RiverLogisticsSystem` (Barque 20 / Cargo 45 / Barge 90 construits physiquement, lignes configurables, courant du Nil + météo), **Port fluvial** & **Chantier naval**, rendu navires + calque `RIVER_ROUTES`, Save v9, 47/47 tests verts |
| 8 | Commerce extérieur | Phase 2, 7 | **Terminée** | `TradeSystem` (6 partenaires Ères I–IV, contrats automatisés avec seuils min/max, cadence anti-contournement, bonus prospérité), **Comptoir commercial** (`trading_post`) + Ports fluviaux, onglet *Commandes & Commerce*, Save v9, 48/48 tests verts |
| 9 | Expansion territoriale et spécialisation régionale | Phase 4, 7, 8 | **Terminée** | `RegionalDistrictSystem` (détection auto des centres régionaux, spécialisations, débits/alertes locaux, noms personnalisés, navigation caméra rapide dans le Dashboard), Save v9, 49/49 tests verts |
| 10 | Refonte des monuments et objectifs endgame | Phase 1, 7, 9 | **Terminée** | Projets monumentaux constructibles multi-étapes et multi-filières (**Obélisque monumental** 3×3, **Grand Temple de Rê** 5×5, **Palais royal de Memphis** 5×5 post-Grande Pyramide), coexistence propre avec la chaîne principale, 50/50 tests verts |
| 11 | Modes de jeu et personnalisation | Phase 3, 6 | **Terminée** | `GameModeConfig` (préréglages Paisible / Standard / Difficile + paramètres personnalisés menaces/crues/gisements/recherche), sélecteur dans le Menu Principal, persistance `SaveManager`, 51/51 tests verts |
| 12 | Interface, ergonomie, overlays et notifications | Continue (Phases 1–11) | **Terminée** | `NotificationManager` (gravité `CRITICAL`/`WARNING`/`INFO`, regroupement anti-spam, résolution auto), 11 calques (`WorldRenderer.InfoOverlay`), Tableau de bord 5 onglets, audit 100 % du catalogue validé |
| 13 | Équilibrage de la boucle de gameplay | Phases 1–11 | **Terminée** | Boucle sans temps mort AFK (science industrielle en file, commandes royales, exploration POI, crues du Nil, commerce, défense auto, monuments multi-étapes), paramètres configurables dans `GameBalance` & `GameModeConfig` |
| 14 | Architecture, performances et sauvegardes | Continue (Phases 1–13) | **Terminée** | 11 sous-systèmes découplés dans `scripts/core/systems/`, persistance `SaveManager` v9 intégrale, benchmark mesuré **302 bâtiments full-stack = 1,48 ms/tick** |
| 15 | Tests d'intégration et validation réelle | Continue (Phases 1–14) | **Terminée** | **52/52 tests automatisés verts** (`ALL TESTS PASSED`), zéro téléportation, mode paisible viable, catalogue exhaustif vérifié, `MISSING_ASSETS.md` tenu à jour |

---

### Horizon Anno Antique (v1.0+ — Identité City-Builder & Logistique)

| Chantier | Intitulé | Statut | Objectif |
|---|---|---|---|
| A1 | Entrepôts partagés façon Anno 1800 | **Terminé** | Stock commun unifié (`shared_warehouse_pool`), capacité cumulative `+100`/entrepôt, réserves minimales globales, transport physique local préservé |
| A2 | Nécropole royale persistante & échelle monumentale | **Terminé** | Mastaba (`3×3`), Pyramide à degrés (`4×4`) et Grande Pyramide (`5×5`) librement fondés par le joueur et définitivement persistants sur la carte |
| A3 | Besoins des citoyens & évolution des habitations | **Terminé** | `CitizenNeedsSystem` : Maisons d'ouvriers (+6 → +10 ouvr. via Dattes, Poisson, Pain) & Demeures d'artisans (+14 → +26 ouvr. via Pain, Lin, Rations, Huile, Objets précieux), jusqu'à +20 % vitesse ouvriers, zéro famine punitive, Save & Inspecteur |
| A4 | Urbanisme, bâtiments de service & rayon d'influence | **Terminé** | **Puits urbain** (14 cases), **Bazar du Nil** (20 cases) et **Sanctuaire de Maât** (24 cases) avec BFS routier réel, aperçu vert émeraude sur les routes au placement & à la sélection, bonus main-d'œuvre & satisfaction |
| A5 | Lisibilité des chaînes de production & ratios Anno | **Terminé** | Bilan théorique `/min` (Production vs Ateliers + Citoyens + Bilan net) dans le Codex des ressources, cadences `/min` sur chaque carte de recette et dans les infobulles du catalogue |

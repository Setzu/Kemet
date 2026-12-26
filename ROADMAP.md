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

| Phase | Intitulé | Dépendances | Statut | Notes |
|---|---|---|---|---|
| 0 | Analyse, Documentation & Réparation des tests | — | **Terminée** | 5 documents créés + suite de 30 tests 100 % verte sur le monde procédural 224×160 |
| 1 | Consolidation technique & performances | Phase 0 | **Terminée** | Index O(1) (`SimulationIndex`), A* tas binaire + composantes connexes, rendu cullé par chunks, benchmarks 20→5000 en scaling linéaire (1 000 bât. = 10,05 ms) |
| 2 | Logistique configurable | Phase 1 | **Terminée** | Entrepôts configurables (`LogisticsConfig` + 5 préréglages), préférences bâtiments, routes logistiques dédiées (`LogisticsRoute`), anti-boucles, persistance v6 |
| 3 | Statistiques & diagnostics industriels | Phase 1, 2 | **Terminée** | `StatisticsTracker` (1m/5m/15m, stats bâtiments, heatmap trafic), `DiagnosticsAnalyzer` (8 causes de goulots cliquables), 8 calques dans `WorldRenderer` |
| 4 | Expansion des chaînes industrielles | Phase 1, 2 | **Terminée** | 48 ressources, 46 bâtiments, `RecipeData` (14 recettes alternatives & coproduits sans blocage) sur 6 filières industrielles |
| 5 | Refonte de la progression technologique | Phase 4 | **Terminée** | 39 technologies réparties sur 4 Ères et 8 branches interconnectées + validateur automatique de graphe DAG sans cycle |
| 5b | Refonte UI, Illustrations & Interfaces Phases 2–4 | Phase 5 | **Terminée** | Barre supérieure à favoris, Inventaire global 8 catégories, Dock scrollable + recherche, 53 PNG dédiés, UI entrepôts/routes/recettes/graphiques/diagnostics/8 calques, validé 720p/1080p/1440p à 100 ressources & 100 bâtiments |
| 5c | Refonte de la disposition de l'arbre technologique | Phase 5 | **Terminée** | Algorithme DAG vertical à largeur bornée (3–4 col.), cartes compactes `226×90`, routage orthogonal sans traversée, mise en évidence prérequis/dépendants, zoom/pan/ajuster, panneau détails repliable, validé visuellement et testé jusqu'à 150 technologies |
| 5d | Consolidation Logistique Physique, Contrôles & Maison de Vie | Phase 5 | **Terminée** | Contrôles clarifiés (E/G/I, clic droit non destructeur), zéro téléportation, chantiers & améliorations physiques + `TerrainPathfinder`, tech *Planification*, bâtiment *Maison de Vie* (proximité manuelle), recyclage physique (`salvage_piles`), réserves protégées, `INDUSTRIAL_AUDIT.md`, Save v7 + migration, 39/39 tests verts (200 bât./20 amélio. = 1,93 ms/tick) |
| 6 | Transport fluvial et navigation sur le Nil | Phase 2, 4, 5 | Planifiée | Ports, chantiers navals, bateaux, lignes fluviales, chaînes multimodales |
| 7 | Agriculture, irrigation et crues du Nil | Phase 4, 5 | Planifiée | Fertilité des sols, canaux/bassins/chadoufs, cycle saisonnier des crues |
| 8 | Construction automatisée et plans | Phase 2, 5 | Planifiée | Blueprints, rotation, bibliothèque persistante, bureaux de construction, actions de masse |
| 9 | Exploration et économie territoriale | Phase 6, 7 | Planifiée | Régions naturelles, avant-postes, districts, ânes/caravanes/relais, découvertes |
| 10 | Population et organisation du travail | Phase 4, 9 | Planifiée | Logements avancés, spécialisations automatiques, priorités de main-d'œuvre |
| 11 | Monuments et endgame | Phase 4, 5, 10 | Planifiée | Nouveaux monuments par étapes visibles, mode continu, records et objectifs |
| 12 | Rejouabilité et personnalisation | Phase 7, 9 | Planifiée | Paramètres de génération du monde, préréglages, mode bac à sable |
| 13 | Direction artistique, interface et audio | Continue | Planifiée | Assets cohérents 2D zénithale, UI lapis/ivoire/or, identité sonore |
| 14 | Équilibrage et validation globale | Toutes | Planifiée | Simulateur économique automatisé, validation de seeds, non-régression |

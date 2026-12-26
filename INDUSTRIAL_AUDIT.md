# KEMET — Audit Complet des Chaînes Industrielles (`INDUSTRIAL_AUDIT.md`)

Cet audit recense l'intégralité des **48 ressources**, **47 bâtiments** (incluant la nouvelle *Maison de Vie*), **14 recettes alternatives / coproduits** et **40 technologies** enregistrés dans `DataRegistry` à l'issue de la refonte logistique physique.

---

## 1. Intégrité structurelle globale

| Vérification | Statut | Détails |
|---|---|---|
| Dépendances technologiques circulaires | **OK (0 cycle)** | Validé automatiquement par `TechExpansion.validate_tech_and_content_graph()` |
| Technologies impossibles à débloquer | **OK (0 blocage)** | Toutes les technologies sont accessibles depuis les ressources d'Ère I–IV et la *Maison de Vie* (sans prérequis technologique) |
| Blocages par coproduits | **OK (0 deadlock)** | `BuildingInstance.is_coproduct_item()` garantit qu'un coproduit saturé (`plaster`, `plant_fiber`) ne bloque jamais la production principale |
| Recettes strictement inférieures | **OK (0 recette dominée)** | Chaque recette alternative offre un compromis réel (combustible alternatif `charcoal`, ressource plus abondante, coproduit valorisable ou cadence supérieure) |
| Téléportation de ressources | **Supprimée** | Construction, recherche (*Maison de Vie*), améliorations, routes pavées/royales, rations et recyclage sont tous physiquement localisés |

---

## 2. Classification des ressources auditées

### A. Ressources pleinement bouclées (Producteur → Consommateur / Construction / Recherche / Monument / Buff)
- **Matières premières (8)** : `clay`, `water`, `limestone`, `papyrus_reed`, `copper_ore`, `tin_ore`, `gold_ore`, `sand`.
- **Construction (4)** : `brick`, `fired_brick`, `cut_stone`, `polished_stone`, `mortar`.
- **Bois (3)** : `raw_wood`, `planks`, `charcoal`.
- **Textile (4)** : `flax`, `plant_fiber`, `rope`, `linen_cloth`, `sails` (consommé en recherche *Grands navires du Nil* + prévu Phase 6).
- **Métallurgie (4)** : `copper_ingot`, `bronze_ingot`, `gold_bar`, `precious_goods` (consommé en recherche *Architecture sacrée*).
- **Alimentation (6)** : `wheat`, `barley`, `flour`, `ration` (buff + recherche + monuments), `bread` (buff), `fish` (buff), `dates` (buff).
- **Savoir (2)** : `papyrus_scroll`, `ink` (consommé par `academy` et recherche *Académies royales*).

### B. Ressources produites mais sans consommateur final actif (À raccorder ou en attente de phase dédiée)
| Ressource | Producteur actuel | Statut | Phase cible / Recommandation |
|---|---|---|---|
| `plaster` (Plâtre) | `brick_kiln` (coproduit) | Coproduit sans blocage | Phase 11 (Temples, Palais royaux, Architecture sacrée) |
| `beams` (Poutres) | `sawmill` (recette `sawmill_beams`) | Fonctionnalité volontairement préparée | Phase 6 (Ports, Chantiers navals) & Phase 11 (Monuments) |
| `wheels` (Roues) | `wheelwright` | Fonctionnalité volontairement préparée | Phase 9 (Caravanes & convois longue distance) |
| `copper_tools` (Outils en cuivre) | `toolmaker` | Fonctionnalité volontairement préparée | Phase 10 (Bonus de productivité par outillage) |
| `bronze_tools` (Outils en bronze) | `toolmaker` (recette `tools_bronze`) | Fonctionnalité volontairement préparée | Phase 10 (Bonus de productivité avancés) |
| `tech_treatise` (Traité technique) | `academy` | Anomalie mineure d'équilibrage | Recommandation : utiliser dans les coûts de recherche d'Ère IV et monuments de prestige |

### C. Ressources enregistrées sans producteur ni consommateur (Placeholders assumés pour Phases 6–11)
Ces ressources sont volontairement conservées dans le registre pour assurer la continuité des sauvegardes et des icônes dédiées :
- **Phase 6 (Navigation fluviale)** : `ship_parts` (Éléments navals).
- **Phase 8–9 (Construction avancée & Caravanes)** : `granite`, `carpentry_parts`, `metal_parts`, `baskets`.
- **Phase 10 (Alimentation & Population avancée)** : `bread` (Pain — prévu sur recette avancée de boulangerie), `oil` (Huile).
- **Phase 10–11 (Administration & Prestige)** : `admin_doc` (Document administratif), `imperial_archive` (Archive impériale).

---

## 3. Conclusion de l'audit

Aucune anomalie bloquante ni dépendance circulaire n'existe dans le graphe industriel actuel. Les seules ressources sans débouché immédiat correspondent à des chaînes volontairement amorcées pour les **Phases 6 à 11** (navigation fluviale, caravanes, outillage de population et monuments avancés) et sont clairement documentées afin d'être raccordées dès l'activation de leurs phases respectives.

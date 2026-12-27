# KEMET — Document de Game Design (`GAME_DESIGN.md`)

## 1. Vision générale

**Kemet** est un jeu d'automatisation industrielle et de gestion logistique en 2D zénithale situé dans l'Égypte antique. Le joueur démarre avec un modeste campement sur les berges du Nil, quelques briques et une poignée d'ouvriers, puis érige progressivement une immense civilisation industrielle organisée autour de complexes spécialisés, d'avant-postes miniers, de réseaux routiers, de ports fluviaux et de monuments titanesques.

L'ambition de profondeur est comparable à celle de *Factorio*, tout en conservant une identité égyptienne propre : transport physique par ouvriers, charrettes, caravanes et navires du Nil, géographie structurante (vallée fertile, oasis, plateaux rocheux, déserts profonds), et grands chantiers monumentaux.

---

## 2. Les cinq piliers fondamentaux

1. **L'automatisation** : tout travail manuel initial (collecte, transport, construction, recherche) devient progressivement automatisable via des infrastructures spécialisées et des plans réutilisables.
2. **La logistique** : transport physique réel de chaque unité de marchandise, gestion des flux, entrepôts configurables, routes hiérarchisées (terre, pavée, royale), relais, caravanes et transport fluvial multimodal.
3. **L'exploration** : monde procédural à chunks, régions naturelles contrastées, gisements de richesse croissante avec la distance, obélisques d'arpentage et avant-postes éloignés.
4. **La recherche technologique** : arbre vertical en 4 ères (*Argile et Limon*, *Cuivre*, *Bronze*, *Âge d'Or*) organisé en 8 branches interconnectées, privilégiant les changements de paradigme industriel plutôt que de simples bonus statistiques.
5. **La construction monumentale** : projets pharaoniques à plusieurs étapes visibles dans le monde (Mastaba, Pyramide à degrés, Grande Pyramide, Temples, Obélisques monumentaux, Palais, Grands Ports), récompensant la capacité à soutenir des flux industriels massifs et simultanés.

---

## 3. Contraintes fondamentales de Game Design

- Aucun système militaire ou de combat.
- Aucune mécanique de survie punitive (l'alimentation améliore la productivité et soutient la population, sans famine punitive).
- Aucune microgestion obligatoire d'ouvriers individuels.
- Les systèmes automatiques simples fonctionnent par défaut ; les réglages avancés (entrepôts, routes logistiques, districts, recettes alternatives) offrent une profondeur d'optimisation facultative.
- Aucune attente artificielle : les coûts reflètent la complexité industrielle, pas un remplissage temporel.
- La géographie (Nil, fertilité, distance des gisements) façonne les décisions d'ingénierie.

---

## 4. Systèmes de jeu détaillés

### 4.1 Monde, Géographie et Exploration
- Carte procédurale déterministe basée sur graine (`WorldGenerator`), générée par chunks de 16×16 tuiles (par défaut 14×10 chunks = 224×160 tuiles).
- Brouillard de guerre persistant au niveau tuile (`SectorManager`, bitmap RLE).
- Révélation autour du joueur, de la zone de départ et des Obélisques d'arpentage.
- Indices de prospection (boussole sur le brouillard) débloqués par les technologies minières.
- Régions ciblées (Phase 9) : Vallée du Nil, Plaines fertiles, Déserts, Plateaux rocheux, Oasis, Régions minières, Découvertes facultatives (ruines, vestiges, gisements exceptionnels).

### 4.2 Production et Chaînes Industrielles
- **Existant (socle initial)** : 15 ressources (Argile, Eau, Brique, Calcaire, Bloc taillé, Roseau, Rouleau de papyrus, Blé, Ration, Minerai/Lingot de cuivre, Minerai d'étain, Lingot de bronze, Minerai/Lingot d'or), 26 bâtiments, 16 technologies.
- **Expansion (Phase 4)** :
  - *Construction* : argile, sable, eau, briques crues/cuites, calcaire, blocs taillés, pierre polie, granite, mortier, plâtre, bois de construction.
  - *Bois* : bois brut, planches, poutres, charbon de bois, menuiserie, roues, composants de transport, éléments navals.
  - *Textile* : roseaux, lin, fibres végétales, cordages, tissus, voiles, paniers.
  - *Métallurgie* : cuivre, étain, or, combustibles, lingots, outils (cuivre/bronze), composants métalliques, objets précieux.
  - *Alimentation* : blé, orge, farine, pain, dattes, poissons, huile, rations, mets élaborés.
  - *Savoir* : papyrus, rouleaux, encres, documents administratifs, traités techniques, archives.
  - *Recettes alternatives et coproduits* : plusieurs recettes sélectionnables par atelier selon la géographie et les ressources disponibles, avec gestion sécurisée des coproduits.

### 4.3 Logistique et Transports
- **Logistique automatique (par défaut)** : les producteurs expédient vers les consommateurs connectés selon la priorité et le coût pondéré du chemin, avec entrepôts en tampon.
- **Logistique configurable (Phase 2)** :
  - Entrepôts configurables individuellement (ressources autorisées/interdites, min/max, réserves, priorités de réception/expédition, mode import/export/bidirectionnel, préréglages).
  - Bâtiments configurables (fournisseurs/destinations préférés, mode auto ou personnalisé, priorités).
  - Routes logistiques dédiées (origine, destination, ressources, quantité cible, priorité, moyen de transport, condition de départ).
  - Garde-fous anti-boucles, anti-saturation, anti-duplication et récupération automatique en cas de démolition.
- **Transport fluvial (Phase 6)** : embarcadères, ports, chantiers navals, barques/barges/navires, itinéraires fluviaux multimodaux.
- **Transport terrestre longue distance (Phase 9)** : ouvriers à pied, ânes de bât, charrettes, caravanes, relais logistiques.

### 4.4 Statistiques, Diagnostics et Calques (Phase 3)
- Statistiques globales par ressource (production/min, consommation/min, stock, en transit, capacité, bilan, graphiques historiques 1m/5m/15m).
- Statistiques individuelles par bâtiment (théorique vs réel, taux d'activité, temps en manque d'entrées, temps bloqué en sortie, efficacité logistique).
- Diagnostic automatique des goulots d'étranglement avec localisation en un clic.
- Calques d'information facultatifs (flux, densité du trafic, sous-approvisionnés, saturés, stockage, réseau logistique, fertilité, ressources naturelles).

### 4.5 Progression Technologique (Phase 5)
- 4 Ères conservées :
  - **Ère I — Argile et Limon** : autonomie du village.
  - **Ère II — Cuivre** : premières industries spécialisées.
  - **Ère III — Bronze** : industrialisation du territoire et navigation.
  - **Ère IV — Âge d'Or** : civilisation monumentale et automatisation avancée.
- 8 branches interconnectées (Agriculture, Logistique, Métallurgie, Construction, Artisanat, Administration, Exploration, Navigation) avec choix optionnels.

### 4.6 Agriculture, Irrigation et Crues du Nil (Phase 7)
- Niveaux de fertilité (Désert aride → Berges exceptionnellement fertiles).
- Réseau d'irrigation (canaux, bassins, réservoirs, chadoufs).
- Cycle saisonnier des crues (montée, crue, retrait, période sèche) offrant un défi de planification sans destruction arbitraire.

### 4.7 Construction Automatisée et Plans (Phase 8)
- Sélection multi-éléments, copie, sauvegarde, rotation, prévisualisation et bibliothèque persistante de plans (blueprints).
- Bureaux/équipes de construction, fondations approvisionnées et actions de masse (amélioration, pavage, pause, priorité, démolition).

### 4.8 Population et Organisation du Travail (Phase 10)
- Plusieurs niveaux d'habitations, spécialisation automatique (ouvriers, transporteurs, mineurs, artisans, constructeurs, agriculteurs, scribes, navigateurs) et priorités globales/régionales de main-d'œuvre.

### 4.9 Monuments, Endgame et Rejouabilité (Phases 11 & 12)
- Progression monumentale étendue au-delà de la Grande Pyramide, mode continu infini avec objectifs facultatifs et records de civilisation.
- Paramétrage complet de la génération du monde et préréglages (*Découverte*, *Standard*, *Industriel*, *Expansion difficile*, *Bac à sable*).

### 4.10 Direction Artistique et Interface (Phase 13)
- Pure 2D zénithale à 90°, style peint à la main chaleureux inspiré de *Clanfolk*.
- HUD conservé : palette Bleu Lapis-Lazuli, Ivoire, Or antique ; arbre technologique vertical inspiré de *Civilization VI*.

### 4.11 Logistique Physique Intégrale & Contrôles (Consolidation v0.7.0)
- **Zéro téléportation** : chaque ressource existe physiquement (entrepôt royal de départ, ateliers, chantiers, *Maison de Vie*, tas de matériaux récupérables au sol ou poche du personnage). Le stock global est un indicateur économique.
- **Chantiers physiques & Planification** : portée du personnage en début de partie ; la recherche *Planification des chantiers* débloque les fondations à distance dans tous les secteurs découverts, approvisionnées par les ouvriers puis érigées par des bâtisseurs respectant la topologie du terrain.
- **Recherche industrielle (*Maison de Vie* & Packs scientifiques — Phase 1)** : 4 générations de packs scientifiques (*Tablette de savoir*, *Manuscrit savant*, *Instrument scientifique*, *Traité royal*) produits par des chaînes dédiées et consommés progressivement à cadence réelle par les *Maisons de Vie* (12 packs/min, améliorables à 24 packs/min) en parallèle, pilotées par une **file d'attente** avec ajout automatique des prérequis et pause/reprise sans perte de progression.
- **Recyclage physique** : annuler une fondation restitue 100 % des matériaux livrés ; démanteler un bâtiment terminé restitue une fraction configurable (70 %) + 100 % des stocks internes sous forme de tas physiques ramassables (`E`).
- **Améliorations physiques de bâtiments** : demander une amélioration lance l'approvisionnement physique des matériaux pendant que la production continue ; la production est temporairement suspendue pendant l'intervention des bâtisseurs, puis reprend avec conservation complète des stocks internes, de la recette, des priorités et de la configuration logistique. Annulable avec récupération physique à 100 % des matériaux livrés.
- **Contribution manuelle à la recherche** : la sélection d'une recherche et son approvisionnement par les ouvriers fonctionnent depuis n'importe où ; en revanche, la contribution manuelle depuis le sac du personnage exige d'être à portée d'une *Maison de Vie* opérationnelle.
- **Exception volontaire pour les routes** : par confort de jeu, les routes en terre restent gratuites et les routes pavées/royales se construisent instantanément (y compris en tracé continu) en prélevant uniquement les matériaux **exportables** du réseau connecté (dans le strict respect des réserves protégées `min_reserve` des entrepôts).
- **Prospérité et attractivité du royaume (Phase 2)** : indice progressif et lissé calculé sur 7 facteurs (population, infrastructures, production/min, richesses précieuses, monuments, territoire, commerce), structurant 5 stades (*Petit village* → *Capitale impériale*) et un niveau de convoitise/menace extérieure (0 % en mode paisible) visible dans le HUD et le Tableau de bord.
- **Contrôles sans ambiguïté** : Clic gauche = inspection ; `E` = interaction personnage exclusivement ; `G` = Économie & Diagnostics ; `I` = Ressources ; Clic droit = annuler / désélectionner / déplacer la caméra (jamais de démolition) ; `Ctrl+Z` = annulation rapide d'une fondation récente.

---

## Refonte majeure de la boucle de gameplay (v0.8 → v0.9 — Phases 1 à 15)

- **Recherche industrielle (Phase 1)** : 4 générations de packs scientifiques (`science_tablet`, `science_manuscript`, `science_instrument`, `tech_treatise`), Maisons de Vie T1/T2 parallèles (12 & 24 packs/min), file d'attente complète avec ajout automatique des prérequis.
- **Prospérité & Menace (Phase 2)** : `ProsperitySystem` sur 7 facteurs lissés et 5 stades, attractivité/menace extérieure 0–100 % (0 % en mode paisible).
- **Défense automatisée & Industrie militaire (Phase 3)** : `ThreatDefenseSystem` (camps procéduraux dans le désert, interception automatique sans usure passive, expéditions Caserne), Armurerie + 4 équipements + 4 bâtiments défensifs + calque `DEFENSE_COVERAGE`.
- **Exploration physique & POI (Phase 4)** : `ExplorationPoiSystem` (6 types de vestiges procéduraux, outils cuivre/bronze requis pour tombeaux/temples, récompenses physiques au sol via `E`).
- **Commandes royales (Phase 5)** : `RoyalCommissionSystem` + **Comptoir royal** (`royal_depot`) auto-filtré en `IMPORT_ONLY`, contrats facultatifs sans sanction punitive.
- **Environnement dynamique (Phase 6)** : `EnvironmentSystem` (4 saisons prévisibles du Nil, tempêtes de sable & événements positifs annoncés 30 s à l'avance), **Digue du Nil** et **Canal d'irrigation**.
- **Navigation fluviale sur le Nil (Phase 7)** : `RiverLogisticsSystem`, **Port fluvial**, **Chantier naval**, 3 classes de navires (Barque 20 / Cargo 45 / Barge 90) construits physiquement, courant du Nil + météo, calque `RIVER_ROUTES`.
- **Commerce extérieur (Phase 8)** : `TradeSystem`, **Comptoir commercial** (`trading_post`), 6 partenaires étrangers sur 4 Ères, contrats automatisés avec réserves min/max.
- **Spécialisation régionale (Phase 9)** : `RegionalDistrictSystem` détectant automatiquement les centres industriels, leurs spécialisations, réseaux routiers et boutons de navigation rapide.
- **Monuments & Endgame (Phase 10)** : projets monumentaux constructibles multi-étapes (**Obélisque monumental** 3×3, **Grand Temple de Rê** 5×5, **Palais royal de Memphis** 5×5) coexistant avec la chaîne de la Grande Pyramide.
- **Modes de jeu & Notifications (Phases 11–12)** : `GameModeConfig` (*Paisible*, *Standard*, *Difficile*, *Personnalisé*) et `NotificationManager` hiérarchisé anti-spam.

---

## Phase 1 (v0.9.2) — Rythme des 30 premières minutes & Apprentissage naturel

- **Réserve de construction initiale** : l'entrepôt royal de départ protège par défaut 30 briques (modifiable par le joueur) afin d'éviter que le Mastaba n'absorbe tout le stock initial.
- **Premier village** — Argile, eau, briques, roseaux et logement sont disponibles dès le départ. La première cabane d’extraction et le premier atelier de briques sont gratuits, même après démolition du dernier exemplaire. Les pompes et routes en terre restent gratuites.
- **Apprentissage** — 30 briques produites ouvrent l’atelier de scribe, 10 rouleaux ouvrent les tablettes et 6 tablettes ouvrent la Maison de Vie. Les compteurs de production cumulée sont sauvegardés. La première recherche se choisit entre Logistique et Maçonnerie.
- **Défense** — Logistique mène à Exploitation du bois, puis Garde du village. Cette dernière donne accès aux postes de garde et à l’armurerie. Les raids naturels attendent cette technologie et les conditions de prospérité habituelles.
- **Jalons industriels facultatifs (`IndustrialMilestoneSystem`)** : 6 jalons progressifs (briqueterie automatisée, main-d'œuvre ≥ 16, chaîne scientifique, première technologie, première commande royale, fondations du Mastaba) affichés discrètement dans le Tableau de bord sans fenêtres intrusives ni tâches forcées.

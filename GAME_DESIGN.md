# KEMET — Document de Game Design (`GAME_DESIGN.md`)

## 1. Vision générale

**Kemet** est un jeu de **gestion urbaine, logistique et chaînes de production inspiré d'*Anno 1800* et de *Pharaon*** en 2D zénithale dans l'Égypte antique, enrichi d'une identité unique : le joueur incarne physiquement son **Architecte Royal** sur la carte pour explorer ses terres, découvrir des vestiges anciens et bâtir son royaume.

Le joueur démarre avec un modeste campement sur les berges du Nil, son entrepôt royal initial et une poignée d'ouvriers, puis érige progressivement une civilisation prospère organisée autour de quartiers d'habitations évolutifs, de complexes artisanaux desservis par des **entrepôts à stock partagé**, de routes hiérarchisées, de ports fluviaux et d'une **nécropole royale monumentale** (Mastaba, Pyramide à degrés, Grande Pyramide).

---

## 2. Les cinq piliers fondamentaux

1. **La logistique locale façon Anno** : tous les entrepôts du royaume partagent un **stock commun unifié** (capacité cumulative `+100` / ressource par entrepôt), tandis que le transport physique local par ouvriers et charrettes sur routes hiérarchisées (terre, pavée, royale) reste le cœur de l'optimisation urbaine et industrielle.
2. **La cité & ses habitants** : quartiers d'habitations évolutifs (Maisons d'ouvriers → Demeures d'artisans → futurs paliers de citoyens), besoins de consommation et prospérité du royaume.
3. **L'exploration incarnée** : monde procédural à chunks (`160×112` tuiles), régions naturelles contrastées, gisements plus riches avec la distance, vestiges anciens (POI) à explorer physiquement avec son personnage, et défense automatisée contre les camps de bandits (désactivable en mode Paisible).
4. **La recherche technologique** : arbre vertical en 4 ères (*Argile et Limon*, *Cuivre*, *Bronze*, *Âge d'Or*) alimenté physiquement par les Maisons de Vie et une file d'attente visuelle.
5. **La nécropole monumentale persistante** : projets pharaoniques librement fondés par le joueur et définitivement persistants sur la carte — le Mastaba (`3×3`), la Pyramide à degrés (`4×4`), puis la Grande Pyramide (`5×5`), ainsi que les grands monuments régionaux.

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

## P1 — Navigation et chantiers monumentaux

### Choisir entre flotte et quais

Navigation primitive ouvre le port et les barques. Deux voies sont ensuite possibles en ère III.

- Avec Comptabilité royale, Ports commerciaux réduit de 25 % la durée des opérations à quai et fait passer le trajet nominal des convois de chantier de 4 à 3 secondes.
- Avec Menuiserie et Bronze, Construction navale donne accès aux voiles pour les grands bateaux et ajoute 70 places aux convois de chantier.

Grands navires du Nil réunit les deux voies en ère IV et augmente les capacités de 50 %. Un port ne peut envoyer qu’un convoi de chantier à la fois. Il est possible de choisir la destination parmi les chantiers actifs depuis l’inspection du port. Les cargaisons déjà en route sont déduites des besoins de la phase. Les convois survivent à la sauvegarde.

| Recherches pour les convois | Capacité |
|---|---:|
| Navigation primitive | 24 |
| Avec Levage seul | 40 |
| Avec Construction navale seule | 94 |
| Avec Levage et Construction navale | 110 |
| Avec les deux et Grands navires du Nil | 165 |

### Choisir entre nécropole et prestige

La branche de la Pyramide à degrés rejoint Techniques de levage dans Chantiers monumentaux. Cette recherche ouvre l’Obélisque et deux spécialisations.

- Ingénierie monumentale requiert aussi Orfèvrerie. Elle mène à la Grande Pyramide avec Administration impériale. Festins du pharaon devient facultatif.
- Architecture sacrée requiert aussi Académies royales. Elle ouvre le Grand Temple de Rê indépendamment de la Grande Pyramide.

Les monuments régionaux restent facultatifs. Les trois monuments de la nécropole conservent leur ordre physique. Les sauvegardes antérieures à la version 10 conservent les droits de construction régionaux déjà acquis. Le chargement insère les nouveaux prérequis dans la file et préserve la recherche active.

## P2 — Filières de recherche et défense facultative

Les coûts de recherche restent inchangés. Chaque technologie doit permettre de fabriquer toutes les fournitures scientifiques demandées avec ses seuls prérequis. Le validateur part des briques initiales, suit les coûts de construction et les recettes des bâtiments accessibles, puis vérifie les quatre fournitures. Il ne simule ni les trajets, ni la main-d’œuvre, ni les gisements d’une carte particulière.

| Fourniture | Producteur | Parcours industriel |
|---|---|---|
| Tablettes | Atelier de tablettes | Argile et rouleaux de papyrus |
| Manuscrits | Scriptorium | Prospection du cuivre avant Archives royales. La pierre taillée peut ensuite être remplacée par de l’encre avec Comptabilité. |
| Instruments | Atelier d’instruments | Outils en cuivre et Navigation primitive avant Bronze. La menuiserie fournit les planches et le tressage les cordes. |
| Traités | Académie | Administration impériale réunit notamment le polissage, l’or et la fabrication d’encre. |

Dans tous les modes, la Garde du village est facultative. Le bronze donne accès à la recette des armes en bronze, dont la fabrication nécessite une armurerie. En mode paisible, les suggestions automatiques ignorent la garde. Cartographie devient une spécialisation optionnelle qui réduit de 20 % la durée des nouvelles expéditions maritimes.

Les sauvegardes antérieures à la version 11 conservent leurs recherches acquises et leurs contributions. Les prérequis manquants sont insérés avant les projets concernés. En mode paisible, une garde en attente sans contribution dans une ancienne file vers le bronze est retirée. Une garde active ou déjà financée est conservée.

## P3 — Spécialisation du royaume

Après la recherche Logistique, ouvrir Empire (G) puis Spécialisation. Le royaume commence à l’équilibre, sans modificateur. Une seule orientation est active à la fois. Elle dure jusqu’au prochain choix. Les changements et le retour à l’équilibre sont gratuits après trois minutes de simulation. Une pause ne consomme pas ce délai. Les sauvegardes sans spécialisation démarrent à l’équilibre.

| Orientation | Avantage | Contrepartie |
|---|---|---|
| Économie | +25 % de biens importés par contrat et de récompenses matérielles des commandes royales | −10 % de cadence pour les matériaux et la métallurgie |
| Agriculture | +30 % de cadence pour le blé, l’orge, les dattes, la pêche, les moulins et les boulangeries | −20 % de cadence pour les mines et les carrières de calcaire |
| Industrie | +25 % de cadence des ateliers de matériaux et de métallurgie, +20 % de vitesse de construction | −18 % de cadence pour la filière alimentaire |
| Logistique | +25 % de vitesse de déplacement pour les ouvriers, charrettes et bateaux fluviaux, −20 % de durée de manutention terrestre | −18 % de vitesse de construction |

Les effets s’appliquent aux bâtiments existants et se multiplient avec les bonus technologiques. La spécialisation économique est évaluée à la livraison, avec arrondi à l’unité et respect des plafonds d’importation. Elle ne modifie pas les récompenses de prospérité. La vitesse de construction concerne le travail sur les nouveaux bâtiments, hors améliorations et livraisons de matériaux. Les expéditions maritimes restent régies par Cartographie.

Pour choisir entre Industrie et Logistique, examiner les réserves des ateliers. Si les matériaux s’accumulent en sortie, accélérer les transports peut libérer les ateliers. Si les ouvriers attendent devant des réserves vides malgré des intrants suffisants, augmenter la production est plus utile.

class_name IndustrialExpansion
extends RefCounted

## Phase 4 Industrial Expansion: registers interconnected items, buildings,
## alternative recipes, and coproducts across Construction, Wood, Textile,
## Metallurgy, Food, and Knowledge industries.

const RecipeDataScript := preload("res://scripts/data/recipe_data.gd")

static func register_all(registry: DataRegistry) -> void:
	_register_items(registry)
	_register_buildings(registry)
	_register_recipes(registry)


static func _make_item(
	id: StringName,
	display_name: String,
	plural: String,
	is_fem: bool,
	col: Color,
	category: StringName = &"raw",
	global_stock: bool = true,
	auto_archive: bool = false,
	buff_sec: float = 0.0
) -> ItemData:
	var it := ItemData.new()
	it.id = id
	it.category = category
	it.display_name = display_name
	it.display_name_plural = plural
	it.is_feminine = is_fem
	it.primary_color = col
	it.highlight_color = col.lightened(0.25)
	it.border_color = col.darkened(0.45)
	it.contributes_to_global_stock = global_stock
	it.auto_archive_when_no_consumer = auto_archive
	it.buff_duration_sec = buff_sec
	return it


static func _register_items(reg: DataRegistry) -> void:
	# Assign categories to the 15 base .tres items
	var base_cats: Dictionary = {
		&"clay": &"raw",
		&"water": &"raw",
		&"limestone": &"raw",
		&"papyrus_reed": &"raw",
		&"copper_ore": &"raw",
		&"tin_ore": &"raw",
		&"gold_ore": &"raw",
		&"brick": &"construction",
		&"cut_stone": &"construction",
		&"wheat": &"food",
		&"ration": &"food",
		&"copper_ingot": &"metallurgy",
		&"bronze_ingot": &"metallurgy",
		&"gold_bar": &"metallurgy",
		&"papyrus_scroll": &"knowledge",
	}
	for bid in base_cats:
		var bi := reg.get_item(bid)
		if bi != null:
			bi.category = base_cats[bid]

	var defs: Array[Array] = [
		# Construction
		[&"sand", "Sable", "Sables", false, Color(0.92, 0.82, 0.56), &"raw", false, false, 0.0],
		[&"fired_brick", "Brique cuite", "Briques cuites", true, Color(0.76, 0.30, 0.18), &"construction", true, false, 0.0],
		[&"polished_stone", "Pierre polie", "Pierres polies", true, Color(0.93, 0.91, 0.84), &"construction", true, false, 0.0],
		[&"granite", "Granite", "Blocs de granite", false, Color(0.56, 0.44, 0.44), &"construction", true, false, 0.0],
		[&"mortar", "Mortier", "Mortiers", false, Color(0.78, 0.75, 0.68), &"construction", true, false, 0.0],
		[&"plaster", "Plâtre", "Plâtres", false, Color(0.95, 0.94, 0.90), &"construction", true, true, 0.0],
		# Wood
		[&"raw_wood", "Bois brut", "Bois bruts", false, Color(0.52, 0.34, 0.18), &"wood", true, false, 0.0],
		[&"planks", "Planche", "Planches", true, Color(0.70, 0.49, 0.27), &"wood", true, false, 0.0],
		[&"beams", "Poutre", "Poutres", true, Color(0.58, 0.39, 0.20), &"wood", true, false, 0.0],
		[&"charcoal", "Charbon de bois", "Charbons de bois", false, Color(0.22, 0.21, 0.20), &"wood", true, false, 0.0],
		[&"carpentry_parts", "Pièce de menuiserie", "Pièces de menuiserie", true, Color(0.75, 0.54, 0.30), &"wood", true, false, 0.0],
		[&"wheels", "Roue", "Roues", true, Color(0.66, 0.44, 0.22), &"craft", true, false, 0.0],
		[&"ship_parts", "Élément naval", "Éléments navals", false, Color(0.62, 0.46, 0.28), &"wood", true, false, 0.0],
		# Textile
		[&"flax", "Lin", "Lins", false, Color(0.56, 0.72, 0.42), &"textile", false, false, 0.0],
		[&"plant_fiber", "Fibre végétale", "Fibres végétales", true, Color(0.68, 0.72, 0.40), &"textile", false, true, 0.0],
		[&"rope", "Cordage", "Cordages", false, Color(0.78, 0.66, 0.42), &"textile", true, false, 0.0],
		[&"linen_cloth", "Tissu de lin", "Tissus de lin", false, Color(0.94, 0.92, 0.85), &"textile", true, false, 0.0],
		[&"sails", "Voile", "Voiles", true, Color(0.97, 0.95, 0.88), &"textile", true, false, 0.0],
		[&"baskets", "Panier", "Paniers", false, Color(0.80, 0.65, 0.38), &"craft", true, false, 0.0],
		# Metallurgy
		[&"copper_tools", "Outil en cuivre", "Outils en cuivre", false, Color(0.84, 0.47, 0.26), &"craft", true, false, 0.0],
		[&"bronze_tools", "Outil en bronze", "Outils en bronze", false, Color(0.78, 0.60, 0.26), &"craft", true, false, 0.0],
		[&"metal_parts", "Composant métallique", "Composants métalliques", false, Color(0.66, 0.62, 0.54), &"metallurgy", true, false, 0.0],
		[&"precious_goods", "Objet précieux", "Objets précieux", false, Color(0.98, 0.84, 0.26), &"craft", true, true, 0.0],
		# Food
		[&"barley", "Orge", "Orges", true, Color(0.86, 0.74, 0.36), &"food", false, false, 0.0],
		[&"flour", "Farine", "Farines", true, Color(0.96, 0.93, 0.82), &"food", false, false, 0.0],
		[&"bread", "Pain", "Pains", false, Color(0.82, 0.58, 0.28), &"food", true, false, 18.0],
		[&"dates", "Datte", "Dattes", true, Color(0.56, 0.30, 0.16), &"food", true, false, 12.0],
		[&"fish", "Poisson", "Poissons", false, Color(0.42, 0.66, 0.76), &"food", true, false, 15.0],
		[&"oil", "Huile", "Huiles", true, Color(0.88, 0.76, 0.24), &"food", true, false, 0.0],
		# Knowledge & Science Packs (4 Eras)
		[&"ink", "Encre", "Encres", true, Color(0.18, 0.20, 0.28), &"knowledge", true, false, 0.0],
		[&"science_tablet", "Tablette de savoir", "Tablettes de savoir", true, Color(0.84, 0.56, 0.30), &"knowledge", true, false, 0.0],
		[&"science_manuscript", "Manuscrit savant", "Manuscrits savants", false, Color(0.28, 0.78, 0.74), &"knowledge", true, false, 0.0],
		[&"science_instrument", "Instrument scientifique", "Instruments scientifiques", false, Color(0.76, 0.62, 0.26), &"knowledge", true, false, 0.0],
		[&"admin_doc", "Document administratif", "Documents administratifs", false, Color(0.92, 0.84, 0.62), &"knowledge", true, true, 0.0],
		[&"tech_treatise", "Traité royal", "Traités royaux", false, Color(0.95, 0.78, 0.28), &"knowledge", true, false, 0.0],
		[&"imperial_archive", "Archive impériale", "Archives impériales", true, Color(0.95, 0.78, 0.28), &"knowledge", true, true, 0.0],
		# Military & Automated Defense Equipment (Phase 3)
		[&"wood_shield", "Bouclier en bois", "Boucliers en bois", false, Color(0.68, 0.48, 0.26), &"craft", true, false, 0.0],
		[&"copper_weapon", "Arme en cuivre", "Armes en cuivre", true, Color(0.84, 0.46, 0.24), &"metallurgy", true, false, 0.0],
		[&"bronze_weapon", "Arme en bronze", "Armes en bronze", true, Color(0.82, 0.64, 0.26), &"metallurgy", true, false, 0.0],
		[&"bow_arrows", "Arc & flèches", "Arcs & flèches", false, Color(0.74, 0.56, 0.30), &"craft", true, false, 0.0],
	]
	for d in defs:
		if reg.get_item(d[0]) == null:
			reg.register_item(_make_item(d[0], d[1], d[2], d[3], d[4], d[5], d[6], d[7], d[8]))


static func _make_building(
	id: StringName,
	display_name: String,
	category: BuildingData.Category,
	placement: BuildingData.PlacementMode,
	req_tech: StringName,
	cost: Dictionary,
	inputs: Dictionary,
	outputs: Dictionary,
	craft_time: float,
	footprint: Vector2i = Vector2i(2, 2),
	worker_cap: int = 2
) -> BuildingData:
	var b := BuildingData.new()
	b.id = id
	b.visual_style = id
	b.display_name = display_name
	b.short_label = display_name
	b.tooltip = "Installation industrielle : %s." % display_name
	b.category = category
	b.placement_mode = placement
	b.required_tech_id = req_tech
	b.build_cost = cost
	b.input_items = inputs
	b.output_items = outputs
	b.craft_time = craft_time
	b.footprint = footprint
	b.worker_capacity = worker_cap
	b.max_input_storage = 16
	b.max_output_storage = 16
	b.build_time = 4.5
	return b


static func _register_buildings(reg: DataRegistry) -> void:
	var bdefs: Array[BuildingData] = [
		# Construction
		_make_building(&"sand_dredger", "Drague à sable", BuildingData.Category.EXTRACTION, BuildingData.PlacementMode.OPEN_SAND, &"", {&"brick": 8}, {}, {&"sand": 1}, 3.0),
		_make_building(&"brick_kiln", "Four à briques cuites", BuildingData.Category.PRODUCTION, BuildingData.PlacementMode.OPEN_SAND, &"masonry", {&"brick": 20, &"cut_stone": 10}, {&"brick": 2, &"charcoal": 1}, {&"fired_brick": 2, &"plaster": 1}, 7.0),
		_make_building(&"mortar_mixer", "Atelier de mortier", BuildingData.Category.PRODUCTION, BuildingData.PlacementMode.OPEN_SAND, &"masonry", {&"brick": 15, &"cut_stone": 8}, {&"sand": 2, &"limestone": 1, &"water": 1}, {&"mortar": 2}, 6.0),
		_make_building(&"stone_polisher", "Atelier de polissage", BuildingData.Category.PRODUCTION, BuildingData.PlacementMode.OPEN_SAND, &"advanced_workshops", {&"cut_stone": 25, &"copper_ingot": 10}, {&"cut_stone": 2, &"sand": 1}, {&"polished_stone": 1}, 8.0),
		# Wood
		_make_building(&"timber_camp", "Camp de bûcherons", BuildingData.Category.EXTRACTION, BuildingData.PlacementMode.NEAR_WATER, &"", {&"brick": 10}, {}, {&"raw_wood": 1}, 4.5),
		_make_building(&"sawmill", "Scierie", BuildingData.Category.PRODUCTION, BuildingData.PlacementMode.OPEN_SAND, &"carpentry", {&"brick": 18, &"raw_wood": 10}, {&"raw_wood": 2}, {&"planks": 2, &"plant_fiber": 1}, 6.0),
		_make_building(&"charcoal_burner", "Charbonnière", BuildingData.Category.PRODUCTION, BuildingData.PlacementMode.OPEN_SAND, &"carpentry", {&"brick": 14}, {&"raw_wood": 2}, {&"charcoal": 2}, 5.5),
		_make_building(&"wheelwright", "Charronnerie", BuildingData.Category.PRODUCTION, BuildingData.PlacementMode.OPEN_SAND, &"carts", {&"planks": 15, &"copper_ingot": 8}, {&"planks": 2, &"copper_ingot": 1}, {&"wheels": 2}, 8.0),
		# Textile
		_make_building(&"flax_field", "Champ de lin", BuildingData.Category.EXTRACTION, BuildingData.PlacementMode.NEAR_WATER, &"weaving", {&"brick": 10}, {}, {&"flax": 1}, 4.0),
		_make_building(&"rope_maker", "Corderie", BuildingData.Category.PRODUCTION, BuildingData.PlacementMode.OPEN_SAND, &"weaving", {&"brick": 14}, {&"papyrus_reed": 2}, {&"rope": 1}, 5.0),
		_make_building(&"loom_workshop", "Atelier de tissage", BuildingData.Category.PRODUCTION, BuildingData.PlacementMode.OPEN_SAND, &"weaving", {&"brick": 18, &"planks": 8}, {&"flax": 2}, {&"linen_cloth": 1}, 6.5),
		_make_building(&"sailmaker", "Voilerie", BuildingData.Category.PRODUCTION, BuildingData.PlacementMode.OPEN_SAND, &"shipbuilding", {&"planks": 20, &"linen_cloth": 10}, {&"linen_cloth": 2, &"rope": 1}, {&"sails": 1}, 8.0),
		# Metallurgy
		_make_building(&"toolmaker", "Atelier d'outillage", BuildingData.Category.PRODUCTION, BuildingData.PlacementMode.OPEN_SAND, &"copper_tools", {&"brick": 20, &"copper_ingot": 10}, {&"copper_ingot": 1, &"planks": 1}, {&"copper_tools": 1}, 7.0),
		_make_building(&"jeweler", "Atelier d'orfèvrerie", BuildingData.Category.PRODUCTION, BuildingData.PlacementMode.OPEN_SAND, &"goldsmithing", {&"cut_stone": 25, &"gold_bar": 6}, {&"gold_bar": 1, &"bronze_ingot": 1}, {&"precious_goods": 1}, 10.0),
		# Food
		_make_building(&"barley_field", "Champ d'orge", BuildingData.Category.EXTRACTION, BuildingData.PlacementMode.NEAR_WATER, &"", {&"brick": 10}, {}, {&"barley": 1}, 3.8),
		_make_building(&"grain_mill", "Moulin à grain", BuildingData.Category.PRODUCTION, BuildingData.PlacementMode.OPEN_SAND, &"stewardship", {&"brick": 16, &"cut_stone": 8}, {&"wheat": 2}, {&"flour": 2}, 5.0),
		_make_building(&"fishery", "Pêcherie du Nil", BuildingData.Category.EXTRACTION, BuildingData.PlacementMode.ADJACENT_TO_WATER, &"", {&"brick": 12}, {}, {&"fish": 1}, 4.0),
		_make_building(&"date_grove", "Palmeraie de dattes", BuildingData.Category.EXTRACTION, BuildingData.PlacementMode.NEAR_WATER, &"", {&"brick": 12}, {}, {&"dates": 1}, 4.2),
		# Knowledge & Research (Labs + 4-Era Science Pack Workshops)
		_make_house_of_life(&"house_of_life", "Maison de Vie", 12.0, 24, true, &"grand_house_of_life", {&"cut_stone": 30, &"copper_ingot": 12, &"planks": 15}, &"accounting"),
		_make_house_of_life(&"grand_house_of_life", "Grande Maison de Vie", 24.0, 40, false, &"", {}, &""),
		_make_science_workshop(&"tablet_workshop", "Atelier de tablettes", &"", {&"brick": 12}, {&"clay": 1, &"papyrus_scroll": 1}, {&"science_tablet": 1}, 7.5, &"scribe_workshop"),
		_make_science_workshop(&"scriptorium", "Scriptorium savant", &"copper_prospecting", {&"brick": 20, &"cut_stone": 12}, {&"papyrus_scroll": 1, &"cut_stone": 1, &"copper_ingot": 1}, {&"science_manuscript": 1}, 10.0, &"ink_workshop"),
		_make_science_workshop(&"instrument_workshop", "Atelier d'instruments", &"bronze_alloy", {&"cut_stone": 25, &"planks": 15, &"bronze_ingot": 8}, {&"bronze_ingot": 1, &"planks": 1, &"rope": 1}, {&"science_instrument": 1}, 12.0, &"toolmaker"),
		_make_building(&"ink_workshop", "Atelier d'encre", BuildingData.Category.PRODUCTION, BuildingData.PlacementMode.OPEN_SAND, &"accounting", {&"brick": 16}, {&"charcoal": 1, &"water": 1}, {&"ink": 2}, 5.5),
		_make_building(&"academy", "Académie royale", BuildingData.Category.PRODUCTION, BuildingData.PlacementMode.OPEN_SAND, &"imperial_admin", {&"cut_stone": 30, &"polished_stone": 15, &"gold_bar": 8}, {&"papyrus_scroll": 2, &"ink": 1}, {&"tech_treatise": 1}, 12.0, Vector2i(3, 3), 3),
		# Military Industry & Automated Defense (Phase 3)
		_make_science_workshop(&"armory", "Armurerie", &"", {&"brick": 15}, {&"raw_wood": 1, &"papyrus_reed": 1}, {&"wood_shield": 1}, 7.0, &"toolmaker"),
		_make_defense_building(&"guard_post", "Poste de garde", &"", {&"brick": 12}, Vector2i(2, 2), 10.0, 1.2, 10.0, {&"wood_shield": 1, &"copper_weapon": 1, &"bronze_weapon": 1, &"ration": 1}, &"survey_obelisk"),
		_make_defense_building(&"watchtower", "Tour de surveillance", &"", {&"brick": 10}, Vector2i(2, 2), 12.0, 1.0, 18.0, {&"bow_arrows": 1, &"wood_shield": 1}, &"survey_obelisk"),
		_make_defense_building(&"barracks", "Caserne royale", &"copper_prospecting", {&"brick": 25, &"cut_stone": 15}, Vector2i(3, 3), 16.0, 2.5, 16.0, {&"copper_weapon": 1, &"bronze_weapon": 1, &"wood_shield": 1, &"bow_arrows": 1, &"ration": 1}, &"artisan_house"),
		_make_defense_building(&"fortified_wall", "Muraille de brique", &"masonry", {&"brick": 6}, Vector2i(1, 1), 4.0, 0.6, 4.0, {}, &"stone_mason"),
		# Royal Commissions Depot (Phase 5)
		_make_royal_depot(),
		# Dynamic Environment & Nile Engineering (Phase 6)
		_make_flood_dike(),
		_make_irrigation_canal(),
		# Nile River Navigation & Ports (Phase 7)
		_make_river_port(),
		_make_shipyard(),
		# External Trade (Phase 8)
		_make_trading_post(),
		# Endgame Regional Monuments (Phase 10)
		_make_endgame_monument(&"grand_obelisk", "Obélisque monumental", &"grand_monuments_1", Vector2i(3, 3), &"survey_obelisk",
			[{&"cut_stone": 120, &"bronze_ingot": 40, &"rope": 30}, {&"polished_stone": 100, &"gold_bar": 30}],
			PackedStringArray(["Socle de granite", "Aiguille dorée", "Obélisque monumental achevé"])),
		_make_endgame_monument(&"solar_temple", "Grand Temple de Rê", &"imperial_admin", Vector2i(5, 5), &"step_pyramid",
			[{&"cut_stone": 250, &"beams": 80, &"mortar": 120}, {&"polished_stone": 200, &"linen_cloth": 80, &"bronze_ingot": 100}, {&"gold_bar": 80, &"precious_goods": 40, &"tech_treatise": 30}],
			PackedStringArray(["Fondations sacrées", "Colonnade hypostyle", "Sanctuaire doré", "Grand Temple de Rê achevé"])),
		_make_endgame_monument(&"royal_palace", "Palais royal de Memphis", &"great_pyramid_tech", Vector2i(5, 5), &"great_pyramid",
			[{&"fired_brick": 350, &"planks": 150, &"mortar": 150}, {&"polished_stone": 300, &"linen_cloth": 120, &"copper_tools": 60}, {&"gold_bar": 150, &"precious_goods": 80, &"tech_treatise": 60}],
			PackedStringArray(["Enceinte royale", "Salles d'audience", "Jardins impériaux", "Palais royal achevé"])),
	]
	for b in bdefs:
		if reg.get_building(b.id) == null:
			reg.register_building(b)


static func _make_endgame_monument(
	id: StringName,
	display_name: String,
	req_tech: StringName,
	fp: Vector2i,
	fallback_visual: StringName,
	tiers: Array[Dictionary],
	names: PackedStringArray
) -> BuildingData:
	var b := BuildingData.new()
	b.id = id
	b.display_name = display_name
	b.short_label = display_name
	b.tooltip = "Grand projet monumental (%d×%d, %d étapes). Mobilise plusieurs filières industrielles et permet de poursuivre votre empire après la Grande Pyramide." % [fp.x, fp.y, tiers.size()]
	b.category = BuildingData.Category.MONUMENT
	b.placement_mode = BuildingData.PlacementMode.OPEN_SAND
	b.required_tech_id = req_tech
	b.footprint = fp
	b.buildable_directly = true
	b.max_count = 0
	b.build_time = 0.0
	b.visual_style = fallback_visual
	b.tier_requirements = tiers
	b.tier_names = names
	var acc: Dictionary = {}
	for t in tiers:
		for k in t:
			acc[StringName(k)] = 1
	b.accepted_items = acc
	return b


static func _make_trading_post() -> BuildingData:
	var b := _make_building(&"trading_post", "Comptoir commercial", BuildingData.Category.STORAGE, BuildingData.PlacementMode.OPEN_SAND, &"logistics", {&"brick": 20, &"planks": 8}, {}, {}, 0.0, Vector2i(3, 3), 2)
	b.max_input_storage = 160
	b.max_output_storage = 80
	b.visual_style = &"warehouse"
	b.tooltip = "Échange physiquement vos surplus industriels avec les caravanes étrangères (Nubie, Sinaï, Byblos, Pount, Koush) selon vos seuils."
	return b


static func _make_river_port() -> BuildingData:
	var b := _make_building(&"river_port", "Port fluvial du Nil", BuildingData.Category.STORAGE, BuildingData.PlacementMode.ADJACENT_TO_WATER, &"carpentry", {&"brick": 25, &"planks": 15}, {}, {}, 0.0, Vector2i(3, 3), 3)
	b.max_input_storage = 250
	b.max_output_storage = 100
	b.visual_style = &"warehouse"
	b.tooltip = "Relie votre réseau routier au Nil. Embarque et débarque de grands volumes de marchandises par bateaux."
	return b


static func _make_shipyard() -> BuildingData:
	var b := _make_building(&"shipyard", "Chantier naval", BuildingData.Category.PRODUCTION, BuildingData.PlacementMode.ADJACENT_TO_WATER, &"shipbuilding", {&"planks": 25, &"rope": 10, &"brick": 20}, {&"planks": 2, &"rope": 1}, {&"ship_parts": 1}, 12.0, Vector2i(3, 3), 2)
	b.max_input_storage = 80
	b.max_output_storage = 20
	b.visual_style = &"sawmill"
	b.tooltip = "Construit des coques de navires et permet d'armer des barques, bateaux de marchandises et barges du Nil."
	return b


static func _make_flood_dike() -> BuildingData:
	var b := _make_building(&"flood_dike", "Digue du Nil", BuildingData.Category.STORAGE, BuildingData.PlacementMode.OPEN_SAND, &"", {&"brick": 8}, {}, {}, 0.0, Vector2i(1, 1), 0)
	b.max_input_storage = 0
	b.max_output_storage = 0
	b.visual_style = &"stone_mason"
	b.tooltip = "Protège les routes et installations dans un rayon de 7 cases contre les ralentissements des crues et tempêtes de sable."
	return b


static func _make_irrigation_canal() -> BuildingData:
	var b := _make_building(&"irrigation_canal", "Canal d'irrigation", BuildingData.Category.EXTRACTION, BuildingData.PlacementMode.OPEN_SAND, &"", {&"brick": 6}, {}, {}, 0.0, Vector2i(1, 1), 0)
	b.max_input_storage = 0
	b.max_output_storage = 0
	b.visual_style = &"water_pump"
	b.tooltip = "Irrigue les cultures dans un rayon de 8 cases (+30 % de rendement agricole, même en saison sèche)."
	return b


static func _make_royal_depot() -> BuildingData:
	var b := _make_building(&"royal_depot", "Comptoir royal", BuildingData.Category.STORAGE, BuildingData.PlacementMode.OPEN_SAND, &"", {&"brick": 12}, {}, {}, 0.0, Vector2i(3, 3), 2)
	b.max_input_storage = 200
	b.max_output_storage = 60
	b.visual_style = &"warehouse"
	b.tooltip = "Reçoit physiquement les livraisons destinées aux commandes royales actives et réceptionne les récompenses de Pharaon."
	return b


static func _make_house_of_life(
	id: StringName,
	display_name: String,
	rate_per_min: float,
	max_in: int,
	buildable: bool,
	upg_to: StringName,
	upg_cost: Dictionary,
	upg_tech: StringName
) -> BuildingData:
	var b := _make_building(id, display_name, BuildingData.Category.RESEARCH, BuildingData.PlacementMode.OPEN_SAND, &"", {&"brick": 12}, {}, {}, 0.0, Vector2i(3, 3), 0)
	b.research_rate_per_min = rate_per_min
	b.max_input_storage = max_in
	b.buildable_directly = buildable
	b.building_tier = 1 if buildable else 2
	b.visual_style = &"house_of_life"
	b.upgrade_to_id = upg_to
	b.upgrade_cost = upg_cost
	b.upgrade_required_tech_id = upg_tech
	b.tooltip = "Consomme physiquement les packs scientifiques pour faire progresser la recherche active (%.0f packs/min)." % rate_per_min
	return b


static func _make_science_workshop(
	id: StringName,
	display_name: String,
	req_tech: StringName,
	cost: Dictionary,
	inputs: Dictionary,
	outputs: Dictionary,
	craft_time: float,
	fallback_visual: StringName
) -> BuildingData:
	var b := _make_building(id, display_name, BuildingData.Category.PRODUCTION, BuildingData.PlacementMode.OPEN_SAND, req_tech, cost, inputs, outputs, craft_time)
	b.visual_style = fallback_visual
	return b


static func _make_defense_building(
	id: StringName,
	display_name: String,
	req_tech: StringName,
	cost: Dictionary,
	footprint: Vector2i,
	def_radius: float,
	def_power: float,
	surv_radius: float,
	accepted_equip: Dictionary,
	fallback_visual: StringName
) -> BuildingData:
	var b := _make_building(id, display_name, BuildingData.Category.DEFENSE, BuildingData.PlacementMode.OPEN_SAND, req_tech, cost, accepted_equip, {}, 0.0, footprint, 0)
	b.defense_radius = def_radius
	b.defense_power = def_power
	b.surveillance_radius = surv_radius
	b.max_input_storage = 10
	b.visual_style = fallback_visual
	b.tooltip = "Protection automatisée (rayon %.0f cases, puissance %.1f). Équipements consommés uniquement lors d'une interception réelle." % [def_radius, def_power]
	return b


static func _make_recipe(
	id: StringName,
	display_name: String,
	building_id: StringName,
	inputs: Dictionary,
	outputs: Dictionary,
	craft_time: float,
	coproducts: Array[StringName] = [],
	req_tech: StringName = &""
) -> Resource:
	var r: Resource = RecipeDataScript.new()
	r.id = id
	r.display_name = display_name
	r.building_id = building_id
	r.input_items = inputs
	r.output_items = outputs
	r.coproduct_items = coproducts
	r.craft_time = craft_time
	r.required_tech_id = req_tech
	return r


static func _register_recipes(reg: DataRegistry) -> void:
	var recipes: Array[Resource] = [
		# Alternative recipes for Brick Kiln (charcoal + plaster coproduct vs reed fuel)
		_make_recipe(&"fired_brick_charcoal", "Cuisson au charbon (+Plâtre)", &"brick_kiln", {&"brick": 2, &"charcoal": 1}, {&"fired_brick": 2, &"plaster": 1}, 7.0, [&"plaster"]),
		_make_recipe(&"fired_brick_reeds", "Cuisson aux roseaux (sans bois)", &"brick_kiln", {&"brick": 2, &"papyrus_reed": 3}, {&"fired_brick": 1}, 8.0),
		# Alternative recipes for Copper Smelter (standard water vs charcoal high-yield)
		_make_recipe(&"copper_smelt_water", "Fonte classique (Eau)", &"copper_smelter", {&"copper_ore": 2, &"water": 1}, {&"copper_ingot": 1}, 10.0),
		_make_recipe(&"copper_smelt_charcoal", "Fonte au charbon (Rendement ×2)", &"copper_smelter", {&"copper_ore": 2, &"charcoal": 1}, {&"copper_ingot": 2}, 9.0, [], &"carpentry"),
		# Alternative recipes for Sawmill (Planks + fiber coproduct vs Beams)
		_make_recipe(&"sawmill_planks", "Sciage de planches (+Fibres)", &"sawmill", {&"raw_wood": 2}, {&"planks": 2, &"plant_fiber": 1}, 6.0, [&"plant_fiber"]),
		_make_recipe(&"sawmill_beams", "Débit de poutres", &"sawmill", {&"raw_wood": 3}, {&"beams": 1}, 7.5),
		# Alternative recipes for Grain Mill (Wheat vs Barley)
		_make_recipe(&"mill_wheat", "Mouture de blé", &"grain_mill", {&"wheat": 2}, {&"flour": 2}, 5.0),
		_make_recipe(&"mill_barley", "Mouture d'orge", &"grain_mill", {&"barley": 2}, {&"flour": 2}, 5.2),
		# Alternative recipes for Bakery (Classic wheat vs Flour + Dates double yield)
		_make_recipe(&"bakery_classic", "Rations classiques (Blé + Eau)", &"bakery", {&"wheat": 2, &"water": 1}, {&"ration": 1}, 12.0),
		_make_recipe(&"bakery_feast", "Rations enrichies (Farine + Dattes)", &"bakery", {&"flour": 1, &"dates": 1}, {&"ration": 2}, 9.0, [], &"stewardship"),
		# Alternative recipes for Toolmaker (Copper tools vs Bronze tools)
		_make_recipe(&"tools_copper", "Outils en cuivre", &"toolmaker", {&"copper_ingot": 1, &"planks": 1}, {&"copper_tools": 1}, 7.0),
		_make_recipe(&"tools_bronze", "Outils en bronze", &"toolmaker", {&"bronze_ingot": 1, &"planks": 1}, {&"bronze_tools": 1}, 8.0, [], &"bronze_alloy"),
		# Alternative recipes for Rope Maker (Reeds vs Plant Fiber coproduct reuse!)
		_make_recipe(&"rope_reeds", "Cordages de roseaux", &"rope_maker", {&"papyrus_reed": 2}, {&"rope": 1}, 5.0),
		_make_recipe(&"rope_fiber", "Cordages de fibres végétales", &"rope_maker", {&"plant_fiber": 2}, {&"rope": 1}, 4.0),
		# Alternative recipes for Scriptorium & Royal Academy (Science Packs)
		_make_recipe(&"scriptorium_classic", "Manuscrits gravés (Pierre + Cuivre)", &"scriptorium", {&"papyrus_scroll": 1, &"cut_stone": 1, &"copper_ingot": 1}, {&"science_manuscript": 1}, 10.0),
		_make_recipe(&"scriptorium_ink", "Manuscrits enluminés (Encre, ×2)", &"scriptorium", {&"papyrus_scroll": 1, &"ink": 1, &"copper_ingot": 1}, {&"science_manuscript": 2}, 9.0, [], &"accounting"),
		_make_recipe(&"academy_classic", "Traités royaux classiques", &"academy", {&"papyrus_scroll": 2, &"ink": 1}, {&"tech_treatise": 1}, 12.0),
		_make_recipe(&"academy_gilded", "Traités royaux dorés (Or, ×2)", &"academy", {&"papyrus_scroll": 2, &"ink": 1, &"gold_bar": 1}, {&"tech_treatise": 2}, 10.0, [], &"goldsmithing"),
		# Armory selectable equipment recipes (Phase 3)
		_make_recipe(&"armory_shields", "Boucliers en bois", &"armory", {&"raw_wood": 1, &"papyrus_reed": 1}, {&"wood_shield": 1}, 7.0),
		_make_recipe(&"armory_copper_weapons", "Armes en cuivre", &"armory", {&"copper_ingot": 1, &"raw_wood": 1}, {&"copper_weapon": 1}, 8.0, [], &"copper_prospecting"),
		_make_recipe(&"armory_bows", "Arcs & flèches", &"armory", {&"planks": 1, &"rope": 1}, {&"bow_arrows": 1}, 8.5, [], &"carpentry"),
		_make_recipe(&"armory_bronze_weapons", "Armes en bronze", &"armory", {&"bronze_ingot": 1, &"planks": 1}, {&"bronze_weapon": 1}, 9.5, [], &"bronze_alloy"),
	]
	for r in recipes:
		reg.register_recipe(r)

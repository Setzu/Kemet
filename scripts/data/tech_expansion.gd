class_name TechExpansion
extends RefCounted

## Phase 5 Technology Tree Expansion: enriches the 4 Eras across 8 interconnected branches
## (agriculture, logistics, metallurgy, construction, craft, administration, exploration, navigation)
## with optional specialization paths, genuine industrial unlocks, and automated DAG validation.

static func register_all(registry: DataRegistry) -> void:
	# Assign branches to existing 16 core techs cleanly
	var existing_branches: Dictionary = {
		&"masonry": &"construction",
		&"logistics": &"logistics",
		&"fast_roads": &"logistics",
		&"conservation": &"agriculture",
		&"stewardship": &"administration",
		&"copper_prospecting": &"metallurgy",
		&"copper_tools": &"metallurgy",
		&"grand_monuments_1": &"construction",
		&"bronze_alloy": &"metallurgy",
		&"carts": &"logistics",
		&"advanced_workshops": &"craft",
		&"royal_roads": &"logistics",
		&"goldsmithing": &"metallurgy",
		&"imperial_admin": &"administration",
		&"pharaoh_feasts": &"agriculture",
		&"great_pyramid_tech": &"construction",
	}
	for tid in existing_branches:
		var t := registry.get_tech(tid)
		if t != null:
			t.branch = existing_branches[tid]

	var new_techs: Array[Array] = [
		# --- Ère I : Argile et Limon ---
		[&"forestry", 1, &"craft", "Exploitation du bois", "Récoltez le bois des bosquets et replantez les arbres.", {}, [&"logistics"], [], 106],
		[&"village_guard", 1, &"logistics", "Garde du village", "Fabriquez des boucliers et protégez les routes. Les raids deviennent possibles si votre prospérité attire des bandits.", {}, [&"forestry"], [], 107],
		[&"weaving", 1, &"craft", "Tressage & Lin", "Débloque la culture du lin, la corderie et le tissage artisanal.", {&"brick": 18, &"papyrus_scroll": 8}, [], [&"flax_field", &"rope_maker", &"loom_workshop"], 101],
		[&"pottery", 1, &"craft", "Poterie & Jarres", "Améliore le stockage des ateliers (+15 %) grâce aux amphores d'argile.", {&"brick": 22, &"papyrus_scroll": 10}, [], [], 102],
		[&"primitive_irrigation", 1, &"agriculture", "Irrigation primitive", "Prépare les canaux et bassins permettant d'étendre les cultures loin du Nil.", {&"brick": 24, &"papyrus_scroll": 12}, [], [], 103],
		[&"cartography", 1, &"exploration", "Cartographie du Nil", "Améliore l'organisation des expéditions et la lecture des régions naturelles.", {&"papyrus_scroll": 16, &"brick": 15}, [], [], 104],
		[&"site_planning", 1, &"construction", "Planification des chantiers", "Débloque le placement de fondations à distance dans tous les secteurs découverts ; les ouvriers y acheminent automatiquement les matériaux.", {&"papyrus_scroll": 20, &"brick": 30}, [&"masonry"], [], 105],

		# --- Ère II : Cuivre ---
		[&"carpentry", 2, &"craft", "Menuiserie & Charbon", "Débloque la scierie, la charbonnière et la fonte au charbon.", {&"brick": 45, &"cut_stone": 20, &"papyrus_scroll": 25}, [&"masonry"], [&"sawmill", &"charcoal_burner"], 201],
		[&"accounting", 2, &"administration", "Comptabilité royale", "Débloque l'atelier d'encre et les outils de diagnostic industriel avancé.", {&"papyrus_scroll": 35, &"brick": 30}, [&"stewardship"], [&"ink_workshop"], 202],
		[&"animal_transport", 2, &"logistics", "Bêtes de somme", "Augmente la vitesse globale de transport terrestre (+10 %).", {&"brick": 40, &"ration": 18, &"papyrus_scroll": 22}, [&"logistics"], [], 203],
		[&"advanced_irrigation", 2, &"agriculture", "Chadoufs & Bassins", "Systèmes de levage d'eau permettant d'irriguer les plaines arides.", {&"cut_stone": 30, &"raw_wood": 15, &"papyrus_scroll": 24}, [&"primitive_irrigation", &"carpentry"], [], 204],
		[&"lifting_techniques", 2, &"construction", "Techniques de levage", "Cordages et poutres pour accélérer les grands chantiers.", {&"cut_stone": 35, &"rope": 18, &"papyrus_scroll": 25}, [&"masonry", &"weaving"], [], 205],
		[&"primitive_navigation", 2, &"navigation", "Navigation primitive", "Barques de roseaux et premiers embarcadères sur le Nil.", {&"papyrus_reed": 40, &"rope": 16, &"papyrus_scroll": 24}, [&"weaving", &"cartography"], [], 206],

		# --- Ère III : Bronze ---
		[&"shipbuilding", 3, &"navigation", "Construction navale", "Débloque la voilerie, les chantiers navals et les barges de marchandises.", {&"planks": 45, &"linen_cloth": 25, &"bronze_ingot": 18, &"papyrus_scroll": 45}, [&"primitive_navigation", &"carpentry", &"bronze_alloy"], [&"sailmaker"], 301],
		[&"river_ports", 3, &"navigation", "Ports commerciaux", "Infrastructures portuaires reliées au réseau routier pour le transport multimodal.", {&"cut_stone": 60, &"planks": 35, &"bronze_ingot": 20, &"papyrus_scroll": 50}, [&"shipbuilding", &"logistics"], [], 302],
		[&"wheelwrighting", 3, &"logistics", "Charronnerie & Caravanes", "Débloque la charronnerie et les convois longue distance pour les avant-postes.", {&"planks": 35, &"copper_ingot": 25, &"papyrus_scroll": 40}, [&"carts", &"carpentry"], [&"wheelwright"], 303],
		[&"logistics_relays", 3, &"logistics", "Relais logistiques", "Optimise les transferts entre régions industrielles et réduit les temps de chargement (-10 %).", {&"cut_stone": 55, &"bronze_ingot": 20, &"papyrus_scroll": 48}, [&"royal_roads", &"accounting"], [], 304],
		[&"advanced_furnaces", 3, &"metallurgy", "Fours avancés", "Améliore le rendement et la vitesse des ateliers métallurgiques (+15 %).", {&"fired_brick": 45, &"bronze_ingot": 28, &"charcoal": 30, &"papyrus_scroll": 50}, [&"bronze_alloy", &"carpentry"], [], 305],
		[&"mass_production", 3, &"craft", "Production de masse", "Standardise les chaînes de fabrication et débloque les outils en bronze.", {&"bronze_ingot": 35, &"planks": 40, &"papyrus_scroll": 55}, [&"advanced_workshops", &"copper_tools"], [], 306],
		[&"monumental_sites", 3, &"construction", "Chantiers monumentaux", "Techniques avancées de mortier et de taille pour les complexes monumentaux.", {&"cut_stone": 80, &"mortar": 40, &"bronze_ingot": 25, &"papyrus_scroll": 55}, [&"grand_monuments_1", &"lifting_techniques"], [], 307],

		# --- Ère IV : Âge d'Or ---
		[&"royal_academies", 4, &"administration", "Académies royales", "Débloque l'Académie royale produisant des Traités techniques.", {&"polished_stone": 50, &"gold_bar": 18, &"papyrus_scroll": 90, &"ink": 40}, [&"imperial_admin", &"accounting"], [&"academy"], 401],
		[&"monumental_engineering", 4, &"construction", "Ingénierie monumentale", "Prépare les projets de prestige au-delà de la Grande Pyramide.", {&"polished_stone": 70, &"bronze_ingot": 45, &"gold_bar": 22, &"papyrus_scroll": 100}, [&"monumental_sites", &"goldsmithing"], [], 402],
		[&"automated_construction", 4, &"logistics", "Construction automatisée", "Bureaux de construction et plans réutilisables à grande échelle.", {&"cut_stone": 80, &"planks": 60, &"bronze_ingot": 35, &"papyrus_scroll": 95}, [&"logistics_relays", &"mass_production"], [], 403],
		[&"advanced_navigation", 4, &"navigation", "Grands navires du Nil", "Grands navires fluviaux à haute capacité pour relier tout l'empire.", {&"planks": 80, &"sails": 30, &"bronze_ingot": 40, &"gold_bar": 15, &"papyrus_scroll": 85}, [&"river_ports"], [], 404],
		[&"sacred_architecture", 4, &"construction", "Architecture sacrée", "Temples, obélisques monumentaux et palais royaux de prestige.", {&"polished_stone": 90, &"gold_bar": 35, &"precious_goods": 20, &"papyrus_scroll": 110}, [&"monumental_engineering", &"royal_academies"], [], 405],
		[&"urban_planning", 4, &"administration", "Urbanisme impérial", "Districts industriels et quartiers d'artisans à haute efficacité.", {&"fired_brick": 80, &"cut_stone": 70, &"ration": 50, &"papyrus_scroll": 90}, [&"imperial_admin", &"pharaoh_feasts"], [], 406],
	]

	for td in new_techs:
		var tid: StringName = td[0]
		if registry.get_tech(tid) != null:
			continue
		var t := TechData.new()
		t.id = tid
		t.era = int(td[1])
		t.branch = td[2]
		t.display_name = str(td[3])
		t.description = str(td[4])
		t.cost = td[5]
		var prereqs: Array[StringName] = []
		for p in td[6]:
			prereqs.append(StringName(p))
		t.prerequisites = prereqs
		var u_blds: Array[StringName] = []
		for ub in td[7]:
			u_blds.append(StringName(ub))
		t.unlocks_buildings = u_blds
		t.order_index = int(td[8])

		# Targeted data-driven gameplay bonuses where appropriate
		match tid:
			&"pottery":
				t.workshop_storage_multiplier_bonus = 0.15
			&"animal_transport":
				t.global_worker_speed_bonus = 0.10
			&"logistics_relays":
				t.load_time_reduction = 0.10
			&"advanced_furnaces":
				t.processor_speed_bonus = 0.15
			&"site_planning":
				t.unlocks_remote_planning = true

		registry.register_tech(t)

	_apply_science_pack_progression(registry)
	_stage_industries(registry)


static func _stage_industries(registry: DataRegistry) -> void:
	var branches := {
		&"weaving": &"logistics", &"cartography": &"logistics",
		&"primitive_irrigation": &"pottery", &"pottery": &"masonry",
		&"copper_prospecting": &"masonry", &"carpentry": &"forestry",
		&"animal_transport": &"carpentry", &"lifting_techniques": &"carpentry",
		&"primitive_navigation": &"carpentry", &"bronze_alloy": &"village_guard",
	}
	for id in branches:
		var tech := registry.get_tech(id)
		if not tech.prerequisites.has(branches[id]):
			tech.prerequisites.append(branches[id])
	var stages := {
		&"masonry": [&"limestone_quarry"],
		&"logistics": [&"royal_depot"],
		&"pottery": [&"sand_dredger", &"mortar_mixer"],
		&"site_planning": [&"flood_dike", &"fortified_wall"],
		&"cartography": [&"watchtower"],
		&"conservation": [&"date_grove", &"fishery"],
		&"primitive_irrigation": [&"barley_field", &"irrigation_canal"],
		&"forestry": [&"timber_camp", &"tree_nursery"],
		&"village_guard": [&"guard_post", &"armory"],
		&"carpentry": [&"brick_kiln"],
		&"animal_transport": [&"trading_post"],

		&"primitive_navigation": [&"river_port"],
		&"lifting_techniques": [&"loom_workshop"],
	}
	for id in stages:
		for bid in stages[id]:
			var building := registry.get_building(bid)
			var old := registry.get_tech(building.required_tech_id)
			if old != null:
				old.unlocks_buildings.erase(bid)
			building.required_tech_id = id
			var tech := registry.get_tech(id)
			if not tech.unlocks_buildings.has(bid):
				tech.unlocks_buildings.append(bid)


static func _apply_science_pack_progression(registry: DataRegistry) -> void:
	# Ensure science workshop unlocks are visible in tech details
	var t_copper := registry.get_tech(&"copper_prospecting")
	if t_copper != null and not t_copper.unlocks_buildings.has(&"scriptorium"):
		t_copper.unlocks_buildings.append(&"scriptorium")
	var t_bronze := registry.get_tech(&"bronze_alloy")
	if t_bronze != null and not t_bronze.unlocks_buildings.has(&"instrument_workshop"):
		t_bronze.unlocks_buildings.append(&"instrument_workshop")

	# Rebalance all tech costs onto the 4 progressive Science Packs without circular locks.
	# Gateways that unlock the next tier's science workshop ONLY require prior-tier packs!
	var gateway_era2: Array[StringName] = [&"copper_prospecting", &"carpentry", &"animal_transport", &"primitive_navigation", &"lifting_techniques"]
	var gateway_era3: Array[StringName] = [&"bronze_alloy"]
	var gateway_era4: Array[StringName] = [&"imperial_admin", &"goldsmithing", &"royal_academies"]

	for tid in registry.get_all_tech_ids():
		var t := registry.get_tech(tid)
		if t == null:
			continue
		match t.era:
			1:
				var qty1 := 10 if tid == &"masonry" else (12 if tid == &"logistics" else (14 if tid in [&"weaving", &"pottery", &"cartography"] else (15 if tid == &"site_planning" else 18)))
				t.cost = {&"science_tablet": qty1}
			2:
				if gateway_era2.has(tid):
					t.cost = {&"science_tablet": 35}
				else:
					t.cost = {&"science_tablet": 30, &"science_manuscript": 20}
			3:
				if gateway_era3.has(tid):
					t.cost = {&"science_tablet": 45, &"science_manuscript": 35}
				else:
					t.cost = {&"science_tablet": 40, &"science_manuscript": 30, &"science_instrument": 20}
			4:
				if gateway_era4.has(tid):
					t.cost = {&"science_tablet": 55, &"science_manuscript": 45, &"science_instrument": 30}
				else:
					var scale4 := 1.4 if tid == &"great_pyramid_tech" else 1.0
					t.cost = {
						&"science_tablet": int(round(60.0 * scale4)),
						&"science_manuscript": int(round(50.0 * scale4)),
						&"science_instrument": int(round(35.0 * scale4)),
						&"tech_treatise": int(round(20.0 * scale4)),
					}


## Automated Phase 5 & Phase 14 graph validator: verifies zero cycles, valid prereqs,
## monotonic era dependencies, valid cost items, and valid building/recipe tech references.
static func validate_tech_and_content_graph(registry: DataRegistry) -> Dictionary:
	var issues: PackedStringArray = []
	var all_techs := registry.get_all_tech_ids()

	# 1. Validate every tech's prerequisites, era monotonicity, and cost items
	for tid in all_techs:
		var t := registry.get_tech(tid)
		for pre_id in t.prerequisites:
			var pre := registry.get_tech(pre_id)
			if pre == null:
				issues.append("Tech '%s' references missing prerequisite '%s'" % [String(tid), String(pre_id)])
			elif pre.era > t.era:
				issues.append("Tech '%s' (Era %d) depends on later-era tech '%s' (Era %d)" % [String(tid), t.era, String(pre_id), pre.era])
		for item_k in t.cost:
			if registry.get_item(StringName(item_k)) == null:
				issues.append("Tech '%s' cost references unknown item '%s'" % [String(tid), str(item_k)])

	# 2. Cycle detection via 3-color DFS (0=unvisited, 1=visiting, 2=done)
	var color: Dictionary = {}
	for tid in all_techs:
		if int(color.get(tid, 0)) == 0:
			if _has_cycle_dfs(tid, registry, color):
				issues.append("Circular dependency detected involving tech '%s'" % String(tid))

	# 3. Validate all buildings' required_tech_id & items
	for bid in registry.get_all_building_ids():
		var b := registry.get_building(bid)
		if b.required_tech_id != &"" and registry.get_tech(b.required_tech_id) == null:
			issues.append("Building '%s' requires unknown tech '%s'" % [String(bid), String(b.required_tech_id)])
		for k in b.input_items:
			if registry.get_item(StringName(k)) == null:
				issues.append("Building '%s' input references unknown item '%s'" % [String(bid), str(k)])
		for k in b.output_items:
			if registry.get_item(StringName(k)) == null:
				issues.append("Building '%s' output references unknown item '%s'" % [String(bid), str(k)])

	# 4. Validate all recipes
	for rid in registry.recipes:
		var r: Resource = registry.recipes[rid]
		if registry.get_building(r.building_id) == null:
			issues.append("Recipe '%s' references unknown building '%s'" % [String(rid), String(r.building_id)])
		if r.required_tech_id != &"" and registry.get_tech(r.required_tech_id) == null:
			issues.append("Recipe '%s' requires unknown tech '%s'" % [String(rid), String(r.required_tech_id)])
		for k in r.input_items:
			if registry.get_item(StringName(k)) == null:
				issues.append("Recipe '%s' input references unknown item '%s'" % [String(rid), str(k)])
		for k in r.output_items:
			if registry.get_item(StringName(k)) == null:
				issues.append("Recipe '%s' output references unknown item '%s'" % [String(rid), str(k)])

	return {
		"ok": issues.is_empty(),
		"issues": issues,
		"tech_count": all_techs.size(),
		"item_count": registry.get_all_item_ids().size(),
		"building_count": registry.get_all_building_ids().size(),
		"recipe_count": registry.recipes.size(),
	}


static func _has_cycle_dfs(tid: StringName, registry: DataRegistry, color: Dictionary) -> bool:
	color[tid] = 1
	var t := registry.get_tech(tid)
	if t != null:
		for pre_id in t.prerequisites:
			var c := int(color.get(pre_id, 0))
			if c == 1:
				return true
			if c == 0 and _has_cycle_dfs(pre_id, registry, color):
				return true
	color[tid] = 2
	return false

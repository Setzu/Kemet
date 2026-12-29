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
		[&"oases_harvesting", 1, &"agriculture", "Culture des palmeraies", "Aménage les premières palmeraies le long du Nil pour récolter des dattes nourrissantes.", {&"brick": 15, &"papyrus_scroll": 6}, [], 99],
		[&"nile_fishing", 1, &"agriculture", "Pêche fluviale", "Installe des pêcheries sur les berges du Nil pour approvisionner vos ouvriers en poisson frais.", {&"brick": 15, &"papyrus_scroll": 6}, [], 100],
		[&"forestry", 1, &"craft", "Exploitation du bois", "Récoltez le bois des bosquets et replantez les arbres.", {}, [&"logistics"], 106],
		[&"village_guard", 1, &"logistics", "Garde du village", "Défense facultative. Fabriquez des boucliers et protégez les routes. Les armes avancées nécessitent aussi les recherches de métallurgie ou de menuiserie.", {}, [&"forestry"], 107],
		[&"weaving", 1, &"craft", "Tressage & Lin", "Débloque la culture du lin, la corderie et le tissage artisanal.", {&"brick": 18, &"papyrus_scroll": 8}, [], 101],
		[&"pottery", 1, &"craft", "Poterie & Jarres", "Améliore le stockage des ateliers (+15 %) grâce aux amphores d'argile.", {&"brick": 22, &"papyrus_scroll": 10}, [], 102],
		[&"primitive_irrigation", 1, &"agriculture", "Irrigation primitive", "Débloque les canaux, les champs d'orge et les jardins royaux.", {&"brick": 24, &"papyrus_scroll": 12}, [], 103],
		[&"cartography", 1, &"exploration", "Cartographie du Nil", "Débloque la tour de guet et réduit de 20 % la durée des nouvelles expéditions maritimes.", {&"papyrus_scroll": 16, &"brick": 15}, [], 104],
		[&"site_planning", 1, &"construction", "Planification des chantiers", "Débloque les digues du Nil et les murailles de brique pour aménager et protéger vos complexes industriels.", {&"papyrus_scroll": 20, &"brick": 30}, [&"masonry"], 105],

		# --- Ère II : Cuivre ---
		[&"carpentry", 2, &"craft", "Menuiserie & Charbon", "Débloque la scierie, la charbonnière et la fonte au charbon.", {&"brick": 45, &"cut_stone": 20, &"papyrus_scroll": 25}, [&"masonry"], 201],
		[&"accounting", 2, &"administration", "Comptabilité royale", "Débloque la fabrication d'encre et les manuscrits enluminés.", {&"papyrus_scroll": 35, &"brick": 30}, [&"stewardship", &"carpentry"], 202],
		[&"animal_transport", 2, &"logistics", "Bêtes de somme", "+1 capacité de transport des porteurs (3 unités), vitesse terrestre +10 % et débloque le Comptoir commercial.", {&"brick": 40, &"ration": 18, &"papyrus_scroll": 22}, [&"logistics"], 203],
		[&"advanced_irrigation", 2, &"agriculture", "Chadoufs & Bassins", "", {&"cut_stone": 30, &"raw_wood": 15, &"papyrus_scroll": 24}, [&"primitive_irrigation", &"carpentry", &"royal_archives"], 204],
		# --- Ère II : Cuivre & Pierre ---
		[&"royal_archives", 2, &"administration", "Archives royales", "Structure les scriptoriums de l'empire pour rédiger les manuscrits scientifiques.", {&"science_tablet": 28}, [&"copper_prospecting"], 200],
		[&"lifting_techniques", 2, &"construction", "Techniques de levage", "", {&"cut_stone": 35, &"rope": 18, &"papyrus_scroll": 25}, [&"masonry", &"weaving"], 205],
		[&"primitive_navigation", 2, &"navigation", "Navigation primitive", "Ouvre les ports, les routes par barque et les convois de chantier de 24 unités.", {&"papyrus_reed": 40, &"rope": 16, &"papyrus_scroll": 24}, [&"weaving"], 206],
		[&"warehouse_ii", 2, &"logistics", "Entrepôts II • Rayonnages", "Porte le plafond du stock partagé du royaume à 250 unités par ressource, quel que soit le nombre d’entrepôts.", {}, [&"royal_archives"], 207],

		# --- Ère III : Bronze ---
		[&"shipbuilding", 3, &"navigation", "Construction navale", "Débloque la voilerie pour fabriquer les voiles des bateaux de marchandises et des barges au port. Les convois de chantier gagnent 70 places.", {&"planks": 45, &"linen_cloth": 25, &"bronze_ingot": 18, &"papyrus_scroll": 45}, [&"bronze_alloy"], 301],
		[&"river_ports", 3, &"navigation", "Ports commerciaux", "Réduit de 25 % les temps de chargement et de déchargement sur les lignes fluviales et la durée des convois de chantier.", {&"cut_stone": 60, &"planks": 35, &"bronze_ingot": 20, &"papyrus_scroll": 50}, [&"bronze_alloy", &"accounting"], 302],
		[&"logistics_relays", 3, &"logistics", "Relais logistiques", "Optimise les transferts entre régions industrielles et réduit les temps de chargement (-10 %).", {&"cut_stone": 55, &"bronze_ingot": 20, &"papyrus_scroll": 48}, [&"royal_roads", &"accounting"], 304],
		[&"advanced_furnaces", 3, &"metallurgy", "Fours avancés", "", {&"fired_brick": 45, &"bronze_ingot": 28, &"charcoal": 30, &"papyrus_scroll": 50}, [&"bronze_alloy", &"carpentry"], 305],
		[&"mass_production", 3, &"craft", "Production de masse", "", {&"bronze_ingot": 35, &"planks": 40, &"papyrus_scroll": 55}, [&"advanced_workshops", &"copper_tools"], 306],
		[&"monumental_sites", 3, &"construction", "Chantiers monumentaux", "", {&"cut_stone": 80, &"mortar": 40, &"bronze_ingot": 25, &"papyrus_scroll": 55}, [&"grand_monuments_1", &"lifting_techniques", &"bronze_alloy"], 307],
		[&"warehouse_iii", 3, &"logistics", "Entrepôts III • Magasins à étages", "Porte le plafond du stock partagé du royaume à 500 unités par ressource, quel que soit le nombre d’entrepôts.", {}, [&"warehouse_ii", &"bronze_alloy"], 308],

		# --- Ère IV : Âge d'Or ---
		[&"royal_academies", 4, &"administration", "Académies royales", "", {&"polished_stone": 50, &"gold_bar": 18, &"papyrus_scroll": 90, &"ink": 40}, [&"imperial_admin", &"accounting"], 401],
		[&"monumental_engineering", 4, &"construction", "Ingénierie monumentale", "", {&"polished_stone": 70, &"bronze_ingot": 45, &"gold_bar": 22, &"papyrus_scroll": 100}, [&"monumental_sites", &"imperial_admin"], 402],
		[&"automated_construction", 4, &"logistics", "Construction automatisée", "Augmente de 50 % la vitesse de travail des ouvriers sur les chantiers de construction.", {&"cut_stone": 80, &"planks": 60, &"bronze_ingot": 35, &"papyrus_scroll": 95}, [&"logistics_relays", &"mass_production", &"imperial_admin"], 403],
		[&"advanced_navigation", 4, &"navigation", "Grands navires du Nil", "Augmente de 50 % la capacité des bateaux sur les lignes fluviales et celle des convois de chantier.", {&"planks": 80, &"sails": 30, &"bronze_ingot": 40, &"gold_bar": 15, &"papyrus_scroll": 85}, [&"river_ports", &"shipbuilding", &"imperial_admin"], 404],
		[&"sacred_architecture", 4, &"construction", "Architecture sacrée", "", {&"polished_stone": 90, &"gold_bar": 35, &"precious_goods": 20, &"papyrus_scroll": 110}, [&"monumental_sites", &"royal_academies"], 405],
		[&"urban_planning", 4, &"administration", "Urbanisme impérial", "Chaque habitation active reliée à la route accueille 2 ouvriers supplémentaires.", {&"fired_brick": 80, &"cut_stone": 70, &"ration": 50, &"papyrus_scroll": 90}, [&"imperial_admin", &"pharaoh_feasts"], 406],
		[&"warehouse_iv", 4, &"logistics", "Entrepôts IV • Réserves royales", "Porte le plafond du stock partagé du royaume à 1000 unités par ressource, quel que soit le nombre d’entrepôts.", {}, [&"warehouse_iii", &"royal_academies"], 407],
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
		t.order_index = int(td[7])

		# Targeted data-driven gameplay bonuses where appropriate
		match tid:
			&"warehouse_ii":
				t.warehouse_capacity = 250
			&"warehouse_iii":
				t.warehouse_capacity = 500
			&"warehouse_iv":
				t.warehouse_capacity = 1000
			&"pottery":
				t.workshop_storage_multiplier_bonus = 0.15
			&"animal_transport":
				t.global_worker_speed_bonus = 0.10
			&"logistics_relays":
				t.load_time_reduction = 0.10
			&"site_planning":
				t.unlocks_remote_planning = true

		registry.register_tech(t)

	_apply_science_pack_progression(registry)
	_stage_industries(registry)
	_finalize_rewards(registry)


static func _finalize_rewards(registry: DataRegistry) -> void:
	var bonuses := {
		&"advanced_irrigation": [0.25, [&"wheat_field", &"barley_field", &"flax_field", &"date_grove"]],
		&"lifting_techniques": [0.20, [&"limestone_quarry"]],
		&"advanced_furnaces": [0.15, [&"copper_smelter", &"bronze_foundry", &"gold_refinery"]],
		&"mass_production": [0.30, [&"toolmaker", &"brick_workshop", &"brick_workshop_t2"]],
		&"monumental_sites": [0.25, [&"mortar_mixer", &"stone_mason", &"stone_mason_t2"]],
		&"monumental_engineering": [0.35, [&"stone_polisher", &"sawmill"]],
		&"sacred_architecture": [0.35, [&"jeweler", &"gold_refinery"]],
		&"royal_academies": [0.30, [&"academy"]],
	}
	for tid in registry.get_all_tech_ids():
		var t := registry.get_tech(tid)
		t.unlocks_buildings.clear()
		t.unlocks_monuments.clear()
		t.unlocks_recipes.clear()
		t.unlocks_upgrades.clear()
		if bonuses.has(tid):
			t.targeted_speed_bonus = bonuses[tid][0]
			t.production_targets.assign(bonuses[tid][1])
			var names := PackedStringArray()
			for bid in t.production_targets:
				names.append(registry.get_building(bid).display_name)
			t.description = "Cadence de production +%d %% pour %s." % [roundi(t.targeted_speed_bonus * 100), ", ".join(names)]
	registry.get_tech(&"lifting_techniques").description += " Les convois de chantier gagnent 16 places."
	registry.get_tech(&"monumental_sites").description += " Permet de fonder un Obélisque monumental."
	registry.get_tech(&"monumental_engineering").description += " Prépare la recherche de la Grande Pyramide."
	registry.get_tech(&"sacred_architecture").description += " Permet de fonder le Grand Temple de Rê."
	# Derive rewards from actual placement and recipe gates.
	for bid in registry.get_all_building_ids():
		var b := registry.get_building(bid)
		var upgrade := registry.get_tech(b.upgrade_required_tech_id)
		if upgrade != null and b.upgrade_to_id != &"" and b.category != BuildingData.Category.MONUMENT:
			upgrade.unlocks_upgrades.append(b.upgrade_to_id)
		var t := registry.get_tech(b.required_tech_id)
		if t == null:
			continue
		if b.category == BuildingData.Category.MONUMENT:
			t.unlocks_monuments.append(bid)
		elif b.buildable_directly:
			t.unlocks_buildings.append(bid)
	for rid in registry.recipes:
		var t := registry.get_tech(registry.recipes[rid].required_tech_id)
		if t != null:
			t.unlocks_recipes.append(rid)


static func _stage_industries(registry: DataRegistry) -> void:
	var branches := {
		&"weaving": &"logistics", &"cartography": &"logistics",
		&"primitive_irrigation": &"pottery", &"pottery": &"masonry",
		&"copper_prospecting": &"masonry", &"carpentry": &"forestry",
		&"animal_transport": &"carpentry", &"lifting_techniques": &"carpentry",
		&"primitive_navigation": &"carpentry", &"site_planning": &"forestry",
	}
	for id in branches:
		var tech := registry.get_tech(id)
		if not tech.prerequisites.has(branches[id]):
			tech.prerequisites.append(branches[id])
	var stages := {
		&"masonry": [&"limestone_quarry", &"sand_dredger", &"mortar_mixer"],
		&"oases_harvesting": [&"date_grove"],
		&"nile_fishing": [&"fishery"],
		&"logistics": [&"royal_depot"],
		&"site_planning": [&"flood_dike", &"fortified_wall", &"brick_kiln"],
		&"cartography": [&"watchtower"],
		&"primitive_irrigation": [&"barley_field", &"irrigation_canal", &"royal_garden"],
		&"forestry": [&"timber_camp", &"tree_nursery"],
		&"village_guard": [&"guard_post", &"armory", &"barracks"],
		&"weaving": [&"flax_field", &"rope_maker", &"loom_workshop"],
		&"animal_transport": [&"trading_post"],
		&"royal_archives": [&"scriptorium"],
		&"accounting": [&"grand_house_of_life"],
		&"primitive_navigation": [&"river_port"],
	}
	for id in stages:
		for bid in stages[id]:
			var building := registry.get_building(bid)
			if building == null:
				continue
			building.required_tech_id = id

	# Hide dead-end workshops from direct build catalog (kept registered only for legacy save safety).
	for dead_bid in [&"wheelwright", &"shipyard"]:
		var db := registry.get_building(dead_bid)
		if db != null:
			db.buildable_directly = false
			db.required_tech_id = &""


static func _apply_science_pack_progression(registry: DataRegistry) -> void:
	# Rebalance all tech costs onto the 4 progressive Science Packs without circular locks.
	# Gateways that unlock the next tier's science workshop ONLY require prior-tier packs!
	var gateway_era2: Array[StringName] = [&"royal_archives", &"copper_prospecting", &"carpentry", &"animal_transport", &"primitive_navigation", &"lifting_techniques"]
	var gateway_era3: Array[StringName] = [&"bronze_alloy"]
	var gateway_era4: Array[StringName] = [&"imperial_admin", &"goldsmithing", &"royal_academies"]

	for tid in registry.get_all_tech_ids():
		var t := registry.get_tech(tid)
		if t == null:
			continue
		# Later eras keep the earlier production lines useful without making
		# tablets the dominant bottleneck. Gateway projects use prior packs only.
		match t.era:
			1:
				var qty := 10
				if tid in [&"oases_harvesting", &"nile_fishing", &"masonry", &"logistics"]:
					qty = 6
				elif tid in [&"weaving", &"pottery", &"cartography", &"site_planning", &"forestry"]:
					qty = 8
				t.cost = {&"science_tablet": qty}
			2:
				if gateway_era2.has(tid):
					t.cost = {&"science_tablet": 16}
				else:
					t.cost = {&"science_tablet": 18, &"science_manuscript": 14}
			3:
				if gateway_era3.has(tid):
					t.cost = {&"science_tablet": 28, &"science_manuscript": 24}
				else:
					t.cost = {&"science_tablet": 22, &"science_manuscript": 20, &"science_instrument": 18}
			4:
				if gateway_era4.has(tid):
					t.cost = {&"science_tablet": 28, &"science_manuscript": 26, &"science_instrument": 24}
				elif tid == &"great_pyramid_tech":
					t.cost = {&"science_tablet": 36, &"science_manuscript": 34, &"science_instrument": 32, &"tech_treatise": 28}
				else:
					t.cost = {&"science_tablet": 26, &"science_manuscript": 24, &"science_instrument": 22, &"tech_treatise": 20}


# Starting bricks bootstrap the brick workshop. Only count buildable producers,
# and never assume the target research or optional imports are already available.
static func _validate_supply(registry: DataRegistry, t: TechData, issues: PackedStringArray) -> void:
	var gates := {&"": true}
	var pending := t.prerequisites.duplicate()
	while not pending.is_empty():
		var tid: StringName = pending.pop_back()
		if gates.has(tid):
			continue
		gates[tid] = true
		var tech := registry.get_tech(tid)
		if tech != null:
			pending.append_array(tech.prerequisites)
	if t.id != &"village_guard" and gates.has(&"village_guard"):
		issues.append("Civil research '%s' requires village guard" % t.id)
	var supply := {&"brick": true}
	var changed := true
	while changed:
		var before := supply.size()
		for bid in registry.get_all_building_ids():
			var b := registry.get_building(bid)
			if not b.buildable_directly or not gates.has(b.required_tech_id) or not supply.has_all(b.build_cost.keys()):
				continue
			if supply.has_all(b.input_items.keys()):
				for item in b.output_items:
					supply[item] = true
			for recipe in registry.get_recipes_for_building(bid):
				if gates.has(recipe.required_tech_id) and supply.has_all(recipe.input_items.keys()):
					for item in recipe.output_items:
						supply[item] = true
		changed = supply.size() > before
	for item in t.cost:
		if not supply.has(item):
			issues.append("Missing production chain for '%s' before '%s'" % [item, t.id])


## Automated Phase 5 & Phase 14 graph validator: verifies zero cycles, valid prereqs,
## monotonic era dependencies, valid cost items, and valid building/recipe tech references.
static func validate_tech_and_content_graph(registry: DataRegistry) -> Dictionary:
	var issues: PackedStringArray = []
	var all_techs := registry.get_all_tech_ids()

	# 1. Validate every tech's prerequisites, era monotonicity, and cost items
	for tid in all_techs:
		var t := registry.get_tech(tid)
		_validate_supply(registry, t, issues)
		if not t.has_direct_reward():
			issues.append("Technology '%s' has no direct reward" % tid)
		for bid in t.unlocks_buildings + t.unlocks_monuments:
			var reward := registry.get_building(bid)
			if reward == null or reward.required_tech_id != tid:
				issues.append("Incorrect building reward '%s' for '%s'" % [bid, tid])
		for bid in t.production_targets:
			var target := registry.get_building(bid)
			if target == null or target.category not in [BuildingData.Category.EXTRACTION, BuildingData.Category.PRODUCTION]:
				issues.append("Invalid production target '%s' for '%s'" % [bid, tid])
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
		if b.upgrade_to_id != &"":
			var next := registry.get_building(b.upgrade_to_id)
			if next == null or next.required_tech_id != b.upgrade_required_tech_id:
				issues.append("Upgrade gate mismatch for '%s'" % bid)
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

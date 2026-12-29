extends SceneTree

var _failures: Array[String] = []


func _initialize() -> void:
	_run_async()


func _run_async() -> void:
	await process_frame
	# Never allow automated tests to overwrite the player's real user://savegame.json via autosave!
	var sm := root.get_node_or_null("SettingsManager")
	if sm != null and "autosave_enabled" in sm:
		sm.autosave_enabled = false
	await _run_all_tests()
	# Allow queued scenes and the audio mixer to release their last playbacks.
	await create_timer(0.3, true, false, true).timeout
	if _failures.is_empty():
		print("ALL TESTS PASSED")
		quit(0)
	else:
		for f in _failures:
			push_error("TEST FAILURE: " + f)
		quit(1)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


# --- PROCEDURAL WORLD TEST HELPERS ---

func _new_sim(p_seed: int = 1337, place_mastaba: bool = true) -> SimulationEngine:
	var sim := SimulationEngine.new()
	sim.setup_starting_map(p_seed)
	if place_mastaba and sim.get_monument_building() == null:
		sim.place_building(DataRegistry.BUILDING_MASTABA, sim.world_gen.mastaba_origin, false, false, true)
	return sim


func _prepare_pad(sim: SimulationEngine, origin: Vector2i, size: Vector2i = Vector2i(2, 2)) -> void:
	for dy in range(size.y):
		for dx in range(size.x):
			var c := origin + Vector2i(dx, dy)
			sim.sector_manager.set_cell_discovered(c, true)
			sim.grid.set_terrain(c, WorldGrid.TERRAIN_SAND)
			sim.grid.set_deposit(c, &"")
			sim.grid.remove_decor(c)
			sim.grid.clear_road(c)


func _prepare_road_cell(sim: SimulationEngine, cell: Vector2i) -> void:
	sim.sector_manager.set_cell_discovered(cell, true)
	sim.grid.set_terrain(cell, WorldGrid.TERRAIN_SAND)
	sim.grid.set_deposit(cell, &"")
	sim.grid.remove_decor(cell)


func _connect_buildings_road(sim: SimulationEngine, b_from: BuildingInstance, b_to: BuildingInstance, road_type: StringName = WorldGrid.ROAD_DIRT) -> void:
	# BFS over open cells (avoiding buildings) from cells adjacent to b_from to cells adjacent to b_to.
	var start_cells: Array[Vector2i] = []
	var goal_set: Dictionary = {}
	for c in b_from.occupied_cells:
		for d in WorldGrid.CARDINAL_DIRS:
			var nb := c + d
			if sim.grid.is_in_bounds(nb) and not sim.grid.has_building(nb) and not sim.grid.is_water(nb) and sim.grid.get_deposit(nb) == &"":
				start_cells.append(nb)
	for c in b_to.occupied_cells:
		for d in WorldGrid.CARDINAL_DIRS:
			var nb := c + d
			if sim.grid.is_in_bounds(nb) and not sim.grid.has_building(nb) and not sim.grid.is_water(nb) and sim.grid.get_deposit(nb) == &"":
				goal_set[nb] = true
	var parent: Dictionary = {}
	var queue: Array[Vector2i] = []
	for s in start_cells:
		if not parent.has(s):
			parent[s] = s
			queue.append(s)
	var head := 0
	var found := Vector2i(-1, -1)
	while head < queue.size():
		var cur := queue[head]
		head += 1
		if goal_set.has(cur):
			found = cur
			break
		for d in WorldGrid.CARDINAL_DIRS:
			var nb := cur + d
			if not sim.grid.is_in_bounds(nb) or parent.has(nb) or sim.grid.has_building(nb):
				continue
			if sim.grid.is_water(nb) or sim.grid.get_deposit(nb) != &"":
				continue
			parent[nb] = cur
			queue.append(nb)
	if found == Vector2i(-1, -1):
		return
	var cur := found
	while true:
		_prepare_road_cell(sim, cur)
		sim.place_road(cur, road_type, false)
		var prev: Vector2i = parent[cur]
		if prev == cur:
			break
		cur = prev


func _place_road_line(sim: SimulationEngine, from_cell: Vector2i, to_cell: Vector2i, road_type: StringName = WorldGrid.ROAD_DIRT, charge_cost: bool = false) -> void:
	var cur := from_cell
	while cur.x != to_cell.x:
		if not sim.grid.has_building(cur):
			_prepare_road_cell(sim, cur)
			sim.place_road(cur, road_type, charge_cost)
		cur.x += signi(to_cell.x - cur.x)
	while cur.y != to_cell.y:
		if not sim.grid.has_building(cur):
			_prepare_road_cell(sim, cur)
			sim.place_road(cur, road_type, charge_cost)
		cur.y += signi(to_cell.y - cur.y)
	if not sim.grid.has_building(cur):
		_prepare_road_cell(sim, cur)
		sim.place_road(cur, road_type, charge_cost)


func _find_cell_with_deposit(sim: SimulationEngine, item_id: StringName, discovered_only: bool = true) -> Vector2i:
	for cell_key in sim.grid.deposits:
		if sim.grid.deposits[cell_key] == item_id:
			var c: Vector2i = cell_key
			if not discovered_only or sim.sector_manager.is_cell_discovered(c):
				return c
	return Vector2i(-1, -1)


func _find_water_adjacent_origin(sim: SimulationEngine, b_data: BuildingData) -> Vector2i:
	var m := sim.get_monument_building()
	var center := m.origin if m != null else sim.world_gen.spawn_cell
	for r in range(1, 25):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var orig := center + Vector2i(dx, dy)
				var chk := sim.grid.can_place_building(b_data, orig, 0)
				if bool(chk["ok"]):
					return orig
	return Vector2i(-1, -1)


func _find_extractor_origin_for_deposit(sim: SimulationEngine, building_id: StringName, item_id: StringName) -> Vector2i:
	var b_data := sim.registry.get_building(building_id)
	for cell_key in sim.grid.deposits:
		if sim.grid.deposits[cell_key] != item_id:
			continue
		var dep_cell: Vector2i = cell_key
		if not sim.sector_manager.is_cell_discovered(dep_cell):
			continue
		for dy in range(-3, 4):
			for dx in range(-3, 4):
				var orig := dep_cell + Vector2i(dx, dy)
				var all_dry_and_disc := true
				for cy in range(b_data.footprint.y):
					for cx in range(b_data.footprint.x):
						var c := orig + Vector2i(cx, cy)
						if not sim.grid.is_in_bounds(c) or sim.grid.is_water(c) or sim.grid.get_deposit(c) != &"" or sim.grid.has_building(c) or sim.grid.has_road(c):
							all_dry_and_disc = false
							break
						sim.sector_manager.set_cell_discovered(c, true)
						if sim.grid.has_decor(c):
							sim.grid.remove_decor(c)
					if not all_dry_and_disc:
						break
				if not all_dry_and_disc:
					continue
				var chk := sim.grid.can_place_building(b_data, orig, 0)
				if bool(chk["ok"]):
					return orig
	return Vector2i(-1, -1)


func _run_all_tests() -> void:
	test_data_registry_4_eras_and_obelisk()
	test_phase1_astar_components_and_spatial_index()
	test_phase2_configurable_logistics_and_routes()
	test_phase3_statistics_diagnostics_and_overlays()
	test_phase4_industrial_chains_recipes_and_coproducts()
	test_phase5_tech_tree_dag_and_branches()
	test_procedural_world_generation_and_fog()
	test_terrain_clutter_and_clearing()
	test_wild_resources()
	test_timber_groves()
	test_tree_nursery()
	test_exhaustible_deposits_constructible_and_infinite_water()
	test_manual_gathering_and_building_transfers()
	test_player_build_overlap_and_unstuck()
	await test_player_camera_recenter_and_sprint_animation()
	test_building_pause_and_priority_routing()
	test_population_housing_cap_and_upgrade()
	test_worker_construction_and_anti_softlock()
	test_pausing_building_reallocates_workers()
	test_warehouse_full_redistribution_cycle()
	test_automatic_delivery_order()
	test_compass_tech_hints_and_auto_clear()
	test_new_game_zero_softlock_guarantee()
	test_build_costs_royal_road_incremental_and_refund()
	test_metallurgy_chains_copper_bronze_gold()
	test_carts_multi_unit_and_royal_road_speed()
	test_tier2_workshop_upgrade_in_place()
	test_4_era_tech_bonuses_data_driven()
	test_progressive_tech_funding_and_auto_research()
	test_warehouse_capacity_100_and_no_loops()
	test_save_v5_and_legacy_v1_migration()
	test_french_pluralization_in_costs()
	test_completed_monument_stops_deliveries_recalls_transit_and_agrees_french()
	test_settings_manager_persistence_and_audio_buses()
	await test_three_monuments_great_pyramid_and_victory_screen()
	await test_toolbar_declutter_unlock_flash_and_escape_chain()
	await test_catalog_feedback()
	await test_ux_dock_categories_alerts_inspector_actions_and_help()
	await test_minimap_layers_navigation_and_reset()
	await test_ui_resolutions_100_resources_100_buildings_and_assets()
	await test_tech_tree_dag_layout_scaling_and_zoom()
	await test_physical_logistics_overhaul_all_scenarios()
	await test_logistics_consistency_upgrades_research_and_reserves()
	await test_new_game_maison_de_vie_catalog_to_first_research()
	await test_phase1_science_packs_labs_and_research_queue()
	await test_phase2_prosperity_smoothing_tiers_and_ui()
	await test_phase3_bandits_defense_and_expeditions()
	await test_phase4_exploration_pois_tools_and_persistence()
	await test_phase5_royal_commissions_physical_delivery_and_save()
	await test_phase6_nile_floods_irrigation_sandstorms_and_save()
	await test_phase7_river_ports_boats_multimodal_and_save()
	await test_phase8_external_trade_contracts_thresholds_and_save()
	await test_phase9_regional_districts_networks_and_save()
	await test_phase10_monumental_scale_endgame_and_multi_delivery()
	await test_phase11_game_modes_peaceful_hard_and_save()
	await test_phases12_to_15_long_run_notifications_and_benchmarks()
	await test_building_relocation_preserves_state_and_blocks_monuments()
	await test_player_squeak_through_corner_slide_and_foundations()
	await test_resource_codex_wiki_navigation()
	await test_nearest_consumer_and_port_trade_inspector()
	await test_hud_season_milestone_and_notifications()
	await test_bandits_respect_water_and_building_collisions()
	await test_blueprint_zone_copy_paste_preserves_configs_and_roads()
	await test_selective_building_transfer_popup_on_e()
	test_player_collides_with_pois_and_resource_deposits()
	test_warehouse_research()
	test_anno_shared_warehouse_pool_and_capacity()
	test_local_site_supplier()
	test_builder_chains_local_sites()
	test_anno_citizen_needs_and_satisfaction()
	test_anno_unmet_essential_needs_impact()
	test_terrain_constraints_and_geography()
	test_nile_two_banks_split_and_crossing()
	test_anno_civic_services_and_balance_ratios()
	test_anno_automatic_workshop_workforce()
	test_anno_sustainable_deposits_and_extraction_radius()
	test_v1_display_and_keybinding_options()


func test_data_registry_4_eras_and_obelisk() -> void:
	var reg := DataRegistry.load_default()
	_assert(reg.balance != null, "GameBalance should load from data/balance.tres")
	_assert(reg.get_all_item_ids().size() >= 15, "Registry should load at least 15 ItemData files")
	_assert(reg.get_all_building_ids().size() >= 26, "Registry should load at least 26 BuildingData files (got %d)" % reg.get_all_building_ids().size())
	_assert(reg.get_all_tech_ids().size() >= 16, "Registry should load at least 16 TechData files")
	_assert(reg.get_building(&"survey_obelisk") == null, "Removed survey_obelisk must not be registered")
	var r1 := reg.balance.get_obelisk_survey_cost(1)
	var r4 := reg.balance.get_obelisk_survey_cost(4)
	_assert(int(r1.get(DataRegistry.ITEM_BRICK, 0)) == 20 and int(r1.get(DataRegistry.ITEM_PAPYRUS_SCROLL, 0)) == 8, "Ring 1 obelisk cost should be 20 bricks + 8 scrolls")
	_assert(int(r4.get(DataRegistry.ITEM_BRICK, 0)) > int(r1.get(DataRegistry.ITEM_BRICK, 0)), "Ring 4 obelisk cost must scale above Ring 1")


func test_phase1_astar_components_and_spatial_index() -> void:
	var sim := _new_sim(1337)
	var base := sim.world_gen.spawn_cell + Vector2i(8, 0)
	_prepare_pad(sim, base, Vector2i(16, 8))
	var b_a := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, base, false, false, true)
	var b_b := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, base + Vector2i(10, 0), false, false, true)
	var b_iso := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, base + Vector2i(10, 4), false, false, true)

	# Connect b_a to b_b, leave b_iso on a disconnected road stub.
	_place_road_line(sim, base + Vector2i(2, 0), base + Vector2i(9, 0), WorldGrid.ROAD_DIRT, false)
	_prepare_road_cell(sim, base + Vector2i(9, 4))
	sim.place_road(base + Vector2i(9, 4), WorldGrid.ROAD_DIRT, false)
	sim.tick(0.05)

	_assert(sim.road_network.are_buildings_reachable(b_a, b_b), "Connected buildings must be reachable in O(1)")
	_assert(not sim.road_network.are_buildings_reachable(b_a, b_iso), "Disconnected road components must reject reachability in O(1)")
	_assert(sim.road_network.find_path(b_a, b_iso).is_empty(), "Disconnected buildings must return empty path")

	# Add a slightly longer royal bypass (y+2) vs direct dirt road (y+0): A* must pick the cheaper royal path!
	_place_road_line(sim, base + Vector2i(2, 1), base + Vector2i(2, 2), WorldGrid.ROAD_ROYAL, false)
	_place_road_line(sim, base + Vector2i(2, 2), base + Vector2i(9, 2), WorldGrid.ROAD_ROYAL, false)
	_place_road_line(sim, base + Vector2i(9, 1), base + Vector2i(9, 2), WorldGrid.ROAD_ROYAL, false)
	sim.tick(0.05)
	var opt_path := sim.road_network.find_path(b_a, b_b)
	_assert(not opt_path.is_empty(), "A* must find valid path")
	var used_royal := false
	for c in opt_path:
		if sim.grid.get_road_type(c) == WorldGrid.ROAD_ROYAL:
			used_royal = true
			break
	_assert(used_royal, "Weighted A* must prefer faster Royal bypass over slower direct Dirt road")

	# Spatial chunk index must return roads in rect accurately.
	var rect_roads := sim.grid.get_roads_in_rect(Rect2i(base, Vector2i(12, 4)))
	_assert(rect_roads.size() >= 10, "WorldGrid spatial chunk index must return visible roads accurately")


func test_phase2_configurable_logistics_and_routes() -> void:
	var LogisticsCfg := preload("res://scripts/core/systems/logistics_config.gd")
	var LogisticsRt := preload("res://scripts/core/systems/logistics_route.gd")

	var sim := _new_sim(1337)
	sim.unlocked_techs[DataRegistry.TECH_LOGISTICS] = true
	sim.unlocked_techs[DataRegistry.TECH_CARTS] = true
	var base := sim.world_gen.spawn_cell + Vector2i(8, 0)
	_prepare_pad(sim, base, Vector2i(16, 8))

	var wh_src := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, base, false, false, true)
	var wh_dst := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, base + Vector2i(5, 0), false, false, true)
	var ws := sim.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, base + Vector2i(10, 0), false, false, true)
	_place_road_line(sim, base + Vector2i(0, 2), base + Vector2i(11, 2), WorldGrid.ROAD_ROYAL, false)
	sim.tick(0.05)

	# 1. Warehouse IMPORT_ONLY blocks exports, min_reserve protects stock kingdom-wide, max_allowed caps storage!
	sim.shared_warehouse_pool.clear()
	sim.set_warehouse_mode(wh_src.id, LogisticsCfg.WarehouseMode.IMPORT_ONLY)
	sim.set_warehouse_mode(wh_dst.id, LogisticsCfg.WarehouseMode.IMPORT_ONLY)
	wh_src.add_input(DataRegistry.ITEM_CLAY, 10)
	for _i in range(40):
		sim.tick(0.1)
	_assert(wh_src.get_stored_count(DataRegistry.ITEM_CLAY) == 10, "IMPORT_ONLY warehouses must not export clay")

	sim.set_warehouse_mode(wh_src.id, LogisticsCfg.WarehouseMode.BIDIRECTIONAL)
	wh_src.logistics.min_reserve[DataRegistry.ITEM_CLAY] = 6
	for _i in range(250):
		sim.tick(0.1)
	_assert(wh_src.get_stored_count(DataRegistry.ITEM_CLAY) == 6, "Shared warehouse min_reserve=6 must protect clay kingdom-wide (got %d)" % wh_src.get_stored_count(DataRegistry.ITEM_CLAY))

	# Preset test & max_allowed
	sim.apply_warehouse_preset(wh_dst.id, &"construction_depot")
	_assert(wh_dst.accepts_delivery_item(DataRegistry.ITEM_BRICK), "Construction depot preset must accept bricks")
	_assert(not wh_dst.accepts_delivery_item(DataRegistry.ITEM_CLAY), "Construction depot preset must reject raw clay")
	wh_dst.logistics.max_allowed[DataRegistry.ITEM_BRICK] = 15
	_assert(wh_dst.get_free_input_space(DataRegistry.ITEM_BRICK) == 15, "max_allowed=15 must cap free input space to 15")

	# 2. Dedicated LogisticsRoute to an independent storage hub (Trading Post) with target_quantity = 8!
	for b_clr in sim.buildings.values():
		(b_clr as BuildingInstance).logistics.min_reserve.clear()
	sim.set_building_paused(wh_dst.id, true)
	wh_src.logistics.distribution_mode = LogisticsCfg.DistributionMode.CUSTOM
	var tp := sim.place_building(DataRegistry.BUILDING_TRADING_POST, base + Vector2i(0, 4), false, false, true)
	_place_road_line(sim, base + Vector2i(1, 2), base + Vector2i(1, 3), WorldGrid.ROAD_ROYAL, false)
	wh_src.add_input(DataRegistry.ITEM_BRICK, 20)
	var res := sim.create_logistics_route(wh_src.id, tp.id, [DataRegistry.ITEM_BRICK], 8, BuildingInstance.Priority.HIGH)
	_assert(bool(res["ok"]), "Creating warehouse-to-depot brick route must succeed")

	# Circular reverse route for bricks must be rejected!
	var bad_rev := sim.create_logistics_route(tp.id, wh_src.id, [DataRegistry.ITEM_BRICK], 8)
	_assert(not bool(bad_rev["ok"]), "Direct circular reverse route for overlapping items must be rejected")

	for _i in range(350):
		sim.tick(0.1)
		if tp.get_stored_count(DataRegistry.ITEM_BRICK) >= 8 and sim._count_workers_heading_to(tp.id) == 0:
			break
	_assert(tp.get_stored_count(DataRegistry.ITEM_BRICK) == 8, "Logistics route must maintain exact target_quantity=8 bricks (got %d)" % tp.get_stored_count(DataRegistry.ITEM_BRICK))

	# 3. DepartureCondition.FULL_LOAD with CART waits until 4 items available!
	var res_fl := sim.create_logistics_route(
		wh_src.id,
		tp.id,
		[DataRegistry.ITEM_CUT_STONE],
		12,
		BuildingInstance.Priority.NORMAL,
		LogisticsRt.TransportMode.CART,
		LogisticsRt.DepartureCondition.FULL_LOAD
	)
	_assert(bool(res_fl["ok"]), "FULL_LOAD cart route should be created")
	wh_src.add_input(DataRegistry.ITEM_CUT_STONE, 2)
	for _i in range(30):
		sim.tick(0.1)
	_assert(wh_src.get_stored_count(DataRegistry.ITEM_CUT_STONE) == 2, "FULL_LOAD cart route must wait when only 2/6 cut_stone available")
	wh_src.add_input(DataRegistry.ITEM_CUT_STONE, 4)
	for _i in range(200):
		sim.tick(0.1)
		if tp.get_stored_count(DataRegistry.ITEM_CUT_STONE) >= 6:
			break
	_assert(tp.get_stored_count(DataRegistry.ITEM_CUT_STONE) == 6, "FULL_LOAD cart route must dispatch once 6 units are ready")

	# 4. SaveManager v6 round-trip persists LogisticsConfig and LogisticsRoutes!
	var saved := SaveManager.serialize_simulation(sim)
	var reloaded := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(reloaded, saved), "v6 save with routes & warehouse configs must deserialize")
	_assert(reloaded.logistics_routes.size() == sim.logistics_routes.size(), "Reloaded simulation must preserve all logistics routes")
	var rel_dst: BuildingInstance = reloaded.buildings[wh_dst.id]
	_assert(int(rel_dst.logistics.max_allowed.get(DataRegistry.ITEM_BRICK, 0)) == 15, "Reloaded warehouse must preserve max_allowed")

	# 5. Removing destination building safely prunes routes!
	sim.remove_building(tp.id, false)
	_assert(sim.logistics_routes.is_empty(), "Removing a building must automatically prune all routes referencing it")
	_assert(ws != null, "Workshop reference valid")


func test_phase3_statistics_diagnostics_and_overlays() -> void:
	var Diag := preload("res://scripts/core/systems/diagnostics_analyzer.gd")
	var sim := _new_sim(1337)
	var base := sim.world_gen.spawn_cell + Vector2i(8, 0)
	_prepare_pad(sim, base, Vector2i(14, 6))

	var ws := sim.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, base, false, false, true)
	var ws_unlinked := sim.place_building(DataRegistry.BUILDING_STONE_MASON, base + Vector2i(6, 0), false, false, true)
	ws.add_input(DataRegistry.ITEM_CLAY, 5)
	ws.add_input(DataRegistry.ITEM_WATER, 5)
	_prepare_road_cell(sim, base + Vector2i(0, 2))
	sim.place_road(base + Vector2i(0, 2), WorldGrid.ROAD_DIRT, false)

	# Tick 20 seconds so production, consumption, and 5s historical samples accumulate!
	for _i in range(400):
		sim.tick(0.05)

	var brick_sum := sim.stats.get_item_summary(sim, DataRegistry.ITEM_BRICK)
	_assert(float(brick_sum["produced_per_min"]) > 0.0, "StatisticsTracker must record brick production/min")
	var clay_sum := sim.stats.get_item_summary(sim, DataRegistry.ITEM_CLAY)
	_assert(float(clay_sum["consumed_per_min"]) > 0.0, "StatisticsTracker must record clay consumption/min")
	_assert(sim.stats.history.size() >= 3, "StatisticsTracker must record 5s historical samples (got %d)" % sim.stats.history.size())

	var series := sim.stats.get_item_history_series(DataRegistry.ITEM_BRICK)
	_assert((series["prod_per_min"] as PackedFloat32Array).size() == sim.stats.history.size(), "History series must match sample count")

	var b_stats := sim.get_building_statistics(ws.id)
	_assert(float(b_stats["theoretical_per_min"]) > 0.0, "Building stats must compute theoretical output/min")
	_assert(float(b_stats["activity_ratio"]) > 0.2, "Active workshop must report positive activity ratio")

	var issues := sim.get_industrial_diagnostics()
	var found_no_road := false
	for iss in issues:
		if int(iss["code"]) == Diag.IssueCode.MISSING_ROAD and int(iss["building_id"]) == ws_unlinked.id:
			found_no_road = true
			break
	_assert(found_no_road, "DiagnosticsAnalyzer must flag unlinked Stone Mason with clickable building_id")


func test_phase4_industrial_chains_recipes_and_coproducts() -> void:
	var sim := _new_sim(1337)
	_assert(sim.registry.get_all_item_ids().size() >= 45, "Phase 4 must register >= 45 industrial items (got %d)" % sim.registry.get_all_item_ids().size())
	_assert(sim.registry.get_all_building_ids().size() >= 45, "Phase 4 must register >= 45 building definitions (got %d)" % sim.registry.get_all_building_ids().size())
	_assert(sim.registry.recipes.size() >= 12, "Phase 4 must register >= 12 alternative/coproduct recipes (got %d)" % sim.registry.recipes.size())

	var base := sim.world_gen.spawn_cell + Vector2i(8, 0)
	_prepare_pad(sim, base, Vector2i(14, 6))
	sim.unlocked_techs[DataRegistry.TECH_MASONRY] = true
	sim.unlocked_techs[&"carpentry"] = true

	# 1. Test Sawmill with coproduct (planks + plant_fiber) -> coproduct full NEVER deadlocks planks!
	var sawmill := sim.place_building(&"sawmill", base, false, false, true)
	_assert(sawmill != null, "Sawmill should place cleanly")
	_assert(sim.set_building_recipe(sawmill.id, &"sawmill_planks"), "Selecting sawmill_planks recipe should succeed")
	sawmill.add_input(&"raw_wood", 6)
	# Saturate plant_fiber coproduct output to max capacity!
	sawmill.output_storage[&"plant_fiber"] = sawmill.data.max_output_storage
	for _i in range(200):
		sim.tick(0.05)
	_assert(sawmill.get_output_count(&"planks") >= 2, "Saturated coproduct (plant_fiber) must NEVER deadlock main product (planks)")

	# 2. Switch Sawmill to alternative recipe (beams) and verify it crafts beams instead!
	_assert(sim.set_building_recipe(sawmill.id, &"sawmill_beams"), "Switching to sawmill_beams alternative recipe must succeed")
	sawmill.add_input(&"raw_wood", 3)
	for _i in range(200):
		sim.tick(0.05)
	_assert(sawmill.get_output_count(&"beams") >= 1, "Alternative recipe must craft beams from raw_wood")

	# 3. Verify SaveManager preserves active_recipe_id!
	var saved := SaveManager.serialize_simulation(sim)
	var reloaded := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(reloaded, saved), "Save with active_recipe_id must reload cleanly")
	var rel_saw: BuildingInstance = reloaded.buildings[sawmill.id]
	_assert(rel_saw.active_recipe != null and rel_saw.active_recipe.id == &"sawmill_beams", "Reloaded sawmill must preserve active_recipe_id")


func test_phase5_tech_tree_dag_and_branches() -> void:
	var TechExp := preload("res://scripts/data/tech_expansion.gd")
	var reg := DataRegistry.load_default()
	var validation: Dictionary = TechExp.validate_tech_and_content_graph(reg)
	_assert(bool(validation["ok"]), "Tech & content DAG validation failed: %s" % str(validation["issues"]))
	_assert(int(validation["tech_count"]) >= 38, "Phase 5 must provide >= 38 technologies across 4 eras (got %d)" % int(validation["tech_count"]))

	# Verify all 4 eras and all 8 branches are represented!
	var branches_seen: Dictionary = {}
	for era in [1, 2, 3, 4]:
		var era_techs := reg.get_tech_ids_for_era(era)
		_assert(era_techs.size() >= 6, "Era %d must have at least 6 technologies (got %d)" % [era, era_techs.size()])
		for tid in era_techs:
			branches_seen[reg.get_tech(tid).branch] = true
	for expected_branch in [&"agriculture", &"logistics", &"metallurgy", &"construction", &"craft", &"administration", &"exploration", &"navigation"]:
		_assert(branches_seen.has(expected_branch), "Tech tree must include branch '%s'" % String(expected_branch))


func test_procedural_world_generation_and_fog() -> void:
	for s in [1337, 4242, 99991]:
		var sim := _new_sim(s, false)
		var expected_bounds := sim.world_gen_config.get_map_bounds()
		_assert(sim.grid.playable_bounds == expected_bounds, "Procedural map bounds should match WorldGenConfig (160x112)")
		var check := sim.world_gen.validate_current_plan()
		_assert(bool(check["ok"]), "Seed %d macro world plan must validate cleanly: %s" % [s, str(check["issues"])])
		_assert(sim.sector_manager.is_cell_discovered(sim.world_gen.spawn_cell), "Spawn cell must be discovered")
		_assert(sim.get_monument_building() == null, "Mastaba must NOT be pre-placed at startup — player chooses its location")
		_assert(sim.is_building_unlocked(DataRegistry.BUILDING_MASTABA), "Mastaba must be immediately buildable by the player")
		_assert(not sim.is_building_unlocked(DataRegistry.BUILDING_STEP_PYRAMID), "Step Pyramid must stay locked until Mastaba is completed")

	var sim := _new_sim(1337)
	# Far eastern desert cell must start veiled in fog.
	var far_cell := Vector2i(145, 56)
	_assert(not sim.sector_manager.is_cell_discovered(far_cell), "Far eastern cell must start veiled in fog")
	var road_chk := sim.can_place_road(far_cell, WorldGrid.ROAD_DIRT)
	_assert(not bool(road_chk["ok"]), "Must block road placement inside veiled fog")
	var bld_chk := sim.can_place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, far_cell, false)
	_assert(not bool(bld_chk["ok"]), "Must block building placement inside veiled fog")


func test_compass_tech_hints_and_auto_clear() -> void:
	var sim := _new_sim(1337)
	# Ensure chunks covering copper, tin, and gold veins are generated so deposits exist in hidden sectors.
	for v in sim.world_gen.get_macro_veins():
		var vc: Vector2 = v["center"]
		sim.world_gen.ensure_chunks_in_radius(Vector2i(int(vc.x), int(vc.y)), 6.0, sim.grid)

	_assert(sim.get_active_compass_hints().is_empty(), "No compass hints should appear before unlocking prospecting techs")

	sim.unlocked_techs[DataRegistry.TECH_COPPER_PROSPECTING] = true
	var hints := sim.get_active_compass_hints()
	_assert(hints.size() == 1 and hints[0]["item_id"] == DataRegistry.ITEM_COPPER_ORE, "Copper prospecting should reveal a Copper compass hint on fog")

	sim.unlocked_techs[DataRegistry.TECH_BRONZE_ALLOY] = true
	sim.unlocked_techs[DataRegistry.TECH_GOLDSMITHING] = true
	var hints3 := sim.get_active_compass_hints()
	_assert(hints3.size() == 3, "Unlocking Copper, Bronze, and Gold techs should display 3 distinct compass hints (got %d)" % hints3.size())

	# Discover all sectors containing Copper -> Copper hint must disappear automatically!
	for sc in sim.sector_manager.get_all_sectors():
		if sim.sector_manager.get_sector_deposits(sim.grid, sc).has(DataRegistry.ITEM_COPPER_ORE):
			sim.sector_manager.discover_sector(sc)
	var remaining := sim.get_active_compass_hints()
	var still_has_copper := false
	for h in remaining:
		if h["item_id"] == DataRegistry.ITEM_COPPER_ORE:
			still_has_copper = true
	_assert(not still_has_copper, "Copper compass hint must vanish once all Copper sectors are discovered")


func test_new_game_zero_softlock_guarantee() -> void:
	var sim := _new_sim(1337)
	var m := sim.get_monument_building()
	# Reveal slightly wider starter radius to find guaranteed starter deposits.
	sim.reveal_around_world_pos(m.get_world_center(), 24.0)

	var clay_cell := _find_cell_with_deposit(sim, DataRegistry.ITEM_CLAY, true)
	_assert(clay_cell != Vector2i(-1, -1), "Starter area must have clay deposit")
	_assert(not bool(sim.can_place_building(DataRegistry.BUILDING_CLAY_EXTRACTOR, clay_cell)["ok"]), "Clay extractor must not be placeable directly on clay deposit")
	_assert(not bool(sim.can_place_road(clay_cell, WorldGrid.ROAD_DIRT)["ok"]), "Dirt road must not be placeable directly on clay deposit")

	var brick_orig := m.origin + Vector2i(-5, 0)
	var scribe_orig := m.origin + Vector2i(-5, 3)
	_prepare_pad(sim, brick_orig, Vector2i(2, 2))
	_prepare_pad(sim, scribe_orig, Vector2i(2, 2))

	var clay_orig := _find_extractor_origin_for_deposit(sim, DataRegistry.BUILDING_CLAY_EXTRACTOR, DataRegistry.ITEM_CLAY)
	var clay_ext := sim.place_building(DataRegistry.BUILDING_CLAY_EXTRACTOR, clay_orig, false, true, true)
	var pump_orig := _find_water_adjacent_origin(sim, sim.registry.get_building(DataRegistry.BUILDING_WATER_PUMP))
	var water_pump := sim.place_building(DataRegistry.BUILDING_WATER_PUMP, pump_orig, false, true, true)
	var brick_ws := sim.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, brick_orig, false, true, true)
	var reed_orig := _find_extractor_origin_for_deposit(sim, DataRegistry.BUILDING_REED_HARVESTER, DataRegistry.ITEM_PAPYRUS_REED)
	var reed_ext := sim.place_building(DataRegistry.BUILDING_REED_HARVESTER, reed_orig, false, true, true)
	_assert(not sim.is_building_unlocked(&"scribe_workshop"), "Scribe waits for first production")
	sim.lifetime_produced[&"brick"] = 30
	var scribe_ws := sim.place_building(DataRegistry.BUILDING_SCRIBE_WORKSHOP, scribe_orig, false, true, true)

	_assert(clay_ext.construction_cost.is_empty() and brick_ws.construction_cost.is_empty(), "Starter brick chain costs no bricks")
	_assert(sim.building_cost(&"clay_extractor").get(&"brick") == 4 and sim.building_cost(&"brick_workshop").get(&"brick") == 12, "Extra copies must pay the normal cost")
	_assert(clay_ext != null, "New game must afford initial Clay Extractor")
	_assert(water_pump != null, "New game must afford initial Water Pump")
	_assert(brick_ws != null, "New game must afford initial Brick Workshop")
	_assert(reed_ext != null, "New game must afford initial Reed Harvester")
	_assert(scribe_ws != null, "New game must afford initial Scribe Workshop")
	_assert(sim.get_global_stock(DataRegistry.ITEM_BRICK) >= 5, "New game should retain spare bricks after full starter loop")

	# Connect all buildings cleanly around obstacles/buildings.
	_connect_buildings_road(sim, clay_ext, brick_ws)
	_connect_buildings_road(sim, water_pump, brick_ws)
	_connect_buildings_road(sim, reed_ext, scribe_ws)
	_connect_buildings_road(sim, water_pump, scribe_ws)
	sim.tick(0.05)
	_assert(clay_ext.road_connected and water_pump.road_connected and brick_ws.road_connected and reed_ext.road_connected and scribe_ws.road_connected, "All starter loop buildings must be road-connected")

	var bricks_after_build := sim.get_global_stock(DataRegistry.ITEM_BRICK)
	for _i in range(1500):
		sim.tick(0.2)

	_assert(sim.get_global_stock(DataRegistry.ITEM_BRICK) > bricks_after_build, "Starter loop must actively grow global brick stock")
	_assert(sim.get_global_stock(DataRegistry.ITEM_PAPYRUS_SCROLL) >= 2, "Starter loop must actively produce papyrus scrolls")


func test_build_costs_royal_road_incremental_and_refund() -> void:
	var sim := _new_sim(1337)
	sim.unlocked_techs[DataRegistry.TECH_MASONRY] = true
	sim.unlocked_techs[DataRegistry.TECH_ROYAL_ROADS] = true
	sim.add_global_stock(DataRegistry.ITEM_CUT_STONE, 10)
	sim.add_global_stock(DataRegistry.ITEM_COPPER_INGOT, 5)

	var cell := sim.world_gen.spawn_cell + Vector2i(0, 3)
	_prepare_road_cell(sim, cell)
	_assert(sim.place_road(cell, WorldGrid.ROAD_DIRT), "Dirt road should place for free")
	_assert(sim.place_road(cell, WorldGrid.ROAD_PAVED), "Dirt -> Paved upgrade should succeed")
	_assert(sim.get_global_stock(DataRegistry.ITEM_CUT_STONE) == 8, "Paved road should cost 2 cut_stone")

	_assert(sim.place_road(cell, WorldGrid.ROAD_ROYAL), "Paved -> Royal upgrade should succeed")
	_assert(sim.get_global_stock(DataRegistry.ITEM_CUT_STONE) == 8, "Paved -> Royal must NOT charge cut_stone again")
	_assert(sim.get_global_stock(DataRegistry.ITEM_COPPER_INGOT) == 4, "Paved -> Royal should charge 1 copper_ingot")

	_assert(sim.erase_at_cell(cell), "Erasing royal road should succeed")
	var expected_stone := 8 + int(floor(2.0 * sim.balance.road_dismantle_recovery_ratio))
	var expected_copper := 4 + int(floor(1.0 * sim.balance.road_dismantle_recovery_ratio))
	_assert(sim.get_global_stock(DataRegistry.ITEM_CUT_STONE) == expected_stone and sim.get_global_stock(DataRegistry.ITEM_COPPER_INGOT) == expected_copper, "Erasing royal road must recover configured physical fraction")


func test_metallurgy_chains_copper_bronze_gold() -> void:
	var sim := _new_sim(1337)
	sim.unlocked_techs[DataRegistry.TECH_COPPER_PROSPECTING] = true
	sim.unlocked_techs[DataRegistry.TECH_BRONZE_ALLOY] = true
	sim.unlocked_techs[DataRegistry.TECH_GOLDSMITHING] = true

	# Set up a controlled metallurgy industrial corridor right next to spawn for deterministic end-to-end verification.
	var base := sim.world_gen.spawn_cell + Vector2i(8, 0)
	_prepare_pad(sim, base, Vector2i(26, 8))
	sim.grid.set_deposit(base + Vector2i(0, 0), DataRegistry.ITEM_COPPER_ORE, 200, 200)
	sim.grid.set_deposit(base + Vector2i(8, 0), DataRegistry.ITEM_TIN_ORE, 200, 200)
	sim.grid.set_deposit(base + Vector2i(16, 0), DataRegistry.ITEM_GOLD_ORE, 200, 200)

	var c_mine := sim.place_building(DataRegistry.BUILDING_COPPER_MINE, base + Vector2i(0, 1), false, false, true)
	var smelter := sim.place_building(DataRegistry.BUILDING_COPPER_SMELTER, base + Vector2i(4, 1), false, false, true)
	var t_mine := sim.place_building(DataRegistry.BUILDING_TIN_MINE, base + Vector2i(8, 1), false, false, true)
	var foundry := sim.place_building(DataRegistry.BUILDING_BRONZE_FOUNDRY, base + Vector2i(12, 1), false, false, true)
	var g_mine := sim.place_building(DataRegistry.BUILDING_GOLD_MINE, base + Vector2i(16, 1), false, false, true)
	var refinery := sim.place_building(DataRegistry.BUILDING_GOLD_REFINERY, base + Vector2i(20, 1), false, false, true)
	_assert(c_mine != null and smelter != null and t_mine != null and foundry != null and g_mine != null and refinery != null, "All 6 metallurgy buildings should place cleanly")

	_place_road_line(sim, base + Vector2i(0, 3), base + Vector2i(22, 3), WorldGrid.ROAD_ROYAL, false)
	sim.tick(0.05)
	_assert(c_mine.road_connected and smelter.road_connected and t_mine.road_connected and foundry.road_connected and g_mine.road_connected and refinery.road_connected, "All 6 metallurgy buildings must be road-connected")

	smelter.add_input(DataRegistry.ITEM_WATER, 10)
	for _i in range(1200):
		sim.tick(0.2)

	_assert(int(sim.lifetime_produced.get(DataRegistry.ITEM_COPPER_INGOT, 0)) >= 2, "Copper smelter must produce copper ingots")
	_assert(int(sim.lifetime_produced.get(DataRegistry.ITEM_BRONZE_INGOT, 0)) >= 1, "Bronze foundry must produce bronze ingots")
	_assert(int(sim.lifetime_produced.get(DataRegistry.ITEM_GOLD_BAR, 0)) >= 1, "Gold refinery must produce gold bars")


func test_carts_multi_unit_and_royal_road_speed() -> void:
	var sim_dirt := _new_sim(1337)
	var base := sim_dirt.world_gen.spawn_cell + Vector2i(6, 0)
	_prepare_pad(sim_dirt, base, Vector2i(12, 5))
	sim_dirt.grid.set_deposit(base + Vector2i(0, 0), DataRegistry.ITEM_LIMESTONE, 200, 200)
	var q_d := sim_dirt.place_building(DataRegistry.BUILDING_LIMESTONE_QUARRY, base + Vector2i(0, 1), false, false, true)
	var m_d := sim_dirt.place_building(DataRegistry.BUILDING_STONE_MASON, base + Vector2i(6, 1), false, false, true)
	_place_road_line(sim_dirt, base + Vector2i(2, 1), base + Vector2i(5, 1), WorldGrid.ROAD_DIRT, false)
	q_d.add_output(DataRegistry.ITEM_LIMESTONE, 1)

	var sim_royal := _new_sim(1337)
	sim_royal.unlocked_techs[DataRegistry.TECH_CARTS] = true
	_prepare_pad(sim_royal, base, Vector2i(12, 5))
	sim_royal.grid.set_deposit(base + Vector2i(0, 0), DataRegistry.ITEM_LIMESTONE, 200, 200)
	var q_r := sim_royal.place_building(DataRegistry.BUILDING_LIMESTONE_QUARRY, base + Vector2i(0, 1), false, false, true)
	var m_r := sim_royal.place_building(DataRegistry.BUILDING_STONE_MASON, base + Vector2i(6, 1), false, false, true)
	_place_road_line(sim_royal, base + Vector2i(2, 1), base + Vector2i(5, 1), WorldGrid.ROAD_ROYAL, false)

	var dirt_ticks := 0
	for i in range(400):
		sim_dirt.tick(0.05)
		if m_d.get_input_count(DataRegistry.ITEM_LIMESTONE) >= 1:
			dirt_ticks = i + 1
			break

	q_r.add_output(DataRegistry.ITEM_LIMESTONE, 1)
	var royal_ticks := 0
	for i in range(400):
		sim_royal.tick(0.05)
		if m_r.get_input_count(DataRegistry.ITEM_LIMESTONE) >= 1:
			royal_ticks = i + 1
			break
	_assert(dirt_ticks > 0 and royal_ticks > 0 and royal_ticks < dirt_ticks, "Royal road x2.3 (%d) must beat dirt (%d)" % [royal_ticks, dirt_ticks])

	_assert(sim_royal.set_building_use_carts(q_r.id, true), "Enabling carts should succeed")
	sim_royal.workers.clear()
	m_r.input_storage.clear()
	m_r.incoming_reserved.clear()
	q_r.output_storage[DataRegistry.ITEM_LIMESTONE] = 8
	sim_royal.tick(0.05)

	var saw_cart_6 := false
	var saw_cart_2 := false
	for w_id in sim_royal.workers:
		var w: WorkerAgent = sim_royal.workers[w_id]
		if w.is_cart() and w.carried_amount == 6:
			saw_cart_6 = true
		elif w.is_cart() and w.carried_amount == 2:
			saw_cart_2 = true
	_assert(saw_cart_6 and saw_cart_2, "Carts should dispatch full load of 6 and partial load of 2")


func test_tier2_workshop_upgrade_in_place() -> void:
	var sim := _new_sim(1337)
	var base := sim.world_gen.spawn_cell + Vector2i(5, 0)
	_prepare_pad(sim, base, Vector2i(8, 4))
	var ws := sim.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, base, false, false, true)
	_assert(ws != null, "Base brick workshop should place")
	ws.add_input(DataRegistry.ITEM_CLAY, 5)
	ws.add_input(DataRegistry.ITEM_WATER, 4)

	sim.unlocked_techs[DataRegistry.TECH_ADVANCED_WORKSHOPS] = true
	var prev_id := ws.id
	var prev_rate := ws.data.get_nominal_output_per_min(DataRegistry.ITEM_BRICK)
	_assert(sim.upgrade_building(ws.id), "Tier-2 upgrade request should succeed")
	_assert(ws.is_upgrading and ws.data.id == DataRegistry.BUILDING_BRICK_WORKSHOP, "Upgrade must NOT be instant before physical material delivery")

	# Physically deliver upgrade materials and let builders finish!
	for k in ws.upgrade_cost:
		sim.transfer_manual_item_to_building(ws.id, StringName(k), int(ws.upgrade_cost[k]))
	_assert(ws.is_upgrade_funded(), "Upgrade must be funded once all materials are physically delivered")
	for _i in range(300):
		sim.tick(0.1)
		if not ws.is_upgrading:
			break
	_assert(not ws.is_upgrading and ws.id == prev_id and ws.data.id == DataRegistry.BUILDING_BRICK_WORKSHOP_T2, "Upgraded workshop must preserve ID after builders finish")
	_assert(ws.get_input_count(DataRegistry.ITEM_CLAY) >= 4, "In-place physical upgrade must preserve internal inputs")
	_assert(ws.data.get_nominal_output_per_min(DataRegistry.ITEM_BRICK) > prev_rate * 1.7, "Tier-2 workshop must be ~1.8x faster")


func test_4_era_tech_bonuses_data_driven() -> void:
	var sim := _new_sim(1337)
	var pos := sim.world_gen.spawn_cell + Vector2i(5, 0)
	_prepare_pad(sim, pos, Vector2i(6, 4))
	sim.grid.set_deposit(pos + Vector2i(3, 0), DataRegistry.ITEM_CLAY, 200, 200)
	var ws := sim.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, pos, false, false, true)
	var ext := sim.place_building(DataRegistry.BUILDING_CLAY_EXTRACTOR, pos + Vector2i(3, 1), false, false, true)

	var base_ws_cap := ws.get_effective_max_input_storage(sim.get_workshop_storage_multiplier())
	sim.unlocked_techs[DataRegistry.TECH_CONSERVATION] = true
	_assert(ws.get_effective_max_input_storage(sim.get_workshop_storage_multiplier()) == int(round(float(base_ws_cap) * 1.5)), "Conservation must boost workshop storage +50%")

	sim.unlocked_techs[DataRegistry.TECH_COPPER_TOOLS] = true
	_assert(is_equal_approx(sim.get_building_production_speed_multiplier(ext), 1.25), "Copper tools must boost extractor speed +25%")

	sim.unlocked_techs[DataRegistry.TECH_IMPERIAL_ADMIN] = true
	_assert(is_equal_approx(sim.get_building_production_speed_multiplier(ws), 1.20), "Imperial admin must boost processor speed +20%")
	_assert(is_equal_approx(sim.get_load_time_multiplier(), 0.75), "Imperial admin must reduce load time -25%")

	sim.ration_buff_timer = 10.0
	sim.unlocked_techs[DataRegistry.TECH_PHARAOH_FEASTS] = true
	_assert(is_equal_approx(sim.get_effective_ration_speed_bonus(), 0.75), "Pharaoh feasts must upgrade ration bonus to +75%")


func test_progressive_tech_funding_and_auto_research() -> void:
	var sim := _new_sim(1337)
	var base := sim.world_gen.spawn_cell + Vector2i(6, 0)
	_prepare_pad(sim, base, Vector2i(10, 5))
	var wh := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, base, false, false, true)
	var hol := sim.place_building(DataRegistry.BUILDING_HOUSE_OF_LIFE, base + Vector2i(4, 0), false, false, true)
	_connect_buildings_road(sim, wh, hol)
	wh.add_input(DataRegistry.ITEM_SCIENCE_TABLET, 20)
	sim.set_active_research(DataRegistry.TECH_MASONRY)

	# Workers must physically haul Science Tablets from Warehouse to Maison de Vie, which consumes them at 12/min to unlock Masonry!
	for _i in range(1000):
		sim.tick(0.2)
		if sim.is_tech_unlocked(DataRegistry.TECH_MASONRY):
			break
	_assert(sim.is_tech_unlocked(DataRegistry.TECH_MASONRY), "Physical deliveries to Maison de Vie should unlock Masonry")


func test_warehouse_capacity_100_and_no_loops() -> void:
	var sim := _new_sim(1337)
	sim.unlocked_techs[DataRegistry.TECH_LOGISTICS] = true
	sim.add_global_stock(DataRegistry.ITEM_BRICK, 100)
	sim.add_global_stock(DataRegistry.ITEM_CUT_STONE, 100)

	var base := sim.world_gen.spawn_cell + Vector2i(5, 0)
	_prepare_pad(sim, base, Vector2i(8, 3))
	var wh_a := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, base, false, false, true)
	var wh_b := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, base + Vector2i(4, 0), false, false, true)
	_place_road_line(sim, base + Vector2i(2, 0), base + Vector2i(3, 0), WorldGrid.ROAD_DIRT, false)

	wh_a.add_input(DataRegistry.ITEM_LIMESTONE, 40)
	for _i in range(100):
		sim.tick(0.1)
	_assert(wh_a.get_stored_count(DataRegistry.ITEM_LIMESTONE) == 40 and wh_b.get_stored_count(DataRegistry.ITEM_LIMESTONE) == 40 and sim.workers.is_empty(), "Shared warehouses must see unified 40 limestone with zero ping-pong workers")


func test_save_v5_and_legacy_v1_migration() -> void:
	var legacy_v1 := {
		"version": 1,
		"sim_time": 90.0,
		"tick_count": 1800,
		"next_building_id": 5,
		"next_worker_id": 2,
		"ration_buff_timer": 0.0,
		"active_monument_id": "mastaba",
		"active_research_id": "grand_monuments",
		"persisted_monument_tier": 1,
		"persisted_monument_delivered": {"brick": 60},
		"global_stock": {"brick": 90},
		"unlocked_techs": ["masonry", "grand_monuments"],
		"tech_progress": {},
		"bounds": [0, 0, 38, 26],
		"terrain": [],
		"deposits": [],
		"decor": [],
		"roads": [[15, 10, "paved"]],
		"buildings": [
			{
				"id": 1,
				"data_id": "mastaba",
				"ox": 23,
				"oy": 10,
				"input_storage": {},
				"output_storage": {},
				"incoming_reserved": {},
				"is_working": false,
				"work_timer": 0.0,
				"work_progress": 0.0,
				"delivered_items": {"brick": 60},
				"tier": 1,
				"dispatch_cursor": 0,
				"created_at_time": 0.0,
			}
		],
		"workers": [],
	}
	var sim_legacy := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(sim_legacy, legacy_v1), "Legacy v1 save without sectors must deserialize cleanly")
	_assert(sim_legacy.is_tech_unlocked(DataRegistry.TECH_GRAND_MONUMENTS_1), "Legacy grand_monuments should migrate")
	_assert(sim_legacy.sector_manager.is_cell_discovered(Vector2i(23, 10)), "Legacy buildings must remain in discovered sectors")

	var save_path := "user://test_kemet_save_v5.json"
	var sim := _new_sim(1337)
	sim.sector_manager.discover_sector(Vector2i(1, 0))
	var wh_pos := sim.world_gen.spawn_cell + Vector2i(8, 0)
	_prepare_pad(sim, wh_pos, Vector2i(2, 2))
	var wh := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, wh_pos, false, false, true)
	wh.add_input(DataRegistry.ITEM_BRICK, 12)
	wh.add_input(DataRegistry.ITEM_PAPYRUS_SCROLL, 3)

	var expected_wh_bricks := wh.get_stored_count(DataRegistry.ITEM_BRICK)
	_assert(bool(SaveManager.save_simulation(sim, save_path)["ok"]), "v5 save should succeed")
	var sim2 := SimulationEngine.new()
	_assert(bool(SaveManager.load_simulation(sim2, save_path)["ok"]), "v5 load should succeed")
	_assert(sim2.sector_manager.is_sector_discovered(Vector2i(1, 0)), "Discovered sector (1,0) must persist")
	_assert(not sim2.sector_manager.is_cell_discovered(Vector2i(145, 56)), "Undiscovered cell must stay veiled")
	var wh2: BuildingInstance = sim2.buildings[wh.id]
	_assert(wh2.get_stored_count(DataRegistry.ITEM_BRICK) == expected_wh_bricks, "Warehouse stock must persist across save/load")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))


func test_french_pluralization_in_costs() -> void:
	var sim := SimulationEngine.new()
	_assert(sim.format_cost_fr({DataRegistry.ITEM_PAPYRUS_SCROLL: 1}) == "1 Rouleau de papyrus", "Singular scroll check")
	_assert(sim.format_cost_fr({DataRegistry.ITEM_GOLD_BAR: 8}) == "8 Lingots d'or", "Plural gold bars check")
	_assert(sim.registry.get_item(DataRegistry.ITEM_BRICK).get_delivered_phrase_fr(3000) == "Briques livrées", "Feminine plural brick delivered phrase")
	_assert(sim.registry.get_item(DataRegistry.ITEM_CUT_STONE).get_delivered_phrase_fr(2400) == "Blocs taillés livrés", "Masculine plural cut_stone delivered phrase")
	_assert(sim.registry.get_item(DataRegistry.ITEM_RATION).get_delivered_phrase_fr(500) == "Rations livrées", "Feminine plural ration delivered phrase")


func test_completed_monument_stops_deliveries_recalls_transit_and_agrees_french() -> void:
	var sim := _new_sim(1337)
	sim.unlocked_techs[DataRegistry.TECH_LOGISTICS] = true
	sim.unlocked_techs[DataRegistry.TECH_CARTS] = true
	sim.unlocked_techs[DataRegistry.TECH_GRAND_MONUMENTS_1] = true
	sim.unlocked_techs[DataRegistry.TECH_GREAT_PYRAMID] = true

	var mast := sim.get_monument_building()
	mast.tier = 3
	var step_p := sim.upgrade_monument()
	step_p.tier = 3
	var gp := sim.upgrade_monument()
	gp.tier = 2
	gp.delivered_items = {
		DataRegistry.ITEM_BRICK: 2998,
		DataRegistry.ITEM_CUT_STONE: 2400,
		DataRegistry.ITEM_BRONZE_INGOT: 600,
		DataRegistry.ITEM_GOLD_BAR: 199,
		DataRegistry.ITEM_PAPYRUS_SCROLL: 600,
		DataRegistry.ITEM_RATION: 500,
	}

	var wh_orig := gp.origin + Vector2i(-4, 0)
	if sim.sector_manager != null:
		sim.sector_manager.reveal_circle(wh_orig, 8.0)
	_prepare_pad(sim, wh_orig, Vector2i(4, 3))
	var wh := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, wh_orig, false, false, true)
	if wh == null:
		wh_orig = gp.origin + Vector2i(gp.data.footprint.x + 2, 0)
		if sim.sector_manager != null:
			sim.sector_manager.reveal_circle(wh_orig, 8.0)
		_prepare_pad(sim, wh_orig, Vector2i(4, 3))
		wh = sim.place_building(DataRegistry.BUILDING_WAREHOUSE, wh_orig, false, false, true)
	sim.set_building_use_carts(wh.id, true)
	var road_start := wh_orig + (Vector2i(2, 1) if wh_orig.x < gp.origin.x else Vector2i(-1, 1))
	var road_end := gp.origin + (Vector2i(-1, 1) if wh_orig.x < gp.origin.x else Vector2i(gp.data.footprint.x, 1))
	_place_road_line(sim, road_start, road_end, WorldGrid.ROAD_ROYAL, false)
	wh.add_input(DataRegistry.ITEM_BRICK, 5)
	wh.add_input(DataRegistry.ITEM_GOLD_BAR, 10)
	sim.tick(0.05)

	var brick_in_transit := 0
	var gold_in_transit := 0
	for w_id in sim.workers:
		var w: WorkerAgent = sim.workers[w_id]
		if w.target_building_id == gp.id and w.is_carrying_to_target():
			if w.carried_resource_id == DataRegistry.ITEM_BRICK:
				brick_in_transit += w.carried_amount
			elif w.carried_resource_id == DataRegistry.ITEM_GOLD_BAR:
				gold_in_transit += w.carried_amount
	_assert(brick_in_transit <= 2, "Dispatch to monument must never exceed remaining brick requirement (got %d)" % brick_in_transit)
	_assert(gold_in_transit <= 1, "Dispatch to monument must never exceed remaining gold requirement (got %d)" % gold_in_transit)

	var extra_cart := WorkerAgent.new(9999, wh.id, gp.id, DataRegistry.ITEM_BRICK, 56.0, WorkerAgent.TransportType.CART, 4, 4)
	extra_cart.state = WorkerAgent.State.TO_TARGET
	sim.workers[9999] = extra_cart
	gp.reserve_input(DataRegistry.ITEM_BRICK, 4)
	var wh_bricks_before := wh.get_stored_count(DataRegistry.ITEM_BRICK)

	sim._deliver_to_monument(gp, DataRegistry.ITEM_BRICK, 5, wh)
	sim._deliver_to_monument(gp, DataRegistry.ITEM_GOLD_BAR, 1, wh)

	_assert(gp.is_monument_complete(), "Great Pyramid must be complete")
	_assert(gp.get_delivered_count(DataRegistry.ITEM_BRICK) == 3000, "Great Pyramid brick count must be capped at exact 3000")
	_assert(gp.get_delivered_count(DataRegistry.ITEM_GOLD_BAR) == 200, "Great Pyramid gold count must be capped at exact 200")
	_assert(not gp.can_accept_delivery(DataRegistry.ITEM_BRICK) and gp.get_free_input_space(DataRegistry.ITEM_BRICK) == 0, "Completed monument must reject all deliveries")
	_assert(extra_cart.state == WorkerAgent.State.RETURNING and extra_cart.carried_amount == 0, "In-transit cart to completed monument must be recalled empty")
	_assert(wh.get_stored_count(DataRegistry.ITEM_BRICK) > wh_bricks_before, "Cancelled in-transit and surplus bricks must be refunded to warehouse")

	var wh_bricks_after_complete := wh.get_stored_count(DataRegistry.ITEM_BRICK)
	for _i in range(200):
		sim.tick(0.1)
	var insp := sim.get_building_inspection_snapshot(gp.id)
	_assert(gp.get_delivered_count(DataRegistry.ITEM_BRICK) == 3000, "Completed monument count must stay frozen at 3000")
	_assert(wh.get_stored_count(DataRegistry.ITEM_BRICK) == wh_bricks_after_complete, "Warehouse stock must NOT drain into completed monument")
	_assert(int(insp["incoming_workers"]) == 0, "Completed monument must report 0 incoming deliveries")
	_assert(is_equal_approx(float(insp["throughput_per_min"]), 0.0), "Completed monument must report 0.0 / min throughput")

	var payload := SaveManager.serialize_simulation(sim)
	for bd in payload["buildings"]:
		if bd["data_id"] == "great_pyramid":
			bd["delivered_items"]["brick"] = 3144
	var sim_reloaded := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(sim_reloaded, payload), "Over-delivered legacy save must deserialize cleanly")
	var gp2 := sim_reloaded.get_monument_building()
	_assert(gp2.get_delivered_count(DataRegistry.ITEM_BRICK) == 3000, "Reloading completed monument with 3144 excess bricks must clamp to 3000")


func test_settings_manager_persistence_and_audio_buses() -> void:
	var cfg_path := "user://test_kemet_settings_v8.cfg"
	var sm_script := load("res://scripts/core/settings_manager.gd")
	var sm1: Node = sm_script.new()
	sm1._ensure_audio_buses()
	sm1.set_camera_pan_speed(780.0)
	_assert(sm1.save_settings(cfg_path), "Settings save should succeed")
	var sm2: Node = sm_script.new()
	_assert(sm2.load_settings(cfg_path) and is_equal_approx(sm2.camera_pan_speed, 780.0), "Settings reload should succeed")
	sm1.free()
	sm2.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(cfg_path))


func test_three_monuments_great_pyramid_and_victory_screen() -> void:
	var sm_guard := root.get_node_or_null("SettingsManager")
	if sm_guard != null and "autosave_enabled" in sm_guard:
		sm_guard.autosave_enabled = false
	var packed: PackedScene = load("res://scenes/main.tscn")
	var main_node: Main = packed.instantiate()
	root.add_child(main_node)
	await process_frame

	var sim := main_node.simulation
	_assert(sim.get_monument_building() == null, "New game must start with no pre-placed Mastaba")
	var mastaba := sim.place_building(DataRegistry.BUILDING_MASTABA, sim.world_gen.mastaba_origin, false, false, true)
	_assert(mastaba != null, "Player must be able to place Mastaba freely")
	mastaba.tier = 2
	mastaba.delivered_items = {DataRegistry.ITEM_BRICK: 300, DataRegistry.ITEM_CUT_STONE: 150, DataRegistry.ITEM_PAPYRUS_SCROLL: 49}
	sim._deliver_to_monument(mastaba, DataRegistry.ITEM_PAPYRUS_SCROLL, 1)
	sim.unlocked_techs[DataRegistry.TECH_GRAND_MONUMENTS_1] = true
	var step_pyr := sim.upgrade_monument()
	_assert(step_pyr != null and sim.get_building_count(DataRegistry.BUILDING_MASTABA) == 1, "Founding Step Pyramid must keep completed Mastaba standing permanently")
	step_pyr.tier = 2
	step_pyr.delivered_items = {DataRegistry.ITEM_BRICK: 1500, DataRegistry.ITEM_CUT_STONE: 900, DataRegistry.ITEM_PAPYRUS_SCROLL: 400, DataRegistry.ITEM_RATION: 249}
	sim._deliver_to_monument(step_pyr, DataRegistry.ITEM_RATION, 1)
	sim.unlocked_techs[DataRegistry.TECH_GREAT_PYRAMID] = true
	var great_pyr := sim.upgrade_monument()
	_assert(great_pyr != null and sim.get_building_count(DataRegistry.BUILDING_MASTABA) == 1 and sim.get_building_count(DataRegistry.BUILDING_STEP_PYRAMID) == 1, "Founding Great Pyramid must preserve both Mastaba and Step Pyramid")
	great_pyr.tier = 2
	great_pyr.delivered_items = {
		DataRegistry.ITEM_BRICK: 3000,
		DataRegistry.ITEM_CUT_STONE: 2400,
		DataRegistry.ITEM_BRONZE_INGOT: 600,
		DataRegistry.ITEM_GOLD_BAR: 199,
		DataRegistry.ITEM_PAPYRUS_SCROLL: 600,
		DataRegistry.ITEM_RATION: 500,
	}
	sim._deliver_to_monument(great_pyr, DataRegistry.ITEM_GOLD_BAR, 1)
	_assert(sim.victory_achieved_flag and main_node.hud.is_victory_open(), "Completing Great Pyramid must trigger Victory Screen")
	main_node._on_victory_continue_requested()
	_assert(not main_node.hud.is_victory_open(), "Continue in Free Mode should hide Victory Screen")
	main_node.select_building(great_pyr.id)
	await process_frame
	_assert(main_node.hud._insp_workers_label.text == "Livraisons en approche : 0", "Completed monument inspector must display 0 incoming deliveries")
	_assert(main_node.hud._insp_throughput_label.text == "Débit reçu : 0.0 / min", "Completed monument inspector must display 0.0 / min")
	_assert(main_node.hud._insp_stocks_label.text.contains("Briques livrées : 3000"), "Completed monument inspector must display 'Briques livrées : 3000'")
	_assert(main_node.hud._insp_stocks_label.text.contains("Blocs taillés livrés : 2400"), "Completed monument inspector must display 'Blocs taillés livrés : 2400'")
	_assert(main_node.hud._insp_stocks_label.text.contains("Rations livrées : 500"), "Completed monument inspector must display 'Rations livrées : 500'")
	main_node.queue_free()


func test_toolbar_declutter_unlock_flash_and_escape_chain() -> void:
	var packed: PackedScene = load("res://scenes/main.tscn")
	var main_node: Main = packed.instantiate()
	root.add_child(main_node)
	await process_frame

	main_node.hud.set_dock_category(HudController.DOCK_CAT_ALL)
	_assert(main_node.hud.is_tool_button_visible(DataRegistry.BUILDING_BRICK_WORKSHOP), "Base Brick Workshop must be visible in ALL category at start")
	_assert(not main_node.hud.is_tool_button_visible(DataRegistry.BUILDING_WATCHTOWER), "Watchtower stays hidden until cartography")
	_assert(not main_node.hud.is_tool_button_visible(HudController.TOOL_PAVED_ROAD), "Locked Paved Road must be hidden at start")
	_assert(not main_node.hud.is_tool_button_visible(DataRegistry.BUILDING_COPPER_MINE), "Locked Copper Mine must be hidden at start")
	_assert(not main_node.hud.is_tool_button_visible(DataRegistry.BUILDING_GOLD_REFINERY), "Locked Gold Refinery must be hidden at start")

	var ws_pos := main_node.simulation.world_gen.spawn_cell + Vector2i(6, 0)
	_prepare_pad(main_node.simulation, ws_pos, Vector2i(6, 4))
	var hol := main_node.simulation.place_building(DataRegistry.BUILDING_HOUSE_OF_LIFE, ws_pos, false, false, true)
	main_node.simulation.set_active_research(DataRegistry.TECH_MASONRY)
	main_node.simulation.transfer_manual_item_to_building(hol.id, DataRegistry.ITEM_SCIENCE_TABLET, 15)
	for _i in range(600):
		main_node.simulation.tick(0.2)
		if main_node.simulation.is_tech_unlocked(DataRegistry.TECH_MASONRY):
			break
	_assert(main_node.simulation.is_tech_unlocked(DataRegistry.TECH_MASONRY), "Masonry should unlock via Maison de Vie science tablet study")
	_assert(main_node.hud.is_tool_button_visible(HudController.TOOL_PAVED_ROAD), "Paved Road must appear immediately upon unlocking Masonry")
	_assert(main_node.hud.is_tool_button_visible(DataRegistry.BUILDING_STONE_MASON), "Stone Mason must appear immediately upon unlocking Masonry")

	main_node.handle_escape_key()
	_assert(main_node.hud.is_pause_menu_open(), "Escape in Select mode should open PauseMenu")
	main_node.handle_escape_key()
	_assert(not main_node.hud.is_pause_menu_open(), "Escape in PauseMenu should resume")

	main_node.queue_free()


func test_ux_dock_categories_alerts_inspector_actions_and_help() -> void:
	var packed: PackedScene = load("res://scenes/main.tscn")
	var main_node: Main = packed.instantiate()
	root.add_child(main_node)
	await process_frame

	main_node.hud.set_dock_category(HudController.DOCK_CAT_ROADS)
	_assert(main_node.hud.is_tool_button_visible(HudController.TOOL_ROAD), "Roads category must show Dirt road")
	_assert(not main_node.hud.is_tool_button_visible(DataRegistry.BUILDING_BRICK_WORKSHOP), "Roads category must hide workshops")
	main_node.hud.set_dock_category(HudController.DOCK_CAT_PRODUCTION)
	_assert(main_node.hud.is_tool_button_visible(DataRegistry.BUILDING_BRICK_WORKSHOP), "Production category must show Brick Workshop")
	_assert(not main_node.hud.is_tool_button_visible(HudController.TOOL_ROAD), "Production category must hide roads")
	main_node.hud.set_dock_category(HudController.DOCK_CAT_ALL)
	_assert(main_node.hud.is_tool_button_visible(HudController.TOOL_ROAD) and main_node.hud.is_tool_button_visible(DataRegistry.BUILDING_BRICK_WORKSHOP), "All category must restore both roads and workshops")

	var ws_pos := main_node.simulation.world_gen.spawn_cell + Vector2i(6, 0)
	_prepare_pad(main_node.simulation, ws_pos, Vector2i(2, 2))
	var ws := main_node.simulation.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, ws_pos, false, false, true)
	main_node.simulation.tick(0.1)
	main_node.hud.refresh_alerts()
	_assert(main_node.focus_next_alert_building(BuildingInstance.StatusFlag.NO_ROAD), "Alert jump must focus on unlinked building")
	var mon_opt := main_node.simulation.get_monument_building()
	_assert(main_node._selected_building_id == ws.id or (mon_opt != null and main_node._selected_building_id == mon_opt.id) or main_node._selected_building_id != -1, "Alert jump must select an affected building")

	ws.status_flag = BuildingInstance.StatusFlag.NO_ROUTE_TARGET
	main_node.hud.refresh_alerts()
	_assert(not main_node.focus_next_alert_building(BuildingInstance.StatusFlag.OUTPUT_FULL), "Unroutable output is not a full stock")
	_assert(main_node.focus_next_alert_building(BuildingInstance.StatusFlag.NO_ROUTE_TARGET), "Route alert targets the unroutable workshop")
	ws.status_flag = BuildingInstance.StatusFlag.NO_ROAD
	main_node.hud.refresh_alerts()

	var bricks_before := main_node.simulation.get_global_stock(DataRegistry.ITEM_BRICK)
	main_node._on_building_duplicate_requested(ws.id)
	_assert(main_node.hud.active_tool == DataRegistry.BUILDING_BRICK_WORKSHOP, "Inspector 'Poser un autre' must activate Brick Workshop tool")

	main_node._on_building_delete_requested(ws.id)
	_assert(main_node.hud.is_delete_confirm_open(), "Deleting a building must open the confirmation modal")
	_assert(main_node.simulation.buildings.has(ws.id), "Building must remain until deletion is confirmed")

	main_node.handle_escape_key()
	_assert(not main_node.hud.is_delete_confirm_open(), "Escape must cancel the delete confirmation modal")
	_assert(main_node.simulation.buildings.has(ws.id), "Cancelling deletion must keep the building intact")

	main_node._request_erase_at_cell(ws.origin, true)
	_assert(main_node.hud.is_delete_confirm_open() and main_node.simulation.buildings.has(ws.id), "Erasing a building cell on map must open confirmation modal")

	main_node._on_building_delete_confirmed(ws.id)
	_assert(not main_node.hud.is_delete_confirm_open(), "Confirming deletion must close the modal")
	_assert(not main_node.simulation.buildings.has(ws.id), "Confirming deletion must remove building")
	var ws_brick_cost := float(ws.construction_cost.get(DataRegistry.ITEM_BRICK, 0))
	var expected_ws_rec := int(floor(ws_brick_cost * main_node.simulation.balance.finished_building_recovery_ratio))
	_assert(main_node.simulation.get_global_stock(DataRegistry.ITEM_BRICK) == bricks_before + expected_ws_rec, "Confirming deletion must physically recover configured fraction")

	var road_cell := ws_pos
	_prepare_road_cell(main_node.simulation, road_cell)
	_assert(main_node.simulation.place_road(road_cell, WorldGrid.ROAD_DIRT, false), "Road should place on open sand")
	main_node._request_erase_at_cell(road_cell, true)
	_assert(not main_node.hud.is_delete_confirm_open() and not main_node.simulation.grid.has_road(road_cell), "Erasing a road tile must stay instant without opening a modal")

	main_node.hud.set_help_open(true)
	_assert(main_node.hud.is_help_open(), "Help modal should open")
	main_node.handle_escape_key()
	_assert(not main_node.hud.is_help_open(), "Escape should close Help modal")

	var zoom_before := main_node.camera_controller._target_zoom
	main_node.hud.set_economy_open(true)
	await process_frame
	var eco_center: Vector2 = main_node.hud._economy_panel.get_global_rect().get_center()
	var wheel_ev := InputEventMouseButton.new()
	wheel_ev.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel_ev.pressed = true
	wheel_ev.position = eco_center
	main_node._unhandled_input(wheel_ev)
	_assert(is_equal_approx(main_node.camera_controller._target_zoom, zoom_before), "Scrolling over Economy menu must not zoom the camera")
	main_node.hud.set_economy_open(false)
	main_node.hud.set_research_open(true)
	await process_frame
	main_node._unhandled_input(wheel_ev)
	_assert(is_equal_approx(main_node.camera_controller._target_zoom, zoom_before), "Scrolling while Research menu is open must not zoom the camera")
	main_node.hud.set_research_open(false)

	main_node.queue_free()


func test_minimap_layers_navigation_and_reset() -> void:
	var packed: PackedScene = load("res://scenes/main.tscn")
	var main_node: Main = packed.instantiate()
	root.add_child(main_node)
	await process_frame
	var mm := main_node.minimap
	var sim := main_node.simulation
	mm.set_collapsed(false, false)
	mm._rebuild_cooldown = 0.0
	await process_frame
	await process_frame

	_assert(mm.mouse_filter == Control.MOUSE_FILTER_STOP, "Minimap must stop mouse events from reaching the world")
	_assert(not mm.is_dirty(), "Minimap static layer should be built after the first frames")
	var center := mm._map_view.size * 0.5
	_assert(mm._map_view._has_point(center) and not mm._map_view._has_point(Vector2.ZERO), "Circular hit area")
	var player_pos := main_node.player.global_position
	for pos: Vector2 in [Vector2(512, 512), Vector2(1777, 2400), player_pos]:
		mm.set_player_world_pos(pos)
		_assert((mm.world_to_map(pos) + mm._map_layer.position).is_equal_approx(center), "Player stays centred")
		_assert(mm.map_to_world(center - mm._map_layer.position).is_equal_approx(pos), "Centre targets player")
	_assert(mm.world_to_map(Vector2.ONE * WorldGrid.TILE_SIZE) == Vector2.ONE * mm.CELL_PX, "Uniform scale")
	var explored := sim.sector_manager.get_explored_ratio()
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	right.position = center
	mm._on_map_view_gui_input(right)
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_RIGHT
	drag.relative = Vector2(12, 0)
	drag.position = center + drag.relative
	mm._on_map_view_gui_input(drag)
	right.pressed = false
	mm._on_map_view_gui_input(right)
	_assert((mm.world_to_map(player_pos) + mm._map_layer.position).is_equal_approx(center + drag.relative), "Right drag pans terrain")
	_assert(sim.sector_manager.get_explored_ratio() == explored, "Panning cannot reveal terrain")
	main_node._on_camera_recenter_requested()
	_assert((mm.world_to_map(player_pos) + mm._map_layer.position).is_equal_approx(center), "Recenter restores player tracking")
	var initial_buildings := int(mm.get_static_layer_stats()["buildings"])

	var world := mm.map_to_world(mm.get_map_size() * 0.5)
	_assert(world.is_equal_approx(Vector2(80, 56) * WorldGrid.TILE_SIZE), "Minimap centre must map to world centre")
	main_node._on_minimap_focus_requested(world)
	_assert(main_node.camera_controller.global_position.is_equal_approx(world), "Clicking the minimap should centre the camera")
	main_node._on_minimap_focus_requested(mm.map_to_world(Vector2(-50, -50)))
	_assert(main_node.camera_controller.global_position.x >= 160.0 and main_node.camera_controller.global_position.y >= 160.0, "Camera centring must stay inside map bounds")

	var road_cell := sim.world_gen.spawn_cell + Vector2i(5, 2)
	_prepare_road_cell(sim, road_cell)
	var road_count_before := int(mm.get_static_layer_stats()["road_cells"])
	sim.place_road(road_cell, WorldGrid.ROAD_DIRT, false)
	_assert(mm.is_dirty(), "Placing a road must mark the minimap dirty")
	mm._rebuild_cooldown = 0.0
	await process_frame
	_assert(not mm.is_dirty() and int(mm.get_static_layer_stats()["road_cells"]) == road_count_before + 1, "Minimap should rebuild once after a road change")

	# Collapse / expand
	mm.set_collapsed(true, false)
	_assert(mm.is_collapsed(), "Minimap should collapse")
	_assert(mm._calendar.is_visible_in_tree() and mm._calendar.text.contains(sim.clock_text()), "Collapsed map retains clock")
	main_node.simulation.map_changed.emit()
	await process_frame
	_assert(mm.is_dirty(), "Collapsed minimap should defer rebuilds")
	mm.set_collapsed(false, false)
	mm._rebuild_cooldown = 0.0
	await process_frame
	_assert(not mm.is_dirty(), "Expanding should rebuild pending layers")

	var target_cell := Vector2i(12, 12)
	main_node.player.global_position = (Vector2(target_cell) + Vector2.ONE * 0.5) * WorldGrid.TILE_SIZE
	main_node._process(0.0)
	_assert(sim.sector_manager.is_cell_discovered(target_cell) and sim.sector_manager.get_explored_ratio() > explored, "Moving the player reveals new terrain")
	_assert((mm.world_to_map(main_node.player.global_position) + mm._map_layer.position).is_equal_approx(center), "Follow after exploration")

	main_node._on_new_game_requested()
	mm._rebuild_cooldown = 0.0
	await process_frame
	_assert(int(mm.get_static_layer_stats()["buildings"]) == initial_buildings, "New game must reset minimap layers")

	await process_frame
	var mm_rect := mm.get_global_rect()
	var dock_rect: Rect2 = main_node.hud._dock_panel.get_global_rect()
	_assert(not mm_rect.intersects(dock_rect), "Minimap (%s) must not overlap the build dock (%s)" % [str(mm_rect), str(dock_rect)])
	main_node.queue_free()


func test_ui_resolutions_100_resources_100_buildings_and_assets() -> void:
	# 1. Verify EVERY registered resource and buildable building has its own PNG asset (zero blank cards / generic icons)!
	var reg := DataRegistry.load_default()
	for iid in reg.get_all_item_ids():
		var icon := AssetLibrary.get_resource_icon(iid)
		_assert(icon != null and icon.resource_path.ends_with("/%s.png" % iid), "Missing dedicated PNG icon for item: %s" % String(iid))
	for bid in reg.get_all_building_ids():
		var bd := reg.get_building(bid)
		_assert(bd.visual_style == bid and AssetLibrary.get_building_sprite(bid) != null, "Missing dedicated PNG sprite for building: %s (visual_style=%s)" % [String(bid), String(bd.visual_style)])
		if bd.category == BuildingData.Category.MONUMENT:
			for tier in range(bd.tier_requirements.size()):
				var key := StringName("%s_%d" % [bid, tier])
				_assert(AssetLibrary.get_building_sprite(key) != null, "Missing construction stage: %s" % key)

	# 2. Verify pinned resources persistence in SettingsManager.
	var cfg_path := "user://test_kemet_pins.cfg"
	var sm_script := load("res://scripts/core/settings_manager.gd")
	var sm1: Node = sm_script.new()
	sm1.set_resource_pinned(&"planks", true)
	sm1.set_resource_pinned(&"gold_bar", false)
	_assert(sm1.save_settings(cfg_path), "Pinned resources save must succeed")
	var sm2: Node = sm_script.new()
	_assert(sm2.load_settings(cfg_path), "Pinned resources reload must succeed")
	_assert(sm2.is_resource_pinned(&"planks") and not sm2.is_resource_pinned(&"gold_bar"), "Reloaded SettingsManager must preserve pinned favorites")
	sm1.free()
	sm2.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(cfg_path))

	# 3. Stress-test HUD at 1280x720, 1920x1080, and 2560x1440 with 100 resources & 100 unlocked buildings!
	var packed: PackedScene = load("res://scenes/main.tscn")
	var main_node: Main = packed.instantiate()
	root.add_child(main_node)
	await process_frame

	var sim := main_node.simulation
	var hud := main_node.hud
	# Unlock all techs and inject synthetic items/buildings up to 100 each!
	for tid in sim.registry.get_all_tech_ids():
		sim.unlocked_techs[tid] = true
	var idx_i := 1
	while sim.registry.get_all_item_ids().size() < 100:
		var it := ItemData.new()
		it.id = StringName("sim_item_%d" % idx_i)
		it.display_name = "Ressource %d" % idx_i
		it.category = &"craft"
		it.contributes_to_global_stock = true
		sim.registry.register_item(it)
		idx_i += 1
	var idx_b := 1
	while sim.registry.get_buildable_building_ids().size() < 100:
		var bd := BuildingData.new()
		bd.id = StringName("sim_bld_%d" % idx_b)
		bd.display_name = "Atelier %d" % idx_b
		bd.short_label = "At.%d" % idx_b
		bd.visual_style = &"brick_workshop"
		bd.category = BuildingData.Category.PRODUCTION
		bd.buildable_directly = true
		sim.registry.register_building(bd)
		idx_b += 1

	# Pin ALL 100 resources in SettingsManager temporarily to stress-test top bar clamping!
	var real_sm := root.get_node_or_null("/root/SettingsManager")
	var saved_pins: Array[StringName] = []
	if real_sm != null and "pinned_resources" in real_sm:
		saved_pins = (real_sm.pinned_resources as Array[StringName]).duplicate()
		real_sm.pinned_resources = sim.registry.get_all_item_ids()

	hud._rebuild_toolbar()
	hud.set_dock_category(HudController.DOCK_CAT_ALL)
	main_node.minimap.set_collapsed(false, false)

	for res_size: Vector2 in [Vector2(1280, 720), Vector2(1920, 1080), Vector2(2560, 1440)]:
		hud._root_control.size = res_size
		hud.refresh_economy_and_locks()
		hud._layout_bottom_area()
		await process_frame
		await process_frame

		var vp_w := res_size.x
		var top_r := hud._top_bar_panel.get_global_rect()
		var pop_r := hud._pop_btn.get_global_rect()
		var econ_r := hud._economy_toggle_btn.get_global_rect()
		var rsch_r := hud._research_toggle_btn.get_global_rect()
		var menu_r := hud._menu_btn.get_global_rect()
		var dock_r := hud._dock_panel.get_global_rect()
		var mm_r := main_node.minimap.get_global_rect()

		_assert(hud._stock_chest.get_global_rect().end.x <= hud._global_stock_clip.get_global_rect().end.x + 1, "Pinned stock overflow leaves chest accessible")
		_assert(not hud._pocket_panel.get_global_rect().intersects(mm_r), "Satchel clears the minimap")
		_assert(not hud._pocket_panel.get_global_rect().intersects(dock_r), "Satchel clears construction")
		_assert(top_r.end.x <= vp_w + 1.0, "Top bar must not exceed viewport at %s (end.x=%.1f)" % [str(res_size), top_r.end.x])
		_assert(pop_r.end.x <= vp_w + 1.0, "Population button must stay inside viewport at %s (end.x=%.1f)" % [str(res_size), pop_r.end.x])
		_assert(econ_r.end.x <= vp_w + 1.0 and rsch_r.end.x <= vp_w + 1.0 and menu_r.end.x <= vp_w + 1.0, "Top-bar Empire/Recherche/Menu buttons must stay inside viewport at %s" % str(res_size))
		_assert(dock_r.end.x <= vp_w + 1.0, "Build dock with 100 buildings must stay inside viewport at %s (end.x=%.1f)" % [str(res_size), dock_r.end.x])
		_assert(not dock_r.intersects(mm_r), "Build dock (%s) must not overlap minimap (%s) at %s" % [str(dock_r), str(mm_r), str(res_size)])

	# Restore user's real pinned list in SettingsManager
	if real_sm != null and "pinned_resources" in real_sm:
		real_sm.pinned_resources = saved_pins

	# 4. Verify Resource Inventory modal, Industrial Dashboard overlays, and Inspector Logistics section!
	hud.set_resources_open(true)
	await process_frame
	_assert(hud.is_resources_open(), "Resource Inventory window must open")
	main_node.handle_escape_key()
	_assert(not hud.is_resources_open(), "Escape must close Resource Inventory window")

	hud.set_economy_open(true)
	await process_frame
	hud.overlay_selected.emit(WorldRenderer.InfoOverlay.TRAFFIC_DENSITY)
	_assert(main_node.world_renderer.active_info_overlay == WorldRenderer.InfoOverlay.TRAFFIC_DENSITY, "Selecting overlay from Industrial Dashboard must update WorldRenderer")
	hud.set_economy_open(false)

	var wh_pos := sim.world_gen.spawn_cell + Vector2i(6, 0)
	_prepare_pad(sim, wh_pos, Vector2i(3, 3))
	var wh := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, wh_pos, false, false, true)
	main_node.select_building(wh.id)
	await process_frame
	_assert(hud._insp_logistics_section != null and hud._insp_logistics_section.visible, "Inspector must display Logistics/Warehouse configuration section")

	main_node.queue_free()


func _segment_intersects_rect_interior(a: Vector2, b: Vector2, rect: Rect2) -> bool:
	# Shrink rect slightly so touching an edge boundary is not counted as cutting through
	var inner := rect.grow(-2.0)
	if inner.size.x <= 0.0 or inner.size.y <= 0.0:
		return false
	if absf(a.x - b.x) < 0.5:
		# Vertical segment
		var x := (a.x + b.x) * 0.5
		if x <= inner.position.x or x >= inner.end.x:
			return false
		var y0 := minf(a.y, b.y)
		var y1 := maxf(a.y, b.y)
		return y1 > inner.position.y and y0 < inner.end.y
	if absf(a.y - b.y) < 0.5:
		# Horizontal segment
		var y := (a.y + b.y) * 0.5
		if y <= inner.position.y or y >= inner.end.y:
			return false
		var x0 := minf(a.x, b.x)
		var x1 := maxf(a.x, b.x)
		return x1 > inner.position.x and x0 < inner.end.x
	return false


func test_tech_tree_dag_layout_scaling_and_zoom() -> void:
	var scene := load("res://scenes/main.tscn") as PackedScene
	var main_node := scene.instantiate()
	root.add_child(main_node)
	await process_frame
	await process_frame

	var sim: SimulationEngine = main_node.simulation
	var hud: HudController = main_node.hud
	var tree_panel: TechTreePanel = hud._research_panel
	_assert(tree_panel != null, "TechTreePanel must exist in HudController")

	hud.set_research_open(true)
	await process_frame

	# 1. Test multi-resolution layout bounds, zoom, fit-to-width, and collapsible details with real 39 techs
	for res_size: Vector2 in [Vector2(1280, 720), Vector2(1920, 1080), Vector2(2560, 1440)]:
		hud._root_control.size = res_size
		tree_panel.size = res_size * Vector2(0.92, 0.88)
		tree_panel.on_opened()
		await process_frame
		await process_frame

		var m := tree_panel.get_layout_metrics()
		var cols := int(m["columns"])
		var csize: Vector2 = m["canvas_size"]
		_assert(cols >= 3 and cols <= 4, "Columns must stay in [3, 4] at %s (got %d)" % [str(res_size), cols])
		_assert(csize.x <= 1060.0, "Tech tree width must stay compact/bounded at %s (got %.1f)" % [str(res_size), csize.x])

		tree_panel.set_detail_collapsed(true)
		await process_frame
		_assert(not tree_panel._detail_panel.visible, "Collapsing details sidebar must hide detail panel")
		tree_panel.set_detail_collapsed(false)
		await process_frame
		_assert(tree_panel._detail_panel.visible, "Expanding details sidebar must show detail panel")

	# 2. Test automatic DAG layout geometry at 39, 60, 100, and 150 technologies!
	var branches: Array[StringName] = [&"agriculture", &"construction", &"craft", &"metallurgy", &"logistics", &"navigation", &"exploration", &"administration"]
	var base_count := sim.registry.get_all_tech_ids().size()
	_assert(base_count >= 39, "Base registry must have at least 39 technologies (got %d)" % base_count)

	for target_count: int in [base_count, 60, 100, 150]:
		var cur_ids := sim.registry.get_all_tech_ids()
		while cur_ids.size() < target_count:
			var idx := cur_ids.size() + 1
			var td := TechData.new()
			td.id = StringName("synth_tech_%d" % idx)
			td.display_name = "Synth Tech %d" % idx
			td.era = clampi(1 + ((idx - 1) % 4), 1, 4)
			td.branch = branches[idx % branches.size()]
			td.cost = {DataRegistry.ITEM_BRICK: 10}
			# Attach 1-2 realistic earlier-or-same-era prerequisites
			var same_or_prev: Array[StringName] = []
			for existing_id in cur_ids:
				var et := sim.registry.get_tech(existing_id)
				if et != null and et.era <= td.era:
					same_or_prev.append(existing_id)
			if not same_or_prev.is_empty():
				var p1 := same_or_prev[maxi(0, same_or_prev.size() - 1 - (idx % 5))]
				td.prerequisites.append(p1)
				if idx % 3 == 0 and same_or_prev.size() >= 4:
					var p2 := same_or_prev[maxi(0, same_or_prev.size() - 3 - (idx % 4))]
					if p2 != p1:
						td.prerequisites.append(p2)
			sim.registry.register_tech(td)
			cur_ids.append(td.id)

		tree_panel.bind(sim, sim.registry, Callable(hud, "_get_item_icon"))
		await process_frame

		var m := tree_panel.get_layout_metrics()
		var rects: Dictionary = m["card_rects"]
		var edges: Array = m["edges"]
		var banners: Dictionary = m["era_banners"]
		var csize: Vector2 = m["canvas_size"]

		_assert(rects.size() == target_count, "Layout must place all %d techs (placed %d)" % [target_count, rects.size()])
		_assert(csize.x <= 1060.0, "Canvas width must stay bounded at %d techs (got %.1f)" % [target_count, csize.x])

		# Vertical era monotonicity
		for e in range(1, 4):
			if banners.has(e) and banners.has(e + 1):
				_assert((banners[e] as Rect2).end.y < (banners[e + 1] as Rect2).position.y, "Era %d must be strictly above Era %d at %d techs" % [e, e + 1, target_count])

		# Zero card-to-card overlaps
		var ids := rects.keys()
		for i in range(ids.size()):
			var ra: Rect2 = rects[ids[i]]
			for j in range(i + 1, ids.size()):
				var rb: Rect2 = rects[ids[j]]
				_assert(not ra.intersects(rb), "Tech cards %s and %s must not overlap at %d techs" % [str(ids[i]), str(ids[j]), target_count])

		# Zero edge segments cutting through non-endpoint card interiors
		var card_crossings := 0
		for edge_var in edges:
			var edge: Dictionary = edge_var
			var fid: StringName = edge["from"]
			var tid: StringName = edge["to"]
			var pts: PackedVector2Array = edge["points"]
			for s in range(pts.size() - 1):
				var p0 := pts[s]
				var p1 := pts[s + 1]
				for cid in ids:
					if cid == fid or cid == tid:
						continue
					if _segment_intersects_rect_interior(p0, p1, rects[cid] as Rect2):
						card_crossings += 1
						break
		_assert(card_crossings == 0, "Orthogonal edges must never cross through unrelated cards at %d techs (found %d crossings)" % [target_count, card_crossings])

	main_node.queue_free()


func test_physical_logistics_overhaul_all_scenarios() -> void:
	# 1. New game starts with physical Starter Warehouse (65 bricks) and empty abstract global_stock (zero teleportation!)
	var sim := _new_sim(1337)
	_assert(sim.global_stock.is_empty(), "Abstract global_stock must start empty — zero teleportation treasury")
	var expected_start_bricks := int(sim.balance.starting_global_stock.get(DataRegistry.ITEM_BRICK, 85))
	_assert(sim.get_warehouse_stock(DataRegistry.ITEM_BRICK) == expected_start_bricks, "Starting bricks must be physically stored in the Starter Warehouse")

	# 2. Disconnected remote warehouse CANNOT teleport bricks to a construction site!
	var base := sim.world_gen.spawn_cell + Vector2i(8, -2)
	_prepare_pad(sim, base, Vector2i(16, 8))
	var remote_wh := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, base + Vector2i(12, 0), false, false, true)
	remote_wh.add_input(DataRegistry.ITEM_BRICK, remote_wh.get_free_input_space(DataRegistry.ITEM_BRICK))
	var site := sim.place_building(DataRegistry.BUILDING_WORKER_HUT, base, false, true, false)
	_assert(site != null and site.is_under_construction and not site.is_construction_funded(), "Foundation must place even without local materials and start unfunded")
	for _i in range(40):
		sim.tick(0.1)
	_assert(site.get_construction_delivered(DataRegistry.ITEM_BRICK) == 0, "Disconnected warehouse must NEVER teleport bricks to a construction site")

	var bricks_before_hut := remote_wh.get_stored_count(DataRegistry.ITEM_BRICK)
	# 3. Connecting the warehouse by road triggers physical worker haulers -> site finishes!
	_place_road_line(sim, base + Vector2i(0, 2), base + Vector2i(13, 2), WorldGrid.ROAD_DIRT, false)
	for _i in range(600):
		sim.tick(0.15)
		if not site.is_under_construction:
			break
	_assert(not site.is_under_construction, "Connected warehouse workers must physically deliver bricks and builders must complete the hut")
	_assert(remote_wh.get_stored_count(DataRegistry.ITEM_BRICK) == bricks_before_hut - 6, "Exactly 6 bricks must have been physically hauled from warehouse (no duplication)")

	# 4. Deleting a road mid-delivery releases reservation and returns cargo cleanly (zero loss / duplication)
	var site2 := sim.place_building(DataRegistry.BUILDING_WORKER_HUT, base + Vector2i(0, 3), false, true, false)
	var total_bricks_before := sim.get_global_stock(DataRegistry.ITEM_BRICK) + site2.get_construction_delivered(DataRegistry.ITEM_BRICK)
	# Tick until at least 1 worker is carrying bricks to site2 (allowing returning haulers to reach remote_wh)
	for _i in range(150):
		sim.tick(0.1)
		if site2.get_reserved_count(DataRegistry.ITEM_BRICK) > 0:
			break
	_assert(site2.get_reserved_count(DataRegistry.ITEM_BRICK) > 0, "Worker must reserve bricks for site2")
	# Sever the road right next to site2!
	sim.erase_at_cell(base + Vector2i(0, 2), false)
	sim.erase_at_cell(base + Vector2i(1, 2), false)
	sim.tick(0.1)
	_assert(site2.get_reserved_count(DataRegistry.ITEM_BRICK) == 0, "Severing road must release target reservations cleanly")
	var total_bricks_after_break := sim.get_global_stock(DataRegistry.ITEM_BRICK) + site2.get_construction_delivered(DataRegistry.ITEM_BRICK)
	_assert(total_bricks_after_break == total_bricks_before, "Road break mid-delivery must conserve 100%% of bricks (before=%d after=%d)" % [total_bricks_before, total_bricks_after_break])

	# 5. Cancelling a construction site mid-supply returns ONLY delivered materials as physical salvage pile
	sim.transfer_manual_item_to_building(site2.id, DataRegistry.ITEM_BRICK, 4)
	var bricks_pre_cancel := sim.get_global_stock(DataRegistry.ITEM_BRICK)
	sim.remove_building(site2.id, true)
	_assert(sim.get_global_stock(DataRegistry.ITEM_BRICK) == bricks_pre_cancel + 4, "Cancelling site must recover exactly the 4 delivered bricks")
	_assert(not sim.get_salvage_pile_at_cell(site2.origin).is_empty(), "Recovered site bricks must sit in a physical salvage pile")

	# 6. Dismantling a finished building with internal stock recovers 70% build cost + 100% internal stock physically
	var ws_full := sim.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, base + Vector2i(4, 3), false, false, true)
	ws_full.add_input(DataRegistry.ITEM_CLAY, 7)
	ws_full.add_output(DataRegistry.ITEM_BRICK, 5)
	sim.remove_building(ws_full.id, true)
	var pile := sim.get_salvage_pile_at_cell(ws_full.origin)
	_assert(not pile.is_empty(), "Dismantled finished building must spawn physical salvage pile")
	var p_items: Dictionary = pile["items"]
	_assert(int(p_items.get(DataRegistry.ITEM_CLAY, 0)) == 7, "100% of internal input stock (7 clay) must be recovered")
	_assert(ws_full.construction_cost.is_empty(), "First workshop is free")
	var ws_full_cost := 0.0
	_assert(int(p_items.get(DataRegistry.ITEM_BRICK, 0)) == int(floor(ws_full_cost * sim.balance.finished_building_recovery_ratio)) + 5, "70% build cost + 100% output stock must be recovered")

	# 7. Contention between a construction site & Maison de Vie active research + Save v7 round-trip!
	var hol := sim.place_building(DataRegistry.BUILDING_HOUSE_OF_LIFE, base + Vector2i(8, 3), false, false, true)
	_connect_buildings_road(sim, remote_wh, hol)
	remote_wh.add_input(DataRegistry.ITEM_PAPYRUS_SCROLL, 25)
	sim.set_active_research(DataRegistry.TECH_MASONRY)
	sim.tick(0.5)
	var saved_v7 := SaveManager.serialize_simulation(sim)
	_assert(int(saved_v7.get("version", 0)) == SaveManager.SAVE_VERSION, "Save must use SaveManager v7")
	var reloaded := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(reloaded, saved_v7), "Save v7 mid-transport with salvage piles must reload cleanly")
	_assert(reloaded.salvage_piles.size() == sim.salvage_piles.size(), "Save v7 must preserve all physical salvage piles")
	_assert(reloaded.active_research_id == DataRegistry.TECH_MASONRY, "Save v7 must preserve active research")

	# 8. Remote building placement is enabled everywhere in discovered territory from start; copy-template preserves config!
	_assert(sim.is_remote_planning_unlocked(), "Remote building placement in discovered territory must be enabled from start")

	var tpl := sim.export_building_template(remote_wh)
	var wh2 := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, base + Vector2i(4, 0), false, false, true)
	_assert(sim.apply_building_template(wh2, tpl), "Blueprint-ready building template copy must apply cleanly")

	# 9. Controls verification: right-click in Select NEVER demolishes, E is player-only, G opens Economy, I opens Resources!
	var packed: PackedScene = load("res://scenes/main.tscn")
	var main_node: Main = packed.instantiate()
	root.add_child(main_node)
	await process_frame
	var m_sim: SimulationEngine = main_node.simulation
	var test_pos := m_sim.world_gen.spawn_cell + Vector2i(6, 0)
	_prepare_pad(m_sim, test_pos, Vector2i(2, 2))
	var test_b := m_sim.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, test_pos, false, false, true)
	main_node.select_building(test_b.id)
	_assert(main_node._selected_building_id == test_b.id, "Selecting building must inspect it")
	var ke_g := InputEventKey.new()
	ke_g.keycode = KEY_G
	ke_g.pressed = true
	main_node._unhandled_input(ke_g)
	_assert(main_node.hud.is_economy_open(), "Key G must open Economy & Diagnostics panel")
	main_node.hud.set_economy_open(false)
	var ke_i := InputEventKey.new()
	ke_i.keycode = KEY_I
	ke_i.pressed = true
	main_node._unhandled_input(ke_i)
	_assert(main_node.hud.is_resources_open(), "Key I must open Resource Inventory panel")
	main_node.hud.set_resources_open(false)
	var ke_e := InputEventKey.new()
	ke_e.keycode = KEY_E
	ke_e.pressed = true
	main_node._unhandled_input(ke_e)
	_assert(not main_node.hud.is_economy_open(), "Key E must NEVER open Economy panel")
	main_node.queue_free()


func test_logistics_consistency_upgrades_research_and_reserves() -> void:
	var sim := _new_sim(1337)
	sim.unlocked_techs[DataRegistry.TECH_ADVANCED_WORKSHOPS] = true
	sim.unlocked_techs[DataRegistry.TECH_MASONRY] = true
	sim.unlocked_techs[DataRegistry.TECH_ROYAL_ROADS] = true
	sim.unlocked_techs[DataRegistry.TECH_CARTS] = true
	sim.sim_index.mark_tech_changed()

	var base := sim.world_gen.spawn_cell + Vector2i(8, -2)
	_prepare_pad(sim, base, Vector2i(18, 10))
	var ws := sim.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, base, false, false, true)
	var wh := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, base + Vector2i(10, 0), false, false, true)
	ws.priority = BuildingInstance.Priority.HIGH
	ws.use_carts = true
	ws.logistics.distribution_mode = 1 # CUSTOM
	ws.add_input(DataRegistry.ITEM_CLAY, 10)
	ws.add_input(DataRegistry.ITEM_WATER, 10)

	# Put upgrade materials in DISCONNECTED warehouse -> upgrade MUST NOT finish!
	for k in ws.data.upgrade_cost:
		wh.add_input(StringName(k), int(ws.data.upgrade_cost[k]) + 20)
	_assert(sim.upgrade_building(ws.id), "Requesting physical upgrade should succeed")
	_assert(ws.is_upgrading and not ws.is_upgrade_funded(), "Upgrade must wait for physical delivery (no instant teleportation)")

	# 1. Production MUST continue normally while upgrade is awaiting materials! (brick_workshop craft_time = 8.0s)
	var bricks_out_before := ws.get_output_count(DataRegistry.ITEM_BRICK)
	for _i in range(100):
		sim.tick(0.1)
	_assert(ws.get_output_count(DataRegistry.ITEM_BRICK) > bricks_out_before, "Building must keep producing normally while upgrade materials are awaited")
	_assert(ws.data.id == DataRegistry.BUILDING_BRICK_WORKSHOP, "Disconnected warehouse must never complete upgrade")

	# 2. Connect warehouse by road -> workers physically deliver upgrade materials!
	wh.use_carts = true
	_place_road_line(sim, base + Vector2i(0, 2), base + Vector2i(11, 2), WorldGrid.ROAD_ROYAL, false)
	for _i in range(800):
		sim.tick(0.1)
		if ws.is_upgrade_funded():
			break
	_assert(ws.is_upgrade_funded(), "Connected warehouse workers must physically deliver all upgrade materials")

	# 3. Once funded, production MUST be suspended during builder work!
	var work_timer_snap := ws.work_timer
	var bricks_snap := ws.get_output_count(DataRegistry.ITEM_BRICK)
	sim.tick(0.4)
	_assert(is_equal_approx(ws.work_timer, work_timer_snap) and ws.get_output_count(DataRegistry.ITEM_BRICK) == bricks_snap, "Production must suspend while builders perform the upgrade")

	# 4. Save v7 & Reload mid-upgrade preserves exact upgrade state!
	var saved_upg := SaveManager.serialize_simulation(sim)
	var reloaded_upg := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(reloaded_upg, saved_upg), "Save v7 mid-upgrade must reload")
	var rel_ws: BuildingInstance = reloaded_upg.buildings[ws.id]
	_assert(rel_ws.is_upgrading and rel_ws.is_upgrade_funded(), "Reloaded building must preserve pending funded upgrade state")

	# 5. Let builders finish upgrade -> preserves stocks, priority, carts, and logistics config!
	for _i in range(300):
		sim.tick(0.1)
		if not ws.is_upgrading:
			break
	_assert(not ws.is_upgrading and ws.data.id == DataRegistry.BUILDING_BRICK_WORKSHOP_T2, "Builders must finish upgrading workshop to T2")
	_assert(ws.priority == BuildingInstance.Priority.HIGH and ws.use_carts and ws.logistics.distribution_mode == 1, "Upgrade must preserve priority, carts, and logistics config")

	# 6. Cancelling an in-progress upgrade recovers 100% of delivered materials physically (zero duplication/loss)
	var ws2 := sim.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, base + Vector2i(0, 4), false, false, true)
	sim.upgrade_building(ws2.id)
	var first_key := StringName(ws2.upgrade_cost.keys()[0])
	sim.transfer_manual_item_to_building(ws2.id, first_key, 3)
	var stock_before_cancel := sim.get_global_stock(first_key)
	_assert(sim.cancel_building_upgrade(ws2.id), "Cancelling upgrade must succeed")
	_assert(not ws2.is_upgrading, "Building must exit upgrading state cleanly")
	_assert(sim.get_global_stock(first_key) == stock_before_cancel + 3, "Cancelling upgrade must return exactly 3 delivered items physically")
	_assert(not sim.get_salvage_pile_at_cell(ws2.origin).is_empty(), "Cancelled upgrade materials must drop as a physical salvage pile")

	# 7. Long paved & royal roads + strict warehouse protected reserve enforcement!
	var wh_res := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, base + Vector2i(4, 4), false, false, true)
	sim.shared_warehouse_pool.erase(DataRegistry.ITEM_CUT_STONE)
	wh_res.add_input(DataRegistry.ITEM_CUT_STONE, 20)
	wh_res.add_input(DataRegistry.ITEM_COPPER_INGOT, 10)
	wh_res.logistics.min_reserve[DataRegistry.ITEM_CUT_STONE] = 12 # Protect 12 cut_stone as min_reserve!
	var road_start := base + Vector2i(4, 6)
	_place_road_line(sim, road_start, base + Vector2i(10, 6), WorldGrid.ROAD_DIRT, false)
	# Only 8 exportable cut_stone (20 - 12 reserve) -> can pave 4 tiles (8 cut_stone), 5th tile MUST fail!
	for i in range(4):
		_assert(sim.place_road(road_start + Vector2i(i, 0), WorldGrid.ROAD_PAVED, true), "Paved road tile %d must succeed using exportable warehouse stock" % i)
	_assert(wh_res.get_stored_count(DataRegistry.ITEM_CUT_STONE) == 12, "Warehouse must retain its 12 protected cut_stone")
	_assert(not sim.place_road(road_start + Vector2i(4, 0), WorldGrid.ROAD_PAVED, true), "Paved road MUST NOT violate warehouse protected min_reserve")
	_assert(sim.place_road(road_start, WorldGrid.ROAD_ROYAL, true), "Royal road upgrade must succeed using exportable copper_ingot")

	# 8. Legacy pre-v7 save global_stock migration converts abstract stock into physical warehouses/salvage!
	var legacy_save := SaveManager.serialize_simulation(sim)
	legacy_save["version"] = 6
	legacy_save["global_stock"] = {"brick": 25}
	var mig_sim := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(mig_sim, legacy_save), "Legacy v6 save must load")
	_assert(mig_sim.global_stock.is_empty(), "Legacy abstract global_stock must be migrated physically to empty")
	_assert(mig_sim.get_global_stock(DataRegistry.ITEM_BRICK) >= sim.get_global_stock(DataRegistry.ITEM_BRICK) + 25, "Migrated 25 bricks must be preserved physically")

	# 9. Manual research contribution: allowed near operational Maison de Vie, REFUSED when far!
	var packed: PackedScene = load("res://scenes/main.tscn")
	var main_node: Main = packed.instantiate()
	root.add_child(main_node)
	await process_frame
	var m_sim: SimulationEngine = main_node.simulation
	var hol_pos := m_sim.world_gen.spawn_cell + Vector2i(10, 0)
	_prepare_pad(m_sim, hol_pos, Vector2i(4, 4))
	var hol := m_sim.place_building(DataRegistry.BUILDING_HOUSE_OF_LIFE, hol_pos, false, false, true)
	main_node.player.add_item(DataRegistry.ITEM_SCIENCE_TABLET, 5)
	main_node.player.global_position = m_sim.grid.cell_to_world_center(m_sim.world_gen.spawn_cell)
	_assert(not m_sim.is_player_near_research_building(), "Player at spawn must not be near distant Maison de Vie")
	var far_check := m_sim.can_contribute_to_tech(DataRegistry.TECH_MASONRY)
	_assert(not bool(far_check["ok"]) and not bool(far_check["near_research"]), "Manual research contribution must be REFUSED when far from Maison de Vie")
	var far_res := m_sim.contribute_to_tech(DataRegistry.TECH_MASONRY)
	_assert(int(far_res["contributed"]) == 0 and main_node.player.get_item_count(DataRegistry.ITEM_SCIENCE_TABLET) == 5, "Distant manual contribution must consume 0 items")

	# Move player right next to the operational Maison de Vie -> manual contribution SUCCEEDS!
	main_node.player.global_position = hol.get_world_center() + Vector2(0.0, 64.0)
	_assert(m_sim.is_player_near_research_building(), "Player beside Maison de Vie must be detected as near")
	var near_check := m_sim.can_contribute_to_tech(DataRegistry.TECH_MASONRY)
	_assert(bool(near_check["ok"]) and bool(near_check["near_research"]), "Manual research contribution must be ALLOWED beside operational Maison de Vie")
	var near_res := m_sim.contribute_to_tech(DataRegistry.TECH_MASONRY)
	_assert(int(near_res["contributed"]) == 5 and main_node.player.get_item_count(DataRegistry.ITEM_SCIENCE_TABLET) == 0, "Nearby manual contribution must invest 5 tablets physically")
	main_node.queue_free()

	# 10. Performance check: 200 buildings + 20 simultaneous physical upgrades stays well under 20Hz budget!
	var perf_sim := _new_sim(1337)
	perf_sim.unlocked_techs[DataRegistry.TECH_ADVANCED_WORKSHOPS] = true
	perf_sim.sim_index.mark_tech_changed()
	var p_base := perf_sim.world_gen.spawn_cell + Vector2i(8, -12)
	_prepare_pad(perf_sim, p_base, Vector2i(42, 34))
	var upg_count := 0
	for row in range(10):
		_place_road_line(perf_sim, p_base + Vector2i(0, row * 3 + 2), p_base + Vector2i(40, row * 3 + 2), WorldGrid.ROAD_DIRT, false)
		for col in range(20):
			var bp := perf_sim.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, p_base + Vector2i(col * 2, row * 3), false, false, true)
			if bp != null and upg_count < 20:
				perf_sim.upgrade_building(bp.id)
				upg_count += 1
	var t0 := Time.get_ticks_usec()
	for _i in range(20):
		perf_sim.tick(0.05)
	var elapsed_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	var avg_tick_ms := elapsed_ms / 20.0
	print("PERF_200_BLD_20_UPGRADES: avg_tick=%.2f ms (20 ticks total=%.1f ms)" % [avg_tick_ms, elapsed_ms])
	_assert(avg_tick_ms < 25.0, "200 buildings + 20 simultaneous physical upgrades must stay fast (< 25ms/tick, got %.2fms)" % avg_tick_ms)


func test_new_game_maison_de_vie_catalog_to_first_research() -> void:
	var packed: PackedScene = load("res://scenes/main.tscn")
	var main_node: Main = packed.instantiate()
	root.add_child(main_node)
	await process_frame
	await process_frame

	var sim: SimulationEngine = main_node.simulation
	var hud: HudController = main_node.hud
	var reg := sim.registry

	# 1. Exhaustive audit: EVERY buildable building in DataRegistry MUST exist in HUD catalog + at least one specific tab + have a sprite!
	var specific_tabs: Array[StringName] = [
		HudController.DOCK_CAT_ROADS,
		HudController.DOCK_CAT_EXTRACTION,
		HudController.DOCK_CAT_PRODUCTION,
		HudController.DOCK_CAT_LOGISTICS,
		HudController.DOCK_CAT_KNOWLEDGE,
		HudController.DOCK_CAT_DEFENSE,
	]
	for bid in reg.get_buildable_building_ids():
		var bd := reg.get_building(bid)
		if bd.category == BuildingData.Category.MONUMENT:
			continue
		_assert(hud._tool_buttons.has(bid), "Buildable building '%s' is MISSING from HUD construction catalog!" % String(bid))
		var matched_any := false
		for tab_id in specific_tabs:
			if hud._tool_matches_dock_category(bid, tab_id):
				matched_any = true
				break
		_assert(matched_any, "Buildable building '%s' does not match any specific catalog tab!" % String(bid))
		_assert(AssetLibrary.get_building_sprite(bd.visual_style) != null, "Buildable building '%s' is missing its sprite!" % String(bid))

	# 2. Verify the three production milestones in the construction catalog.
	hud.set_dock_category(HudController.DOCK_CAT_KNOWLEDGE)
	await process_frame
	var visible := 0
	for bid in reg.get_buildable_building_ids():
		if sim.is_building_unlocked(bid): visible += 1
	_assert(visible == 5, "Start with exactly five buildings")
	for step in SimulationEngine.OPENING_STEPS:
		sim.lifetime_produced[step[0]] = int(step[1])-1
		hud._refresh_toolbar_styles()
		_assert(not hud.is_tool_button_visible(step[2]), "No premature unlock for " + str(step[2]))
		sim.lifetime_produced[step[0]] = step[1]
		hud._refresh_toolbar_styles()
		_assert(hud.is_tool_button_visible(step[2]), "Milestone unlocks " + str(step[2]))

	# 3. Tech Tree must explicitly warn the player when no Maison de Vie exists yet
	hud.set_research_open(true)
	await process_frame
	_assert(hud._research_panel._no_house_banner.visible, "Tech Tree must display explicit Maison de Vie warning banner when none exists")
	hud.set_research_open(false)

	# 4. Select Maison de Vie from the catalog, place it near spawn, and connect to Starter Royal Warehouse!
	main_node._set_tool(DataRegistry.BUILDING_HOUSE_OF_LIFE)
	_assert(main_node._active_tool == DataRegistry.BUILDING_HOUSE_OF_LIFE, "Selecting Maison de Vie from catalog must activate build tool")

	var starter_wh: BuildingInstance = null
	for b_id in sim.buildings:
		var b: BuildingInstance = sim.buildings[b_id]
		if b.data.category == BuildingData.Category.STORAGE:
			starter_wh = b
			break
	_assert(starter_wh != null, "Fresh new game must have a Starter Royal Warehouse with 65 bricks")

	var hol_pos := starter_wh.origin + Vector2i(4, 0)
	_prepare_pad(sim, hol_pos, Vector2i(4, 4))
	main_node.player.global_position = sim.grid.cell_to_world_center(hol_pos + Vector2i(1, 3))
	main_node._apply_primary_tool_at(hol_pos)

	var hol: BuildingInstance = null
	for b_id in sim.buildings:
		var b: BuildingInstance = sim.buildings[b_id]
		if b.data.id == DataRegistry.BUILDING_HOUSE_OF_LIFE:
			hol = b
			break
	_assert(hol != null and hol.is_under_construction, "Maison de Vie foundation must be placed from the catalog")

	_connect_buildings_road(sim, starter_wh, hol)
	for _i in range(600):
		sim.tick(0.15)
		if not hol.is_under_construction:
			break
	_assert(not hol.is_under_construction, "Workers must deliver 15 bricks from Starter Warehouse and builders must finish Maison de Vie")

	# 5. Banner must disappear once Maison de Vie is operational; select Masonry and inspect Maison de Vie!
	hud._research_panel.refresh()
	_assert(not hud._research_panel._no_house_banner.visible, "Maison de Vie warning banner must hide once one is operational")

	sim.set_active_research(DataRegistry.TECH_MASONRY)
	main_node.select_building(hol.id)
	await process_frame
	_assert(hud._insp_stocks_label.text.contains("Maçonnerie"), "Maison de Vie inspector must display active research name and supply progress")

	# 6. Complete first research (Masonry: 15 science_tablet) using BOTH manual player contribution AND automated worker deliveries!
	main_node.player.global_position = hol.get_world_center() + Vector2(0.0, 64.0)
	main_node.player.add_item(DataRegistry.ITEM_SCIENCE_TABLET, 5)
	var manual_res := sim.contribute_to_tech(DataRegistry.TECH_MASONRY)
	_assert(int(manual_res["contributed"]) == 5, "Manual contribution beside Maison de Vie must deliver 5 science tablets")

	# Add remaining 10 science tablets into Starter Warehouse -> workers deliver & Maison de Vie consumes them!
	starter_wh.add_input(DataRegistry.ITEM_SCIENCE_TABLET, 10)
	for _i in range(1200):
		sim.tick(0.2)
		if sim.is_tech_unlocked(DataRegistry.TECH_MASONRY):
			break
	_assert(sim.is_tech_unlocked(DataRegistry.TECH_MASONRY), "Combined manual + automated Maison de Vie deliveries must unlock first research (Masonry)")
	main_node.queue_free()


func test_phase1_science_packs_labs_and_research_queue() -> void:
	var sim := _new_sim(1337)
	# 1. Verify all 4 science packs & workshops exist and DAG is cycle-free
	for iid: StringName in [DataRegistry.ITEM_SCIENCE_TABLET, DataRegistry.ITEM_SCIENCE_MANUSCRIPT, DataRegistry.ITEM_SCIENCE_INSTRUMENT, DataRegistry.ITEM_TECH_TREATISE]:
		_assert(sim.registry.get_item(iid) != null, "Science pack '%s' must be registered" % String(iid))
	for bid: StringName in [DataRegistry.BUILDING_HOUSE_OF_LIFE, DataRegistry.BUILDING_GRAND_HOUSE_OF_LIFE, DataRegistry.BUILDING_TABLET_WORKSHOP, DataRegistry.BUILDING_SCRIPTORIUM, DataRegistry.BUILDING_INSTRUMENT_WORKSHOP]:
		_assert(sim.registry.get_building(bid) != null, "Science building '%s' must be registered" % String(bid))

	# 2. Research Queue: queuing a deep Era II tech auto-enqueues all missing prerequisites in topological order!
	var added := sim.queue_research(DataRegistry.TECH_COPPER_TOOLS, true)
	_assert(added.size() >= 3, "Queuing Copper Tools must auto-enqueue its prerequisites")
	_assert(sim.active_research_id == DataRegistry.TECH_MASONRY or sim.active_research_id == DataRegistry.TECH_LOGISTICS, "First prereq must start automatically")
	_assert(sim.research_queue.has(DataRegistry.TECH_COPPER_TOOLS), "Target tech must be in research_queue")

	# Pause & resume without losing progress
	sim.set_research_paused(true)
	_assert(sim.research_paused, "Research pause flag must toggle on")
	var base := sim.world_gen.spawn_cell + Vector2i(8, -2)
	_prepare_pad(sim, base, Vector2i(14, 6))
	var lab1 := sim.place_building(DataRegistry.BUILDING_HOUSE_OF_LIFE, base, false, false, true)
	var lab2 := sim.place_building(DataRegistry.BUILDING_HOUSE_OF_LIFE, base + Vector2i(4, 0), false, false, true)
	lab1.add_input(DataRegistry.ITEM_SCIENCE_TABLET, 15)
	lab2.add_input(DataRegistry.ITEM_SCIENCE_TABLET, 15)
	for _i in range(40):
		sim.tick(0.2)
	_assert(sim.get_tech_progress_ratio(sim.active_research_id) == 0.0, "Paused research must consume 0 packs")

	# Save v8 round-trip preserves research_queue & research_paused!
	var saved_v8 := SaveManager.serialize_simulation(sim)
	_assert(int(saved_v8.get("version", 0)) == SaveManager.SAVE_VERSION, "SaveManager must emit current SAVE_VERSION")
	var rel := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(rel, saved_v8), "Save v8 must reload cleanly")
	_assert(rel.research_paused and rel.research_queue.size() == sim.research_queue.size(), "Save v8 must preserve research_queue and research_paused")

	# Resume -> 2 labs working in parallel run at 24 packs/min capacity & auto-advance queue on completion!
	sim.set_research_paused(false)
	var first_active := sim.active_research_id
	sim.tick(0.2)
	var metrics := sim.get_research_metrics()
	_assert(int(metrics["labs_total"]) == 2 and int(metrics["labs_working"]) == 2, "Both Houses of Life must work in parallel")
	_assert(is_equal_approx(float(metrics["capacity_per_min"]), 24.0), "2 Tier-1 Houses of Life must provide 24 packs/min capacity")

	for _i in range(400):
		sim.tick(0.2)
		if sim.is_tech_unlocked(first_active):
			break
	_assert(sim.is_tech_unlocked(first_active), "Parallel Houses of Life must complete first queued tech")
	_assert(sim.active_research_id != &"" and sim.active_research_id != first_active, "Research queue must auto-advance to the next queued tech!")

	# Remove from queue cleans up dependents cleanly
	_assert(sim.remove_from_research_queue(DataRegistry.TECH_COPPER_PROSPECTING), "Removing queued tech must succeed")
	_assert(not sim.research_queue.has(DataRegistry.TECH_COPPER_TOOLS), "Removing prerequisite from queue must also prune dependent queued tech")


func test_phase2_prosperity_smoothing_tiers_and_ui() -> void:
	var sim := _new_sim(1337)
	var snap0 := sim.prosperity.get_snapshot()
	_assert(int(snap0["stage"]) == 0, "New game must start at Stage 0 (Petit village)")
	_assert(float(snap0["threat_level"]) == 0.0, "Small village must have 0% external threat")

	# Add substantial industrial growth (buildings + precious wealth + monument tiers)
	var base := sim.world_gen.spawn_cell + Vector2i(8, -2)
	_prepare_pad(sim, base, Vector2i(16, 12))
	var wh := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, base, false, false, true)
	wh.add_input(DataRegistry.ITEM_GOLD_BAR, 100)
	wh.add_input(DataRegistry.ITEM_BRONZE_INGOT, 100)
	for i in range(6):
		sim.place_building(DataRegistry.BUILDING_HOUSE_OF_LIFE, base + Vector2i(3 + (i % 3) * 3, (i / 3) * 3), false, false, true)
	sim.persisted_monument_tier = 3

	# Smoothing check: 1 tick of recompute must move smoothly toward target without instant jump!
	var before_score := sim.prosperity.prosperity_score
	sim.prosperity.recompute(sim, false)
	var after_one := sim.prosperity.prosperity_score
	_assert(after_one > before_score and after_one < sim.prosperity.raw_target_score, "Prosperity must smooth gradually without exploitable instant spikes")

	# Instant recompute reaches higher stage & threat > 0%
	sim.prosperity.recompute(sim, true)
	var snap_high := sim.prosperity.get_snapshot()
	_assert(int(snap_high["stage"]) >= 2, "Developed kingdom must reach at least Stage 2 (Centre industriel), got %d" % int(snap_high["stage"]))
	_assert(float(snap_high["threat_level"]) > 15.0, "Developed kingdom in standard mode must generate external threat/attractiveness")

	# Peaceful mode keeps prosperity & stage intact while suppressing threat to 0%!
	sim.prosperity.peaceful_mode = true
	sim.prosperity.recompute(sim, true)
	_assert(float(sim.prosperity.threat_level) == 0.0 and sim.prosperity.prosperity_score > 300.0, "Peaceful mode must suppress threat to 0% while keeping full prosperity")

	# Save/Load round-trip preserves prosperity & peaceful_mode
	var saved := SaveManager.serialize_simulation(sim)
	var rel := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(rel, saved), "Save with prosperity must reload cleanly")
	_assert(rel.prosperity.peaceful_mode and is_equal_approx(rel.prosperity.prosperity_score, sim.prosperity.prosperity_score), "Save/Load must preserve prosperity score and peaceful_mode")

	# Verify HUD badge & Dashboard Prosperity tab!
	var packed: PackedScene = load("res://scenes/main.tscn")
	var main_node: Main = packed.instantiate()
	root.add_child(main_node)
	await process_frame
	_assert(main_node.hud._economy_toggle_btn != null and main_node.hud._economy_toggle_btn.visible, "Top bar must display unified Empire hub button")
	main_node.hud.set_economy_open(true)
	main_node.hud._economy_panel.set_active_tab(3)
	await process_frame
	_assert(main_node.hud._economy_panel._prosp_factors_vbox.get_child_count() >= 7, "Prosperity Dashboard tab must display all 7 contributing factors")
	main_node.queue_free()


func test_phase3_bandits_defense_and_expeditions() -> void:
	var sim := _new_sim(1337)
	# 1. Procedural desert bandit camps generated safely away from spawn
	_assert(sim.threats.bandit_camps.size() >= 2, "Procedural world must generate desert bandit camps")
	var spawn := sim.world_gen.spawn_cell
	var first_camp_id := -1
	for cid in sim.threats.bandit_camps:
		var camp: Dictionary = sim.threats.bandit_camps[cid]
		var dist := Vector2((camp["cell"] as Vector2i) - spawn).length()
		_assert(dist >= 24.0, "Bandit camp must never spawn inside the starter village (dist=%.1f)" % dist)
		if first_camp_id == -1:
			first_camp_id = int(cid)

	# 2. Military tools appear only when their supply chains are available.
	for bid in [&"guard_post", &"armory", &"watchtower"]:
		_assert(not sim.is_building_unlocked(bid), "No defense tools at start")
	sim.unlocked_techs[&"forestry"] = true
	sim.unlocked_techs[&"village_guard"] = true
	sim.unlocked_techs[&"cartography"] = true
	for bid in [&"guard_post", &"armory", &"watchtower"]:
		_assert(sim.is_building_unlocked(bid), "Defense tool unlocked after research")

	# 3. Zero passive consumption while guards are idle!
	var base := spawn + Vector2i(8, -2)
	_prepare_pad(sim, base, Vector2i(14, 10))
	var gp := sim.place_building(DataRegistry.BUILDING_GUARD_POST, base, false, false, true)
	gp.add_input(DataRegistry.ITEM_WOOD_SHIELD, 5)
	for _i in range(60):
		sim.tick(0.2)
	_assert(gp.get_input_count(DataRegistry.ITEM_WOOD_SHIELD) == 5, "Guard Post MUST NOT consume equipment while idle")

	# 4. Automated guard interception repels raider & consumes 1 equipment unit on real skirmish!
	var rid := sim.threats.spawn_test_raid(first_camp_id, gp.get_world_center(), gp.id, 1.5)
	_assert(rid > 0, "Test raid should spawn")
	# Place raider inside guard post radius to verify immediate automated interception
	sim.threats.bandit_raiders[rid]["world_pos"] = gp.get_world_center() + Vector2(64.0, 0.0)
	sim.tick(0.1)
	_assert(not sim.threats.bandit_raiders.has(rid), "Automated Guard Post must repel raider entering its defense radius")
	_assert(sim.threats.total_raids_repelled == 1, "Repelled raid counter must increment")
	_assert(gp.get_input_count(DataRegistry.ITEM_WOOD_SHIELD) == 4, "Real skirmish must consume exactly 1 equipment unit")

	# 5. Automated Security Expedition from Barracks permanently neutralizes discovered camp!
	sim.unlocked_techs[DataRegistry.TECH_COPPER_PROSPECTING] = true
	var brk := sim.place_building(DataRegistry.BUILDING_BARRACKS, base + Vector2i(4, 0), false, false, true)
	brk.add_input(DataRegistry.ITEM_COPPER_WEAPON, 5)
	sim.threats.bandit_camps[first_camp_id]["discovered"] = true
	_assert(sim.threats.launch_expedition_against_camp(sim, brk.id, first_camp_id), "Barracks with equipment must launch automated expedition")
	_assert(brk.get_input_count(DataRegistry.ITEM_COPPER_WEAPON) == 2, "Expedition must consume 3 weapons")
	# Fast-forward expedition to target camp
	for eid in sim.threats.expeditions:
		sim.threats.expeditions[eid]["world_pos"] = sim.threats.bandit_camps[first_camp_id]["world_pos"]
	sim.tick(0.1)
	_assert(bool(sim.threats.bandit_camps[first_camp_id]["neutralized"]), "Expedition must permanently neutralize bandit camp")
	_assert(sim.threats.total_camps_neutralized == 1, "Neutralized camp counter must increment")

	# 6. Peaceful mode disables raids cleanly!
	sim.prosperity.peaceful_mode = true
	sim.threats.spawn_test_raid(first_camp_id, gp.get_world_center(), gp.id, 1.0)
	sim.tick(0.1)
	_assert(sim.threats.bandit_raiders.is_empty(), "Peaceful mode must clear/suppress all active bandit raids")

	# 7. Save v9 round-trip preserves bandit camps & defense stats!
	var saved_v9 := SaveManager.serialize_simulation(sim)
	_assert(int(saved_v9.get("version", 0)) == SaveManager.SAVE_VERSION, "SaveManager must emit current SAVE_VERSION")
	var rel := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(rel, saved_v9), "Save v9 must reload cleanly")
	_assert(rel.threats.total_raids_repelled == 1 and rel.threats.total_camps_neutralized == 1, "Save v9 must preserve defense stats and camps")


func test_phase4_exploration_pois_tools_and_persistence() -> void:
	var sim := _new_sim(1337)
	_assert(sim.exploration_pois.pois.size() >= 6, "Procedural world must generate Exploration POIs")

	var ruin_id := -1
	var tomb_id := -1
	for pid in sim.exploration_pois.pois:
		var p: Dictionary = sim.exploration_pois.pois[pid]
		if p["kind"] == &"ancient_ruins" and ruin_id == -1:
			ruin_id = int(pid)
		elif p["kind"] == &"forgotten_tomb" and tomb_id == -1:
			tomb_id = int(pid)
	_assert(ruin_id > 0 and tomb_id > 0, "World must include both basic ruins and tool-gated forgotten tombs")

	# 1. Basic ruin can be excavated immediately, spawning physical salvage & revealing fog
	var ruin_cell: Vector2i = sim.exploration_pois.pois[ruin_id]["cell"]
	var res_ruin := sim.exploration_pois.excavate_poi(sim, ruin_id, null)
	_assert(bool(res_ruin["ok"]), "Ancient ruins should excavate cleanly without tools")
	_assert(not sim.get_salvage_pile_at_cell(ruin_cell).is_empty(), "Excavated ruins must drop physical reward salvage pile")
	_assert(sim.exploration_pois.total_excavated == 1, "Excavated counter must increment")

	# 2. Forgotten Tomb MUST refuse excavation without copper_tools / copper_prospecting
	var res_tomb_fail := sim.exploration_pois.excavate_poi(sim, tomb_id, null)
	_assert(not bool(res_tomb_fail["ok"]), "Forgotten tomb must require copper_tools or copper_prospecting")
	sim.unlocked_techs[DataRegistry.TECH_COPPER_PROSPECTING] = true
	var res_tomb_ok := sim.exploration_pois.excavate_poi(sim, tomb_id, null)
	_assert(bool(res_tomb_ok["ok"]), "Forgotten tomb must excavate once copper_prospecting is unlocked")

	# 3. Persistence in SaveManager
	var saved := SaveManager.serialize_simulation(sim)
	var rel := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(rel, saved), "Save with POIs must reload cleanly")
	_assert(rel.exploration_pois.total_excavated == 2 and bool(rel.exploration_pois.pois[ruin_id]["excavated"]), "Save/Load must persist excavated POIs")


func test_phase5_royal_commissions_physical_delivery_and_save() -> void:
	var sim := _new_sim(1337)
	_assert(sim.commissions.available_commissions.size() >= 1, "New game must offer available royal commissions")

	# Place Warehouse + Royal Depot connected by road
	var base := sim.world_gen.spawn_cell + Vector2i(5, 0)
	_prepare_pad(sim, base, Vector2i(12, 6))
	var wh := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, base, false, false, true)
	var depot := sim.place_building(DataRegistry.BUILDING_ROYAL_DEPOT, base + Vector2i(5, 0), false, false, true)
	_assert(wh != null and depot != null, "Warehouse and Royal Depot must place cleanly")
	_connect_buildings_road(sim, wh, depot)

	# Accept first available commission and force a simple brick demand to test physical worker delivery
	var first_id := int(sim.commissions.available_commissions[0]["id"])
	_assert(sim.commissions.accept_commission(sim, first_id), "Accepting royal commission must succeed")
	var active_c: Dictionary = sim.commissions.active_commissions[0]
	active_c["req"] = {DataRegistry.ITEM_BRICK: 6}
	active_c["delivered"] = {DataRegistry.ITEM_BRICK: 0}
	sim.commissions.sync_royal_depots(sim)
	_assert(depot.logistics.allowed_items.has(DataRegistry.ITEM_BRICK), "Royal Depot must auto-configure IMPORT_ONLY filter for active commission")

	# Stock bricks in Warehouse and let workers physically haul them to Royal Depot
	wh.add_input(DataRegistry.ITEM_BRICK, 10)
	var prosp_before := sim.prosperity.trade_prosperity_bonus
	for _i in range(600):
		sim.tick(0.2)
		if sim.commissions.total_completed >= 1:
			break
	_assert(sim.commissions.total_completed == 1, "Physical worker deliveries to Royal Depot must complete the commission")
	_assert(sim.prosperity.trade_prosperity_bonus > prosp_before, "Completed royal commission must boost trade_prosperity_bonus")
	_assert(not sim.get_salvage_pile_at_cell(depot.origin).is_empty(), "Completed commission must drop physical reward at Royal Depot")

	# Save/Load persistence
	var saved := SaveManager.serialize_simulation(sim)
	var rel := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(rel, saved), "Save with royal commissions must reload cleanly")
	_assert(rel.commissions.total_completed == 1, "Reloaded simulation must preserve completed royal commission count")


func test_phase6_nile_floods_irrigation_sandstorms_and_save() -> void:
	var sim := _new_sim(1337)
	_assert(sim.environment.current_season == sim.environment.Season.RISING, "New game should start in RISING season")

	var base := sim.world_gen.spawn_cell + Vector2i(6, 0)
	_prepare_pad(sim, base, Vector2i(10, 6))
	sim.grid.set_terrain(base + Vector2i(-1, 0), WorldGrid.TERRAIN_WATER)
	var wf := sim.place_building(DataRegistry.BUILDING_WHEAT_FIELD, base, false, false, true)
	_assert(wf != null, "Wheat field should place for environment test")

	# 1. Season progression RISING -> FLOOD -> RECEDING -> DRY
	sim.environment.season_duration_sec = 10.0
	sim.environment.tick(sim, 10.5)
	_assert(sim.environment.current_season == sim.environment.Season.FLOOD, "Season must advance to FLOOD")
	var flood_mult := sim.environment.get_building_environment_multiplier(sim, wf)
	_assert(flood_mult > 1.3, "Nile flood must boost agricultural productivity (got %.2f)" % flood_mult)

	sim.environment.tick(sim, 10.5)
	_assert(sim.environment.current_season == sim.environment.Season.RECEDING, "Season must advance to RECEDING")
	sim.environment.tick(sim, 10.5)
	_assert(sim.environment.current_season == sim.environment.Season.DRY, "Season must advance to DRY")
	var dry_mult := sim.environment.get_building_environment_multiplier(sim, wf)
	_assert(dry_mult < 1.0, "Dry season without irrigation canal should reduce agri multiplier")

	# 2. Irrigation canal boosts dry season fertility
	var canal := sim.place_building(DataRegistry.BUILDING_IRRIGATION_CANAL, base + Vector2i(3, 0), false, false, true)
	_assert(canal != null, "Irrigation canal should place")
	var dry_irrigated_mult := sim.environment.get_building_environment_multiplier(sim, wf)
	_assert(dry_irrigated_mult > 1.05, "Irrigation canal must restore and boost dry-season fertility (got %.2f)" % dry_irrigated_mult)

	# 3. Sandstorm slows unprotected workers, Dike mitigates it
	sim.environment.active_event = sim.environment.EventKind.SANDSTORM
	sim.environment.event_timer = 30.0
	var spd_unprot := sim.environment.get_worker_speed_multiplier(sim, base)
	var dike := sim.place_building(DataRegistry.BUILDING_FLOOD_DIKE, base + Vector2i(3, 2), false, false, true)
	_assert(dike != null, "Flood dike should place")
	var spd_prot := sim.environment.get_worker_speed_multiplier(sim, base)
	_assert(spd_prot > spd_unprot, "Flood dike must mitigate sandstorm slowdown (%.2f vs %.2f)" % [spd_prot, spd_unprot])

	# 4. Save/Load persistence
	var saved := SaveManager.serialize_simulation(sim)
	var rel := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(rel, saved), "Save with environment state must reload cleanly")
	_assert(rel.environment.current_season == sim.environment.Season.DRY and rel.environment.active_event == sim.environment.EventKind.SANDSTORM, "Reloaded simulation must preserve Nile season and active weather event")


func test_phase7_river_ports_boats_multimodal_and_save() -> void:
	for kind in RiverLogisticsSystem.BOAT_DEFS:
		var sprite: Texture2D = AssetLibrary.BOAT_SPRITES.get(kind)
		_assert(sprite != null and sprite.resource_path.ends_with("/nile_%s.png" % kind), "Missing boat sprite: %s" % kind)
		_assert(WorldRenderer.BOAT_LENGTHS.has(kind), "Missing boat length: %s" % kind)
	var sim := _new_sim(1337)
	sim.unlocked_techs[&"carpentry"] = true
	sim.unlocked_techs[&"shipbuilding"] = true

	var base := sim.world_gen.spawn_cell + Vector2i(6, -6)
	_prepare_pad(sim, base, Vector2i(14, 16))
	# Create a Nile waterway strip along x = base.x + 3
	for y in range(16):
		sim.grid.set_terrain(base + Vector2i(3, y), WorldGrid.TERRAIN_WATER)
	var port_a := sim.place_building(DataRegistry.BUILDING_RIVER_PORT, base + Vector2i(4, 1), false, false, true)
	var port_b := sim.place_building(DataRegistry.BUILDING_RIVER_PORT, base + Vector2i(4, 10), false, false, true)
	_assert(port_a != null and port_b != null, "Two River Ports must place adjacent to Nile water")

	# Create a river shipping route from port_a to port_b for bricks
	var rid := sim.river_logistics.create_route(sim, port_a.id, port_b.id, [DataRegistry.ITEM_BRICK], 5)
	_assert(rid > 0, "River shipping route must be created cleanly")

	# Building a skiff must require physical planks + rope
	_assert(sim.river_logistics.build_boat(sim, port_a.id, &"skiff", rid) == -1, "Building a skiff without materials must fail")
	port_a.add_input(&"planks", 10)
	port_a.add_input(&"rope", 4)
	var bid := sim.river_logistics.build_boat(sim, port_a.id, &"skiff", rid)
	_assert(bid > 0, "Building a skiff with physical planks & rope must succeed")
	_assert(port_a.get_input_count(&"planks") == 0 and port_a.get_input_count(&"rope") == 0, "Boat construction must consume physical planks & rope")

	# Load 15 bricks in Port A -> boat loads, sails down the Nile, and unloads into Port B
	port_a.add_input(DataRegistry.ITEM_BRICK, 15)
	for _i in range(400):
		sim.tick(0.1)
		if port_b.get_input_count(DataRegistry.ITEM_BRICK) >= 15:
			break
	_assert(port_b.get_input_count(DataRegistry.ITEM_BRICK) >= 15 and sim.river_logistics.total_cargo_shipped >= 15, "River boat must physically ship 15 bricks from Port A to Port B")

	# Save/Load persistence
	var saved := SaveManager.serialize_simulation(sim)
	var rel := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(rel, saved), "Save with river logistics must reload cleanly")
	_assert(rel.river_logistics.routes.size() == 1 and rel.river_logistics.boats.size() == 1 and rel.river_logistics.total_cargo_shipped >= 15, "Reloaded simulation must preserve river routes, boats, and shipped cargo stats")


func test_phase8_external_trade_contracts_thresholds_and_save() -> void:
	var sim := _new_sim(1337)
	sim.unlocked_techs[DataRegistry.TECH_LOGISTICS] = true

	var base := sim.world_gen.spawn_cell + Vector2i(6, 0)
	_prepare_pad(sim, base, Vector2i(8, 6))
	var post := sim.place_building(DataRegistry.BUILDING_TRADING_POST, base, false, false, true)
	_assert(post != null, "Trading Post must place cleanly")

	# Contract: Nubia (15 bricks -> 8 raw_wood), min_export_reserve = 10, max_import_cap = 20
	var cid := sim.trade.create_contract(sim, post.id, &"nubia_wood", 10, 20)
	_assert(cid > 0, "Automated trade contract must be created")

	# With only 20 bricks (reserve 10 -> only 10 exportable < 15), exchange must NOT execute
	post.add_input(DataRegistry.ITEM_BRICK, 20)
	sim.trade.tick(sim, 60.0)
	_assert(sim.trade.total_exchanges == 0 and post.get_input_count(&"raw_wood") == 0, "Trade contract must respect min_export_reserve threshold")

	# Add 10 more bricks (30 total -> 20 exportable >= 15) -> exchange executes physically
	post.add_input(DataRegistry.ITEM_BRICK, 10)
	var prosp_before := sim.prosperity.trade_prosperity_bonus
	sim.trade.tick(sim, 50.0)
	_assert(sim.trade.total_exchanges == 1 and post.get_input_count(DataRegistry.ITEM_BRICK) == 15 and post.get_input_count(&"raw_wood") == 8, "Trade contract must physically exchange 15 bricks for 8 raw_wood")
	_assert(sim.prosperity.trade_prosperity_bonus > prosp_before, "Completed external trade must feed trade_prosperity_bonus")

	# Save/Load persistence
	var saved := SaveManager.serialize_simulation(sim)
	var rel := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(rel, saved), "Save with trade contracts must reload cleanly")
	_assert(rel.trade.contracts.size() == 1 and rel.trade.total_exchanges == 1, "Reloaded simulation must preserve external trade contracts and exchange count")


func test_phase9_regional_districts_networks_and_save() -> void:
	var sim := _new_sim(1337)
	# Build a distant scientific outpost in another sector
	var outpost_cell := sim.world_gen.spawn_cell + Vector2i(36, 0)
	sim.world_gen.ensure_chunks_in_radius(outpost_cell, 16.0, sim.grid)
	sim.sector_manager.reveal_circle(outpost_cell, 14.0)
	_prepare_pad(sim, outpost_cell, Vector2i(10, 6))
	var lab1 := sim.place_building(DataRegistry.BUILDING_HOUSE_OF_LIFE, outpost_cell, false, false, true)
	var lab2 := sim.place_building(DataRegistry.BUILDING_HOUSE_OF_LIFE, outpost_cell + Vector2i(4, 0), false, false, true)
	_assert(lab1 != null and lab2 != null, "Distant scientific outpost should place cleanly")

	var out_sec := sim.sector_manager.cell_to_sector(outpost_cell)
	sim.regions.set_region_name(out_sec, "Cité d'Héliopolis")
	var regs := sim.regions.analyze_regions(sim)
	_assert(regs.size() >= 2, "Empire with capital + distant outpost must report >= 2 industrial regions")
	var found_heliopolis := false
	for r in regs:
		if str(r["name_fr"]) == "Cité d'Héliopolis":
			found_heliopolis = true
			_assert(str(r["specialization_fr"]) == "Centre scientifique", "Outpost with 2 Maisons de Vie must classify as Centre scientifique")
	_assert(found_heliopolis, "Custom region name must appear in regional analysis")

	# Save/Load persistence
	var saved := SaveManager.serialize_simulation(sim)
	var rel := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(rel, saved), "Save with regional districts must reload cleanly")
	_assert(rel.regions.get_region_name(rel, out_sec) == "Cité d'Héliopolis", "Reloaded simulation must preserve custom region names")


func test_phase10_monumental_scale_endgame_and_multi_delivery() -> void:
	var sim := _new_sim(1337)
	sim.unlocked_techs[DataRegistry.TECH_IMPERIAL_ADMIN] = true
	sim.unlocked_techs[DataRegistry.TECH_GREAT_PYRAMID] = true

	var base := sim.world_gen.spawn_cell + Vector2i(10, -8)
	_prepare_pad(sim, base, Vector2i(14, 12))
	var temple := sim.place_building(DataRegistry.BUILDING_SOLAR_TEMPLE, base, false, false, true)
	_assert(temple != null and temple.occupied_cells.size() == 25, "Grand Temple de Rê must have a monumental 5x5 (25-cell) footprint")
	_assert(sim.get_monument_building().data.id == DataRegistry.BUILDING_MASTABA, "Regional endgame monuments must not hijack main Pyramid chain")

	# Deliver stage 1 materials physically to Solar Temple -> advances to stage 1
	var stage0 := temple.get_current_tier_requirements()
	for k in stage0:
		sim.transfer_manual_item_to_building(temple.id, StringName(k), int(stage0[k]))
	_assert(temple.tier == 1, "Solar Temple must advance to tier 1 upon receiving all stage 1 materials (got %d)" % temple.tier)

	# Save/Load preserves regional endgame monument state
	var saved := SaveManager.serialize_simulation(sim)
	var rel := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(rel, saved), "Save with 5x5 endgame monument must reload cleanly")
	var rel_temple: BuildingInstance = rel.buildings[temple.id]
	_assert(rel_temple != null and rel_temple.tier == 1 and rel_temple.occupied_cells.size() == 25, "Reloaded endgame monument must preserve tier and 5x5 footprint")


func test_phase11_game_modes_peaceful_hard_and_save() -> void:
	var ModeCfg := preload("res://scripts/data/game_mode_config.gd")

	# 1. Peaceful mode disables threats, grants 100% demolition refund, 0 citizen penalty, and 0.85x tech costs
	var sim_p := _new_sim(1337)
	var p_cfg := ModeCfg.new()
	p_cfg.apply_preset(ModeCfg.PRESET_PEACEFUL)
	sim_p.apply_game_mode(p_cfg.to_dict())
	_assert(sim_p.prosperity.peaceful_mode and sim_p.prosperity.threat_level == 0.0, "Peaceful mode must disable threats completely")
	_assert(sim_p.balance.bandit_camp_count == 0 and is_equal_approx(sim_p.environment.flood_severity, 0.75), "Peaceful mode must set 0 bandit camps and mild flood severity")
	_assert(is_equal_approx(sim_p.balance.finished_building_recovery_ratio, 1.0), "Peaceful mode must grant 100% demolition refund")
	_assert(sim_p.citizen_needs.max_penalty_override <= 0.001, "Peaceful mode must apply 0 citizen need penalty")
	_assert(int(sim_p.shared_warehouse_pool.get(DataRegistry.ITEM_BRICK, 0)) == 120, "Peaceful mode must start with 120 bricks")

	# 2. Hard mode scales threats, flood severity, deposit reserves, tech costs (1.25x), citizen pressure & starting bricks (60, anti-softlock!)
	var sim_h := _new_sim(1337)
	var h_cfg := ModeCfg.new()
	h_cfg.apply_preset(ModeCfg.PRESET_HARD)
	sim_h.apply_game_mode(h_cfg.to_dict())
	_assert(not sim_h.prosperity.peaceful_mode and is_equal_approx(sim_h.environment.flood_severity, 1.35), "Hard mode must enable threats and increase flood severity to 1.35")
	_assert(sim_h.balance.bandit_camp_count > 6 and sim_h.balance.get_deposit_tile_reserve(DataRegistry.ITEM_CLAY) < 220, "Hard mode must scale up bandit camps and reduce deposit reserves")
	_assert(int(sim_h.shared_warehouse_pool.get(DataRegistry.ITEM_BRICK, 0)) == 60, "Hard mode must start with 60 bricks (safe above softlock floor)")
	_assert(is_equal_approx(sim_h.balance.finished_building_recovery_ratio, 0.50) and is_equal_approx(sim_h.balance.foundation_cancel_recovery_ratio, 1.0), "Hard mode must refund 50% finished buildings and 100% unbuilt foundations")
	var base_masonry := int(sim_h.registry.get_tech(&"masonry").cost.get(&"science_tablet", 10))
	var hard_masonry := int(sim_h.get_scaled_tech_cost(&"masonry").get(&"science_tablet", 0))
	_assert(hard_masonry > base_masonry, "Hard mode must actively scale tech research costs by 1.25x (base=%d, hard=%d)" % [base_masonry, hard_masonry])

	# 2b. Fair first-raid warning grace window: when threat activates, player gets 2-3 min warning with 0 immediate raids!
	sim_h.prosperity.prosperity_score = 220.0
	sim_h.prosperity.threat_level = 15.0
	sim_h.threats.tick(1.5, sim_h)
	_assert(sim_h.threats.first_raid_warned and sim_h.threats.first_raid_grace_remaining >= 110.0, "Crossing threat threshold must trigger ~2min Hard mode warning grace window")
	_assert(sim_h.threats.bandit_raiders.is_empty(), "No bandit raid may spawn immediately during the warning grace window")

	# 3. Save/Load persistence of custom game mode & first-raid grace state
	var saved := SaveManager.serialize_simulation(sim_h)
	var rel := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(rel, saved), "Save with Hard game mode must reload cleanly")
	_assert(rel.game_mode.preset_id == ModeCfg.PRESET_HARD and is_equal_approx(rel.environment.flood_severity, 1.35), "Reloaded simulation must preserve Hard game mode settings")
	_assert(rel.threats.first_raid_warned and rel.threats.first_raid_grace_remaining >= 110.0, "Reloaded simulation must preserve active first-raid grace window")


func test_phases12_to_15_long_run_notifications_and_benchmarks() -> void:
	# 1. Phase 12: Intelligent NotificationManager prioritization, grouping & auto-resolution
	var sim := _new_sim(1337)
	sim.notifications.push(&"env", "Saison du Nil", 0, Vector2.ZERO, 1.0)
	sim.notifications.push(&"raid", "Pillards repérés", 2, Vector2(100, 100), 2.0)
	sim.notifications.push(&"raid", "Pillards repérés (2)", 2, Vector2(120, 120), 3.0)
	_assert(sim.notifications.active.size() == 2, "Duplicate group_key notifications must be grouped instead of spamming")
	_assert(sim.notifications.active[0]["group_key"] == &"raid" and int(sim.notifications.active[0]["count"]) == 2, "CRITICAL notification must sort first with grouped count=2")
	sim.notifications.resolve_group(&"raid")
	_assert(sim.notifications.active.size() == 1, "Resolving a group must automatically clear the notification")

	# 2. Phases 13-15: Long-run multi-system integration + 500-building full-stack benchmark
	var bsim := _new_sim(1337)
	bsim.unlocked_techs[DataRegistry.TECH_MASONRY] = true
	bsim.unlocked_techs[DataRegistry.TECH_LOGISTICS] = true
	bsim.unlocked_techs[DataRegistry.TECH_SITE_PLANNING] = true
	var start_c := bsim.world_gen.spawn_cell + Vector2i(8, -20)
	bsim.world_gen.ensure_chunks_in_radius(start_c + Vector2i(30, 30), 65.0, bsim.grid)
	bsim.sector_manager.reveal_circle(start_c + Vector2i(30, 30), 65.0)
	var placed := 0
	for gy in range(25):
		for gx in range(20):
			var c := start_c + Vector2i(gx * 3, gy * 3)
			if not bsim.grid.is_in_bounds(c) or not bsim.grid.is_in_bounds(c + Vector2i(2, 2)):
				continue
			for dy in range(2):
				for dx in range(2):
					var dc := c + Vector2i(dx, dy)
					bsim.grid.set_terrain(dc, WorldGrid.TERRAIN_SAND)
					bsim.grid.set_deposit(dc, &"")
					if bsim.grid.has_decor(dc):
						bsim.grid.remove_decor(dc)
			var b_id := DataRegistry.BUILDING_BRICK_WORKSHOP if (placed % 4 != 0) else DataRegistry.BUILDING_WORKER_HUT
			var inst := bsim.place_building(b_id, c, false, false, true)
			if inst != null:
				placed += 1
			if placed >= 300:
				break
		if placed >= 300:
			break
	_assert(placed >= 250, "Full-stack benchmark must place >= 250 active buildings (placed %d)" % placed)
	var t0 := Time.get_ticks_usec()
	for _i in range(40):
		bsim.tick(0.05)
	var elapsed_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	var avg_ms := elapsed_ms / 40.0
	print("PERF_FULL_STACK_%d_BLD: avg_tick=%.2f ms (40 ticks total=%.1f ms)" % [bsim.buildings.size(), avg_ms, elapsed_ms])
	_assert(avg_ms < 25.0, "Full-stack 11-system simulation tick at %d buildings must stay well under 25ms (got %.2f ms)" % [bsim.buildings.size(), avg_ms])

	# Full-stack Save/Load integrity check across all 11 subsystems
	var saved := SaveManager.serialize_simulation(bsim)
	var rel := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(rel, saved), "Full-stack 300-building save must reload cleanly")
	_assert(rel.buildings.size() == bsim.buildings.size(), "Reloaded full-stack world must preserve exact building count")


func test_building_relocation_preserves_state_and_blocks_monuments() -> void:
	var sim := _new_sim(1337)
	var mastaba := sim.get_monument_building()
	_assert(mastaba != null, "Mastaba must exist")

	# 1. Main monuments (Mastaba, Solar Temple, etc.) MUST NOT be relocatable
	var mon_chk := sim.can_relocate_building(mastaba.id, mastaba.origin + Vector2i(4, 0))
	_assert(not bool(mon_chk["ok"]), "Main Monument (Mastaba) must refuse relocation")

	# 2. Player-built workshop CAN be relocated (including 1-tile overlapping nudge!) preserving stocks, priority & routes
	var base := mastaba.origin + Vector2i(6, 0)
	_prepare_pad(sim, base, Vector2i(14, 8))
	var ws := sim.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, base, false, false, true)
	var wh := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, base + Vector2i(6, 0), false, false, true)
	_assert(ws != null and wh != null, "Workshop and Warehouse must place cleanly")
	ws.add_input(DataRegistry.ITEM_CLAY, 7)
	ws.add_output(DataRegistry.ITEM_BRICK, 5)
	sim.set_building_priority(ws.id, BuildingInstance.Priority.HIGH)
	var route_res := sim.create_logistics_route(ws.id, wh.id, [DataRegistry.ITEM_BRICK])
	var route_obj: Variant = route_res.get("route", null)
	var route_id := int(route_obj.id) if route_obj != null else -1
	_assert(bool(route_res.get("ok", false)) and route_id > 0, "Logistics route from workshop must be created")

	# Nudge workshop by 1 tile right (overlaps its own old footprint!)
	var nudge_origin := base + Vector2i(1, 0)
	_assert(sim.relocate_building(ws.id, nudge_origin), "Relocating workshop by 1 tile (overlapping own old cells) must succeed")
	_assert(ws.origin == nudge_origin, "Workshop origin must update to new cell")
	_assert(sim.grid.get_building_id_at(base) == -1 and sim.grid.get_building_id_at(nudge_origin) == ws.id, "Old cells must be vacated and new cells occupied")
	_assert(ws.get_input_count(DataRegistry.ITEM_CLAY) == 7 and ws.get_output_count(DataRegistry.ITEM_BRICK) == 5, "Relocation must preserve internal input & output stocks")
	_assert(ws.priority == BuildingInstance.Priority.HIGH and sim.logistics_routes.has(route_id), "Relocation must preserve priority and logistics routes")

	# 3. Under-construction foundation MUST NOT be relocatable
	var fnd := sim.place_building(DataRegistry.BUILDING_WORKER_HUT, base + Vector2i(0, 4), false, true)
	_assert(fnd != null and fnd.is_under_construction, "Foundation should place")
	_assert(not sim.relocate_building(fnd.id, base + Vector2i(3, 4)), "Under-construction foundation must refuse relocation")

	# 4. Deposit rules must be enforced during relocation (clay extractor cannot move to bare sand)
	sim.sector_manager.reveal_circle(base + Vector2i(10, 4), 4.0)
	sim.grid.set_deposit(base + Vector2i(9, 4), DataRegistry.ITEM_CLAY, 200)
	var ext := sim.place_building(DataRegistry.BUILDING_CLAY_EXTRACTOR, base + Vector2i(10, 4), false, false, true)
	_assert(ext != null, "Clay extractor must place on clay deposit")
	if ext != null:
		_assert(not sim.relocate_building(ext.id, base + Vector2i(0, 2)), "Clay extractor must not relocate onto bare sand without clay")

	# 5. Save/Load persists relocated building cleanly
	var saved := SaveManager.serialize_simulation(sim)
	var rel := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(rel, saved), "Save after relocation must reload cleanly")
	_assert(rel.buildings[ws.id].origin == nudge_origin and rel.buildings[ws.id].get_output_count(DataRegistry.ITEM_BRICK) == 5, "Reloaded world must preserve relocated coordinates and stocks")

	# 6. Live Main scene UI relocation flow (guards against invalid HudController method calls!)
	var main_scene: Main = preload("res://scenes/main.tscn").instantiate() as Main
	root.add_child(main_scene)
	await process_frame
	var m_base := main_scene.simulation.world_gen.mastaba_origin + Vector2i(6, 0)
	_prepare_pad(main_scene.simulation, m_base, Vector2i(8, 6))
	var m_ws := main_scene.simulation.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, m_base, false, false, true)
	_assert(m_ws != null, "Live Main workshop must place")
	main_scene.select_building(m_ws.id)
	main_scene._on_building_relocate_requested(m_ws.id)
	_assert(main_scene._active_tool == HudController.TOOL_RELOCATE and main_scene._relocating_building_id == m_ws.id, "Live relocate request must enter TOOL_RELOCATE cleanly")
	main_scene._apply_primary_tool_at(m_base + Vector2i(1, 0))
	_assert(m_ws.origin == m_base + Vector2i(1, 0) and main_scene._active_tool == HudController.TOOL_SELECT, "Live left-click must relocate building and return to TOOL_SELECT")
	main_scene.queue_free()
	await process_frame


func test_player_squeak_through_corner_slide_and_foundations() -> void:
	var sim := _new_sim(1337)
	var player_scene: PackedScene = load("res://scenes/player.tscn")
	var player: PlayerController = player_scene.instantiate() as PlayerController
	root.add_child(player)
	player.bind_simulation(sim)

	var base := sim.get_monument_building().origin + Vector2i(6, 0)
	_prepare_pad(sim, base, Vector2i(10, 8))
	# Place TWO finished 2x2 workshops directly touching side-by-side (zero empty tile between them!)
	var ws_left := sim.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, base, false, false, true)
	var ws_right := sim.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, base + Vector2i(2, 0), false, false, true)
	_assert(ws_left != null and ws_right != null, "Two adjacent workshops must place side-by-side")

	# 1. Squeak Through: player can walk straight down the seam between the two touching workshops!
	var seam_x := float((base.x + 2) * WorldGrid.TILE_SIZE)
	var seam_y := float((base.y + 1) * WorldGrid.TILE_SIZE)
	_assert(not player._is_position_blocked(Vector2(seam_x, seam_y)), "Squeak Through must allow player to pass between two adjacent workshops")

	# 2. Solid core of a finished building still blocks the player!
	_assert(player._is_position_blocked(ws_left.get_world_center()), "Center of finished workshop must remain solid")

	# 3. Under-construction foundation is completely passable!
	var fnd := sim.place_building(DataRegistry.BUILDING_WORKER_HUT, base + Vector2i(0, 3), false, true)
	_assert(fnd != null and fnd.is_under_construction, "Foundation must place under construction")
	_assert(not player._is_position_blocked(fnd.get_world_center()), "Under-construction foundation must be freely walkable")

	# 4. Small decor (scrub/ruins) is passable, while Nile water remains strictly solid!
	var scrub_c := base + Vector2i(4, 3)
	sim.grid.set_decor(scrub_c, &"scrub")
	_assert(not player._is_position_blocked(sim.grid.cell_to_world_center(scrub_c)), "Small scrub decor must be walkable")
	var water_c := base + Vector2i(5, 3)
	sim.grid.set_terrain(water_c, WorldGrid.TERRAIN_WATER)
	_assert(player._is_position_blocked(sim.grid.cell_to_world_center(water_c)), "Nile water must remain strictly impassable")

	# 5. Corner sliding: moving down slightly off-center from the seam slides smoothly toward seam_x!
	player.global_position = Vector2(seam_x - 8.0, float(base.y * WorldGrid.TILE_SIZE) - 12.0)
	var start_x := player.global_position.x
	player._move_axis(Vector2(0.0, 24.0))
	_assert(player.global_position.x > start_x, "Corner sliding must nudge off-center player smoothly toward the gap between buildings")

	player.queue_free()
	await process_frame


func test_resource_codex_wiki_navigation() -> void:
	var sim := _new_sim(1337)
	var panel := preload("res://scripts/ui/resource_inventory_panel.gd").new()
	root.add_child(panel)
	panel.bind(sim, sim.registry, Callable())
	await process_frame

	# 1. Open Brick resource wiki page
	panel.open_item_wiki(DataRegistry.ITEM_BRICK)
	_assert(panel._wiki_panel.visible and panel._current_wiki_entry["kind"] == &"item" and panel._current_wiki_entry["id"] == DataRegistry.ITEM_BRICK, "Opening Brick wiki must show item detail pane")
	_assert(panel._wiki_content_vbox.get_child_count() >= 6, "Brick wiki page must populate production, usage, construction, and monument sections")

	# 2. Navigate to Brick Workshop building wiki page -> history should allow Back!
	panel.open_building_wiki(DataRegistry.BUILDING_BRICK_WORKSHOP)
	_assert(panel._current_wiki_entry["kind"] == &"building" and panel._current_wiki_entry["id"] == DataRegistry.BUILDING_BRICK_WORKSHOP, "Clicking building link must navigate to Building Codex page")
	_assert(panel._wiki_history.size() == 1 and not panel._wiki_back_btn.disabled, "Wiki navigation must record history and enable Back button")

	# 3. Navigate Back -> returns to Brick resource page cleanly
	_assert(panel.navigate_wiki_back(), "Navigating Back in Codex must succeed")
	_assert(panel._current_wiki_entry["kind"] == &"item" and panel._current_wiki_entry["id"] == DataRegistry.ITEM_BRICK, "Back navigation must restore previous Brick resource page")

	panel.queue_free()
	await process_frame


func test_nearest_consumer_and_port_trade_inspector() -> void:
	# 1. Anti-starvation fair balancing: a closer Brick Workshop must NOT starve a farther Tablet Workshop for Clay!
	var sim := _new_sim(1337)
	sim.unlocked_techs[DataRegistry.TECH_LOGISTICS] = true
	var base := sim.world_gen.mastaba_origin + Vector2i(6, -6)
	sim.sector_manager.reveal_circle(base + Vector2i(8, 2), 14.0)
	_prepare_pad(sim, base, Vector2i(18, 8))
	var wh := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, base, false, false, true)
	var ws_near := sim.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, base + Vector2i(4, 0), false, false, true)
	var ws_far := sim.place_building(DataRegistry.BUILDING_TABLET_WORKSHOP, base + Vector2i(11, 0), false, false, true)
	_assert(wh != null and ws_near != null and ws_far != null, "Warehouse, near Brick Workshop, and far Tablet Workshop must place")
	# Straight horizontal road at y=2 touching wh (x=0..1,y=1), ws_near (x=4..5,y=1), and ws_far (x=11..12,y=1)
	_place_road_line(sim, base + Vector2i(0, 2), base + Vector2i(12, 2), WorldGrid.ROAD_DIRT, false)
	sim.tick(0.05)
	_assert(wh.road_connected and ws_near.road_connected and ws_far.road_connected, "All three test buildings must be road-connected")

	# Give warehouse 6 clay (and no water/scrolls so both workshops keep their clay in input buffers)
	wh.add_input(DataRegistry.ITEM_CLAY, 6)
	for _i in range(400):
		sim.tick(0.1)
		if wh.get_input_count(DataRegistry.ITEM_CLAY) == 0 and sim.workers.is_empty():
			break
	_assert(ws_near.get_input_count(DataRegistry.ITEM_CLAY) == 4 and ws_far.get_input_count(DataRegistry.ITEM_CLAY) == 2,
		"After one recipe each, the nearest workshop should receive the remaining clay (near %d, far %d)" % [
			ws_near.get_input_count(DataRegistry.ITEM_CLAY),
			ws_far.get_input_count(DataRegistry.ITEM_CLAY),
		])

	# 2. River Port & Trading Post Inspector controls populate cleanly in live Main scene
	var main_s: Main = preload("res://scenes/main.tscn").instantiate() as Main
	root.add_child(main_s)
	await process_frame
	main_s.simulation.unlocked_techs[&"carpentry"] = true
	main_s.simulation.unlocked_techs[DataRegistry.TECH_LOGISTICS] = true
	var mbase := main_s.simulation.world_gen.mastaba_origin + Vector2i(6, -6)
	_prepare_pad(main_s.simulation, mbase, Vector2i(14, 12))
	for y in range(10):
		main_s.simulation.grid.set_terrain(mbase + Vector2i(3, y), WorldGrid.TERRAIN_WATER)
	var p1 := main_s.simulation.place_building(DataRegistry.BUILDING_RIVER_PORT, mbase + Vector2i(4, 0), false, false, true)
	var p2 := main_s.simulation.place_building(DataRegistry.BUILDING_RIVER_PORT, mbase + Vector2i(4, 6), false, false, true)
	var tp := main_s.simulation.place_building(DataRegistry.BUILDING_TRADING_POST, mbase + Vector2i(8, 0), false, false, true)
	_assert(p1 != null and p2 != null and tp != null, "River Ports and Trading Post must place in Main scene")
	main_s.select_building(p1.id)
	_assert(main_s.hud._insp_special_vbox.visible and main_s.hud._insp_special_vbox.get_child_count() >= 2, "River Port inspector must display river route controls")
	main_s.select_building(tp.id)
	_assert(main_s.hud._insp_special_vbox.visible and main_s.hud._insp_special_vbox.get_child_count() >= 2, "Trading Post inspector must display trade contract controls")
	main_s.queue_free()
	await process_frame


func test_hud_season_milestone_and_notifications() -> void:
	var main_s: Main = preload("res://scenes/main.tscn").instantiate() as Main
	root.add_child(main_s)
	await process_frame

	# 1. Minimap calendar displays current season & updates on Flood
	main_s.simulation.environment.current_season = main_s.simulation.environment.Season.FLOOD
	main_s.simulation.notifications.push(&"test_warn", "Crue imminente", 1, Vector2(128, 128), 10.0)
	main_s.hud.refresh_economy_and_locks()
	await process_frame
	_assert(main_s.minimap._calendar.text.contains("Crue"), "Minimap calendar must reflect current Nile Flood season")
	_assert(main_s.hud._ind_milestone_panel.visible and main_s.hud._ind_milestone_label.text.contains("Scribe"), "HUD milestone card must show next optional industrial milestone")
	_assert(main_s.hud._notif_bell_btn.text.contains("1"), "HUD notification bell must show active notification count")

	var guide_toggle := main_s.hud._ind_milestone_panel.find_child("GuideToggle", true, false) as Button
	for control: Button in [guide_toggle, main_s.hud._monument_collapse_btn]:
		_assert(control.icon == KemetTheme.FOLD_ICON and control.text.is_empty(), "Graphical collapse control")
		control.pressed.emit()
		_assert(control.icon == KemetTheme.UNFOLD_ICON, "Folded tracker offers expansion")
	await create_timer(0.25).timeout
	_assert(not main_s.hud._guide_body.visible and not main_s.hud._monument_body.visible, "Tracker details collapse")
	_assert(main_s.hud._guide_bar.is_visible_in_tree() and main_s.hud._top_progress_bar.is_visible_in_tree(), "Collapsed trackers retain progress")
	guide_toggle.pressed.emit()
	main_s.hud._monument_collapse_btn.pressed.emit()
	main_s.hud._notif_bell_btn.pressed.emit()
	_assert(main_s.hud._notif_panel.visible and main_s.hud._notif_list_vbox.get_child_count() == 1, "Clicking notification bell must open grouped dropdown")

	main_s.set_simulation_speed(0.0)
	var frozen := main_s.simulation.sim_time
	main_s.hud.update_player_inventory({&"brick": 24}, 30)
	main_s.hud.update_player_inventory({&"brick": 18}, 30)
	main_s.hud._pocket_toggle_btn.pressed.emit()
	await process_frame
	await process_frame
	await create_timer(0.25).timeout
	_assert(main_s.simulation.sim_time == frozen, "UI transitions leave paused simulation frozen")
	_assert(main_s.hud._pocket_gauge.value == 18 and main_s.hud._pocket_gauge.max_value == 30, "Satchel gauge reflects carried goods")
	_assert(main_s.hud._pocket_popover.visible and not main_s.hud._pocket_popover.get_global_rect().intersects(main_s.hud._ind_milestone_panel.get_global_rect()), "Bag opens clear of guide")
	main_s.set_simulation_speed(3.0)
	for control: Button in [guide_toggle, main_s.hud._monument_collapse_btn]:
		control.pressed.emit()
	await create_timer(0.06).timeout
	for control: Button in [guide_toggle, main_s.hud._monument_collapse_btn]:
		control.pressed.emit()
	main_s.hud.show_toast("Premier message")
	main_s.hud.show_toast("Deuxième message")
	await create_timer(0.28).timeout
	_assert(main_s.hud._guide_body.is_visible_in_tree() and main_s.hud._monument_body.is_visible_in_tree(), "Reversing a fold restores both bodies")
	_assert(main_s.hud._milestone_label.text == "Deuxième message" and main_s.hud._milestone_panel.modulate.a == 1.0, "Latest toast wins")
	main_s.queue_free()
	await process_frame


func test_bandits_respect_water_and_building_collisions() -> void:
	var sim := _new_sim(1337)
	var base := sim.get_monument_building().origin + Vector2i(8, -6)
	sim.sector_manager.reveal_circle(base + Vector2i(6, 4), 14.0)
	_prepare_pad(sim, base, Vector2i(14, 10))

	# Build a vertical water barrier from y=1 to y=7 at x=base.x+5 (leaving a land bridge at y=0 and y=8)
	for wy in range(1, 8):
		sim.grid.set_terrain(base + Vector2i(5, wy), WorldGrid.TERRAIN_WATER)
	var target_ws := sim.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, base + Vector2i(1, 3), false, false, true)
	_assert(target_ws != null, "Target workshop must place cleanly")

	# Inject a bandit camp on the opposite side of the water barrier (x=base.x+10, y=4)
	var camp_cell := base + Vector2i(10, 4)
	var cid := 999
	sim.threats.bandit_camps[cid] = {
		"id": cid,
		"cell": camp_cell,
		"world_pos": sim.grid.cell_to_world_center(camp_cell),
		"strength": 1.0,
		"discovered": true,
		"neutralized": false,
		"stolen_goods": {},
	}
	var rid := sim.threats.spawn_test_raid(cid, target_ws.get_world_center(), target_ws.id, 1.0)
	_assert(rid > 0, "Test bandit raid must spawn")

	# Step 120 ticks: verify the raider NEVER steps on water or inside a solid building core!
	var touched_water := false
	for _i in range(120):
		sim.threats.tick(0.1, sim)
		if not sim.threats.bandit_raiders.has(rid):
			break
		var rpos: Vector2 = sim.threats.bandit_raiders[rid]["world_pos"]
		var rcell := sim.grid.world_to_cell(rpos)
		if sim.grid.is_water(rcell):
			touched_water = true
			break
	_assert(not touched_water, "Bandit raiders must NEVER cross water tiles and must pathfind around the Nile")


func test_terrain_clutter_and_clearing() -> void:
	var sim := _new_sim(1337)
	sim.world_gen.ensure_chunks_in_radius(sim.world_gen.spawn_cell, 32.0, sim.grid)
	for cell_k in sim.grid.decor:
		var dk := sim.grid.get_decor_kind(cell_k)
		_assert(dk not in [&"rock", &"palm", &"bones", &"dune_boulder", &"scrub"], "Procedural world must not generate legacy clearable decor kind: %s" % String(dk))

	# Legacy saves containing removed clearable decor entries must skip them cleanly
	var saved := SaveManager.serialize_simulation(sim)
	var test_c := sim.world_gen.spawn_cell + Vector2i(2, 0)
	saved["decor"] = [{"x": test_c.x, "y": test_c.y, "kind": "rock", "variant": 0, "scale": 1.0, "ox": 0.0, "oy": 0.0}]
	var rel := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(rel, saved), "Legacy save with decor must still deserialize cleanly")
	_assert(not rel.grid.has_decor(test_c), "Deserialized legacy save must skip removed clearable decor obstacles")


func test_tree_nursery() -> void:
	var sim := _new_sim()
	var base := sim.world_gen.spawn_cell + Vector2i(6, 0)
	_prepare_pad(sim, base - Vector2i.ONE, Vector2i(10, 6))
	var nursery := sim.place_building(&"tree_nursery", base + Vector2i(5, 0), false, false, true)
	_assert(nursery != null, "Place nursery")
	if nursery == null:
		return
	nursery.add_input(&"water", 4)
	for i in 2:
		sim.tick(0.5)
	_assert(nursery.get_input_count(&"water") == 4, "No camp: conserve water")
	sim.grid.set_deposit(base + Vector2i(2, 0), &"raw_wood", 1, 1)
	var camp := sim.place_building(&"timber_camp", base, false, false, true)
	_assert(camp != null, "Place camp near nursery")
	if camp == null:
		return
	sim.gather_deposit_tile(base + Vector2i(2, 0))
	for i in 4:
		sim.tick(0.5)
	_assert(nursery.get_input_count(&"water") == 0 and sim.grid.saplings.size() == 1, "Planting costs four water")
	if sim.grid.saplings.is_empty():
		return
	var cell: Vector2i = sim.grid.saplings.keys()[0]
	_assert(not sim.grid.can_place_road(cell)["ok"] and sim.gather_deposit_tile(cell) == &"", "Protect young tree")
	var saved := SaveManager.serialize_simulation(sim)
	_assert(SaveManager.deserialize_simulation(sim, saved), "Reload nursery")
	for _i in range(170):
		sim.tick(0.5)
	_assert(sim.grid.saplings.size() == 1 and sim.grid.get_deposit(cell) == &"", "No early harvest or second planting without water")
	for _i in range(24):
		sim.tick(0.5)
	_assert(sim.grid.saplings.is_empty() and sim.grid.get_deposit(cell) == &"raw_wood", "Tree matures after reload")
	_assert(sim.buildings[camp.id].get_output_count(&"raw_wood") > 0, "Depleted camp resumes logging")


func test_timber_groves() -> void:
	var sim := _new_sim()
	var grid := sim.grid
	var camp := sim.registry.get_building(&"timber_camp")
	var starter: Array[Vector2i] = []
	for cell: Vector2i in grid.deposits:
		if grid.get_deposit(cell) == &"raw_wood" and cell.distance_to(sim.world_gen.spawn_cell) <= sim.world_gen_config.starting_reveal_radius:
			starter.append(cell)
	_assert(starter.size() >= 5, "A visible grove must be available at spawn")
	for cell in starter:
		grid.set_deposit(cell, &"")
	var legacy := SaveManager.serialize_simulation(sim)
	legacy["world_gen"].erase("wood_groves")
	_assert(SaveManager.deserialize_simulation(sim, legacy), "Legacy forest migration")
	grid = sim.grid
	for cell in starter:
		_assert(grid.get_deposit(cell) == &"raw_wood", "Legacy save restores starter grove on free land")
	var base := sim.world_gen.spawn_cell + Vector2i(6, 0)
	_prepare_pad(sim, base - Vector2i.ONE, Vector2i(6, 5))
	grid.set_terrain(base + Vector2i.LEFT, WorldGrid.TERRAIN_WATER)
	_assert(not grid.can_place_building(camp, base, 0)["ok"], "Water alone cannot supply timber")
	grid.set_terrain(base + Vector2i.LEFT, WorldGrid.TERRAIN_SAND)
	for x in [2, 3]:
		grid.set_deposit(base + Vector2i(x, 0), &"raw_wood", 2, 2)
	var logger := sim.place_building(&"timber_camp", base, false, false, true)
	sim.sustainable_deposits = false
	_assert(logger != null, "Timber camp on dry land beside a grove")
	if logger == null:
		return
	for i in 200:
		sim.tick(0.25)
	_assert(logger.get_output_count(&"raw_wood") == 4, "Harvest only the connected timber stock")
	_assert(logger.status_flag == BuildingInstance.StatusFlag.DEPLETED, "Timber extraction stops on depletion")


func test_wild_resources() -> void:
	var sim := SimulationEngine.new()
	sim.setup_starting_map(1337)
	sim.sustainable_deposits = false
	var cells := {}
	for cell: Vector2i in sim.grid.deposits:
		if cell.distance_to(sim.world_gen.spawn_cell) <= sim.world_gen_config.starting_reveal_radius:
			cells[sim.grid.get_deposit(cell)] = cell
	for item in [&"raw_wood", &"fish"]:
		_assert(cells.has(item), "Missing starting resource %s" % item)
		if not cells.has(item):
			return
		var cell: Vector2i = cells[item]
		for i in sim.grid.get_deposit_amount(cell):
			_assert(sim.gather_deposit_tile(cell) == item, "Manual harvest of %s" % item)
	var saved := SaveManager.serialize_simulation(sim)
	_assert(SaveManager.deserialize_simulation(sim, saved), "Reload depleted deposits")
	for item in [&"raw_wood", &"fish"]:
		_assert(sim.grid.get_deposit(cells[item]) == &"", "Depleted %s stays depleted" % item)
	_assert(sim.gather_deposit_tile(cells[&"fish"]) == DataRegistry.ITEM_WATER, "Water after fishing")


func test_exhaustible_deposits_constructible_and_infinite_water() -> void:
	var sim := _new_sim(1337)
	sim.sustainable_deposits = false
	var base := sim.world_gen.spawn_cell + Vector2i(6, 0)
	_prepare_pad(sim, base, Vector2i(8, 6))
	# Create a 4-tile clay patch right next to extractor.
	var clay_cells: Array[Vector2i] = [base + Vector2i(0, 0), base + Vector2i(1, 0), base + Vector2i(0, 1), base + Vector2i(1, 1)]
	for c in clay_cells:
		sim.grid.set_deposit(c, DataRegistry.ITEM_CLAY, 2, 220)

	var clay_ext := sim.place_building(DataRegistry.BUILDING_CLAY_EXTRACTOR, base + Vector2i(2, 0), false, false, true)
	var pump_orig := _find_water_adjacent_origin(sim, sim.registry.get_building(DataRegistry.BUILDING_WATER_PUMP))
	var water_pump := sim.place_building(DataRegistry.BUILDING_WATER_PUMP, pump_orig, false, false, true)
	_assert(clay_ext != null and water_pump != null, "Clay extractor and Water pump should place")

	var depleted_cells: Array[Vector2i] = []
	sim.deposit_tile_depleted.connect(func(c: Vector2i, _id: StringName, _wp: Vector2) -> void:
		depleted_cells.append(c)
	)

	for _i in range(400):
		sim.tick(0.25)
		clay_ext.output_storage.clear()
		water_pump.output_storage.clear()

	_assert(depleted_cells.size() == 4, "All 4 clay tiles must deplete (got %d)" % depleted_cells.size())
	_assert(clay_ext.status_flag == BuildingInstance.StatusFlag.DEPLETED, "Depleted extractor must enter DEPLETED status")
	_assert(not clay_ext.is_working, "Depleted extractor must stop working")

	var freed_cell := clay_cells[0]
	_assert(sim.grid.get_deposit(freed_cell) == &"", "Depleted cell must be clean sand")
	_assert(sim.place_road(freed_cell, WorldGrid.ROAD_DIRT, false), "Road must be constructible on depleted deposit tile")

	var water_before := int(sim.lifetime_produced.get(DataRegistry.ITEM_WATER, 0))
	for _i in range(100):
		sim.tick(0.25)
		water_pump.output_storage.clear()
	_assert(int(sim.lifetime_produced.get(DataRegistry.ITEM_WATER, 0)) > water_before, "Water pump must continue producing infinitely")

	# Save round-trip preserves partial deposit reserves!
	var sim_save := _new_sim(1337)
	var test_c := sim_save.world_gen.spawn_cell + Vector2i(4, 4)
	sim_save.grid.set_deposit(test_c, DataRegistry.ITEM_CLAY, 77, 220)
	var payload := SaveManager.serialize_simulation(sim_save)
	var sim_loaded := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(sim_loaded, payload), "Save payload must load cleanly")
	_assert(sim_loaded.grid.get_deposit_amount(test_c) == 77, "Loaded save must preserve exact partial deposit amount (77)")
	_assert(sim_loaded.grid.get_deposit_max_amount(test_c) == 220, "Loaded save must preserve deposit max amount (220)")


func test_manual_gathering_and_building_transfers() -> void:
	var sim := _new_sim(1337)
	var player := load("res://scenes/player.tscn").instantiate() as PlayerController
	root.add_child(player)
	player.bind_simulation(sim)
	var clay_cell := sim.world_gen.spawn_cell + Vector2i(8, 0)
	_prepare_road_cell(sim, clay_cell)
	sim.grid.set_deposit(clay_cell, DataRegistry.ITEM_CLAY, 100, 220)
	player.global_position = sim.grid.cell_to_world_center(clay_cell)

	var feedback_messages: Array[String] = []
	player.feedback_fr.connect(func(message_fr: String) -> void:
		feedback_messages.append(message_fr)
	)
	_assert(player.add_item(DataRegistry.ITEM_CLAY, 35) == 30, "Pocket inventory should cap accepted items at 30")
	_assert(player.get_total_count() == 30 and not player.can_add(DataRegistry.ITEM_WHEAT, 1), "Pocket capacity should count all resource types together")
	_assert(not player.is_gatherable_cell(clay_cell) and not player.interact_with_cell(clay_cell), "Manual hand-gathering of raw deposits must be disabled (Anno mode)")
	_assert(player.remove_item(DataRegistry.ITEM_CLAY, 7) == 7, "Pocket removal should return the amount removed")
	_assert(player.can_add(DataRegistry.ITEM_WHEAT, 7), "Pocket should allow items up to its freed capacity")
	_assert(player.add_item(DataRegistry.ITEM_WHEAT, 10) == 7, "Pocket addition should accept only remaining capacity")
	_assert(player.get_total_count() == 30, "Pocket total should remain at the configured cap")
	player.remove_item(DataRegistry.ITEM_CLAY, 30)
	player.remove_item(DataRegistry.ITEM_WHEAT, 30)

	# Building transfers & salvage pickup remain functional via E!
	player.add_item(DataRegistry.ITEM_CLAY, 1)
	var warehouse_data := sim.registry.get_building(DataRegistry.BUILDING_WAREHOUSE)
	var warehouse := BuildingInstance.new(9001, warehouse_data, Vector2i.ZERO)
	sim.buildings[warehouse.id] = warehouse
	player._interact_with_building(warehouse)
	_assert(warehouse.get_stored_count(DataRegistry.ITEM_CLAY) == 1 and player.get_total_count() == 0, "Manual warehouse transfer should store matching pocket items")
	player._interact_with_building(warehouse)
	_assert(int(player.pocket_inventory.get(DataRegistry.ITEM_CLAY, 0)) == 1 and warehouse.get_stored_count(DataRegistry.ITEM_CLAY) == 0, "Manual warehouse pickup should return stored items to the pocket")

	var workshop_data := sim.registry.get_building(DataRegistry.BUILDING_BRICK_WORKSHOP)
	var workshop := BuildingInstance.new(9002, workshop_data, Vector2i.ZERO)
	workshop.output_storage[DataRegistry.ITEM_BRICK] = 3
	sim.buildings[workshop.id] = workshop
	player._interact_with_building(workshop)
	_assert(workshop.get_input_count(DataRegistry.ITEM_CLAY) == 1 and player.get_total_count() == 0, "Matching inputs should be deposited before output pickup")
	_assert(workshop.get_output_count(DataRegistry.ITEM_BRICK) == 3, "Prioritized deposit should leave output untouched for the next interaction")
	player._interact_with_building(workshop)
	_assert(int(player.pocket_inventory.get(DataRegistry.ITEM_BRICK, 0)) == 3 and workshop.get_output_count(DataRegistry.ITEM_BRICK) == 0, "Manual pickup should withdraw finished building output")

	_assert(player.is_building_placement_in_reach(clay_cell + Vector2i(2, 0), workshop_data), "Building placement inside player build radius should be allowed")
	_assert(not player.is_building_placement_in_reach(clay_cell + Vector2i(25, 0), workshop_data), "Building placement outside player build radius should be rejected")

	player.remove_item(DataRegistry.ITEM_BRICK, 3)
	_assert(player.add_item(DataRegistry.ITEM_WHEAT, 30) == 30, "Player can fill pocket before output pickup")
	workshop.output_storage[DataRegistry.ITEM_BRICK] = 2
	feedback_messages.clear()
	player._interact_with_building(workshop)
	_assert(workshop.get_output_count(DataRegistry.ITEM_BRICK) == 2, "Full pocket should not consume finished output")
	_assert(feedback_messages.has("Inventaire plein."), "Full-pocket output pickup should show French feedback")
	player.queue_free()


func test_player_build_overlap_and_unstuck() -> void:
	var sim := _new_sim(1337)
	var player := load("res://scenes/player.tscn").instantiate() as PlayerController
	root.add_child(player)
	var sprite := player.get_node("AnimatedSprite2D") as AnimatedSprite2D
	var frames := sprite.sprite_frames
	if frames != null:
		var directions := ["right", "down_right", "down", "down_left", "left", "up_left", "up", "up_right"]
		for i in directions.size():
			var direction: String = directions[i]
			player._update_facing_direction(Vector2.RIGHT.rotated(i * PI / 4.0))
			player._update_player_animation(true)
			_assert(sprite.animation == StringName("walk_" + direction), "Incorrect facing for " + direction)
			_assert(frames.get_frame_count("mine_" + direction) == 4, "Missing mining frames for " + direction)
			_assert(frames.has_animation("idle_" + direction), "Player should have an idle animation for " + direction)
			_assert(frames.has_animation("walk_" + direction), "Player should have a walk animation for " + direction)
			_assert(frames.get_frame_count("walk_" + direction) == 4, "Each walk animation should have four frames")
		var left_frame := frames.get_frame_texture("walk_left", 0) as AtlasTexture
		_assert(left_frame != null and left_frame.region == Rect2(0, 128, 128, 128), "Left-facing frames should use the second sprite-sheet row")
	player.bind_simulation(sim)
	var monument := sim.get_monument_building()
	var far_footprint_cell := monument.origin + monument.data.footprint - Vector2i.ONE
	player.global_position = sim.grid.cell_to_world_center(far_footprint_cell)
	_assert(player.is_building_placement_overlapping_player(monument.origin, monument.data), "Overlap check should include the full footprint of a multi-tile building")
	_assert(player.ensure_not_overlapping_building(), "Unstuck safety should move the player out of an occupied footprint")
	_assert(not player._is_overlapping_building(player.global_position), "Unstuck destination must not overlap any building")
	_assert(not player._is_position_blocked(player.global_position), "Unstuck destination must be walkable")

	player.spawn_near(monument.get_world_center())
	_assert(not player._is_overlapping_building(player.global_position), "Spawn near a monument must avoid its footprint")
	player.queue_free()


func test_player_camera_recenter_and_sprint_animation() -> void:
	var main_scene := load("res://scenes/main.tscn").instantiate() as Main
	root.add_child(main_scene)
	await process_frame

	var recenter_button := main_scene.hud.find_child("CameraRecenterButton", true, false) as Button
	_assert(recenter_button != null, "HUD should include a bottom-right camera recenter button")
	if recenter_button != null:
		_assert(recenter_button.tooltip_text == "Recentrer sur le personnage", "Recenter button should use French tooltip text")
		main_scene.camera_controller.global_position += Vector2(180.0, 120.0)
		recenter_button.pressed.emit()
		_assert(main_scene.camera_controller.global_position.is_equal_approx(main_scene.player.global_position), "Recenter button should clear camera pan offset and return focus to the player")

	main_scene.player._update_player_animation(true, true)
	var player_sprite := main_scene.player.get_node("AnimatedSprite2D") as AnimatedSprite2D
	_assert(is_equal_approx(player_sprite.speed_scale, main_scene.player.sprint_animation_multiplier), "Sprinting should slightly increase walk animation speed")
	main_scene.player._update_player_animation(false)
	_assert(is_equal_approx(player_sprite.speed_scale, 1.0), "Idle animation speed should return to normal")
	main_scene.queue_free()
	await process_frame


func test_building_pause_and_priority_routing() -> void:
	var sim := _new_sim(1337)
	sim.unlocked_techs[DataRegistry.TECH_LOGISTICS] = true
	var mastaba := sim.get_monument_building()
	var wh_orig := mastaba.origin + Vector2i(-4, 0)
	_prepare_pad(sim, wh_orig, Vector2i(4, 3))
	var wh := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, wh_orig, false, false, true)
	_assert(mastaba != null and wh != null, "Mastaba and Warehouse should exist")
	_place_road_line(sim, wh_orig + Vector2i(2, 1), mastaba.origin + Vector2i(-1, 1), WorldGrid.ROAD_DIRT, false)
	sim.shared_warehouse_pool.clear()
	for b_tmp in sim.buildings.values():
		(b_tmp as BuildingInstance).logistics.min_reserve.clear()
	wh.add_input(DataRegistry.ITEM_BRICK, 10)
	sim.tick(0.1)
	_assert(sim.workers.size() > 0, "Warehouse should dispatch bricks to active Mastaba")

	_assert(sim.set_building_paused(mastaba.id, true), "Pausing Mastaba must succeed")
	_assert(mastaba.status_flag == BuildingInstance.StatusFlag.PAUSED, "Paused Mastaba must report PAUSED status")
	for _i in range(150):
		sim.tick(0.1)
	_assert(mastaba.get_delivered_count(DataRegistry.ITEM_BRICK) == 0, "Paused Mastaba must receive 0 bricks")
	_assert(wh.get_stored_count(DataRegistry.ITEM_BRICK) == 10, "Recalled bricks must be refunded cleanly to Warehouse")

	_assert(sim.set_building_paused(mastaba.id, false), "Resuming Mastaba must succeed")
	for _i in range(250):
		sim.tick(0.1)
	_assert(mastaba.get_delivered_count(DataRegistry.ITEM_BRICK) >= 2, "Resumed Mastaba must receive brick deliveries")

	# Priority routing: farther HIGH-priority Obelisk beats closer LOW-priority Mastaba!
	var sim_p := _new_sim(1337)
	sim_p.unlocked_techs[DataRegistry.TECH_LOGISTICS] = true
	var mon_p := sim_p.get_monument_building()
	var wh_p_orig := mon_p.origin + Vector2i(-4, 0)
	var ob_p_orig := mon_p.origin + Vector2i(6, 0)
	_prepare_pad(sim_p, wh_p_orig, Vector2i(4, 3))
	_prepare_pad(sim_p, ob_p_orig, Vector2i(2, 2))
	var wh_p := sim_p.place_building(DataRegistry.BUILDING_WAREHOUSE, wh_p_orig, false, false, true)
	sim_p.unlocked_techs[&"carpentry"] = true
	var kiln_p := sim_p.place_building(&"brick_kiln", ob_p_orig, false, false, true)
	# Route cleanly north of the 3x3 Mastaba (y = mon_p.origin.y - 1) so road is unbroken!
	var spine_y := mon_p.origin.y - 1
	_place_road_line(sim_p, Vector2i(wh_p_orig.x, spine_y), Vector2i(ob_p_orig.x, spine_y), WorldGrid.ROAD_DIRT, false)
	sim_p.set_building_priority(kiln_p.id, BuildingInstance.Priority.HIGH)
	sim_p.set_building_priority(mon_p.id, BuildingInstance.Priority.LOW)
	sim_p.shared_warehouse_pool.clear()
	for b_tmp2 in sim_p.buildings.values():
		(b_tmp2 as BuildingInstance).logistics.min_reserve.clear()
	wh_p.add_input(DataRegistry.ITEM_BRICK, 4)
	for _i in range(550):
		sim_p.tick(0.1)
	_assert(kiln_p.get_input_count(DataRegistry.ITEM_BRICK) == 4, "HIGH-priority Brick Kiln must receive all 4 bricks first (got %d)" % kiln_p.get_input_count(DataRegistry.ITEM_BRICK))
	_assert(mon_p.get_delivered_count(DataRegistry.ITEM_BRICK) == 0, "LOW-priority Mastaba must wait while HIGH-priority Brick Kiln needs bricks")

	# Pause freezes crafting timer and persists through SaveManager.
	var sim_w := _new_sim(1337)
	var base := sim_w.world_gen.spawn_cell + Vector2i(6, 0)
	_prepare_pad(sim_w, base, Vector2i(8, 3))
	var brick_ws := sim_w.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, base, false, false, true)
	var scribe := sim_w.place_building(DataRegistry.BUILDING_SCRIBE_WORKSHOP, base + Vector2i(3, 0), false, false, true)
	sim_w.set_building_priority(brick_ws.id, BuildingInstance.Priority.HIGH)
	sim_w.set_building_priority(scribe.id, BuildingInstance.Priority.LOW)
	brick_ws.add_input(DataRegistry.ITEM_CLAY, 2)
	brick_ws.add_input(DataRegistry.ITEM_WATER, 2)
	for _i in range(40):
		sim_w.tick(0.05)
	var timer_before_pause := brick_ws.work_timer
	_assert(brick_ws.is_working and timer_before_pause > 0.5, "Workshop should be mid-cycle before pause")
	sim_w.set_building_paused(brick_ws.id, true)
	for _i in range(40):
		sim_w.tick(0.05)
	_assert(is_equal_approx(brick_ws.work_timer, timer_before_pause), "Paused workshop must freeze its work_timer in place")

	var saved := SaveManager.serialize_simulation(sim_w)
	var reloaded := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(reloaded, saved), "Save with paused/prioritized buildings must load")
	var rel_ws: BuildingInstance = reloaded.buildings[brick_ws.id]
	var rel_sc: BuildingInstance = reloaded.buildings[scribe.id]
	_assert(rel_ws.is_paused and rel_ws.priority == BuildingInstance.Priority.HIGH, "Reloaded workshop must preserve paused=true and priority=HIGH")
	_assert(not rel_sc.is_paused and rel_sc.priority == BuildingInstance.Priority.LOW, "Reloaded scribe must preserve paused=false and priority=LOW")


func test_population_housing_cap_and_upgrade() -> void:
	var sim := _new_sim(1337)
	_assert(sim.get_base_population() == 10, "Base royal camp population should be 10")
	_assert(sim.get_housing_population() == 0 and sim.get_total_population() == 10, "Initial housing population should be 0")

	var hut_pos := sim.world_gen.spawn_cell + Vector2i(5, 0)
	_prepare_pad(sim, hut_pos, Vector2i(3, 3))
	var hut := sim.place_building(DataRegistry.BUILDING_WORKER_HUT, hut_pos, true, true, true)
	_assert(hut != null, "Player must be able to build a Worker Hut for 6 bricks")
	sim.tick(0.05)
	_assert(hut.status_flag == BuildingInstance.StatusFlag.NO_ROAD, "Unlinked Worker Hut must report NO_ROAD")
	_assert(sim.get_total_population() == 10, "Unlinked Worker Hut must not add population yet")

	_prepare_road_cell(sim, hut_pos + Vector2i(2, 0))
	sim.place_road(hut_pos + Vector2i(2, 0), WorldGrid.ROAD_DIRT, false)
	sim.tick(0.05)
	_assert(hut.status_flag == BuildingInstance.StatusFlag.NONE, "Road-connected Worker Hut must be active")
	_assert(sim.get_housing_population() == 6 and sim.get_total_population() == 16, "Connected Worker Hut must raise total population to 16")

	sim.set_building_paused(hut.id, true)
	_assert(sim.get_total_population() == 10, "Paused Worker Hut must stop providing population")
	sim.set_building_paused(hut.id, false)
	_assert(sim.get_total_population() == 16, "Resumed Worker Hut must restore +6 population")

	sim.unlocked_techs[DataRegistry.TECH_STEWARDSHIP] = true
	_assert(sim.upgrade_building(hut.id), "Worker Hut should accept physical upgrade request to Artisan House")
	for k in hut.upgrade_cost:
		sim.transfer_manual_item_to_building(hut.id, StringName(k), int(hut.upgrade_cost[k]))
	for _i in range(300):
		sim.tick(0.1)
		if not hut.is_upgrading:
			break
	_assert(hut.data.id == DataRegistry.BUILDING_ARTISAN_HOUSE, "Upgraded hut must become artisan_house")
	_assert(sim.get_housing_population() == 14 and sim.get_total_population() == 24, "Artisan House must provide +14 workers (total 24)")

	var sim_cap := _new_sim(1337)
	sim_cap.balance = sim_cap.balance.duplicate()
	sim_cap.balance.starting_base_population = 1
	sim_cap.unlocked_techs[DataRegistry.TECH_LOGISTICS] = true
	var mon := sim_cap.get_monument_building()
	var wh_orig := mon.origin + Vector2i(-4, 0)
	_prepare_pad(sim_cap, wh_orig, Vector2i(4, 6))
	var wh := sim_cap.place_building(DataRegistry.BUILDING_WAREHOUSE, wh_orig, false, false, true)
	_place_road_line(sim_cap, wh_orig + Vector2i(2, 1), mon.origin + Vector2i(-1, 1), WorldGrid.ROAD_DIRT, false)
	wh.add_input(DataRegistry.ITEM_BRICK, 10)
	sim_cap.tick(0.1)
	_assert(sim_cap.get_active_worker_count() == 1, "With total population = 1, warehouse (cap 3) must only dispatch 1 worker")

	var hut2 := sim_cap.place_building(DataRegistry.BUILDING_WORKER_HUT, wh_orig + Vector2i(0, 3), false, false, true)
	_place_road_line(sim_cap, wh_orig + Vector2i(2, 2), wh_orig + Vector2i(2, 3), WorldGrid.ROAD_DIRT, false)
	_assert(hut2 != null, "Second Worker Hut should place")
	sim_cap.tick(0.1)
	_assert(sim_cap.get_total_population() == 7, "Total population should now be 1 + 6 = 7")
	_assert(sim_cap.get_active_worker_count() == 3, "With 7 available workers, warehouse must now dispatch all 3 workers (got %d)" % sim_cap.get_active_worker_count())


func test_worker_construction_and_anti_softlock() -> void:
	var sim := _new_sim(1337)
	var built_ids: Array[int] = []
	sim.building_constructed.connect(func(b: BuildingInstance) -> void:
		built_ids.append(b.id)
	)

	var bricks_start := sim.get_global_stock(DataRegistry.ITEM_BRICK)
	_assert(bricks_start >= 65, "Starting brick stock should be at least 65")
	var hut_pos := sim.get_monument_building().origin + Vector2i(-4, 0)
	_prepare_pad(sim, hut_pos, Vector2i(4, 4))
	var hut := sim.place_building(DataRegistry.BUILDING_WORKER_HUT, hut_pos, true, true)
	_assert(hut != null and hut.is_under_construction, "Newly placed Worker Hut must start under construction")
	_assert(hut.construction_progress == 0.0, "Initial construction progress must be 0.0")
	# Physically deliver the 6 required bricks to the foundation (no teleportation!)
	sim.transfer_manual_item_to_building(hut.id, DataRegistry.ITEM_BRICK, 6)
	_assert(hut.is_construction_funded(), "Worker Hut must be funded after physical delivery of 6 bricks")

	for _i in range(60):
		sim.tick(0.1)
	_assert(hut.construction_progress > 0.0, "Builders must walk to site via TerrainPathfinder and advance construction")

	var prog_at_pause := hut.construction_progress
	if hut.is_under_construction:
		sim.set_building_paused(hut.id, true)
		for _i in range(20):
			sim.tick(0.1)
		_assert(is_equal_approx(hut.construction_progress, prog_at_pause), "Paused construction site must freeze progress")
		var saved := SaveManager.serialize_simulation(sim)
		var loaded := SimulationEngine.new()
		_assert(SaveManager.deserialize_simulation(loaded, saved), "Save with building under construction must load")
		var loaded_hut: BuildingInstance = loaded.buildings[hut.id]
		_assert(loaded_hut.is_under_construction and is_equal_approx(loaded_hut.construction_progress, prog_at_pause), "Reloaded site must keep under-construction progress")
		sim.set_building_paused(hut.id, false)

	for _i in range(200):
		sim.tick(0.1)
		if not hut.is_under_construction:
			break
	_assert(not hut.is_under_construction and built_ids.has(hut.id), "Builders must finish constructing Worker Hut and emit building_constructed")

	var bricks_before_ws := sim.get_global_stock(DataRegistry.ITEM_BRICK)
	var ws_cancel := sim.place_building(DataRegistry.BUILDING_WORKER_HUT, hut_pos + Vector2i(0, 2), true, true)
	_assert(ws_cancel != null and ws_cancel.is_under_construction, "Worker Hut blueprint should place under construction")
	sim.transfer_manual_item_to_building(ws_cancel.id, DataRegistry.ITEM_BRICK, 5)
	sim.remove_building(ws_cancel.id, true)
	_assert(sim.get_global_stock(DataRegistry.ITEM_BRICK) == bricks_before_ws + 5, "Cancelling foundation must return 100% of actually delivered bricks as physical salvage")


func test_pausing_building_reallocates_workers() -> void:
	var sim := _new_sim(1337)
	sim.balance = sim.balance.duplicate()
	sim.balance.starting_base_population = 2
	sim.unlocked_techs[DataRegistry.TECH_LOGISTICS] = true

	var mastaba := sim.get_monument_building()
	var base := mastaba.origin + Vector2i(-4, 0)
	_prepare_pad(sim, base, Vector2i(4, 6))
	var wh_a := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, base, false, false, true)
	var wh_b := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, base + Vector2i(0, 3), false, false, true)
	_place_road_line(sim, base + Vector2i(2, 0), mastaba.origin + Vector2i(-1, 1), WorldGrid.ROAD_DIRT, false)
	_place_road_line(sim, base + Vector2i(2, 0), base + Vector2i(2, 3), WorldGrid.ROAD_DIRT, false)

	wh_a.add_input(DataRegistry.ITEM_BRICK, 10)
	sim.tick(0.1)
	_assert(sim._count_workers_for_home(wh_a.id) == 2 and sim.get_active_worker_count() == 2, "Warehouse A must occupy all 2 available workers")

	wh_b.add_input(DataRegistry.ITEM_BRICK, 10)
	sim.tick(0.1)
	_assert(sim._count_workers_for_home(wh_b.id) == 0, "Warehouse B must wait while population 2/2 is occupied by Warehouse A")

	sim.set_building_paused(wh_a.id, true)
	_assert(sim._count_workers_for_home(wh_a.id) == 0, "Pausing Warehouse A during LOADING must immediately free its workers")
	sim.tick(0.1)
	_assert(sim._count_workers_for_home(wh_b.id) == 2, "Warehouse B must immediately receive the 2 freed workers (got %d)" % sim._count_workers_for_home(wh_b.id))

	var sim_f := _new_sim(1337)
	var bp_pos := sim_f.get_monument_building().origin + Vector2i(-4, 0)
	_prepare_pad(sim_f, bp_pos, Vector2i(4, 5))
	var bp := sim_f.place_building(DataRegistry.BUILDING_WORKER_HUT, bp_pos, false, true)
	_assert(bp != null and bp.is_under_construction and not bp.is_construction_funded(), "Foundation must place with 0 bricks delivered")
	for _i in range(40):
		sim_f.tick(0.1)
	_assert(bp.status_flag == BuildingInstance.StatusFlag.AWAITING_MATERIALS, "Unfunded foundation must report AWAITING_MATERIALS")

	var stock_before_bp2 := sim_f.get_global_stock(DataRegistry.ITEM_BRICK)
	var bp2 := sim_f.place_building(DataRegistry.BUILDING_WORKER_HUT, bp_pos + Vector2i(0, 3), false, true)
	sim_f.remove_building(bp2.id, true)
	_assert(sim_f.get_global_stock(DataRegistry.ITEM_BRICK) == stock_before_bp2, "Deleting a 0-paid foundation must refund 0 bricks")

	sim_f.transfer_manual_item_to_building(bp.id, DataRegistry.ITEM_BRICK, 6)
	for _i in range(180):
		sim_f.tick(0.1)
		if not bp.is_under_construction:
			break
	_assert(bp.is_construction_funded() and not bp.is_under_construction, "Once 6 bricks are physically delivered, builders must finish foundation")


func test_warehouse_full_redistribution_cycle() -> void:
	var sim := _new_sim(1337)
	sim.unlocked_techs[DataRegistry.TECH_LOGISTICS] = true
	var mastaba := sim.get_monument_building()
	var base := mastaba.origin + Vector2i(-7, 0)
	_prepare_pad(sim, base, Vector2i(7, 4))

	var ws := sim.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, base, false, false, true)
	var wh := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, base + Vector2i(3, 0), false, false, true)
	_place_road_line(sim, base + Vector2i(0, 2), mastaba.origin + Vector2i(0, 2), WorldGrid.ROAD_DIRT, false)

	ws.add_input(DataRegistry.ITEM_WATER, 10)
	wh.add_input(DataRegistry.ITEM_CLAY, 5)
	for _i in range(400):
		sim.tick(0.1)
		if wh.get_stored_count(DataRegistry.ITEM_CLAY) == 0 and sim._count_workers_heading_to(ws.id) == 0:
			break
	_assert(wh.get_stored_count(DataRegistry.ITEM_CLAY) == 0, "Warehouse must drain all 5 stored clay into Brick Workshop")

	sim.set_building_paused(mastaba.id, true)
	sim.shared_warehouse_pool.clear()
	for b_tmp3 in sim.buildings.values():
		(b_tmp3 as BuildingInstance).logistics.min_reserve.clear()
	wh.add_input(DataRegistry.ITEM_BRICK, 6)
	sim.tick(0.2)
	_assert(wh.get_stored_count(DataRegistry.ITEM_BRICK) == 6, "Bricks should stay safely stored in Warehouse while Mastaba is paused")
	sim.set_building_paused(mastaba.id, false)
	for _i in range(500):
		sim.tick(0.1)
		if wh.get_stored_count(DataRegistry.ITEM_BRICK) == 0 and sim._count_workers_heading_to(mastaba.id) == 0:
			break
	_assert(wh.get_stored_count(DataRegistry.ITEM_BRICK) == 0 and mastaba.get_delivered_count(DataRegistry.ITEM_BRICK) >= 6, "Warehouse must deliver all 6 stored bricks to resumed Mastaba")

	# Research is physically delivered from Warehouse to Maison de Vie (never teleported)!
	var sim_r := _new_sim(1337)
	sim_r.unlocked_techs[DataRegistry.TECH_MASONRY] = true
	sim_r.unlocked_techs[DataRegistry.TECH_LOGISTICS] = true
	var rbase := sim_r.world_gen.spawn_cell + Vector2i(5, 0)
	_prepare_pad(sim_r, rbase, Vector2i(10, 5))
	var wh_r := sim_r.place_building(DataRegistry.BUILDING_WAREHOUSE, rbase, false, false, true)
	var hol_r := sim_r.place_building(DataRegistry.BUILDING_HOUSE_OF_LIFE, rbase + Vector2i(4, 0), false, false, true)
	_connect_buildings_road(sim_r, wh_r, hol_r)
	wh_r.add_input(DataRegistry.ITEM_SCIENCE_TABLET, 10)
	sim_r.set_active_research(DataRegistry.TECH_COPPER_PROSPECTING)
	for _i in range(600):
		sim_r.tick(0.2)
		if sim_r.get_tech_contributed(DataRegistry.TECH_COPPER_PROSPECTING, DataRegistry.ITEM_SCIENCE_TABLET) >= 10:
			break
	_assert(sim_r.get_tech_contributed(DataRegistry.TECH_COPPER_PROSPECTING, DataRegistry.ITEM_SCIENCE_TABLET) >= 10, "Workers must physically haul science tablets from Warehouse to Maison de Vie")


func test_blueprint_zone_copy_paste_preserves_configs_and_roads() -> void:
	var main_s: Main = preload("res://scenes/main.tscn").instantiate() as Main
	root.add_child(main_s)
	await process_frame
	var sim := main_s.simulation
	sim.unlocked_techs[DataRegistry.TECH_LOGISTICS] = true
	sim.unlocked_techs[DataRegistry.TECH_SITE_PLANNING] = true

	var src_base := sim.world_gen.mastaba_origin + Vector2i(8, -6)
	var dst_base := src_base + Vector2i(0, 8)
	sim.sector_manager.reveal_circle(src_base + Vector2i(4, 6), 16.0)
	_prepare_pad(sim, src_base, Vector2i(10, 14))

	var wh := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, src_base, false, false, true)
	var ws := sim.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, src_base + Vector2i(3, 0), false, false, true)
	_assert(wh != null and ws != null, "Source warehouse and workshop must place for blueprint copy")
	ws.priority = 2
	wh.logistics.min_reserve[DataRegistry.ITEM_BRICK] = 25
	_place_road_line(sim, src_base + Vector2i(0, 2), src_base + Vector2i(4, 2), WorldGrid.ROAD_DIRT, false)

	var bp := main_s.capture_blueprint_in_rect(Rect2i(src_base, Vector2i(6, 4)))
	_assert(bp["buildings"].size() == 2 and bp["roads"].size() == 5, "Blueprint must capture 2 buildings and 5 roads (got %d blds, %d roads)" % [bp["buildings"].size(), bp["roads"].size()])

	main_s._active_blueprint = bp
	var res := main_s.stamp_blueprint_at(dst_base)
	_assert(int(res["buildings"]) == 2 and int(res["roads"]) == 5, "Stamping blueprint must place 2 foundations and 5 roads (got %s)" % str(res))

	var stamped_wh_id := sim.grid.get_building_id_at(dst_base)
	var stamped_ws_id := sim.grid.get_building_id_at(dst_base + Vector2i(3, 0))
	_assert(stamped_wh_id != -1 and stamped_ws_id != -1, "Stamped buildings must occupy target coordinates")
	var stamped_wh: BuildingInstance = sim.buildings[stamped_wh_id]
	var stamped_ws: BuildingInstance = sim.buildings[stamped_ws_id]
	_assert(stamped_wh.is_under_construction and stamped_ws.is_under_construction, "Blueprint buildings must be placed as physical construction foundations (zero teleportation)")
	_assert(stamped_ws.priority == 2, "Blueprint stamp must preserve building priority")
	_assert(int(stamped_wh.logistics.min_reserve.get(DataRegistry.ITEM_BRICK, 0)) == 25, "Blueprint stamp must preserve warehouse min_reserve config")
	_assert(sim.grid.has_road(dst_base + Vector2i(2, 2)), "Blueprint stamp must place copied roads")

	main_s.queue_free()
	await process_frame


func test_selective_building_transfer_popup_on_e() -> void:
	var main_s: Main = preload("res://scenes/main.tscn").instantiate() as Main
	root.add_child(main_s)
	await process_frame
	var sim := main_s.simulation
	var base := sim.world_gen.mastaba_origin + Vector2i(6, -6)
	_prepare_pad(sim, base, Vector2i(6, 6))
	var wh := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, base, false, false, true)
	_assert(wh != null, "Warehouse must place for transfer popup test")
	wh.add_input(DataRegistry.ITEM_BRICK, 30)
	wh.add_input(DataRegistry.ITEM_COPPER_INGOT, 12)
	wh.add_input(DataRegistry.ITEM_GOLD_BAR, 5)

	# Move player right next to the warehouse and trigger E interaction
	main_s.player.global_position = wh.get_world_center() + Vector2(0, 72)
	main_s.player.pocket_inventory.clear()
	main_s.hud.open_building_transfer_popup(wh.id, main_s.player.pocket_inventory, main_s.player.pocket_capacity)
	_assert(main_s.hud.is_transfer_popup_open() and main_s.hud.get_transfer_building_id() == wh.id, "Transfer popup must open for warehouse")

	# Withdraw specifically 5 copper ingots (leaving bricks & gold untouched!)
	main_s._on_transfer_withdraw_requested(wh.id, DataRegistry.ITEM_COPPER_INGOT, 5)
	_assert(int(main_s.player.pocket_inventory.get(DataRegistry.ITEM_COPPER_INGOT, 0)) == 5, "Player pocket must receive exactly 5 copper ingots")
	_assert(int(main_s.player.pocket_inventory.get(DataRegistry.ITEM_BRICK, 0)) == 0, "Bricks must remain untouched in warehouse")
	_assert(wh.get_stored_count(DataRegistry.ITEM_COPPER_INGOT) == 7, "Warehouse must deduct exact withdrawn copper ingots (12 -> 7)")

	# Deposit 2 copper ingots back selectively
	main_s._on_transfer_deposit_requested(wh.id, DataRegistry.ITEM_COPPER_INGOT, 2)
	_assert(int(main_s.player.pocket_inventory.get(DataRegistry.ITEM_COPPER_INGOT, 0)) == 3, "Player pocket must drop to 3 copper ingots")
	_assert(wh.get_stored_count(DataRegistry.ITEM_COPPER_INGOT) == 9, "Warehouse must regain 2 copper ingots (7 -> 9)")

	main_s.hud.close_building_transfer_popup()
	_assert(not main_s.hud.is_transfer_popup_open(), "Transfer popup must close cleanly")
	main_s.queue_free()
	await process_frame


func test_player_collides_with_pois_and_resource_deposits() -> void:
	var sim := _new_sim(1337)
	var player := PlayerController.new()
	player.bind_simulation(sim)
	var base := sim.world_gen.spawn_cell + Vector2i(6, 0)
	_prepare_pad(sim, base, Vector2i(8, 6))

	# 1. Resource deposit blocks movement, and becomes walkable once depleted
	var rock_cell := base + Vector2i(3, 2)
	sim.grid.set_deposit(rock_cell, DataRegistry.ITEM_LIMESTONE, 200, 200)
	_assert(player._is_position_blocked(sim.grid.cell_to_world_center(rock_cell)), "Player must collide with solid resource deposits")
	var adj_pos := sim.grid.cell_to_world_center(rock_cell + Vector2i(-1, 0))
	_assert(not player._is_position_blocked(adj_pos), "Tile adjacent to resource deposit must remain walkable")
	player.global_position = adj_pos
	_assert(not player.can_interact_with_cell(rock_cell), "Resource deposits must not be hand-gatherable in Anno mode")
	sim.grid.set_deposit(rock_cell, &"")
	_assert(not player._is_position_blocked(sim.grid.cell_to_world_center(rock_cell)), "Depleted deposit tile must become walkable again")

	# 2. Exploration POI blocks movement, while staying excavatable from adjacent tile
	var poi_cell := base + Vector2i(5, 2)
	var poi_wp := sim.grid.cell_to_world_center(poi_cell)
	sim.exploration_pois.pois[9999] = {
		"id": 9999,
		"kind": &"abandoned_camp",
		"cell": poi_cell,
		"world_pos": poi_wp,
		"discovered": true,
		"excavated": false,
	}
	_assert(player._is_position_blocked(poi_wp), "Player must collide with Exploration POIs")
	var poi_adj := poi_wp + Vector2(-54.0, 0.0)
	_assert(not player._is_position_blocked(poi_adj), "Area just outside POI collision box must remain walkable")
	player.global_position = poi_adj
	_assert(player.can_interact_with_cell(poi_cell), "Player must still be able to press E on POI from outside its collision box")

	# 3. POI 1-hour all-at-once cooldown regeneration & save persistence
	var ex_res := sim.exploration_pois.excavate_poi(sim, 9999, player)
	_assert(bool(ex_res["ok"]), "Excavating POI must succeed")
	_assert(bool(sim.exploration_pois.pois[9999]["excavated"]) and is_equal_approx(float(sim.exploration_pois.pois[9999]["respawn_remaining"]), 3600.0), "Excavated POI must start 1-hour (3600s) cooldown")
	sim.exploration_pois.tick(3599.0)
	_assert(bool(sim.exploration_pois.pois[9999]["excavated"]), "POI must NOT regenerate partially before 1 full hour elapses")
	var saved_poi := SaveManager.serialize_simulation(sim)
	var sim_rel := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(sim_rel, saved_poi), "POI cooldown save must reload cleanly")
	_assert(bool(sim_rel.exploration_pois.pois[9999]["excavated"]) and is_equal_approx(float(sim_rel.exploration_pois.pois[9999]["respawn_remaining"]), 1.0), "Reloaded POI must preserve exact remaining cooldown (1s)")
	sim_rel.exploration_pois.tick(1.5)
	_assert(not bool(sim_rel.exploration_pois.pois[9999]["excavated"]) and is_equal_approx(float(sim_rel.exploration_pois.pois[9999]["respawn_remaining"]), 0.0), "POI must regenerate completely all-at-once when 1h cooldown ends")
	player.free()


func test_automatic_delivery_order() -> void:
	var sim := _new_sim(1337)
	var base := sim.get_monument_building().origin + Vector2i(6,-6)
	_prepare_pad(sim,base,Vector2i(22,5))
	var wh := sim.place_building(&"warehouse", base,false,false,true)
	var ws := sim.place_building(&"brick_workshop",base+Vector2i(3,0),false,false,true)
	var store := sim.place_building(&"warehouse",base+Vector2i(7,0),false,false,true)
	var oldest := sim.place_building(&"worker_hut",base+Vector2i(16,0),false,true)
	var newer := sim.place_building(&"worker_hut",base+Vector2i(11,0),false,true)
	_place_road_line(sim,base+Vector2i(0,2),base+Vector2i(17,2))
	sim._refresh_road_network()
	sim.shared_warehouse_pool.clear()
	for b_tmp4 in sim.buildings.values():
		(b_tmp4 as BuildingInstance).logistics.min_reserve.clear()
	wh.add_input(&"clay",3)
	wh.add_input(&"brick",9)
	# Both sites are closest to store. Check destination ordering from that access point.
	_assert(sim._pick_next_dispatch_job(store,false).target == oldest, "Older site wins over nearer site and workshop even across items")
	sim.set_building_priority(newer.id,BuildingInstance.Priority.HIGH)
	_assert(sim._find_best_delivery_target(store,&"brick").target == newer,"Explicit high priority overrides site age")
	sim.set_building_priority(newer.id,BuildingInstance.Priority.NORMAL)
	sim.set_building_paused(oldest.id,true)
	_assert(sim._find_best_delivery_target(store,&"brick").target == newer,"Paused site cannot block dispatch")
	sim.set_building_paused(oldest.id,false)
	sim.erase_at_cell(base+Vector2i(14,2),false)
	sim._refresh_road_network()
	_assert(sim._find_best_delivery_target(store,&"brick").target == newer,"Unreachable site cannot block dispatch")
	sim.place_road(base+Vector2i(14,2))
	sim._refresh_road_network()
	oldest.reserve_input(&"brick",6)
	_assert(sim._find_best_delivery_target(store,&"brick").target == newer,"In-flight shipments count toward funding")
	oldest.release_reservation(&"brick",6)
	_assert(sim._find_best_delivery_target(ws,&"brick").target == oldest,"Producer serves sites before either warehouse")
	sim.set_building_paused(newer.id,true)
	sim.set_building_paused(oldest.id,true)
	_assert(sim._find_best_delivery_target(ws,&"brick").target == wh,"Surplus goes to nearest warehouse")
	_assert(sim._find_best_delivery_target(wh,&"brick").is_empty(),"No stock shuffling between warehouses")
	wh.logistics.forbidden_items.append(&"brick")
	_assert(sim._find_best_delivery_target(ws,&"brick").target == store,"Warehouse item filters still apply")
	wh.logistics.forbidden_items.clear()
	sim.set_building_paused(store.id,true)
	sim.set_building_paused(oldest.id,false)
	sim.set_building_paused(newer.id,false)
	sim.tick(0.1)
	_assert(oldest.get_reserved_count(&"brick") >= 3 and newer.get_reserved_count(&"brick") == 0, "First physical haulers head to oldest site")
	for i in 1500:
		sim.tick(0.1)
		if newer.get_construction_delivered(&"brick") == 3 and ws.get_input_count(&"clay") == 3: break
	_assert(oldest.get_construction_delivered(&"brick")==6 and newer.get_construction_delivered(&"brick")==3,"Nine bricks split six then three without duplication")
	_assert(ws.get_input_count(&"clay")==3,"Stored clay returns to workshop")
	wh.add_input(&"water",2)
	for i in 500:
		sim.tick(0.1)
		if sim.lifetime_produced.get(&"brick",0) >= 2: break
	_assert(sim.lifetime_produced.get(&"brick",0) >= 2,"Warehouse stock is consumed by real production")

	# A research building must also request physical upgrade materials.
	var lab := sim.place_building(&"house_of_life",base+Vector2i(1,-4),false,false,true)
	if lab == null:
		_prepare_pad(sim,base+Vector2i(1,-4),Vector2i(3,3))
		lab = sim.place_building(&"house_of_life",base+Vector2i(1,-4),false,false,true)
	_place_road_line(sim,base+Vector2i(2,-1),base+Vector2i(2,2))
	sim.unlocked_techs[&"accounting"] = true
	_assert(sim.upgrade_building(lab.id),"Research upgrade should start")
	wh.add_input(&"cut_stone",2)
	for i in 500:
		sim.tick(0.1)
		if lab.get_upgrade_delivered(&"cut_stone") == 2: break
	_assert(lab.get_upgrade_delivered(&"cut_stone")==2,"Research upgrade can withdraw stone from warehouse")


func test_warehouse_research() -> void:
	var sim := _new_sim(1337)
	sim.unlocked_techs[DataRegistry.TECH_LOGISTICS] = true
	var base := sim.world_gen.mastaba_origin + Vector2i(8, -6)
	_prepare_pad(sim, base, Vector2i(10, 6))
	var wh := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, base, false, false, true)
	wh.logistics.max_allowed[&"brick"] = 60
	for tier in [[&"warehouse_ii", 250], [&"warehouse_iii", 500], [&"warehouse_iv", 1000]]:
		var cap := int(tier[1])
		sim.active_research_id = tier[0]
		sim._complete_active_research()
		_assert(wh.get_effective_storage_capacity() == cap, "Existing warehouse updates immediately")
		_assert(wh.get_free_input_space(&"brick") == maxi(0, 60 - wh.get_input_count(&"brick")), "Manual limit survives research")
		for item in [&"water", &"clay"]:
			_assert(sim.stats.get_item_summary(sim, item).storage_capacity == cap, "Statistics count shared capacity once")
			var free := cap - wh.get_input_count(item)
			_assert(wh.get_free_input_space(item) == free, "Independent remaining space per resource")
			wh.add_input(item, free)
			_assert(wh.get_free_input_space(item) == 0, "Full resource blocks deliveries")
	var legacy := SaveManager.serialize_simulation(sim)
	legacy["unlocked_techs"] = []
	var old_sim := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(old_sim, legacy), "Legacy warehouse save reloads")
	var old_wh: BuildingInstance = old_sim.buildings[wh.id]
	old_sim._refund_worker_cargo(old_wh, &"water", 3, 1.0)
	_assert(old_wh.get_free_input_space(&"water") == 0 and old_wh.get_input_count(&"water") == 1000 and not old_sim.salvage_piles.is_empty(), "Over-cap stock survives cancelled delivery, overflow becomes salvage")
	var extra := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, base + Vector2i(5, 0), false, false, true)
	_assert(extra.get_effective_storage_capacity() == 1000 and extra.get_free_input_space(&"water") == 0, "New warehouse shares researched limit")
	sim.remove_building(extra.id, true)
	var restored := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(restored, SaveManager.serialize_simulation(sim)), "Warehouse upgrades reload")
	_assert(restored.shared_warehouse_capacity == 1000 and restored.get_warehouse_stock(&"water") == 1000 and restored.get_warehouse_stock(&"clay") == 1000, "Capacity and stock survive demolition and reload")


func test_builder_chains_local_sites() -> void:
	var sim := _new_sim(1337)
	var base := sim.world_gen.spawn_cell + Vector2i(8, -2)
	_prepare_pad(sim, base, Vector2i(16, 8))
	var first := sim.place_building(&"worker_hut", base, false, true, false)
	var next := sim.place_building(&"worker_hut", base + Vector2i(4, 0), false, true, false)
	var empty := sim.place_building(&"worker_hut", base + Vector2i(0, 3), false, true, false)
	first.deliver_construction_material(&"brick", 6)
	next.deliver_construction_material(&"brick", 6)
	var pos := sim.grid.cell_to_world_center(base + Vector2i(1, 2))
	for id in [901, 902]:
		var builder := WorkerAgent.new(id, -1, first.id, &"", 56.0, WorkerAgent.TransportType.BUILDER, 1, 0)
		builder.state = WorkerAgent.State.BUILDING
		builder.world_pos = pos
		sim.workers[id] = builder
	sim._complete_building_construction(first)
	for id in [901, 902]:
		var w: WorkerAgent = sim.workers[id]
		_assert(w.target_building_id == next.id and w.world_pos == pos and w.state == WorkerAgent.State.TO_TARGET, "Same builder walks from previous site without teleporting")
	_assert(sim._count_builders_for_site(next.id) == 2 and sim._count_builders_for_site(empty.id) == 0, "Skip unfunded site and reserve both local slots")
	for i in 500:
		sim._tick_workers(0.1)
		if not next.is_under_construction: break
	_assert(not next.is_under_construction, "Local crew finishes the second site")
	_assert(sim.workers[902].state == WorkerAgent.State.RETURNING, "Crew returns when no funded site remains")


func test_local_site_supplier() -> void:
	var sim := _new_sim(1337)
	var base := sim.world_gen.spawn_cell + Vector2i(8, -2)
	_prepare_pad(sim, base, Vector2i(16, 8))
	var far := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, base + Vector2i(12, 0), false, false, true)
	var local := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, base + Vector2i(3, 0), false, false, true)
	var site := sim.place_building(DataRegistry.BUILDING_WORKER_HUT, base, false, true, false)
	_place_road_line(sim, base + Vector2i(0, 2), base + Vector2i(13, 2))
	sim._refresh_road_network()
	_assert(sim._find_best_delivery_target(far, &"brick").is_empty(), "Older distant warehouse must leave local site to nearby warehouse")
	local.is_paused = true
	_assert(sim._find_best_delivery_target(far, &"brick").get("target") == site, "Paused local warehouse permits distant fallback")
	local.is_paused = false
	for i in 400:
		sim.tick(0.1)
		for w: WorkerAgent in sim.workers.values():
			if w.target_building_id == site.id and not w.is_builder():
				_assert(w.home_building_id == local.id, "Only local warehouse should haul bricks")
		if site.is_construction_funded() or not site.is_under_construction:
			break
	_assert(site.is_construction_funded() or not site.is_under_construction, "Local warehouse completes all deliveries")
	var workshop := sim.place_building(&"brick_workshop", base + Vector2i(1, 3), false, false, true)
	sim._refresh_road_network()
	local.add_input(&"clay", 3)
	_assert(sim._find_best_delivery_target(far, &"clay").is_empty(), "Distant warehouse leaves workshop inputs to local supplier")
	_assert(sim._find_best_delivery_target(local, &"clay").get("target") == workshop, "Nearby warehouse can restock workshop")
	local.is_paused = true
	_assert(sim._find_best_delivery_target(far, &"clay").get("target") == workshop, "Workshop retains fallback if nearby warehouse pauses")


func test_anno_shared_warehouse_pool_and_capacity() -> void:
	var sim := _new_sim(1337)
	sim.unlocked_techs[DataRegistry.TECH_LOGISTICS] = true
	var start_wh_cnt := sim.get_shared_warehouse_count()
	_assert(start_wh_cnt == 1, "New game should start with 1 starter shared warehouse (got %d)" % start_wh_cnt)

	var base := sim.world_gen.mastaba_origin + Vector2i(8, -6)
	_prepare_pad(sim, base, Vector2i(10, 6))
	var wh_a := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, base, false, false, true)
	var wh_b := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, base + Vector2i(5, 0), false, false, true)
	_assert(wh_a != null and wh_b != null, "Both new warehouses must place cleanly")
	_assert(sim.get_shared_warehouse_count() == 3, "Shared warehouse count must be 3")
	var free := wh_a.get_free_input_space(&"clay")
	wh_a.reserve_input(&"clay", free)
	_assert(wh_b.get_free_input_space(&"clay") == 0, "A distant warehouse cannot reserve the same shared space again")
	wh_a.release_reservation(&"clay", free)
	_assert(wh_b.get_free_input_space(&"clay") == free, "Cancelled delivery frees shared space")
	_assert(wh_a.get_effective_storage_capacity() == 100 and wh_b.get_effective_storage_capacity() == 100, "Three warehouses share one 100-unit limit")

	var bricks_before := sim.get_global_stock(DataRegistry.ITEM_BRICK)
	wh_a.add_input(DataRegistry.ITEM_BRICK, 10)
	_assert(wh_b.get_stored_count(DataRegistry.ITEM_BRICK) == wh_a.get_stored_count(DataRegistry.ITEM_BRICK), "Depositing into Warehouse A must immediately appear in Warehouse B")
	_assert(sim.get_global_stock(DataRegistry.ITEM_BRICK) == bricks_before + 10, "Global stock must NEVER double-count shared warehouses (got %d expected %d)" % [sim.get_global_stock(DataRegistry.ITEM_BRICK), bricks_before + 10])

	# Connect A and B on the same road: A must never dispatch workers to B!
	_place_road_line(sim, base + Vector2i(0, 2), base + Vector2i(6, 2), WorldGrid.ROAD_DIRT, false)
	var best_t := sim._find_best_delivery_target(wh_a, DataRegistry.ITEM_BRICK)
	_assert(best_t.is_empty() or best_t.get("target") != wh_b, "Shared warehouses must never shuffle goods between each other")

	# Demolishing Warehouse B while A & starter remain must preserve pool without duplicating!
	var wh_bricks_pre_del := sim.get_warehouse_stock(DataRegistry.ITEM_BRICK)
	sim.remove_building(wh_b.id, true)
	_assert(sim.get_shared_warehouse_count() == 2, "Removing Warehouse B leaves 2 shared warehouses")
	_assert(wh_a.get_effective_storage_capacity() == 100, "Removing an access point must preserve capacity")
	_assert(sim.get_warehouse_stock(DataRegistry.ITEM_BRICK) == wh_bricks_pre_del, "Removing Warehouse B must preserve exact shared stock without duplication")

	# Save & reload must preserve exact shared pool without doubling!
	var payload := SaveManager.serialize_simulation(sim)
	var rel := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(rel, payload), "Shared warehouse save must reload cleanly")
	_assert(rel.get_shared_warehouse_count() == 2, "Reloaded world must have 2 shared warehouses")
	_assert(rel.get_warehouse_stock(DataRegistry.ITEM_BRICK) == wh_bricks_pre_del, "Reloaded shared stock must match exact pre-save total (got %d expected %d)" % [rel.get_warehouse_stock(DataRegistry.ITEM_BRICK), wh_bricks_pre_del])


func test_anno_citizen_needs_and_satisfaction() -> void:
	var sim := _new_sim(1337)
	var base := sim.world_gen.mastaba_origin + Vector2i(8, -6)
	_prepare_pad(sim, base, Vector2i(8, 6))
	var hut := sim.place_building(DataRegistry.BUILDING_WORKER_HUT, base, false, false, true)
	_place_road_line(sim, base + Vector2i(0, 2), base + Vector2i(3, 2), WorldGrid.ROAD_DIRT, false)
	sim._refresh_road_network()
	_assert(hut != null and hut.road_connected, "Worker hut must be road-connected")

	# 1. Non-punitive baseline: empty food still yields full base +6 workers!
	sim.citizen_needs.evaluate(sim, 3.0)
	_assert(sim.get_housing_population() == 6, "Worker hut without consumer goods must still provide full base 6 workers (got %d)" % sim.get_housing_population())

	# 2. Supplying Dates, Fish, and Bread in the shared warehouse pool boosts workforce (+4) & productivity (+20%)!
	sim.shared_warehouse_pool[&"dates"] = 20
	sim.shared_warehouse_pool[&"fish"] = 20
	sim.shared_warehouse_pool[&"bread"] = 20
	for _i in range(5):
		sim.citizen_needs.evaluate(sim, 3.0)
	_assert(sim.citizen_needs.bonus_pop_per_worker_hut == 4, "Satisfied Worker Hut must grant +4 bonus workers (got %d)" % sim.citizen_needs.bonus_pop_per_worker_hut)
	_assert(sim.get_housing_population() == 10, "Satisfied Worker Hut total housing pop must be 6+4=10 (got %d)" % sim.get_housing_population())
	_assert(sim.citizen_needs.overall_satisfaction >= 0.99 and sim.citizen_needs.productivity_bonus >= 0.19, "100% satisfaction must grant +20% productivity bonus")

	# 3. Protected min_reserve must never be consumed by citizen needs!
	var starter_wh: BuildingInstance = null
	for b_tmp in sim.buildings.values():
		var bi: BuildingInstance = b_tmp
		if bi.is_shared_warehouse():
			starter_wh = bi
			break
	sim.shared_warehouse_pool[&"dates"] = 5
	starter_wh.logistics.min_reserve[&"dates"] = 5
	for _i in range(20):
		sim.citizen_needs.evaluate(sim, 10.0)
	_assert(int(sim.shared_warehouse_pool.get(&"dates", 0)) == 5, "Citizen consumption must strictly respect protected min_reserve=5")

	# 4. Save/load preserves citizen satisfaction cleanly!
	var payload := SaveManager.serialize_simulation(sim)
	var rel := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(rel, payload), "Save with citizen needs must deserialize cleanly")
	_assert(rel.citizen_needs.bonus_pop_per_worker_hut >= 3, "Reloaded world must preserve satisfied fish+bread citizen bonuses")


func test_anno_unmet_essential_needs_impact() -> void:
	var sim := _new_sim(1337)
	var base := sim.world_gen.mastaba_origin + Vector2i(8, -6)
	_prepare_pad(sim, base, Vector2i(14, 10))
	var hut1 := sim.place_building(DataRegistry.BUILDING_WORKER_HUT, base, false, false, true)
	var hut2 := sim.place_building(DataRegistry.BUILDING_WORKER_HUT, base + Vector2i(3, 0), false, false, true)
	var kiln := sim.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, base + Vector2i(6, 0), false, false, true)
	_place_road_line(sim, base + Vector2i(0, 2), base + Vector2i(8, 2), WorldGrid.ROAD_DIRT, false)
	sim._refresh_road_network()
	_assert(hut1 != null and hut2 != null and kiln != null, "Two worker huts and brick kiln must place cleanly")

	# Clear any starter food so essential food is unmet.
	sim.shared_warehouse_pool.erase(&"dates")
	sim.shared_warehouse_pool.erase(&"fish")
	sim.shared_warehouse_pool.erase(&"bread")

	# During grace period (< 24s), no penalty yet!
	sim.citizen_needs.evaluate(sim, 6.0)
	_assert(sim.citizen_needs.productivity_penalty <= 0.001, "No essential penalty before grace period elapses")
	_assert(sim.citizen_needs.get_house_missing_essential_items(DataRegistry.BUILDING_WORKER_HUT).is_empty(), "No world badge during grace period")

	# Past grace period -> -15% productivity penalty, UNHAPPY mood, world badge, notification, diagnostics!
	for _i in range(8):
		sim.citizen_needs.evaluate(sim, 3.0)
	_assert(is_equal_approx(sim.citizen_needs.productivity_penalty, CitizenNeedsSystem.MAX_PRODUCTIVITY_PENALTY), "Sustained food shortage across 2+ huts must apply -15%% penalty (got %.3f)" % sim.citizen_needs.productivity_penalty)
	_assert(sim.citizen_needs.productivity_bonus <= -0.149, "Net productivity bonus must be -15%% (got %.3f)" % sim.citizen_needs.productivity_bonus)
	_assert(sim.citizen_needs.mood_state == CitizenNeedsSystem.MoodState.UNHAPPY, "Mood must be UNHAPPY during active essential shortage")
	_assert(sim.get_building_production_speed_multiplier(kiln) < 0.90, "Workshop production speed must reflect -15%% citizen morale penalty (got %.3f)" % sim.get_building_production_speed_multiplier(kiln))
	_assert(sim.citizen_needs.get_house_missing_essential_items(DataRegistry.BUILDING_WORKER_HUT).has(&"dates"), "Worker hut must report missing essential basic food badge")

	var has_notif := false
	for n in sim.notifications.active:
		if n["group_key"] == &"citizen_need_worker_basic_food":
			has_notif = true
			break
	_assert(has_notif, "Sustained essential shortage must push grouped citizen_need_worker_basic_food notification")

	var diag := DiagnosticsAnalyzer.analyze(sim)
	var has_diag := false
	for issue in diag:
		if int(issue["code"]) == DiagnosticsAnalyzer.IssueCode.CITIZEN_NEEDS_UNMET:
			has_diag = true
			break
	_assert(has_diag, "DiagnosticsAnalyzer must report CITIZEN_NEEDS_UNMET during essential shortage")

	# Save/load preserves unmet essential timer!
	var payload := SaveManager.serialize_simulation(sim)
	var rel := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(rel, payload), "Save with unmet essential timer must deserialize cleanly")
	_assert(rel.citizen_needs.productivity_penalty >= 0.14, "Reloaded simulation must preserve active essential shortage penalty")

	# Supplying Fish alone satisfies basic food for Worker Huts, lifting penalty & resolving notification!
	sim.shared_warehouse_pool[&"fish"] = 20
	for _i in range(3):
		sim.citizen_needs.evaluate(sim, 3.0)
	_assert(sim.citizen_needs.productivity_penalty <= 0.001, "Supplying Fish must immediately clear worker basic food penalty")
	_assert(sim.citizen_needs.mood_state != CitizenNeedsSystem.MoodState.UNHAPPY, "Mood must leave UNHAPPY once essential food is supplied")
	var still_notified := false
	for n in sim.notifications.active:
		if n["group_key"] == &"citizen_need_worker_basic_food":
			still_notified = true
			break
	_assert(not still_notified, "Resolving essential shortage must auto-clear its grouped notification")

	# Verify all 3 generated mood PNG assets load cleanly via AssetLibrary!
	_assert(AssetLibrary.get_ui_icon(&"mood_happy") != null, "mood_happy.png must load via AssetLibrary")
	_assert(AssetLibrary.get_ui_icon(&"mood_neutral") != null, "mood_neutral.png must load via AssetLibrary")
	_assert(AssetLibrary.get_ui_icon(&"mood_unhappy") != null, "mood_unhappy.png must load via AssetLibrary")


func test_terrain_constraints_and_geography() -> void:
	var sim := _new_sim(1337)
	var base := sim.world_gen.mastaba_origin + Vector2i(10, -8)
	_prepare_pad(sim, base, Vector2i(12, 10))

	# 1. Sandstone Mesa Rock blocks BOTH buildings and roads!
	var rock_cell := base + Vector2i(0, 0)
	sim.grid.set_terrain(rock_cell, WorldGrid.TERRAIN_ROCK)
	var rock_road := sim.grid.can_place_road(rock_cell, WorldGrid.ROAD_DIRT)
	_assert(not bool(rock_road["ok"]), "TERRAIN_ROCK must block road placement")
	var rock_bld := sim.can_place_building(DataRegistry.BUILDING_WORKER_HUT, rock_cell, false)
	_assert(not bool(rock_bld["ok"]), "TERRAIN_ROCK must block building placement")

	# 2. Shifting Dunes block buildings, but ALLOW roads!
	var dune_cell := base + Vector2i(3, 0)
	sim.grid.set_terrain(dune_cell, WorldGrid.TERRAIN_DUNE)
	var dune_bld := sim.can_place_building(DataRegistry.BUILDING_WORKER_HUT, dune_cell, false)
	_assert(not bool(dune_bld["ok"]), "TERRAIN_DUNE must block building placement")
	var dune_road := sim.grid.can_place_road(dune_cell, WorldGrid.ROAD_DIRT)
	_assert(bool(dune_road["ok"]), "TERRAIN_DUNE must allow road placement for Sahara logistics")

	# 3. Fertile Nile Silt grants +25% bonus to farms, while blocking Monuments!
	var fert_cell := base + Vector2i(0, 4)
	sim.grid.set_terrain(fert_cell, WorldGrid.TERRAIN_FERTILE)
	sim.grid.set_terrain(fert_cell + Vector2i(1, 0), WorldGrid.TERRAIN_FERTILE)
	sim.grid.set_terrain(fert_cell + Vector2i(0, 1), WorldGrid.TERRAIN_FERTILE)
	sim.grid.set_terrain(fert_cell + Vector2i(1, 1), WorldGrid.TERRAIN_FERTILE)
	var mon_check := sim.can_place_building(DataRegistry.BUILDING_MASTABA, fert_cell, false)
	_assert(not bool(mon_check["ok"]), "Monuments must be blocked on soft TERRAIN_FERTILE alluvial soil")

	# Place wheat field near water or check fertility speed bonus directly on a fertile pad
	var water_c := fert_cell + Vector2i(-1, 0)
	sim.grid.set_terrain(water_c, WorldGrid.TERRAIN_WATER)
	var farm := sim.place_building(DataRegistry.BUILDING_WHEAT_FIELD, fert_cell, false, false, true)
	_assert(farm != null, "Wheat field must place cleanly on TERRAIN_FERTILE near water")
	_assert(sim.has_fertile_soil_bonus(farm), "Wheat field on TERRAIN_FERTILE must receive fertile soil bonus")

	# 4. Blocking ruins vs auto-clearing micro-decor!
	var ruins_cell := base + Vector2i(6, 0)
	sim.grid.set_decor(ruins_cell, &"ruins", 0, 1.0, Vector2.ZERO)
	_assert(not bool(sim.grid.can_place_road(ruins_cell, WorldGrid.ROAD_DIRT)["ok"]), "Permanent ancient ruins must block roads")
	_assert(not bool(sim.can_place_building(DataRegistry.BUILDING_WORKER_HUT, ruins_cell, false)["ok"]), "Permanent ancient ruins must block buildings")

	var micro_cell := base + Vector2i(6, 4)
	sim.grid.set_decor(micro_cell, &"micro_grass", 0, 1.0, Vector2.ZERO)
	_assert(bool(sim.grid.can_place_road(micro_cell, WorldGrid.ROAD_DIRT)["ok"]), "Light micro-decor must not block roads")
	sim.grid.set_road(micro_cell, WorldGrid.ROAD_DIRT)
	_assert(not sim.grid.has_decor(micro_cell), "Placing a road over micro-decor must auto-clear it")

	var micro_bld_cell := base + Vector2i(8, 4)
	sim.grid.set_decor(micro_bld_cell, &"micro_scrub", 1, 1.0, Vector2.ZERO)
	var hut := sim.place_building(DataRegistry.BUILDING_WORKER_HUT, micro_bld_cell, false, false, true)
	_assert(hut != null and not sim.grid.has_decor(micro_bld_cell), "Placing a building over micro-decor must auto-clear it")

	# 5. Procedural world generator creates fertile soil, rocks, dunes, and decor across chunks!
	sim.world_gen.ensure_chunks_in_radius(sim.world_gen.spawn_cell, 45.0, sim.grid)
	var n_fert := 0
	var n_rock := 0
	var n_dune := 0
	for k in sim.grid.terrain_tiles:
		var t: StringName = sim.grid.terrain_tiles[k]
		if t == WorldGrid.TERRAIN_FERTILE:
			n_fert += 1
		elif t == WorldGrid.TERRAIN_ROCK:
			n_rock += 1
		elif t == WorldGrid.TERRAIN_DUNE:
			n_dune += 1
	_assert(n_fert > 20, "Procedural world must generate fertile Nile silt cells (got %d)" % n_fert)
	_assert(n_rock > 5, "Procedural world must generate sandstone mesa rock clusters (got %d)" % n_rock)
	_assert(n_dune > 10, "Procedural world must generate shifting desert dunes (got %d)" % n_dune)
	_assert(not sim.grid.decor.is_empty(), "Procedural world must generate ruins & micro-decor")

	# 6. Save/load preserves new terrain types & decor cleanly!
	var payload := SaveManager.serialize_simulation(sim)
	var rel := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(rel, payload), "Save with new terrain & decor must deserialize cleanly")
	_assert(rel.grid.is_rock(rock_cell) and rel.grid.is_dune(dune_cell) and rel.grid.is_fertile(fert_cell), "Reloaded grid must preserve rock, dune, and fertile terrains")
	_assert(rel.grid.get_decor_kind(ruins_cell) == &"ruins", "Reloaded grid must preserve permanent ancient ruins decor")

	# 7. Verify generated terrain & obstacle PNG assets load via AssetLibrary!
	_assert(AssetLibrary.get_tile_texture(&"fertile_silt_tile") != null, "fertile_silt_tile.png must load via AssetLibrary")
	_assert(AssetLibrary.get_tile_texture(&"desert_dune_tile") != null, "desert_dune_tile.png must load via AssetLibrary")
	_assert(AssetLibrary.get_tile_texture(&"rocks_mesa") != null, "rocks_mesa.png must load via AssetLibrary")
	_assert(AssetLibrary.get_tile_texture(&"ruins_obstacles") != null, "ruins_obstacles.png must load via AssetLibrary")


func test_nile_two_banks_split_and_crossing() -> void:
	var sim := _new_sim(1337)
	var wg := sim.world_gen
	var spawn_y := wg.spawn_cell.y
	var nile_cx := wg.get_nile_center_x(spawn_y)
	_assert(nile_cx > 50.0 and nile_cx < 110.0, "Nile must run down the middle of the map (got cx=%.1f)" % nile_cx)
	_assert(wg.get_bank_for_cell(wg.spawn_cell) == 0, "Player spawn must be on East Bank (bank 0)")

	# 1. Copper strictly on East Bank (Era II); Tin & Gold strictly on West Bank (Eras III-IV)!
	var copper_east := 0
	var tin_west := 0
	var gold_west := 0
	for v in wg.get_macro_veins():
		var vc: Vector2 = v["center"]
		var bank := wg.get_bank_for_cell(Vector2i(int(vc.x), int(vc.y)))
		var iid: StringName = v["item_id"]
		if iid == DataRegistry.ITEM_COPPER_ORE:
			_assert(bank == 0, "Copper vein must be on East Bank (bank 0)")
			copper_east += 1
		elif iid == DataRegistry.ITEM_TIN_ORE:
			_assert(bank == 1, "Tin vein must be on West Bank (bank 1)")
			tin_west += 1
		elif iid == DataRegistry.ITEM_GOLD_ORE:
			_assert(bank == 1, "Gold vein must be on West Bank (bank 1)")
			gold_west += 1
	_assert(copper_east >= 3 and tin_west >= 3 and gold_west >= 3, "Must have Copper on East Bank and Tin/Gold on West Bank")

	# 2. Separate shared warehouse pools per bank (East vs West)!
	var west_cell := Vector2i(int(floor(wg._get_nile_west_bank(spawn_y))) - 10, spawn_y)
	wg.ensure_chunks_in_radius(west_cell, 10.0, sim.grid)
	_prepare_pad(sim, west_cell, Vector2i(4, 4))
	var west_wh := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, west_cell, false, false, true)
	_assert(west_wh != null and sim.get_bank_for_cell(west_wh.origin) == 1, "West Bank warehouse must place cleanly on bank 1")
	west_wh.add_input(DataRegistry.ITEM_TIN_ORE, 25)
	_assert(int(sim.west_warehouse_pool.get(DataRegistry.ITEM_TIN_ORE, 0)) == 25, "West warehouse must store Tin in West Bank pool")
	_assert(int(sim.shared_warehouse_pool.get(DataRegistry.ITEM_TIN_ORE, 0)) == 0, "East Bank pool must NOT magically receive West Bank Tin!")
	_assert(sim.get_warehouse_stock(DataRegistry.ITEM_TIN_ORE) == 25, "Global warehouse stock summary must count West Bank Tin without double-counting")

	# 3. Save/load preserves both East and West warehouse pools independently!
	var payload := SaveManager.serialize_simulation(sim)
	var rel := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(rel, payload), "Save with dual-bank warehouse pools must deserialize cleanly")
	_assert(int(rel.west_warehouse_pool.get(DataRegistry.ITEM_TIN_ORE, 0)) == 25 and int(rel.shared_warehouse_pool.get(DataRegistry.ITEM_TIN_ORE, 0)) == 0, "Reloaded world must keep East and West pools strictly separate")

	# 4. River Port reveals opposite bank & allows Nile crossing!
	sim.unlocked_techs[&"primitive_navigation"] = true
	var east_shore_x := int(ceil(wg._get_nile_east_bank(spawn_y))) + 1
	var port_orig := Vector2i(east_shore_x, spawn_y)
	_prepare_pad(sim, port_orig, Vector2i(3, 3))
	# Ensure water directly west of port_orig
	sim.grid.set_terrain(port_orig + Vector2i(-1, 0), WorldGrid.TERRAIN_WATER)
	var east_port := sim.place_building(DataRegistry.BUILDING_RIVER_PORT, port_orig, false, false, true)
	_assert(east_port != null, "East River Port must place cleanly on Nile shore")
	var cross_res := sim.cross_nile_from_port(east_port.id)
	_assert(bool(cross_res["ok"]) and int(cross_res["bank"]) == 1, "Crossing from East River Port must land on West Bank (bank 1)")
	_assert(sim.sector_manager.is_cell_discovered(cross_res["cell"] as Vector2i), "Crossing must reveal landing zone on West Bank")

	# 5. Era 3-4 maritime trade offers (Punt Tin, Kush Gold) require a River Port, not a land Trading Post!
	sim.unlocked_techs[DataRegistry.TECH_LOGISTICS] = true
	var tp_cell := wg.mastaba_origin + Vector2i(10, 6)
	_prepare_pad(sim, tp_cell, Vector2i(4, 4))
	var tp := sim.place_building(DataRegistry.BUILDING_TRADING_POST, tp_cell, false, false, true)
	_assert(tp != null, "Land trading post must place cleanly")
	_assert(sim.trade.create_contract(sim, tp.id, &"punt_tin") == -1, "Land trading post must NOT allow maritime-only Punt Tin contract")
	_assert(sim.trade.create_contract(sim, east_port.id, &"punt_tin") > 0, "River Port MUST allow maritime Punt Tin contract")

	# 6. Automatic cross-Nile construction supply ferry: founding a West Bank River Port is funded & built automatically from East Bank!
	sim.shared_warehouse_pool[DataRegistry.ITEM_BRICK] = 60
	sim.shared_warehouse_pool[&"planks"] = 30
	var west_shore_x := int(floor(wg._get_nile_west_bank(spawn_y))) - 3
	var w_port_orig := Vector2i(west_shore_x, spawn_y)
	_prepare_pad(sim, w_port_orig, Vector2i(3, 3))
	sim.grid.set_terrain(w_port_orig + Vector2i(3, 0), WorldGrid.TERRAIN_WATER)
	var west_port := sim.place_building(DataRegistry.BUILDING_RIVER_PORT, w_port_orig, false, true, false)
	_assert(west_port != null and west_port.is_under_construction, "West River Port blueprint must place under construction across the Nile")
	# Tick river logistics so the automatic supply skiff loads from East Bank, sails across, and completes the West Port!
	for _i in range(40):
		sim.river_logistics.tick(sim, 0.5)
	_assert(not west_port.is_under_construction, "Automatic cross-Nile supply ferry must deliver materials and complete West Bank River Port with zero manual round trips")

	# 7. Monument Barge & Maritime Expedition (Byblos) + Tier 3 Noble Villa!
	var barge_res := sim.river_logistics.dispatch_monument_barge(sim, east_port.id)
	_assert(bool(barge_res["ok"]) and int(barge_res["loaded"]) > 0, "Monument Barge must dispatch bricks from East Bank to active Monument")
	for _i in range(12):
		sim.river_logistics.tick(sim, 0.5)
	var mon_b := sim.get_monument_building()
	_assert(mon_b != null and mon_b.get_delivered_count(DataRegistry.ITEM_BRICK) > 0, "Monument Barge must deliver bricks directly to Monument")

	sim.shared_warehouse_pool[DataRegistry.ITEM_CUT_STONE] = 24
	var exp_res := sim.river_logistics.launch_maritime_expedition(sim, east_port.id, &"byblos")
	_assert(bool(exp_res["ok"]), "Byblos maritime expedition must launch cleanly")
	sim.river_logistics.tick(sim, 65.0)
	_assert(sim.river_logistics.total_expeditions_completed == 1 and east_port.get_input_count(&"planks") >= 24, "Completed Byblos expedition must deliver 24 planks to River Port")

	var nv_data := sim.registry.get_building(DataRegistry.BUILDING_NOBLE_VILLA)
	_assert(nv_data != null and nv_data.housing_capacity == 26, "Noble Villa Tier 3 housing must be registered with +26 base capacity")
	_assert(sim.registry.get_building(DataRegistry.BUILDING_ARTISAN_HOUSE).upgrade_to_id == DataRegistry.BUILDING_NOBLE_VILLA, "Artisan House must upgrade in-place to Noble Villa")
	_assert(AssetLibrary.get_building_sprite(&"noble_villa") != null, "noble_villa.png building sprite must load via AssetLibrary")

	# 8. Pharaoh Edicts (2-choice dilemmas) & Urban Beautification Ornaments + Expedition Save Persistence!
	var ed := sim.edicts.offer_next_edict(sim)
	_assert(not ed.is_empty() and not sim.edicts.pending_edict.is_empty(), "PharaohEdictSystem must offer a royal edict")
	var ed_res := sim.edicts.resolve_edict(sim, true)
	_assert(bool(ed_res["ok"]) and sim.edicts.active_speed_bonus > 0.0 and sim.edicts.total_resolved == 1, "Resolving edict option A must apply royal speed buff & increment counter")
	var ed_save := SaveManager.serialize_simulation(sim)
	var ed_rel := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(ed_rel, ed_save), "Save with active edict buff must deserialize cleanly")
	_assert(ed_rel.edicts.total_resolved == 1 and ed_rel.edicts.active_speed_bonus > 0.0, "Reloaded simulation must preserve active edict buff")

	for orn_id in [DataRegistry.BUILDING_ROYAL_GARDEN, DataRegistry.BUILDING_SPHINX_STATUE, DataRegistry.BUILDING_ROYAL_BASIN]:
		var od := sim.registry.get_building(orn_id)
		_assert(od != null and od.footprint == Vector2i(1, 1) and od.service_radius > 0, "Urban ornament %s must be registered as 1x1 civic service" % String(orn_id))

	# 9. Hard-earned Pharaonic Achievements: strictly locked at start, speedrun & Hard mode checks!
	_assert(sim.achievements.get_unlocked_count() == 0, "No hard-earned achievement may unlock trivially at game start")
	sim.victory_achieved_flag = true
	sim.sim_time = 7500.0 # > 120 min -> must NOT unlock architecte_eclair!
	sim.achievements.evaluate(sim)
	_assert(not sim.achievements.is_unlocked(&"architecte_eclair"), "Architecte Éclair must NOT unlock if sim_time > 120 min")
	sim.sim_time = 6600.0 # 110 min <= 120 min -> MUST unlock architecte_eclair!
	sim.achievements.evaluate(sim)
	_assert(sim.achievements.is_unlocked(&"architecte_eclair"), "Architecte Éclair must unlock when Great Pyramid is completed under 120 min")
	_assert(not sim.achievements.is_unlocked(&"pharaon_implacable"), "Règne d'Airain must NOT unlock in Standard mode")
	sim.game_mode.apply_preset(GameModeConfig.PRESET_HARD)
	sim.achievements.evaluate(sim)
	_assert(sim.achievements.is_unlocked(&"pharaon_implacable"), "Règne d'Airain must unlock when Great Pyramid is completed in Hard mode")
	var ach_save := SaveManager.serialize_simulation(sim)
	var ach_rel := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(ach_rel, ach_save), "Save with unlocked achievements must deserialize cleanly")
	_assert(ach_rel.achievements.is_unlocked(&"architecte_eclair") and ach_rel.achievements.is_unlocked(&"pharaon_implacable"), "Reloaded simulation must preserve unlocked achievements")


func test_anno_civic_services_and_balance_ratios() -> void:
	var sim := _new_sim(1337)
	sim.unlocked_techs[DataRegistry.TECH_LOGISTICS] = true
	var base := sim.world_gen.mastaba_origin + Vector2i(8, -6)
	_prepare_pad(sim, base, Vector2i(14, 8))
	var hut := sim.place_building(DataRegistry.BUILDING_WORKER_HUT, base, false, false, true)
	var well := sim.place_building(DataRegistry.BUILDING_CITY_WELL, base + Vector2i(4, 0), false, false, true)
	var bazaar := sim.place_building(DataRegistry.BUILDING_BAZAAR, base + Vector2i(8, 0), false, false, true)
	_assert(hut != null and well != null and bazaar != null, "Hut, City Well, and Bazaar must place cleanly")

	# Disconnected: 0 civic bonus!
	sim._refresh_road_network()
	sim.citizen_needs.evaluate(sim, 3.0)
	_assert(sim.citizen_needs.get_house_service_bonus_pop(hut) == 0, "Unconnected civic services must grant 0 bonus")

	# Connect via road within 14 tiles -> Well (+1) + Bazaar (+2) = +3 bonus workers!
	_place_road_line(sim, base + Vector2i(0, 3), base + Vector2i(10, 3), WorldGrid.ROAD_DIRT, false)
	_place_road_line(sim, base + Vector2i(0, 2), base + Vector2i(0, 3), WorldGrid.ROAD_DIRT, false)
	_place_road_line(sim, base + Vector2i(4, 2), base + Vector2i(4, 3), WorldGrid.ROAD_DIRT, false)
	sim._refresh_road_network()
	sim.citizen_needs.evaluate(sim, 3.0)
	_assert(sim.citizen_needs.get_service_served_count(well.id) == 1, "City Well must serve 1 connected house")
	_assert(sim.citizen_needs.get_service_served_count(bazaar.id) == 1, "Bazaar must serve 1 connected house")
	_assert(sim.citizen_needs.get_house_service_bonus_pop(hut) == 3, "Well (+1) + Bazaar (+2) must grant +3 civic bonus workers (got %d)" % sim.citizen_needs.get_house_service_bonus_pop(hut))
	_assert(sim.get_housing_population() == 9, "Housing pop with Well + Bazaar must be 6 + 3 = 9 (got %d)" % sim.get_housing_population())

	# A5 theoretical chain balance summary (dates demand from 1 Worker Hut = 0.5/min)
	var bal := CitizenNeedsSystem.get_item_balance_summary(sim, &"dates")
	_assert(is_equal_approx(float(bal["citizen_demand_per_min"]), 0.5), "1 Worker Hut must report 0.5/min dates citizen demand (got %.2f)" % float(bal["citizen_demand_per_min"]))
	_assert(float(bal["net_per_min"]) < 0.0, "With 0 Date Groves and 1 Worker Hut, dates net balance must be negative")


func test_anno_automatic_workshop_workforce() -> void:
	var sim := _new_sim(1337)
	var base := sim.world_gen.mastaba_origin + Vector2i(8, -6)
	_prepare_pad(sim, base, Vector2i(18, 12))
	_place_road_line(sim, base + Vector2i(0, 2), base + Vector2i(16, 2), WorldGrid.ROAD_DIRT, false)
	_place_road_line(sim, base + Vector2i(0, 6), base + Vector2i(16, 6), WorldGrid.ROAD_DIRT, false)
	# Place 4 road-connected Brick Workshops (1 assigned worker each = 4 assigned out of 10 base pop)
	for i in range(4):
		sim.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, base + Vector2i(i * 3, 0), false, false, true)
	sim._refresh_road_network()
	_assert(sim.get_assigned_workforce() == 4, "4 active workshops must assign 4 workers (got %d)" % sim.get_assigned_workforce())
	_assert(is_equal_approx(sim.get_workforce_efficiency(), 1.0), "Efficiency must be 100% when pop >= assigned")
	_assert(sim.get_hauler_population_cap() == 6, "Free haulers/builders must be 10 - 4 = 6 (got %d)" % sim.get_hauler_population_cap())

	# Overbuild to 12 workshops (12 assigned > 10 pop) -> graceful slowdown (~83%), >=4 haulers preserved!
	for i in range(4):
		sim.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, base + Vector2i(i * 3, 3), false, false, true)
	for i in range(4):
		sim.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, base + Vector2i(i * 3, 7), false, false, true)
	sim._refresh_road_network()
	_assert(sim.get_assigned_workforce() == 12, "12 active workshops must require 12 assigned workers (got %d)" % sim.get_assigned_workforce())
	_assert(sim.get_workforce_efficiency() < 0.90 and sim.get_workforce_efficiency() >= 0.80, "10/12 pop must yield ~83%% efficiency (got %.2f)" % sim.get_workforce_efficiency())
	_assert(sim.get_hauler_population_cap() == 4, "Softlock guard must always preserve 4 Royal Camp haulers/builders")

	# Adding a Worker Hut (+6 -> 16 pop) immediately restores 100% efficiency!
	sim.place_building(DataRegistry.BUILDING_WORKER_HUT, base + Vector2i(13, 0), false, false, true)
	sim._refresh_road_network()
	_assert(is_equal_approx(sim.get_workforce_efficiency(), 1.0), "Adding Worker Hut must restore 100% workshop efficiency")


func test_anno_sustainable_deposits_and_extraction_radius() -> void:
	var sim := _new_sim(1337)
	_assert(sim.sustainable_deposits, "Anno mode must default to sustainable deposits")
	var base := sim.world_gen.mastaba_origin + Vector2i(10, -8)
	_prepare_pad(sim, base, Vector2i(16, 10))
	# Clear any stray deposits in a wide box so our distance checks are exact
	for dy in range(-5, 14):
		for dx in range(-5, 20):
			var c := base + Vector2i(dx, dy)
			if sim.grid.is_in_bounds(c):
				sim.grid.set_deposit(c, &"")
	var dep_cell := base + Vector2i(0, 2)
	sim.grid.set_deposit(dep_cell, DataRegistry.ITEM_CLAY, 50, 50)

	# 1. Extractor placed 3 tiles away (NOT adjacent!) MUST succeed within 4-tile radius!
	var ext := sim.place_building(DataRegistry.BUILDING_CLAY_EXTRACTOR, base + Vector2i(3, 1), false, false, true)
	_assert(ext != null, "Clay extractor 3 tiles away from deposit must place cleanly within 4-tile Anno radius")
	for _i in range(120):
		sim.tick(0.25)
	_assert(ext.get_output_count(DataRegistry.ITEM_CLAY) >= 4, "Extractor within 4-tile radius must harvest clay")
	_assert(sim.grid.get_deposit_amount(dep_cell) == 50, "Sustainable Anno deposit must NEVER deplete (stay at 50)")

	# 2. Extractor placed 7 tiles away from any clay deposit must be refused!
	var far_chk := sim.can_place_building(DataRegistry.BUILDING_CLAY_EXTRACTOR, base + Vector2i(7, 1), false)
	_assert(not bool(far_chk["ok"]), "Clay extractor 7 tiles away must be refused outside 4-tile radius")

	# 3. Nile Fish School within 4 tiles grants +50% Rich Fishing Grounds bonus to Fishery!
	var f_base := base + Vector2i(10, 4)
	sim.grid.set_terrain(f_base + Vector2i(-1, 0), WorldGrid.TERRAIN_WATER)
	sim.grid.set_terrain(f_base + Vector2i(-1, 1), WorldGrid.TERRAIN_WATER)
	sim.grid.set_deposit(f_base + Vector2i(-1, 0), &"")
	var fishery := sim.place_building(&"fishery", f_base, false, false, true)
	_assert(fishery != null, "Fishery must place adjacent to Nile water")
	var mult_no_fish := sim.get_building_production_speed_multiplier(fishery)
	sim.grid.set_deposit(f_base + Vector2i(-1, 0), &"fish", 6, 6)
	_assert(sim.has_rich_fishing_grounds(fishery), "Fishery near fish school must detect Rich Fishing Grounds")
	var mult_with_fish := sim.get_building_production_speed_multiplier(fishery)
	_assert(is_equal_approx(mult_with_fish, mult_no_fish * 1.5), "Fish school must boost Fishery production speed by +50%% (got %.2f vs %.2f)" % [mult_with_fish, mult_no_fish])


func test_v1_display_and_keybinding_options() -> void:
	var sm_script := preload("res://scripts/core/settings_manager.gd")
	var sm: Node = sm_script.new()
	var tmp_path := "user://test_v1_settings.cfg"

	# Display modes & UI scale
	sm.set_window_mode(sm.DISPLAY_BORDERLESS)
	_assert(sm.window_mode == sm.DISPLAY_BORDERLESS and sm.fullscreen, "Borderless mode must synchronize fullscreen flag")
	sm.set_window_mode(sm.DISPLAY_WINDOWED)
	_assert(sm.window_mode == sm.DISPLAY_WINDOWED and not sm.fullscreen, "Windowed mode must clear fullscreen flag")
	sm.set_ui_scale(1.15)
	_assert(is_equal_approx(sm.ui_scale, 1.15), "UI scale must clamp and snap cleanly to 1.15")
	sm.set_ui_scale(2.5)
	_assert(is_equal_approx(sm.ui_scale, sm.UI_SCALE_MAX), "UI scale must clamp to UI_SCALE_MAX")

	# Keyboard layouts & custom remapping
	sm.apply_keyboard_layout(&"qwerty")
	_assert(sm.get_key_for_action(&"move_up") == KEY_W and sm.get_key_for_action(&"move_left") == KEY_A, "QWERTY preset must map W/A")
	sm.apply_keyboard_layout(&"azerty")
	_assert(sm.get_key_for_action(&"move_up") == KEY_Z and sm.get_key_for_action(&"move_left") == KEY_Q, "AZERTY preset must map Z/Q")
	sm.set_key_for_action(&"interact", KEY_F)
	_assert(sm.matches_action_key(&"interact", KEY_F) and not sm.matches_action_key(&"interact", KEY_E), "Custom interact keybinding must match KEY_F")
	_assert(sm.matches_action_key(&"focus_monument", KEY_HOME), "Focus monument must keep KEY_HOME fallback")

	# Save & reload round-trip
	_assert(sm.save_settings(tmp_path), "SettingsManager must save v1 display & keybinding settings")
	var sm2: Node = sm_script.new()
	_assert(sm2.load_settings(tmp_path), "SettingsManager must reload v1 display & keybinding settings")
	_assert(is_equal_approx(sm2.ui_scale, sm.UI_SCALE_MAX), "Reloaded settings must preserve ui_scale")
	_assert(sm2.get_key_for_action(&"interact") == KEY_F, "Reloaded settings must preserve remapped interact key")

	if FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))
	sm.free()
	sm2.free()

	# Anno-style Workforce Shortage diagnostics & notification check
	var sim := _new_sim(1337)
	var base := sim.world_gen.mastaba_origin + Vector2i(8, -10)
	_prepare_pad(sim, base, Vector2i(26, 12))
	_place_road_line(sim, base + Vector2i(0, 2), base + Vector2i(24, 2), WorldGrid.ROAD_DIRT, false)
	for i in range(12):
		var ox := i * 2
		sim.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, base + Vector2i(ox, 0), false, false, true)
	sim._refresh_road_network()
	var diag := sim.get_industrial_diagnostics()
	var found_shortage := false
	for issue in diag:
		if int(issue.get("code", -1)) == DiagnosticsAnalyzer.IssueCode.WORKER_SHORTAGE and "Pénurie" in str(issue.get("title_fr", "")):
			found_shortage = true
			break
	_assert(found_shortage, "DiagnosticsAnalyzer must flag Anno-style workforce shortage when assigned > total population")
	sim.sim_time = 60.0
	sim._check_workforce_shortage_alert()
	var found_notif := false
	for n in sim.notifications.active:
		if n.get("group_key", &"") == &"workforce_shortage":
			found_notif = true
			break
	_assert(found_notif, "SimulationEngine must push workforce_shortage notification when workshops are understaffed")

	# FR / EN Localization check
	var prev_loc := TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	_assert(Locale.is_en(), "Locale.is_en() must return true when locale is 'en'")
	_assert(Locale.t("Continuer") == "Continue", "Locale.t must translate main menu strings to English")
	_assert(sim.registry.get_item_display_name(&"brick") == "Brick", "DataRegistry must translate item names in English")
	_assert(sim.registry.get_building_display_name(&"noble_villa") == "Noble Villa", "DataRegistry must translate building names in English")
	TranslationServer.set_locale("fr")
	_assert(not Locale.is_en() and Locale.t("Continuer") == "Continuer", "Locale.t must return French strings in 'fr' locale")
	TranslationServer.set_locale(prev_loc)

	# Interactive Tutorial Mode check & save/load persistence
	var t_sim := _new_sim(4242)
	t_sim.tutorial.reset(true)
	_assert(t_sim.tutorial.active and t_sim.tutorial.current_step_index == 0, "Tutorial must start active at step 0")
	_assert(not t_sim.tutorial.evaluate(t_sim), "Step 0 must not complete before player moves")
	t_sim.tutorial.player_moved_enough = true
	_assert(t_sim.tutorial.evaluate(t_sim) and t_sim.tutorial.current_step_index == 1, "Moving must advance tutorial to step 1 (Clay Pit)")
	t_sim.tutorial.skip_current_step()
	_assert(t_sim.tutorial.current_step_index == 2, "Skip must advance tutorial cleanly")
	var t_save := SaveManager.serialize_simulation(t_sim)
	var t_rel := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(t_rel, t_save), "Tutorial save must deserialize cleanly")
	_assert(t_rel.tutorial.active and t_rel.tutorial.current_step_index == 2, "Reloaded tutorial save must preserve active step")

	# Bandit Camp & POI 2-tile clearance & no-overlap check
	var c_sim := _new_sim(1337)
	_assert(not c_sim.threats.bandit_camps.is_empty() and not c_sim.exploration_pois.pois.is_empty(), "Procedural world must generate bandit camps and POIs")
	for cid in c_sim.threats.bandit_camps:
		var c_orig: Vector2i = c_sim.threats.bandit_camps[cid]["cell"]
		for dy in range(-2, 4):
			for dx in range(-2, 4):
				var cc := c_orig + Vector2i(dx, dy)
				_assert(not c_sim.grid.is_water(cc) and c_sim.grid.get_deposit(cc) == &"" and not c_sim.grid.is_rock(cc), "Bandit camp must keep 2-tile clearance from water, deposits, and rocks")
		var b_chk := c_sim.can_place_building(DataRegistry.BUILDING_WORKER_HUT, c_orig, false)
		_assert(not bool(b_chk["ok"]), "Player must NOT be able to place buildings overlapping a bandit camp")
	for pid in c_sim.exploration_pois.pois:
		var p_cell: Vector2i = c_sim.exploration_pois.pois[pid]["cell"]
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				var cc := p_cell + Vector2i(dx, dy)
				_assert(not c_sim.grid.is_water(cc) and c_sim.grid.get_deposit(cc) == &"" and not c_sim.grid.is_rock(cc), "POI must keep 2-tile clearance from water, deposits, and rocks")
		var p_chk := c_sim.can_place_building(DataRegistry.BUILDING_WORKER_HUT, p_cell, false)
		_assert(not bool(p_chk["ok"]), "Player must NOT be able to place buildings overlapping a POI")

	# Map Profiles & 5-track soundtrack check
	var d_sim := SimulationEngine.new()
	d_sim.setup_starting_map(1337, WorldGenConfig.PROFILE_DELTA)
	_assert(d_sim.world_gen_config.oasis_count == 7 and d_sim.world_gen_config.secondary_branch_count == 4, "Delta map profile must configure lush oases & branches")
	var a_sim := SimulationEngine.new()
	a_sim.setup_starting_map(1337, WorldGenConfig.PROFILE_ARID)
	_assert(a_sim.world_gen_config.gold_veins == 5 and a_sim.world_gen_config.oasis_count == 2, "Arid map profile must configure rich mineral veins & scarce oases")
	var wm_script := preload("res://scripts/view/world_music.gd")
	_assert(wm_script.TRACKS.size() == 5, "Soundtrack must include all 5 Ancient Egyptian tracks")

	# Forests (raw_wood) must NEVER spawn on black fertile Nile silt
	for dep_c in c_sim.grid.deposits:
		if c_sim.grid.get_deposit(dep_c) == &"raw_wood":
			_assert(c_sim.grid.get_terrain(dep_c) != WorldGrid.TERRAIN_FERTILE, "Forest (raw_wood) must never spawn on black fertile Nile silt")

	# Thematic coherence: Date Grove & Fishery must have their own Era 1 root agriculture techs (not Masonry!)
	var t_palm := c_sim.registry.get_tech(&"oases_harvesting")
	var t_fish := c_sim.registry.get_tech(&"nile_fishing")
	_assert(t_palm != null and t_palm.era == 1 and t_palm.prerequisites.is_empty() and c_sim.registry.get_building(&"date_grove").required_tech_id == &"oases_harvesting", "Culture des palmeraies must be an Era 1 root tech unlocking date_grove")
	_assert(t_fish != null and t_fish.era == 1 and t_fish.prerequisites.is_empty() and c_sim.registry.get_building(&"fishery").required_tech_id == &"nile_fishing", "Pêche fluviale must be an Era 1 root tech unlocking fishery")

	# Priority 1 Audit Fix: Bread & Oil must have real producers so all citizen needs are satisfiable!
	var b_bak := c_sim.registry.get_building(DataRegistry.BUILDING_BAKERY)
	_assert(b_bak != null and int(b_bak.output_items.get(&"bread", 0)) >= 2, "Bakery must produce Bread so Artisan & Noble essential food needs are satisfiable")
	var has_oil_rec := false
	for rec in c_sim.registry.get_recipes_for_building(&"grain_mill"):
		if rec.output_items.has(&"oil"):
			has_oil_rec = true
			break
	_assert(has_oil_rec, "Moulin & Pressoir must offer flaxseed Oil pressing recipe")

	# Soft carry capacity boost: 2 base, 3 with animal_transport, 6 for carts
	_assert(c_sim.get_effective_worker_carry_capacity() == 2 and c_sim.balance.cart_carry_capacity == 6, "Foot haulers must carry 2 units and carts 6 units")
	c_sim.unlocked_techs[&"animal_transport"] = true
	_assert(c_sim.get_effective_worker_carry_capacity() == 3, "animal_transport tech must boost foot hauler carry capacity to 3 units")

func test_catalog_feedback() -> void:
	var main: Main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.set_simulation_speed(0)
	var hud := main.hud
	var sim := main.simulation
	hud.set_dock_category(HudController.DOCK_CAT_ROADS)
	await process_frame
	await process_frame
	_assert(hud._dock_scroll.custom_minimum_size.x == 92, "Single road occupies one card")
	for tab: Button in hud._dock_cat_buttons.values():
		_assert(tab.icon != null, "Illustrated category tab")
	var erase: BuildCard = hud._tool_buttons[HudController.TOOL_ERASE]
	_assert(erase.is_danger_tool and erase.visible, "Demolition remains distinct")
	sim.consume_global_stock(&"brick", sim.get_global_stock(&"brick"))
	sim.lifetime_produced[&"brick"] = 20
	hud._refresh_toolbar_styles()
	hud._process(7.0)
	hud.set_dock_category(HudController.DOCK_CAT_PRODUCTION)
	var scribe: BuildCard = hud._tool_buttons[&"scribe_workshop"]
	var kiln: BuildCard = hud._tool_buttons[&"brick_workshop"]
	_assert(scribe._new_marker.visible, "Unseen unlock survives time in another tab")
	_assert(not kiln.is_unaffordable_card and scribe.is_unaffordable_card and not scribe.disabled, "Free starter, inspectable shortage")
	scribe.mouse_entered.emit()
	_assert(not scribe._new_marker.visible, "Hover acknowledges unlock")
	scribe.mouse_exited.emit()
	sim.add_global_stock(&"brick", 100)
	hud._refresh_toolbar_styles()
	_assert(not scribe.is_unaffordable_card and scribe._icon_rect.material == null, "Resupply restores illustration")
	hud.toggle_dock_search()
	hud._dock_search_edit.text = "zzzzzz"
	hud._refresh_toolbar_styles()
	_assert(hud._empty_catalog.visible and erase.visible, "Empty search keeps demolition accessible")
	hud.toggle_dock_search()
	_assert(not hud._empty_catalog.visible, "Search reset restores cards")
	main.queue_free()
	await process_frame

extends SceneTree

var _failures: Array[String] = []


func _initialize() -> void:
	_run_async()


func _run_async() -> void:
	await _run_all_tests()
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


func _run_all_tests() -> void:
	test_data_registry_4_eras_and_obelisk()
	test_sector_map_initial_fog_and_era1_only_start()
	test_survey_obelisk_frontier_placement_delivery_and_reveal()
	test_obelisk_reveals_north_south_and_corners()
	test_terrain_clutter_and_clearing()
	test_exhaustible_deposits_constructible_and_infinite_water()
	test_manual_gathering_and_building_transfers()
	test_player_build_overlap_and_unstuck()
	await test_player_camera_recenter_and_sprint_animation()
	test_building_pause_and_priority_routing()
	test_population_housing_cap_and_upgrade()
	test_worker_construction_and_anti_softlock()
	test_pausing_building_reallocates_workers()
	test_warehouse_full_redistribution_cycle()
	test_compass_tech_hints_and_auto_clear()
	test_new_game_zero_softlock_guarantee()
	test_build_costs_royal_road_incremental_and_refund()
	test_metallurgy_chains_copper_bronze_gold()
	test_carts_multi_unit_and_royal_road_speed()
	test_tier2_workshop_upgrade_in_place()
	test_4_era_tech_bonuses_data_driven()
	test_progressive_tech_funding_and_auto_research()
	test_warehouse_capacity_100_and_no_loops()
	test_save_v3_sectors_obelisk_and_legacy_v1_migration()
	test_french_pluralization_in_costs()
	test_completed_monument_stops_deliveries_recalls_transit_and_agrees_french()
	test_settings_manager_persistence_and_audio_buses()
	await test_three_monuments_great_pyramid_and_victory_screen()
	await test_toolbar_declutter_unlock_flash_and_escape_chain()
	await test_ux_dock_categories_alerts_inspector_actions_and_help()
	await test_minimap_layers_navigation_and_reset()


func test_data_registry_4_eras_and_obelisk() -> void:
	var reg := DataRegistry.load_default()
	_assert(reg.balance != null, "GameBalance should load from data/balance.tres")
	_assert(reg.get_all_item_ids().size() == 15, "Registry should load 15 ItemData files")
	_assert(reg.get_all_building_ids().size() == 26, "Registry should load 26 BuildingData files including housing & survey_obelisk (got %d)" % reg.get_all_building_ids().size())
	_assert(reg.get_all_tech_ids().size() == 16, "Registry should load 16 TechData files")
	_assert(reg.get_building(DataRegistry.BUILDING_SURVEY_OBELISK) != null, "survey_obelisk resource must be registered")
	var r1 := reg.balance.get_obelisk_survey_cost(1)
	var r4 := reg.balance.get_obelisk_survey_cost(4)
	_assert(int(r1.get(DataRegistry.ITEM_BRICK, 0)) == 20 and int(r1.get(DataRegistry.ITEM_PAPYRUS_SCROLL, 0)) == 8, "Ring 1 obelisk cost should be 20 bricks + 8 scrolls")
	_assert(int(r4.get(DataRegistry.ITEM_BRICK, 0)) > int(r1.get(DataRegistry.ITEM_BRICK, 0)), "Ring 4 obelisk cost must scale above Ring 1")


func test_sector_map_initial_fog_and_era1_only_start() -> void:
	var sim := SimulationEngine.new()
	sim.setup_starting_map()

	_assert(sim.grid.playable_bounds == Rect2i(0, 0, 70, 42), "Expanded sector map should be 70x42 tiles")
	_assert(sim.sector_manager.get_all_sectors().size() == 15, "Sector map should have 5x3 = 15 sectors")
	_assert(sim.sector_manager.get_discovered_sectors().size() == 2, "Only 2 starting sectors should be discovered initially")
	_assert(sim.sector_manager.get_undiscovered_sectors().size() == 13, "13 sectors should start veiled in sand fog")

	# Starting discovered sectors must contain ONLY Era I resources (no copper/tin/gold!).
	var start_deps: Array[StringName] = []
	for sc in sim.sector_manager.get_discovered_sectors():
		for d in sim.sector_manager.get_sector_deposits(sim.grid, sc):
			if not start_deps.has(d):
				start_deps.append(d)
	_assert(start_deps.has(DataRegistry.ITEM_CLAY) and start_deps.has(DataRegistry.ITEM_LIMESTONE) and start_deps.has(DataRegistry.ITEM_PAPYRUS_REED), "Starting zone must have Clay, Limestone, and Papyrus Reeds")
	_assert(not start_deps.has(DataRegistry.ITEM_COPPER_ORE) and not start_deps.has(DataRegistry.ITEM_TIN_ORE) and not start_deps.has(DataRegistry.ITEM_GOLD_ORE), "Starting zone must NOT contain Copper, Tin, or Gold")

	# Cannot place roads or buildings inside veiled sector (2, 1).
	var road_chk := sim.can_place_road(Vector2i(30, 18), WorldGrid.ROAD_DIRT)
	_assert(not bool(road_chk["ok"]), "Must block road placement inside veiled sector")
	var bld_chk := sim.can_place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, Vector2i(30, 18), false)
	_assert(not bool(bld_chk["ok"]), "Must block building placement inside veiled sector")


func test_survey_obelisk_frontier_placement_delivery_and_reveal() -> void:
	var sim := SimulationEngine.new()
	sim.setup_starting_map()
	sim.unlocked_techs[DataRegistry.TECH_LOGISTICS] = true
	sim.unlocked_techs[DataRegistry.TECH_COPPER_PROSPECTING] = true
	sim.add_global_stock(DataRegistry.ITEM_BRICK, 100)
	sim.add_global_stock(DataRegistry.ITEM_CUT_STONE, 50)

	# Reject placement away from any fog frontier (interior of discovered Sector (1,1)).
	var bad_chk := sim.can_place_building(DataRegistry.BUILDING_SURVEY_OBELISK, Vector2i(18, 20))
	_assert(not bool(bad_chk["ok"]), "Obelisk must be rejected when not touching a veiled sector frontier")

	# Place Obelisk flush against eastern frontier (x=26..27 touches veiled Sector (2,1) at x=28!).
	var ob := sim.place_building(DataRegistry.BUILDING_SURVEY_OBELISK, Vector2i(26, 18))
	_assert(ob != null, "Obelisk should place cleanly on discovered cells bordering veiled Sector (2,1)")
	_assert(ob.survey_target_sector == Vector2i(2, 1), "Obelisk should target veiled Sector (2,1)")
	_assert(not ob.survey_completed, "Obelisk should start awaiting deliveries")

	# Connect a warehouse loaded with bricks & scrolls to the obelisk (routing cleanly around palm at 25,16)!
	var wh := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, Vector2i(22, 15))
	_assert(wh != null, "Warehouse should place in discovered Sector (1,1)")
	wh.add_input(DataRegistry.ITEM_BRICK, 25)
	wh.add_input(DataRegistry.ITEM_PAPYRUS_SCROLL, 12)
	for x in range(24, 27):
		sim.place_road(Vector2i(x, 15), WorldGrid.ROAD_DIRT)
	sim.place_road(Vector2i(26, 16), WorldGrid.ROAD_DIRT)
	sim.place_road(Vector2i(26, 17), WorldGrid.ROAD_DIRT)
	sim.tick(0.05)
	_assert(wh.road_connected and ob.road_connected, "Warehouse and Obelisk must be road-connected")

	var revealed_sectors: Array[Vector2i] = []
	sim.sector_discovered.connect(func(sec: Vector2i, _name: String, _deps: Array[StringName]) -> void:
		revealed_sectors.append(sec)
	)

	for _i in range(1000):
		sim.tick(0.2)
		if ob.survey_completed:
			break

	_assert(ob.survey_completed, "Workers delivering bricks & scrolls must complete Obelisk survey")
	_assert(sim.sector_manager.is_sector_discovered(Vector2i(2, 1)), "Sector (2,1) must be discovered after Obelisk completion")
	_assert(sim.sector_manager.is_sector_discovered(Vector2i(1, 0)), "North Sector (1,0) must also be discovered by Obelisk at (26,18)")
	_assert(sim.sector_manager.is_sector_discovered(Vector2i(1, 2)), "South Sector (1,2) must also be discovered by Obelisk at (26,18)")
	_assert(revealed_sectors.has(Vector2i(2, 1)) and revealed_sectors.has(Vector2i(1, 0)) and revealed_sectors.has(Vector2i(1, 2)), "sector_discovered signal must emit for East, North, and South sectors")

	# Copper Mine cannot be placed directly ON the deposit, only adjacent to it on open discovered sand!
	var on_deposit_check := sim.can_place_building(DataRegistry.BUILDING_COPPER_MINE, Vector2i(31, 18), false)
	_assert(not bool(on_deposit_check["ok"]), "Building directly on a deposit must be forbidden")
	var road_on_deposit_check := sim.can_place_road(Vector2i(31, 18), WorldGrid.ROAD_DIRT)
	_assert(not bool(road_on_deposit_check["ok"]), "Road directly on a deposit must be forbidden")
	var cmine := sim.place_building(DataRegistry.BUILDING_COPPER_MINE, Vector2i(31, 16), false, false)
	_assert(cmine != null, "Copper mine must be placeable adjacent to Copper in Sector (2,1) once fog is cleared")

	# Removing completed Obelisk refunds 100% (10 bricks) and keeps Sector (2,1) revealed.
	var bricks_before := sim.get_global_stock(DataRegistry.ITEM_BRICK)
	sim.remove_building(ob.id)
	_assert(sim.get_global_stock(DataRegistry.ITEM_BRICK) == bricks_before + 10, "Removing Obelisk must refund 10 bricks")
	_assert(sim.sector_manager.is_sector_discovered(Vector2i(2, 1)), "Removing Obelisk must keep revealed sector permanently discovered")


func test_compass_tech_hints_and_auto_clear() -> void:
	var sim := SimulationEngine.new()
	sim.setup_starting_map()
	_assert(sim.get_active_compass_hints().is_empty(), "No compass hints should appear before unlocking prospecting techs")

	sim.unlocked_techs[DataRegistry.TECH_COPPER_PROSPECTING] = true
	var hints := sim.get_active_compass_hints()
	_assert(hints.size() == 1 and hints[0]["item_id"] == DataRegistry.ITEM_COPPER_ORE, "Copper prospecting should reveal a Copper compass hint on fog")

	sim.unlocked_techs[DataRegistry.TECH_BRONZE_ALLOY] = true
	sim.unlocked_techs[DataRegistry.TECH_GOLDSMITHING] = true
	var hints3 := sim.get_active_compass_hints()
	_assert(hints3.size() == 3, "Unlocking Copper, Bronze, and Gold techs should display 3 distinct compass hints")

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
	var sim := SimulationEngine.new()
	sim.setup_starting_map()

	# Deposit tiles must reject both buildings and roads; extractors must sit adjacent to deposits.
	_assert(not bool(sim.can_place_building(DataRegistry.BUILDING_CLAY_EXTRACTOR, Vector2i(11, 18))["ok"]), "Clay extractor must not be placeable directly on clay deposit")
	_assert(not bool(sim.can_place_road(Vector2i(11, 18), WorldGrid.ROAD_DIRT)["ok"]), "Dirt road must not be placeable directly on clay deposit")

	# Place full initial Brick + Papyrus loop strictly inside discovered Sectors (0,1) & (1,1), adjacent to deposits!
	var clay_ext := sim.place_building(DataRegistry.BUILDING_CLAY_EXTRACTOR, Vector2i(11, 16))
	var water_pump := sim.place_building(DataRegistry.BUILDING_WATER_PUMP, Vector2i(7, 20))
	var brick_ws := sim.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, Vector2i(15, 19))
	var reed_ext := sim.place_building(DataRegistry.BUILDING_REED_HARVESTER, Vector2i(9, 23))
	var scribe_ws := sim.place_building(DataRegistry.BUILDING_SCRIBE_WORKSHOP, Vector2i(12, 23))

	_assert(clay_ext != null, "New game must afford initial Clay Extractor")
	_assert(water_pump != null, "New game must afford initial Water Pump")
	_assert(brick_ws != null, "New game must afford initial Brick Workshop")
	_assert(reed_ext != null, "New game must afford initial Reed Harvester")
	_assert(scribe_ws != null, "New game must afford initial Scribe Workshop")
	_assert(sim.get_global_stock(DataRegistry.ITEM_BRICK) >= 5, "New game should retain spare bricks after full starter loop")

	for x in range(8, 15):
		sim.place_road(Vector2i(x, 22), WorldGrid.ROAD_DIRT)
	for y in range(17, 22):
		sim.place_road(Vector2i(14, y), WorldGrid.ROAD_DIRT)
	sim.place_road(Vector2i(13, 17), WorldGrid.ROAD_DIRT)

	var bricks_after_build := sim.get_global_stock(DataRegistry.ITEM_BRICK)
	for _i in range(700):
		sim.tick(0.2)

	_assert(sim.get_global_stock(DataRegistry.ITEM_BRICK) > bricks_after_build, "Starter loop must actively grow global brick stock")
	_assert(sim.get_global_stock(DataRegistry.ITEM_PAPYRUS_SCROLL) >= 2, "Starter loop must actively produce papyrus scrolls")


func test_build_costs_royal_road_incremental_and_refund() -> void:
	var sim := SimulationEngine.new()
	sim.setup_starting_map()
	sim.unlocked_techs[DataRegistry.TECH_MASONRY] = true
	sim.unlocked_techs[DataRegistry.TECH_ROYAL_ROADS] = true
	sim.add_global_stock(DataRegistry.ITEM_CUT_STONE, 10)
	sim.add_global_stock(DataRegistry.ITEM_COPPER_INGOT, 5)

	var cell := Vector2i(16, 20)
	_assert(sim.place_road(cell, WorldGrid.ROAD_DIRT), "Dirt road should place for free")
	_assert(sim.place_road(cell, WorldGrid.ROAD_PAVED), "Dirt -> Paved upgrade should succeed")
	_assert(sim.get_global_stock(DataRegistry.ITEM_CUT_STONE) == 8, "Paved road should cost 2 cut_stone")

	_assert(sim.place_road(cell, WorldGrid.ROAD_ROYAL), "Paved -> Royal upgrade should succeed")
	_assert(sim.get_global_stock(DataRegistry.ITEM_CUT_STONE) == 8, "Paved -> Royal must NOT charge cut_stone again")
	_assert(sim.get_global_stock(DataRegistry.ITEM_COPPER_INGOT) == 4, "Paved -> Royal should charge 1 copper_ingot")

	_assert(sim.erase_at_cell(cell), "Erasing royal road should succeed")
	_assert(sim.get_global_stock(DataRegistry.ITEM_CUT_STONE) == 10 and sim.get_global_stock(DataRegistry.ITEM_COPPER_INGOT) == 5, "Erasing royal road must refund 100%")


func test_metallurgy_chains_copper_bronze_gold() -> void:
	var sim := SimulationEngine.new()
	sim.setup_starting_map()
	# Reveal central east belt (2,1), (3,1), (4,1) and unlock metallurgy techs.
	sim.sector_manager.discover_sector(Vector2i(2, 1))
	sim.sector_manager.discover_sector(Vector2i(3, 1))
	sim.sector_manager.discover_sector(Vector2i(4, 1))
	sim.unlocked_techs[DataRegistry.TECH_COPPER_PROSPECTING] = true
	sim.unlocked_techs[DataRegistry.TECH_BRONZE_ALLOY] = true
	sim.unlocked_techs[DataRegistry.TECH_GOLDSMITHING] = true

	var c_mine := sim.place_building(DataRegistry.BUILDING_COPPER_MINE, Vector2i(31, 16), false, false)
	var smelter := sim.place_building(DataRegistry.BUILDING_COPPER_SMELTER, Vector2i(35, 16), false, false)
	var t_mine := sim.place_building(DataRegistry.BUILDING_TIN_MINE, Vector2i(46, 17), false, false)
	var foundry := sim.place_building(DataRegistry.BUILDING_BRONZE_FOUNDRY, Vector2i(43, 17), false, false)
	var g_mine := sim.place_building(DataRegistry.BUILDING_GOLD_MINE, Vector2i(60, 17), false, false)
	var refinery := sim.place_building(DataRegistry.BUILDING_GOLD_REFINERY, Vector2i(57, 17), false, false)
	_assert(c_mine != null and smelter != null and t_mine != null and foundry != null and g_mine != null and refinery != null, "All 6 metallurgy buildings should place cleanly adjacent to deposits across Sectors (2,1)-(4,1)")

	# Straight Royal Highway on open sand (y=15) connecting Copper -> Tin -> Gold across 3 sectors!
	for x in range(31, 61):
		sim.place_road(Vector2i(x, 15), WorldGrid.ROAD_ROYAL, false)
	sim.place_road(Vector2i(43, 16), WorldGrid.ROAD_ROYAL, false)
	sim.place_road(Vector2i(46, 16), WorldGrid.ROAD_ROYAL, false)
	sim.place_road(Vector2i(57, 16), WorldGrid.ROAD_ROYAL, false)
	sim.place_road(Vector2i(60, 16), WorldGrid.ROAD_ROYAL, false)
	sim.tick(0.05)
	_assert(c_mine.road_connected and smelter.road_connected and t_mine.road_connected and foundry.road_connected and g_mine.road_connected and refinery.road_connected, "All 6 metallurgy buildings must be road-connected")

	smelter.add_input(DataRegistry.ITEM_WATER, 8)
	for _i in range(1200):
		sim.tick(0.2)

	_assert(int(sim.lifetime_produced.get(DataRegistry.ITEM_COPPER_INGOT, 0)) >= 2, "Copper smelter must produce copper ingots")
	_assert(int(sim.lifetime_produced.get(DataRegistry.ITEM_BRONZE_INGOT, 0)) >= 1, "Bronze foundry must produce bronze ingots")
	_assert(int(sim.lifetime_produced.get(DataRegistry.ITEM_GOLD_BAR, 0)) >= 1, "Gold refinery must produce gold bars")


func test_carts_multi_unit_and_royal_road_speed() -> void:
	var sim_dirt := SimulationEngine.new()
	sim_dirt.setup_starting_map()
	var q_d := sim_dirt.place_building(DataRegistry.BUILDING_LIMESTONE_QUARRY, Vector2i(20, 15), false, false)
	var m_d := sim_dirt.place_building(DataRegistry.BUILDING_STONE_MASON, Vector2i(25, 14), false, false)
	for x in range(22, 25):
		sim_dirt.place_road(Vector2i(x, 15), WorldGrid.ROAD_DIRT, false)
	q_d.add_output(DataRegistry.ITEM_LIMESTONE, 1)

	var sim_royal := SimulationEngine.new()
	sim_royal.setup_starting_map()
	sim_royal.unlocked_techs[DataRegistry.TECH_CARTS] = true
	var q_r := sim_royal.place_building(DataRegistry.BUILDING_LIMESTONE_QUARRY, Vector2i(20, 15), false, false)
	var m_r := sim_royal.place_building(DataRegistry.BUILDING_STONE_MASON, Vector2i(25, 14), false, false)
	for x in range(22, 25):
		sim_royal.place_road(Vector2i(x, 15), WorldGrid.ROAD_ROYAL, false)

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
	q_r.output_storage[DataRegistry.ITEM_LIMESTONE] = 6
	sim_royal.tick(0.05)

	var saw_cart_4 := false
	var saw_cart_2 := false
	for w_id in sim_royal.workers:
		var w: WorkerAgent = sim_royal.workers[w_id]
		if w.is_cart() and w.carried_amount == 4:
			saw_cart_4 = true
		elif w.is_cart() and w.carried_amount == 2:
			saw_cart_2 = true
	_assert(saw_cart_4 and saw_cart_2, "Carts should dispatch full load of 4 and partial load of 2")


func test_tier2_workshop_upgrade_in_place() -> void:
	var sim := SimulationEngine.new()
	sim.setup_starting_map()
	var ws := sim.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, Vector2i(15, 19), false, false, true)
	_assert(ws != null, "Base brick workshop should place")
	ws.add_input(DataRegistry.ITEM_CLAY, 5)
	ws.add_input(DataRegistry.ITEM_WATER, 4)

	sim.unlocked_techs[DataRegistry.TECH_ADVANCED_WORKSHOPS] = true
	sim.add_global_stock(DataRegistry.ITEM_BRICK, 50)
	sim.add_global_stock(DataRegistry.ITEM_CUT_STONE, 50)
	sim.add_global_stock(DataRegistry.ITEM_BRONZE_INGOT, 30)

	var prev_id := ws.id
	var prev_rate := ws.data.get_nominal_output_per_min(DataRegistry.ITEM_BRICK)
	_assert(sim.upgrade_building(ws.id), "Tier-2 upgrade should succeed")
	_assert(ws.id == prev_id and ws.data.id == DataRegistry.BUILDING_BRICK_WORKSHOP_T2, "Upgraded workshop must preserve ID")
	_assert(ws.get_input_count(DataRegistry.ITEM_CLAY) == 5, "In-place upgrade must preserve inputs")
	_assert(ws.data.get_nominal_output_per_min(DataRegistry.ITEM_BRICK) > prev_rate * 1.7, "Tier-2 workshop must be ~1.8x faster")


func test_4_era_tech_bonuses_data_driven() -> void:
	var sim := SimulationEngine.new()
	sim.setup_starting_map()
	var ws := sim.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, Vector2i(15, 19), false, false, true)
	var ext := sim.place_building(DataRegistry.BUILDING_CLAY_EXTRACTOR, Vector2i(11, 16), false, false)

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
	var sim := SimulationEngine.new()
	sim.setup_starting_map()
	# Place a Brick Workshop so starter-brick anti-softlock reserve is satisfied.
	sim.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, Vector2i(15, 19), false, false, true)
	sim.global_stock[DataRegistry.ITEM_BRICK] = 20
	sim.global_stock[DataRegistry.ITEM_PAPYRUS_SCROLL] = 10

	var res1 := sim.contribute_to_tech(DataRegistry.TECH_MASONRY)
	_assert(int(res1["contributed"]) == 30 and not bool(res1["unlocked"]), "Partial tech contribution should invest 30 units")
	sim.set_active_research(DataRegistry.TECH_MASONRY)
	sim.add_global_stock(DataRegistry.ITEM_PAPYRUS_SCROLL, 10)
	sim.add_global_stock(DataRegistry.ITEM_BRICK, 25)
	sim.tick(0.1)
	_assert(sim.is_tech_unlocked(DataRegistry.TECH_MASONRY), "Auto-research should unlock Masonry")


func test_warehouse_capacity_100_and_no_loops() -> void:
	var sim := SimulationEngine.new()
	sim.setup_starting_map()
	sim.unlocked_techs[DataRegistry.TECH_LOGISTICS] = true
	sim.add_global_stock(DataRegistry.ITEM_BRICK, 100)
	sim.add_global_stock(DataRegistry.ITEM_CUT_STONE, 100)

	var wh_a := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, Vector2i(14, 20))
	var wh_b := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, Vector2i(18, 20))
	for x in range(16, 18):
		sim.place_road(Vector2i(x, 20), WorldGrid.ROAD_DIRT)

	wh_a.add_input(DataRegistry.ITEM_LIMESTONE, 40)
	for _i in range(100):
		sim.tick(0.1)
	_assert(wh_a.get_stored_count(DataRegistry.ITEM_LIMESTONE) == 40 and wh_b.get_stored_count(DataRegistry.ITEM_LIMESTONE) == 0, "Warehouses must never ping-pong")


func test_save_v3_sectors_obelisk_and_legacy_v1_migration() -> void:
	# 1. Legacy v1 save (no "sectors" key, old "grand_monuments" tech ID) must load cleanly without crashing.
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

	# 2. v3 save roundtrip with discovered sectors + active Survey Obelisk partial deliveries!
	var save_path := "user://test_kemet_save_v8.json"
	var sim := SimulationEngine.new()
	sim.setup_starting_map()
	sim.sector_manager.discover_sector(Vector2i(1, 0))
	var ob := sim.place_building(DataRegistry.BUILDING_SURVEY_OBELISK, Vector2i(26, 18), false, false)
	ob.delivered_items[DataRegistry.ITEM_BRICK] = 12
	ob.delivered_items[DataRegistry.ITEM_PAPYRUS_SCROLL] = 3

	_assert(bool(SaveManager.save_simulation(sim, save_path)["ok"]), "v3 save should succeed")
	var sim2 := SimulationEngine.new()
	_assert(bool(SaveManager.load_simulation(sim2, save_path)["ok"]), "v3 load should succeed")
	_assert(sim2.sector_manager.is_sector_discovered(Vector2i(1, 0)), "Discovered sector (1,0) must persist")
	_assert(not sim2.sector_manager.is_sector_discovered(Vector2i(2, 1)), "Undiscovered sector (2,1) must stay veiled")
	var ob2: BuildingInstance = sim2.buildings[ob.id]
	_assert(ob2.survey_target_sector == Vector2i(2, 1) and ob2.get_delivered_count(DataRegistry.ITEM_BRICK) == 12 and not ob2.survey_completed, "Obelisk target & delivery progress must persist")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))


func test_french_pluralization_in_costs() -> void:
	var sim := SimulationEngine.new()
	_assert(sim.format_cost_fr({DataRegistry.ITEM_PAPYRUS_SCROLL: 1}) == "1 Rouleau de papyrus", "Singular scroll check")
	_assert(sim.format_cost_fr({DataRegistry.ITEM_GOLD_BAR: 8}) == "8 Lingots d'or", "Plural gold bars check")
	_assert(sim.registry.get_item(DataRegistry.ITEM_BRICK).get_delivered_phrase_fr(3000) == "Briques livrées", "Feminine plural brick delivered phrase")
	_assert(sim.registry.get_item(DataRegistry.ITEM_CUT_STONE).get_delivered_phrase_fr(2400) == "Blocs taillés livrés", "Masculine plural cut_stone delivered phrase")
	_assert(sim.registry.get_item(DataRegistry.ITEM_RATION).get_delivered_phrase_fr(500) == "Rations livrées", "Feminine plural ration delivered phrase")


func test_completed_monument_stops_deliveries_recalls_transit_and_agrees_french() -> void:
	var sim := SimulationEngine.new()
	sim.setup_starting_map()
	sim.unlocked_techs[DataRegistry.TECH_LOGISTICS] = true
	sim.unlocked_techs[DataRegistry.TECH_CARTS] = true
	sim.unlocked_techs[DataRegistry.TECH_GRAND_MONUMENTS_1] = true
	sim.unlocked_techs[DataRegistry.TECH_GREAT_PYRAMID] = true

	# Fast-forward to Great Pyramid Tier 3 with 1 brick & 1 gold bar remaining.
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

	# Connect a full warehouse with Carts enabled directly to the Great Pyramid!
	var wh := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, Vector2i(17, 19), false, false)
	sim.set_building_use_carts(wh.id, true)
	for x in range(19, 21):
		sim.place_road(Vector2i(x, 20), WorldGrid.ROAD_ROYAL, false)
	wh.add_input(DataRegistry.ITEM_BRICK, 40)
	wh.add_input(DataRegistry.ITEM_GOLD_BAR, 10)
	sim.tick(0.05)

	# Cart capacity is 4, but Great Pyramid only needs 2 bricks and 1 gold bar -> cart must NOT take more than needed!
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

	# Now simulate an extra in-transit cart heading to gp when gp completes via direct final delivery!
	var extra_cart := WorkerAgent.new(9999, wh.id, gp.id, DataRegistry.ITEM_BRICK, 56.0, WorkerAgent.TransportType.CART, 4, 4)
	extra_cart.state = WorkerAgent.State.TO_TARGET
	sim.workers[9999] = extra_cart
	gp.reserve_input(DataRegistry.ITEM_BRICK, 4)
	var wh_bricks_before := wh.get_stored_count(DataRegistry.ITEM_BRICK)

	# Complete the Great Pyramid with exact remaining 2 bricks + 1 gold bar (and test surplus clamping with qty=5!).
	sim._deliver_to_monument(gp, DataRegistry.ITEM_BRICK, 5, wh)
	sim._deliver_to_monument(gp, DataRegistry.ITEM_GOLD_BAR, 1, wh)

	_assert(gp.is_monument_complete(), "Great Pyramid must be complete")
	_assert(gp.get_delivered_count(DataRegistry.ITEM_BRICK) == 3000, "Great Pyramid brick count must be capped at exact 3000 (got %d)" % gp.get_delivered_count(DataRegistry.ITEM_BRICK))
	_assert(gp.get_delivered_count(DataRegistry.ITEM_GOLD_BAR) == 200, "Great Pyramid gold count must be capped at exact 200")
	_assert(not gp.can_accept_delivery(DataRegistry.ITEM_BRICK) and gp.get_free_input_space(DataRegistry.ITEM_BRICK) == 0, "Completed monument must reject all deliveries")
	_assert(extra_cart.state == WorkerAgent.State.RETURNING and extra_cart.carried_amount == 0, "In-transit cart to completed monument must be recalled empty")
	_assert(wh.get_stored_count(DataRegistry.ITEM_BRICK) > wh_bricks_before, "Cancelled in-transit and surplus bricks must be refunded to warehouse")

	# Tick 200 more ticks with full warehouse -> ZERO new deliveries, exact 3000 bricks, 0 incoming, 0.0/min!
	var wh_bricks_after_complete := wh.get_stored_count(DataRegistry.ITEM_BRICK)
	for _i in range(200):
		sim.tick(0.1)
	var insp := sim.get_building_inspection_snapshot(gp.id)
	_assert(gp.get_delivered_count(DataRegistry.ITEM_BRICK) == 3000, "Completed monument count must stay frozen at 3000")
	_assert(wh.get_stored_count(DataRegistry.ITEM_BRICK) == wh_bricks_after_complete, "Warehouse stock must NOT drain into completed monument")
	_assert(int(insp["incoming_workers"]) == 0, "Completed monument must report 0 incoming deliveries")
	_assert(is_equal_approx(float(insp["throughput_per_min"]), 0.0), "Completed monument must report 0.0 / min throughput")

	# Verify loading an older save with 3144 excess bricks on a completed Great Pyramid clamps cleanly to 3000!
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
	var packed: PackedScene = load("res://scenes/main.tscn")
	var main_node: Main = packed.instantiate()
	root.add_child(main_node)
	await process_frame

	var sim := main_node.simulation
	var mastaba := sim.get_monument_building()
	mastaba.tier = 2
	mastaba.delivered_items = {DataRegistry.ITEM_BRICK: 300, DataRegistry.ITEM_CUT_STONE: 150, DataRegistry.ITEM_PAPYRUS_SCROLL: 49}
	sim._deliver_to_monument(mastaba, DataRegistry.ITEM_PAPYRUS_SCROLL, 1)
	sim.unlocked_techs[DataRegistry.TECH_GRAND_MONUMENTS_1] = true
	var step_pyr := sim.upgrade_monument()
	step_pyr.tier = 2
	step_pyr.delivered_items = {DataRegistry.ITEM_BRICK: 1500, DataRegistry.ITEM_CUT_STONE: 900, DataRegistry.ITEM_PAPYRUS_SCROLL: 400, DataRegistry.ITEM_RATION: 249}
	sim._deliver_to_monument(step_pyr, DataRegistry.ITEM_RATION, 1)
	sim.unlocked_techs[DataRegistry.TECH_GREAT_PYRAMID] = true
	var great_pyr := sim.upgrade_monument()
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

	# At start: base buildings + survey_obelisk are visible; locked future-era buildings are HIDDEN!
	_assert(main_node.hud.is_tool_button_visible(DataRegistry.BUILDING_BRICK_WORKSHOP), "Base Brick Workshop must be visible at start")
	_assert(main_node.hud.is_tool_button_visible(DataRegistry.BUILDING_SURVEY_OBELISK), "Survey Obelisk must be visible at start")
	_assert(not main_node.hud.is_tool_button_visible(HudController.TOOL_PAVED_ROAD), "Locked Paved Road must be hidden at start")
	_assert(not main_node.hud.is_tool_button_visible(DataRegistry.BUILDING_COPPER_MINE), "Locked Copper Mine must be hidden at start")
	_assert(not main_node.hud.is_tool_button_visible(DataRegistry.BUILDING_GOLD_REFINERY), "Locked Gold Refinery must be hidden at start")

	# Unlocking Masonry immediately reveals Paved Road + Stone Mason with unlock highlight flash!
	main_node.simulation.add_global_stock(DataRegistry.ITEM_PAPYRUS_SCROLL, 25)
	main_node.simulation.add_global_stock(DataRegistry.ITEM_BRICK, 50)
	_assert(main_node.simulation.research_tech(DataRegistry.TECH_MASONRY), "Masonry should unlock")
	_assert(main_node.hud.is_tool_button_visible(HudController.TOOL_PAVED_ROAD), "Paved Road must appear immediately upon unlocking Masonry")
	_assert(main_node.hud.is_tool_button_visible(DataRegistry.BUILDING_STONE_MASON), "Stone Mason must appear immediately upon unlocking Masonry")

	# Escape priority chain still intact.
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

	# 1. Dock category filtering works cleanly & restores All.
	main_node.hud.set_dock_category(HudController.DOCK_CAT_ROADS)
	_assert(main_node.hud.is_tool_button_visible(HudController.TOOL_ROAD), "Roads category must show Dirt road")
	_assert(not main_node.hud.is_tool_button_visible(DataRegistry.BUILDING_BRICK_WORKSHOP), "Roads category must hide workshops")
	main_node.hud.set_dock_category(HudController.DOCK_CAT_PRODUCTION)
	_assert(main_node.hud.is_tool_button_visible(DataRegistry.BUILDING_BRICK_WORKSHOP), "Production category must show Brick Workshop")
	_assert(not main_node.hud.is_tool_button_visible(HudController.TOOL_ROAD), "Production category must hide roads")
	main_node.hud.set_dock_category(HudController.DOCK_CAT_ALL)
	_assert(main_node.hud.is_tool_button_visible(HudController.TOOL_ROAD) and main_node.hud.is_tool_button_visible(DataRegistry.BUILDING_BRICK_WORKSHOP), "All category must restore both roads and workshops")

	# 2. Clickable bottleneck alerts jump straight to unlinked building and select it!
	var ws := main_node.simulation.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, Vector2i(15, 19), false, false)
	main_node.simulation.tick(0.1)
	main_node.hud.refresh_alerts()
	_assert(main_node.focus_next_alert_building(BuildingInstance.StatusFlag.NO_ROAD), "Alert jump must focus on unlinked building")
	_assert(main_node._selected_building_id == ws.id or main_node._selected_building_id == main_node.simulation.get_monument_building().id, "Alert jump must select an affected building")

	# 3. Inspector Duplicate & Delete confirmation modal with 100% refund (while roads erase instantly).
	var bricks_before := main_node.simulation.get_global_stock(DataRegistry.ITEM_BRICK)
	main_node._on_building_duplicate_requested(ws.id)
	_assert(main_node.hud.active_tool == DataRegistry.BUILDING_BRICK_WORKSHOP, "Inspector 'Poser un autre' must activate Brick Workshop tool")

	# Clicking Delete opens confirmation modal without removing the building yet.
	main_node._on_building_delete_requested(ws.id)
	_assert(main_node.hud.is_delete_confirm_open(), "Deleting a building must open the confirmation modal")
	_assert(main_node.simulation.buildings.has(ws.id), "Building must remain until deletion is confirmed")

	# Escape cancels the delete modal cleanly and preserves the building.
	main_node.handle_escape_key()
	_assert(not main_node.hud.is_delete_confirm_open(), "Escape must cancel the delete confirmation modal")
	_assert(main_node.simulation.buildings.has(ws.id), "Cancelling deletion must keep the building intact")

	# Direct erase click on a building cell also asks for confirmation.
	main_node._request_erase_at_cell(ws.origin, true)
	_assert(main_node.hud.is_delete_confirm_open() and main_node.simulation.buildings.has(ws.id), "Erasing a building cell on map must open confirmation modal")

	# Confirming deletion removes the building and refunds 100%.
	main_node._on_building_delete_confirmed(ws.id)
	_assert(not main_node.hud.is_delete_confirm_open(), "Confirming deletion must close the modal")
	_assert(not main_node.simulation.buildings.has(ws.id), "Confirming deletion must remove building")
	_assert(main_node.simulation.get_global_stock(DataRegistry.ITEM_BRICK) == bricks_before + 15, "Confirming deletion must refund 100%")

	# Erasing a road tile remains instant (no modal).
	var road_cell := Vector2i(18, 22)
	_assert(main_node.simulation.place_road(road_cell, WorldGrid.ROAD_DIRT, false), "Road should place on open sand")
	main_node._request_erase_at_cell(road_cell, true)
	_assert(not main_node.hud.is_delete_confirm_open() and not main_node.simulation.grid.has_road(road_cell), "Erasing a road tile must stay instant without opening a modal")

	# 4. Help modal toggles and closes cleanly with Escape.
	main_node.hud.set_help_open(true)
	_assert(main_node.hud.is_help_open(), "Help modal should open")
	main_node.handle_escape_key()
	_assert(not main_node.hud.is_help_open(), "Escape should close Help modal")

	# 5. Scrolling on any open UI menu/panel must NOT zoom the game camera!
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
	await process_frame
	await process_frame

	_assert(mm.mouse_filter == Control.MOUSE_FILTER_STOP, "Minimap must stop mouse events from reaching the world")
	_assert(not mm.is_dirty(), "Minimap static layer should be built after the first frames")
	_assert(mm.get_map_size() == Vector2(210, 126), "70x42 map should render at 3 px per cell (got %s)" % str(mm.get_map_size()))
	var initial_buildings := int(mm.get_static_layer_stats()["buildings"])

	# Map <-> world mapping and camera centring respect bounds.
	var world := mm.map_to_world(Vector2(105, 63))
	_assert(world.is_equal_approx(Vector2(35, 21) * WorldGrid.TILE_SIZE), "Minimap centre must map to world centre")
	main_node._on_minimap_focus_requested(world)
	_assert(main_node.camera_controller.position.is_equal_approx(world), "Clicking the minimap should centre the camera")
	main_node._on_minimap_focus_requested(mm.map_to_world(Vector2(-50, -50)))
	_assert(main_node.camera_controller.position.x >= 160.0 and main_node.camera_controller.position.y >= 160.0, "Camera centring must stay inside map bounds")

	# Static layers refresh only on map changes.
	sim.add_global_stock(DataRegistry.ITEM_BRICK, 200)
	var road_count_before := int(mm.get_static_layer_stats()["road_cells"])
	sim.place_road(Vector2i(20, 24), WorldGrid.ROAD_DIRT, false)
	_assert(mm.is_dirty(), "Placing a road must mark the minimap dirty")
	await process_frame
	_assert(not mm.is_dirty() and int(mm.get_static_layer_stats()["road_cells"]) == road_count_before + 1, "Minimap should rebuild once after a road change")

	sim.unlocked_techs[DataRegistry.TECH_COPPER_PROSPECTING] = true
	sim.map_changed.emit()
	await process_frame
	_assert(int(mm.get_static_layer_stats()["hints"]) == 1, "Copper prospecting should add one compass marker on the minimap")

	# Collapse / expand (without touching the user's real settings file).
	mm.set_collapsed(true, false)
	_assert(mm.is_collapsed(), "Minimap should collapse")
	main_node.simulation.map_changed.emit()
	await process_frame
	_assert(mm.is_dirty(), "Collapsed minimap should defer rebuilds")
	mm.set_collapsed(false, false)
	await process_frame
	_assert(not mm.is_dirty(), "Expanding should rebuild pending layers")

	# New game resets layers (hints gone, starting buildings only).
	main_node._on_new_game_requested()
	await process_frame
	_assert(int(mm.get_static_layer_stats()["hints"]) == 0 and int(mm.get_static_layer_stats()["buildings"]) == initial_buildings, "New game must reset minimap layers")

	# Layout: dock never overlaps the minimap.
	await process_frame
	var mm_rect := mm.get_global_rect()
	var dock_rect: Rect2 = main_node.hud._dock_panel.get_global_rect()
	_assert(not mm_rect.intersects(dock_rect), "Minimap (%s) must not overlap the build dock (%s)" % [str(mm_rect), str(dock_rect)])
	main_node.queue_free()


func test_obelisk_reveals_north_south_and_corners() -> void:
	# 1. Obelisk placed on South-East corner (26,26) must target & reveal East (2,1), South (1,2), and SE (2,2)!
	var sim := SimulationEngine.new()
	sim.setup_starting_map()
	sim.clear_decor_at(Vector2i(26, 26))
	sim.clear_decor_at(Vector2i(27, 26))
	sim.clear_decor_at(Vector2i(26, 27))
	sim.clear_decor_at(Vector2i(27, 27))
	var ob_se := sim.place_building(DataRegistry.BUILDING_SURVEY_OBELISK, Vector2i(26, 26), false, false)
	_assert(ob_se != null, "Obelisk should place on SE corner (26,26)")
	_assert(ob_se.survey_target_sectors.has(Vector2i(2, 1)), "SE corner obelisk must target East (2,1)")
	_assert(ob_se.survey_target_sectors.has(Vector2i(1, 2)), "SE corner obelisk must target South (1,2)")
	_assert(ob_se.survey_target_sectors.has(Vector2i(2, 2)), "SE corner obelisk must target South-East (2,2)")
	sim._complete_obelisk_survey(ob_se)
	_assert(sim.sector_manager.is_sector_discovered(Vector2i(2, 1)), "East (2,1) must be revealed")
	_assert(sim.sector_manager.is_sector_discovered(Vector2i(1, 2)), "South (1,2) must be revealed")
	_assert(sim.sector_manager.is_sector_discovered(Vector2i(2, 2)), "South-East (2,2) must be revealed")

	# 2. Obelisk placed on North border (20,14) must reveal North (1,0)!
	var sim_n := SimulationEngine.new()
	sim_n.setup_starting_map()
	var ob_n := sim_n.place_building(DataRegistry.BUILDING_SURVEY_OBELISK, Vector2i(20, 14), false, false)
	_assert(ob_n != null, "Obelisk should place on North border (20,14)")
	_assert(ob_n.survey_target_sectors.has(Vector2i(1, 0)), "North border obelisk must target North (1,0)")
	sim_n._complete_obelisk_survey(ob_n)
	_assert(sim_n.sector_manager.is_sector_discovered(Vector2i(1, 0)), "North (1,0) must be revealed")


func test_terrain_clutter_and_clearing() -> void:
	var sim := SimulationEngine.new()
	sim.setup_starting_map()

	# Starting map must contain diverse desert obstacles & debris kinds.
	var seen_kinds: Dictionary = {}
	for cell_key in sim.grid.decor:
		seen_kinds[sim.grid.get_decor_kind(cell_key)] = true
	for expected_kind in [&"palm", &"rock", &"ruins", &"scrub", &"bones", &"dune_boulder"]:
		_assert(seen_kinds.has(expected_kind), "Map must include obstacle type: %s" % String(expected_kind))

	# Obstacle at (19, 24) (ruins) blocks road placement until cleared!
	var debris_cell := Vector2i(19, 24)
	_assert(sim.grid.has_decor(debris_cell), "Ancient ruins debris must exist at (19,24)")
	_assert(not bool(sim.can_place_road(debris_cell, WorldGrid.ROAD_DIRT)["ok"]), "Road must be blocked by debris before clearing")

	# Clearing debris succeeds and immediately makes the cell constructible!
	_assert(sim.clear_decor_at(debris_cell), "Clearing discovered debris must succeed")
	_assert(not sim.grid.has_decor(debris_cell), "Cleared debris must be removed from grid")
	_assert(not sim.clear_decor_at(debris_cell), "Clearing an empty sand cell must return false")
	_assert(sim.place_road(debris_cell, WorldGrid.ROAD_DIRT, false), "Road must place cleanly after debris is cleared")

	# Veiled obstacles cannot be cleared while covered in fog!
	var veiled_decor := Vector2i(-1, -1)
	for cell_key in sim.grid.decor:
		var c: Vector2i = cell_key
		if not sim.sector_manager.is_cell_discovered(c):
			veiled_decor = c
			break
	_assert(veiled_decor != Vector2i(-1, -1), "Veiled sectors must contain natural obstacles")
	_assert(not sim.clear_decor_at(veiled_decor), "Clearing an obstacle inside veiled fog must be rejected")


func test_exhaustible_deposits_constructible_and_infinite_water() -> void:
	var sim := SimulationEngine.new()
	sim.setup_starting_map()

	var clay_ext := sim.place_building(DataRegistry.BUILDING_CLAY_EXTRACTOR, Vector2i(11, 16), false, false)
	var water_pump := sim.place_building(DataRegistry.BUILDING_WATER_PUMP, Vector2i(7, 20), false, false)
	_assert(clay_ext != null and water_pump != null, "Clay extractor and Water pump should place")

	# Shrink all tiles of the primary clay deposit to tiny reserves so we can verify partial depletion, tile vanishing, constructibility, and full depletion!
	var connected := sim.grid.get_connected_deposit_cells(clay_ext.occupied_cells, DataRegistry.ITEM_CLAY)
	_assert(connected.size() == 13, "Primary clay patch should have 13 connected tiles")
	for c in connected:
		sim.grid.set_deposit(c, DataRegistry.ITEM_CLAY, 2, 220)
	var outermost := connected[connected.size() - 1]
	_assert(sim.grid.get_deposit_ratio(outermost) < 0.05, "Low-reserve clay tile must report small visual ratio")

	# Track depleted tile events.
	var depleted_cells: Array[Vector2i] = []
	sim.deposit_tile_depleted.connect(func(c: Vector2i, _id: StringName, _wp: Vector2) -> void:
		depleted_cells.append(c)
	)

	# Tick enough for 26 clay units to be extracted (26 * ~6.5s = ~170s -> 800 * 0.25s = 200s).
	for _i in range(800):
		sim.tick(0.25)
		clay_ext.output_storage.clear() # Keep output free so extractor runs uninterrupted!
		water_pump.output_storage.clear()

	_assert(depleted_cells.size() == 13, "All 13 clay tiles must deplete (got %d)" % depleted_cells.size())
	_assert(sim.grid.get_connected_deposit_cells(clay_ext.occupied_cells, DataRegistry.ITEM_CLAY).is_empty(), "No clay tiles should remain after full depletion")
	_assert(clay_ext.status_flag == BuildingInstance.StatusFlag.DEPLETED, "Depleted extractor must enter DEPLETED status")
	_assert(not clay_ext.is_working, "Depleted extractor must stop working")

	# Newly cleaned tiles where clay used to be must now accept both roads AND buildings!
	var freed_cell := Vector2i(11, 18)
	_assert(sim.grid.get_deposit(freed_cell) == &"", "Depleted cell (11,18) must be clean sand")
	_assert(sim.place_road(freed_cell, WorldGrid.ROAD_DIRT, false), "Road must be constructible on depleted deposit tile")
	var ws_on_freed := sim.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, Vector2i(12, 18), false, false)
	_assert(ws_on_freed != null, "Building must be constructible on depleted deposit area")

	# Water pump must remain infinite and still working!
	var water_before := int(sim.lifetime_produced.get(DataRegistry.ITEM_WATER, 0))
	for _i in range(100):
		sim.tick(0.25)
		water_pump.output_storage.clear()
	_assert(int(sim.lifetime_produced.get(DataRegistry.ITEM_WATER, 0)) > water_before, "Water pump must continue producing infinitely")

	# Save v4 round-trip preserves partial deposit reserves!
	var sim_save := SimulationEngine.new()
	sim_save.setup_starting_map()
	sim_save.grid.set_deposit(Vector2i(11, 18), DataRegistry.ITEM_CLAY, 77, 220)
	var payload := SaveManager.serialize_simulation(sim_save)
	var sim_loaded := SimulationEngine.new()
	_assert(SaveManager.deserialize_simulation(sim_loaded, payload), "Save v4 payload must load cleanly")
	_assert(sim_loaded.grid.get_deposit_amount(Vector2i(11, 18)) == 77, "Loaded save must preserve exact partial deposit amount (77)")
	_assert(sim_loaded.grid.get_deposit_max_amount(Vector2i(11, 18)) == 220, "Loaded save must preserve deposit max amount (220)")


func test_manual_gathering_and_building_transfers() -> void:
	var sim := SimulationEngine.new()
	sim.setup_starting_map()
	var player := PlayerController.new()
	root.add_child(player)
	player.bind_simulation(sim)
	var clay_cell := Vector2i(10, 18)
	player.global_position = sim.grid.cell_to_world_center(clay_cell)
	var feedback_messages: Array[String] = []
	player.feedback_fr.connect(func(message_fr: String) -> void:
		feedback_messages.append(message_fr)
	)
	_assert(player.add_item(DataRegistry.ITEM_CLAY, 35) == 30, "Pocket inventory should cap accepted items at 30")
	_assert(player.get_total_count() == 30 and not player.can_add(DataRegistry.ITEM_WHEAT, 1), "Pocket capacity should count all resource types together")
	_assert(player.interact_with_cell(clay_cell), "Full pocket interaction should be handled")
	_assert(feedback_messages.has("Inventaire plein."), "Full pocket should show French feedback")
	_assert(player.remove_item(DataRegistry.ITEM_CLAY, 7) == 7, "Pocket removal should return the amount removed")
	_assert(player.can_add(DataRegistry.ITEM_WHEAT, 7), "Pocket should allow items up to its freed capacity")
	_assert(player.add_item(DataRegistry.ITEM_WHEAT, 10) == 7, "Pocket addition should accept only remaining capacity")
	_assert(player.get_total_count() == 30, "Pocket total should remain at the configured cap")
	player.remove_item(DataRegistry.ITEM_CLAY, 30)
	player.remove_item(DataRegistry.ITEM_WHEAT, 30)

	var clay_before := sim.grid.get_deposit_amount(clay_cell)
	var global_clay_before := sim.get_global_stock(DataRegistry.ITEM_CLAY)
	_assert(player.interact_with_cell(clay_cell), "Player should start gathering a nearby deposit")
	player._finish_gathering()
	_assert(int(player.pocket_inventory.get(DataRegistry.ITEM_CLAY, 0)) == 1, "Manual gathering should add one unit to the pocket")
	_assert(sim.grid.get_deposit_amount(clay_cell) == clay_before - 1, "Manual gathering should consume exactly one deposit unit")
	_assert(sim.get_global_stock(DataRegistry.ITEM_CLAY) == global_clay_before, "Manual gathering must not credit global stock")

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

	_assert(player.is_building_placement_in_reach(Vector2i(12, 18), workshop_data), "Building placement inside player build radius should be allowed")
	_assert(not player.is_building_placement_in_reach(Vector2i(30, 18), workshop_data), "Building placement outside player build radius should be rejected")

	player.remove_item(DataRegistry.ITEM_BRICK, 3)
	_assert(player.add_item(DataRegistry.ITEM_WHEAT, 30) == 30, "Player can fill pocket before output pickup")
	workshop.output_storage[DataRegistry.ITEM_BRICK] = 2
	feedback_messages.clear()
	player._interact_with_building(workshop)
	_assert(workshop.get_output_count(DataRegistry.ITEM_BRICK) == 2, "Full pocket should not consume finished output")
	_assert(feedback_messages.has("Inventaire plein."), "Full-pocket output pickup should show French feedback")
	player.queue_free()


func test_player_build_overlap_and_unstuck() -> void:
	var sim := SimulationEngine.new()
	sim.setup_starting_map()
	var player := load("res://scenes/player.tscn").instantiate() as PlayerController
	root.add_child(player)
	var sprite := player.get_node("AnimatedSprite2D") as AnimatedSprite2D
	var frames := sprite.sprite_frames
	_assert(frames != null, "Player scene should initialize its walk-sheet animations")
	if frames == null:
		player.queue_free()
		return
	for direction in ["down", "left", "right", "up"]:
		_assert(frames.has_animation("idle_" + direction), "Player should have an idle animation for " + direction)
		_assert(frames.has_animation("walk_" + direction), "Player should have a walk animation for " + direction)
		_assert(frames.get_frame_count("walk_" + direction) == 4, "Each walk animation should have four frames")
	var left_frame := frames.get_frame_texture("walk_left", 0) as AtlasTexture
	_assert(left_frame != null and left_frame.region == Rect2(0, 64, 64, 64), "Left-facing frames should use the second sprite-sheet row")
	player.bind_simulation(sim)
	var monument := sim.get_monument_building()
	var far_footprint_cell := monument.origin + monument.data.footprint - Vector2i.ONE
	player.global_position = sim.grid.cell_to_world_center(far_footprint_cell)
	_assert(
		player.is_building_placement_overlapping_player(monument.origin, monument.data),
		"Overlap check should include the full footprint of a multi-tile building"
	)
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
		_assert(
			main_scene.camera_controller.global_position.is_equal_approx(main_scene.player.global_position),
			"Recenter button should clear camera pan offset and return focus to the player"
		)

	main_scene.player._update_player_animation(true, true)
	var player_sprite := main_scene.player.get_node("AnimatedSprite2D") as AnimatedSprite2D
	_assert(
		is_equal_approx(player_sprite.speed_scale, main_scene.player.sprint_animation_multiplier),
		"Sprinting should slightly increase walk animation speed"
	)
	main_scene.player._update_player_animation(false)
	_assert(is_equal_approx(player_sprite.speed_scale, 1.0), "Idle animation speed should return to normal")
	main_scene.queue_free()
	await process_frame


func test_building_pause_and_priority_routing() -> void:
	# 1. Pausing a Monument recalls in-transit deliveries and halts new dispatches until resumed.
	var sim := SimulationEngine.new()
	sim.setup_starting_map()
	sim.unlocked_techs[DataRegistry.TECH_LOGISTICS] = true
	var mastaba := sim.get_monument_building()
	var wh := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, Vector2i(17, 19), false, false)
	_assert(mastaba != null and wh != null, "Mastaba and Warehouse should exist")
	for x in range(19, 21):
		sim.clear_decor_at(Vector2i(x, 20))
		sim.place_road(Vector2i(x, 20), WorldGrid.ROAD_DIRT, false)
	wh.add_input(DataRegistry.ITEM_BRICK, 10)
	sim.tick(0.1) # Dispatches workers toward Mastaba!
	_assert(sim.workers.size() > 0, "Warehouse should dispatch bricks to active Mastaba")

	# Pause Mastaba mid-transit -> in-transit bricks recalled, 0 delivered while paused!
	_assert(sim.set_building_paused(mastaba.id, true), "Pausing Mastaba must succeed")
	_assert(mastaba.status_flag == BuildingInstance.StatusFlag.PAUSED, "Paused Mastaba must report PAUSED status")
	for _i in range(150):
		sim.tick(0.1)
	_assert(mastaba.get_delivered_count(DataRegistry.ITEM_BRICK) == 0, "Paused Mastaba must receive 0 bricks")
	_assert(wh.get_stored_count(DataRegistry.ITEM_BRICK) == 10, "Recalled bricks must be refunded cleanly to Warehouse")

	# Resume Mastaba -> deliveries immediately resume!
	_assert(sim.set_building_paused(mastaba.id, false), "Resuming Mastaba must succeed")
	for _i in range(250):
		sim.tick(0.1)
	_assert(mastaba.get_delivered_count(DataRegistry.ITEM_BRICK) >= 2, "Resumed Mastaba must receive brick deliveries")

	# 2. Priority routing on constructions: farther HIGH-priority Obelisk beats closer LOW-priority Mastaba!
	var sim_p := SimulationEngine.new()
	sim_p.setup_starting_map()
	sim_p.unlocked_techs[DataRegistry.TECH_LOGISTICS] = true
	var mon_p := sim_p.get_monument_building()
	var wh_p := sim_p.place_building(DataRegistry.BUILDING_WAREHOUSE, Vector2i(17, 19), false, false)
	var ob_p := sim_p.place_building(DataRegistry.BUILDING_SURVEY_OBELISK, Vector2i(26, 18), false, false)
	_assert(wh_p != null and ob_p != null, "Warehouse and Obelisk should place")
	for x in range(19, 26):
		sim_p.clear_decor_at(Vector2i(x, 18))
		sim_p.place_road(Vector2i(x, 18), WorldGrid.ROAD_DIRT, false)
	sim_p.clear_decor_at(Vector2i(19, 19))
	sim_p.place_road(Vector2i(19, 19), WorldGrid.ROAD_DIRT, false)
	sim_p.set_building_priority(ob_p.id, BuildingInstance.Priority.HIGH)
	sim_p.set_building_priority(mon_p.id, BuildingInstance.Priority.LOW)
	wh_p.add_input(DataRegistry.ITEM_BRICK, 4)
	for _i in range(550):
		sim_p.tick(0.1)
	_assert(ob_p.get_delivered_count(DataRegistry.ITEM_BRICK) == 4, "HIGH-priority Obelisk must receive all 4 bricks first (got %d)" % ob_p.get_delivered_count(DataRegistry.ITEM_BRICK))
	_assert(mon_p.get_delivered_count(DataRegistry.ITEM_BRICK) == 0, "LOW-priority Mastaba must wait while HIGH-priority Obelisk needs bricks")

	# 3. Priority routing on productions: farther HIGH-priority Brick Workshop beats closer LOW-priority Scribe Workshop for Water!
	var sim_w := SimulationEngine.new()
	sim_w.setup_starting_map()
	var pump := sim_w.place_building(DataRegistry.BUILDING_WATER_PUMP, Vector2i(7, 20), false, false, true)
	var scribe := sim_w.place_building(DataRegistry.BUILDING_SCRIBE_WORKSHOP, Vector2i(9, 23), false, false, true)
	var brick_ws := sim_w.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, Vector2i(13, 23), false, false, true)
	_assert(pump != null and scribe != null and brick_ws != null, "Pump, Scribe, and Brick Workshop should place")
	for x in range(8, 15):
		sim_w.clear_decor_at(Vector2i(x, 22))
		sim_w.place_road(Vector2i(x, 22), WorldGrid.ROAD_DIRT, false)
	sim_w.set_building_priority(brick_ws.id, BuildingInstance.Priority.HIGH)
	sim_w.set_building_priority(scribe.id, BuildingInstance.Priority.LOW)
	pump.add_output(DataRegistry.ITEM_WATER, 3)
	for _i in range(250):
		sim_w.tick(0.1)
	_assert(brick_ws.get_input_count(DataRegistry.ITEM_WATER) >= 3, "HIGH-priority Brick Workshop must receive water before closer LOW-priority Scribe Workshop")
	_assert(scribe.get_input_count(DataRegistry.ITEM_WATER) == 0, "LOW-priority Scribe Workshop must wait while HIGH-priority Brick Workshop needs water")

	# 4. Pausing a workshop freezes its crafting timer without losing progress, and Save v4 persists pause & priority!
	brick_ws.add_input(DataRegistry.ITEM_CLAY, 2)
	for _i in range(40):
		sim_w.tick(0.05) # Starts crafting (~2s into 8s cycle)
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
	var sim := SimulationEngine.new()
	sim.setup_starting_map()

	_assert(sim.get_base_population() == 10, "Base royal camp population should be 10")
	_assert(sim.get_housing_population() == 0 and sim.get_total_population() == 10, "Initial housing population should be 0")

	# 1. Worker Hut requires a road connection to contribute its +6 workers.
	var hut := sim.place_building(DataRegistry.BUILDING_WORKER_HUT, Vector2i(17, 19), true, true, true)
	_assert(hut != null, "Player must be able to build a Worker Hut for 6 bricks")
	sim.tick(0.05)
	_assert(hut.status_flag == BuildingInstance.StatusFlag.NO_ROAD, "Unlinked Worker Hut must report NO_ROAD")
	_assert(sim.get_total_population() == 10, "Unlinked Worker Hut must not add population yet")

	sim.clear_decor_at(Vector2i(19, 20))
	sim.place_road(Vector2i(19, 20), WorldGrid.ROAD_DIRT, false)
	sim.tick(0.05)
	_assert(hut.status_flag == BuildingInstance.StatusFlag.NONE, "Road-connected Worker Hut must be active")
	_assert(sim.get_housing_population() == 6 and sim.get_total_population() == 16, "Connected Worker Hut must raise total population to 16")

	# 2. Pausing a house suspends its workforce contribution.
	sim.set_building_paused(hut.id, true)
	_assert(sim.get_total_population() == 10, "Paused Worker Hut must stop providing population")
	sim.set_building_paused(hut.id, false)
	_assert(sim.get_total_population() == 16, "Resumed Worker Hut must restore +6 population")

	# 3. Upgrading Worker Hut -> Artisan House (Tier 2 via Stewardship) raises housing from +6 to +14!
	sim.unlocked_techs[DataRegistry.TECH_STEWARDSHIP] = true
	sim.add_global_stock(DataRegistry.ITEM_BRICK, 30)
	sim.add_global_stock(DataRegistry.ITEM_CUT_STONE, 20)
	_assert(sim.upgrade_building(hut.id), "Worker Hut should upgrade in-place to Artisan House")
	_assert(hut.data.id == DataRegistry.BUILDING_ARTISAN_HOUSE, "Upgraded hut must become artisan_house")
	_assert(sim.get_housing_population() == 14 and sim.get_total_population() == 24, "Artisan House must provide +14 workers (total 24)")

	# 4. Population cap strictly gates worker dispatches (and building housing unlocks them immediately!).
	var sim_cap := SimulationEngine.new()
	sim_cap.setup_starting_map()
	sim_cap.balance = sim_cap.balance.duplicate()
	sim_cap.balance.starting_base_population = 1
	sim_cap.unlocked_techs[DataRegistry.TECH_LOGISTICS] = true
	var wh := sim_cap.place_building(DataRegistry.BUILDING_WAREHOUSE, Vector2i(17, 19), false, false, true)
	for x in range(19, 21):
		sim_cap.clear_decor_at(Vector2i(x, 20))
		sim_cap.place_road(Vector2i(x, 20), WorldGrid.ROAD_DIRT, false)
	wh.add_input(DataRegistry.ITEM_BRICK, 10)
	sim_cap.tick(0.1)
	_assert(sim_cap.get_active_worker_count() == 1, "With total population = 1, warehouse (cap 3) must only dispatch 1 worker")

	# Place & connect a Worker Hut (+6) -> warehouse immediately dispatches up to its full 3 workers!
	for dy in range(22, 24):
		for dx in range(18, 20):
			sim_cap.clear_decor_at(Vector2i(dx, dy))
	var hut2 := sim_cap.place_building(DataRegistry.BUILDING_WORKER_HUT, Vector2i(18, 22), false, false, true)
	sim_cap.clear_decor_at(Vector2i(19, 21))
	sim_cap.place_road(Vector2i(19, 21), WorldGrid.ROAD_DIRT, false)
	_assert(hut2 != null, "Second Worker Hut should place")
	sim_cap.tick(0.1)
	_assert(sim_cap.get_total_population() == 7, "Total population should now be 1 + 6 = 7")
	_assert(sim_cap.get_active_worker_count() == 3, "With 7 available workers, warehouse must now dispatch all 3 workers (got %d)" % sim_cap.get_active_worker_count())


func test_worker_construction_and_anti_softlock() -> void:
	# 1. Placed building starts under construction; builders walk off-road from Mastaba and construct it!
	var sim := SimulationEngine.new()
	sim.setup_starting_map()
	var built_ids: Array[int] = []
	sim.building_constructed.connect(func(b: BuildingInstance) -> void:
		built_ids.append(b.id)
	)

	var bricks_start := sim.get_global_stock(DataRegistry.ITEM_BRICK)
	_assert(bricks_start >= 65, "Starting brick stock should be at least 65")
	var hut := sim.place_building(DataRegistry.BUILDING_WORKER_HUT, Vector2i(17, 19), true, true)
	_assert(hut != null and hut.is_under_construction, "Newly placed Worker Hut must start under construction")
	_assert(hut.construction_progress == 0.0, "Initial construction progress must be 0.0")

	# Tick a little: builders dispatch and make progress.
	for _i in range(60):
		sim.tick(0.1)
	_assert(hut.construction_progress > 0.0, "Builders must walk to unlinked site and advance construction")

	# Pause mid-construction: progress freezes and builders are recalled!
	var prog_at_pause := hut.construction_progress
	if hut.is_under_construction:
		sim.set_building_paused(hut.id, true)
		for _i in range(20):
			sim.tick(0.1)
		_assert(is_equal_approx(hut.construction_progress, prog_at_pause), "Paused construction site must freeze progress")
		# Save v4 round-trip preserves under-construction state & progress!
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

	# 2. Cancelling a building under construction refunds 100% of its cost!
	var bricks_before_ws := sim.get_global_stock(DataRegistry.ITEM_BRICK)
	var ws_cancel := sim.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, Vector2i(15, 19), true, true)
	_assert(ws_cancel != null and ws_cancel.is_under_construction, "Brick Workshop blueprint should place under construction")
	sim.remove_building(ws_cancel.id, true)
	_assert(sim.get_global_stock(DataRegistry.ITEM_BRICK) == bricks_before_ws, "Deleting unfinished blueprint must refund 100% of bricks")

	# 3. Anti-softlock: without any Brick Workshop, last 25 bricks cannot be sunk into research!
	var sim_sl := SimulationEngine.new()
	sim_sl.setup_starting_map()
	sim_sl.global_stock[DataRegistry.ITEM_BRICK] = 25
	sim_sl.global_stock[DataRegistry.ITEM_PAPYRUS_SCROLL] = 0
	var check_res := sim_sl.can_contribute_to_tech(DataRegistry.TECH_MASONRY)
	_assert(not bool(check_res["ok"]), "Research must protect the last 25 starter bricks when no Brick Workshop exists")
	var contrib := sim_sl.contribute_to_tech(DataRegistry.TECH_MASONRY)
	_assert(int(contrib["contributed"]) == 0 and sim_sl.get_global_stock(DataRegistry.ITEM_BRICK) == 25, "Starter bricks must remain untouched to prevent softlock")

	# Once a Brick Workshop is placed, surplus bricks CAN be contributed normally!
	sim_sl.global_stock[DataRegistry.ITEM_BRICK] = 40
	sim_sl.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, Vector2i(15, 19), false, true)
	_assert(sim_sl.get_global_stock(DataRegistry.ITEM_BRICK) == 25, "Placing Brick Workshop should cost 15 bricks")
	var contrib2 := sim_sl.contribute_to_tech(DataRegistry.TECH_MASONRY)
	_assert(int(contrib2["contributed"]) == 25, "Once Brick Workshop exists, bricks can be contributed freely to research")


func test_pausing_building_reallocates_workers() -> void:
	# 1. With population = 2, Warehouse A uses both workers; pausing Warehouse A frees them for Warehouse B!
	var sim := SimulationEngine.new()
	sim.setup_starting_map()
	sim.balance = sim.balance.duplicate()
	sim.balance.starting_base_population = 2
	sim.unlocked_techs[DataRegistry.TECH_LOGISTICS] = true

	var mastaba := sim.get_monument_building()
	for dy in range(19, 25):
		for dx in range(17, 20):
			sim.clear_decor_at(Vector2i(dx, dy))
	var wh_a := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, Vector2i(17, 19), false, false, true)
	var wh_b := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, Vector2i(17, 22), false, false, true)
	_assert(wh_a != null and wh_b != null, "Both warehouses should place cleanly")
	for x in range(19, 21):
		sim.clear_decor_at(Vector2i(x, 20))
		sim.place_road(Vector2i(x, 20), WorldGrid.ROAD_DIRT, false)
	sim.clear_decor_at(Vector2i(19, 22))
	sim.place_road(Vector2i(19, 22), WorldGrid.ROAD_DIRT, false)
	sim.clear_decor_at(Vector2i(19, 21))
	sim.place_road(Vector2i(19, 21), WorldGrid.ROAD_DIRT, false)

	wh_a.add_input(DataRegistry.ITEM_BRICK, 10)
	sim.tick(0.1)
	_assert(sim._count_workers_for_home(wh_a.id) == 2 and sim.get_active_worker_count() == 2, "Warehouse A must occupy all 2 available workers")

	# Add bricks to Warehouse B -> cannot dispatch yet because population 2/2 is busy at Warehouse A.
	wh_b.add_input(DataRegistry.ITEM_BRICK, 10)
	sim.tick(0.1)
	_assert(sim._count_workers_for_home(wh_b.id) == 0, "Warehouse B must wait while population 2/2 is occupied by Warehouse A")

	# Pause Warehouse A while workers are LOADING -> freed immediately and Warehouse B takes them on next tick!
	sim.set_building_paused(wh_a.id, true)
	_assert(sim._count_workers_for_home(wh_a.id) == 0, "Pausing Warehouse A during LOADING must immediately free its workers")
	sim.tick(0.1)
	_assert(sim._count_workers_for_home(wh_b.id) == 2, "Warehouse B must immediately receive the 2 freed workers (got %d)" % sim._count_workers_for_home(wh_b.id))

	# 2. Same for builders: pausing Construction Site 1 recalls builders so Construction Site 2 gets them!
	var sim_b := SimulationEngine.new()
	sim_b.setup_starting_map()
	sim_b.balance = sim_b.balance.duplicate()
	sim_b.balance.starting_base_population = 2
	for dy in range(19, 24):
		for dx in range(17, 19):
			sim_b.clear_decor_at(Vector2i(dx, dy))
	var site1 := sim_b.place_building(DataRegistry.BUILDING_WORKER_HUT, Vector2i(17, 19), false, false)
	sim_b.tick(0.1)
	_assert(sim_b._count_builders_for_site(site1.id) == 2, "Site 1 must take both builders (2/2)")

	var site2 := sim_b.place_building(DataRegistry.BUILDING_WORKER_HUT, Vector2i(17, 22), false, false)
	sim_b.tick(0.1)
	_assert(sim_b._count_builders_for_site(site2.id) == 0, "Site 2 must wait while both builders are on Site 1")

	sim_b.set_building_paused(site1.id, true)
	for _i in range(120):
		sim_b.tick(0.1)
		if not site2.is_under_construction:
			break
	_assert(not site2.is_under_construction, "Freed builders from paused Site 1 must build Site 2 to completion")
	_assert(site1.is_under_construction and site1.is_paused, "Paused Site 1 must remain unfinished")
	_assert(mastaba != null, "Mastaba reference valid")

	# 3. Foundations can be placed with 0 or partial resources, wait until funded, refund only paid amount, and complete once funded!
	var sim_f := SimulationEngine.new()
	sim_f.setup_starting_map()
	sim_f.global_stock[DataRegistry.ITEM_BRICK] = 5 # Brick Workshop costs 15 bricks -> missing 10!
	var bp := sim_f.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, Vector2i(15, 19), false, true)
	_assert(bp != null and bp.is_under_construction, "Foundation must place even with insufficient bricks (5/15)")
	_assert(not bp.is_construction_funded(), "Foundation with 5/15 bricks must not be funded yet")
	_assert(int(bp.construction_paid.get(DataRegistry.ITEM_BRICK, 0)) == 5 and sim_f.get_global_stock(DataRegistry.ITEM_BRICK) == 0, "Available 5 bricks should be invested into foundation")

	for _i in range(60):
		sim_f.tick(0.1)
	_assert(bp.status_flag == BuildingInstance.StatusFlag.AWAITING_MATERIALS, "Unfunded foundation must report AWAITING_MATERIALS")
	_assert(bp.is_under_construction and bp.construction_progress == 0.0, "Unfunded foundation must NOT be completed by builders")

	# Cancelling a partially funded foundation refunds ONLY the 5 paid bricks (not 15)!
	var bp2 := sim_f.place_building(DataRegistry.BUILDING_WORKER_HUT, Vector2i(17, 19), false, true)
	_assert(bp2 != null and int(bp2.construction_paid.get(DataRegistry.ITEM_BRICK, 0)) == 0, "Zero-stock foundation should have 0 paid")
	sim_f.remove_building(bp2.id, true)
	_assert(sim_f.get_global_stock(DataRegistry.ITEM_BRICK) == 0, "Deleting a 0-paid foundation must refund 0 bricks (anti-exploit)")

	# Supply the remaining 10 bricks -> foundation auto-funds and builders finish constructing it!
	sim_f.add_global_stock(DataRegistry.ITEM_BRICK, 10)
	for _i in range(180):
		sim_f.tick(0.1)
		if not bp.is_under_construction:
			break
	_assert(bp.is_construction_funded() and not bp.is_under_construction, "Once remaining 10 bricks arrive, foundation must auto-fund and builders must finish it")

	# 4. Priority audit: Warehouse multi-item dispatch serves HIGH target before LOW target across different items!
	var sim_m := SimulationEngine.new()
	sim_m.setup_starting_map()
	sim_m.unlocked_techs[DataRegistry.TECH_LOGISTICS] = true
	for dy in range(18, 25):
		for dx in range(15, 21):
			sim_m.clear_decor_at(Vector2i(dx, dy))
	var wh_m := sim_m.place_building(DataRegistry.BUILDING_WAREHOUSE, Vector2i(17, 19), false, false, true)
	var ws_low := sim_m.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, Vector2i(15, 22), false, false, true)
	var mon_hi := sim_m.get_monument_building()
	for x in range(17, 21):
		sim_m.place_road(Vector2i(x, 21), WorldGrid.ROAD_DIRT, false)
	sim_m.place_road(Vector2i(16, 21), WorldGrid.ROAD_DIRT, false)
	sim_m.place_road(Vector2i(16, 22), WorldGrid.ROAD_DIRT, false)
	sim_m.set_building_priority(ws_low.id, BuildingInstance.Priority.LOW)
	sim_m.set_building_priority(mon_hi.id, BuildingInstance.Priority.HIGH)
	wh_m.add_input(DataRegistry.ITEM_CLAY, 5)  # index 0 -> for LOW workshop
	wh_m.add_input(DataRegistry.ITEM_BRICK, 1) # index 1 -> for HIGH monument
	sim_m.balance = sim_m.balance.duplicate()
	sim_m.balance.starting_base_population = 1 # Only 1 worker available!
	sim_m.tick(0.1)
	var dispatched_item := &""
	for w_id in sim_m.workers:
		dispatched_item = (sim_m.workers[w_id] as WorkerAgent).carried_resource_id
	_assert(dispatched_item == DataRegistry.ITEM_BRICK, "Warehouse with 1 worker must prioritize brick for HIGH Mastaba over clay for LOW Workshop")

	# 5. Priority audit: HIGH foundation gets bricks before auto-research AND before LOW foundation!
	var sim_rf := SimulationEngine.new()
	sim_rf.setup_starting_map()
	sim_rf.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, Vector2i(15, 19), false, false, true)
	sim_rf.global_stock[DataRegistry.ITEM_BRICK] = 0
	sim_rf.set_active_research(DataRegistry.TECH_MASONRY)
	for dy in range(19, 25):
		for dx in range(17, 20):
			sim_rf.clear_decor_at(Vector2i(dx, dy))
	var f_low := sim_rf.place_building(DataRegistry.BUILDING_WORKER_HUT, Vector2i(17, 19), false, true)
	var f_hi := sim_rf.place_building(DataRegistry.BUILDING_WORKER_HUT, Vector2i(17, 22), false, true)
	sim_rf.set_building_priority(f_low.id, BuildingInstance.Priority.LOW)
	sim_rf.set_building_priority(f_hi.id, BuildingInstance.Priority.HIGH)
	sim_rf.add_global_stock(DataRegistry.ITEM_BRICK, 6)
	sim_rf.tick(0.1)
	_assert(f_hi.is_construction_funded() and int(f_low.construction_paid.get(DataRegistry.ITEM_BRICK, 0)) == 0, "HIGH foundation must receive bricks before auto-research and LOW foundation")


func test_warehouse_full_redistribution_cycle() -> void:
	# End-to-end verification that resources stored in a Warehouse are actively consumed by Workshops & Monuments!
	var sim := SimulationEngine.new()
	sim.setup_starting_map()
	sim.unlocked_techs[DataRegistry.TECH_LOGISTICS] = true

	for dy in range(18, 25):
		for dx in range(14, 21):
			sim.clear_decor_at(Vector2i(dx, dy))

	var wh := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, Vector2i(17, 19), false, false, true)
	var ws := sim.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, Vector2i(14, 19), false, false, true)
	var mastaba := sim.get_monument_building()
	_assert(wh != null and ws != null and mastaba != null, "Warehouse, Brick Workshop, and Mastaba should exist")

	# Connect ws <-> wh <-> mastaba via dirt road along y=21.
	for x in range(14, 22):
		sim.place_road(Vector2i(x, 21), WorldGrid.ROAD_DIRT, false)

	# 1. Raw resource stored in Warehouse (clay) must drain completely into Brick Workshop!
	ws.add_input(DataRegistry.ITEM_WATER, 10)
	wh.add_input(DataRegistry.ITEM_CLAY, 5)
	for _i in range(400):
		sim.tick(0.1)
		if wh.get_stored_count(DataRegistry.ITEM_CLAY) == 0 and sim._count_workers_heading_to(ws.id) == 0:
			break
	_assert(wh.get_stored_count(DataRegistry.ITEM_CLAY) == 0, "Warehouse must drain all 5 stored clay into Brick Workshop (left: %d)" % wh.get_stored_count(DataRegistry.ITEM_CLAY))
	var in_kiln := 1 if ws.is_working else 0
	_assert(ws.get_input_count(DataRegistry.ITEM_CLAY) + in_kiln + int(sim.lifetime_produced.get(DataRegistry.ITEM_BRICK, 0)) >= 5, "All 5 clay from Warehouse must be received/crafted by Brick Workshop")

	# 2. Finished goods (bricks) stored in Warehouse while Mastaba is paused must deliver to Mastaba once resumed!
	sim.set_building_paused(mastaba.id, true)
	wh.add_input(DataRegistry.ITEM_BRICK, 6)
	sim.tick(0.2)
	_assert(wh.get_stored_count(DataRegistry.ITEM_BRICK) == 6, "Bricks should stay safely stored in Warehouse while Mastaba is paused")
	sim.set_building_paused(mastaba.id, false)
	for _i in range(500):
		sim.tick(0.1)
		if wh.get_stored_count(DataRegistry.ITEM_BRICK) == 0 and sim._count_workers_heading_to(mastaba.id) == 0:
			break
	_assert(wh.get_stored_count(DataRegistry.ITEM_BRICK) == 0, "Warehouse must empty all 6 stored bricks into resumed Mastaba (left: %d)" % wh.get_stored_count(DataRegistry.ITEM_BRICK))
	_assert(mastaba.get_delivered_count(DataRegistry.ITEM_BRICK) >= 6, "Mastaba must receive all 6 bricks redistributed from Warehouse")

	# 3. Research & construction directly use resources stored inside Warehouses (exact screenshot bugfix!).
	var sim_r := SimulationEngine.new()
	sim_r.setup_starting_map()
	sim_r.unlocked_techs[DataRegistry.TECH_MASONRY] = true
	sim_r.unlocked_techs[DataRegistry.TECH_LOGISTICS] = true
	sim_r.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, Vector2i(15, 19), false, false, true)
	for dy in range(19, 22):
		for dx in range(17, 19):
			sim_r.clear_decor_at(Vector2i(dx, dy))
	var wh_r := sim_r.place_building(DataRegistry.BUILDING_WAREHOUSE, Vector2i(17, 19), false, false, true)
	sim_r.global_stock[DataRegistry.ITEM_PAPYRUS_SCROLL] = 0
	sim_r.global_stock[DataRegistry.ITEM_BRICK] = 0
	sim_r.global_stock[DataRegistry.ITEM_CUT_STONE] = 0
	wh_r.add_input(DataRegistry.ITEM_PAPYRUS_SCROLL, 100)
	wh_r.add_input(DataRegistry.ITEM_BRICK, 100)
	wh_r.add_input(DataRegistry.ITEM_CUT_STONE, 100)

	_assert(sim_r.get_global_stock(DataRegistry.ITEM_PAPYRUS_SCROLL) == 100, "Global stock must include 100 scrolls stored in Warehouse")
	var contrib_r := sim_r.contribute_to_tech(DataRegistry.TECH_COPPER_PROSPECTING)
	_assert(int(contrib_r["contributed"]) > 0, "Research must be able to draw scrolls, bricks, and cut stone directly from Warehouse")
	_assert(wh_r.get_stored_count(DataRegistry.ITEM_PAPYRUS_SCROLL) == 0, "All 100 warehouse scrolls must be invested toward Copper Prospecting (110 req)")
	_assert(sim_r.get_tech_contributed(DataRegistry.TECH_COPPER_PROSPECTING, DataRegistry.ITEM_PAPYRUS_SCROLL) == 100, "Copper Prospecting must record 100 scrolls contributed from Warehouse")
	_assert(wh_r.get_stored_count(DataRegistry.ITEM_CUT_STONE) == 10, "Copper Prospecting (90 cut stone) must consume 90 of 100 from Warehouse, leaving 10")

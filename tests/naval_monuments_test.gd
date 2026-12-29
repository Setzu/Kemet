extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _initialize() -> void:
	var reg := DataRegistry.load_default()
	var sim := SimulationEngine.new(reg)
	sim.setup_starting_map(1337)
	var chain: Array[StringName] = []
	sim._collect_prereqs_topo(&"great_pyramid_tech", chain, {})
	for tid in [&"lifting_techniques", &"monumental_sites", &"monumental_engineering"]:
		check(tid in chain, str(tid))
	check(not chain.has(&"pharaoh_feasts") and not chain.has(&"sacred_architecture"), "Optional feasts and temple")
	check(not reg.get_tech(&"river_ports").prerequisites.has(&"shipbuilding"), "Independent ports")
	check(reg.get_tech(&"advanced_navigation").prerequisites.has(&"shipbuilding"), "Advanced fleet")
	check(&"grand_obelisk" in reg.get_tech(&"monumental_sites").unlocks_monuments, "Obelisk")
	check(&"solar_temple" in reg.get_tech(&"sacred_architecture").unlocks_monuments, "Temple")
	var legacy := SaveManager.serialize_simulation(sim)
	legacy.version = 9
	legacy.unlocked_techs = ["grand_monuments_1", "imperial_admin"]
	legacy.research_queue = ["great_pyramid_tech"]
	var old := SimulationEngine.new(reg)
	check(SaveManager.deserialize_simulation(old, legacy), "Legacy save")
	check(old.is_building_unlocked(&"grand_obelisk") and old.is_building_unlocked(&"solar_temple"), "Legacy monuments")
	check(not old.is_tech_unlocked(&"sacred_architecture"), "No free technology")
	check(old.research_queue.has(&"monumental_engineering"), "Migrated queue")
	check(not sim.is_building_unlocked(&"grand_obelisk"), "Fresh gates")
	var rl := sim.river_logistics
	check(rl.monument_capacity(sim) == 24, "Early capacity")
	sim.unlocked_techs[&"lifting_techniques"] = true
	check(rl.monument_capacity(sim) == 40, "Lifting")
	sim.unlocked_techs[&"shipbuilding"] = true
	check(rl.monument_capacity(sim) == 110, "Shipbuilding")
	sim.unlocked_techs[&"advanced_navigation"] = true
	sim.unlocked_techs[&"river_ports"] = true
	check(rl.monument_capacity(sim) == 165, "Late capacity")
	for id in [981, 982]:
		var port := BuildingInstance.new(id, reg.get_building(&"river_port"), Vector2i(12 + (id - 981) * 5, 10))
		sim.buildings[id] = port
		port.add_input(&"cut_stone", 150)
	var site := BuildingInstance.new(983, reg.get_building(&"grand_obelisk"), Vector2i(24, 10))
	sim.buildings[983] = site
	var result := rl.dispatch_monument_barge(sim, 981, 983)
	check(result.ok and result.loaded == 120, "Targeted dispatch")
	check(not rl.dispatch_monument_barge(sim, 981, 983).ok, "Port busy")
	check(not rl.dispatch_monument_barge(sim, 982, 983).ok, "No double booking")
	check(sim.buildings[982].get_input_count(&"cut_stone") == 150, "Second port intact")
	rl.tick(sim, 1.0)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(SaveManager.serialize_simulation(sim)))
	var restored := SimulationEngine.new(reg)
	check(SaveManager.deserialize_simulation(restored, saved), "Reload")
	var target: BuildingInstance = restored.buildings[983]
	check(target.get_reserved_count(&"cut_stone") == 120, "Reservation after reload")
	restored.river_logistics.tick(restored, 2.1)
	check(target.get_delivered_count(&"cut_stone") == 120 and target.get_reserved_count(&"cut_stone") == 0, "Arrival")
	check(restored.river_logistics.total_cargo_shipped == 120, "Actual shipped quantity")
	check(restored.persisted_monument_delivered.is_empty(), "Royal progress independent")
	print("Naval and monument branches: %d failures" % failures)
	quit(1 if failures else 0)

extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _initialize() -> void:
	var reg := DataRegistry.load_default()
	var report := TechExpansion.validate_tech_and_content_graph(reg)
	check(report.ok, str(report.issues))
	for preset in [&"peaceful", &"standard"]:
		var sim := SimulationEngine.new(reg)
		sim.setup_starting_map(1337)
		sim.game_mode.apply_preset(preset)
		sim.game_mode.apply_to_simulation(sim)
		check(sim.prosperity.peaceful_mode == (preset == &"peaceful"), "Mode")
		var chain := sim.queue_research(&"great_pyramid_tech")
		check(&"village_guard" not in chain and &"cartography" not in chain, "Optional defense")
		for needed in [&"royal_archives", &"primitive_navigation", &"weaving", &"carpentry", &"accounting", &"goldsmithing"]:
			check(needed in chain, str(needed))
		for tid in chain:
			check(sim.active_research_id == tid and sim.are_tech_prerequisites_met(tid), str(tid))
			var cost := sim.get_scaled_tech_cost(tid)
			for item in cost:
				var producer := reg.get_building(DataRegistry.SCIENCE_PRODUCERS[item])
				check(sim.is_tech_unlocked(producer.required_tech_id), "Producer for %s" % tid)
				sim._credit_research_progress(null, item, cost[item])
		check(sim.is_tech_unlocked(&"great_pyramid_tech"), "Pyramid research")
		check(not sim.is_building_unlocked(&"armory") and not sim.is_building_unlocked(&"barracks"), "No defense unlocks")
		check(sim.queue_research(&"village_guard").size() == 1, "Optional guard")
		sim._complete_active_research()
		check(sim.is_building_unlocked(&"armory"), "Manual guard research")
		sim.buildings[980] = BuildingInstance.new(980, reg.get_building(&"armory"), Vector2i(12, 12))
		check(sim.set_building_recipe(980, &"armory_bronze_weapons"), "Bronze weapons in armory")
		sim.buildings[981] = BuildingInstance.new(981, reg.get_building(&"toolmaker"), Vector2i(16, 12))
		check(not sim.set_building_recipe(981, &"armory_bronze_weapons"), "No weapons in toolmaker")
		var duration := sim.river_logistics.expedition_duration(sim, &"byblos")
		sim.unlocked_techs[&"cartography"] = true
		check(is_equal_approx(sim.river_logistics.expedition_duration(sim, &"byblos"), duration * 0.8), "Cartography")
		print(preset, " pyramid research chain: ", chain.size())
	var fresh := SimulationEngine.new(reg)
	fresh.setup_starting_map(1337)
	var old := SaveManager.serialize_simulation(fresh)
	old.version = 10
	old.game_mode.peaceful_mode = true
	old.active_research_id = "copper_tools"
	old.research_queue = ["village_guard", "bronze_alloy"]
	old.tech_progress = {"copper_tools": {"science_tablet": 3}}
	old.research_paused = true
	var loaded := SimulationEngine.new(reg)
	check(SaveManager.deserialize_simulation(loaded, old), "Load v10")
	check(loaded.research_paused and loaded.get_tech_contributed(&"copper_tools", &"science_tablet") == 3, "Preserved progress")
	check(&"village_guard" not in loaded.research_queue and &"primitive_navigation" in loaded.research_queue, "Peaceful migration")
	check(loaded.research_queue.find(&"royal_archives") < loaded.research_queue.find(&"copper_tools"), "Archives before tools")
	var broken := DataRegistry.load_default()
	broken.get_tech(&"bronze_alloy").prerequisites.erase(&"primitive_navigation")
	check(not TechExpansion.validate_tech_and_content_graph(broken).ok, "Missing rope must invalidate instruments")
	check(TechExpansion.validate_tech_and_content_graph(reg).ok, "Registry isolation")
	print("Industrial progression: %d failures" % failures)
	quit(1 if failures else 0)

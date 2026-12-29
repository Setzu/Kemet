extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _initialize() -> void:
	var reg := DataRegistry.load_default()
	var validation := TechExpansion.validate_tech_and_content_graph(reg)
	check(validation.ok, str(validation.issues))
	var sim := SimulationEngine.new(reg)
	sim.setup_starting_map(1337)
	for bid in reg.get_all_building_ids():
		var b := reg.get_building(bid)
		var gate := reg.get_tech(b.required_tech_id)
		if gate != null and b.buildable_directly:
			check(bid in gate.unlocks_buildings or bid in gate.unlocks_monuments, str(bid))
	for tid in reg.get_all_tech_ids():
		var t := reg.get_tech(tid)
		for bid in t.unlocks_buildings + t.unlocks_monuments:
			check(reg.get_building(bid).required_tech_id == tid, str(bid))
		for rid in t.unlocks_recipes:
			check(reg.get_recipe(rid).required_tech_id == tid, str(rid))
		for bid in t.production_targets:
			var b := BuildingInstance.new(999, reg.get_building(bid), Vector2i.ZERO)
			var before := sim.get_building_production_speed_multiplier(b)
			sim.unlocked_techs[tid] = true
			var after := sim.get_building_production_speed_multiplier(b)
			check(before > 0 and is_equal_approx(after / before, 1.0 + t.targeted_speed_bonus), "%s on %s" % [tid, bid])
			sim.unlocked_techs.erase(tid)
			sim.sim_index.invalidate_all()
	check(&"academy" in reg.get_tech(&"imperial_admin").unlocks_buildings, "Academy gate")
	check(&"artisan_house" in reg.get_tech(&"stewardship").unlocks_upgrades, "Artisans")
	check(&"sailmaker" in reg.get_tech(&"shipbuilding").unlocks_buildings, "Sails")
	check(not sim.is_building_unlocked(&"sailmaker"), "Locked sailmaker")
	sim.unlocked_techs[&"shipbuilding"] = true
	check(sim.is_building_unlocked(&"sailmaker"), "Unlocked sailmaker")
	var home := BuildingInstance.new(990, reg.get_building(&"worker_hut"), Vector2i.ZERO)
	home.road_connected = true
	sim.buildings[990] = home
	sim.sim_index.invalidate_all()
	var pop := sim.get_housing_population()
	sim.unlocked_techs[&"urban_planning"] = true
	check(sim.get_housing_population() >= pop + 2, "Housing")
	sim.buildings.erase(990)
	check(sim.get_construction_multiplier() == 1.0, "Base construction")
	sim.unlocked_techs[&"automated_construction"] = true
	check(sim.get_construction_multiplier() == 1.5, "Construction")
	var saved := SaveManager.serialize_simulation(sim)
	var restored := SimulationEngine.new(reg)
	check(SaveManager.deserialize_simulation(restored, saved), "Reload")
	check(restored.get_construction_multiplier() == 1.5 and restored.is_building_unlocked(&"sailmaker"), "Saved rewards")
	for id in [991, 992]:
		sim.buildings[id] = BuildingInstance.new(id, reg.get_building(&"river_port"), Vector2i(id - 980, 10))
	var rl := sim.river_logistics
	var route := rl.create_route(sim, 991, 992, [&"brick"])
	var boat := rl.build_boat(sim, 991, &"skiff", route, true)
	sim.buildings[991].add_input(&"brick", 5)
	rl.tick(sim, 0.99)
	check(rl.boats[boat].state == rl.BoatState.LOADING and rl.boats[boat].capacity == 24, "Base dock")
	sim.unlocked_techs[&"river_ports"] = true
	sim.unlocked_techs[&"advanced_navigation"] = true
	rl.tick(sim, 0.01)
	check(rl.boats[boat].state == rl.BoatState.SAILING_TO_DEST and rl.boats[boat].capacity == 36, "Dock and capacity")
	rl.from_dict(rl.to_dict())
	rl.tick(sim, 0.01)
	check(rl.boats[boat].capacity == 36, "Reload boat")
	print("Tech rewards: %d failures" % failures)
	quit(1 if failures else 0)

extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# This test emits button signals without running the audio mixer.
	var audio := root.get_node_or_null("UiSoundPlayer")
	if audio != null:
		audio.free()
	var reg := DataRegistry.load_default()
	var sim := SimulationEngine.new(reg)
	sim.setup_starting_map(1337)
	var dashboard := IndustrialDashboardPanel.new()
	root.add_child(dashboard)
	dashboard.size = Vector2(548, 478)
	dashboard.bind(sim, reg, Callable())
	dashboard._focus_tab.pressed.emit()
	check(dashboard._focus_buttons[&"industry"].disabled and not sim.choose_kingdom_focus(&"industry"), "Locked")
	sim.unlocked_techs[&"logistics"] = true
	dashboard.refresh()
	check(not sim.choose_kingdom_focus(&"invalid"), "Bad id")
	var field := BuildingInstance.new(910, reg.get_building(&"wheat_field"), Vector2i(12, 12))
	var kiln := BuildingInstance.new(911, reg.get_building(&"brick_workshop"), Vector2i(18, 12))
	var mine := BuildingInstance.new(912, reg.get_building(&"copper_mine"), Vector2i(24, 12))
	var food := sim.get_building_production_speed_multiplier(field)
	var industry := sim.get_building_production_speed_multiplier(kiln)
	var ore := sim.get_building_production_speed_multiplier(mine)
	var speed := sim.get_worker_speed_multiplier_at(Vector2i(12, 12))
	dashboard._focus_buttons[&"agriculture"].pressed.emit()
	check(sim.kingdom_focus.active == &"agriculture", "UI selection")
	check(is_equal_approx(sim.get_building_production_speed_multiplier(field), food * 1.30), "Agriculture")
	check(is_equal_approx(sim.get_building_production_speed_multiplier(mine), ore * 0.80), "Mining penalty")
	check(not sim.choose_kingdom_focus(&"balanced"), "No early cancellation")
	sim.sim_time += 60
	var saved: Dictionary = JSON.parse_string(JSON.stringify(SaveManager.serialize_simulation(sim)))
	var restored := SimulationEngine.new(reg)
	check(SaveManager.deserialize_simulation(restored, saved), "Reload")
	check(restored.kingdom_focus.active == &"agriculture" and restored.kingdom_focus.remaining(restored.sim_time) == 120, "Saved term")
	saved.erase("kingdom_focus")
	SaveManager.deserialize_simulation(restored, saved)
	check(restored.kingdom_focus.active == &"balanced", "Legacy balance")
	sim.sim_time += 120
	check(sim.choose_kingdom_focus(&"industry"), "Industry choice")
	check(is_equal_approx(sim.get_building_production_speed_multiplier(kiln), industry * 1.25), "Materials")
	check(is_equal_approx(sim.get_building_production_speed_multiplier(field), food * 0.82), "Food penalty")
	check(is_equal_approx(sim.get_construction_multiplier(), 1.2), "Construction")
	sim.sim_time += 180
	check(sim.choose_kingdom_focus(&"logistics"), "Logistics choice")
	check(is_equal_approx(sim.get_worker_speed_multiplier_at(Vector2i(12, 12)), speed * 1.25), "Travel")
	check(is_equal_approx(sim.get_load_time_multiplier(), 0.8) and is_equal_approx(sim.get_construction_multiplier(), 0.82), "Loading and penalty")
	sim.sim_time += 180
	check(sim.choose_kingdom_focus(&"economy"), "Economy choice")
	check(is_equal_approx(sim.get_building_production_speed_multiplier(kiln), industry * 0.90), "Materials penalty")
	var post := BuildingInstance.new(913, reg.get_building(&"trading_post"), Vector2i(30, 12))
	sim.buildings[913] = post
	post.add_input(&"brick", 30)
	var contract := sim.trade.create_contract(sim, 913, &"nubia_wood", 0, 18)
	check(contract > 0, "Contract")
	sim.trade.tick(sim, 46)
	check(post.get_input_count(&"raw_wood") == 10, "Import bonus")
	sim.trade.tick(sim, 46)
	check(post.get_input_count(&"raw_wood") == 18, "Import cap")
	sim.commissions._grant_rewards(sim, {"title_fr":"Test", "reward":{&"brick":20}})
	check(sim.salvage_piles.values().back().items[&"brick"] == 25, "Royal reward")
	sim.sim_time += 180
	check(sim.choose_kingdom_focus(&"balanced"), "Return to balance")
	check(is_equal_approx(sim.get_building_production_speed_multiplier(kiln), industry), "No residual effect")
	dashboard.refresh()
	await process_frame
	await process_frame
	print("Dashboard ", dashboard.size, " card ", dashboard._focus_cards[&"agriculture"].size)
	check(dashboard._focus_cards[&"agriculture"].size.x > 180, "Card width")
	dashboard.queue_free()
	await process_frame
	print("Kingdom focus: %d failures" % failures)
	quit(1 if failures else 0)

extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _initialize() -> void:
	var sim := SimulationEngine.new()
	sim.setup_starting_map(1337)
	var rc := sim.commissions
	var first := rc.available_commissions[0]
	check(first.req == {&"brick": 12} and first.time_limit == 0, "Opening order")
	sim.lifetime_produced[&"brick"] = 20
	rc.ensure_available_offers(sim)
	var titles := {}
	for offer in rc.available_commissions:
		check(not titles.has(offer.title_fr), "Duplicate offer")
		titles[offer.title_fr] = true
		if offer.time_limit > 0:
			check(not rc.accept_commission(sim, offer.id), "No timed order before depot")
	for tpl in rc.TEMPLATES:
		for item in tpl.req.keys() + tpl.reward.keys():
			check(sim.registry.get_item(item) != null, "Unknown item " + str(item))
	var depot := BuildingInstance.new(891, sim.registry.get_building(&"royal_depot"), Vector2i(12, 12))
	sim.buildings[depot.id] = depot
	check(rc.accept_commission(sim, first.id), "Accept starter")
	var timed_id := -1
	for offer in rc.available_commissions:
		if offer.time_limit > 0:
			timed_id = offer.id
	check(rc.accept_commission(sim, timed_id), "Accept timed order")
	rc.active_commissions[1].time_remaining = 0.1
	depot.add_input(&"brick", 12)
	rc.tick(sim, 0.2)
	check(rc.total_completed == 1 and rc.total_expired == 1 and rc.active_commissions.is_empty(), "Concurrent completion and expiry")
	for offer in rc.available_commissions:
		check(offer.title_fr != first.title_fr, "Introductory order cannot be farmed")
	sim.unlocked_techs[&"copper_prospecting"] = true
	sim.unlocked_techs[&"masonry"] = true
	rc.ensure_available_offers(sim)
	check(rc.available_commissions.any(func(o): return o.era == 2), "New era slot")
	sim.prosperity.peaceful_mode = true
	sim.unlocked_techs[&"village_guard"] = true
	check(not rc._can_supply(sim, {&"wood_shield": 1}), "Peaceful contracts")
	var site := BuildingInstance.new(892, sim.registry.get_building(&"mastaba"), Vector2i(18, 12))
	sim.buildings[site.id] = site
	sim._deliver_to_monument(site, &"brick", 29)
	check(site.tier == 0, "Premature foundation")
	sim._deliver_to_monument(site, &"brick", 1)
	check(site.tier == 1 and site.get_delivered_count(&"brick") == 30, "First milestone")
	sim._deliver_to_monument(site, &"brick", 10)
	var saved := SaveManager.serialize_simulation(sim)
	saved.version = 11
	saved.persisted_monument_tier = 0
	for entry in saved.buildings:
		if entry.id == site.id:
			entry.tier = 0
	var old_order: Dictionary = saved.royal_commissions.available[0].duplicate(true)
	old_order.req = {"sail": 10}
	old_order.delivered = {"sail": 3}
	old_order.status = "active"
	saved.royal_commissions.active = [old_order]
	var loaded := SimulationEngine.new()
	check(SaveManager.deserialize_simulation(loaded, saved), "Migration")
	var mon: BuildingInstance = loaded.buildings[site.id]
	check(mon.tier == 1 and mon.get_delivered_count(&"brick") == 40 and loaded.persisted_monument_tier == 1, "Keep old foundation progress")
	check(loaded.commissions.get_total_remaining_demands().get(&"sails") == 7, "Old sails contract")
	loaded._deliver_to_monument(mon, &"brick", 110)
	loaded._deliver_to_monument(mon, &"cut_stone", 60)
	check(mon.tier == 2, "Cumulative second stage")
	loaded._deliver_to_monument(mon, &"brick", 150)
	loaded._deliver_to_monument(mon, &"cut_stone", 90)
	loaded._deliver_to_monument(mon, &"papyrus_scroll", 50)
	check(mon.is_monument_complete(), "Final cost unchanged")
	print("Royal progression: %d failures" % failures)
	quit(1 if failures else 0)

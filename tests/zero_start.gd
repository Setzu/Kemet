extends "res://tests/sim_pacing_benchmark.gd"

func _initialize() -> void:
	var standard := "--standard" in OS.get_cmdline_user_args()
	var reg := DataRegistry.load_default()
	var failed := false
	var args := OS.get_cmdline_user_args()
	var duration := 2700 if "--extended" in args else 1800
	for map_seed in SEEDS:
		if "--one" in args and str(map_seed) not in args: continue
		var sim := SimulationEngine.new(reg)
		sim.setup_starting_map(map_seed)
		var m := sim.get_monument_building()
		var o := m.origin
		sim.world_gen.ensure_chunks_in_radius(o, 28.0, sim.grid)
		sim.sector_manager.reveal_circle(o, 22.0)
		var clay := _find_nearest_deposit(sim,o,DataRegistry.ITEM_CLAY,18)
		var water := _find_nearest_terrain(sim,o,WorldGrid.TERRAIN_WATER,20)
		var reed := _find_nearest_deposit(sim,o,DataRegistry.ITEM_PAPYRUS_REED,18)
		for x in range(o.x-16,o.x+17):
			var c := Vector2i(x,o.y-1)
			if sim.grid.is_in_bounds(c) and not sim.grid.is_water(c) and not sim.grid.has_building(c):
				if sim.grid.has_decor(c): sim.grid.remove_decor(c)
				sim.place_road(c,WorldGrid.ROAD_DIRT)
		for wh in sim.buildings.values():
			if wh.data.id == &"warehouse":
				if not standard: wh.take_stored(&"brick",wh.get_input_count(&"brick"))
				_connect_road_l_shape(sim,wh,m)
		var plan := _build_profile_plan(&"beginner")
		var idx := 0
		var first := -1
		var placed: BuildingInstance
		var workshop: BuildingInstance
		print("Map ",map_seed," start ",sim.get_global_stock(&"brick"))
		if not standard and sim.get_global_stock(&"brick") != 0: failed = true
		for sec in range(0,duration,10):
			if idx < 8 and (placed == null or not placed.is_under_construction) and sim.is_building_unlocked(plan[idx]):
				placed = _place_and_connect(sim,plan[idx],m,water,clay,reed,idx)
				if placed == null:
					push_error("Placement failed " + str(plan[idx]))
					failed = true
					break
				print(sec," ",plan[idx]," ",placed.construction_cost)
				if plan[idx] == &"brick_workshop": workshop = placed
				idx += 1
			if idx == 8 and not placed.is_under_construction and sim.active_research_id == &"" and sim.research_queue.is_empty() and not sim.is_tech_unlocked(&"masonry"):
				sim.queue_research(&"masonry")
			for i in range(50): sim.tick(0.2)
			if idx > 3 and placed.is_under_construction and sim.road_network.find_path(workshop, placed).is_empty():
				print("Relier la route isolée ",placed.data.id)
				if not _link_roads(sim,placed,workshop):
					push_error("Aucune liaison possible")
					failed = true
					break
			if sec % 300 == 290:
				print(sec+10," ",placed.data.id," ",placed.construction_paid," tech ",sim.active_research_id," ",sim.tech_progress)
			if duration > 1800 and sim.is_tech_unlocked(&"masonry"):
				print("First tech ",sec+10)
				break
			if first < 0 and sim.lifetime_produced.get(&"brick",0)>0: first = sec+10
		if placed == null: continue
		print("Last site ",placed.data.id," ",placed.road_connected," paid ",placed.construction_paid)
		print(map_seed," first ",first," production ",sim.lifetime_produced," tech ",sim.unlocked_techs," tier ",m.tier)
		if first < 0 or first > 300 or idx < 8: failed = true
		if duration > 1800 and not sim.is_tech_unlocked(&"masonry"):
			for b in sim.buildings.values():
				print(b.data.id," ",b.origin," roads ",sim.road_network.get_building_components(b)," ",b.output_storage," ",b.input_storage)
			failed = true
	quit(1 if failed else 0)



# Repair isolated roads using legal cells and the actual supplier's road network.
func _link_roads(sim: SimulationEngine, site: BuildingInstance, source: BuildingInstance) -> bool:
	var queue := sim.road_network.get_building_adjacent_roads(site).duplicate()
	var parent := {}
	for c in queue: parent[c] = c
	var components := sim.road_network.get_building_components(source)
	while not queue.is_empty() and parent.size() < 1500:
		var cell: Vector2i = queue.pop_front()
		if sim.grid.has_road(cell) and sim.road_network.get_cell_component(cell) in components:
			while parent[cell] != cell:
				if not sim.grid.has_road(cell):
					sim.place_road(cell)
				cell = parent[cell]
			return true
		for dir in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			var nb: Vector2i = cell + dir
			if parent.has(nb) or not sim.grid.is_in_bounds(nb): continue
			if sim.grid.has_road(nb) or sim.can_place_road(nb).ok:
				parent[nb] = cell
				queue.append(nb)
	return false

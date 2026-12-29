extends SceneTree

## Headless 30-Minute Early-Game Pacing Simulator (5 Player Profiles × 3 Procedural Seeds).
## Runs the REAL SimulationEngine with physical logistics, construction, science labs,
## royal commissions, and Mastaba progression — unreached milestones are reported as -1.

const SEEDS: Array[int] = [1337, 4242, 9001]
const SIM_DURATION_SEC: float = 1800.0 # 30 minutes
const DECISION_STEP_SEC: float = 10.0  # Player makes investment decisions every 10s
const TICK_DT: float = 0.2             # 5 simulation steps per second (exact 20Hz substeps inside engine)

const PROFILES: Array[StringName] = [
	&"beginner",
	&"researcher",
	&"industrial",
	&"logistics",
	&"optimizer",
]


func _initialize() -> void:
	print("=== KEMET 30-MIN PACING SIMULATION (3 seeds x 5 profiles) ===")
	var reg := DataRegistry.load_default()
	var args := OS.get_cmdline_user_args()
	print("profile,seed,first_brick_s,first_tech_s,commission_s,mastaba_t1_s,techs,bricks,tablets,next_step")
	for prof in PROFILES:
		if "--profile" in args and not String(prof) in args:
			continue
		for seed_val in SEEDS:
			if "--one" in args and not str(seed_val) in args:
				continue
			var r := _run_profile_sim(reg, prof, seed_val)
			print("%s,%d,%d,%d,%d,%d,%d,%d,%d,%s" % [prof, seed_val, r.t_first_prod, r.t_first_tech, r.t_first_comm, r.t_mastaba_t1, r.techs_unlocked, r.bricks_30m, r.tablets_30m, r.next_step])
	quit(0)


func _run_profile_sim(reg: DataRegistry, profile: StringName, seed_val: int) -> Dictionary:
	var sim := SimulationEngine.new(reg)
	sim.setup_starting_map(seed_val)
	var depot: BuildingInstance = sim.buildings.values()[0]
	var mastaba: BuildingInstance
	var origin := depot.origin
	sim.world_gen.ensure_chunks_in_radius(origin, 28.0, sim.grid)
	sim.sector_manager.reveal_circle(origin, 22.0)

	# Connect the starter warehouse to a central horizontal road avenue
	var ave_y := origin.y - 1
	for x in range(origin.x - 16, origin.x + 17):
		var c := Vector2i(x, ave_y)
		if sim.grid.is_in_bounds(c) and not sim.grid.is_water(c) and not sim.grid.has_building(c):
			if sim.grid.has_decor(c):
				sim.grid.remove_decor(c)
			sim.place_road(c, WorldGrid.ROAD_DIRT)

	# Optional comparison: join all entrances so the depot is not the only
	# bridge between otherwise disconnected groups of workshops.
	if "--connected" in OS.get_cmdline_user_args():
		for y in range(origin.y - 1, origin.y + depot.data.footprint.y + 1):
			for x in range(origin.x - 1, origin.x + depot.data.footprint.x + 1):
				var cell := Vector2i(x, y)
				if sim.grid.has_decor(cell):
					sim.grid.remove_decor(cell)
				if sim.can_place_road(cell).ok:
					sim.place_road(cell)
	# Find starter clay, reed, and water access near the central avenue
	var water_c := _find_nearest_terrain(sim, origin, WorldGrid.TERRAIN_WATER, 20)
	var clay_c := _find_nearest_deposit(sim, origin, DataRegistry.ITEM_CLAY, 18)
	var reed_c := _find_nearest_deposit(sim, origin, DataRegistry.ITEM_PAPYRUS_REED, 18)
	# Do not inject resources or buildings. Foundation funding uses regular workers.
	var plan := _build_profile_plan(profile)
	plan.append(&"mastaba")
	var plan_idx := 0
	var t_first_prod := -1.0
	var t_first_tech := -1.0
	var t_first_comm := -1.0
	var t_mastaba_t1 := -1.0
	var last_site: BuildingInstance
	var comm_accepted := false
	var research_started := false

	var elapsed := 0.0
	while elapsed < SIM_DURATION_SEC:
		# 1. Start/advance research queue according to profile
		if not research_started and _has_building(sim, DataRegistry.BUILDING_HOUSE_OF_LIFE):
			research_started = true
			if profile == &"logistics":
				sim.queue_research(DataRegistry.TECH_LOGISTICS)
				sim.queue_research(DataRegistry.TECH_MASONRY)
				sim.queue_research(DataRegistry.TECH_SITE_PLANNING)
			else:
				sim.queue_research(DataRegistry.TECH_MASONRY)
				sim.queue_research(DataRegistry.TECH_LOGISTICS)
				sim.queue_research(DataRegistry.TECH_SITE_PLANNING)
				sim.queue_research(DataRegistry.TECH_FAST_ROADS)

		# 2. Accept a royal commission once a Royal Depot exists
		if not comm_accepted and _has_building(sim, DataRegistry.BUILDING_ROYAL_DEPOT) and not sim.commissions.available_commissions.is_empty():
			var cid := int(sim.commissions.available_commissions[0]["id"])
			if sim.commissions.accept_commission(sim, cid):
				comm_accepted = true

		if plan_idx < plan.size() and (last_site == null or not last_site.is_under_construction):
			var bid := plan[plan_idx]
			if sim.is_building_unlocked(bid):
				last_site = _place_and_connect(sim, bid, depot, water_c, clay_c, reed_c, plan_idx)
				if last_site != null:
					if bid == &"mastaba":
						mastaba = last_site
					plan_idx += 1

		# Advance real simulation for DECISION_STEP_SEC
		var steps := int(round(DECISION_STEP_SEC / TICK_DT))
		for _s in range(steps):
			sim.tick(TICK_DT)
		elapsed += DECISION_STEP_SEC
		if "--debug" in OS.get_cmdline_user_args() and int(elapsed) % 300 == 0:
			print(elapsed, " ", sim.lifetime_produced)
			for b in sim.buildings.values():
				print(b.data.id, " ", b.origin, " ", sim.road_network.get_building_components(b), " ", b.construction_paid, " ", b.input_storage, " ", b.output_storage)

		# Record milestones
		if t_first_prod < 0 and int(sim.lifetime_produced.get(DataRegistry.ITEM_BRICK, 0)) >= 1:
			t_first_prod = elapsed
		if t_first_tech < 0 and sim.unlocked_techs.size() >= 1:
			t_first_tech = elapsed
		if t_first_comm < 0 and sim.commissions.total_completed >= 1:
			t_first_comm = elapsed
		if t_mastaba_t1 < 0 and mastaba != null and mastaba.tier >= 1:
			t_mastaba_t1 = elapsed

	return {
		"t_first_prod": t_first_prod, "t_first_tech": t_first_tech, "t_first_comm": t_first_comm,
		"t_mastaba_t1": t_mastaba_t1, "techs_unlocked": sim.get_unlocked_tech_count(),
		"bricks_30m": sim.lifetime_produced.get(&"brick", 0), "tablets_30m": sim.lifetime_produced.get(&"science_tablet", 0),
		"next_step": plan[plan_idx] if plan_idx < plan.size() else &"done",
	}


func _build_profile_plan(profile: StringName) -> Array[StringName]:
	match profile:
		&"beginner":
			return [
				DataRegistry.BUILDING_CLAY_EXTRACTOR,
				DataRegistry.BUILDING_WATER_PUMP,
				DataRegistry.BUILDING_BRICK_WORKSHOP,
				DataRegistry.BUILDING_WORKER_HUT,
				DataRegistry.BUILDING_REED_HARVESTER,
				DataRegistry.BUILDING_SCRIBE_WORKSHOP,
				DataRegistry.BUILDING_TABLET_WORKSHOP,
				DataRegistry.BUILDING_HOUSE_OF_LIFE,
				DataRegistry.BUILDING_ROYAL_DEPOT,
				DataRegistry.BUILDING_WAREHOUSE,
			]
		&"researcher":
			return [
				DataRegistry.BUILDING_CLAY_EXTRACTOR,
				DataRegistry.BUILDING_WATER_PUMP,
				DataRegistry.BUILDING_BRICK_WORKSHOP,
				DataRegistry.BUILDING_CLAY_EXTRACTOR,
				DataRegistry.BUILDING_REED_HARVESTER,
				DataRegistry.BUILDING_SCRIBE_WORKSHOP,
				DataRegistry.BUILDING_TABLET_WORKSHOP,
				DataRegistry.BUILDING_HOUSE_OF_LIFE,
				DataRegistry.BUILDING_WORKER_HUT,
				DataRegistry.BUILDING_SCRIBE_WORKSHOP,
				DataRegistry.BUILDING_TABLET_WORKSHOP,
				DataRegistry.BUILDING_HOUSE_OF_LIFE,
				DataRegistry.BUILDING_ROYAL_DEPOT,
			]
		&"industrial":
			return [
				DataRegistry.BUILDING_CLAY_EXTRACTOR,
				DataRegistry.BUILDING_CLAY_EXTRACTOR,
				DataRegistry.BUILDING_WATER_PUMP,
				DataRegistry.BUILDING_BRICK_WORKSHOP,
				DataRegistry.BUILDING_BRICK_WORKSHOP,
				DataRegistry.BUILDING_WORKER_HUT,
				DataRegistry.BUILDING_REED_HARVESTER,
				DataRegistry.BUILDING_SCRIBE_WORKSHOP,
				DataRegistry.BUILDING_TABLET_WORKSHOP,
				DataRegistry.BUILDING_HOUSE_OF_LIFE,
				DataRegistry.BUILDING_ROYAL_DEPOT,
				DataRegistry.BUILDING_WAREHOUSE,
			]
		&"logistics":
			return [
				DataRegistry.BUILDING_CLAY_EXTRACTOR,
				DataRegistry.BUILDING_WATER_PUMP,
				DataRegistry.BUILDING_BRICK_WORKSHOP,
				DataRegistry.BUILDING_WORKER_HUT,
				DataRegistry.BUILDING_REED_HARVESTER,
				DataRegistry.BUILDING_SCRIBE_WORKSHOP,
				DataRegistry.BUILDING_TABLET_WORKSHOP,
				DataRegistry.BUILDING_HOUSE_OF_LIFE,
				DataRegistry.BUILDING_WAREHOUSE,
				DataRegistry.BUILDING_ROYAL_DEPOT,
				DataRegistry.BUILDING_WORKER_HUT,
				DataRegistry.BUILDING_BRICK_WORKSHOP,
			]
		_: # optimizer
			return [
				DataRegistry.BUILDING_CLAY_EXTRACTOR,
				DataRegistry.BUILDING_CLAY_EXTRACTOR,
				DataRegistry.BUILDING_WATER_PUMP,
				DataRegistry.BUILDING_BRICK_WORKSHOP,
				DataRegistry.BUILDING_BRICK_WORKSHOP,
				DataRegistry.BUILDING_WORKER_HUT,
				DataRegistry.BUILDING_REED_HARVESTER,
				DataRegistry.BUILDING_SCRIBE_WORKSHOP,
				DataRegistry.BUILDING_SCRIBE_WORKSHOP,
				DataRegistry.BUILDING_TABLET_WORKSHOP,
				DataRegistry.BUILDING_HOUSE_OF_LIFE,
				DataRegistry.BUILDING_ROYAL_DEPOT,
				DataRegistry.BUILDING_WAREHOUSE,
			]


func _has_building(sim: SimulationEngine, b_id: StringName) -> bool:
	for bid in sim.buildings:
		var b: BuildingInstance = sim.buildings[bid]
		if b.data.id == b_id and not b.is_under_construction:
			return true
	return false


func _place_and_connect(sim: SimulationEngine, b_id: StringName, depot: BuildingInstance, water_c: Vector2i, clay_c: Vector2i, reed_c: Vector2i, _slot: int) -> BuildingInstance:
	var bd := sim.registry.get_building(b_id)
	if bd == null:
		return null
	var anchor := depot.origin
	if b_id == DataRegistry.BUILDING_WATER_PUMP:
		anchor = water_c
	elif b_id == DataRegistry.BUILDING_CLAY_EXTRACTOR:
		anchor = clay_c
	elif b_id == DataRegistry.BUILDING_REED_HARVESTER:
		anchor = reed_c

	# Search nearby open valid spot around anchor (or around the depot for workshops)
	var max_r := 6 if (b_id == DataRegistry.BUILDING_WATER_PUMP or b_id == DataRegistry.BUILDING_CLAY_EXTRACTOR or b_id == DataRegistry.BUILDING_REED_HARVESTER) else 14
	for r in range(1, max_r + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var c := anchor + Vector2i(dx, dy)
				if not sim.grid.is_in_bounds(c):
					continue
				# Clear minor decor in starter zone
				for fy in range(bd.footprint.y):
					for fx in range(bd.footprint.x):
						var dc := c + Vector2i(fx, fy)
						if sim.grid.has_decor(dc):
							sim.grid.remove_decor(dc)
				var chk := sim.can_place_building(b_id, c)
				if bool(chk["ok"]):
					var path := _road_to_depot(sim, bd.get_occupied_cells(c), depot)
					if path.is_empty():
						continue
					var inst := sim.place_building(b_id, c, false, true)
					if inst != null:
						for cell in path:
							if not sim.grid.has_road(cell):
								sim.place_road(cell)
						return inst
	return null


func _road_to_depot(sim: SimulationEngine, footprint: Array, depot: BuildingInstance) -> Array:
	var queue := []
	var parent := {}
	var directions := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
	for cell in footprint:
		for d in directions:
			var start: Vector2i = cell + d
			if start in footprint or parent.has(start):
				continue
			if sim.grid.has_road(start) or sim.can_place_road(start).ok:
				queue.append(start)
				parent[start] = start
	while not queue.is_empty() and parent.size() < 1500:
		var cur: Vector2i = queue.pop_front()
		for d in directions:
			var nb: Vector2i = cur + d
			if nb in depot.occupied_cells:
				var path := [cur]
				while parent[cur] != cur:
					cur = parent[cur]
					path.append(cur)
				return path
			if parent.has(nb) or nb in footprint or not sim.grid.is_in_bounds(nb):
				continue
			if sim.grid.has_road(nb) or sim.can_place_road(nb).ok:
				parent[nb] = cur
				queue.append(nb)
	return []


func _find_nearest_terrain(sim: SimulationEngine, center: Vector2i, terrain_id: StringName, radius: int) -> Vector2i:
	var best := Vector2i(-999, -999)
	var best_d := 999999
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var c := center + Vector2i(dx, dy)
			if sim.grid.is_in_bounds(c) and sim.grid.get_terrain(c) == terrain_id:
				var d := dx * dx + dy * dy
				if d < best_d:
					best_d = d
					best = c
	return best


func _find_nearest_deposit(sim: SimulationEngine, center: Vector2i, dep_id: StringName, radius: int) -> Vector2i:
	var best := Vector2i(-999, -999)
	var best_d := 999999
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var c := center + Vector2i(dx, dy)
			if sim.grid.is_in_bounds(c) and sim.grid.get_deposit(c) == dep_id:
				var d := dx * dx + dy * dy
				if d < best_d:
					best_d = d
					best = c
	return best

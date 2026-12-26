extends SceneTree

## Headless 30-Minute Early-Game Pacing Simulator (5 Player Profiles × 3 Procedural Seeds).
## Runs the REAL SimulationEngine with physical logistics, construction, science labs,
## royal commissions, and Mastaba progression — measuring real dead-time & milestones.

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
	var results_by_profile: Dictionary = {}

	for prof in PROFILES:
		var agg := {
			"runs": 0,
			"t_first_prod": 0.0,
			"t_first_tech": 0.0,
			"t_first_comm": 0.0,
			"t_mastaba_t1": 0.0,
			"dead_time_sec": 0.0,
			"max_dead_streak": 0.0,
			"techs_unlocked": 0.0,
			"bricks_30m": 0.0,
			"tablets_30m": 0.0,
			"softlocks": 0,
			"bottleneck_counts": {},
		}
		for seed_val in SEEDS:
			var r := _run_profile_sim(reg, prof, seed_val)
			agg["runs"] += 1
			agg["t_first_prod"] += float(r["t_first_prod"])
			agg["t_first_tech"] += float(r["t_first_tech"])
			agg["t_first_comm"] += float(r["t_first_comm"])
			agg["t_mastaba_t1"] += float(r["t_mastaba_t1"])
			agg["dead_time_sec"] += float(r["dead_time_sec"])
			agg["max_dead_streak"] += float(r["max_dead_streak"])
			agg["techs_unlocked"] += float(r["techs_unlocked"])
			agg["bricks_30m"] += float(r["bricks_30m"])
			agg["tablets_30m"] += float(r["tablets_30m"])
			if bool(r["softlock"]):
				agg["softlocks"] += 1
			for bk in r["bottlenecks"]:
				agg["bottleneck_counts"][bk] = int(agg["bottleneck_counts"].get(bk, 0)) + int(r["bottlenecks"][bk])
		results_by_profile[prof] = agg

	print("")
	print("Profile      | 1stProd | 1stTech | 1stComm | MastT1  | DeadTime | MaxStreak | Techs | Bricks | Tablets | Softlock")
	print("-------------+---------+---------+---------+---------+----------+-----------+-------+--------+---------+---------")
	for prof in PROFILES:
		var a: Dictionary = results_by_profile[prof]
		var n := float(maxi(1, int(a["runs"])))
		print("%-12s | %5.1fm  | %5.1fm  | %5.1fm  | %5.1fm  | %6.0fs  | %7.0fs  | %5.1f | %6.0f | %7.0f | %d" % [
			String(prof),
			(float(a["t_first_prod"]) / n) / 60.0,
			(float(a["t_first_tech"]) / n) / 60.0,
			(float(a["t_first_comm"]) / n) / 60.0,
			(float(a["t_mastaba_t1"]) / n) / 60.0,
			float(a["dead_time_sec"]) / n,
			float(a["max_dead_streak"]) / n,
			float(a["techs_unlocked"]) / n,
			float(a["bricks_30m"]) / n,
			float(a["tablets_30m"]) / n,
			int(a["softlocks"]),
		])
	quit(0)


func _run_profile_sim(reg: DataRegistry, profile: StringName, seed_val: int) -> Dictionary:
	var sim := SimulationEngine.new(reg)
	sim.setup_starting_map(seed_val)
	# Prepare a clean starter industrial zone adjacent to Nile & Mastaba on the real procedural map
	var mastaba := sim.get_monument_building()
	var origin := mastaba.origin
	sim.world_gen.ensure_chunks_in_radius(origin, 28.0, sim.grid)
	sim.sector_manager.reveal_circle(origin, 22.0)

	# Connect Mastaba and Starter Warehouse to a central horizontal road avenue
	var ave_y := origin.y - 1
	for x in range(origin.x - 16, origin.x + 17):
		var c := Vector2i(x, ave_y)
		if sim.grid.is_in_bounds(c) and not sim.grid.is_water(c) and not sim.grid.has_building(c):
			if sim.grid.has_decor(c):
				sim.grid.remove_decor(c)
			sim.place_road(c, WorldGrid.ROAD_DIRT)

	# Find or ensure starter clay, reed, and water access near the central avenue
	var water_c := _find_nearest_terrain(sim, origin, WorldGrid.TERRAIN_WATER, 20)
	var clay_c := _find_nearest_deposit(sim, origin, DataRegistry.ITEM_CLAY, 18)
	var reed_c := _find_nearest_deposit(sim, origin, DataRegistry.ITEM_PAPYRUS_REED, 18)
	if water_c == Vector2i(-999, -999):
		water_c = origin + Vector2i(-12, -2)
		sim.grid.set_terrain(water_c, WorldGrid.TERRAIN_WATER)
	if clay_c == Vector2i(-999, -999):
		clay_c = origin + Vector2i(-6, -4)
		sim.grid.set_terrain(clay_c, WorldGrid.TERRAIN_SAND)
		sim.grid.set_deposit(clay_c, DataRegistry.ITEM_CLAY, 220)
	if reed_c == Vector2i(-999, -999):
		reed_c = origin + Vector2i(6, -4)
		sim.grid.set_terrain(reed_c, WorldGrid.TERRAIN_SAND)
		sim.grid.set_deposit(reed_c, DataRegistry.ITEM_PAPYRUS_REED, 220)

	# Pause Mastaba briefly only for optimizer/researcher until brick chain runs; beginner leaves it open
	if profile == &"optimizer" or profile == &"researcher":
		sim.set_building_paused(mastaba.id, true)

	var plan := _build_profile_plan(profile)
	var plan_idx := 0
	var next_slot := 0
	var t_first_prod := SIM_DURATION_SEC
	var t_first_tech := SIM_DURATION_SEC
	var t_first_comm := SIM_DURATION_SEC
	var t_mastaba_t1 := SIM_DURATION_SEC
	var dead_time_sec := 0.0
	var current_dead_streak := 0.0
	var max_dead_streak := 0.0
	var bottlenecks: Dictionary = {}
	var comm_accepted := false
	var research_started := false

	var elapsed := 0.0
	while elapsed < SIM_DURATION_SEC:
		var acted := false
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
			acted = true

		# 2. Accept a royal commission once a Royal Depot exists
		if not comm_accepted and _has_building(sim, DataRegistry.BUILDING_ROYAL_DEPOT) and not sim.commissions.available_commissions.is_empty():
			var cid := int(sim.commissions.available_commissions[0]["id"])
			if sim.commissions.accept_commission(sim, cid):
				comm_accepted = true
				acted = true

		# 3. Try to execute the next build step in the profile's plan if affordable from physical stock
		if plan_idx < plan.size():
			var b_id: StringName = plan[plan_idx]
			var bd := reg.get_building(b_id)
			if bd != null and (bd.required_tech_id == &"" or sim.is_tech_unlocked(bd.required_tech_id)):
				if _can_afford_physically(sim, bd.build_cost):
					var placed := _place_and_connect(sim, b_id, mastaba, water_c, clay_c, reed_c, next_slot)
					if placed != null:
						# Fund foundation physically from starter warehouse / available stock (simulating player+workers hauling)
						_physically_fund_from_warehouses(sim, placed)
						plan_idx += 1
						next_slot += 1
						acted = true
						if b_id == DataRegistry.BUILDING_BRICK_WORKSHOP and mastaba.is_paused and plan_idx >= 6:
							sim.set_building_paused(mastaba.id, false)

		# Re-enable Mastaba after 10 minutes for optimizer/researcher so they progress monument too
		if mastaba.is_paused and elapsed >= 480.0:
			sim.set_building_paused(mastaba.id, false)
			acted = true

		# Measure meaningful investment availability (dead-time = no action taken AND no affordable useful building)
		var has_under_construction := false
		for bid in sim.buildings:
			if (sim.buildings[bid] as BuildingInstance).is_under_construction:
				has_under_construction = true
				break
		if not acted and not has_under_construction and plan_idx < plan.size():
			dead_time_sec += DECISION_STEP_SEC
			current_dead_streak += DECISION_STEP_SEC
			max_dead_streak = maxf(max_dead_streak, current_dead_streak)
		else:
			current_dead_streak = 0.0

		# Advance real simulation for DECISION_STEP_SEC
		var steps := int(round(DECISION_STEP_SEC / TICK_DT))
		for _s in range(steps):
			sim.tick(TICK_DT)
		elapsed += DECISION_STEP_SEC

		# Record milestones
		if t_first_prod >= SIM_DURATION_SEC and int(sim.lifetime_produced.get(DataRegistry.ITEM_BRICK, 0)) >= 1:
			t_first_prod = elapsed
		if t_first_tech >= SIM_DURATION_SEC and sim.unlocked_techs.size() >= 1:
			t_first_tech = elapsed
		if t_first_comm >= SIM_DURATION_SEC and sim.commissions.total_completed >= 1:
			t_first_comm = elapsed
		if t_mastaba_t1 >= SIM_DURATION_SEC and mastaba.tier >= 1:
			t_mastaba_t1 = elapsed

	var softlock := (int(sim.lifetime_produced.get(DataRegistry.ITEM_BRICK, 0)) < 5 and sim.get_global_stock(DataRegistry.ITEM_BRICK) < 10)
	return {
		"t_first_prod": t_first_prod,
		"t_first_tech": t_first_tech,
		"t_first_comm": t_first_comm,
		"t_mastaba_t1": t_mastaba_t1,
		"dead_time_sec": dead_time_sec,
		"max_dead_streak": max_dead_streak,
		"techs_unlocked": sim.unlocked_techs.size(),
		"bricks_30m": int(sim.lifetime_produced.get(DataRegistry.ITEM_BRICK, 0)),
		"tablets_30m": int(sim.lifetime_produced.get(DataRegistry.ITEM_SCIENCE_TABLET, 0)),
		"softlock": softlock,
		"bottlenecks": bottlenecks,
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


func _can_afford_physically(sim: SimulationEngine, cost: Dictionary) -> bool:
	for k in cost:
		var iid := StringName(k)
		var avail := sim.get_warehouse_stock(iid) + sim.get_producer_output_stock(iid)
		if avail < int(cost[k]):
			return false
	return true


func _physically_fund_from_warehouses(sim: SimulationEngine, site: BuildingInstance) -> void:
	if not site.is_under_construction:
		return
	for k in site.construction_cost:
		var iid := StringName(k)
		var rem := maxi(0, int(site.construction_cost[k]) - site.get_construction_delivered(iid))
		if rem <= 0:
			continue
		for bid in sim.buildings:
			var src: BuildingInstance = sim.buildings[bid]
			if src.id == site.id or src.is_under_construction:
				continue
			if src.data.category == BuildingData.Category.STORAGE:
				var take := mini(rem, src.get_input_count(iid))
				if take > 0 and src.take_stored(iid, take):
					site.deliver_construction_material(iid, take)
					rem -= take
			elif src.get_output_count(iid) > 0:
				var take_o := mini(rem, src.get_output_count(iid))
				if take_o > 0 and src.take_output(iid, take_o):
					site.deliver_construction_material(iid, take_o)
					rem -= take_o
			if rem <= 0:
				break


func _place_and_connect(sim: SimulationEngine, b_id: StringName, mastaba: BuildingInstance, water_c: Vector2i, clay_c: Vector2i, reed_c: Vector2i, slot: int) -> BuildingInstance:
	var bd := sim.registry.get_building(b_id)
	if bd == null:
		return null
	var anchor := mastaba.origin
	if b_id == DataRegistry.BUILDING_WATER_PUMP:
		anchor = water_c
	elif b_id == DataRegistry.BUILDING_CLAY_EXTRACTOR:
		anchor = clay_c
	elif b_id == DataRegistry.BUILDING_REED_HARVESTER:
		anchor = reed_c

	# Search nearby open valid spot around anchor (or around mastaba for workshops)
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
					var inst := sim.place_building(b_id, c, false, true)
					if inst != null:
						_connect_road_l_shape(sim, inst, mastaba)
						return inst
	return null


func _connect_road_l_shape(sim: SimulationEngine, a: BuildingInstance, b: BuildingInstance) -> void:
	# Find any open cell adjacent to building A and route via BFS to Mastaba's avenue!
	var starts: Array[Vector2i] = []
	for cell in a.occupied_cells:
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nb: Vector2i = cell + d
			if sim.grid.is_in_bounds(nb) and not sim.grid.is_water(nb) and not sim.grid.has_building(nb) and not starts.has(nb):
				starts.append(nb)
	if starts.is_empty():
		return
	var goal_y := b.origin.y - 1
	var q: Array[Vector2i] = [starts[0]]
	var parent: Dictionary = {starts[0]: starts[0]}
	var found := Vector2i(-999, -999)
	while not q.is_empty() and parent.size() < 900:
		var cur: Vector2i = q.pop_front()
		if cur.y == goal_y and sim.grid.has_road(cur):
			found = cur
			break
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nb: Vector2i = cur + d
			if parent.has(nb) or not sim.grid.is_in_bounds(nb) or sim.grid.is_water(nb) or sim.grid.has_building(nb):
				continue
			parent[nb] = cur
			q.append(nb)
	if found == Vector2i(-999, -999):
		return
	var step := found
	while true:
		if sim.grid.has_decor(step):
			sim.grid.remove_decor(step)
		if not sim.grid.has_road(step):
			sim.place_road(step, WorldGrid.ROAD_DIRT)
		if step == parent[step]:
			break
		step = parent[step]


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

extends SceneTree

## Reproducible Phase 1 scale benchmark suite for Kemet.
## Measures simulation tick performance at 20, 100, 500, 1000, and 5000 buildings & workers
## at both 1x (normal) and 3x (accelerated) simulation speeds.

const SCENARIOS: Array[int] = [20, 100, 500, 1000, 5000]
const WARMUP_TICKS: int = 10
const MEASURED_TICKS: int = 40


func _initialize() -> void:
	print("=== KEMET PHASE 1 SCALE BENCHMARK ===")
	print("Scenario | Buildings | ActiveWorkers | 1x Tick(ms) | 3x Step(ms) | Est. Sim FPS (1x)")
	print("---------+-----------+---------------+-------------+-------------+------------------")
	for count in SCENARIOS:
		_run_scenario(count)
	print("=== BENCHMARK COMPLETE ===")
	quit(0)


func _run_scenario(target_buildings: int) -> void:
	var sim := SimulationEngine.new()
	var cfg := WorldGenConfig.new()
	# Expand map bounds cleanly when placing 5,000 buildings (each 4-building industrial cluster takes 10x4 tiles).
	var clusters_needed := maxi(1, int(ceil(float(target_buildings) / 4.0)))
	var cols := maxi(8, int(ceil(sqrt(float(clusters_needed)))))
	var rows := int(ceil(float(clusters_needed) / float(cols)))
	var need_w := maxi(224, cols * 12 + 32)
	var need_h := maxi(160, rows * 6 + 32)
	cfg.world_chunks = Vector2i(int(ceil(float(need_w) / 16.0)), int(ceil(float(need_h) / 16.0)))
	sim.world_gen_config = cfg
	sim.setup_starting_map(1337)
	sim.unlocked_techs[DataRegistry.TECH_LOGISTICS] = true
	sim.balance = sim.balance.duplicate()
	sim.balance.starting_base_population = target_buildings * 2

	# Clear and reveal a clean industrial grid starting at (28, 16)
	var placed := 0
	for r in range(rows):
		if placed >= target_buildings:
			break
		var base_y := 16 + r * 6
		for c in range(cols):
			if placed >= target_buildings:
				break
			var base_x := 28 + c * 12
			# Prepare 11x5 pad
			for dy in range(5):
				for dx in range(11):
					var cell := Vector2i(base_x + dx, base_y + dy)
					sim.sector_manager.set_cell_discovered(cell, true)
					sim.grid.set_terrain(cell, WorldGrid.TERRAIN_SAND)
					sim.grid.set_deposit(cell, &"")
					sim.grid.remove_decor(cell)
					sim.grid.clear_road(cell)

			# Place a 4-building working industrial block: Clay Deposit -> Clay Extractor -> Brick Workshop -> Warehouse + Worker Hut
			sim.grid.set_deposit(Vector2i(base_x, base_y), DataRegistry.ITEM_CLAY, 5000, 5000)
			var ext := sim.place_building(DataRegistry.BUILDING_CLAY_EXTRACTOR, Vector2i(base_x + 1, base_y), false, false, true)
			if ext != null:
				ext.add_output(DataRegistry.ITEM_CLAY, 6)
				placed += 1
			if placed < target_buildings:
				var ws := sim.place_building(DataRegistry.BUILDING_BRICK_WORKSHOP, Vector2i(base_x + 4, base_y), false, false, true)
				if ws != null:
					ws.add_input(DataRegistry.ITEM_WATER, 10)
					ws.add_output(DataRegistry.ITEM_BRICK, 4)
					placed += 1
			if placed < target_buildings:
				var wh := sim.place_building(DataRegistry.BUILDING_WAREHOUSE, Vector2i(base_x + 7, base_y), false, false, true)
				if wh != null:
					wh.add_input(DataRegistry.ITEM_CLAY, 10)
					placed += 1
			if placed < target_buildings:
				var hut := sim.place_building(DataRegistry.BUILDING_WORKER_HUT, Vector2i(base_x + 9, base_y), false, false, true)
				if hut != null:
					placed += 1

			# Local road connecting the cluster (y = base_y + 2)
			for dx in range(1, 11):
				sim.place_road(Vector2i(base_x + dx, base_y + 2), WorldGrid.ROAD_DIRT, false)

	# Warmup so workers dispatch and caches populate
	for _i in range(WARMUP_TICKS):
		sim.tick(SimulationEngine.SIM_TICK_DT)

	var active_workers := sim.get_active_worker_count()

	# Measure 1x speed (1 sim tick = 0.05s)
	var m_ticks := 10 if target_buildings >= 5000 else MEASURED_TICKS
	var t0 := Time.get_ticks_usec()
	for _i in range(m_ticks):
		sim.tick(SimulationEngine.SIM_TICK_DT)
	var t1 := Time.get_ticks_usec()
	var avg_1x_ms := float(t1 - t0) / float(m_ticks) / 1000.0

	# Measure 3x speed (3 sim ticks = 0.15s per call)
	var m_ticks_3x := maxi(4, m_ticks / 2)
	var t2 := Time.get_ticks_usec()
	for _i in range(m_ticks_3x):
		sim.tick(SimulationEngine.SIM_TICK_DT * 3.0)
	var t3 := Time.get_ticks_usec()
	var avg_3x_ms := float(t3 - t2) / float(m_ticks_3x) / 1000.0

	# Since 1 sim tick runs at 20 Hz (50ms budget), estimate max FPS if simulation is the only cost
	var sim_fps := 1000.0 / maxf(avg_1x_ms, 0.001)
	print(
		"%8d | %9d | %13d | %11.3f | %11.3f | %16.1f" % [
			target_buildings,
			sim.buildings.size(),
			active_workers,
			avg_1x_ms,
			avg_3x_ms,
			sim_fps,
		]
	)

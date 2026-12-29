class_name SaveManager
extends RefCounted

const DEFAULT_SAVE_PATH: String = "user://savegame.json"
const SAVE_VERSION: int = 12
const LogisticsRouteScript := preload("res://scripts/core/systems/logistics_route.gd")


static func has_save(path: String = DEFAULT_SAVE_PATH) -> bool:
	return FileAccess.file_exists(path)


static func save_simulation(sim: SimulationEngine, path: String = DEFAULT_SAVE_PATH) -> Dictionary:
	var payload := serialize_simulation(sim)
	var json_str := JSON.stringify(payload, "\t")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "message_fr": "Erreur d'écriture de la sauvegarde."}
	file.store_string(json_str)
	file.close()
	return {"ok": true, "message_fr": "Partie sauvegardée !"}


static func load_simulation(sim: SimulationEngine, path: String = DEFAULT_SAVE_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "message_fr": "Aucune sauvegarde trouvée."}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"ok": false, "message_fr": "Impossible d'ouvrir la sauvegarde."}
	var content := file.get_as_text()
	file.close()

	var parsed: Variant = JSON.parse_string(content)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"ok": false, "message_fr": "Fichier de sauvegarde invalide."}

	var ok := deserialize_simulation(sim, parsed as Dictionary)
	if not ok:
		return {"ok": false, "message_fr": "Échec du chargement de la sauvegarde."}
	return {"ok": true, "message_fr": "Partie chargée !"}


static func serialize_simulation(sim: SimulationEngine) -> Dictionary:
	var grid := sim.grid

	var terrain_list: Array = []
	for cell_key in grid.terrain_tiles:
		var c: Vector2i = cell_key
		terrain_list.append([c.x, c.y, String(grid.terrain_tiles[cell_key])])

	var saplings := []
	for cell in grid.saplings:
		saplings.append([cell.x, cell.y, grid.saplings[cell]])
	var deposit_list: Array = []
	for cell_key in grid.deposits:
		var c: Vector2i = cell_key
		deposit_list.append([
			c.x,
			c.y,
			String(grid.deposits[cell_key]),
			grid.get_deposit_amount(c),
			grid.get_deposit_max_amount(c),
		])

	var decor_list: Array = []
	for cell_key in grid.decor:
		var c: Vector2i = cell_key
		var d: Dictionary = grid.decor[cell_key]
		var off: Vector2 = d["offset"]
		decor_list.append({
			"x": c.x,
			"y": c.y,
			"kind": String(d["kind"]),
			"variant": int(d["variant"]),
			"scale": float(d["scale"]),
			"ox": off.x,
			"oy": off.y,
		})

	var road_list: Array = []
	for cell_key in grid.roads:
		var c: Vector2i = cell_key
		road_list.append([c.x, c.y, String(grid.roads[cell_key])])

	var building_list: Array = []
	for b_id in sim.buildings:
		var b: BuildingInstance = sim.buildings[b_id]
		building_list.append({
			"id": b.id,
			"data_id": String(b.data.id),
			"ox": b.origin.x,
			"oy": b.origin.y,
			"input_storage": {} if (b.is_shared_warehouse() and not b.is_under_construction) else _dict_sn_to_str(b.input_storage),
			"output_storage": _dict_sn_to_str(b.output_storage),
			"incoming_reserved": _dict_sn_to_str(b.incoming_reserved),
			"is_working": b.is_working,
			"work_timer": b.work_timer,
			"work_progress": b.work_progress,
			"use_carts": b.use_carts,
			"is_paused": b.is_paused,
			"priority": b.priority,
			"logistics": b.logistics.to_dict(),
			"active_recipe_id": String(b.active_recipe.id) if b.active_recipe != null else "",
			"is_under_construction": b.is_under_construction,
			"construction_progress": b.construction_progress,
			"construction_time": b.construction_time,
			"construction_cost": _dict_sn_to_str(b.construction_cost),
			"construction_paid": _dict_sn_to_str(b.construction_paid),
			"is_upgrading": b.is_upgrading,
			"upgrade_target_id": String(b.upgrade_target_id),
			"upgrade_cost": _dict_sn_to_str(b.upgrade_cost),
			"upgrade_paid": _dict_sn_to_str(b.upgrade_paid),
			"upgrade_progress": b.upgrade_progress,
			"upgrade_time": b.upgrade_time,
			"upgrade_started_at": b.upgrade_started_at,
			"delivered_items": _dict_sn_to_str(b.delivered_items),
			"tier": b.tier,
			"dispatch_cursor": b.dispatch_cursor,
			"created_at_time": b.created_at_time,
			"survey_target_sector": [b.survey_target_sector.x, b.survey_target_sector.y],
			"survey_target_sectors": _vec2i_array_to_json(b.survey_target_sectors),
			"survey_requirements": _dict_sn_to_str(b.survey_requirements),
			"survey_completed": b.survey_completed,
		})

	var worker_list: Array = []
	for w_id in sim.workers:
		var w: WorkerAgent = sim.workers[w_id]
		var rc_arr: Array = []
		for rc in w.road_cells:
			rc_arr.append([rc.x, rc.y])
		var wp_arr: Array = []
		for wp in w.waypoints:
			wp_arr.append([wp.x, wp.y])
		worker_list.append({
			"id": w.id,
			"home_id": w.home_building_id,
			"target_id": w.target_building_id,
			"item_id": String(w.carried_resource_id),
			"transport_type": int(w.transport_type),
			"carry_capacity": w.carry_capacity,
			"carried_amount": w.carried_amount,
			"state": int(w.state),
			"road_cells": rc_arr,
			"waypoints": wp_arr,
			"waypoint_index": w.waypoint_index,
			"px": w.world_pos.x,
			"py": w.world_pos.y,
			"fx": w.facing.x,
			"fy": w.facing.y,
			"walk_phase": w.walk_phase,
			"action_timer": w.action_timer,
			"action_duration": w.action_duration,
			"speed": w.speed,
			"skin_variant": w.skin_variant,
		})

	var techs_arr: Array = []
	for tid in sim.unlocked_techs:
		if sim.unlocked_techs[tid]:
			techs_arr.append(String(tid))

	var tech_prog_dict: Dictionary = {}
	for tid in sim.tech_progress:
		tech_prog_dict[String(tid)] = _dict_sn_to_str(sim.tech_progress[tid])

	var disc_sectors: Array = []
	if sim.sector_manager != null:
		for sc in sim.sector_manager.get_discovered_sectors():
			disc_sectors.append([sc.x, sc.y])

	var gen_chunks: Array = []
	if sim.world_gen != null:
		for ch in sim.world_gen.generated_chunks:
			var cc: Vector2i = ch
			gen_chunks.append([cc.x, cc.y])

	var route_list: Array = []
	for r_id in sim.logistics_routes:
		var r: LogisticsRouteScript = sim.logistics_routes[r_id]
		route_list.append(r.to_dict())

	var salvage_list: Array = []
	for pid in sim.salvage_piles:
		var pile: Dictionary = sim.salvage_piles[pid]
		var c: Vector2i = pile.get("cell", Vector2i.ZERO)
		salvage_list.append({
			"id": int(pile.get("id", pid)),
			"x": c.x,
			"y": c.y,
			"items": _dict_sn_to_str(pile.get("items", {})),
		})

	return {
		"version": SAVE_VERSION,
		"legacy_monument_access": sim.legacy_monument_access.duplicate(),
		"world_seed": sim.world_seed,
		"world_gen": {
			"seed": sim.world_seed,
			"generated_chunks": gen_chunks,
			"wild_resources": true,
			"wood_groves": true,
			"spawn_cell": [sim.world_gen.spawn_cell.x, sim.world_gen.spawn_cell.y] if sim.world_gen != null else [28, 80],
			"mastaba_origin": [sim.world_gen.mastaba_origin.x, sim.world_gen.mastaba_origin.y] if sim.world_gen != null else [29, 78],
		},
		"sim_time": sim.sim_time,
		"kingdom_focus": sim.kingdom_focus.to_dict(),
		"sender_cursor": sim._sender_cursor.duplicate(),
		"tick_count": sim.tick_count,
		"next_building_id": sim._next_building_id,
		"next_worker_id": sim._next_worker_id,
		"ration_buff_timer": sim.ration_buff_timer,
		"active_monument_id": String(sim.active_monument_id),
		"active_research_id": String(sim.active_research_id),
		"research_queue": sim.research_queue.map(func(t: StringName) -> String: return String(t)),
		"research_paused": sim.research_paused,
		"victory_achieved_flag": sim.victory_achieved_flag,
		"persisted_monument_tier": sim.persisted_monument_tier,
		"persisted_monument_delivered": _dict_sn_to_str(sim.persisted_monument_delivered),
		"global_stock": _dict_sn_to_str(sim.global_stock),
		"shared_warehouse_pool": _dict_sn_to_str(sim.shared_warehouse_pool),
		"west_warehouse_pool": _dict_sn_to_str(sim.west_warehouse_pool),
		"lifetime_produced": _dict_sn_to_str(sim.lifetime_produced),
		"unlocked_techs": techs_arr,
		"tech_progress": tech_prog_dict,
		"sectors": {
			"sector_size": sim.sector_manager.sector_size if sim.sector_manager != null else SectorManager.DEFAULT_SECTOR_SIZE,
			"grid_dims": [
				sim.sector_manager.grid_dims.x if sim.sector_manager != null else SectorManager.DEFAULT_GRID_DIMS.x,
				sim.sector_manager.grid_dims.y if sim.sector_manager != null else SectorManager.DEFAULT_GRID_DIMS.y,
			],
			"discovered": disc_sectors,
			"explored_rle": sim.sector_manager.serialize_explored_rle() if sim.sector_manager != null else [],
		},
		"bounds": [
			grid.playable_bounds.position.x,
			grid.playable_bounds.position.y,
			grid.playable_bounds.size.x,
			grid.playable_bounds.size.y,
		],
		"terrain": terrain_list,
		"saplings": saplings,
		"deposits": deposit_list,
		"decor": decor_list,
		"roads": road_list,
		"buildings": building_list,
		"workers": worker_list,
		"logistics_routes": route_list,
		"next_route_id": sim._next_route_id,
		"salvage_piles": salvage_list,
		"next_salvage_id": sim._next_salvage_id,
		"prosperity": sim.prosperity.to_dict(),
		"threats": sim.threats.to_dict(),
		"exploration_pois": sim.exploration_pois.to_dict(),
		"citizen_needs": sim.citizen_needs.to_dict(),
		"edicts": sim.edicts.to_dict(),
		"achievements": sim.achievements.to_dict(),
		"tutorial": sim.tutorial.to_dict(),
		"royal_commissions": sim.commissions.to_dict(),
		"environment": sim.environment.to_dict(),
		"river_logistics": sim.river_logistics.to_dict(),
		"external_trade": sim.trade.to_dict(),
		"regional_districts": sim.regions.to_dict(),
		"game_mode": _serialize_game_mode(sim),
		"milestones": sim.milestones.to_dict(),
	}


static func deserialize_simulation(sim: SimulationEngine, data: Dictionary) -> bool:
	if not data.has("buildings") or not data.has("bounds"):
		return false

	var b_arr: Array = data["bounds"]
	var bounds := Rect2i(int(b_arr[0]), int(b_arr[1]), int(b_arr[2]), int(b_arr[3]))
	var new_grid := WorldGrid.new(bounds)

	for entry in data.get("terrain", []):
		new_grid.set_terrain(Vector2i(int(entry[0]), int(entry[1])), StringName(str(entry[2])))

	for entry in data.get("saplings", []):
		new_grid.saplings[Vector2i(int(entry[0]), int(entry[1]))] = float(entry[2])
	for entry in data.get("deposits", []):
		var dep_cell := Vector2i(int(entry[0]), int(entry[1]))
		var dep_id := StringName(str(entry[2]))
		if dep_id == &"sand":
			continue
		if entry.size() >= 5:
			new_grid.set_deposit(dep_cell, dep_id, int(entry[3]), int(entry[4]))
		else:
			var def_res := sim.balance.get_deposit_tile_reserve(dep_id)
			new_grid.set_deposit(dep_cell, dep_id, def_res, def_res)

	# Restore permanent landmarks (ruins) and auto-clearing micro-decor, while skipping legacy removed clearable obstacles.
	for entry in data.get("decor", []):
		if entry is Dictionary:
			var dc := Vector2i(int(entry.get("x", 0)), int(entry.get("y", 0)))
			var dk := StringName(str(entry.get("kind", "")))
			if dk in [&"ruins", &"micro_grass", &"micro_scrub", &"micro_pebbles", &"micro_bush"]:
				var dv := int(entry.get("variant", 0))
				var ds := float(entry.get("scale", 1.0))
				var doff := Vector2(float(entry.get("ox", 0.0)), float(entry.get("oy", 0.0)))
				new_grid.set_decor(dc, dk, dv, ds, doff)

	for entry in data.get("roads", []):
		new_grid.set_road(Vector2i(int(entry[0]), int(entry[1])), StringName(str(entry[2])))

	# Reconstruct SectorManager (v5 tile RLE bitmap or legacy v1-v4 sector saves!).
	var new_sm := SectorManager.new()
	if data.has("sectors") and typeof(data["sectors"]) == TYPE_DICTIONARY:
		var sd: Dictionary = data["sectors"]
		var s_size := int(sd.get("sector_size", SectorManager.DEFAULT_SECTOR_SIZE))
		var gd_arr: Array = sd.get("grid_dims", [SectorManager.DEFAULT_GRID_DIMS.x, SectorManager.DEFAULT_GRID_DIMS.y])
		new_sm = SectorManager.new(s_size, Vector2i(int(gd_arr[0]), int(gd_arr[1])))
		if sd.has("explored_rle") and typeof(sd["explored_rle"]) == TYPE_ARRAY and not (sd["explored_rle"] as Array).is_empty():
			new_sm.deserialize_explored_rle(sd["explored_rle"])
		else:
			for sc_entry in sd.get("discovered", []):
				var sc := Vector2i(int(sc_entry[0]), int(sc_entry[1]))
				if new_sm.is_valid_sector(sc):
					new_sm.discover_sector(sc)
	else:
		var active_cells: Array[Vector2i] = []
		for r_cell in new_grid.roads:
			active_cells.append(r_cell)
		new_sm.setup_for_legacy_save(bounds, active_cells)

	# Restore procedural WorldGenerator seed & already-generated chunk registry (never overwrites edits!)
	if data.has("world_gen") and typeof(data["world_gen"]) == TYPE_DICTIONARY:
		var wg_d: Dictionary = data["world_gen"]
		var saved_seed := int(wg_d.get("seed", data.get("world_seed", 1337)))
		sim.world_seed = saved_seed
		if sim.world_gen_config == null:
			sim.world_gen_config = WorldGenConfig.new()
		sim.world_gen = WorldGenerator.new(saved_seed, sim.world_gen_config)
		var sp_arr: Array = wg_d.get("spawn_cell", [-1, -1])
		var ms_arr: Array = wg_d.get("mastaba_origin", [-1, -1])
		var sp_v := Vector2i(int(sp_arr[0]), int(sp_arr[1])) if sp_arr.size() >= 2 else Vector2i(-1, -1)
		var ms_v := Vector2i(int(ms_arr[0]), int(ms_arr[1])) if ms_arr.size() >= 2 else Vector2i(-1, -1)
		sim.world_gen.restore_from_save(saved_seed, wg_d.get("generated_chunks", []), sp_v, ms_v)
	else:
		sim.world_gen = null
		sim.world_seed = int(data.get("world_seed", 0))

	new_grid.sector_manager = new_sm
	sim.sector_manager = new_sm
	sim.grid = new_grid
	sim.road_network.bind_grid(new_grid)
	sim.buildings.clear()
	sim.workers.clear()
	sim.unlocked_techs.clear()
	sim.tech_progress.clear()
	sim.global_stock.clear()
	sim.shared_warehouse_pool.clear()
	sim.west_warehouse_pool.clear()
	sim.shared_warehouse_capacity = 100
	sim.lifetime_produced.clear()

	sim.sim_time = float(data.get("sim_time", 0.0))
	sim.kingdom_focus.from_dict(data.get("kingdom_focus", {}))
	var cursor: Array = data.get("sender_cursor", [])
	for i in range(sim._sender_cursor.size()):
		sim._sender_cursor[i] = maxi(0, int(cursor[i])) if i < cursor.size() else 0
	sim.tick_count = int(data.get("tick_count", 0))
	sim._next_building_id = int(data.get("next_building_id", 1))
	sim._next_worker_id = int(data.get("next_worker_id", 1))
	sim.ration_buff_timer = float(data.get("ration_buff_timer", 0.0))
	sim.active_monument_id = StringName(str(data.get("active_monument_id", "mastaba")))
	var raw_active_research := StringName(str(data.get("active_research_id", "")))
	sim.active_research_id = _migrate_tech_id(raw_active_research) if raw_active_research != &"" else &""
	sim.research_queue.clear()
	for q_str in data.get("research_queue", []):
		var mq := _migrate_tech_id(StringName(str(q_str)))
		if mq != &"" and sim.registry.get_tech(mq) != null:
			sim.research_queue.append(mq)
	sim.research_paused = bool(data.get("research_paused", false))
	sim.victory_achieved_flag = bool(data.get("victory_achieved_flag", false))
	sim.persisted_monument_tier = int(data.get("persisted_monument_tier", 0))
	sim.persisted_monument_delivered = _dict_str_to_sn(data.get("persisted_monument_delivered", {}))
	sim.global_stock = _dict_str_to_sn(data.get("global_stock", {}))
	sim.shared_warehouse_pool = _dict_str_to_sn(data.get("shared_warehouse_pool", {}))
	sim.west_warehouse_pool = _dict_str_to_sn(data.get("west_warehouse_pool", {}))
	sim.lifetime_produced = _dict_str_to_sn(data.get("lifetime_produced", {}))

	for tid_str in data.get("unlocked_techs", []):
		var migrated := _migrate_tech_id(StringName(str(tid_str)))
		if sim.registry.get_tech(migrated) != null:
			sim.unlocked_techs[migrated] = true

	# Keep earned regional projects without granting their new technologies for free.
	sim.legacy_monument_access.clear()
	var old_gates := {&"grand_obelisk": &"grand_monuments_1", &"solar_temple": &"imperial_admin"}
	var legacy := int(data.get("version", 0)) < 10
	for mid in old_gates:
		if (legacy and sim.is_tech_unlocked(old_gates[mid])) or String(mid) in data.get("legacy_monument_access", []):
			sim.legacy_monument_access.append(mid)
	if int(data.get("version", 0)) < 11:
		# Rebuild old queues in order. Progress is stored per project, including
		# a paused project whose newly required workshop must now come first.
		var chain: Array[StringName] = []
		var seen := {}
		var peaceful := bool(data.get("game_mode", {}).get("peaceful_mode", false)) or bool(data.get("prosperity", {}).get("peaceful_mode", false))
		var old_bronze_chain := peaceful and sim.research_queue.has(&"bronze_alloy")
		var active := sim.active_research_id
		if active != &"":
			sim._collect_prereqs_topo(active, chain, seen)
		for tid in sim.research_queue:
			if old_bronze_chain and tid == &"village_guard" and not data.get("tech_progress", {}).has("village_guard"):
				continue
			sim._collect_prereqs_topo(tid, chain, seen)
		sim.research_queue.assign(chain)
		if active != &"":
			sim.active_research_id = &""
			sim._advance_research_queue()
	var saved_prog: Dictionary = data.get("tech_progress", {})
	for tid_str in saved_prog:
		var migrated := _migrate_tech_id(StringName(str(tid_str)))
		if sim.registry.get_tech(migrated) != null and not sim.is_tech_unlocked(migrated):
			sim.tech_progress[migrated] = _dict_str_to_sn(saved_prog[tid_str])

	if sim.active_research_id != &"" and (sim.registry.get_tech(sim.active_research_id) == null or sim.is_tech_unlocked(sim.active_research_id)):
		sim.active_research_id = &""

	var max_b_id := 0
	for entry in data.get("buildings", []):
		var bd: Dictionary = entry
		var b_data := sim.registry.get_building(StringName(str(bd["data_id"])))
		if b_data == null:
			continue
		var b_id := int(bd["id"])
		max_b_id = maxi(max_b_id, b_id)
		var origin := Vector2i(int(bd["ox"]), int(bd["oy"]))
		var b := BuildingInstance.new(b_id, b_data, origin, float(bd.get("created_at_time", 0.0)))
		b.pop_anim_timer = 0.0
		b.input_storage = _dict_str_to_sn(bd.get("input_storage", {}))
		b.output_storage = _dict_str_to_sn(bd.get("output_storage", {}))
		b.incoming_reserved = _dict_str_to_sn(bd.get("incoming_reserved", {}))
		b.is_working = bool(bd.get("is_working", false))
		b.work_timer = float(bd.get("work_timer", 0.0))
		b.work_progress = float(bd.get("work_progress", 0.0))
		b.use_carts = bool(bd.get("use_carts", false))
		b.is_paused = bool(bd.get("is_paused", false))
		b.priority = clampi(int(bd.get("priority", BuildingInstance.Priority.NORMAL)), BuildingInstance.Priority.LOW, BuildingInstance.Priority.HIGH)
		if bd.has("logistics") and typeof(bd["logistics"]) == TYPE_DICTIONARY:
			b.logistics.from_dict(bd["logistics"])
		var rec_id := StringName(str(bd.get("active_recipe_id", "")))
		if rec_id != &"":
			b.active_recipe = sim.registry.get_recipe(rec_id)
		b.is_under_construction = bool(bd.get("is_under_construction", false))
		b.construction_progress = float(bd.get("construction_progress", 1.0 if not b.is_under_construction else 0.0))
		b.construction_time = maxf(1.0, float(bd.get("construction_time", b_data.build_time)))
		if bd.has("construction_cost"):
			b.construction_cost = _dict_str_to_sn(bd["construction_cost"])
		else:
			b.construction_cost = b_data.build_cost.duplicate()
		if bd.has("construction_paid"):
			b.construction_paid = _dict_str_to_sn(bd["construction_paid"])
		else:
			b.construction_paid = b.construction_cost.duplicate()
		b.is_upgrading = bool(bd.get("is_upgrading", false))
		b.upgrade_target_id = StringName(str(bd.get("upgrade_target_id", "")))
		b.upgrade_cost = _dict_str_to_sn(bd.get("upgrade_cost", {}))
		b.upgrade_paid = _dict_str_to_sn(bd.get("upgrade_paid", {}))
		b.upgrade_progress = float(bd.get("upgrade_progress", 0.0))
		b.upgrade_started_at = float(bd.get("upgrade_started_at", b.created_at_time))
		b.upgrade_time = maxf(1.0, float(bd.get("upgrade_time", 4.0)))
		b.delivered_items = _dict_str_to_sn(bd.get("delivered_items", {}))
		b.tier = int(bd.get("tier", 0))
		b.dispatch_cursor = int(bd.get("dispatch_cursor", 0))
		var st_arr: Array = bd.get("survey_target_sector", [-1, -1])
		b.survey_target_sector = Vector2i(int(st_arr[0]), int(st_arr[1]))
		b.survey_target_sectors.clear()
		if bd.has("survey_target_sectors") and typeof(bd["survey_target_sectors"]) == TYPE_ARRAY:
			for s_entry in bd["survey_target_sectors"]:
				b.survey_target_sectors.append(Vector2i(int(s_entry[0]), int(s_entry[1])))
		elif b.survey_target_sector != Vector2i(-1, -1):
			b.survey_target_sectors.append(b.survey_target_sector)
		b.survey_requirements = _dict_str_to_sn(bd.get("survey_requirements", {}))
		b.survey_completed = bool(bd.get("survey_completed", false))
		sim.buildings[b.id] = b
		new_grid.occupy_building(b.id, b.occupied_cells)

	sim._next_building_id = maxi(sim._next_building_id, max_b_id + 1)

	var max_w_id := 0
	for entry in data.get("workers", []):
		var wd: Dictionary = entry
		var w_id := int(wd["id"])
		max_w_id = maxi(max_w_id, w_id)
		var t_type := int(wd.get("transport_type", 0)) as WorkerAgent.TransportType
		var carry_cap := maxi(1, int(wd.get("carry_capacity", 1)))
		var w_state := int(wd.get("state", 0)) as WorkerAgent.State
		var default_amt := 1 if (w_state == WorkerAgent.State.LOADING or w_state == WorkerAgent.State.TO_TARGET or w_state == WorkerAgent.State.UNLOADING) else 0
		var carried_amt := int(wd.get("carried_amount", default_amt))
		var w := WorkerAgent.new(
			w_id,
			int(wd["home_id"]),
			int(wd["target_id"]),
			StringName(str(wd.get("item_id", ""))),
			float(wd.get("speed", sim.balance.worker_base_speed)),
			t_type,
			carry_cap,
			carried_amt
		)
		w.state = w_state
		w.action_timer = float(wd.get("action_timer", 0.0))
		w.action_duration = maxf(float(wd.get("action_duration", 0.75)), 0.01)
		var rcs: Array[Vector2i] = []
		for rc in wd.get("road_cells", []):
			rcs.append(Vector2i(int(rc[0]), int(rc[1])))
		var wps: Array[Vector2] = []
		for wp in wd.get("waypoints", []):
			wps.append(Vector2(float(wp[0]), float(wp[1])))
		w.road_cells = rcs
		w.waypoints = wps
		w.waypoint_index = int(wd.get("waypoint_index", 0))
		w.world_pos = Vector2(float(wd.get("px", 0.0)), float(wd.get("py", 0.0)))
		w.facing = Vector2(float(wd.get("fx", 1.0)), float(wd.get("fy", 0.0)))
		w.walk_phase = float(wd.get("walk_phase", 0.0))
		w.skin_variant = int(wd.get("skin_variant", 0))
		sim.workers[w.id] = w

	sim._next_worker_id = maxi(sim._next_worker_id, max_w_id + 1)

	sim.logistics_routes.clear()
	sim._routes_by_origin.clear()
	var max_r_id := 0
	for r_entry in data.get("logistics_routes", []):
		if typeof(r_entry) != TYPE_DICTIONARY:
			continue
		var r := LogisticsRouteScript.from_dict(r_entry)
		if r.id > 0 and sim.buildings.has(r.origin_id) and sim.buildings.has(r.destination_id):
			sim.logistics_routes[r.id] = r
			sim._index_route(r)
			max_r_id = maxi(max_r_id, r.id)
	sim._next_route_id = maxi(int(data.get("next_route_id", 1)), max_r_id + 1)

	sim.salvage_piles.clear()
	var max_s_id := 0
	for s_entry in data.get("salvage_piles", []):
		if typeof(s_entry) != TYPE_DICTIONARY:
			continue
		var sd: Dictionary = s_entry
		var sid := int(sd.get("id", 0))
		var sc := Vector2i(int(sd.get("x", 0)), int(sd.get("y", 0)))
		var sitems := _dict_str_to_sn(sd.get("items", {}))
		if sid > 0 and not sitems.is_empty():
			sim.salvage_piles[sid] = {
				"id": sid,
				"cell": sc,
				"world_pos": new_grid.cell_to_world_center(sc),
				"items": sitems,
			}
			max_s_id = maxi(max_s_id, sid)
	sim._next_salvage_id = maxi(int(data.get("next_salvage_id", 1)), max_s_id + 1)

	if sim.world_gen != null and not data.get("world_gen", {}).get("wood_groves", false):
		var reserved := {}
		for pile in sim.salvage_piles.values():
			reserved[pile["cell"]] = true
		sim.world_gen.restore_legacy_groves(new_grid, reserved)
		if not data.get("world_gen", {}).get("wild_resources", false):
			for chunk in sim.world_gen.generated_chunks:
				sim.world_gen.add_wild_resources(new_grid, chunk, reserved)

	# Bind all operational Warehouses to the Anno 1800 unified kingdom pool
	# (also automatically merges individual warehouse stocks from legacy saves!).
	sim._sync_shared_warehouses()

	# Migrate any legacy abstract global_stock (from pre-v7 saves) into physical warehouses or salvage piles!
	if not sim.global_stock.is_empty():
		var legacy_leftover: Dictionary = {}
		for key in sim.global_stock.keys().duplicate():
			var iid := StringName(key)
			var rem_qty := int(sim.global_stock[key])
			if rem_qty <= 0:
				continue
			for b_id in sim.buildings:
				var wh: BuildingInstance = sim.buildings[b_id]
				if wh.data.category == BuildingData.Category.STORAGE and not wh.is_under_construction:
					var free_cap := maxi(0, wh.get_effective_storage_capacity() - wh.get_input_count(iid))
					var put := mini(rem_qty, free_cap)
					if put > 0:
						wh.add_input(iid, put)
						rem_qty -= put
						if rem_qty <= 0:
							break
			if rem_qty > 0:
				legacy_leftover[iid] = rem_qty
		sim.global_stock.clear()
		if not legacy_leftover.is_empty():
			var mon := sim.get_monument_building()
			var drop_c := mon.origin if mon != null else (sim.world_gen.spawn_cell if sim.world_gen != null else Vector2i.ZERO)
			sim.spawn_salvage_pile(drop_c, legacy_leftover)

	if data.has("prosperity") and typeof(data["prosperity"]) == TYPE_DICTIONARY:
		sim.prosperity.from_dict(data["prosperity"] as Dictionary)
	else:
		sim.prosperity.reset()

	if data.has("threats") and typeof(data["threats"]) == TYPE_DICTIONARY:
		sim.threats.from_dict(data["threats"] as Dictionary, new_grid)
	else:
		sim.threats.generate_procedural_camps(sim)

	if data.has("exploration_pois") and typeof(data["exploration_pois"]) == TYPE_DICTIONARY:
		sim.exploration_pois.from_dict(data["exploration_pois"] as Dictionary, new_grid)
	else:
		sim.exploration_pois.generate_procedural_pois(sim)
	if data.has("citizen_needs") and typeof(data["citizen_needs"]) == TYPE_DICTIONARY:
		sim.citizen_needs.from_dict(data["citizen_needs"] as Dictionary)
	else:
		sim.citizen_needs.reset()
	if data.has("edicts") and typeof(data["edicts"]) == TYPE_DICTIONARY:
		sim.edicts.from_dict(data["edicts"] as Dictionary)
	else:
		sim.edicts.reset()
	if data.has("achievements") and typeof(data["achievements"]) == TYPE_DICTIONARY:
		sim.achievements.from_dict(data["achievements"] as Dictionary)
	else:
		sim.achievements.reset(true)
	if data.has("tutorial") and typeof(data["tutorial"]) == TYPE_DICTIONARY:
		sim.tutorial.from_dict(data["tutorial"] as Dictionary)
	else:
		sim.tutorial.reset(false)

	if data.has("royal_commissions") and typeof(data["royal_commissions"]) == TYPE_DICTIONARY:
		sim.commissions.from_dict(data["royal_commissions"] as Dictionary)
	else:
		sim.commissions.reset()
		sim.commissions.ensure_available_offers(sim)

	if data.has("environment") and typeof(data["environment"]) == TYPE_DICTIONARY:
		sim.environment.from_dict(data["environment"] as Dictionary)
	else:
		sim.environment.reset()

	if data.has("river_logistics") and typeof(data["river_logistics"]) == TYPE_DICTIONARY:
		sim.river_logistics.from_dict(data["river_logistics"] as Dictionary)
	else:
		sim.river_logistics.reset()

	if data.has("external_trade") and typeof(data["external_trade"]) == TYPE_DICTIONARY:
		sim.trade.from_dict(data["external_trade"] as Dictionary)
	else:
		sim.trade.reset()

	if data.has("regional_districts") and typeof(data["regional_districts"]) == TYPE_DICTIONARY:
		sim.regions.from_dict(data["regional_districts"] as Dictionary)
	else:
		sim.regions.reset()

	if data.has("game_mode") and typeof(data["game_mode"]) == TYPE_DICTIONARY:
		var saved_peaceful := sim.prosperity.peaceful_mode
		sim.game_mode.from_dict(data["game_mode"] as Dictionary)
		if saved_peaceful:
			sim.game_mode.peaceful_mode = true
		sim.game_mode.apply_to_simulation(sim)
	else:
		sim.game_mode.apply_preset(&"standard")

	if data.has("milestones") and typeof(data["milestones"]) == TYPE_DICTIONARY:
		sim.milestones.from_dict(data["milestones"] as Dictionary)
	else:
		sim.milestones.reset()

	if int(data.get("version", 0)) < 12:
		sim.commissions.migrate_offers(sim)
		var foundation_cost := int(sim.registry.get_building(&"mastaba").tier_requirements[0][&"brick"])
		if sim.active_monument_id == &"mastaba" and int(sim.persisted_monument_delivered.get(&"brick", 0)) >= foundation_cost:
			sim.persisted_monument_tier = maxi(sim.persisted_monument_tier, 1)
		for site: BuildingInstance in sim.buildings.values():
			if site.data.id == &"mastaba" and site.tier == 0 and site.is_current_tier_satisfied():
				site.tier = 1
				if sim.active_monument_id == &"mastaba":
					sim.persisted_monument_tier = 1
					sim.persisted_monument_delivered = site.delivered_items.duplicate()

	# Sync physical research building demands with active_research_id
	sim._sync_research_buildings()

	# Sanitize any loaded monument that was already completed in an older save (clamp excess & recall in-transit).
	for b_id in sim.buildings:
		var b_inst: BuildingInstance = sim.buildings[b_id]
		if b_inst.data.category == BuildingData.Category.MONUMENT and b_inst.is_monument_complete():
			b_inst.clamp_delivered_to_requirements()
			b_inst.throughput_events.clear()
			if b_inst.data.id == sim.active_monument_id:
				sim.persisted_monument_delivered = b_inst.delivered_items.duplicate()
			sim._cancel_in_transit_deliveries_to(b_inst)
	sim.notify_state_reloaded()
	sim.citizen_needs.evaluate(sim, 0.0)
	return true


static func _serialize_game_mode(sim: SimulationEngine) -> Dictionary:
	var d := sim.game_mode.to_dict()
	if sim.prosperity != null and sim.prosperity.peaceful_mode:
		d["peaceful_mode"] = true
	return d


static func _migrate_tech_id(tid: StringName) -> StringName:
	if tid == DataRegistry.LEGACY_TECH_GRAND_MONUMENTS:
		return DataRegistry.TECH_GRAND_MONUMENTS_1
	return tid


static func _dict_sn_to_str(d: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k in d:
		out[String(k)] = int(d[k])
	return out


static func _dict_str_to_sn(d: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k in d:
		out[StringName(str(k))] = int(d[k])
	return out


static func _vec2i_array_to_json(arr: Array[Vector2i]) -> Array:
	var out: Array = []
	for v in arr:
		out.append([v.x, v.y])
	return out

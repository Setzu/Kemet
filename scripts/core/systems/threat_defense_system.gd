class_name ThreatDefenseSystem
extends RefCounted

## Phase 3 — Procedural Bandit Camps, Automated Guard Interception & Security Expeditions.
## Keeps Kemet an industrial automation game (not a military RTS):
## - Peaceful below Prosperity 100 or when peaceful_mode is enabled.
## - Equipment is NEVER consumed while guards are idle; wear occurs ONLY on real skirmishes.
## - Properly defended routes operate sustainably without manual intervention.

const TerrainPathfinderScript := preload("res://scripts/core/systems/terrain_pathfinder.gd")
const UNIT_RADIUS: float = 10.0
const BUILDING_COLLISION_INSET: float = 13.0
const MONUMENT_COLLISION_INSET: float = 13.0
const WALL_COLLISION_INSET: float = 0.0
const CORNER_SLIDE_MAX_PX: float = 22.0

const EQUIP_WEIGHTS: Dictionary = {
	&"bronze_weapon": 1.6,
	&"copper_weapon": 1.2,
	&"bow_arrows": 1.1,
	&"wood_shield": 0.9,
	&"ration": 0.5,
}

var bandit_camps: Dictionary = {} # int id -> Dictionary
var bandit_raiders: Dictionary = {} # int id -> Dictionary
var expeditions: Dictionary = {} # int id -> Dictionary
var total_raids_repelled: int = 0
var total_goods_stolen: int = 0
var total_camps_neutralized: int = 0
var first_raid_grace_duration: float = 300.0
var first_raid_warned: bool = false
var first_raid_grace_remaining: float = 0.0

var _next_camp_id: int = 1
var _next_raider_id: int = 1
var _next_exp_id: int = 1
var _eval_accum: float = 0.0
var _pending_alerts: Array[Dictionary] = []


func reset() -> void:
	bandit_camps.clear()
	bandit_raiders.clear()
	expeditions.clear()
	total_raids_repelled = 0
	total_goods_stolen = 0
	total_camps_neutralized = 0
	first_raid_warned = false
	first_raid_grace_remaining = 0.0
	_next_camp_id = 1
	_next_raider_id = 1
	_next_exp_id = 1
	_eval_accum = 0.0
	_pending_alerts.clear()


func pop_alerts() -> Array[Dictionary]:
	if _pending_alerts.is_empty():
		return [] as Array[Dictionary]
	var out := _pending_alerts.duplicate()
	_pending_alerts.clear()
	return out


const CAMP_FOOTPRINT := Vector2i(2, 2)
const CAMP_CLEARANCE: int = 2


static func get_camp_world_center(grid: WorldGrid, origin_cell: Vector2i) -> Vector2:
	if grid == null:
		return Vector2.ZERO
	return grid.cell_to_world_origin(origin_cell) + Vector2(CAMP_FOOTPRINT) * (float(WorldGrid.TILE_SIZE) * 0.5)


func generate_procedural_camps(sim: SimulationEngine) -> void:
	bandit_camps.clear()
	_next_camp_id = 1
	if sim == null or sim.grid == null or sim.world_gen == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(sim.world_seed) ^ 0x5A3C19
	var spawn := sim.world_gen.spawn_cell
	var bounds := sim.grid.playable_bounds
	var target_count := maxi(2, sim.balance.bandit_camp_count)
	var min_dist := maxf(24.0, sim.balance.bandit_min_distance_from_spawn)
	var attempts := 0

	while bandit_camps.size() < target_count and attempts < 1400:
		attempts += 1
		var cx := rng.randi_range(bounds.position.x + 8, bounds.end.x - 10)
		var cy := rng.randi_range(bounds.position.y + 8, bounds.end.y - 10)
		var c := Vector2i(cx, cy)
		var dist := Vector2(c - spawn).length()
		if dist < min_dist or dist > min_dist * 3.2:
			continue
		var pad_ok := true
		for dy in range(-CAMP_CLEARANCE, CAMP_FOOTPRINT.y + CAMP_CLEARANCE):
			for dx in range(-CAMP_CLEARANCE, CAMP_FOOTPRINT.x + CAMP_CLEARANCE):
				var cc := c + Vector2i(dx, dy)
				if not sim.grid.is_in_bounds(cc):
					pad_ok = false
					break
				var is_core := dx >= 0 and dx < CAMP_FOOTPRINT.x and dy >= 0 and dy < CAMP_FOOTPRINT.y
				if sim.grid.is_water(cc) or sim.grid.is_rock(cc) or sim.grid.has_building(cc) or sim.grid.get_deposit(cc) != &"" or sim.grid.is_blocking_decor(cc):
					pad_ok = false
					break
				if is_core and sim.grid.is_dune(cc):
					pad_ok = false
					break
			if not pad_ok:
				break
		if not pad_ok:
			continue
		# Keep camps spaced apart
		var too_close := false
		for cid in bandit_camps:
			var other_c: Vector2i = bandit_camps[cid]["cell"]
			if Vector2(c - other_c).length() < 18.0:
				too_close = true
				break
		if too_close:
			continue
		for dy in range(CAMP_FOOTPRINT.y):
			for dx in range(CAMP_FOOTPRINT.x):
				sim.grid.remove_decor(c + Vector2i(dx, dy))
		var strength := clampf(1.0 + (dist - min_dist) * 0.025, 1.0, 3.5)
		var camp_id := _next_camp_id
		_next_camp_id += 1
		bandit_camps[camp_id] = {
			"id": camp_id,
			"cell": c,
			"world_pos": get_camp_world_center(sim.grid, c),
			"strength": strength,
			"max_strength": strength,
			"discovered": sim.sector_manager.is_cell_discovered(c) if sim.sector_manager != null else false,
			"neutralized": false,
			"raid_cooldown": sim.balance.bandit_raid_base_interval_sec * rng.randf_range(0.7, 1.3),
			"stolen_goods": {},
		}


func sync_camp_discovery(sim: SimulationEngine) -> void:
	if sim == null or sim.sector_manager == null:
		return
	for cid in bandit_camps:
		var camp: Dictionary = bandit_camps[cid]
		if bool(camp["discovered"]) or bool(camp["neutralized"]):
			continue
		var c: Vector2i = camp["cell"]
		if sim.sector_manager.is_cell_discovered(c):
			camp["discovered"] = true
			_pending_alerts.append({
				"title_fr": "Camp de bandits repéré !",
				"world_pos": camp["world_pos"],
			})
			continue
		# Watchtowers also reveal camps within their surveillance_radius!
		var c_pos: Vector2 = camp["world_pos"]
		for b_id in sim.buildings:
			var b: BuildingInstance = sim.buildings[b_id]
			if b.is_under_construction or b.is_paused or b.data.surveillance_radius <= 0.0:
				continue
			var surv_px := b.data.surveillance_radius * float(WorldGrid.TILE_SIZE)
			if b.get_world_center().distance_to(c_pos) <= surv_px:
				camp["discovered"] = true
				_pending_alerts.append({
					"title_fr": "Tour de surveillance : camp de bandits repéré !",
					"world_pos": c_pos,
				})
				break


func tick(step_dt: float, sim: SimulationEngine) -> void:
	if sim == null:
		return

	# Always advance active player security expeditions even in peaceful mode
	_tick_expeditions(step_dt, sim)

	if sim.prosperity != null and sim.prosperity.peaceful_mode:
		if not bandit_raiders.is_empty():
			bandit_raiders.clear()
		return

	_tick_raiders(step_dt, sim)

	_eval_accum += step_dt
	if _eval_accum < 1.0:
		return
	var dt_eval := _eval_accum
	_eval_accum = 0.0
	sync_camp_discovery(sim)

	var threat := sim.prosperity.threat_level if sim.prosperity != null else 0.0
	if threat <= 0.0:
		return

	# Fair Anno-style warning grace window before the very first raid:
	# Gives an attentive player 2-3 minutes to research & build Guard Posts once prosperity attracts bandits!
	if not first_raid_warned:
		first_raid_warned = true
		first_raid_grace_remaining = maxf(30.0, first_raid_grace_duration)
		var mins := int(round(first_raid_grace_remaining / 60.0))
		var warn_msg := "Éclaireurs bandits repérés ! Préparez vos Postes de garde (~%d min avant les premiers raids)." % maxi(1, mins)
		_pending_alerts.append({
			"title_fr": warn_msg,
			"world_pos": sim.get_starting_spawn_world_pos(),
		})
		if sim.notifications != null:
			sim.notifications.push(&"bandit_first_warning", warn_msg, NotificationManager.Severity.WARNING, sim.get_starting_spawn_world_pos(), sim.sim_time)
		return

	if first_raid_grace_remaining > 0.0:
		first_raid_grace_remaining = maxf(0.0, first_raid_grace_remaining - dt_eval)
		return

	# Tick camp cooldowns scaled smoothly by threat level (never overwhelms small colonies!)
	var rate_mult := clampf(threat / 45.0, 0.25, 2.0)
	var max_active_raiders := 2 if threat < 35.0 else (3 if threat < 70.0 else 4)
	for cid in bandit_camps:
		var camp: Dictionary = bandit_camps[cid]
		if bool(camp["neutralized"]):
			continue
		camp["raid_cooldown"] = float(camp["raid_cooldown"]) - dt_eval * rate_mult
		if float(camp["raid_cooldown"]) <= 0.0 and bandit_raiders.size() < max_active_raiders:
			var spawned := _try_spawn_raid_from_camp(camp, sim, threat)
			camp["raid_cooldown"] = sim.balance.bandit_raid_base_interval_sec * (1.25 if spawned else 0.45)


func _try_spawn_raid_from_camp(camp: Dictionary, sim: SimulationEngine, threat: float) -> bool:
	var camp_pos: Vector2 = camp["world_pos"]
	# Prefer unprotected haulers carrying goods, or isolated outer warehouses/workshops
	var best_target_pos := Vector2.ZERO
	var best_target_id := -1
	var best_is_worker := false
	var best_score := -INF

	for w_id in sim.workers:
		var w: WorkerAgent = sim.workers[w_id]
		if w.is_builder() or not w.is_carrying_to_target():
			continue
		var dist := camp_pos.distance_to(w.world_pos)
		if dist > 48.0 * float(WorldGrid.TILE_SIZE):
			continue
		var def_cov := get_defense_power_at(sim, w.world_pos)
		var score := 120.0 - dist * 0.06 - def_cov * 35.0
		if score > best_score:
			best_score = score
			best_target_pos = w.world_pos
			best_target_id = w.id
			best_is_worker = true

	if best_target_id == -1:
		for b_id in sim.buildings:
			var b: BuildingInstance = sim.buildings[b_id]
			if b.is_under_construction or b.data.category == BuildingData.Category.MONUMENT or b.data.category == BuildingData.Category.DEFENSE:
				continue
			var b_pos := b.get_world_center()
			var dist := camp_pos.distance_to(b_pos)
			if dist > 56.0 * float(WorldGrid.TILE_SIZE):
				continue
			var def_cov := get_defense_power_at(sim, b_pos)
			var score := 80.0 - dist * 0.04 - def_cov * 45.0
			if score > best_score:
				best_score = score
				best_target_pos = b_pos
				best_target_id = b.id
				best_is_worker = false

	if best_target_id == -1:
		return false

	var rid := _next_raider_id
	_next_raider_id += 1
	var r_strength := clampf(0.8 + (threat / 100.0) * 1.4, 0.8, 2.4)
	bandit_raiders[rid] = {
		"id": rid,
		"camp_id": int(camp["id"]),
		"world_pos": camp_pos,
		"target_pos": best_target_pos,
		"target_id": best_target_id,
		"target_is_worker": best_is_worker,
		"strength": r_strength,
		"state": "advancing", # advancing | retreating
		"loot": {},
	}
	camp["discovered"] = true
	_pending_alerts.append({
		"title_fr": "Alerte : pillards en approche d'une route !",
		"world_pos": camp_pos,
	})
	return true


func spawn_test_raid(camp_id: int, target_world_pos: Vector2, target_building_id: int, strength: float = 1.0) -> int:
	if not bandit_camps.has(camp_id):
		return -1
	var camp: Dictionary = bandit_camps[camp_id]
	var rid := _next_raider_id
	_next_raider_id += 1
	bandit_raiders[rid] = {
		"id": rid,
		"camp_id": camp_id,
		"world_pos": camp["world_pos"],
		"target_pos": target_world_pos,
		"target_id": target_building_id,
		"target_is_worker": false,
		"strength": strength,
		"state": "advancing",
		"loot": {},
	}
	return rid


func _tick_raiders(step_dt: float, sim: SimulationEngine) -> void:
	var to_remove: Array[int] = []
	var speed := maxf(20.0, sim.balance.bandit_raider_speed)

	for rid in bandit_raiders:
		var r: Dictionary = bandit_raiders[rid]
		var pos: Vector2 = r["world_pos"]
		var state: String = str(r["state"])

		# 1. Automated guard interception check (active whenever a raider enters a defended zone!)
		var defender := _find_intercepting_post(sim, pos)
		if defender != null:
			var post_power := get_post_effective_power(defender)
			# Real activity wear: consume 1 equipment unit ONLY during an actual skirmish!
			_consume_post_skirmish_wear(defender, sim.balance.defense_wear_per_skirmish)
			if post_power >= float(r["strength"]):
				# Raider repelled cleanly! Drop any loot as physical salvage!
				var loot: Dictionary = r.get("loot", {})
				if not loot.is_empty():
					sim.spawn_salvage_pile(sim.grid.world_to_cell(pos), loot)
				total_raids_repelled += 1
				_pending_alerts.append({
					"title_fr": "%s a repoussé des pillards !" % defender.data.display_name,
					"world_pos": defender.get_world_center(),
				})
				to_remove.append(int(rid))
				continue
			else:
				# Weakened raider retreats immediately
				r["strength"] = maxf(0.1, float(r["strength"]) - post_power * 0.7)
				r["state"] = "retreating"
				state = "retreating"

		var dest: Vector2 = r["target_pos"]
		if state == "retreating":
			var camp: Dictionary = bandit_camps.get(int(r["camp_id"]), {})
			dest = camp.get("world_pos", pos)
		elif bool(r["target_is_worker"]):
			var w: WorkerAgent = sim.workers.get(int(r["target_id"]), null)
			if w != null:
				dest = w.world_pos
				r["target_pos"] = dest

		var step_dist := speed * step_dt
		var arrive_dist := 44.0 if (state == "advancing" and not bool(r["target_is_worker"])) else (step_dist + 8.0)
		if pos.distance_to(dest) <= arrive_dist:
			if state == "advancing":
				_execute_raid_theft(r, sim)
				r["state"] = "retreating"
				r["waypoints"] = []
				r["wp_idx"] = 0
			else:
				# Returned to camp -> store stolen goods inside camp (recoverable via expedition!)
				var camp: Dictionary = bandit_camps.get(int(r["camp_id"]), {})
				if not camp.is_empty():
					var camp_loot: Dictionary = camp["stolen_goods"]
					var r_loot: Dictionary = r["loot"]
					for k in r_loot:
						camp_loot[k] = int(camp_loot.get(k, 0)) + int(r_loot[k])
				to_remove.append(int(rid))
		else:
			var wps: Array = r.get("waypoints", [])
			var wp_idx: int = int(r.get("wp_idx", 0))
			if wps.is_empty() or wp_idx >= wps.size():
				var start_c := sim.grid.world_to_cell(pos)
				var goal_c := sim.grid.world_to_cell(dest)
				wps = TerrainPathfinderScript.find_cell_path(sim.grid, start_c, goal_c)
				r["waypoints"] = wps
				wp_idx = 0
				r["wp_idx"] = 0
			var move_target := dest
			if not wps.is_empty() and wp_idx < wps.size():
				move_target = wps[wp_idx] as Vector2
				if pos.distance_to(move_target) <= step_dist + 6.0:
					wp_idx += 1
					r["wp_idx"] = wp_idx
					if wp_idx < wps.size():
						move_target = wps[wp_idx] as Vector2
			var next_pos := _move_unit_with_collision(sim, pos, move_target, step_dist)
			if next_pos.distance_squared_to(pos) < 0.01 and wps.is_empty():
				# Completely cut off by water/obstacles -> retreat cleanly instead of crossing water!
				if state == "advancing":
					r["state"] = "retreating"
					r["waypoints"] = []
					r["wp_idx"] = 0
				else:
					to_remove.append(int(rid))
			else:
				r["world_pos"] = next_pos

	for rid in to_remove:
		bandit_raiders.erase(rid)


func _execute_raid_theft(r: Dictionary, sim: SimulationEngine) -> void:
	var max_steal := maxi(1, sim.balance.bandit_max_steal_qty)
	var stolen_any := false
	if bool(r["target_is_worker"]):
		var w: WorkerAgent = sim.workers.get(int(r["target_id"]), null)
		if w != null and w.is_carrying_to_target() and w.carried_amount > 0:
			var iid := w.carried_resource_id
			var take := mini(max_steal, w.carried_amount)
			var tb: BuildingInstance = sim.buildings.get(w.target_building_id, null)
			if tb != null:
				tb.release_reservation(iid, take)
			w.carried_amount -= take
			if w.carried_amount <= 0:
				w.carried_resource_id = &""
				w.state = WorkerAgent.State.RETURNING
			r["loot"][iid] = int(r["loot"].get(iid, 0)) + take
			total_goods_stolen += take
			stolen_any = true
	else:
		var b: BuildingInstance = sim.buildings.get(int(r["target_id"]), null)
		if b != null and not b.is_under_construction:
			var dict_src := b.input_storage if b.data.category == BuildingData.Category.STORAGE else b.output_storage
			for k in dict_src.keys().duplicate():
				var iid := StringName(k)
				var avail := int(dict_src.get(iid, 0))
				var take := mini(max_steal, avail)
				if take > 0:
					var ok := b.take_stored(iid, take) if b.data.category == BuildingData.Category.STORAGE else b.take_output(iid, take)
					if ok:
						r["loot"][iid] = int(r["loot"].get(iid, 0)) + take
						total_goods_stolen += take
						stolen_any = true
						break
	if stolen_any:
		sim.economy_changed.emit()
		_pending_alerts.append({
			"title_fr": "Des pillards ont dérobé des marchandises ! Sécurisez la zone avec un Poste de garde.",
			"world_pos": r["world_pos"],
		})


func get_post_effective_power(b: BuildingInstance) -> float:
	if b == null or b.is_under_construction or b.is_paused or b.data.category != BuildingData.Category.DEFENSE:
		return 0.0
	var base_p := b.data.defense_power
	var best_bonus := 0.0
	for k in b.input_storage:
		if int(b.input_storage[k]) > 0:
			best_bonus = maxf(best_bonus, float(EQUIP_WEIGHTS.get(StringName(k), 0.4)))
	return base_p + best_bonus


func get_defense_power_at(sim: SimulationEngine, world_pos: Vector2) -> float:
	var total := 0.0
	for b_id in sim.buildings:
		var b: BuildingInstance = sim.buildings[b_id]
		if b.is_under_construction or b.is_paused or b.data.category != BuildingData.Category.DEFENSE:
			continue
		var rad_px := b.data.defense_radius * float(WorldGrid.TILE_SIZE)
		if b.get_world_center().distance_to(world_pos) <= rad_px:
			total += get_post_effective_power(b)
	return total


func _find_intercepting_post(sim: SimulationEngine, world_pos: Vector2) -> BuildingInstance:
	var best: BuildingInstance = null
	var best_p := 0.0
	for b_id in sim.buildings:
		var b: BuildingInstance = sim.buildings[b_id]
		if b.is_under_construction or b.is_paused or b.data.category != BuildingData.Category.DEFENSE:
			continue
		if b.data.defense_radius <= 0.0 or b.data.defense_power <= 0.0:
			continue
		var rad_px := b.data.defense_radius * float(WorldGrid.TILE_SIZE)
		if b.get_world_center().distance_to(world_pos) <= rad_px:
			var p := get_post_effective_power(b)
			if p > best_p:
				best_p = p
				best = b
	return best


func _consume_post_skirmish_wear(b: BuildingInstance, wear_qty: int) -> void:
	if wear_qty <= 0 or b == null:
		return
	for iid: StringName in [&"bronze_weapon", &"copper_weapon", &"bow_arrows", &"wood_shield", &"ration"]:
		if b.get_input_count(iid) >= wear_qty:
			b.take_stored(iid, wear_qty)
			return


func can_launch_expedition(sim: SimulationEngine, barracks_id: int, camp_id: int) -> Dictionary:
	if not sim.buildings.has(barracks_id) or not bandit_camps.has(camp_id):
		return {"ok": false, "reason_fr": "Caserne ou camp introuvable"}
	var b: BuildingInstance = sim.buildings[barracks_id]
	var camp: Dictionary = bandit_camps[camp_id]
	if b.is_under_construction or b.is_paused or b.data.id != DataRegistry.BUILDING_BARRACKS:
		return {"ok": false, "reason_fr": "Caserne non opérationnelle"}
	if bool(camp["neutralized"]) or not bool(camp["discovered"]):
		return {"ok": false, "reason_fr": "Camp non découvert ou déjà neutralisé"}
	var req := maxi(1, sim.balance.expedition_equipment_cost)
	var avail := 0
	for iid: StringName in [&"bronze_weapon", &"copper_weapon", &"bow_arrows", &"wood_shield"]:
		avail += b.get_input_count(iid)
	if avail < req:
		return {"ok": false, "reason_fr": "Équipement insuffisant (%d / %d armes ou boucliers)" % [avail, req]}
	return {"ok": true, "reason_fr": ""}


func launch_expedition_against_camp(sim: SimulationEngine, barracks_id: int, camp_id: int) -> bool:
	var check := can_launch_expedition(sim, barracks_id, camp_id)
	if not bool(check["ok"]):
		return false
	var b: BuildingInstance = sim.buildings[barracks_id]
	var camp: Dictionary = bandit_camps[camp_id]
	var rem := maxi(1, sim.balance.expedition_equipment_cost)
	for iid: StringName in [&"bronze_weapon", &"copper_weapon", &"bow_arrows", &"wood_shield"]:
		if rem <= 0:
			break
		var take := mini(rem, b.get_input_count(iid))
		if take > 0 and b.take_stored(iid, take):
			rem -= take
	var eid := _next_exp_id
	_next_exp_id += 1
	expeditions[eid] = {
		"id": eid,
		"barracks_id": barracks_id,
		"camp_id": camp_id,
		"world_pos": b.get_world_center(),
		"target_pos": camp["world_pos"],
	}
	sim.economy_changed.emit()
	_pending_alerts.append({
		"title_fr": "Expédition de sécurité envoyée contre le camp de bandits !",
		"world_pos": b.get_world_center(),
	})
	return true


func _tick_expeditions(step_dt: float, sim: SimulationEngine) -> void:
	var done: Array[int] = []
	var speed := maxf(30.0, sim.balance.worker_base_speed * 1.15)
	for eid in expeditions:
		var ex: Dictionary = expeditions[eid]
		var pos: Vector2 = ex["world_pos"]
		var dest: Vector2 = ex["target_pos"]
		var diff := dest - pos
		var step_d := speed * step_dt
		if diff.length() <= step_d + 16.0:
			var cid := int(ex["camp_id"])
			if bandit_camps.has(cid):
				var camp: Dictionary = bandit_camps[cid]
				if not bool(camp["neutralized"]):
					camp["neutralized"] = true
					total_camps_neutralized += 1
					var reward: Dictionary = (camp.get("stolen_goods", {}) as Dictionary).duplicate()
					reward[DataRegistry.ITEM_COPPER_INGOT] = int(reward.get(DataRegistry.ITEM_COPPER_INGOT, 0)) + 10
					camp["stolen_goods"] = {}
					sim.spawn_salvage_pile(camp["cell"] as Vector2i, reward)
					_pending_alerts.append({
						"title_fr": "Camp de bandits neutralisé ! Butin récupérable au sol (E).",
						"world_pos": camp["world_pos"],
					})
			done.append(int(eid))
		else:
			var ex_wps: Array = ex.get("waypoints", [])
			var ex_idx: int = int(ex.get("wp_idx", 0))
			if ex_wps.is_empty() or ex_idx >= ex_wps.size():
				ex_wps = TerrainPathfinderScript.find_cell_path(sim.grid, sim.grid.world_to_cell(pos), sim.grid.world_to_cell(dest))
				ex["waypoints"] = ex_wps
				ex_idx = 0
				ex["wp_idx"] = 0
			var ex_target := dest
			if not ex_wps.is_empty() and ex_idx < ex_wps.size():
				ex_target = ex_wps[ex_idx] as Vector2
				if pos.distance_to(ex_target) <= step_d + 6.0:
					ex_idx += 1
					ex["wp_idx"] = ex_idx
					if ex_idx < ex_wps.size():
						ex_target = ex_wps[ex_idx] as Vector2
			ex["world_pos"] = _move_unit_with_collision(sim, pos, ex_target, step_d)
	for eid in done:
		expeditions.erase(eid)


func _is_unit_position_blocked(sim: SimulationEngine, world_position: Vector2) -> bool:
	if sim == null or sim.grid == null:
		return false
	var bounds := sim.grid.get_world_pixel_rect()
	if world_position.x - UNIT_RADIUS < bounds.position.x or world_position.x + UNIT_RADIUS > bounds.end.x:
		return true
	if world_position.y - UNIT_RADIUS < bounds.position.y or world_position.y + UNIT_RADIUS > bounds.end.y:
		return true
	var ts := float(WorldGrid.TILE_SIZE)
	var center_cell := sim.grid.world_to_cell(world_position)
	var checked_b: Dictionary = {}
	for y in range(center_cell.y - 1, center_cell.y + 2):
		for x in range(center_cell.x - 1, center_cell.x + 2):
			var c := Vector2i(x, y)
			if not sim.grid.is_in_bounds(c):
				continue
			if sim.grid.is_water(c):
				var wr := Rect2(sim.grid.cell_to_world_origin(c), Vector2.ONE * ts)
				if _circle_hits_rect(world_position, UNIT_RADIUS, wr):
					return true
				continue
			if sim.grid.has_building(c):
				var bid := sim.grid.get_building_id_at(c)
				if not checked_b.has(bid):
					checked_b[bid] = true
					var b: BuildingInstance = sim.buildings.get(bid, null)
					if b != null and not b.is_under_construction:
						var br := b.get_world_rect()
						var inset := BUILDING_COLLISION_INSET
						if b.data.id == DataRegistry.BUILDING_FORTIFIED_WALL or b.data.id == DataRegistry.BUILDING_FLOOD_DIKE:
							inset = WALL_COLLISION_INSET
						elif b.data.category == BuildingData.Category.MONUMENT:
							inset = MONUMENT_COLLISION_INSET
						var clamped := minf(inset, minf(br.size.x, br.size.y) * 0.35)
						if _circle_hits_rect(world_position, UNIT_RADIUS, br.grow(-clamped)):
							return true
				continue
			if sim.grid.get_deposit(c) != &"":
				var dep_r := Rect2(sim.grid.cell_to_world_origin(c), Vector2.ONE * ts).grow(-8.0)
				if _circle_hits_rect(world_position, UNIT_RADIUS, dep_r):
					return true
	if sim.exploration_pois != null:
		for pid in sim.exploration_pois.pois:
			var poi: Dictionary = sim.exploration_pois.pois[pid]
			var wp: Vector2 = poi["world_pos"]
			if absf(world_position.x - wp.x) > 50.0 or absf(world_position.y - wp.y) > 50.0:
				continue
			if _circle_hits_rect(world_position, UNIT_RADIUS, Rect2(wp - Vector2(36.0, 36.0), Vector2(72.0, 72.0))):
				return true
	return false


func _move_unit_with_collision(sim: SimulationEngine, pos: Vector2, target_pos: Vector2, step_dist: float) -> Vector2:
	var delta := target_pos - pos
	var dist := delta.length()
	if dist <= 0.001:
		return pos
	var motion := delta.normalized() * minf(step_dist, dist)
	var cur := pos
	cur = _move_unit_axis(sim, cur, Vector2(motion.x, 0.0))
	cur = _move_unit_axis(sim, cur, Vector2(0.0, motion.y))
	return cur


func _move_unit_axis(sim: SimulationEngine, pos: Vector2, axis_motion: Vector2) -> Vector2:
	if axis_motion.is_zero_approx():
		return pos
	var cur := pos
	var steps := maxi(1, int(ceil(axis_motion.length() / 4.0)))
	var step := axis_motion / float(steps)
	var perp := Vector2(0.0, 1.0) if absf(axis_motion.x) > 0.0 else Vector2(1.0, 0.0)
	for _i in range(steps):
		var cand := cur + step
		if not _is_unit_position_blocked(sim, cand):
			cur = cand
			continue
		var slide_dir := 0.0
		for probe in [6.0, 12.0, 18.0, CORNER_SLIDE_MAX_PX]:
			var pos_ok := not _is_unit_position_blocked(sim, cand + perp * float(probe))
			var neg_ok := not _is_unit_position_blocked(sim, cand - perp * float(probe))
			if pos_ok and not neg_ok:
				slide_dir = 1.0
				break
			if neg_ok and not pos_ok:
				slide_dir = -1.0
				break
		if slide_dir != 0.0:
			var sc := cur + perp * (slide_dir * step.length())
			if not _is_unit_position_blocked(sim, sc):
				cur = sc
				continue
		break
	return cur


func _circle_hits_rect(center: Vector2, radius: float, rect: Rect2) -> bool:
	var closest := Vector2(clampf(center.x, rect.position.x, rect.end.x), clampf(center.y, rect.position.y, rect.end.y))
	return closest.distance_squared_to(center) <= radius * radius


func get_active_discovered_camps() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for cid in bandit_camps:
		var c: Dictionary = bandit_camps[cid]
		if bool(c["discovered"]) and not bool(c["neutralized"]):
			out.append(c)
	return out


func to_dict() -> Dictionary:
	var camps_arr: Array = []
	for cid in bandit_camps:
		var c: Dictionary = bandit_camps[cid]
		var cell: Vector2i = c["cell"]
		var loot_s: Dictionary = {}
		for k in c["stolen_goods"]:
			loot_s[String(k)] = int(c["stolen_goods"][k])
		camps_arr.append({
			"id": int(c["id"]),
			"x": cell.x,
			"y": cell.y,
			"strength": float(c["strength"]),
			"max_strength": float(c["max_strength"]),
			"discovered": bool(c["discovered"]),
			"neutralized": bool(c["neutralized"]),
			"raid_cooldown": float(c["raid_cooldown"]),
			"stolen_goods": loot_s,
		})
	return {
		"camps": camps_arr,
		"total_raids_repelled": total_raids_repelled,
		"total_goods_stolen": total_goods_stolen,
		"total_camps_neutralized": total_camps_neutralized,
		"first_raid_warned": first_raid_warned,
		"first_raid_grace_remaining": snappedf(first_raid_grace_remaining, 0.1),
		"next_camp_id": _next_camp_id,
	}


func from_dict(d: Dictionary, grid: WorldGrid) -> void:
	reset()
	total_raids_repelled = int(d.get("total_raids_repelled", 0))
	total_goods_stolen = int(d.get("total_goods_stolen", 0))
	total_camps_neutralized = int(d.get("total_camps_neutralized", 0))
	first_raid_warned = bool(d.get("first_raid_warned", false))
	first_raid_grace_remaining = maxf(0.0, float(d.get("first_raid_grace_remaining", 0.0)))
	var max_id := 0
	for entry in d.get("camps", []):
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var cd: Dictionary = entry
		var cid := int(cd.get("id", 0))
		var cell := Vector2i(int(cd.get("x", 0)), int(cd.get("y", 0)))
		var loot: Dictionary = {}
		for k in cd.get("stolen_goods", {}):
			loot[StringName(str(k))] = int(cd["stolen_goods"][k])
		bandit_camps[cid] = {
			"id": cid,
			"cell": cell,
			"world_pos": get_camp_world_center(grid, cell),
			"strength": float(cd.get("strength", 1.0)),
			"max_strength": float(cd.get("max_strength", 1.0)),
			"discovered": bool(cd.get("discovered", false)),
			"neutralized": bool(cd.get("neutralized", false)),
			"raid_cooldown": float(cd.get("raid_cooldown", 60.0)),
			"stolen_goods": loot,
		}
		max_id = maxi(max_id, cid)
	_next_camp_id = maxi(int(d.get("next_camp_id", 1)), max_id + 1)

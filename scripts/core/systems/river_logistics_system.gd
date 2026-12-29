class_name RiverLogisticsSystem
extends RefCounted

## Phase 7 — Nile River Navigation & Multimodal Logistics.
## - High-capacity boats (Skiff 20, Cargo Boat 45, Barge 90) built from real industrial materials (planks, rope, sails, beams).
## - Configurable river routes between River Ports (origin -> destination, item filter, min_load_qty).
## - Influenced by Nile current and EnvironmentSystem winds/floods.
## - True multimodal chains: Mine -> Cart -> River Port -> Boat -> Capital Port -> Smelter.

enum BoatState {
	LOADING = 0,
	SAILING_TO_DEST = 1,
	UNLOADING = 2,
	SAILING_TO_ORIGIN = 3,
}

const BOAT_DEFS: Dictionary = {
	&"skiff": {
		"name_fr": "Barque de transport",
		"capacity": 24,
		"speed": 195.0,
		"load_time": 1.3,
		"cost": {&"planks": 10, &"rope": 4},
	},
	&"cargo_boat": {
		"name_fr": "Bateau de marchandises",
		"capacity": 55,
		"speed": 170.0,
		"load_time": 1.9,
		"cost": {&"planks": 20, &"rope": 8, &"sails": 4},
	},
	&"barge": {
		"name_fr": "Grande barge du Nil",
		"capacity": 110,
		"speed": 145.0,
		"load_time": 2.5,
		"cost": {&"beams": 16, &"planks": 24, &"rope": 12, &"sails": 8},
	},
}

const MARITIME_EXPEDITIONS: Dictionary = {
	&"byblos": {
		"name_fr": "Expédition vers Byblos",
		"duration_sec": 60.0,
		"cost": {&"cut_stone": 16},
		"rewards": {&"planks": 24, &"beams": 10},
		"prosperity": 15.0,
	},
	&"punt": {
		"name_fr": "Expédition vers Pount",
		"duration_sec": 75.0,
		"cost": {&"copper_tools": 10},
		"rewards": {&"tin_ore": 20, &"oil": 8},
		"prosperity": 25.0,
	},
	&"kush": {
		"name_fr": "Expédition vers Koush",
		"duration_sec": 90.0,
		"cost": {&"bronze_weapon": 10},
		"rewards": {&"gold_ore": 16, &"precious_goods": 6},
		"prosperity": 40.0,
	},
}

var routes: Dictionary = {} # int route_id -> Dictionary
var boats: Dictionary = {} # int boat_id -> Dictionary
var supply_ferries: Array[Dictionary] = [] # Automatic cross-Nile construction skiffs supplying new River Ports
var monument_barges: Array[Dictionary] = [] # High-capacity barges delivering bulk stone/gold to Monuments
var maritime_expeditions: Array[Dictionary] = [] # Foreign Nile expeditions (Byblos, Punt, Kush)
var total_cargo_shipped: int = 0
var total_expeditions_completed: int = 0

var _next_route_id: int = 1
var _next_boat_id: int = 1
var _ferry_scan_accum: float = 0.0


func reset() -> void:
	routes.clear()
	boats.clear()
	supply_ferries.clear()
	monument_barges.clear()
	maritime_expeditions.clear()
	total_cargo_shipped = 0
	total_expeditions_completed = 0
	_next_route_id = 1
	_next_boat_id = 1
	_ferry_scan_accum = 0.0


func create_route(sim: SimulationEngine, origin_port_id: int, dest_port_id: int, items: Array[StringName] = [], min_load_qty: int = 1) -> int:
	if sim == null or origin_port_id == dest_port_id:
		return -1
	var orig: BuildingInstance = sim.buildings.get(origin_port_id, null)
	var dst: BuildingInstance = sim.buildings.get(dest_port_id, null)
	if orig == null or dst == null:
		return -1
	if orig.data.id != DataRegistry.BUILDING_RIVER_PORT or dst.data.id != DataRegistry.BUILDING_RIVER_PORT:
		return -1
	var rid := _next_route_id
	_next_route_id += 1
	routes[rid] = {
		"id": rid,
		"origin_port_id": origin_port_id,
		"dest_port_id": dest_port_id,
		"items": items.duplicate(),
		"min_load_qty": maxi(1, min_load_qty),
		"paused": false,
	}
	sim.map_changed.emit()
	return rid


func remove_route(sim: SimulationEngine, route_id: int) -> void:
	if not routes.has(route_id):
		return
	routes.erase(route_id)
	var to_remove: Array[int] = []
	for bid in boats:
		var boat: Dictionary = boats[bid]
		if int(boat["route_id"]) == route_id:
			_salvage_boat_cargo(sim, boat)
			to_remove.append(int(bid))
	for bid in to_remove:
		boats.erase(bid)
	if sim != null:
		sim.map_changed.emit()


func on_building_removed(sim: SimulationEngine, building_id: int) -> void:
	var affected_routes: Array[int] = []
	for rid in routes:
		var r: Dictionary = routes[rid]
		if int(r["origin_port_id"]) == building_id or int(r["dest_port_id"]) == building_id:
			affected_routes.append(int(rid))
	for rid in affected_routes:
		remove_route(sim, rid)


func can_build_boat(sim: SimulationEngine, source_building_id: int, boat_kind: StringName, route_id: int) -> Dictionary:
	if sim == null or not BOAT_DEFS.has(boat_kind):
		return {"ok": false, "reason_fr": "Type de navire inconnu."}
	if not routes.has(route_id):
		return {"ok": false, "reason_fr": "Ligne fluviale introuvable."}
	var src: BuildingInstance = sim.buildings.get(source_building_id, null)
	if src == null or src.is_under_construction:
		return {"ok": false, "reason_fr": "Port ou chantier naval indisponible."}
	var cost: Dictionary = BOAT_DEFS[boat_kind]["cost"]
	for k in cost:
		var iid := StringName(k)
		var req := int(cost[k])
		if src.get_input_count(iid) < req:
			return {"ok": false, "reason_fr": "Matériaux manquants au port/chantier (%s)." % sim.format_cost_fr(cost)}
	return {"ok": true, "reason_fr": ""}


func build_boat(sim: SimulationEngine, source_building_id: int, boat_kind: StringName, route_id: int, free_for_test: bool = false) -> int:
	if sim == null or not BOAT_DEFS.has(boat_kind) or not routes.has(route_id):
		return -1
	if not free_for_test:
		var check := can_build_boat(sim, source_building_id, boat_kind, route_id)
		if not bool(check["ok"]):
			return -1
		var src: BuildingInstance = sim.buildings[source_building_id]
		var cost: Dictionary = BOAT_DEFS[boat_kind]["cost"]
		for k in cost:
			src.take_stored(StringName(k), int(cost[k]))

	var r: Dictionary = routes[route_id]
	var orig: BuildingInstance = sim.buildings.get(int(r["origin_port_id"]), null)
	if orig == null:
		return -1
	var def: Dictionary = BOAT_DEFS[boat_kind]
	var bid := _next_boat_id
	_next_boat_id += 1
	boats[bid] = {
		"id": bid,
		"kind": boat_kind,
		"route_id": route_id,
		"state": BoatState.LOADING,
		"world_pos": orig.get_world_center(),
		"facing": Vector2(0.0, -1.0),
		"timer": 0.0,
		"cargo": {}, # StringName -> int
		"capacity": boat_capacity(sim, boat_kind),
		"speed": float(def["speed"]),
		"load_time": float(def["load_time"]),
	}
	sim.boat_launched.emit(orig.get_world_center())
	sim.economy_changed.emit()
	sim.map_changed.emit()
	return bid


func boat_capacity(sim: SimulationEngine, kind: StringName) -> int:
	var base := int(BOAT_DEFS.get(kind, BOAT_DEFS[&"skiff"])["capacity"])
	return roundi(base * 1.5) if sim.is_tech_unlocked(&"advanced_navigation") else base


func tick(sim: SimulationEngine, dt: float) -> void:
	if sim == null or dt <= 0.0:
		return
	var env_mult := sim.environment.get_river_boat_speed_multiplier() if sim.environment != null else 1.0
	env_mult *= sim.kingdom_focus.travel()
	_tick_port_supply_ferries(sim, dt, env_mult)
	_tick_monument_barges(sim, dt, env_mult)
	_tick_maritime_expeditions(sim, dt)
	if boats.is_empty():
		return
	for bid in boats:
		var boat: Dictionary = boats[bid]
		var rid := int(boat["route_id"])
		# Recompute from the hull so existing ships benefit without compounding on reload.
		boat["capacity"] = boat_capacity(sim, boat["kind"])
		var dock_time := float(boat["load_time"]) * (0.75 if sim.is_tech_unlocked(&"river_ports") else 1.0)
		if not routes.has(rid):
			continue
		var route: Dictionary = routes[rid]
		if bool(route.get("paused", false)):
			continue
		var orig: BuildingInstance = sim.buildings.get(int(route["origin_port_id"]), null)
		var dst: BuildingInstance = sim.buildings.get(int(route["dest_port_id"]), null)
		if orig == null or dst == null or orig.is_under_construction or dst.is_under_construction:
			continue

		var state := int(boat["state"])
		match state:
			BoatState.LOADING:
				boat["world_pos"] = orig.get_world_center()
				var loaded_qty := _try_load_boat(boat, orig, route)
				var total_cargo := _get_boat_cargo_total(boat)
				if total_cargo >= int(route.get("min_load_qty", 1)):
					boat["timer"] = float(boat["timer"]) + dt
					if float(boat["timer"]) >= dock_time or total_cargo >= int(boat["capacity"]):
						boat["timer"] = 0.0
						boat["state"] = BoatState.SAILING_TO_DEST
				elif loaded_qty == 0:
					boat["timer"] = 0.0
			BoatState.SAILING_TO_DEST:
				if _sail_towards(boat, dst.get_world_center(), dt, env_mult):
					boat["timer"] = 0.0
					boat["state"] = BoatState.UNLOADING
			BoatState.UNLOADING:
				boat["world_pos"] = dst.get_world_center()
				boat["timer"] = float(boat["timer"]) + dt
				if float(boat["timer"]) >= dock_time:
					_unload_boat(sim, boat, dst)
					boat["timer"] = 0.0
					boat["state"] = BoatState.SAILING_TO_ORIGIN
			BoatState.SAILING_TO_ORIGIN:
				if _sail_towards(boat, orig.get_world_center(), dt, env_mult):
					boat["timer"] = 0.0
					boat["state"] = BoatState.LOADING


func _tick_port_supply_ferries(sim: SimulationEngine, dt: float, env_mult: float) -> void:
	# 1. Advance active construction supply ferries sailing across the Nile
	for i in range(supply_ferries.size() - 1, -1, -1):
		var ferry: Dictionary = supply_ferries[i]
		var target_id := int(ferry.get("target_site_id", -1))
		var site: BuildingInstance = sim.buildings.get(target_id, null)
		if site == null or not site.is_under_construction:
			_salvage_boat_cargo(sim, ferry)
			supply_ferries.remove_at(i)
			continue
		if _sail_towards(ferry, site.get_world_center(), dt, env_mult):
			var cargo: Dictionary = ferry.get("cargo", {})
			var delivered := 0
			for k in cargo:
				var iid := StringName(k)
				var qty := int(cargo[k])
				if qty > 0:
					site.construction_paid[iid] = int(site.construction_paid.get(iid, 0)) + qty
					delivered += qty
					total_cargo_shipped += qty
			cargo.clear()
			if delivered > 0:
				site.delivery_flash_timer = 0.30
				sim.economy_changed.emit()
			if site.is_construction_funded():
				site.construction_progress = 1.0
				sim._complete_building_construction(site)
			sim.nile_crossed.emit(site.get_world_center(), sim.get_bank_for_cell(site.origin))
			supply_ferries.remove_at(i)

	# 2. Periodically dispatch a supply ferry from an operational opposite-bank River Port to any new River Port site!
	_ferry_scan_accum += dt
	if _ferry_scan_accum < 1.2:
		return
	_ferry_scan_accum = 0.0

	var busy_targets: Dictionary = {}
	for f in supply_ferries:
		busy_targets[int(f.get("target_site_id", -1))] = true

	for b_id in sim.buildings:
		var site: BuildingInstance = sim.buildings[b_id]
		if not site.is_under_construction or site.data.id != DataRegistry.BUILDING_RIVER_PORT:
			continue
		if busy_targets.has(site.id):
			continue
		var site_bank := sim.get_bank_for_cell(site.origin)
		var src_bank := 1 - site_bank
		var src_port: BuildingInstance = null
		var best_dist := INF
		for ob_id in sim.buildings:
			var ob: BuildingInstance = sim.buildings[ob_id]
			if ob.data.id == DataRegistry.BUILDING_RIVER_PORT and not ob.is_under_construction and not ob.is_paused and sim.get_bank_for_cell(ob.origin) == src_bank:
				var d := ob.get_world_center().distance_to(site.get_world_center())
				if d < best_dist:
					best_dist = d
					src_port = ob
		if src_port == null:
			continue

		var rem := site.get_remaining_construction_cost()
		var cargo: Dictionary = {}
		var loaded_total := 0
		var ferry_cap := 45
		var src_pool := sim.get_warehouse_pool_for_bank(src_bank)
		var has_src_wh := sim.get_shared_warehouse_count_on_bank(src_bank) > 0
		for k in rem:
			if loaded_total >= ferry_cap:
				break
			var iid := StringName(k)
			var need := mini(int(rem[k]), ferry_cap - loaded_total)
			var taken := 0
			# Pull first from source port storage, then from source bank's shared warehouse pool!
			var from_port := mini(need, src_port.get_input_count(iid))
			if from_port > 0 and src_port.take_stored(iid, from_port):
				taken += from_port
				need -= from_port
			if need > 0 and has_src_wh:
				var avail_pool := int(src_pool.get(iid, 0))
				var resv := sim._get_shared_min_reserve(iid)
				var exp_pool := maxi(0, avail_pool - resv)
				var from_pool := mini(need, exp_pool)
				if from_pool > 0:
					var nxt := avail_pool - from_pool
					if nxt <= 0:
						src_pool.erase(iid)
					else:
						src_pool[iid] = nxt
					BuildingInstance.storage_mutation_version += 1
					taken += from_pool
			if taken > 0:
				cargo[iid] = taken
				loaded_total += taken

		if loaded_total > 0 or rem.is_empty():
			supply_ferries.append({
				"origin_port_id": src_port.id,
				"target_site_id": site.id,
				"kind": &"skiff",
				"world_pos": src_port.get_world_center(),
				"facing": src_port.get_world_center().direction_to(site.get_world_center()),
				"cargo": cargo,
				"speed": 195.0,
			})
			busy_targets[site.id] = true
			sim.economy_changed.emit()


func monument_capacity(sim: SimulationEngine) -> int:
	var capacity := 24
	if sim.is_tech_unlocked(&"lifting_techniques"):
		capacity += 16
	if sim.is_tech_unlocked(&"shipbuilding"):
		capacity += 70
	return roundi(capacity * 1.5) if sim.is_tech_unlocked(&"advanced_navigation") else capacity


func dispatch_monument_barge(sim: SimulationEngine, port_id: int, target_id: int = -1) -> Dictionary:
	if sim == null or not sim.buildings.has(port_id):
		return {"ok": false, "reason_fr": "Port fluvial introuvable."}
	var port: BuildingInstance = sim.buildings[port_id]
	if port.data.id != DataRegistry.BUILDING_RIVER_PORT or port.is_under_construction or port.is_paused:
		return {"ok": false, "reason_fr": "Port fluvial opérationnel requis."}
	for convoy in monument_barges:
		if int(convoy.port_id) == port_id:
			return {"ok": false, "reason_fr": "Un convoi de ce port est déjà en route."}
	var mon: BuildingInstance = sim.get_monument_building() if target_id < 0 else sim.buildings.get(target_id)
	if mon == null or mon.data.category != BuildingData.Category.MONUMENT or mon.is_monument_complete() or mon.is_paused or mon.is_under_construction:
		return {"ok": false, "reason_fr": "Aucun chantier monumental actif à approvisionner."}
	var reqs := mon.get_current_tier_requirements()
	var needed: Dictionary = {}
	for rk in reqs:
		var riid := StringName(rk)
		var rem_q := maxi(0, int(reqs[rk]) - mon.get_delivered_count(riid) - mon.get_reserved_count(riid))
		if rem_q > 0:
			needed[riid] = rem_q
	if needed.is_empty():
		return {"ok": false, "reason_fr": "Tous les matériaux de cette étape sont livrés ou en route."}

	var src_bank := sim.get_bank_for_cell(port.origin)
	var src_pool := sim.get_warehouse_pool_for_bank(src_bank)
	var has_src_wh := sim.get_shared_warehouse_count_on_bank(src_bank) > 0
	var cargo: Dictionary = {}
	var loaded := 0
	var cap := monument_capacity(sim)
	for k in needed:
		if loaded >= cap:
			break
		var iid := StringName(k)
		var want := mini(int(needed[k]), cap - loaded)
		var taken := 0
		var from_port := mini(want, port.get_input_count(iid))
		if from_port > 0 and port.take_stored(iid, from_port):
			taken += from_port
			want -= from_port
		if want > 0 and has_src_wh:
			var avail := int(src_pool.get(iid, 0))
			var resv := sim._get_shared_min_reserve(iid)
			var from_pool := mini(want, maxi(0, avail - resv))
			if from_pool > 0:
				var nxt := avail - from_pool
				if nxt <= 0:
					src_pool.erase(iid)
				else:
					src_pool[iid] = nxt
				BuildingInstance.storage_mutation_version += 1
				taken += from_pool
		if taken > 0:
			cargo[iid] = taken
			loaded += taken
	if loaded <= 0:
		return {"ok": false, "reason_fr": "Aucun matériau requis par le monument disponible sur cette rive."}

	for iid in cargo:
		mon.reserve_input(iid, int(cargo[iid]))
	monument_barges.append({
		"port_id": port_id,
		"monument_id": mon.id,
		"world_pos": port.get_world_center(),
		"facing": port.get_world_center().direction_to(mon.get_world_center()),
		"cargo": cargo,
		"speed": 150.0,
		"timer": 3.0 if sim.is_tech_unlocked(&"river_ports") else 4.0,
	})
	sim.boat_launched.emit(port.get_world_center())
	sim.economy_changed.emit()
	return {"ok": true, "loaded": loaded, "message_fr": "Barge monumentale partie (%d unités en route vers %s) !" % [loaded, mon.data.display_name]}


func _tick_monument_barges(sim: SimulationEngine, dt: float, env_mult: float) -> void:
	for i in range(monument_barges.size() - 1, -1, -1):
		var b: Dictionary = monument_barges[i]
		b["timer"] = float(b.get("timer", 0.0)) - dt * env_mult
		var mon: BuildingInstance = sim.buildings.get(int(b.get("monument_id", -1)), null)
		if mon == null:
			_salvage_boat_cargo(sim, b)
			monument_barges.remove_at(i)
			continue
		if float(b["timer"]) <= 0.0:
			var cargo: Dictionary = b.get("cargo", {})
			for k in cargo:
				var qty := int(cargo[k])
				if qty > 0:
					mon.release_reservation(StringName(k), qty)
					var accepted := sim._deliver_to_monument(mon, StringName(k), qty, sim.buildings.get(int(b["port_id"])))
					total_cargo_shipped += accepted
			cargo.clear()
			monument_barges.remove_at(i)


func expedition_duration(sim: SimulationEngine, dest_id: StringName) -> float:
	var seconds := float(MARITIME_EXPEDITIONS[dest_id]["duration_sec"])
	return seconds * 0.8 if sim.is_tech_unlocked(&"cartography") else seconds


func launch_maritime_expedition(sim: SimulationEngine, port_id: int, dest_id: StringName) -> Dictionary:
	if sim == null or not sim.buildings.has(port_id) or not MARITIME_EXPEDITIONS.has(dest_id):
		return {"ok": false, "reason_fr": "Destination ou port invalide."}
	var port: BuildingInstance = sim.buildings[port_id]
	if port.data.id != DataRegistry.BUILDING_RIVER_PORT or port.is_under_construction or port.is_paused:
		return {"ok": false, "reason_fr": "Port fluvial opérationnel requis."}
	for ex in maritime_expeditions:
		if int(ex["port_id"]) == port_id:
			return {"ok": false, "reason_fr": "Une expédition est déjà en cours depuis ce port."}

	var def: Dictionary = MARITIME_EXPEDITIONS[dest_id]
	var cost: Dictionary = def["cost"]
	var src_bank := sim.get_bank_for_cell(port.origin)
	var src_pool := sim.get_warehouse_pool_for_bank(src_bank)
	var has_src_wh := sim.get_shared_warehouse_count_on_bank(src_bank) > 0
	for k in cost:
		var iid := StringName(k)
		var req := int(cost[k])
		var avail := port.get_input_count(iid)
		if has_src_wh:
			avail += maxi(0, int(src_pool.get(iid, 0)) - sim._get_shared_min_reserve(iid))
		if avail < req:
			return {"ok": false, "reason_fr": "Stock insuffisant sur cette rive (%s)." % sim.format_cost_fr(cost)}

	# Deduct cost from port then bank pool
	for k in cost:
		var iid := StringName(k)
		var rem := int(cost[k])
		var from_port := mini(rem, port.get_input_count(iid))
		if from_port > 0:
			port.take_stored(iid, from_port)
			rem -= from_port
		if rem > 0 and has_src_wh:
			var cur := int(src_pool.get(iid, 0))
			var nxt := maxi(0, cur - rem)
			if nxt <= 0:
				src_pool.erase(iid)
			else:
				src_pool[iid] = nxt
			BuildingInstance.storage_mutation_version += 1

	maritime_expeditions.append({
		"port_id": port_id,
		"dest_id": dest_id,
		"remaining": expedition_duration(sim, dest_id),
	})
	sim.boat_launched.emit(port.get_world_center())
	sim.economy_changed.emit()
	return {"ok": true, "message_fr": "%s lancée (retour dans %d s) !" % [str(def["name_fr"]), int(expedition_duration(sim, dest_id))]}


func _tick_maritime_expeditions(sim: SimulationEngine, dt: float) -> void:
	for i in range(maritime_expeditions.size() - 1, -1, -1):
		var ex: Dictionary = maritime_expeditions[i]
		ex["remaining"] = float(ex["remaining"]) - dt
		if float(ex["remaining"]) > 0.0:
			continue
		var def: Dictionary = MARITIME_EXPEDITIONS.get(ex["dest_id"], {})
		var port: BuildingInstance = sim.buildings.get(int(ex["port_id"]), null)
		var rewards: Dictionary = def.get("rewards", {})
		if port != null and not port.is_under_construction:
			for k in rewards:
				var iid := StringName(k)
				var qty := int(rewards[k])
				port.add_input(iid, qty)
				total_cargo_shipped += qty
			port.delivery_flash_timer = 0.40
		var prosp := float(def.get("prosperity", 15.0))
		if sim.prosperity != null:
			sim.prosperity.trade_prosperity_bonus += prosp
		total_expeditions_completed += 1
		if sim.notifications != null:
			var msg := "%s de retour : %s (+%.0f prospérité) !" % [str(def.get("name_fr", "Expédition")), sim.format_cost_fr(rewards), prosp]
			sim.notifications.push(&"maritime_exp", msg, NotificationManager.Severity.INFO, port.get_world_center() if port != null else Vector2.ZERO, sim.sim_time)
		sim.economy_changed.emit()
		maritime_expeditions.remove_at(i)


func _sail_towards(boat: Dictionary, target_pos: Vector2, dt: float, env_mult: float) -> bool:
	var pos: Vector2 = boat["world_pos"]
	var delta := target_pos - pos
	var dist := delta.length()
	if dist <= 4.0:
		boat["world_pos"] = target_pos
		return true
	var dir := delta / dist
	boat["facing"] = dir
	# Nile current flows south-to-north (negative Y = downstream faster, positive Y = upstream slower)
	var current_mult := 1.12 if dir.y < -0.1 else (0.92 if dir.y > 0.1 else 1.0)
	var step := float(boat["speed"]) * current_mult * env_mult * dt
	if step >= dist:
		boat["world_pos"] = target_pos
		return true
	boat["world_pos"] = pos + dir * step
	return false


func _try_load_boat(boat: Dictionary, orig: BuildingInstance, route: Dictionary) -> int:
	var cap := int(boat["capacity"])
	var current := _get_boat_cargo_total(boat)
	var free := cap - current
	if free <= 0:
		return 0
	var filter: Array = route.get("items", [])
	var cargo: Dictionary = boat["cargo"]
	var loaded := 0
	for iid in orig.get_stored_item_ids():
		if free <= 0:
			break
		if not filter.is_empty() and not filter.has(iid):
			continue
		var stock := orig.get_input_count(iid)
		var exportable := orig.logistics.get_warehouse_exportable_amount(iid, stock)
		if exportable <= 0:
			continue
		var take := mini(free, exportable)
		if take > 0 and orig.take_stored(iid, take):
			cargo[iid] = int(cargo.get(iid, 0)) + take
			free -= take
			loaded += take
	return loaded


func _unload_boat(sim: SimulationEngine, boat: Dictionary, dst: BuildingInstance) -> void:
	var cargo: Dictionary = boat["cargo"]
	var moved := 0
	for k in cargo.keys().duplicate():
		var iid := StringName(k)
		var qty := int(cargo[k])
		if qty <= 0:
			cargo.erase(k)
			continue
		var free_space := maxi(0, dst.data.max_input_storage - dst.get_input_count(iid))
		var put := mini(qty, free_space)
		if put > 0:
			dst.add_input(iid, put)
			total_cargo_shipped += put
			moved += put
			qty -= put
		if qty <= 0:
			cargo.erase(k)
		else:
			cargo[k] = qty
	if moved > 0:
		dst.delivery_flash_timer = 0.25
		sim.economy_changed.emit()


func _salvage_boat_cargo(sim: SimulationEngine, boat: Dictionary) -> void:
	if sim == null or sim.grid == null:
		return
	var cargo: Dictionary = boat.get("cargo", {})
	if cargo.is_empty():
		return
	var c := sim.grid.world_to_cell(boat.get("world_pos", Vector2.ZERO) as Vector2)
	sim.spawn_salvage_pile(c, cargo.duplicate())
	cargo.clear()


func _get_boat_cargo_total(boat: Dictionary) -> int:
	var tot := 0
	for v in (boat.get("cargo", {}) as Dictionary).values():
		tot += int(v)
	return tot


func to_dict() -> Dictionary:
	var r_arr: Array = []
	for rid in routes:
		var r: Dictionary = routes[rid]
		var items_s: Array = []
		for iid in r.get("items", []):
			items_s.append(String(iid))
		r_arr.append({
			"id": int(r["id"]),
			"origin_port_id": int(r["origin_port_id"]),
			"dest_port_id": int(r["dest_port_id"]),
			"items": items_s,
			"min_load_qty": int(r.get("min_load_qty", 1)),
			"paused": bool(r.get("paused", false)),
		})
	var b_arr: Array = []
	for bid in boats:
		var b: Dictionary = boats[bid]
		var pos: Vector2 = b["world_pos"]
		var c_s: Dictionary = {}
		for k in b.get("cargo", {}):
			c_s[String(k)] = int(b["cargo"][k])
		b_arr.append({
			"id": int(b["id"]),
			"kind": String(b["kind"]),
			"route_id": int(b["route_id"]),
			"state": int(b["state"]),
			"px": pos.x,
			"py": pos.y,
			"timer": float(b.get("timer", 0.0)),
			"cargo": c_s,
		})
	var convoys := []
	for convoy in monument_barges:
		var origin: Vector2 = convoy.world_pos
		convoys.append({
			"port_id": convoy.port_id, "monument_id": convoy.monument_id,
			"px": origin.x, "py": origin.y, "timer": convoy.timer,
			"cargo": convoy.cargo.duplicate(),
		})
	var ex_arr: Array = []
	for ex in maritime_expeditions:
		ex_arr.append({
			"port_id": int(ex["port_id"]),
			"dest_id": String(ex["dest_id"]),
			"remaining": snappedf(float(ex["remaining"]), 0.1),
		})
	return {
		"routes": r_arr,
		"boats": b_arr,
		"maritime_expeditions": ex_arr,
		"monument_barges": convoys,
		"total_cargo_shipped": total_cargo_shipped,
		"total_expeditions_completed": total_expeditions_completed,
		"next_route_id": _next_route_id,
		"next_boat_id": _next_boat_id,
	}


func from_dict(d: Dictionary) -> void:
	reset()
	total_cargo_shipped = int(d.get("total_cargo_shipped", 0))
	total_expeditions_completed = int(d.get("total_expeditions_completed", 0))
	# BuildingInstance.incoming_reserved is already restored by SaveManager.
	for entry in d.get("monument_barges", []):
		var cargo := {}
		for key in entry["cargo"]:
			cargo[StringName(key)] = int(entry["cargo"][key])
		monument_barges.append({
			"port_id": int(entry.port_id), "monument_id": int(entry.monument_id),
			"world_pos": Vector2(entry.px, entry.py), "timer": float(entry.timer),
			"cargo": cargo, "speed": 150.0, "facing": Vector2.UP,
		})
	for ex_entry in d.get("maritime_expeditions", []):
		if typeof(ex_entry) != TYPE_DICTIONARY:
			continue
		var ed: Dictionary = ex_entry
		var did := StringName(str(ed.get("dest_id", "byblos")))
		if MARITIME_EXPEDITIONS.has(did):
			maritime_expeditions.append({
				"port_id": int(ed.get("port_id", -1)),
				"dest_id": did,
				"remaining": maxf(0.0, float(ed.get("remaining", 30.0))),
			})
	var max_rid := 0
	for entry in d.get("routes", []):
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var rd: Dictionary = entry
		var rid := int(rd.get("id", 0))
		var items_sn: Array[StringName] = []
		for s in rd.get("items", []):
			items_sn.append(StringName(str(s)))
		routes[rid] = {
			"id": rid,
			"origin_port_id": int(rd.get("origin_port_id", -1)),
			"dest_port_id": int(rd.get("dest_port_id", -1)),
			"items": items_sn,
			"min_load_qty": maxi(1, int(rd.get("min_load_qty", 1))),
			"paused": bool(rd.get("paused", false)),
		}
		max_rid = maxi(max_rid, rid)
	_next_route_id = maxi(int(d.get("next_route_id", 1)), max_rid + 1)

	var max_bid := 0
	for entry in d.get("boats", []):
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var bd: Dictionary = entry
		var bid := int(bd.get("id", 0))
		var kind := StringName(str(bd.get("kind", "skiff")))
		var def: Dictionary = BOAT_DEFS.get(kind, BOAT_DEFS[&"skiff"])
		var c_sn: Dictionary = {}
		for k in bd.get("cargo", {}):
			c_sn[StringName(str(k))] = int(bd["cargo"][k])
		boats[bid] = {
			"id": bid,
			"kind": kind,
			"route_id": int(bd.get("route_id", -1)),
			"state": int(bd.get("state", BoatState.LOADING)),
			"world_pos": Vector2(float(bd.get("px", 0.0)), float(bd.get("py", 0.0))),
			"facing": Vector2(0.0, -1.0),
			"timer": float(bd.get("timer", 0.0)),
			"cargo": c_sn,
			"capacity": int(def["capacity"]),
			"speed": float(def["speed"]),
			"load_time": float(def["load_time"]),
		}
		max_bid = maxi(max_bid, bid)
	_next_boat_id = maxi(int(d.get("next_boat_id", 1)), max_bid + 1)

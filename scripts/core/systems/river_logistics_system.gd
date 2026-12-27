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

var routes: Dictionary = {} # int route_id -> Dictionary
var boats: Dictionary = {} # int boat_id -> Dictionary
var total_cargo_shipped: int = 0

var _next_route_id: int = 1
var _next_boat_id: int = 1


func reset() -> void:
	routes.clear()
	boats.clear()
	total_cargo_shipped = 0
	_next_route_id = 1
	_next_boat_id = 1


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
		"capacity": int(def["capacity"]),
		"speed": float(def["speed"]),
		"load_time": float(def["load_time"]),
	}
	sim.economy_changed.emit()
	sim.map_changed.emit()
	return bid


func tick(sim: SimulationEngine, dt: float) -> void:
	if sim == null or dt <= 0.0 or boats.is_empty():
		return
	var env_mult := sim.environment.get_river_boat_speed_multiplier() if sim.environment != null else 1.0
	for bid in boats:
		var boat: Dictionary = boats[bid]
		var rid := int(boat["route_id"])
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
					if float(boat["timer"]) >= float(boat["load_time"]) or total_cargo >= int(boat["capacity"]):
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
				if float(boat["timer"]) >= float(boat["load_time"]):
					_unload_boat(sim, boat, dst)
					boat["timer"] = 0.0
					boat["state"] = BoatState.SAILING_TO_ORIGIN
			BoatState.SAILING_TO_ORIGIN:
				if _sail_towards(boat, orig.get_world_center(), dt, env_mult):
					boat["timer"] = 0.0
					boat["state"] = BoatState.LOADING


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
	return {
		"routes": r_arr,
		"boats": b_arr,
		"total_cargo_shipped": total_cargo_shipped,
		"next_route_id": _next_route_id,
		"next_boat_id": _next_boat_id,
	}


func from_dict(d: Dictionary) -> void:
	reset()
	total_cargo_shipped = int(d.get("total_cargo_shipped", 0))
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

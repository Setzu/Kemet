class_name ExplorationPoiSystem
extends RefCounted

## Phase 4 — Procedural Exploration Points of Interest (POIs).
## Rewards physical exploration with the player character without turning Kemet into an RPG:
## - Deterministic POIs (ruins, tombs, forgotten temples, oases, abandoned camps, ancient villages).
## - Advanced POIs require industrial tools (copper_tools / bronze_tools) or techs.
## - Rewards drop physically as salvage piles & reveal surrounding territory.

const POI_RESPAWN_COOLDOWN_SEC: float = 3600.0 # 1 hour full all-at-once regeneration

const POI_DEFS: Dictionary = {
	&"ancient_ruins": {
		"name_fr": "Ruines anciennes",
		"req_item": &"",
		"req_tech": &"",
		"reveal_radius": 10.0,
		"rewards": {&"science_tablet": 8, &"cut_stone": 12},
		"min_dist": 16.0,
	},
	&"abandoned_camp": {
		"name_fr": "Campement abandonné",
		"req_item": &"",
		"req_tech": &"",
		"reveal_radius": 8.0,
		"rewards": {&"brick": 15, &"raw_wood": 10, &"ration": 6},
		"min_dist": 14.0,
	},
	&"hidden_oasis": {
		"name_fr": "Oasis cachée",
		"req_item": &"",
		"req_tech": &"",
		"reveal_radius": 14.0,
		"rewards": {&"dates": 12, &"papyrus_reed": 15},
		"min_dist": 22.0,
	},
	&"ancient_village": {
		"name_fr": "Ancien village",
		"req_item": &"",
		"req_tech": &"",
		"reveal_radius": 10.0,
		"rewards": {&"brick": 18, &"linen_cloth": 8, &"papyrus_scroll": 10},
		"min_dist": 20.0,
	},
	&"forgotten_tomb": {
		"name_fr": "Tombeau oublié",
		"req_item": &"copper_tools",
		"req_tech": &"copper_prospecting",
		"reveal_radius": 12.0,
		"rewards": {&"science_manuscript": 8, &"copper_ingot": 12},
		"min_dist": 26.0,
	},
	&"forgotten_temple": {
		"name_fr": "Temple oublié",
		"req_item": &"bronze_tools",
		"req_tech": &"bronze_alloy",
		"reveal_radius": 15.0,
		"rewards": {&"science_instrument": 8, &"gold_bar": 6, &"precious_goods": 4},
		"min_dist": 36.0,
	},
}

var pois: Dictionary = {} # int id -> Dictionary
var total_excavated: int = 0
var _next_poi_id: int = 1


func reset() -> void:
	pois.clear()
	total_excavated = 0
	_next_poi_id = 1


const POI_CLEARANCE: int = 2


func generate_procedural_pois(sim: SimulationEngine, count: int = 12) -> void:
	pois.clear()
	_next_poi_id = 1
	if sim == null or sim.grid == null or sim.world_gen == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(sim.world_seed) ^ 0x7E41B3
	var spawn := sim.world_gen.spawn_cell
	var bounds := sim.grid.playable_bounds
	var kind_list: Array[StringName] = [
		&"ancient_ruins", &"abandoned_camp", &"hidden_oasis",
		&"ancient_village", &"forgotten_tomb", &"forgotten_temple",
	]

	var attempts := 0
	while pois.size() < count and attempts < 1400:
		attempts += 1
		var kind := kind_list[pois.size() % kind_list.size()]
		var def: Dictionary = POI_DEFS[kind]
		var min_d := float(def["min_dist"])
		var cx := rng.randi_range(bounds.position.x + 6, bounds.end.x - 7)
		var cy := rng.randi_range(bounds.position.y + 6, bounds.end.y - 7)
		var c := Vector2i(cx, cy)
		var dist := Vector2(c - spawn).length()
		if dist < min_d or dist > min_d + 52.0:
			continue
		var area_ok := true
		for dy in range(-POI_CLEARANCE, POI_CLEARANCE + 1):
			for dx in range(-POI_CLEARANCE, POI_CLEARANCE + 1):
				var cc := c + Vector2i(dx, dy)
				if not sim.grid.is_in_bounds(cc):
					area_ok = false
					break
				if sim.grid.is_water(cc) or sim.grid.is_rock(cc) or sim.grid.has_building(cc) or sim.grid.get_deposit(cc) != &"" or sim.grid.is_blocking_decor(cc):
					area_ok = false
					break
			if not area_ok:
				break
		if not area_ok:
			continue
		var too_close := false
		for pid in pois:
			if Vector2(c - (pois[pid]["cell"] as Vector2i)).length() < 14.0:
				too_close = true
				break
		if not too_close and sim.threats != null:
			for cid in sim.threats.bandit_camps:
				var camp_c: Vector2i = sim.threats.bandit_camps[cid]["cell"]
				if Vector2(c - camp_c).length() < 8.0:
					too_close = true
					break
		if too_close:
			continue
		sim.grid.remove_decor(c)
		var pid_new := _next_poi_id
		_next_poi_id += 1
		pois[pid_new] = {
			"id": pid_new,
			"kind": kind,
			"cell": c,
			"world_pos": sim.grid.cell_to_world_center(c),
			"discovered": sim.sector_manager.is_cell_discovered(c) if sim.sector_manager != null else false,
			"excavated": false,
			"respawn_remaining": 0.0,
		}


func tick(dt: float) -> void:
	if dt <= 0.0 or pois.is_empty():
		return
	for pid in pois:
		var p: Dictionary = pois[pid]
		if not bool(p["excavated"]):
			continue
		var rem := float(p.get("respawn_remaining", 0.0)) - dt
		if rem <= 0.0:
			# Full all-at-once regeneration when the 1-hour cooldown completes!
			p["respawn_remaining"] = 0.0
			p["excavated"] = false
		else:
			p["respawn_remaining"] = rem


static func format_cooldown_mmss(sec: float) -> String:
	var total := maxi(0, int(ceil(sec)))
	var mins := total / 60
	var rem_s := total % 60
	return "%02d:%02d" % [mins, rem_s]


func get_any_poi_at_cell(cell: Vector2i) -> Dictionary:
	for pid in pois:
		var p: Dictionary = pois[pid]
		if p["cell"] == cell:
			return p
	return {}


func sync_discovery(sim: SimulationEngine) -> void:
	if sim == null or sim.sector_manager == null:
		return
	for pid in pois:
		var p: Dictionary = pois[pid]
		if not bool(p["discovered"]) and sim.sector_manager.is_cell_discovered(p["cell"] as Vector2i):
			p["discovered"] = true
			sim.poi_discovered.emit(int(pid), p["world_pos"] as Vector2)


func get_poi_at_cell(cell: Vector2i) -> Dictionary:
	for pid in pois:
		var p: Dictionary = pois[pid]
		if p["cell"] == cell and not bool(p["excavated"]):
			return p
	return {}


func can_excavate_poi(sim: SimulationEngine, poi_id: int, player: Object) -> Dictionary:
	if not pois.has(poi_id):
		return {"ok": false, "reason_fr": "Site introuvable"}
	var p: Dictionary = pois[poi_id]
	if bool(p["excavated"]):
		var rem := float(p.get("respawn_remaining", 0.0))
		return {"ok": false, "reason_fr": "Déjà récolté — régénération dans %s" % format_cooldown_mmss(rem)}
	var def: Dictionary = POI_DEFS.get(p["kind"], {})
	var req_item: StringName = def.get("req_item", &"")
	var req_tech: StringName = def.get("req_tech", &"")
	if req_item != &"":
		var has_tool := (player != null and player.has_method("get_item_count") and int(player.call("get_item_count", req_item)) >= 1)
		var has_tech := (req_tech != &"" and sim.is_tech_unlocked(req_tech))
		if not has_tool and not has_tech:
			var item_nm := sim.registry.get_item_display_name(req_item)
			return {"ok": false, "reason_fr": "%s requis dans votre sac pour dégager ce site." % item_nm}
	return {"ok": true, "reason_fr": ""}


func excavate_poi(sim: SimulationEngine, poi_id: int, player: Object) -> Dictionary:
	var check := can_excavate_poi(sim, poi_id, player)
	if not bool(check["ok"]):
		return {"ok": false, "message_fr": str(check["reason_fr"])}
	var p: Dictionary = pois[poi_id]
	var def: Dictionary = POI_DEFS.get(p["kind"], {})
	p["discovered"] = true
	p["excavated"] = true
	p["respawn_remaining"] = POI_RESPAWN_COOLDOWN_SEC
	total_excavated += 1
	var rewards: Dictionary = (def.get("rewards", {}) as Dictionary).duplicate()
	var site_name := str(def.get("name_fr", "Site"))
	var msg := "%s exploré !" % site_name
	if not rewards.is_empty():
		if player != null and player.has_method("add_item"):
			var collected: Dictionary = {}
			var overflow: Dictionary = {}
			for k in rewards:
				var iid := StringName(k)
				var qty := int(rewards[k])
				if qty <= 0:
					continue
				var added := int(player.call("add_item", iid, qty))
				if added > 0:
					collected[iid] = added
				var rem := qty - added
				if rem > 0:
					overflow[iid] = rem
			if not collected.is_empty() and player.has_method("notify_pocket_changed"):
				player.call("notify_pocket_changed")
			if not overflow.is_empty():
				sim.spawn_salvage_pile(p["cell"] as Vector2i, overflow)
			if not collected.is_empty() and overflow.is_empty():
				msg = "%s exploré ! Récolté : %s." % [site_name, sim.format_cost_fr(collected)]
			elif not collected.is_empty():
				msg = "%s exploré ! Récolté : %s (surplus au sol : %s)." % [site_name, sim.format_cost_fr(collected), sim.format_cost_fr(overflow)]
			else:
				msg = "%s exploré ! Sacoche pleine — trésor au sol (E) : %s." % [site_name, sim.format_cost_fr(overflow)]
		else:
			sim.spawn_salvage_pile(p["cell"] as Vector2i, rewards)
			msg = "%s exploré ! Trésor au sol (E) : %s." % [site_name, sim.format_cost_fr(rewards)]
	var rev_rad := float(def.get("reveal_radius", 10.0))
	sim.reveal_around_world_pos(p["world_pos"] as Vector2, rev_rad)
	sim.poi_excavated.emit(poi_id, p["world_pos"] as Vector2)
	sim.map_changed.emit()
	return {
		"ok": true,
		"message_fr": msg,
	}


func to_dict() -> Dictionary:
	var arr: Array = []
	for pid in pois:
		var p: Dictionary = pois[pid]
		var c: Vector2i = p["cell"]
		arr.append({
			"id": int(p["id"]),
			"kind": String(p["kind"]),
			"x": c.x,
			"y": c.y,
			"discovered": bool(p["discovered"]),
			"excavated": bool(p["excavated"]),
			"respawn_remaining": float(p.get("respawn_remaining", 0.0)),
		})
	return {
		"pois": arr,
		"total_excavated": total_excavated,
		"next_poi_id": _next_poi_id,
	}


func from_dict(d: Dictionary, grid: WorldGrid) -> void:
	reset()
	total_excavated = int(d.get("total_excavated", 0))
	var max_id := 0
	for entry in d.get("pois", []):
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var pd: Dictionary = entry
		var pid := int(pd.get("id", 0))
		var c := Vector2i(int(pd.get("x", 0)), int(pd.get("y", 0)))
		pois[pid] = {
			"id": pid,
			"kind": StringName(str(pd.get("kind", "ancient_ruins"))),
			"cell": c,
			"world_pos": grid.cell_to_world_center(c) if grid != null else Vector2.ZERO,
			"discovered": bool(pd.get("discovered", false)),
			"excavated": bool(pd.get("excavated", false)),
			"respawn_remaining": float(pd.get("respawn_remaining", POI_RESPAWN_COOLDOWN_SEC if bool(pd.get("excavated", false)) else 0.0)),
		}
		max_id = maxi(max_id, pid)
	_next_poi_id = maxi(int(d.get("next_poi_id", 1)), max_id + 1)

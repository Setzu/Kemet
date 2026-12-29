class_name RoyalCommissionSystem
extends RefCounted

## Phase 5 — Optional Royal Commissions & Secondary Objectives.
## - Contracts evolve with the kingdom's unlocked Era & Prosperity.
## - Fulfilled physically via the dedicated Royal Depot (Comptoir royal) supplied by workers or E.
## - Optional deadlines with zero harsh penalty on expiration/abandonment.
## - Rewards deliver rare goods physically at the depot and boost royal trade prosperity.

const MAX_AVAILABLE: int = 3
const MAX_ACTIVE: int = 2
const REFRESH_INTERVAL_SEC: float = 90.0

const FIRST_ORDER := {
	"era": 1,
	"title_fr": "Briques pour le quai royal",
	"req": {&"brick": 12},
	"reward": {&"cut_stone": 6, &"science_tablet": 3},
	"prosperity_bonus": 8.0,
	"time_limit": 0.0,
}

const TEMPLATES: Array[Dictionary] = [
	# Era 1
	{
		"era": 1,
		"title_fr": "Approvisionnement de la garnison royale",
		"req": {&"brick": 25},
		"reward": {&"cut_stone": 12, &"science_tablet": 6},
		"prosperity_bonus": 15.0,
		"time_limit": 0.0,
	},
	{
		"era": 1,
		"title_fr": "Archives du Vizir",
		"req": {&"papyrus_scroll": 12},
		"reward": {&"science_tablet": 8, &"raw_wood": 12},
		"prosperity_bonus": 18.0,
		"time_limit": 420.0,
	},
	{
		"era": 1,
		"title_fr": "Provisions pour l'expédition du Sud",
		"req": {&"brick": 15, &"papyrus_scroll": 8},
		"reward": {&"planks": 10, &"copper_ingot": 6},
		"prosperity_bonus": 20.0,
		"time_limit": 480.0,
	},
	# Era 2
	{
		"era": 2,
		"title_fr": "Commande de la fonderie royale",
		"req": {&"copper_ingot": 25, &"cut_stone": 25},
		"reward": {&"science_manuscript": 10, &"bronze_ingot": 8},
		"prosperity_bonus": 32.0,
		"time_limit": 480.0,
	},
	{
		"era": 2,
		"title_fr": "Équipement des gardes frontaliers",
		"req": {&"wood_shield": 12, &"copper_weapon": 12},
		"reward": {&"science_manuscript": 12, &"gold_bar": 4},
		"prosperity_bonus": 36.0,
		"time_limit": 540.0,
	},
	{
		"era": 2,
		"title_fr": "Charpentes du temple d'Amon",
		"req": {&"planks": 30, &"linen_cloth": 15},
		"reward": {&"copper_tools": 10, &"science_manuscript": 8},
		"prosperity_bonus": 30.0,
		"time_limit": 0.0,
	},
	# Era 3
	{
		"era": 3,
		"title_fr": "Arsenal impérial de bronze",
		"req": {&"bronze_ingot": 24, &"bronze_weapon": 12},
		"reward": {&"science_instrument": 12, &"gold_bar": 8},
		"prosperity_bonus": 55.0,
		"time_limit": 540.0,
	},
	{
		"era": 3,
		"title_fr": "Gréement de la flotte royale",
		"req": {&"rope": 24, &"sails": 10, &"planks": 30},
		"reward": {&"science_instrument": 14, &"precious_goods": 6},
		"prosperity_bonus": 60.0,
		"time_limit": 600.0,
	},
	# Era 4
	{
		"era": 4,
		"title_fr": "Trésor cérémoniel de Pharaon",
		"req": {&"gold_bar": 16, &"precious_goods": 12},
		"reward": {&"tech_treatise": 16, &"polished_stone": 30},
		"prosperity_bonus": 95.0,
		"time_limit": 600.0,
	},
	{
		"era": 4,
		"title_fr": "Grandes archives d'Héliopolis",
		"req": {&"tech_treatise": 12, &"papyrus_scroll": 40},
		"reward": {&"gold_bar": 20, &"precious_goods": 15},
		"prosperity_bonus": 110.0,
		"time_limit": 0.0,
	},
]

var available_commissions: Array[Dictionary] = []
var active_commissions: Array[Dictionary] = []
var completed_commissions: Array[Dictionary] = []
var total_completed: int = 0
var total_expired: int = 0

var _next_id: int = 1
var _refresh_accum: float = 0.0
var _pending_alerts: Array[Dictionary] = []


func reset() -> void:
	available_commissions.clear()
	active_commissions.clear()
	completed_commissions.clear()
	total_completed = 0
	total_expired = 0
	_next_id = 1
	_refresh_accum = 0.0
	_pending_alerts.clear()


func pop_alerts() -> Array[Dictionary]:
	if _pending_alerts.is_empty():
		return [] as Array[Dictionary]
	var out := _pending_alerts.duplicate()
	_pending_alerts.clear()
	return out


func _can_supply(sim: SimulationEngine, req: Dictionary) -> bool:
	for item in req:
		if item in [&"wood_shield", &"copper_weapon", &"bronze_weapon"] and sim.prosperity.peaceful_mode:
			return false
		var found := false
		for bid in sim.registry.get_all_building_ids():
			var b := sim.registry.get_building(bid)
			if not b.buildable_directly or not sim.is_building_unlocked(bid):
				continue
			if b.output_items.has(item):
				found = true
				break
			for r in sim.registry.get_recipes_for_building(bid):
				if r.output_items.has(item) and sim.is_tech_unlocked(r.required_tech_id):
					found = true
					break
			if found:
				break
		if not found:
			return false
	return true


func ensure_available_offers(sim: SimulationEngine) -> void:
	if sim == null:
		return
	var current_era := _get_current_era(sim)
	var occupied := {}
	var highest := 0
	for offer in active_commissions + available_commissions:
		occupied[offer.title_fr] = true
		highest = maxi(highest, int(offer.era))
	if available_commissions.size() >= MAX_AVAILABLE and highest >= current_era:
		return
	var pool: Array[Dictionary] = []
	for tpl in TEMPLATES:
		if int(tpl.era) > current_era or occupied.has(tpl.title_fr):
			continue
		if not _can_supply(sim, tpl.req):
			continue
		pool.append(tpl)
	# Reserve a slot for a newly reachable era without replacing an accepted order.
	var promotion := -1
	for i in range(pool.size()):
		if int(pool[i].era) > highest:
			highest = int(pool[i].era)
			promotion = i
	if promotion >= 0 and available_commissions.size() >= MAX_AVAILABLE:
		available_commissions.pop_back()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(sim.world_seed) ^ (_next_id * 7919) ^ int(sim.tick_count)
	var starter := total_completed == 0 and not occupied.has(FIRST_ORDER.title_fr)
	while available_commissions.size() < MAX_AVAILABLE and (starter or not pool.is_empty()):
		var chosen: Dictionary = FIRST_ORDER
		if not starter:
			if promotion >= 0:
				chosen = pool.pop_at(promotion)
				promotion = -1
			else:
				chosen = pool.pop_at(rng.randi_range(0, pool.size() - 1))
		starter = false
		var req_copy: Dictionary = {}
		for k in (chosen["req"] as Dictionary):
			req_copy[StringName(k)] = int(chosen["req"][k])
		var rew_copy: Dictionary = {}
		for k in (chosen["reward"] as Dictionary):
			rew_copy[StringName(k)] = int(chosen["reward"][k])
		var deliv: Dictionary = {}
		for k in req_copy:
			deliv[k] = 0
		var cid := _next_id
		_next_id += 1
		var tlim := float(chosen.get("time_limit", 0.0))
		available_commissions.append({
			"id": cid,
			"era": int(chosen["era"]),
			"title_fr": str(chosen["title_fr"]),
			"req": req_copy,
			"delivered": deliv,
			"reward": rew_copy,
			"prosperity_bonus": float(chosen.get("prosperity_bonus", 15.0)),
			"time_limit": tlim,
			"time_remaining": tlim,
			"status": "available",
		})


func migrate_offers(sim: SimulationEngine) -> void:
	# Active contracts keep their deadlines, progress and rewards. Old offers
	# could request a nonexistent singular "sail" instead of the produced "sails".
	for c in active_commissions + completed_commissions:
		for amounts in [c.req, c.delivered]:
			if amounts.has(&"sail"):
				amounts[&"sails"] = int(amounts.get(&"sails", 0)) + int(amounts[&"sail"])
				amounts.erase(&"sail")
	available_commissions.clear()
	ensure_available_offers(sim)


func accept_commission(sim: SimulationEngine, commission_id: int) -> bool:
	if active_commissions.size() >= MAX_ACTIVE:
		return false
	for i in range(available_commissions.size()):
		if int(available_commissions[i]["id"]) == commission_id:
			var c: Dictionary = available_commissions[i]
			if float(c.time_limit) > 0.0 and not has_operational_depot(sim):
				return false
			available_commissions.remove_at(i)
			c["status"] = "active"
			active_commissions.append(c)
			sync_royal_depots(sim)
			if sim != null:
				sim.economy_changed.emit()
			return true
	return false


func abandon_commission(sim: SimulationEngine, commission_id: int) -> bool:
	for i in range(active_commissions.size()):
		if int(active_commissions[i]["id"]) == commission_id:
			active_commissions.remove_at(i)
			sync_royal_depots(sim)
			ensure_available_offers(sim)
			if sim != null:
				sim.economy_changed.emit()
			return true
	return false


func has_operational_depot(sim: SimulationEngine) -> bool:
	if sim == null:
		return false
	for b_id in sim.buildings:
		var b: BuildingInstance = sim.buildings[b_id]
		if b.data.id == DataRegistry.BUILDING_ROYAL_DEPOT and not b.is_under_construction and not b.is_paused:
			return true
	return false


func get_total_remaining_demands() -> Dictionary:
	var needed: Dictionary = {}
	for c in active_commissions:
		var req: Dictionary = c.get("req", {})
		var deliv: Dictionary = c.get("delivered", {})
		for k in req:
			var iid := StringName(k)
			var rem := maxi(0, int(req[k]) - int(deliv.get(iid, 0)))
			if rem > 0:
				needed[iid] = int(needed.get(iid, 0)) + rem
	return needed


func sync_royal_depots(sim: SimulationEngine) -> void:
	if sim == null:
		return
	var needed := get_total_remaining_demands()
	for b_id in sim.buildings:
		var b: BuildingInstance = sim.buildings[b_id]
		if b.data.id != DataRegistry.BUILDING_ROYAL_DEPOT:
			continue
		var cfg := b.logistics
		cfg.warehouse_mode = 1 # IMPORT_ONLY
		cfg.allowed_items.clear()
		cfg.forbidden_items.clear()
		cfg.max_allowed.clear()
		cfg.receive_priority = 2 # HIGH
		if needed.is_empty():
			cfg.allowed_items.append(&"__none__")
		else:
			for iid in needed:
				cfg.allowed_items.append(StringName(iid))
				cfg.max_allowed[StringName(iid)] = maxi(1, int(needed[iid]))
	sim.sim_index.mark_consumers_changed()


func tick(sim: SimulationEngine, dt: float) -> void:
	if sim == null or dt <= 0.0:
		return
	_refresh_accum += dt
	if _refresh_accum >= REFRESH_INTERVAL_SEC:
		_refresh_accum = 0.0
		ensure_available_offers(sim)

	if active_commissions.is_empty():
		return

	# 1. Drain matching delivered items physically from operational Royal Depots
	var changed := false
	for b_id in sim.buildings:
		var depot: BuildingInstance = sim.buildings[b_id]
		if depot.data.id != DataRegistry.BUILDING_ROYAL_DEPOT or depot.is_under_construction or depot.is_paused:
			continue
		for c in active_commissions:
			var req: Dictionary = c["req"]
			var deliv: Dictionary = c["delivered"]
			for k in req:
				var iid := StringName(k)
				var rem := maxi(0, int(req[k]) - int(deliv.get(iid, 0)))
				if rem <= 0:
					continue
				var avail := depot.get_input_count(iid)
				if avail <= 0:
					continue
				var take := mini(rem, avail)
				if take > 0 and depot.take_stored(iid, take):
					deliv[iid] = int(deliv.get(iid, 0)) + take
					changed = true

	# 2. Check completion & optional deadlines (non-punitive)
	# Resolve both outcomes in a single reverse pass. Completing one order must
	# not shift the index of another that expires on the very same tick.
	for i in range(active_commissions.size() - 1, -1, -1):
		var c: Dictionary = active_commissions[i]
		if _is_commission_complete(c):
			active_commissions.remove_at(i)
			c["status"] = "completed"
			total_completed += 1
			completed_commissions.append(c)
			if completed_commissions.size() > 15:
				completed_commissions.pop_front()
			_grant_rewards(sim, c)
			changed = true
		elif float(c.get("time_limit", 0.0)) > 0.0:
			c["time_remaining"] = maxf(0.0, float(c["time_remaining"]) - dt)
			if float(c["time_remaining"]) <= 0.0:
				active_commissions.remove_at(i)
				total_expired += 1
				_pending_alerts.append({
					"kind": &"commission_expired",
					"message_fr": "Commande royale expirée · %s" % str(c["title_fr"]),
					"world_pos": Vector2.ZERO,
				})
				changed = true

	if changed:
		sync_royal_depots(sim)
		ensure_available_offers(sim)
		sim.economy_changed.emit()


func _is_commission_complete(c: Dictionary) -> bool:
	var req: Dictionary = c.get("req", {})
	var deliv: Dictionary = c.get("delivered", {})
	if req.is_empty():
		return false
	for k in req:
		if int(deliv.get(StringName(k), 0)) < int(req[k]):
			return false
	return true


func _grant_rewards(sim: SimulationEngine, c: Dictionary) -> void:
	var bonus := float(c.get("prosperity_bonus", 15.0))
	sim.prosperity.trade_prosperity_bonus += bonus
	var rewards := sim.kingdom_focus.rewards(c.get("reward", {}))
	var drop_cell := sim.world_gen.spawn_cell if sim.world_gen != null else Vector2i.ZERO
	var drop_world := Vector2.ZERO
	for b_id in sim.buildings:
		var b: BuildingInstance = sim.buildings[b_id]
		if b.data.id == DataRegistry.BUILDING_ROYAL_DEPOT and not b.is_under_construction:
			drop_cell = b.origin
			drop_world = b.get_world_center()
			break
	if not rewards.is_empty():
		# Deliver rewards physically at the Royal Depot as salvage/crate pickup (or warehouse if full)
		sim.spawn_salvage_pile(drop_cell, rewards)
	_pending_alerts.append({
		"kind": &"commission_complete",
		"message_fr": "Commande royale honorée : %s ! Récompense livrée au Comptoir (+%.0f prospérité)." % [str(c["title_fr"]), bonus],
		"world_pos": drop_world,
	})


func _get_current_era(sim: SimulationEngine) -> int:
	var era := 1
	for tid in sim.unlocked_techs:
		if not bool(sim.unlocked_techs[tid]):
			continue
		var td := sim.registry.get_tech(StringName(tid))
		if td != null and td.era > era:
			era = td.era
	return era


func to_dict() -> Dictionary:
	return {
		"available": _serialize_list(available_commissions),
		"active": _serialize_list(active_commissions),
		"completed": _serialize_list(completed_commissions),
		"total_completed": total_completed,
		"total_expired": total_expired,
		"next_id": _next_id,
	}


func from_dict(d: Dictionary) -> void:
	reset()
	available_commissions = _deserialize_list(d.get("available", []))
	active_commissions = _deserialize_list(d.get("active", []))
	completed_commissions = _deserialize_list(d.get("completed", []))
	total_completed = int(d.get("total_completed", 0))
	total_expired = int(d.get("total_expired", 0))
	_next_id = maxi(1, int(d.get("next_id", 1)))


func _serialize_list(arr: Array[Dictionary]) -> Array:
	var out: Array = []
	for c in arr:
		var req_s: Dictionary = {}
		for k in c.get("req", {}):
			req_s[String(k)] = int(c["req"][k])
		var del_s: Dictionary = {}
		for k in c.get("delivered", {}):
			del_s[String(k)] = int(c["delivered"][k])
		var rew_s: Dictionary = {}
		for k in c.get("reward", {}):
			rew_s[String(k)] = int(c["reward"][k])
		out.append({
			"id": int(c.get("id", 0)),
			"era": int(c.get("era", 1)),
			"title_fr": str(c.get("title_fr", "")),
			"req": req_s,
			"delivered": del_s,
			"reward": rew_s,
			"prosperity_bonus": float(c.get("prosperity_bonus", 15.0)),
			"time_limit": float(c.get("time_limit", 0.0)),
			"time_remaining": float(c.get("time_remaining", 0.0)),
			"status": str(c.get("status", "available")),
		})
	return out


func _deserialize_list(raw: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for entry in (raw as Array):
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = entry
		var req_sn: Dictionary = {}
		for k in d.get("req", {}):
			req_sn[StringName(str(k))] = int(d["req"][k])
		var del_sn: Dictionary = {}
		for k in d.get("delivered", {}):
			del_sn[StringName(str(k))] = int(d["delivered"][k])
		var rew_sn: Dictionary = {}
		for k in d.get("reward", {}):
			rew_sn[StringName(str(k))] = int(d["reward"][k])
		out.append({
			"id": int(d.get("id", 0)),
			"era": int(d.get("era", 1)),
			"title_fr": str(d.get("title_fr", "")),
			"req": req_sn,
			"delivered": del_sn,
			"reward": rew_sn,
			"prosperity_bonus": float(d.get("prosperity_bonus", 15.0)),
			"time_limit": float(d.get("time_limit", 0.0)),
			"time_remaining": float(d.get("time_remaining", 0.0)),
			"status": str(d.get("status", "available")),
		})
	return out

class_name CitizenNeedsSystem
extends RefCounted

## Horizon Anno Antique (A3+) — Citizen Needs, Morale & Housing Satisfaction System.
## Soft-pressure Anno 1800-inspired consumption loop:
## - Operational, road-connected housing draws consumer goods gently from the
##   shared kingdom warehouse pool (strictly respecting protected min_reserves!).
## - Essential needs vs comfort/luxury goods:
##   * Worker Huts require at least one basic food (Dates, Fish, or Bread).
##   * Artisan Houses require Bread and Linen Cloth.
##   * Comfort/luxury goods and civic services grant pure bonus workforce & morale.
## - Satisfying needs grants bonus workforce per house and up to +20% speed
##   (both worker movement and workshop/extractor production).
## - Prolonged unmet essential needs (past grace period, once the city grows beyond
##   its starter hut) trigger a reversible morale penalty up to -15% productivity,
##   world-space house alert badges, and grouped notifications — never punitive
##   starvation or building abandonment.

enum MoodState {
	UNHAPPY = 0,
	NEUTRAL = 1,
	HAPPY = 2,
}

const TIER_NEEDS: Dictionary = {
	&"worker_hut": [
		{"item_id": &"dates", "rate_per_min": 0.50, "bonus_pop": 1, "weight": 0.30, "essential": true, "essential_group": &"basic_food"},
		{"item_id": &"fish", "rate_per_min": 0.50, "bonus_pop": 1, "weight": 0.30, "essential": true, "essential_group": &"basic_food"},
		{"item_id": &"bread", "rate_per_min": 0.60, "bonus_pop": 2, "weight": 0.40, "essential": false, "essential_group": &"basic_food"},
	],
	&"artisan_house": [
		{"item_id": &"bread", "rate_per_min": 0.80, "bonus_pop": 2, "weight": 0.22, "essential": true},
		{"item_id": &"linen_cloth", "rate_per_min": 0.50, "bonus_pop": 3, "weight": 0.24, "essential": true},
		{"item_id": &"ration", "rate_per_min": 0.50, "bonus_pop": 2, "weight": 0.20, "essential": false},
		{"item_id": &"oil", "rate_per_min": 0.40, "bonus_pop": 2, "weight": 0.16, "essential": false},
		{"item_id": &"precious_goods", "rate_per_min": 0.20, "bonus_pop": 3, "weight": 0.18, "essential": false},
	],
	&"noble_villa": [
		{"item_id": &"bread", "rate_per_min": 1.00, "bonus_pop": 2, "weight": 0.16, "essential": true},
		{"item_id": &"linen_cloth", "rate_per_min": 0.70, "bonus_pop": 3, "weight": 0.20, "essential": true},
		{"item_id": &"oil", "rate_per_min": 0.60, "bonus_pop": 3, "weight": 0.20, "essential": false},
		{"item_id": &"papyrus_scroll", "rate_per_min": 0.50, "bonus_pop": 3, "weight": 0.20, "essential": false},
		{"item_id": &"precious_goods", "rate_per_min": 0.35, "bonus_pop": 5, "weight": 0.24, "essential": false},
	],
}

const EVAL_INTERVAL_SEC: float = 3.0
const MAX_PRODUCTIVITY_BONUS: float = 0.20 # Up to +20% worker & crafting speed at 100% satisfaction
const MAX_PRODUCTIVITY_PENALTY: float = 0.15 # Up to -15% worker & crafting speed when essential needs are neglected
const ESSENTIAL_GRACE_SEC: float = 24.0 # Sustained shortage required before penalty & warning badges appear
const MIN_HOUSES_FOR_PENALTY: int = 2 # Starter single hut stays penalty-free during early settlement

const SERVICE_BONUSES: Dictionary = {
	&"city_well": {"worker_pop": 1, "artisan_pop": 1, "noble_pop": 2, "sat": 0.05, "name_fr": "Puits urbain"},
	&"bazaar": {"worker_pop": 2, "artisan_pop": 2, "noble_pop": 3, "sat": 0.08, "name_fr": "Bazar du Nil"},
	&"shrine_maat": {"worker_pop": 1, "artisan_pop": 3, "noble_pop": 5, "sat": 0.10, "name_fr": "Sanctuaire de Maât"},
	&"royal_garden": {"worker_pop": 1, "artisan_pop": 1, "noble_pop": 1, "sat": 0.03, "name_fr": "Jardin royal"},
	&"sphinx_statue": {"worker_pop": 1, "artisan_pop": 1, "noble_pop": 2, "sat": 0.04, "name_fr": "Statue de Sphinx"},
	&"royal_basin": {"worker_pop": 1, "artisan_pop": 2, "noble_pop": 3, "sat": 0.05, "name_fr": "Bassin d'apparat"},
}

var item_satisfaction: Dictionary = {} # StringName -> float [0.0 .. 1.0]
var unmet_essential_timers: Dictionary = {} # StringName (essential key) -> float seconds unmet
var _notified_essentials: Dictionary = {} # StringName (essential key) -> bool
var _consumption_accum: Dictionary = {} # StringName -> float (fractional demand ledger)
var _eval_timer: float = 0.0

var worker_hut_count: int = 0
var artisan_house_count: int = 0
var noble_villa_count: int = 0
var bonus_pop_per_worker_hut: int = 0
var bonus_pop_per_artisan_house: int = 0
var bonus_pop_per_noble_villa: int = 0
var service_bonus_population: int = 0
var total_bonus_population: int = 0
var overall_satisfaction: float = 0.0 # 0.0 .. 1.0
var productivity_penalty: float = 0.0 # 0.0 .. max_penalty_override
var productivity_bonus: float = 0.0 # -max_penalty_override .. +MAX_PRODUCTIVITY_BONUS
var consumption_rate_multiplier: float = 1.0
var max_penalty_override: float = MAX_PRODUCTIVITY_PENALTY
var mood_state: int = MoodState.NEUTRAL
var house_services: Dictionary = {} # int house_building_id -> Array[StringName]
var service_served_houses: Dictionary = {} # int service_building_id -> int count
var _last_demand_per_min: Dictionary = {} # StringName -> float


func reset() -> void:
	item_satisfaction.clear()
	unmet_essential_timers.clear()
	_notified_essentials.clear()
	_consumption_accum.clear()
	_eval_timer = 0.0
	worker_hut_count = 0
	artisan_house_count = 0
	noble_villa_count = 0
	bonus_pop_per_worker_hut = 0
	bonus_pop_per_artisan_house = 0
	bonus_pop_per_noble_villa = 0
	service_bonus_population = 0
	total_bonus_population = 0
	overall_satisfaction = 0.0
	productivity_penalty = 0.0
	productivity_bonus = 0.0
	mood_state = MoodState.NEUTRAL
	house_services.clear()
	service_served_houses.clear()
	_last_demand_per_min.clear()


func tick(sim: SimulationEngine, dt: float) -> void:
	if sim == null or dt <= 0.0:
		return
	_eval_timer += dt
	if _eval_timer < EVAL_INTERVAL_SEC:
		return
	var step := _eval_timer
	_eval_timer = 0.0
	evaluate(sim, step)


func evaluate(sim: SimulationEngine, step_dt: float) -> void:
	var w_cnt := 0
	var a_cnt := 0
	var n_cnt := 0
	for b_id in sim.buildings:
		var b: BuildingInstance = sim.buildings[b_id]
		if b.is_under_construction or b.is_paused or not b.road_connected:
			continue
		if b.data.id == DataRegistry.BUILDING_WORKER_HUT:
			w_cnt += 1
		elif b.data.id == DataRegistry.BUILDING_ARTISAN_HOUSE:
			a_cnt += 1
		elif b.data.id == DataRegistry.BUILDING_NOBLE_VILLA:
			n_cnt += 1
	worker_hut_count = w_cnt
	artisan_house_count = a_cnt
	noble_villa_count = n_cnt

	if w_cnt == 0 and a_cnt == 0 and n_cnt == 0:
		bonus_pop_per_worker_hut = 0
		bonus_pop_per_artisan_house = 0
		bonus_pop_per_noble_villa = 0
		service_bonus_population = 0
		total_bonus_population = 0
		overall_satisfaction = 0.0
		productivity_penalty = 0.0
		productivity_bonus = 0.0
		mood_state = MoodState.NEUTRAL
		unmet_essential_timers.clear()
		_resolve_all_essential_notifications(sim)
		house_services.clear()
		service_served_houses.clear()
		_last_demand_per_min.clear()
		return

	# Aggregate demand per consumer good across all active houses.
	var demand_per_min: Dictionary = {} # StringName -> float
	var rate_mult := clampf(consumption_rate_multiplier, 0.5, 2.0)
	if w_cnt > 0:
		for nd: Dictionary in TIER_NEEDS[&"worker_hut"]:
			var iid: StringName = nd["item_id"]
			demand_per_min[iid] = float(demand_per_min.get(iid, 0.0)) + float(w_cnt) * float(nd["rate_per_min"]) * rate_mult
	if a_cnt > 0:
		for nd: Dictionary in TIER_NEEDS[&"artisan_house"]:
			var iid: StringName = nd["item_id"]
			demand_per_min[iid] = float(demand_per_min.get(iid, 0.0)) + float(a_cnt) * float(nd["rate_per_min"]) * rate_mult
	if n_cnt > 0:
		for nd: Dictionary in TIER_NEEDS[&"noble_villa"]:
			var iid: StringName = nd["item_id"]
			demand_per_min[iid] = float(demand_per_min.get(iid, 0.0)) + float(n_cnt) * float(nd["rate_per_min"]) * rate_mult
	_last_demand_per_min = demand_per_min

	var any_consumed := false
	for iid_key in demand_per_min:
		var iid := StringName(iid_key)
		var dpm := float(demand_per_min[iid_key])
		var step_demand := dpm * (step_dt / 60.0)
		var avail_export := _get_shared_exportable(sim, iid)

		var prev_sat := float(item_satisfaction.get(iid, 0.0))
		if avail_export > 0:
			var acc := float(_consumption_accum.get(iid, 0.0)) + step_demand
			var whole := int(floor(acc))
			if whole > 0:
				var take := mini(whole, avail_export)
				if take > 0:
					_consume_from_shared_pool(sim, iid, take)
					acc -= float(take)
					any_consumed = true
			_consumption_accum[iid] = acc
			# Smooth fast climb to 1.0 when warehouse has supply
			item_satisfaction[iid] = clampf(prev_sat + step_dt * 0.35, 0.0, 1.0)
		else:
			# Gentle non-flickering decay (~16s buffer) when supply runs dry
			item_satisfaction[iid] = clampf(prev_sat - step_dt * 0.06, 0.0, 1.0)
			_consumption_accum[iid] = minf(float(_consumption_accum.get(iid, 0.0)), 0.99)

	refresh_service_coverage(sim)
	_update_essential_timers_and_notifications(sim, step_dt)
	_recompute_bonuses(sim)
	if any_consumed:
		BuildingInstance.storage_mutation_version += 1
		sim.economy_changed.emit()


## Anno 1800 road-BFS: returns all connected road cells within max_dist road steps of a building footprint.
static func compute_service_road_cells(grid: WorldGrid, origin: Vector2i, footprint: Vector2i, max_dist: int) -> Dictionary:
	var dist_map: Dictionary = {} # Vector2i -> int
	if grid == null or max_dist <= 0:
		return dist_map
	var queue: Array[Vector2i] = []
	for dy in range(footprint.y):
		for dx in range(footprint.x):
			var bc := origin + Vector2i(dx, dy)
			for d in WorldGrid.CARDINAL_DIRS:
				var nb := bc + d
				if not grid.is_in_bounds(nb) or dist_map.has(nb):
					continue
				if grid.has_road(nb):
					dist_map[nb] = 1
					queue.append(nb)
	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		var cur_d := int(dist_map[cur])
		if cur_d >= max_dist:
			continue
		for d in WorldGrid.CARDINAL_DIRS:
			var nb := cur + d
			if not grid.is_in_bounds(nb) or dist_map.has(nb):
				continue
			if grid.has_road(nb):
				dist_map[nb] = cur_d + 1
				queue.append(nb)
	return dist_map


func refresh_service_coverage(sim: SimulationEngine) -> void:
	house_services.clear()
	service_served_houses.clear()
	if sim == null or sim.grid == null:
		return
	var houses: Array[BuildingInstance] = []
	var services: Array[BuildingInstance] = []
	for b_id in sim.buildings:
		var b: BuildingInstance = sim.buildings[b_id]
		if b.is_under_construction or b.is_paused or not b.road_connected:
			continue
		if b.data.service_radius > 0:
			services.append(b)
		elif b.data.id == DataRegistry.BUILDING_WORKER_HUT or b.data.id == DataRegistry.BUILDING_ARTISAN_HOUSE or b.data.id == DataRegistry.BUILDING_NOBLE_VILLA:
			houses.append(b)
	for srv in services:
		var road_cells := compute_service_road_cells(sim.grid, srv.origin, srv.data.footprint, srv.data.service_radius)
		var served := 0
		for h in houses:
			var covered := false
			for hc in h.occupied_cells:
				for d in WorldGrid.CARDINAL_DIRS:
					if road_cells.has(hc + d):
						covered = true
						break
				if covered:
					break
			if covered:
				served += 1
				var list: Array = house_services.get(h.id, [])
				if not list.has(srv.data.id):
					list.append(srv.data.id)
					house_services[h.id] = list
		service_served_houses[srv.id] = served


func get_house_service_bonus_pop(b: BuildingInstance) -> int:
	if b == null or b.is_paused or not b.road_connected:
		return 0
	var list: Array = house_services.get(b.id, [])
	var bonus := 0
	var is_noble := (b.data.id == DataRegistry.BUILDING_NOBLE_VILLA)
	var is_artisan := (b.data.id == DataRegistry.BUILDING_ARTISAN_HOUSE)
	for sid in list:
		var def: Dictionary = SERVICE_BONUSES.get(StringName(sid), {})
		var key := "noble_pop" if is_noble else ("artisan_pop" if is_artisan else "worker_pop")
		bonus += int(def.get(key, 0))
	return bonus


func get_house_covered_services(house_id: int) -> Array:
	return house_services.get(house_id, [])


func get_service_served_count(service_id: int) -> int:
	return int(service_served_houses.get(service_id, 0))


func get_citizen_demand_per_min(item_id: StringName) -> float:
	return float(_last_demand_per_min.get(item_id, 0.0))


## Anno 1800-style theoretical production vs industrial + citizen demand breakdown (/min).
static func get_item_balance_summary(sim: SimulationEngine, item_id: StringName) -> Dictionary:
	var prod_pm := 0.0
	var ind_pm := 0.0
	var prod_buildings := 0
	var cons_buildings := 0
	if sim != null:
		for b_id in sim.buildings:
			var b: BuildingInstance = sim.buildings[b_id]
			if b.is_under_construction or b.is_paused:
				continue
			var ct := b.get_active_craft_time()
			if ct <= 0.0:
				continue
			var outs := b.get_active_outputs()
			if outs.has(item_id):
				prod_pm += float(int(outs[item_id])) * (60.0 / ct)
				prod_buildings += 1
			var ins := b.get_active_inputs()
			if ins.has(item_id):
				ind_pm += float(int(ins[item_id])) * (60.0 / ct)
				cons_buildings += 1
	var cit_pm := sim.citizen_needs.get_citizen_demand_per_min(item_id) if (sim != null and sim.citizen_needs != null) else 0.0
	var tot_dem := ind_pm + cit_pm
	return {
		"prod_per_min": prod_pm,
		"ind_demand_per_min": ind_pm,
		"citizen_demand_per_min": cit_pm,
		"total_demand_per_min": tot_dem,
		"net_per_min": prod_pm - tot_dem,
		"prod_buildings": prod_buildings,
		"cons_buildings": cons_buildings,
	}


func _get_shared_exportable(sim: SimulationEngine, item_id: StringName) -> int:
	if sim.get_shared_warehouse_count() <= 0:
		return 0
	var stored := int(sim.shared_warehouse_pool.get(item_id, 0))
	if stored <= 0:
		return 0
	var reserved := sim._get_shared_min_reserve(item_id)
	return maxi(0, stored - reserved)


func _consume_from_shared_pool(sim: SimulationEngine, item_id: StringName, amount: int) -> void:
	if amount <= 0:
		return
	var cur := int(sim.shared_warehouse_pool.get(item_id, 0))
	var nxt := maxi(0, cur - amount)
	if nxt <= 0:
		sim.shared_warehouse_pool.erase(item_id)
	else:
		sim.shared_warehouse_pool[item_id] = nxt
	if sim.stats != null:
		sim.stats.record_consumed(item_id, amount)


func _recompute_bonuses(sim: SimulationEngine = null) -> void:
	var w_bonus := 0
	var w_sat := 0.0
	for nd: Dictionary in TIER_NEEDS[&"worker_hut"]:
		var sat := float(item_satisfaction.get(nd["item_id"], 0.0))
		w_sat += sat * float(nd["weight"])
		if sat >= 0.5:
			w_bonus += int(nd["bonus_pop"])

	var a_bonus := 0
	var a_sat := 0.0
	for nd: Dictionary in TIER_NEEDS[&"artisan_house"]:
		var sat := float(item_satisfaction.get(nd["item_id"], 0.0))
		a_sat += sat * float(nd["weight"])
		if sat >= 0.5:
			a_bonus += int(nd["bonus_pop"])

	var n_bonus := 0
	var n_sat := 0.0
	for nd: Dictionary in TIER_NEEDS[&"noble_villa"]:
		var sat := float(item_satisfaction.get(nd["item_id"], 0.0))
		n_sat += sat * float(nd["weight"])
		if sat >= 0.5:
			n_bonus += int(nd["bonus_pop"])

	var srv_pop := 0
	var srv_sat_sum := 0.0
	var srv_house_cnt := 0
	if sim != null:
		for h_id in house_services:
			var h: BuildingInstance = sim.buildings.get(h_id, null)
			if h == null:
				continue
			srv_pop += get_house_service_bonus_pop(h)
			for sid in house_services[h_id]:
				var def: Dictionary = SERVICE_BONUSES.get(StringName(sid), {})
				srv_sat_sum += float(def.get("sat", 0.0))
			srv_house_cnt += 1

	bonus_pop_per_worker_hut = w_bonus
	bonus_pop_per_artisan_house = a_bonus
	bonus_pop_per_noble_villa = n_bonus
	total_bonus_population = worker_hut_count * w_bonus + artisan_house_count * a_bonus + noble_villa_count * n_bonus + srv_pop
	service_bonus_population = srv_pop

	var total_weight := float(worker_hut_count) + float(artisan_house_count) * 2.0 + float(noble_villa_count) * 3.0
	var mon_sat := sim.get_monument_satisfaction_bonus() if sim != null else 0.0
	if total_weight > 0.0:
		var base_sat := (float(worker_hut_count) * w_sat + float(artisan_house_count) * 2.0 * a_sat + float(noble_villa_count) * 3.0 * n_sat) / total_weight
		var avg_srv_sat := srv_sat_sum / float(maxi(1, worker_hut_count + artisan_house_count + noble_villa_count))
		overall_satisfaction = clampf(base_sat + avg_srv_sat + mon_sat, 0.0, 1.0)
	else:
		overall_satisfaction = clampf(mon_sat, 0.0, 1.0)

	# Compute soft-pressure morale penalty when essential needs are critically unmet past grace period.
	var max_pen := clampf(max_penalty_override, 0.0, 0.25)
	productivity_penalty = 0.0
	if max_pen > 0.001 and is_penalty_eligible() and total_weight > 0.0:
		var shortage_weight := 0.0
		if worker_hut_count > 0 and is_essential_critically_unmet(&"worker_basic_food"):
			shortage_weight += float(worker_hut_count)
		if artisan_house_count > 0 or noble_villa_count > 0:
			var a_miss := 0.0
			if is_essential_critically_unmet(&"artisan_bread"):
				a_miss += 0.5
			if is_essential_critically_unmet(&"artisan_linen_cloth"):
				a_miss += 0.5
			shortage_weight += (float(artisan_house_count) * 2.0 + float(noble_villa_count) * 3.0) * a_miss
		var shortage_ratio := clampf(shortage_weight / total_weight, 0.0, 1.0)
		productivity_penalty = shortage_ratio * max_pen

	var raw_bonus := overall_satisfaction * MAX_PRODUCTIVITY_BONUS
	productivity_bonus = clampf(raw_bonus - productivity_penalty, -max_pen, MAX_PRODUCTIVITY_BONUS)

	if productivity_penalty > 0.001:
		mood_state = MoodState.UNHAPPY
	elif overall_satisfaction >= 0.60:
		mood_state = MoodState.HAPPY
	else:
		mood_state = MoodState.NEUTRAL


func is_penalty_eligible() -> bool:
	if max_penalty_override <= 0.001:
		return false
	return (worker_hut_count + artisan_house_count + noble_villa_count) >= MIN_HOUSES_FOR_PENALTY or artisan_house_count > 0 or noble_villa_count > 0


func is_worker_basic_food_met() -> bool:
	return float(item_satisfaction.get(&"dates", 0.0)) >= 0.5 \
		or float(item_satisfaction.get(&"fish", 0.0)) >= 0.5 \
		or float(item_satisfaction.get(&"bread", 0.0)) >= 0.5


func is_essential_critically_unmet(essential_key: StringName) -> bool:
	if not is_penalty_eligible():
		return false
	return float(unmet_essential_timers.get(essential_key, 0.0)) >= ESSENTIAL_GRACE_SEC


func _resolve_all_essential_notifications(sim: SimulationEngine) -> void:
	if sim == null or sim.notifications == null:
		_notified_essentials.clear()
		return
	for k in _notified_essentials.keys():
		sim.notifications.resolve_group(StringName("citizen_need_" + String(k)))
	_notified_essentials.clear()


func _find_first_house_world_pos(sim: SimulationEngine, building_id: StringName) -> Vector2:
	if sim == null:
		return Vector2.ZERO
	for b_id in sim.buildings:
		var b: BuildingInstance = sim.buildings[b_id]
		if not b.is_under_construction and not b.is_paused and b.road_connected and b.data.id == building_id:
			return b.get_world_center()
	return sim.get_starting_spawn_world_pos()


func _update_essential_timers_and_notifications(sim: SimulationEngine, step_dt: float) -> void:
	if not is_penalty_eligible():
		unmet_essential_timers.clear()
		_resolve_all_essential_notifications(sim)
		return

	var checks: Array[Dictionary] = []
	if worker_hut_count > 0:
		checks.append({
			"key": &"worker_basic_food",
			"met": is_worker_basic_food_met(),
			"building_id": DataRegistry.BUILDING_WORKER_HUT,
			"msg": "Citoyens affamés : aucune nourriture (Dattes, Poisson ou Pain) en entrepôt — productivité en baisse.",
		})
	else:
		unmet_essential_timers.erase(&"worker_basic_food")
		if _notified_essentials.has(&"worker_basic_food"):
			if sim != null and sim.notifications != null:
				sim.notifications.resolve_group(&"citizen_need_worker_basic_food")
			_notified_essentials.erase(&"worker_basic_food")

	if artisan_house_count > 0 or noble_villa_count > 0:
		var elite_bid := DataRegistry.BUILDING_NOBLE_VILLA if noble_villa_count > 0 else DataRegistry.BUILDING_ARTISAN_HOUSE
		checks.append({
			"key": &"artisan_bread",
			"met": float(item_satisfaction.get(&"bread", 0.0)) >= 0.5,
			"building_id": elite_bid,
			"msg": "Artisans & Nobles en pénurie de Pain : moral et productivité en baisse.",
		})
		checks.append({
			"key": &"artisan_linen_cloth",
			"met": float(item_satisfaction.get(&"linen_cloth", 0.0)) >= 0.5,
			"building_id": elite_bid,
			"msg": "Artisans & Nobles en pénurie de Tissu de lin : moral et productivité en baisse.",
		})
	else:
		for ak in [&"artisan_bread", &"artisan_linen_cloth"]:
			unmet_essential_timers.erase(ak)
			if _notified_essentials.has(ak):
				if sim != null and sim.notifications != null:
					sim.notifications.resolve_group(StringName("citizen_need_" + String(ak)))
				_notified_essentials.erase(ak)

	for chk in checks:
		var k: StringName = chk["key"]
		var is_met := bool(chk["met"])
		if is_met:
			unmet_essential_timers.erase(k)
			if _notified_essentials.has(k):
				if sim != null and sim.notifications != null:
					sim.notifications.resolve_group(StringName("citizen_need_" + String(k)))
				_notified_essentials.erase(k)
		else:
			var next_t := minf(float(unmet_essential_timers.get(k, 0.0)) + step_dt, ESSENTIAL_GRACE_SEC + 60.0)
			unmet_essential_timers[k] = next_t
			if next_t >= ESSENTIAL_GRACE_SEC and not _notified_essentials.has(k):
				_notified_essentials[k] = true
				if sim != null and sim.notifications != null:
					var pos := _find_first_house_world_pos(sim, chk["building_id"])
					sim.notifications.push(
						StringName("citizen_need_" + String(k)),
						str(chk["msg"]),
						NotificationManager.Severity.WARNING,
						pos,
						sim.sim_time
					)


func get_house_missing_essential_items(building_id: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	if not is_penalty_eligible():
		return out
	if building_id == DataRegistry.BUILDING_WORKER_HUT:
		if worker_hut_count > 0 and is_essential_critically_unmet(&"worker_basic_food"):
			out.append(&"dates")
	elif building_id == DataRegistry.BUILDING_ARTISAN_HOUSE or building_id == DataRegistry.BUILDING_NOBLE_VILLA:
		if artisan_house_count > 0 or noble_villa_count > 0:
			if is_essential_critically_unmet(&"artisan_bread"):
				out.append(&"bread")
			if is_essential_critically_unmet(&"artisan_linen_cloth"):
				out.append(&"linen_cloth")
	return out


func get_active_unmet_essential_summary() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not is_penalty_eligible():
		return out
	if worker_hut_count > 0 and is_essential_critically_unmet(&"worker_basic_food"):
		out.append({
			"key": &"worker_basic_food",
			"building_id": DataRegistry.BUILDING_WORKER_HUT,
			"title_fr": "Maisons d'ouvriers sans nourriture de base",
			"detail_fr": "Approvisionnez vos entrepôts en Dattes, Poisson ou Pain pour lever le malus de productivité.",
		})
	if artisan_house_count > 0 and is_essential_critically_unmet(&"artisan_bread"):
		out.append({
			"key": &"artisan_bread",
			"building_id": DataRegistry.BUILDING_ARTISAN_HOUSE,
			"title_fr": "Demeures d'artisans en pénurie de Pain",
			"detail_fr": "Les artisans exigent du Pain ; la productivité du royaume est réduite.",
		})
	if artisan_house_count > 0 and is_essential_critically_unmet(&"artisan_linen_cloth"):
		out.append({
			"key": &"artisan_linen_cloth",
			"building_id": DataRegistry.BUILDING_ARTISAN_HOUSE,
			"title_fr": "Demeures d'artisans en pénurie de Tissu de lin",
			"detail_fr": "Les artisans exigent du Tissu de lin ; la productivité du royaume est réduite.",
		})
	return out


func get_house_bonus_pop(building_id: StringName) -> int:
	if building_id == DataRegistry.BUILDING_WORKER_HUT:
		return bonus_pop_per_worker_hut
	if building_id == DataRegistry.BUILDING_ARTISAN_HOUSE:
		return bonus_pop_per_artisan_house
	if building_id == DataRegistry.BUILDING_NOBLE_VILLA:
		return bonus_pop_per_noble_villa
	return 0


func get_house_needs_snapshot(building_id: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not TIER_NEEDS.has(building_id):
		return out
	var worker_food_critical := (building_id == DataRegistry.BUILDING_WORKER_HUT and is_essential_critically_unmet(&"worker_basic_food"))
	for nd: Dictionary in TIER_NEEDS[building_id]:
		var iid: StringName = nd["item_id"]
		var sat := float(item_satisfaction.get(iid, 0.0))
		var is_ess := bool(nd.get("essential", false))
		var is_crit := false
		if building_id == DataRegistry.BUILDING_WORKER_HUT:
			is_crit = worker_food_critical and is_ess
		elif building_id == DataRegistry.BUILDING_ARTISAN_HOUSE or building_id == DataRegistry.BUILDING_NOBLE_VILLA:
			if iid == &"bread":
				is_crit = is_essential_critically_unmet(&"artisan_bread")
			elif iid == &"linen_cloth":
				is_crit = is_essential_critically_unmet(&"artisan_linen_cloth")
		out.append({
			"item_id": iid,
			"rate_per_min": float(nd["rate_per_min"]),
			"bonus_pop": int(nd["bonus_pop"]),
			"satisfaction": sat,
			"met": sat >= 0.5,
			"essential": is_ess,
			"critical": is_crit,
		})
	return out


func to_dict() -> Dictionary:
	var sat_d: Dictionary = {}
	for k in item_satisfaction:
		var v := float(item_satisfaction[k])
		if v > 0.001:
			sat_d[String(k)] = snappedf(v, 0.001)
	var tim_d: Dictionary = {}
	for k in unmet_essential_timers:
		var tv := float(unmet_essential_timers[k])
		if tv > 0.001:
			tim_d[String(k)] = snappedf(tv, 0.01)
	return {
		"item_satisfaction": sat_d,
		"unmet_essential_timers": tim_d,
	}


func from_dict(d: Dictionary) -> void:
	reset()
	var sat_d: Dictionary = d.get("item_satisfaction", {})
	for k in sat_d:
		item_satisfaction[StringName(str(k))] = clampf(float(sat_d[k]), 0.0, 1.0)
	var tim_d: Dictionary = d.get("unmet_essential_timers", {})
	for k in tim_d:
		unmet_essential_timers[StringName(str(k))] = maxf(0.0, float(tim_d[k]))
	_recompute_bonuses()

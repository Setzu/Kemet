class_name StatisticsTracker
extends RefCounted

## Tracks global economic time-series (1m / 5m / 15m), per-item production/consumption/transport
## rates, storage capacities, and road traffic density for industrial analysis.

const SAMPLE_INTERVAL_SEC: float = 5.0
const MAX_SAMPLES_15M: int = 180 # 180 * 5s = 15 minutes
const WINDOW_SAMPLES_1M: int = 12
const WINDOW_SAMPLES_5M: int = 60
const WINDOW_SAMPLES_15M: int = 180

var _sample_accum: float = 0.0
var _bucket_produced: Dictionary = {} # StringName -> int (current 5s bucket)
var _bucket_consumed: Dictionary = {} # StringName -> int (current 5s bucket)
var _bucket_transported: Dictionary = {} # StringName -> int (current 5s bucket)

# Ring-like arrays of Dictionaries: { "time": float, "prod": {id->int}, "cons": {id->int}, "trans": {id->int}, "stock": {id->int} }
var history: Array[Dictionary] = []

# Smoothed road traffic heatmap (Vector2i -> float) for InfoOverlay.TRAFFIC_DENSITY
var road_traffic: Dictionary = {}


func reset() -> void:
	_sample_accum = 0.0
	_bucket_produced.clear()
	_bucket_consumed.clear()
	_bucket_transported.clear()
	history.clear()
	road_traffic.clear()


func record_produced(item_id: StringName, amount: int) -> void:
	if amount > 0:
		_bucket_produced[item_id] = int(_bucket_produced.get(item_id, 0)) + amount


func record_consumed(item_id: StringName, amount: int) -> void:
	if amount > 0:
		_bucket_consumed[item_id] = int(_bucket_consumed.get(item_id, 0)) + amount


func record_transported(item_id: StringName, amount: int) -> void:
	if amount > 0:
		_bucket_transported[item_id] = int(_bucket_transported.get(item_id, 0)) + amount


func record_road_traversal(cell: Vector2i, weight: float = 1.0) -> void:
	road_traffic[cell] = minf(20.0, float(road_traffic.get(cell, 0.0)) + weight)


func tick(step_dt: float, sim: SimulationEngine) -> void:
	_sample_accum += step_dt
	if _sample_accum < SAMPLE_INTERVAL_SEC:
		return
	_sample_accum -= SAMPLE_INTERVAL_SEC

	# Decay traffic heatmap gently each 5s
	var to_erase: Array[Vector2i] = []
	for c in road_traffic:
		var nv := float(road_traffic[c]) * 0.72
		if nv < 0.05:
			to_erase.append(c)
		else:
			road_traffic[c] = nv
	for c in to_erase:
		road_traffic.erase(c)

	var stock_snap: Dictionary = {}
	for iid in sim.registry.get_all_item_ids():
		stock_snap[iid] = sim.get_global_stock(iid)

	history.append({
		"time": sim.sim_time,
		"prod": _bucket_produced.duplicate(),
		"cons": _bucket_consumed.duplicate(),
		"trans": _bucket_transported.duplicate(),
		"stock": stock_snap,
	})
	if history.size() > MAX_SAMPLES_15M:
		history.remove_at(0)

	_bucket_produced.clear()
	_bucket_consumed.clear()
	_bucket_transported.clear()


func get_item_summary(sim: SimulationEngine, item_id: StringName, period_samples: int = WINDOW_SAMPLES_1M) -> Dictionary:
	var n := mini(period_samples, history.size())
	var prod_sum := int(_bucket_produced.get(item_id, 0))
	var cons_sum := int(_bucket_consumed.get(item_id, 0))
	var trans_sum := int(_bucket_transported.get(item_id, 0))

	var start_idx := history.size() - n
	for i in range(start_idx, history.size()):
		var h: Dictionary = history[i]
		prod_sum += int((h["prod"] as Dictionary).get(item_id, 0))
		cons_sum += int((h["cons"] as Dictionary).get(item_id, 0))
		trans_sum += int((h["trans"] as Dictionary).get(item_id, 0))

	var elapsed_sec := maxf(SAMPLE_INTERVAL_SEC, float(n) * SAMPLE_INTERVAL_SEC + _sample_accum)
	var per_min_factor := 60.0 / elapsed_sec

	var in_transit := 0
	for w_id in sim.workers:
		var w: WorkerAgent = sim.workers[w_id]
		if not w.is_builder() and w.is_carrying_to_target() and w.carried_resource_id == item_id:
			in_transit += maxi(1, w.carried_amount)

	var storage_cap := 0
	var shared_cap := 0
	for b_id in sim.buildings:
		var b: BuildingInstance = sim.buildings[b_id]
		if b.data.category == BuildingData.Category.STORAGE and not b.is_under_construction and not b.is_paused:
			if b.logistics.is_item_allowed_in_warehouse(item_id):
				var cap := b.logistics.get_warehouse_max_for_item(item_id, b.get_effective_storage_capacity())
				if b.is_shared_warehouse():
					shared_cap = maxi(shared_cap, cap)
				else:
					storage_cap += cap
	storage_cap += shared_cap

	var prod_pm := float(prod_sum) * per_min_factor
	var cons_pm := float(cons_sum) * per_min_factor
	return {
		"item_id": item_id,
		"produced_per_min": prod_pm,
		"consumed_per_min": cons_pm,
		"net_per_min": prod_pm - cons_pm,
		"transported_per_min": float(trans_sum) * per_min_factor,
		"in_transit": in_transit,
		"stock": sim.get_global_stock(item_id),
		"storage_capacity": storage_cap,
	}


func get_item_history_series(item_id: StringName, period_samples: int = WINDOW_SAMPLES_5M) -> Dictionary:
	var n := mini(period_samples, history.size())
	var start_idx := history.size() - n
	var prod_arr: PackedFloat32Array = PackedFloat32Array()
	var cons_arr: PackedFloat32Array = PackedFloat32Array()
	var stock_arr: PackedFloat32Array = PackedFloat32Array()
	var factor := 60.0 / SAMPLE_INTERVAL_SEC
	for i in range(start_idx, history.size()):
		var h: Dictionary = history[i]
		prod_arr.append(float(int((h["prod"] as Dictionary).get(item_id, 0))) * factor)
		cons_arr.append(float(int((h["cons"] as Dictionary).get(item_id, 0))) * factor)
		stock_arr.append(float(int((h["stock"] as Dictionary).get(item_id, 0))))
	return {
		"prod_per_min": prod_arr,
		"cons_per_min": cons_arr,
		"stock": stock_arr,
	}


static func get_building_stats(b: BuildingInstance, sim: SimulationEngine) -> Dictionary:
	var speed_mult := sim.get_building_production_speed_multiplier(b)
	var theo_pm := 0.0
	for key in b.data.output_items:
		theo_pm += b.data.get_nominal_output_per_min(StringName(key), speed_mult)
	var actual_pm := b.get_throughput_per_minute(sim.sim_time)
	var tracked := maxf(b.time_tracked_sec, 0.001)
	var activity_ratio := clampf(b.time_working_sec / tracked, 0.0, 1.0)
	var starved_ratio := clampf(b.time_starved_sec / tracked, 0.0, 1.0)
	var blocked_ratio := clampf(b.time_blocked_sec / tracked, 0.0, 1.0)
	var log_eff := clampf(1.0 - (starved_ratio + blocked_ratio), 0.0, 1.0)
	return {
		"theoretical_per_min": theo_pm,
		"actual_per_min": actual_pm,
		"activity_ratio": activity_ratio,
		"starved_ratio": starved_ratio,
		"blocked_ratio": blocked_ratio,
		"logistics_efficiency": log_eff,
		"active_transports": sim._count_workers_for_home(b.id) + sim._count_workers_heading_to(b.id),
	}

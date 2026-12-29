class_name SimulationIndex
extends RefCounted

## Data-oriented real-time indices for SimulationEngine.
## Eliminates per-tick O(B log B) sorts, O(B^2) consumer scans, O(B * W) worker counts,
## and repeated O(B) stock/population/tech-bonus traversals.

var priority_ordered_ids: Array[int] = []
var consumers_by_item: Dictionary = {} # StringName -> Array[int] (non-storage accepting buildings)
var storage_ids: Array[int] = []
var consumers_by_comp_item: Dictionary = {} # int comp_id -> Dictionary[StringName -> Array[int]]
var storage_by_comp: Dictionary = {} # int comp_id -> Array[int]
var active_construction_ids: Array[int] = []

# Per-tick O(W) worker count indices
var workers_by_home: Dictionary = {} # int -> int
var workers_heading_to: Dictionary = {} # int -> int
var builders_by_site: Dictionary = {} # int -> int

# Cached economy & population aggregates
var active_homes := 0
var housing_population: int = 0
var assigned_workforce: int = 0
var total_worker_demand: int = 0
var building_counts_by_type: Dictionary = {} # StringName -> int
var warehouse_stock_by_item: Dictionary = {} # StringName -> int
var output_stock_by_item: Dictionary = {} # StringName -> int

# Cached extractor deposit reachability (invalidated only on deposit depletion / building mutation)
var extractor_has_deposit: Dictionary = {} # int -> bool

# Cached tech bonuses (invalidated only when unlocked_techs changes)
var tech_speed_bonus: float = 0.0
var workshop_storage_mult: float = 1.0
var extractor_speed_mult: float = 1.0
var production_bonus_by_id := {}
var processor_speed_mult: float = 1.0
var load_time_mult: float = 1.0
var ration_bonus_upgrade: float = 0.0
var carts_unlocked: bool = false
var tier2_unlocked: bool = false
var remote_planning_unlocked: bool = false

var _priority_dirty: bool = true
var _consumers_dirty: bool = true
var _pop_dirty: bool = true
var _stock_dirty: bool = true
var _tech_dirty: bool = true
var _worker_counts_dirty: bool = true
var _cached_storage_version: int = -1
var _cached_tech_count: int = -1
var _cached_worker_count: int = -1
var _cached_road_version: int = -1


func invalidate_all() -> void:
	_priority_dirty = true
	_consumers_dirty = true
	_pop_dirty = true
	_stock_dirty = true
	_tech_dirty = true
	_worker_counts_dirty = true
	extractor_has_deposit.clear()


func mark_buildings_changed() -> void:
	_priority_dirty = true
	_consumers_dirty = true
	_pop_dirty = true
	_stock_dirty = true


func mark_priority_changed() -> void:
	_priority_dirty = true


func mark_consumers_changed() -> void:
	_consumers_dirty = true


func mark_economy_dirty() -> void:
	_pop_dirty = true
	_stock_dirty = true


func mark_tech_changed() -> void:
	_tech_dirty = true


func mark_workers_dirty() -> void:
	_worker_counts_dirty = true


func invalidate_deposit_cache() -> void:
	extractor_has_deposit.clear()


func ensure_priority_order(buildings: Dictionary) -> Array[int]:
	if not _priority_dirty:
		return priority_ordered_ids
	_priority_dirty = false
	priority_ordered_ids.clear()
	active_construction_ids.clear()
	for b_id in buildings:
		var bid := int(b_id)
		priority_ordered_ids.append(bid)
	priority_ordered_ids.sort_custom(func(a: int, b_i: int) -> bool:
		var ba: BuildingInstance = buildings[a]
		var bb: BuildingInstance = buildings[b_i]
		if ba.priority != bb.priority:
			return ba.priority > bb.priority
		return a < b_i
	)
	for bid in priority_ordered_ids:
		var b: BuildingInstance = buildings[bid]
		if (b.is_under_construction or b.is_upgrading) and not b.is_paused:
			active_construction_ids.append(bid)
	return priority_ordered_ids


func ensure_consumers(buildings: Dictionary, road_network: RoadNetwork = null) -> void:
	var rv := road_network.cache_version if road_network != null else -1
	if not _consumers_dirty and _cached_road_version == rv:
		return
	_consumers_dirty = false
	_cached_road_version = rv
	consumers_by_item.clear()
	storage_ids.clear()
	consumers_by_comp_item.clear()
	storage_by_comp.clear()
	active_construction_ids.clear()

	for b_id in buildings:
		var b: BuildingInstance = buildings[b_id]
		if b.is_paused:
			continue
		if b.is_under_construction:
			active_construction_ids.append(b.id)
			if b.road_connected and not b.is_construction_funded():
				var site_comps: Array[int] = road_network.get_building_components(b) if road_network != null else ([] as Array[int])
				for key in b.construction_cost:
					var iid := StringName(key)
					if b.get_construction_delivered(iid) < int(b.construction_cost[key]):
						_add_consumer(iid, b.id, site_comps)
			continue
		var comps: Array[int] = road_network.get_building_components(b) if (road_network != null and b.road_connected) else ([] as Array[int])
		# Research and storage have dedicated branches below. Index upgrades first.
		if b.is_upgrading:
			active_construction_ids.append(b.id)
			if b.road_connected and not b.is_upgrade_funded():
				for key in b.upgrade_cost:
					var iid := StringName(key)
					if b.get_upgrade_delivered(iid) < int(b.upgrade_cost[key]):
						_add_consumer(iid, b.id, comps)
		if b.data.category == BuildingData.Category.STORAGE:
			storage_ids.append(b.id)
			for cid in comps:
				if not storage_by_comp.has(cid):
					storage_by_comp[cid] = [b.id] as Array[int]
				else:
					(storage_by_comp[cid] as Array[int]).append(b.id)
			continue
		if b.data.category == BuildingData.Category.MONUMENT:
			if not b.is_monument_complete():
				var reqs := b.get_current_tier_requirements()
				for key in reqs:
					var iid := StringName(key)
					if b.get_delivered_count(iid) < int(reqs[key]):
						_add_consumer(iid, b.id, comps)
			continue
		if b.data.category == BuildingData.Category.EXPLORATION:
			if not b.survey_completed:
				for key in b.survey_requirements:
					_add_consumer(StringName(key), b.id, comps)
			continue
		if b.data.category == BuildingData.Category.RESEARCH:
			for key in b.research_requirements:
				if int(b.research_requirements[key]) > 0:
					_add_consumer(StringName(key), b.id, comps)
			continue
		for key in b.get_active_inputs():
			if not (b.is_upgrading and b.is_upgrade_funded()):
				_add_consumer(StringName(key), b.id, comps)


func _add_consumer(item_id: StringName, building_id: int, comps: Array[int]) -> void:
	if not consumers_by_item.has(item_id):
		var arr: Array[int] = [building_id]
		consumers_by_item[item_id] = arr
	else:
		(consumers_by_item[item_id] as Array[int]).append(building_id)
	for cid in comps:
		if not consumers_by_comp_item.has(cid):
			consumers_by_comp_item[cid] = {item_id: [building_id] as Array[int]}
		else:
			var by_item: Dictionary = consumers_by_comp_item[cid]
			if not by_item.has(item_id):
				by_item[item_id] = [building_id] as Array[int]
			else:
				(by_item[item_id] as Array[int]).append(building_id)


func get_reachable_consumers_for_item(buildings: Dictionary, road_network: RoadNetwork, source_b: BuildingInstance, item_id: StringName) -> Array[int]:
	ensure_consumers(buildings, road_network)
	var comps := road_network.get_building_components(source_b)
	if comps.is_empty():
		return [] as Array[int]
	if comps.size() == 1:
		var cid := comps[0]
		if consumers_by_comp_item.has(cid):
			var by_item: Dictionary = consumers_by_comp_item[cid]
			if by_item.has(item_id):
				return by_item[item_id]
		return [] as Array[int]
	var out: Array[int] = []
	var seen: Dictionary = {}
	for cid in comps:
		if consumers_by_comp_item.has(cid):
			var by_item: Dictionary = consumers_by_comp_item[cid]
			if by_item.has(item_id):
				for bid in (by_item[item_id] as Array[int]):
					if not seen.has(bid):
						seen[bid] = true
						out.append(bid)
	return out


func get_reachable_storages(buildings: Dictionary, road_network: RoadNetwork, source_b: BuildingInstance) -> Array[int]:
	ensure_consumers(buildings, road_network)
	var comps := road_network.get_building_components(source_b)
	if comps.is_empty():
		return [] as Array[int]
	if comps.size() == 1:
		var cid := comps[0]
		if storage_by_comp.has(cid):
			return storage_by_comp[cid]
		return [] as Array[int]
	var out: Array[int] = []
	var seen: Dictionary = {}
	for cid in comps:
		if storage_by_comp.has(cid):
			for bid in (storage_by_comp[cid] as Array[int]):
				if not seen.has(bid):
					seen[bid] = true
					out.append(bid)
	return out


func get_consumers_for_item(buildings: Dictionary, item_id: StringName) -> Array[int]:
	ensure_consumers(buildings)
	if consumers_by_item.has(item_id):
		return consumers_by_item[item_id]
	return [] as Array[int]


func get_storage_ids(buildings: Dictionary) -> Array[int]:
	ensure_consumers(buildings)
	return storage_ids


func ensure_worker_counts(workers: Dictionary) -> void:
	if not _worker_counts_dirty and _cached_worker_count == workers.size():
		return
	_worker_counts_dirty = false
	_cached_worker_count = workers.size()
	workers_by_home.clear()
	workers_heading_to.clear()
	builders_by_site.clear()
	for w_id in workers:
		var w: WorkerAgent = workers[w_id]
		var hid := w.home_building_id
		if hid >= 0:
			workers_by_home[hid] = int(workers_by_home.get(hid, 0)) + 1
		if w.is_builder():
			if w.state == WorkerAgent.State.TO_TARGET or w.state == WorkerAgent.State.BUILDING:
				builders_by_site[w.target_building_id] = int(builders_by_site.get(w.target_building_id, 0)) + 1
		elif w.is_carrying_to_target():
			workers_heading_to[w.target_building_id] = int(workers_heading_to.get(w.target_building_id, 0)) + 1


func get_workers_for_home(workers: Dictionary, home_id: int) -> int:
	ensure_worker_counts(workers)
	return int(workers_by_home.get(home_id, 0))


func get_workers_heading_to(workers: Dictionary, target_id: int) -> int:
	ensure_worker_counts(workers)
	return int(workers_heading_to.get(target_id, 0))


func get_builders_for_site(workers: Dictionary, site_id: int) -> int:
	ensure_worker_counts(workers)
	return int(builders_by_site.get(site_id, 0))


func ensure_population(buildings: Dictionary) -> void:
	if not _pop_dirty:
		return
	_pop_dirty = false
	active_homes = 0
	housing_population = 0
	assigned_workforce = 0
	total_worker_demand = 0
	building_counts_by_type.clear()

	for b_id in buildings:
		var b: BuildingInstance = buildings[b_id]
		var bid_type := b.data.id
		building_counts_by_type[bid_type] = int(building_counts_by_type.get(bid_type, 0)) + 1
		if not b.is_paused and b.data.worker_capacity > 0:
			total_worker_demand += b.data.worker_capacity
		if not b.is_under_construction and b.road_connected and not b.is_paused:
			if b.data.category == BuildingData.Category.HOUSING:
				if b.data.housing_capacity > 0:
					active_homes += 1
				housing_population += maxi(0, b.data.housing_capacity)
			elif b.data.category == BuildingData.Category.EXTRACTION or b.data.category == BuildingData.Category.PRODUCTION or b.data.category == BuildingData.Category.RESEARCH:
				if b.data.building_tier >= 2 or b.data.footprint.x >= 3 or b.data.category == BuildingData.Category.RESEARCH:
					assigned_workforce += 2
				else:
					assigned_workforce += 1


func ensure_stock(buildings: Dictionary) -> void:
	if not _stock_dirty and _cached_storage_version == BuildingInstance.storage_mutation_version:
		return
	_stock_dirty = false
	_cached_storage_version = BuildingInstance.storage_mutation_version
	warehouse_stock_by_item.clear()
	output_stock_by_item.clear()

	var counted_pools: Array[Dictionary] = []
	for b_id in buildings:
		var b: BuildingInstance = buildings[b_id]
		if b.is_under_construction:
			continue
		if b.data.category == BuildingData.Category.STORAGE:
			if b.is_shared_warehouse():
				var already := false
				for cp in counted_pools:
					if is_same(cp, b.input_storage):
						already = true
						break
				if already:
					continue
				counted_pools.append(b.input_storage)
			for key in b.input_storage:
				var qty := int(b.input_storage[key])
				if qty > 0:
					var iid := StringName(key)
					warehouse_stock_by_item[iid] = int(warehouse_stock_by_item.get(iid, 0)) + qty
		else:
			for key in b.output_storage:
				var qty := int(b.output_storage[key])
				if qty > 0:
					var iid := StringName(key)
					output_stock_by_item[iid] = int(output_stock_by_item.get(iid, 0)) + qty


func ensure_economy(buildings: Dictionary) -> void:
	ensure_population(buildings)
	ensure_stock(buildings)


func ensure_tech_bonuses(unlocked_techs: Dictionary, registry: DataRegistry) -> void:
	if not _tech_dirty and _cached_tech_count == unlocked_techs.size():
		return
	_tech_dirty = false
	_cached_tech_count = unlocked_techs.size()
	tech_speed_bonus = 0.0
	var ws_storage_bonus := 0.0
	var ext_speed_bonus := 0.0
	production_bonus_by_id.clear()
	var proc_speed_bonus := 0.0
	var load_reduction := 0.0
	ration_bonus_upgrade = 0.0
	carts_unlocked = false
	tier2_unlocked = false
	remote_planning_unlocked = false

	for tid in unlocked_techs:
		if not unlocked_techs[tid]:
			continue
		var tech := registry.get_tech(StringName(tid))
		if tech == null:
			continue
		tech_speed_bonus += tech.global_worker_speed_bonus
		ws_storage_bonus += tech.workshop_storage_multiplier_bonus
		ext_speed_bonus += tech.extractor_speed_bonus
		proc_speed_bonus += tech.processor_speed_bonus
		for bid in tech.production_targets:
			production_bonus_by_id[bid] = float(production_bonus_by_id.get(bid, 0.0)) + tech.targeted_speed_bonus
		load_reduction += tech.load_time_reduction
		ration_bonus_upgrade += tech.ration_bonus_upgrade
		if tech.unlocks_carts:
			carts_unlocked = true
		if tech.unlocks_tier2_upgrades:
			tier2_unlocked = true
		if tech.unlocks_remote_planning:
			remote_planning_unlocked = true

	workshop_storage_mult = 1.0 + ws_storage_bonus
	extractor_speed_mult = 1.0 + ext_speed_bonus
	processor_speed_mult = 1.0 + proc_speed_bonus
	load_time_mult = maxf(0.25, 1.0 - load_reduction)

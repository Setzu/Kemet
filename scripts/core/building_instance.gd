class_name BuildingInstance
extends RefCounted

enum StatusFlag {
	NONE,
	NO_ROAD,
	NO_ROUTE_TARGET,
	MISSING_INPUTS,
	OUTPUT_FULL,
	DEPLETED,
	PAUSED,
	UNDER_CONSTRUCTION,
	AWAITING_MATERIALS,
}

enum Priority {
	LOW = 0,
	NORMAL = 1,
	HIGH = 2,
}

const LogisticsConfigScript := preload("res://scripts/core/systems/logistics_config.gd")

const THROUGHPUT_WINDOW_SEC: float = 60.0

static var storage_mutation_version: int = 0

var id: int = -1
var data: BuildingData = null
var origin: Vector2i = Vector2i.ZERO
var occupied_cells: Array[Vector2i] = []

var input_storage: Dictionary = {} # StringName -> int (also unified storage for STORAGE category)
var output_storage: Dictionary = {} # StringName -> int
var incoming_reserved: Dictionary = {} # StringName -> int
var shared_storage_cap: int = 0 # > 0 for Anno 1800-style shared kingdom warehouses
var shared_reserve_lookup: Callable = Callable()
var shared_incoming: Array[Dictionary] = []

var is_working: bool = false
var work_timer: float = 0.0
var work_progress: float = 0.0
var use_carts: bool = false
var is_paused: bool = false
var priority: int = Priority.NORMAL
var logistics: LogisticsConfigScript = LogisticsConfigScript.new()
var active_recipe: Resource = null # Optional RecipeData override for multi-recipe buildings
var is_under_construction: bool = false
var construction_progress: float = 1.0
var construction_time: float = 4.0
var construction_cost: Dictionary = {} # StringName -> int
var construction_paid: Dictionary = {} # StringName -> int

var is_upgrading: bool = false
var upgrade_target_id: StringName = &""
var upgrade_cost: Dictionary = {} # StringName -> int
var upgrade_paid: Dictionary = {} # StringName -> int
var upgrade_progress: float = 0.0
var upgrade_time: float = 4.0
var upgrade_started_at: float = 0.0

var road_connected: bool = false
var has_reachable_target: bool = false
var status_flag: StatusFlag = StatusFlag.NONE
var missing_input_items: Array[StringName] = []

var delivered_items: Dictionary = {} # StringName -> int (for MONUMENT & EXPLORATION)
var tier: int = 0
var dispatch_cursor: int = 0

var survey_target_sector: Vector2i = Vector2i(-1, -1)
var survey_target_sectors: Array[Vector2i] = []
var survey_requirements: Dictionary = {} # StringName -> int
var survey_completed: bool = false
var research_requirements: Dictionary = {} # StringName -> int (synced from active_research_id on RESEARCH buildings)

var created_at_time: float = 0.0
var throughput_events: Array[float] = []

# Phase 3 individual building telemetry (zero-alloc counters)
var time_tracked_sec: float = 0.0
var time_working_sec: float = 0.0
var time_starved_sec: float = 0.0
var time_blocked_sec: float = 0.0

var pop_anim_timer: float = 0.0
var work_anim_phase: float = 0.0
var tier_up_timer: float = 0.0
var delivery_flash_timer: float = 0.0


func _init(p_id: int, p_data: BuildingData, p_origin: Vector2i, p_created_at: float = 0.0) -> void:
	id = p_id
	data = p_data
	origin = p_origin
	occupied_cells = p_data.get_occupied_cells(p_origin)
	created_at_time = p_created_at
	pop_anim_timer = 0.30


func upgrade_in_place(new_data: BuildingData) -> void:
	if new_data == null:
		return
	data = new_data
	if data.craft_time > 0.0:
		work_timer = minf(work_timer, data.craft_time)
		work_progress = clampf(work_timer / data.craft_time, 0.0, 1.0)
	pop_anim_timer = 0.34
	tier_up_timer = 1.2


func get_world_rect() -> Rect2:
	var tile_size := float(WorldGrid.TILE_SIZE)
	return Rect2(
		Vector2(origin.x * tile_size, origin.y * tile_size),
		Vector2(data.footprint.x * tile_size, data.footprint.y * tile_size)
	)


func get_world_center() -> Vector2:
	return get_world_rect().get_center()


func is_shared_warehouse() -> bool:
	return data != null and data.id == DataRegistry.BUILDING_WAREHOUSE


func get_effective_storage_capacity() -> int:
	if is_shared_warehouse() and shared_storage_cap > 0:
		return shared_storage_cap
	return data.max_input_storage


func get_effective_max_input_storage(storage_mult: float = 1.0) -> int:
	if data.category == BuildingData.Category.PRODUCTION:
		return maxi(1, int(round(float(data.max_input_storage) * storage_mult)))
	return data.max_input_storage


func get_effective_max_output_storage(storage_mult: float = 1.0) -> int:
	if data.category == BuildingData.Category.PRODUCTION:
		return maxi(1, int(round(float(data.max_output_storage) * storage_mult)))
	return data.max_output_storage


func get_input_count(item_id: StringName) -> int:
	return int(input_storage.get(item_id, 0))


func get_output_count(item_id: StringName) -> int:
	return int(output_storage.get(item_id, 0))


func get_stored_count(item_id: StringName) -> int:
	return get_input_count(item_id)


func get_stored_item_ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for key in input_storage:
		if int(input_storage[key]) > 0:
			result.append(StringName(key))
	return result


func get_reserved_count(item_id: StringName) -> int:
	return int(incoming_reserved.get(item_id, 0))


func get_active_inputs() -> Dictionary:
	if active_recipe != null:
		return active_recipe.input_items
	return data.input_items


func get_active_outputs() -> Dictionary:
	if active_recipe != null:
		return active_recipe.output_items
	return data.output_items


func get_active_output_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for k in get_active_outputs():
		out.append(StringName(k))
	return out


func get_active_craft_time() -> float:
	if active_recipe != null and float(active_recipe.craft_time) > 0.0:
		return float(active_recipe.craft_time)
	return data.craft_time


func is_coproduct_item(item_id: StringName) -> bool:
	if active_recipe != null:
		return (active_recipe.coproduct_items as Array).has(item_id)
	return false


func get_construction_delivered(item_id: StringName) -> int:
	return int(construction_paid.get(item_id, 0))


func deliver_construction_material(item_id: StringName, amount: int) -> int:
	if not is_under_construction or amount <= 0 or not construction_cost.has(item_id):
		return 0
	var req := int(construction_cost[item_id])
	var cur := int(construction_paid.get(item_id, 0))
	var accepted := mini(amount, maxi(0, req - cur))
	if accepted > 0:
		construction_paid[item_id] = cur + accepted
		storage_mutation_version += 1
	return accepted


func get_upgrade_delivered(item_id: StringName) -> int:
	return int(upgrade_paid.get(item_id, 0))


func is_upgrade_funded() -> bool:
	if not is_upgrading:
		return true
	for k in upgrade_cost:
		if get_upgrade_delivered(StringName(k)) < int(upgrade_cost[k]):
			return false
	return true


func get_upgrade_funding_ratio() -> float:
	if not is_upgrading or upgrade_cost.is_empty():
		return 1.0
	var paid_sum := 0
	var req_sum := 0
	for k in upgrade_cost:
		var req := int(upgrade_cost[k])
		req_sum += req
		paid_sum += mini(req, get_upgrade_delivered(StringName(k)))
	return clampf(float(paid_sum) / float(maxi(req_sum, 1)), 0.0, 1.0)


func needs_upgrade_item(item_id: StringName) -> bool:
	return is_upgrading and not is_paused and upgrade_cost.has(item_id) and get_upgrade_delivered(item_id) < int(upgrade_cost[item_id])


func deliver_upgrade_material(item_id: StringName, amount: int) -> int:
	if not is_upgrading or amount <= 0 or not upgrade_cost.has(item_id):
		return 0
	var req := int(upgrade_cost[item_id])
	var cur := int(upgrade_paid.get(item_id, 0))
	var accepted := mini(amount, maxi(0, req - cur))
	if accepted > 0:
		upgrade_paid[item_id] = cur + accepted
		storage_mutation_version += 1
	return accepted


func accepts_delivery_item(item_id: StringName) -> bool:
	if item_id == &"" or is_paused:
		return false
	if is_under_construction:
		return construction_cost.has(item_id) and get_construction_delivered(item_id) < int(construction_cost[item_id])
	if needs_upgrade_item(item_id):
		return true
	if is_upgrading and is_upgrade_funded():
		return false
	if data.category == BuildingData.Category.MONUMENT:
		if is_monument_complete():
			return false
		var reqs := get_current_tier_requirements()
		return reqs.has(item_id) and get_delivered_count(item_id) < int(reqs[item_id])
	if data.category == BuildingData.Category.EXPLORATION:
		return not survey_completed and survey_requirements.has(item_id)
	if data.category == BuildingData.Category.RESEARCH:
		return int(research_requirements.get(item_id, 0)) > 0
	if data.category == BuildingData.Category.STORAGE:
		return logistics.can_warehouse_receive(item_id)
	return get_active_inputs().has(item_id)


func can_accept_delivery(item_id: StringName, storage_mult: float = 1.0) -> bool:
	return accepts_delivery_item(item_id) and get_free_input_space(item_id, storage_mult) > 0


func get_exportable_count(item_id: StringName) -> int:
	if data.category == BuildingData.Category.STORAGE:
		var stored := get_stored_count(item_id)
		var avail := logistics.get_warehouse_exportable_amount(item_id, stored)
		if is_shared_warehouse() and shared_reserve_lookup.is_valid():
			var global_res := int(shared_reserve_lookup.call(item_id))
			avail = mini(avail, maxi(0, stored - global_res))
		return avail
	return get_output_count(item_id)


func get_free_input_space(item_id: StringName, storage_mult: float = 1.0) -> int:
	if item_id == &"" or is_paused:
		return 0
	if is_under_construction:
		if not construction_cost.has(item_id):
			return 0
		var req_c := int(construction_cost[item_id])
		var used_c := get_construction_delivered(item_id) + get_reserved_count(item_id)
		return maxi(0, req_c - used_c)
	if is_upgrading and is_upgrade_funded():
		return 0
	var upgrade_rem := 0
	if needs_upgrade_item(item_id):
		upgrade_rem = maxi(0, int(upgrade_cost[item_id]) - get_upgrade_delivered(item_id))
	if data.category == BuildingData.Category.MONUMENT:
		if is_monument_complete():
			return 0
		var reqs := get_current_tier_requirements()
		if not reqs.has(item_id):
			return 0
		var req_qty := int(reqs[item_id])
		var used_mon := get_delivered_count(item_id) + get_reserved_count(item_id)
		return maxi(0, req_qty - used_mon)
	if data.category == BuildingData.Category.EXPLORATION:
		if survey_completed or not survey_requirements.has(item_id):
			return 0
		var req_qty := int(survey_requirements[item_id])
		var used_ob := get_delivered_count(item_id) + get_reserved_count(item_id)
		return maxi(0, req_qty - used_ob)
	if data.category == BuildingData.Category.RESEARCH:
		var req_res := int(research_requirements.get(item_id, 0))
		var lab_cap := mini(maxi(1, data.max_input_storage), req_res)
		var lab_free := maxi(0, lab_cap - get_input_count(item_id))
		return maxi(0, lab_free + upgrade_rem - get_reserved_count(item_id))
	if data.category == BuildingData.Category.STORAGE:
		var wh_free := 0
		if logistics.can_warehouse_receive(item_id):
			var wh_cap := logistics.get_warehouse_max_for_item(item_id, get_effective_storage_capacity())
			wh_free = maxi(0, wh_cap - get_input_count(item_id))
		# Keep individual deliveries attached to their destination, but never
		# reserve the same free space through two doors of the shared pool.
		var reserved := get_reserved_count(item_id)
		if not shared_incoming.is_empty():
			reserved = 0
			for incoming in shared_incoming:
				reserved += int(incoming.get(item_id, 0))
		return maxi(0, wh_free + upgrade_rem - reserved)
	var normal_free := 0
	if get_active_inputs().has(item_id):
		var eff_cap := logistics.get_building_input_cap(item_id, get_effective_max_input_storage(storage_mult))
		normal_free = maxi(0, eff_cap - get_input_count(item_id))
	if normal_free <= 0 and upgrade_rem <= 0:
		return 0
	return maxi(0, normal_free + upgrade_rem - get_reserved_count(item_id))


func reserve_input(item_id: StringName, amount: int) -> void:
	incoming_reserved[item_id] = get_reserved_count(item_id) + amount


func release_reservation(item_id: StringName, amount: int) -> void:
	incoming_reserved[item_id] = maxi(0, get_reserved_count(item_id) - amount)


func add_input(item_id: StringName, amount: int) -> void:
	input_storage[item_id] = get_input_count(item_id) + amount
	storage_mutation_version += 1


func take_stored(item_id: StringName, amount: int) -> bool:
	var current := get_input_count(item_id)
	if current < amount:
		return false
	var nxt := current - amount
	if nxt <= 0:
		input_storage.erase(item_id)
	else:
		input_storage[item_id] = nxt
	storage_mutation_version += 1
	return true


func add_output(item_id: StringName, amount: int, storage_mult: float = 1.0) -> void:
	var cap := get_effective_max_output_storage(storage_mult)
	var current := get_output_count(item_id)
	output_storage[item_id] = mini(cap, current + amount)
	storage_mutation_version += 1


func take_output(item_id: StringName, amount: int) -> bool:
	var current := get_output_count(item_id)
	if current < amount:
		return false
	output_storage[item_id] = current - amount
	storage_mutation_version += 1
	return true


func refund_dispatched_item(item_id: StringName, amount: int, storage_mult: float = 1.0) -> void:
	if data.category == BuildingData.Category.STORAGE:
		var cap := get_effective_storage_capacity()
		input_storage[item_id] = mini(cap, get_input_count(item_id) + amount)
		storage_mutation_version += 1
	else:
		add_output(item_id, amount, storage_mult)


func has_all_required_inputs() -> bool:
	var reqs := get_active_inputs()
	for key in reqs:
		var item_id := StringName(key)
		var required := int(reqs[key])
		if get_input_count(item_id) < required:
			return false
	return true


func compute_missing_inputs() -> Array[StringName]:
	var missing: Array[StringName] = []
	var reqs := get_active_inputs()
	for key in reqs:
		var item_id := StringName(key)
		var required := int(reqs[key])
		if get_input_count(item_id) < required:
			missing.append(item_id)
	return missing


func consume_required_inputs() -> bool:
	if not has_all_required_inputs():
		return false
	var reqs := get_active_inputs()
	for key in reqs:
		var item_id := StringName(key)
		var required := int(reqs[key])
		input_storage[item_id] = get_input_count(item_id) - required
	storage_mutation_version += 1
	return true


func has_room_for_outputs(storage_mult: float = 1.0) -> bool:
	var outs := get_active_outputs()
	if outs.is_empty():
		return false
	var cap := get_effective_max_output_storage(storage_mult)
	for key in outs:
		var item_id := StringName(key)
		if is_coproduct_item(item_id):
			continue
		var amount := int(outs[key])
		if get_output_count(item_id) + amount > cap:
			return false
	return true


func is_any_output_full(storage_mult: float = 1.0) -> bool:
	var cap := get_effective_max_output_storage(storage_mult)
	for key in get_active_outputs():
		var item_id := StringName(key)
		if is_coproduct_item(item_id):
			continue
		if get_output_count(item_id) >= cap:
			return true
	return false


func has_any_output_ready() -> bool:
	for key in get_active_outputs():
		var item_id := StringName(key)
		if get_output_count(item_id) >= 1:
			return true
	return false


func produce_outputs(now: float, storage_mult: float = 1.0) -> void:
	var produced_total := 0
	for key in data.output_items:
		var item_id := StringName(key)
		var amount := int(data.output_items[key])
		add_output(item_id, amount, storage_mult)
		produced_total += amount
	if produced_total > 0:
		record_throughput_event(now, produced_total)


func record_throughput_event(now: float, count: int = 1) -> void:
	for _i in range(count):
		throughput_events.append(now)


func get_throughput_per_minute(now: float) -> float:
	var cutoff := now - THROUGHPUT_WINDOW_SEC
	while not throughput_events.is_empty() and throughput_events[0] < cutoff:
		throughput_events.remove_at(0)
	if throughput_events.is_empty():
		return 0.0
	var elapsed := clampf(now - created_at_time, 10.0, THROUGHPUT_WINDOW_SEC)
	return float(throughput_events.size()) * (60.0 / elapsed)


func get_delivered_count(item_id: StringName) -> int:
	return int(delivered_items.get(item_id, 0))


func get_total_delivered_count() -> int:
	var total := 0
	for key in delivered_items:
		total += int(delivered_items[key])
	return total


func get_max_tier() -> int:
	return data.tier_requirements.size()


func get_monument_final_requirements() -> Dictionary:
	if data.tier_requirements.is_empty():
		return {}
	return data.tier_requirements[data.tier_requirements.size() - 1]


func clamp_delivered_to_requirements() -> void:
	if data.category != BuildingData.Category.MONUMENT or data.tier_requirements.is_empty():
		return
	var caps: Dictionary = get_monument_final_requirements() if is_monument_complete() else get_current_tier_requirements()
	for key in delivered_items.keys():
		var item_id := StringName(key)
		if caps.has(item_id):
			delivered_items[item_id] = mini(int(delivered_items[item_id]), int(caps[item_id]))


func is_monument_complete() -> bool:
	return tier >= get_max_tier() and get_max_tier() > 0


func get_current_tier_requirements() -> Dictionary:
	if data.tier_requirements.is_empty():
		return {}
	var idx := mini(tier, data.tier_requirements.size() - 1)
	return data.tier_requirements[idx]


func is_current_tier_satisfied() -> bool:
	if is_monument_complete() or data.tier_requirements.is_empty():
		return false
	var reqs := data.tier_requirements[tier]
	for key in reqs:
		var item_id := StringName(key)
		if get_delivered_count(item_id) < int(reqs[key]):
			return false
	return true


func get_tier_name() -> String:
	if data.tier_names.is_empty():
		return ""
	var idx := clampi(tier, 0, data.tier_names.size() - 1)
	return data.tier_names[idx]


func get_tier_progress_ratio() -> float:
	if is_monument_complete():
		return 1.0
	var reqs := get_current_tier_requirements()
	if reqs.is_empty():
		return 0.0
	var achieved := 0
	var needed := 0
	for key in reqs:
		var item_id := StringName(key)
		var req_qty := int(reqs[key])
		needed += req_qty
		achieved += mini(get_delivered_count(item_id), req_qty)
	if needed <= 0:
		return 0.0
	return clampf(float(achieved) / float(needed), 0.0, 1.0)


func is_survey_satisfied() -> bool:
	if survey_completed or survey_requirements.is_empty():
		return false
	for key in survey_requirements:
		var item_id := StringName(key)
		if get_delivered_count(item_id) < int(survey_requirements[key]):
			return false
	return true


func get_survey_progress_ratio() -> float:
	if survey_completed:
		return 1.0
	if survey_requirements.is_empty():
		return 0.0
	var achieved := 0
	var needed := 0
	for key in survey_requirements:
		var item_id := StringName(key)
		var req_qty := int(survey_requirements[key])
		needed += req_qty
		achieved += mini(get_delivered_count(item_id), req_qty)
	if needed <= 0:
		return 0.0
	return clampf(float(achieved) / float(needed), 0.0, 1.0)


func get_status_label_fr() -> String:
	match status_flag:
		StatusFlag.NO_ROAD:
			return "Non relié à une route"
		StatusFlag.MISSING_INPUTS:
			return "En attente d'entrée"
		StatusFlag.OUTPUT_FULL:
			return "Sortie pleine"
		StatusFlag.NO_ROUTE_TARGET:
			return "Aucune destination reliée"
		StatusFlag.DEPLETED:
			return "Gisement épuisé"
		StatusFlag.PAUSED:
			return "En pause"
		StatusFlag.UNDER_CONSTRUCTION:
			return "En construction (%d %%)" % int(round(construction_progress * 100.0))
		StatusFlag.AWAITING_MATERIALS:
			return "Fondations (en attente de matériaux)"
		StatusFlag.NONE:
			if data.category == BuildingData.Category.MONUMENT:
				return "Achevé" if is_monument_complete() else "En construction"
			if data.category == BuildingData.Category.EXPLORATION:
				return "Secteurs révélés !" if survey_completed else "En attente de livraisons"
			if data.category == BuildingData.Category.STORAGE:
				return "Opérationnel"
			if data.category == BuildingData.Category.HOUSING:
				return "Habité (+%d ouvriers)" % data.housing_capacity
			return "En fonctionnement" if is_working else "En attente"
	return "Inconnu"


static func get_priority_label_fr(prio: int) -> String:
	match prio:
		Priority.HIGH:
			return "Haute"
		Priority.LOW:
			return "Basse"
	return "Normale"


func is_construction_funded() -> bool:
	if construction_cost.is_empty():
		return true
	for key in construction_cost:
		var item_id := StringName(key)
		if int(construction_paid.get(item_id, 0)) < int(construction_cost[key]):
			return false
	return true


func get_remaining_construction_cost() -> Dictionary:
	var rem: Dictionary = {}
	for key in construction_cost:
		var item_id := StringName(key)
		var req := int(construction_cost[key])
		var paid := int(construction_paid.get(item_id, 0))
		if paid < req:
			rem[item_id] = req - paid
	return rem


func get_construction_funding_ratio() -> float:
	if construction_cost.is_empty():
		return 1.0
	var paid_sum := 0
	var req_sum := 0
	for key in construction_cost:
		var item_id := StringName(key)
		var req := int(construction_cost[key])
		req_sum += req
		paid_sum += mini(req, int(construction_paid.get(item_id, 0)))
	if req_sum <= 0:
		return 1.0
	return clampf(float(paid_sum) / float(req_sum), 0.0, 1.0)

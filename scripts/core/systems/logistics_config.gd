class_name LogisticsConfig
extends RefCounted

## Configurable logistics settings for both Warehouses (STORAGE) and regular Buildings.
## Defaults to full automatic behavior so players never have to micro-configure unless desired.

enum WarehouseMode {
	BIDIRECTIONAL = 0,
	IMPORT_ONLY = 1,
	EXPORT_ONLY = 2,
}

enum DistributionMode {
	AUTO = 0,
	CUSTOM = 1,
}

# --- Warehouse-specific configuration ---
var warehouse_mode: int = WarehouseMode.BIDIRECTIONAL
var allowed_items: Array[StringName] = [] # Empty = all allowed (unless in forbidden_items)
var forbidden_items: Array[StringName] = []
var min_desired: Dictionary = {} # StringName -> int (boosts receive priority when stock < min_desired)
var max_allowed: Dictionary = {} # StringName -> int (per-item cap; <= 0 uses building default)
var min_reserve: Dictionary = {} # StringName -> int (never export below this stock)
var receive_priority: int = 1 # BuildingInstance.Priority.NORMAL
var send_priority: int = 1 # BuildingInstance.Priority.NORMAL
var active_preset: StringName = &"balanced"

# --- General building configuration ---
var distribution_mode: int = DistributionMode.AUTO
var preferred_suppliers: Array[int] = [] # Building IDs
var preferred_destinations: Array[int] = [] # Building IDs
var min_needs: Dictionary = {} # StringName -> int
var storage_targets: Dictionary = {} # StringName -> int


func is_item_allowed_in_warehouse(item_id: StringName) -> bool:
	if item_id == &"":
		return false
	if forbidden_items.has(item_id):
		return false
	if not allowed_items.is_empty() and not allowed_items.has(item_id):
		return false
	return true


func can_warehouse_receive(item_id: StringName) -> bool:
	if warehouse_mode == WarehouseMode.EXPORT_ONLY:
		return false
	return is_item_allowed_in_warehouse(item_id)


func can_warehouse_export(item_id: StringName, current_stock: int) -> bool:
	if warehouse_mode == WarehouseMode.IMPORT_ONLY:
		return false
	var reserve := maxi(0, int(min_reserve.get(item_id, 0)))
	return current_stock > reserve


func get_warehouse_exportable_amount(item_id: StringName, current_stock: int) -> int:
	if warehouse_mode == WarehouseMode.IMPORT_ONLY:
		return 0
	var reserve := maxi(0, int(min_reserve.get(item_id, 0)))
	return maxi(0, current_stock - reserve)


func get_warehouse_max_for_item(item_id: StringName, default_cap: int) -> int:
	if max_allowed.has(item_id):
		var custom_cap := int(max_allowed[item_id])
		if custom_cap >= 0:
			return mini(default_cap, custom_cap)
	return default_cap


func is_warehouse_below_desired(item_id: StringName, current_plus_reserved: int) -> bool:
	var desired := int(min_desired.get(item_id, 0))
	return desired > 0 and current_plus_reserved < desired


func get_building_input_cap(item_id: StringName, default_cap: int) -> int:
	if storage_targets.has(item_id):
		var target := int(storage_targets[item_id])
		if target > 0:
			return mini(default_cap, target)
	return default_cap


func apply_warehouse_preset(preset_id: StringName) -> void:
	active_preset = preset_id
	allowed_items.clear()
	forbidden_items.clear()
	min_desired.clear()
	max_allowed.clear()
	min_reserve.clear()
	receive_priority = 1
	send_priority = 1
	warehouse_mode = WarehouseMode.BIDIRECTIONAL

	match preset_id:
		&"balanced":
			pass
		&"construction_depot":
			allowed_items = [
				DataRegistry.ITEM_BRICK,
				DataRegistry.ITEM_CUT_STONE,
				DataRegistry.ITEM_COPPER_INGOT,
				DataRegistry.ITEM_BRONZE_INGOT,
				DataRegistry.ITEM_GOLD_BAR,
			]
			receive_priority = 2
		&"raw_materials":
			allowed_items = [
				DataRegistry.ITEM_CLAY,
				DataRegistry.ITEM_LIMESTONE,
				DataRegistry.ITEM_PAPYRUS_REED,
				DataRegistry.ITEM_WHEAT,
				DataRegistry.ITEM_COPPER_ORE,
				DataRegistry.ITEM_TIN_ORE,
				DataRegistry.ITEM_GOLD_ORE,
			]
		&"import_hub":
			warehouse_mode = WarehouseMode.IMPORT_ONLY
			receive_priority = 2
		&"export_hub":
			warehouse_mode = WarehouseMode.EXPORT_ONLY
			send_priority = 2


func prune_building_reference(removed_building_id: int) -> void:
	preferred_suppliers.erase(removed_building_id)
	preferred_destinations.erase(removed_building_id)


func to_dict() -> Dictionary:
	return {
		"warehouse_mode": warehouse_mode,
		"allowed_items": _sn_arr_to_str(allowed_items),
		"forbidden_items": _sn_arr_to_str(forbidden_items),
		"min_desired": _dict_sn_to_str(min_desired),
		"max_allowed": _dict_sn_to_str(max_allowed),
		"min_reserve": _dict_sn_to_str(min_reserve),
		"receive_priority": receive_priority,
		"send_priority": send_priority,
		"active_preset": String(active_preset),
		"distribution_mode": distribution_mode,
		"preferred_suppliers": preferred_suppliers.duplicate(),
		"preferred_destinations": preferred_destinations.duplicate(),
		"min_needs": _dict_sn_to_str(min_needs),
		"storage_targets": _dict_sn_to_str(storage_targets),
	}


func from_dict(d: Dictionary) -> void:
	warehouse_mode = clampi(int(d.get("warehouse_mode", WarehouseMode.BIDIRECTIONAL)), 0, 2)
	allowed_items = _str_arr_to_sn(d.get("allowed_items", []))
	forbidden_items = _str_arr_to_sn(d.get("forbidden_items", []))
	min_desired = _dict_str_to_sn(d.get("min_desired", {}))
	max_allowed = _dict_str_to_sn(d.get("max_allowed", {}))
	min_reserve = _dict_str_to_sn(d.get("min_reserve", {}))
	receive_priority = clampi(int(d.get("receive_priority", 1)), 0, 2)
	send_priority = clampi(int(d.get("send_priority", 1)), 0, 2)
	active_preset = StringName(str(d.get("active_preset", "balanced")))
	distribution_mode = clampi(int(d.get("distribution_mode", DistributionMode.AUTO)), 0, 1)
	preferred_suppliers.clear()
	for v in d.get("preferred_suppliers", []):
		preferred_suppliers.append(int(v))
	preferred_destinations.clear()
	for v in d.get("preferred_destinations", []):
		preferred_destinations.append(int(v))
	min_needs = _dict_str_to_sn(d.get("min_needs", {}))
	storage_targets = _dict_str_to_sn(d.get("storage_targets", {}))


static func get_warehouse_mode_label_fr(mode: int) -> String:
	match mode:
		WarehouseMode.IMPORT_ONLY:
			return "Importation seule"
		WarehouseMode.EXPORT_ONLY:
			return "Exportation seule"
	return "Bidirectionnel"


static func get_preset_label_fr(preset_id: StringName) -> String:
	match preset_id:
		&"construction_depot":
			return "Dépôt de chantier"
		&"raw_materials":
			return "Matières premières"
		&"import_hub":
			return "Centre d'import"
		&"export_hub":
			return "Centre d'export"
	return "Équilibré"


static func _sn_arr_to_str(arr: Array[StringName]) -> Array:
	var out: Array = []
	for s in arr:
		out.append(String(s))
	return out


static func _str_arr_to_sn(arr: Array) -> Array[StringName]:
	var out: Array[StringName] = []
	for s in arr:
		out.append(StringName(str(s)))
	return out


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

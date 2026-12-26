class_name LogisticsRoute
extends RefCounted

## Configurable dedicated logistics link between two buildings.
## Supports resource filtering, target stock maintenance, priority, transport mode,
## and departure conditions while preventing circular ping-pong transfers.

enum TransportMode {
	AUTO = 0,
	WORKER = 1,
	CART = 2,
}

enum DepartureCondition {
	IMMEDIATE = 0,      # Dispatch as soon as >= 1 unit is available
	FULL_LOAD = 1,      # Wait until a full carry load is available (or exact remaining target)
	ABOVE_RESERVE = 2,  # Only dispatch surplus above origin's configured min_reserve
}

var id: int = -1
var origin_id: int = -1
var destination_id: int = -1
var items: Array[StringName] = [] # Empty = any transferable item
var target_quantity: int = 0 # 0 = fill up to destination free space; >0 = maintain target stock in destination
var priority: int = 1 # BuildingInstance.Priority.NORMAL
var transport_mode: int = TransportMode.AUTO
var departure_condition: int = DepartureCondition.IMMEDIATE
var enabled: bool = true


func _init(
	p_id: int = -1,
	p_origin_id: int = -1,
	p_destination_id: int = -1,
	p_items: Array[StringName] = [],
	p_target_quantity: int = 0,
	p_priority: int = 1,
	p_transport_mode: int = TransportMode.AUTO,
	p_departure_condition: int = DepartureCondition.IMMEDIATE
) -> void:
	id = p_id
	origin_id = p_origin_id
	destination_id = p_destination_id
	items = p_items.duplicate()
	target_quantity = maxi(0, p_target_quantity)
	priority = clampi(p_priority, 0, 2)
	transport_mode = clampi(p_transport_mode, 0, 2)
	departure_condition = clampi(p_departure_condition, 0, 2)


func allows_item(item_id: StringName) -> bool:
	if item_id == &"":
		return false
	if items.is_empty():
		return true
	return items.has(item_id)


func to_dict() -> Dictionary:
	var item_strs: Array = []
	for s in items:
		item_strs.append(String(s))
	return {
		"id": id,
		"origin_id": origin_id,
		"destination_id": destination_id,
		"items": item_strs,
		"target_quantity": target_quantity,
		"priority": priority,
		"transport_mode": transport_mode,
		"departure_condition": departure_condition,
		"enabled": enabled,
	}


static func from_dict(d: Dictionary) -> RefCounted:
	var item_sns: Array[StringName] = []
	for s in d.get("items", []):
		item_sns.append(StringName(str(s)))
	var script_ref: GDScript = load("res://scripts/core/systems/logistics_route.gd")
	var r: RefCounted = script_ref.new(
		int(d.get("id", -1)),
		int(d.get("origin_id", -1)),
		int(d.get("destination_id", -1)),
		item_sns,
		int(d.get("target_quantity", 0)),
		int(d.get("priority", 1)),
		int(d.get("transport_mode", TransportMode.AUTO)),
		int(d.get("departure_condition", DepartureCondition.IMMEDIATE))
	)
	r.enabled = bool(d.get("enabled", true))
	return r

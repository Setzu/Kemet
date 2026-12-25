class_name WorkerAgent
extends RefCounted

enum State {
	LOADING,
	TO_TARGET,
	UNLOADING,
	RETURNING,
	BUILDING,
}

enum TransportType {
	WORKER,
	CART,
	BUILDER,
}

var id: int = -1
var home_building_id: int = -1
var target_building_id: int = -1
var carried_resource_id: StringName = &""
var transport_type: TransportType = TransportType.WORKER
var carry_capacity: int = 1
var carried_amount: int = 1
var state: State = State.LOADING

var road_cells: Array[Vector2i] = []
var waypoints: Array[Vector2] = []
var waypoint_index: int = 0

var world_pos: Vector2 = Vector2.ZERO
var facing: Vector2 = Vector2.RIGHT
var walk_phase: float = 0.0
var speed: float = 56.0
var current_speed_multiplier: float = 1.0
var action_timer: float = 0.0
var action_duration: float = 0.75
var skin_variant: int = 0


func _init(
	p_id: int,
	p_home_id: int,
	p_target_id: int,
	p_resource_id: StringName,
	p_base_speed: float = 56.0,
	p_transport_type: TransportType = TransportType.WORKER,
	p_carry_capacity: int = 1,
	p_carried_amount: int = 1
) -> void:
	id = p_id
	home_building_id = p_home_id
	target_building_id = p_target_id
	carried_resource_id = p_resource_id
	speed = p_base_speed
	transport_type = p_transport_type
	carry_capacity = maxi(1, p_carry_capacity)
	carried_amount = maxi(0, p_carried_amount)
	skin_variant = p_id % 3
	walk_phase = float(p_id % 7) * 0.9


func is_cart() -> bool:
	return transport_type == TransportType.CART


func is_builder() -> bool:
	return transport_type == TransportType.BUILDER


func is_carrying_to_target() -> bool:
	if is_builder():
		return false
	return state == State.LOADING or state == State.TO_TARGET or state == State.UNLOADING


func start_loading(duration: float) -> void:
	state = State.LOADING
	action_duration = maxf(duration, 0.01)
	action_timer = maxf(duration, 0.0)


func start_unloading(duration: float) -> void:
	state = State.UNLOADING
	action_duration = maxf(duration, 0.01)
	action_timer = maxf(duration, 0.0)


func get_action_progress() -> float:
	if action_duration <= 0.001:
		return 1.0
	return clampf(1.0 - (action_timer / action_duration), 0.0, 1.0)


func set_route(p_road_cells: Array[Vector2i], p_waypoints: Array[Vector2], snap_to_start: bool = true) -> void:
	road_cells = p_road_cells.duplicate()
	waypoints = p_waypoints.duplicate()
	waypoint_index = 1 if waypoints.size() > 1 else 0
	if snap_to_start and not waypoints.is_empty():
		world_pos = waypoints[0]
		if waypoints.size() > 1:
			var d := waypoints[1] - waypoints[0]
			if d.length_squared() > 0.001:
				facing = d.normalized()


func advance(delta: float, speed_multiplier: float = 1.0) -> bool:
	if state == State.BUILDING:
		walk_phase += delta * 9.0
		return false
	if state == State.LOADING or state == State.UNLOADING:
		action_timer = maxf(0.0, action_timer - delta)
		walk_phase += delta * 5.0
		return action_timer <= 0.0

	if waypoints.is_empty():
		return true

	current_speed_multiplier = speed_multiplier
	var remaining := speed * speed_multiplier * delta
	walk_phase += delta * 10.0 * (0.65 + 0.35 * speed_multiplier)

	while remaining > 0.0 and waypoint_index < waypoints.size():
		var target_pt := waypoints[waypoint_index]
		var diff := target_pt - world_pos
		var dist := diff.length()
		if dist <= 0.001:
			waypoint_index += 1
			continue
		facing = diff / dist
		if dist <= remaining:
			world_pos = target_pt
			remaining -= dist
			waypoint_index += 1
		else:
			world_pos += facing * remaining
			remaining = 0.0

	return waypoint_index >= waypoints.size()

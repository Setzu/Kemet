class_name RoadNetwork
extends RefCounted

# Weighted tile costs inversely proportional to road speeds (Dirt 1.0x, Paved 1.75x, Royal 2.3x).
const COST_DIRT: int = 23
const COST_PAVED: int = 13
const COST_ROYAL: int = 10

var grid: WorldGrid
var cache_version: int = 0

var _path_cache: Dictionary = {} # String -> Array[Vector2i]
var _cost_cache: Dictionary = {} # String -> int
var _connectivity_cache: Dictionary = {} # int -> bool


func _init(p_grid: WorldGrid) -> void:
	grid = p_grid


func bind_grid(p_grid: WorldGrid) -> void:
	grid = p_grid
	invalidate()


func invalidate() -> void:
	cache_version += 1
	_path_cache.clear()
	_cost_cache.clear()
	_connectivity_cache.clear()


func get_road_mask(cell: Vector2i) -> int:
	var mask := 0
	for i in range(4):
		if grid.has_road(cell + WorldGrid.CARDINAL_DIRS[i]):
			mask |= WorldGrid.DIR_BITS[i]
	return mask


func get_building_connection_mask(cell: Vector2i) -> int:
	var mask := 0
	for i in range(4):
		if grid.has_building(cell + WorldGrid.CARDINAL_DIRS[i]):
			mask |= WorldGrid.DIR_BITS[i]
	return mask


func get_adjacent_road_cells(occupied_cells: Array[Vector2i]) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var seen: Dictionary = {}
	for cell in occupied_cells:
		for dir in WorldGrid.CARDINAL_DIRS:
			var neighbor := cell + dir
			if grid.has_road(neighbor) and not seen.has(neighbor):
				seen[neighbor] = true
				result.append(neighbor)
	return result


func is_building_connected(building: BuildingInstance) -> bool:
	if _connectivity_cache.has(building.id):
		return _connectivity_cache[building.id]
	var connected := not get_adjacent_road_cells(building.occupied_cells).is_empty()
	_connectivity_cache[building.id] = connected
	return connected


func find_path(from_building: BuildingInstance, to_building: BuildingInstance) -> Array[Vector2i]:
	var key := "%d->%d" % [from_building.id, to_building.id]
	if _path_cache.has(key):
		return _path_cache[key]

	var computed := _compute_weighted_path(from_building.occupied_cells, to_building.occupied_cells)
	var path: Array[Vector2i] = computed["path"]
	var total_cost: int = computed["cost"]
	_path_cache[key] = path
	_cost_cache[key] = total_cost
	return path


func get_path_cost(from_building: BuildingInstance, to_building: BuildingInstance) -> int:
	var key := "%d->%d" % [from_building.id, to_building.id]
	if not _cost_cache.has(key):
		find_path(from_building, to_building)
	return int(_cost_cache.get(key, 999999))


func is_path_intact(road_cells: Array[Vector2i]) -> bool:
	if road_cells.is_empty():
		return false
	for rc in road_cells:
		if not grid.has_road(rc):
			return false
	return true


func build_lane_waypoints(from_b: BuildingInstance, to_b: BuildingInstance, road_path: Array[Vector2i], lane_offset: float) -> Array[Vector2]:
	var points: Array[Vector2] = []
	if road_path.is_empty():
		return points

	var start_anchor := grid.get_building_edge_anchor(from_b.occupied_cells, road_path[0])
	var end_anchor := grid.get_building_edge_anchor(to_b.occupied_cells, road_path[road_path.size() - 1])

	points.append(start_anchor)
	var count := road_path.size()
	for i in range(count):
		var center := grid.cell_to_world_center(road_path[i])
		var tangent := Vector2.RIGHT
		if count == 1:
			var delta_vec := end_anchor - start_anchor
			tangent = delta_vec.normalized() if delta_vec.length_squared() > 0.01 else Vector2.RIGHT
		elif i == 0:
			tangent = (grid.cell_to_world_center(road_path[1]) - center).normalized()
		elif i == count - 1:
			tangent = (center - grid.cell_to_world_center(road_path[i - 1])).normalized()
		else:
			var d_in := (center - grid.cell_to_world_center(road_path[i - 1])).normalized()
			var d_out := (grid.cell_to_world_center(road_path[i + 1]) - center).normalized()
			var avg := d_in + d_out
			tangent = avg.normalized() if avg.length_squared() > 0.01 else d_out

		var right_hand := Vector2(-tangent.y, tangent.x)
		points.append(center + right_hand * lane_offset)

	points.append(end_anchor)
	return points


func _tile_step_cost(cell: Vector2i) -> int:
	var rt := grid.get_road_type(cell)
	if rt == WorldGrid.ROAD_ROYAL:
		return COST_ROYAL
	if rt == WorldGrid.ROAD_PAVED:
		return COST_PAVED
	return COST_DIRT


func _compute_weighted_path(from_cells: Array[Vector2i], to_cells: Array[Vector2i]) -> Dictionary:
	var start_roads := get_adjacent_road_cells(from_cells)
	if start_roads.is_empty():
		return {"path": [] as Array[Vector2i], "cost": 999999}

	var goal_roads := get_adjacent_road_cells(to_cells)
	if goal_roads.is_empty():
		return {"path": [] as Array[Vector2i], "cost": 999999}

	var goal_set: Dictionary = {}
	for g in goal_roads:
		goal_set[g] = true

	var dist: Dictionary = {} # Vector2i -> int
	var parent: Dictionary = {} # Vector2i -> Vector2i
	var open: Array[Vector2i] = []

	for s in start_roads:
		var c := _tile_step_cost(s)
		dist[s] = c
		parent[s] = s
		open.append(s)

	var best_goal := Vector2i(-1, -1)
	var best_goal_cost := 9999999

	while not open.is_empty():
		var best_idx := 0
		var best_c := int(dist[open[0]])
		for i in range(1, open.size()):
			var c_val := int(dist[open[i]])
			if c_val < best_c:
				best_c = c_val
				best_idx = i

		var current := open[best_idx]
		open.remove_at(best_idx)

		if best_c > best_goal_cost:
			break

		if goal_set.has(current):
			best_goal = current
			best_goal_cost = best_c
			break

		for dir in WorldGrid.CARDINAL_DIRS:
			var nxt := current + dir
			if not grid.has_road(nxt):
				continue
			var new_cost := best_c + _tile_step_cost(nxt)
			if not dist.has(nxt) or new_cost < int(dist[nxt]):
				dist[nxt] = new_cost
				parent[nxt] = current
				open.append(nxt)

	if best_goal.x == -1:
		return {"path": [] as Array[Vector2i], "cost": 999999}

	var path: Array[Vector2i] = []
	var cursor := best_goal
	while true:
		path.append(cursor)
		var prev: Vector2i = parent[cursor]
		if prev == cursor:
			break
		cursor = prev
	path.reverse()
	return {"path": path, "cost": best_goal_cost}

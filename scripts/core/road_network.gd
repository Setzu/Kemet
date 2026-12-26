class_name RoadNetwork
extends RefCounted

# Weighted tile costs inversely proportional to road speeds (Dirt 1.0x, Paved 1.75x, Royal 2.3x).
const COST_DIRT: int = 23
const COST_PAVED: int = 13
const COST_ROYAL: int = 10
const MAX_CACHE_ENTRIES: int = 8192

var grid: WorldGrid
var cache_version: int = 0

var _path_cache: Dictionary = {} # int (packed pair key) -> Array[Vector2i]
var _cost_cache: Dictionary = {} # int (packed pair key) -> int
var _connectivity_cache: Dictionary = {} # int -> bool
var _adj_roads_cache: Dictionary = {} # int -> Array[Vector2i]
var _building_components_cache: Dictionary = {} # int -> Array[int]

var _components_dirty: bool = true
var _road_component_id: Dictionary = {} # Vector2i -> int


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
	_adj_roads_cache.clear()
	_building_components_cache.clear()
	_components_dirty = true
	_road_component_id.clear()


func _pair_key(from_id: int, to_id: int) -> int:
	return (from_id << 24) | (to_id & 0xFFFFFF)


func get_cell_component(cell: Vector2i) -> int:
	_ensure_components()
	return int(_road_component_id.get(cell, -1))


func _ensure_components() -> void:
	if not _components_dirty:
		return
	_components_dirty = false
	_road_component_id.clear()
	if grid == null or grid.roads.is_empty():
		return

	var comp_id := 0
	var queue: Array[Vector2i] = []
	for cell_key in grid.roads:
		var start: Vector2i = cell_key
		if _road_component_id.has(start):
			continue
		comp_id += 1
		_road_component_id[start] = comp_id
		queue.clear()
		queue.append(start)
		var head := 0
		while head < queue.size():
			var cur := queue[head]
			head += 1
			for dir in WorldGrid.CARDINAL_DIRS:
				var nb := cur + dir
				if grid.has_road(nb) and not _road_component_id.has(nb):
					_road_component_id[nb] = comp_id
					queue.append(nb)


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


func get_building_adjacent_roads(building: BuildingInstance) -> Array[Vector2i]:
	if _adj_roads_cache.has(building.id):
		return _adj_roads_cache[building.id]
	var adj := get_adjacent_road_cells(building.occupied_cells)
	_adj_roads_cache[building.id] = adj
	return adj


func is_building_connected(building: BuildingInstance) -> bool:
	if _connectivity_cache.has(building.id):
		return _connectivity_cache[building.id]
	var connected := not get_building_adjacent_roads(building).is_empty()
	_connectivity_cache[building.id] = connected
	return connected


func get_building_components(building: BuildingInstance) -> Array[int]:
	return _get_building_components(building)


func _get_building_components(building: BuildingInstance) -> Array[int]:
	if _building_components_cache.has(building.id):
		return _building_components_cache[building.id]
	_ensure_components()
	var comps: Array[int] = []
	for rc in get_building_adjacent_roads(building):
		var cid: int = _road_component_id.get(rc, 0)
		if cid > 0 and not comps.has(cid):
			comps.append(cid)
	_building_components_cache[building.id] = comps
	return comps


## O(1) reachability check using road connected components (avoids futile pathfinding).
func are_buildings_reachable(from_building: BuildingInstance, to_building: BuildingInstance) -> bool:
	if from_building == null or to_building == null:
		return false
	var c_from := _get_building_components(from_building)
	if c_from.is_empty():
		return false
	var c_to := _get_building_components(to_building)
	if c_to.is_empty():
		return false
	for cid in c_from:
		if c_to.has(cid):
			return true
	return false


func find_path(from_building: BuildingInstance, to_building: BuildingInstance) -> Array[Vector2i]:
	var key := _pair_key(from_building.id, to_building.id)
	if _path_cache.has(key):
		return _path_cache[key]

	if not are_buildings_reachable(from_building, to_building):
		return [] as Array[Vector2i]

	var computed := _compute_weighted_path_astar(
		get_building_adjacent_roads(from_building),
		get_building_adjacent_roads(to_building)
	)
	var path: Array[Vector2i] = computed["path"]
	var total_cost: int = computed["cost"]

	if _path_cache.size() >= MAX_CACHE_ENTRIES:
		_path_cache.clear()
		_cost_cache.clear()

	_path_cache[key] = path
	_cost_cache[key] = total_cost
	return path


func get_path_cost(from_building: BuildingInstance, to_building: BuildingInstance) -> int:
	var key := _pair_key(from_building.id, to_building.id)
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


func _heuristic(cell: Vector2i, goal_min_x: int, goal_max_x: int, goal_min_y: int, goal_max_y: int) -> int:
	var dx := 0
	if cell.x < goal_min_x:
		dx = goal_min_x - cell.x
	elif cell.x > goal_max_x:
		dx = cell.x - goal_max_x
	var dy := 0
	if cell.y < goal_min_y:
		dy = goal_min_y - cell.y
	elif cell.y > goal_max_y:
		dy = cell.y - goal_max_y
	return (dx + dy) * COST_ROYAL


## A* with binary min-heap and admissible Manhattan bounding-box heuristic.
func _compute_weighted_path_astar(start_roads: Array[Vector2i], goal_roads: Array[Vector2i]) -> Dictionary:
	if start_roads.is_empty() or goal_roads.is_empty():
		return {"path": [] as Array[Vector2i], "cost": 999999}

	var goal_set: Dictionary = {}
	var gmin_x := goal_roads[0].x
	var gmax_x := goal_roads[0].x
	var gmin_y := goal_roads[0].y
	var gmax_y := goal_roads[0].y
	for g in goal_roads:
		goal_set[g] = true
		if g.x < gmin_x: gmin_x = g.x
		if g.x > gmax_x: gmax_x = g.x
		if g.y < gmin_y: gmin_y = g.y
		if g.y > gmax_y: gmax_y = g.y

	var g_cost: Dictionary = {} # Vector2i -> int
	var parent: Dictionary = {} # Vector2i -> Vector2i
	var closed: Dictionary = {} # Vector2i -> bool

	# Parallel arrays forming a binary min-heap (node, f_score).
	var heap_nodes: Array[Vector2i] = []
	var heap_f: Array[int] = []

	for s in start_roads:
		var c := _tile_step_cost(s)
		g_cost[s] = c
		parent[s] = s
		var f := c + _heuristic(s, gmin_x, gmax_x, gmin_y, gmax_y)
		_heap_push(heap_nodes, heap_f, s, f)

	var best_goal := Vector2i(-1, -1)
	var best_goal_cost := 9999999

	while not heap_nodes.is_empty():
		var current := _heap_pop(heap_nodes, heap_f)
		if closed.has(current):
			continue
		closed[current] = true

		var cur_g: int = g_cost[current]
		if cur_g > best_goal_cost:
			break

		if goal_set.has(current):
			best_goal = current
			best_goal_cost = cur_g
			break

		for dir in WorldGrid.CARDINAL_DIRS:
			var nxt := current + dir
			if closed.has(nxt) or not grid.has_road(nxt):
				continue
			var new_g := cur_g + _tile_step_cost(nxt)
			if not g_cost.has(nxt) or new_g < int(g_cost[nxt]):
				g_cost[nxt] = new_g
				parent[nxt] = current
				var f := new_g + _heuristic(nxt, gmin_x, gmax_x, gmin_y, gmax_y)
				_heap_push(heap_nodes, heap_f, nxt, f)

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


static func _heap_push(nodes: Array[Vector2i], scores: Array[int], node: Vector2i, score: int) -> void:
	nodes.append(node)
	scores.append(score)
	var idx := nodes.size() - 1
	while idx > 0:
		var p := (idx - 1) >> 1
		if scores[idx] < scores[p]:
			var tn := nodes[p]
			var ts := scores[p]
			nodes[p] = nodes[idx]
			scores[p] = scores[idx]
			nodes[idx] = tn
			scores[idx] = ts
			idx = p
		else:
			break


static func _heap_pop(nodes: Array[Vector2i], scores: Array[int]) -> Vector2i:
	var top := nodes[0]
	var last_idx := nodes.size() - 1
	if last_idx == 0:
		nodes.pop_back()
		scores.pop_back()
		return top
	nodes[0] = nodes[last_idx]
	scores[0] = scores[last_idx]
	nodes.pop_back()
	scores.pop_back()

	var n := nodes.size()
	var idx := 0
	while true:
		var left := (idx << 1) + 1
		if left >= n:
			break
		var right := left + 1
		var smallest := left
		if right < n and scores[right] < scores[left]:
			smallest = right
		if scores[smallest] < scores[idx]:
			var tn := nodes[idx]
			var ts := scores[idx]
			nodes[idx] = nodes[smallest]
			scores[idx] = scores[smallest]
			nodes[smallest] = tn
			scores[smallest] = ts
			idx = smallest
		else:
			break
	return top

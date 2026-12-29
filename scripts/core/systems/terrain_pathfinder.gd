class_name TerrainPathfinder
extends RefCounted

## Topology-respecting A* grid pathfinder for off-road builders.
## Guarantees builders NEVER cross the Nile (water), buildings, or impassable decor,
## while preferring road tiles when available.

const DIRS: Array[Vector2i] = [
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, 1),
	Vector2i(0, -1),
]

const MAX_EXPANDED_NODES: int = 1600


static func find_builder_path(
	grid: WorldGrid,
	origin_b: BuildingInstance,
	target_b: BuildingInstance
) -> Array[Vector2]:
	if grid == null or target_b == null:
		return [] as Array[Vector2]

	var goal_cells := _collect_adjacent_walkable(grid, target_b.occupied_cells)
	if goal_cells.is_empty():
		return [] as Array[Vector2]

	var start_cells: Array[Vector2i] = []
	if origin_b != null:
		start_cells = _collect_adjacent_walkable(grid, origin_b.occupied_cells)
	if start_cells.is_empty():
		var fallback_cell := grid.world_to_cell(target_b.get_world_center())
		if _is_walkable(grid, fallback_cell):
			start_cells.append(fallback_cell)
		else:
			return [] as Array[Vector2]

	var goal_set: Dictionary = {}
	var goal_center := target_b.get_world_center()
	var goal_anchor := grid.world_to_cell(goal_center)
	for gc in goal_cells:
		goal_set[gc] = true

	# Fast check: already adjacent!
	for sc in start_cells:
		if goal_set.has(sc):
			var p0 := origin_b.get_world_center() if origin_b != null else grid.cell_to_world_center(sc)
			return [p0, grid.cell_to_world_center(sc)] as Array[Vector2]

	# Binary min-heap A*
	var heap_cells: Array[Vector2i] = []
	var heap_f: Array[float] = []
	var g_score: Dictionary = {}
	var came_from: Dictionary = {}
	var closed: Dictionary = {}

	for sc in start_cells:
		g_score[sc] = 0.0
		var h := _heuristic(sc, goal_anchor)
		_heap_push(heap_cells, heap_f, sc, h)

	var found_goal := Vector2i(-1, -1)
	var expanded := 0

	while not heap_cells.is_empty() and expanded < MAX_EXPANDED_NODES:
		var current := _heap_pop(heap_cells, heap_f)
		if closed.has(current):
			continue
		closed[current] = true
		expanded += 1

		if goal_set.has(current):
			found_goal = current
			break

		var cur_g := float(g_score[current])
		for d in DIRS:
			var nxt := current + d
			if closed.has(nxt) or not _is_walkable(grid, nxt):
				continue
			# Roads are faster/preferred over open sand.
			var step_cost := 0.65 if grid.has_road(nxt) else 1.0
			var tent_g := cur_g + step_cost
			if not g_score.has(nxt) or tent_g < float(g_score[nxt]):
				g_score[nxt] = tent_g
				came_from[nxt] = current
				_heap_push(heap_cells, heap_f, nxt, tent_g + _heuristic(nxt, goal_anchor))

	if found_goal == Vector2i(-1, -1):
		return [] as Array[Vector2]

	var cell_path: Array[Vector2i] = []
	var cur := found_goal
	while true:
		cell_path.append(cur)
		if not came_from.has(cur):
			break
		cur = came_from[cur]
	cell_path.reverse()

	var waypoints: Array[Vector2] = []
	if origin_b != null:
		waypoints.append(origin_b.get_world_center())
	for c in cell_path:
		waypoints.append(grid.cell_to_world_center(c))
	return waypoints


static func find_return_path(
	grid: WorldGrid,
	from_world_pos: Vector2,
	home_b: BuildingInstance
) -> Array[Vector2]:
	if grid == null or home_b == null:
		return [] as Array[Vector2]
	var start_cell := grid.world_to_cell(from_world_pos)
	if not _is_walkable(grid, start_cell):
		# Find nearest walkable neighbor
		var found_start := false
		for d in DIRS:
			if _is_walkable(grid, start_cell + d):
				start_cell = start_cell + d
				found_start = true
				break
		if not found_start:
			return [] as Array[Vector2]

	var goal_cells := _collect_adjacent_walkable(grid, home_b.occupied_cells)
	if goal_cells.is_empty():
		return [] as Array[Vector2]
	var goal_set: Dictionary = {}
	for gc in goal_cells:
		goal_set[gc] = true
	if goal_set.has(start_cell):
		return [from_world_pos, home_b.get_world_center()] as Array[Vector2]

	var goal_anchor := grid.world_to_cell(home_b.get_world_center())
	var heap_cells: Array[Vector2i] = [start_cell]
	var heap_f: Array[float] = [_heuristic(start_cell, goal_anchor)]
	var g_score: Dictionary = {start_cell: 0.0}
	var came_from: Dictionary = {}
	var closed: Dictionary = {}
	var found_goal := Vector2i(-1, -1)
	var expanded := 0

	while not heap_cells.is_empty() and expanded < MAX_EXPANDED_NODES:
		var current := _heap_pop(heap_cells, heap_f)
		if closed.has(current):
			continue
		closed[current] = true
		expanded += 1
		if goal_set.has(current):
			found_goal = current
			break
		var cur_g := float(g_score[current])
		for d in DIRS:
			var nxt := current + d
			if closed.has(nxt) or not _is_walkable(grid, nxt):
				continue
			var step_cost := 0.65 if grid.has_road(nxt) else 1.0
			var tent_g := cur_g + step_cost
			if not g_score.has(nxt) or tent_g < float(g_score[nxt]):
				g_score[nxt] = tent_g
				came_from[nxt] = current
				_heap_push(heap_cells, heap_f, nxt, tent_g + _heuristic(nxt, goal_anchor))

	if found_goal == Vector2i(-1, -1):
		return [] as Array[Vector2]

	var cell_path: Array[Vector2i] = []
	var cur := found_goal
	while true:
		cell_path.append(cur)
		if not came_from.has(cur):
			break
		cur = came_from[cur]
	cell_path.reverse()

	var waypoints: Array[Vector2] = [from_world_pos]
	for c in cell_path:
		waypoints.append(grid.cell_to_world_center(c))
	waypoints.append(home_b.get_world_center())
	return waypoints


static func find_cell_path(grid: WorldGrid, start_cell: Vector2i, goal_cell: Vector2i, max_nodes: int = 2400) -> Array[Vector2]:
	if grid == null:
		return [] as Array[Vector2]
	var start_c := start_cell
	if not _is_walkable(grid, start_c):
		var adj_s := _collect_adjacent_walkable(grid, [start_c])
		if adj_s.is_empty():
			return [] as Array[Vector2]
		start_c = adj_s[0]

	var goal_set: Dictionary = {}
	if _is_walkable(grid, goal_cell):
		goal_set[goal_cell] = true
	else:
		for gc in _collect_adjacent_walkable(grid, [goal_cell]):
			goal_set[gc] = true
	if goal_set.is_empty():
		return [] as Array[Vector2]
	if goal_set.has(start_c):
		return [grid.cell_to_world_center(start_c)] as Array[Vector2]

	var heap_cells: Array[Vector2i] = []
	var heap_f: Array[float] = []
	var g_score: Dictionary = {start_c: 0.0}
	var came_from: Dictionary = {}
	var closed: Dictionary = {}
	_heap_push(heap_cells, heap_f, start_c, _heuristic(start_c, goal_cell))

	var found_goal := Vector2i(-999, -999)
	var expanded := 0
	while not heap_cells.is_empty() and expanded < max_nodes:
		var cur := _heap_pop(heap_cells, heap_f)
		if closed.has(cur):
			continue
		if goal_set.has(cur):
			found_goal = cur
			break
		closed[cur] = true
		expanded += 1
		var cur_g: float = float(g_score[cur])
		for d in DIRS:
			var nb := cur + d
			if closed.has(nb) or not _is_walkable(grid, nb):
				continue
			var step_c := 0.7 if grid.has_road(nb) else 1.0
			var tent_g := cur_g + step_c
			if not g_score.has(nb) or tent_g < float(g_score[nb]):
				g_score[nb] = tent_g
				came_from[nb] = cur
				_heap_push(heap_cells, heap_f, nb, tent_g + _heuristic(nb, goal_cell))

	if found_goal == Vector2i(-999, -999):
		return [] as Array[Vector2]
	var cell_path: Array[Vector2i] = []
	var c := found_goal
	while true:
		cell_path.append(c)
		if not came_from.has(c):
			break
		c = came_from[c]
	cell_path.reverse()
	var wps: Array[Vector2] = []
	for cell in cell_path:
		wps.append(grid.cell_to_world_center(cell))
	return wps


static func _is_walkable(grid: WorldGrid, cell: Vector2i) -> bool:
	if not grid.is_in_bounds(cell):
		return false
	if grid.is_water(cell) or grid.is_rock(cell):
		return false
	if grid.has_building(cell):
		return false
	if grid.get_deposit(cell) != &"":
		return false
	if grid.is_blocking_decor(cell):
		return false
	return true


static func _collect_adjacent_walkable(grid: WorldGrid, occupied: Array[Vector2i]) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var seen: Dictionary = {}
	for c in occupied:
		for d in DIRS:
			var adj := c + d
			if not seen.has(adj) and _is_walkable(grid, adj):
				seen[adj] = true
				out.append(adj)
	return out


static func _heuristic(a: Vector2i, b: Vector2i) -> float:
	return float(absi(a.x - b.x) + absi(a.y - b.y)) * 0.65


static func _heap_push(cells: Array[Vector2i], fs: Array[float], cell: Vector2i, f_val: float) -> void:
	cells.append(cell)
	fs.append(f_val)
	var i := cells.size() - 1
	while i > 0:
		var parent := (i - 1) >> 1
		if fs[parent] <= fs[i]:
			break
		var tmp_c := cells[parent]
		var tmp_f := fs[parent]
		cells[parent] = cells[i]
		fs[parent] = fs[i]
		cells[i] = tmp_c
		fs[i] = tmp_f
		i = parent


static func _heap_pop(cells: Array[Vector2i], fs: Array[float]) -> Vector2i:
	var top := cells[0]
	var last_idx := cells.size() - 1
	if last_idx == 0:
		cells.clear()
		fs.clear()
		return top
	cells[0] = cells[last_idx]
	fs[0] = fs[last_idx]
	cells.resize(last_idx)
	fs.resize(last_idx)
	var i := 0
	var n := cells.size()
	while true:
		var left := (i << 1) + 1
		var right := left + 1
		var smallest := i
		if left < n and fs[left] < fs[smallest]:
			smallest = left
		if right < n and fs[right] < fs[smallest]:
			smallest = right
		if smallest == i:
			break
		var tmp_c := cells[i]
		var tmp_f := fs[i]
		cells[i] = cells[smallest]
		fs[i] = fs[smallest]
		cells[smallest] = tmp_c
		fs[smallest] = tmp_f
		i = smallest
	return top

class_name SectorManager
extends RefCounted

## Manages persistent tile-level Fog of War & chunk/sector metadata for Kemet's large procedural world.
## Uses a compact PackedByteArray bitmap (1 byte per tile) for O(1) discovery queries and tiny RLE saves.

const DEFAULT_SECTOR_SIZE: int = 16
const DEFAULT_GRID_DIMS: Vector2i = Vector2i(14, 10) # 224 x 160 tiles

var sector_size: int = DEFAULT_SECTOR_SIZE
var grid_dims: Vector2i = DEFAULT_GRID_DIMS
var starting_sectors: Array[Vector2i] = []

var discovered_sectors: Dictionary = {} # Vector2i -> bool (true if any tile in sector is explored)
var sector_names: Dictionary = {} # Vector2i -> String

var _map_w: int = 224
var _map_h: int = 160
var _explored_bitmap: PackedByteArray = PackedByteArray()
var _explored_count: int = 0


func _init(p_sector_size: int = DEFAULT_SECTOR_SIZE, p_grid_dims: Vector2i = DEFAULT_GRID_DIMS) -> void:
	sector_size = maxi(4, p_sector_size)
	grid_dims = Vector2i(maxi(1, p_grid_dims.x), maxi(1, p_grid_dims.y))
	setup_default_sectors()


func setup_default_sectors() -> void:
	_map_w = grid_dims.x * sector_size
	_map_h = grid_dims.y * sector_size
	_explored_bitmap = PackedByteArray()
	_explored_bitmap.resize(_map_w * _map_h)
	_explored_bitmap.fill(0)
	_explored_count = 0
	discovered_sectors.clear()
	sector_names.clear()
	for sy in range(grid_dims.y):
		for sx in range(grid_dims.x):
			var sc := Vector2i(sx, sy)
			discovered_sectors[sc] = false
			sector_names[sc] = "Région (%d, %d)" % [sx + 1, sy + 1]


func setup_for_legacy_save(bounds: Rect2i, _active_cells: Array[Vector2i]) -> void:
	sector_size = DEFAULT_SECTOR_SIZE
	var gx := maxi(1, int(ceil(float(bounds.end.x) / float(sector_size))))
	var gy := maxi(1, int(ceil(float(bounds.end.y) / float(sector_size))))
	grid_dims = Vector2i(gx, gy)
	setup_default_sectors()
	_explored_bitmap.fill(1)
	_explored_count = _explored_bitmap.size()
	for sc in get_all_sectors():
		discovered_sectors[sc] = true


func get_map_bounds() -> Rect2i:
	return Rect2i(0, 0, _map_w, _map_h)


func cell_to_sector(cell: Vector2i) -> Vector2i:
	return Vector2i(
		int(floor(float(cell.x) / float(sector_size))),
		int(floor(float(cell.y) / float(sector_size)))
	)


func is_valid_sector(sector: Vector2i) -> bool:
	return sector.x >= 0 and sector.y >= 0 and sector.x < grid_dims.x and sector.y < grid_dims.y


func is_sector_discovered(sector: Vector2i) -> bool:
	if not is_valid_sector(sector):
		return false
	return bool(discovered_sectors.get(sector, false))


func is_cell_discovered(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= _map_w or cell.y >= _map_h:
		return false
	var idx := cell.y * _map_w + cell.x
	if idx < 0 or idx >= _explored_bitmap.size():
		return false
	return _explored_bitmap[idx] != 0


func set_cell_discovered(cell: Vector2i, revealed: bool = true) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= _map_w or cell.y >= _map_h:
		return false
	var idx := cell.y * _map_w + cell.x
	var val := 1 if revealed else 0
	if _explored_bitmap[idx] == val:
		return false
	_explored_bitmap[idx] = val
	_explored_count += 1 if revealed else -1
	if revealed:
		discovered_sectors[cell_to_sector(cell)] = true
	return true


func reveal_circle(center_cell: Vector2i, radius_tiles: float) -> int:
	var r := maxf(1.0, radius_tiles)
	var r2 := r * r
	var r_i := int(ceil(r))
	var min_x := maxi(0, center_cell.x - r_i)
	var max_x := mini(_map_w - 1, center_cell.x + r_i)
	var min_y := maxi(0, center_cell.y - r_i)
	var max_y := mini(_map_h - 1, center_cell.y + r_i)

	var newly_revealed := 0
	for y in range(min_y, max_y + 1):
		var dy := float(y - center_cell.y)
		var row_off := y * _map_w
		for x in range(min_x, max_x + 1):
			var dx := float(x - center_cell.x)
			if dx * dx + dy * dy <= r2:
				var idx := row_off + x
				if _explored_bitmap[idx] == 0:
					_explored_bitmap[idx] = 1
					_explored_count += 1
					newly_revealed += 1
					var sc := Vector2i(x / sector_size, y / sector_size)
					discovered_sectors[sc] = true
	return newly_revealed


func discover_sector(sector: Vector2i) -> bool:
	if not is_valid_sector(sector):
		return false
	var cr := get_sector_cell_rect(sector)
	var changed := false
	for y in range(cr.position.y, mini(_map_h, cr.end.y)):
		var row_off := y * _map_w
		for x in range(cr.position.x, mini(_map_w, cr.end.x)):
			var idx := row_off + x
			if _explored_bitmap[idx] == 0:
				_explored_bitmap[idx] = 1
				_explored_count += 1
				changed = true
	discovered_sectors[sector] = true
	return changed


func get_explored_ratio() -> float:
	if _explored_bitmap.is_empty():
		return 0.0
	return float(_explored_count) / float(_explored_bitmap.size())


func serialize_explored_rle() -> Array:
	var out: Array = []
	var n := _explored_bitmap.size()
	if n == 0:
		return out
	var cur_val := _explored_bitmap[0]
	var run_len := 1
	for i in range(1, n):
		var v := _explored_bitmap[i]
		if v == cur_val:
			run_len += 1
		else:
			out.append(cur_val)
			out.append(run_len)
			cur_val = v
			run_len = 1
	out.append(cur_val)
	out.append(run_len)
	return out


func deserialize_explored_rle(rle: Array) -> void:
	_explored_bitmap.fill(0)
	_explored_count = 0
	for sc in get_all_sectors():
		discovered_sectors[sc] = false
	var idx := 0
	var max_n := _explored_bitmap.size()
	var i := 0
	while i + 1 < rle.size() and idx < max_n:
		var val := 1 if int(rle[i]) != 0 else 0
		var cnt := maxi(0, int(rle[i + 1]))
		var end_idx := mini(max_n, idx + cnt)
		if val == 1:
			for k in range(idx, end_idx):
				_explored_bitmap[k] = 1
				_explored_count += 1
				var x := k % _map_w
				var y := k / _map_w
				discovered_sectors[Vector2i(x / sector_size, y / sector_size)] = true
		idx = end_idx
		i += 2


func get_sector_cell_rect(sector: Vector2i) -> Rect2i:
	return Rect2i(sector.x * sector_size, sector.y * sector_size, sector_size, sector_size)


func get_sector_world_rect(sector: Vector2i) -> Rect2:
	var ts := float(WorldGrid.TILE_SIZE)
	var cr := get_sector_cell_rect(sector)
	return Rect2(
		Vector2(float(cr.position.x) * ts, float(cr.position.y) * ts),
		Vector2(float(cr.size.x) * ts, float(cr.size.y) * ts)
	)


func get_sector_name_fr(sector: Vector2i) -> String:
	if sector_names.has(sector):
		return str(sector_names[sector])
	return "Région (%d, %d)" % [sector.x + 1, sector.y + 1]


func get_sector_ring(sector: Vector2i) -> int:
	if starting_sectors.is_empty():
		return maxi(1, int(round(Vector2(sector).distance_to(Vector2(1.0, float(grid_dims.y) * 0.5)) * 0.5)))
	var best := 999
	for s0 in starting_sectors:
		var d := absi(sector.x - s0.x) + absi(sector.y - s0.y)
		if d < best:
			best = d
	return maxi(1, best)


func get_all_sectors() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for sy in range(grid_dims.y):
		for sx in range(grid_dims.x):
			out.append(Vector2i(sx, sy))
	return out


func get_discovered_sectors() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for sc in get_all_sectors():
		if is_sector_discovered(sc):
			out.append(sc)
	return out


func get_undiscovered_sectors() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for sc in get_all_sectors():
		if not is_sector_discovered(sc):
			out.append(sc)
	return out


func find_adjacent_hidden_sector(cells: Array[Vector2i]) -> Vector2i:
	for cell in cells:
		for dir in WorldGrid.CARDINAL_DIRS:
			var nb := cell + dir
			if nb.x >= 0 and nb.y >= 0 and nb.x < _map_w and nb.y < _map_h and not is_cell_discovered(nb):
				return cell_to_sector(nb)
	if not cells.is_empty():
		return cell_to_sector(cells[0])
	return Vector2i(-1, -1)


func find_all_adjacent_hidden_sectors(cells: Array[Vector2i]) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var sc := find_adjacent_hidden_sector(cells)
	if sc != Vector2i(-1, -1):
		out.append(sc)
	return out


func find_obelisk_target_sectors(cells: Array[Vector2i], _cardinal_radius: float = 9.8, _diagonal_radius: float = 3.5) -> Array[Vector2i]:
	if cells.is_empty():
		return []
	var sc := cell_to_sector(cells[0])
	if is_valid_sector(sc):
		return [sc]
	return []


func get_sector_deposits(grid: WorldGrid, sector: Vector2i) -> Array[StringName]:
	var found: Array[StringName] = []
	var seen: Dictionary = {}
	var cr := get_sector_cell_rect(sector)
	for cell_key in grid.deposits:
		var c: Vector2i = cell_key
		if cr.has_point(c):
			var dep_id: StringName = grid.deposits[cell_key]
			if dep_id != &"" and not seen.has(dep_id):
				seen[dep_id] = true
				found.append(dep_id)
	return found


func get_deposits_in_radius(grid: WorldGrid, center_cell: Vector2i, radius_tiles: float) -> Array[StringName]:
	var found: Array[StringName] = []
	var seen: Dictionary = {}
	var r2 := radius_tiles * radius_tiles
	for cell_key in grid.deposits:
		var c: Vector2i = cell_key
		if Vector2(c - center_cell).length_squared() <= r2:
			var dep_id: StringName = grid.deposits[cell_key]
			if dep_id != &"" and not seen.has(dep_id):
				seen[dep_id] = true
				found.append(dep_id)
	return found

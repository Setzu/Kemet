class_name WorldGrid
extends RefCounted

const TREE_GROWTH_SECONDS := 90.0
var saplings: Dictionary[Vector2i, float] = {} # seconds remaining, not yet harvestable

const TILE_SIZE: int = 64
const EXTRACTION_RADIUS_TILES: int = 4
const SPATIAL_CHUNK_SIZE: int = 16

const TERRAIN_SAND: StringName = &"sand"
const TERRAIN_WATER: StringName = &"water"
const TERRAIN_FERTILE: StringName = &"fertile"
const TERRAIN_DUNE: StringName = &"dune"
const TERRAIN_ROCK: StringName = &"rock"

const ROAD_DIRT: StringName = &"dirt"
const ROAD_PAVED: StringName = &"paved"
const ROAD_ROYAL: StringName = &"royal"

const SPEED_MULT_DIRT: float = 1.0
const SPEED_MULT_PAVED: float = 1.75
const SPEED_MULT_ROYAL: float = 2.30

const BIT_NORTH: int = 1
const BIT_EAST: int = 2
const BIT_SOUTH: int = 4
const BIT_WEST: int = 8

const CARDINAL_DIRS: Array[Vector2i] = [
	Vector2i(0, -1),
	Vector2i(1, 0),
	Vector2i(0, 1),
	Vector2i(-1, 0),
]

const DIR_BITS: Array[int] = [
	BIT_NORTH,
	BIT_EAST,
	BIT_SOUTH,
	BIT_WEST,
]

# Soft playable region — simulation data lives strictly in sparse Vector2i dictionaries
# and can expand dynamically without reallocating grid nodes or arrays.
var playable_bounds: Rect2i = Rect2i(0, 0, 70, 42)
var use_bounds: bool = true
var sector_manager: SectorManager = null

var terrain_tiles: Dictionary = {} # Vector2i -> StringName
var deposits: Dictionary = {} # Vector2i -> StringName
var deposit_amounts: Dictionary = {} # Vector2i -> int (remaining extractable units)
var deposit_max_amounts: Dictionary = {} # Vector2i -> int (initial capacity for visual ratio)
var decor: Dictionary = {} # Vector2i -> Dictionary
var roads: Dictionary = {} # Vector2i -> StringName (&"dirt", &"paved", or &"royal")
var building_cells: Dictionary = {} # Vector2i -> int

# Spatial chunk indices (chunk Vector2i -> Dictionary[Vector2i, true]) for O(visible) rendering & queries
var deposits_by_chunk: Dictionary = {}
var roads_by_chunk: Dictionary = {}
var decor_by_chunk: Dictionary = {}


static func cell_to_spatial_chunk(cell: Vector2i) -> Vector2i:
	return Vector2i(
		int(floor(float(cell.x) / float(SPATIAL_CHUNK_SIZE))),
		int(floor(float(cell.y) / float(SPATIAL_CHUNK_SIZE)))
	)


func _chunk_index_add(index: Dictionary, cell: Vector2i) -> void:
	var ch := cell_to_spatial_chunk(cell)
	if not index.has(ch):
		index[ch] = {cell: true}
	else:
		(index[ch] as Dictionary)[cell] = true


func _chunk_index_remove(index: Dictionary, cell: Vector2i) -> void:
	var ch := cell_to_spatial_chunk(cell)
	if index.has(ch):
		var bucket: Dictionary = index[ch]
		bucket.erase(cell)
		if bucket.is_empty():
			index.erase(ch)


func get_cells_in_rect_from_index(index: Dictionary, rect: Rect2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if index.is_empty() or rect.size.x <= 0 or rect.size.y <= 0:
		return out
	var min_ch := cell_to_spatial_chunk(rect.position)
	var max_ch := cell_to_spatial_chunk(rect.end - Vector2i.ONE)
	for cy in range(min_ch.y, max_ch.y + 1):
		for cx in range(min_ch.x, max_ch.x + 1):
			var ch := Vector2i(cx, cy)
			if not index.has(ch):
				continue
			var bucket: Dictionary = index[ch]
			for cell_key in bucket:
				var c: Vector2i = cell_key
				if rect.has_point(c):
					out.append(c)
	return out


func get_deposits_in_rect(rect: Rect2i) -> Array[Vector2i]:
	return get_cells_in_rect_from_index(deposits_by_chunk, rect)


func get_roads_in_rect(rect: Rect2i) -> Array[Vector2i]:
	return get_cells_in_rect_from_index(roads_by_chunk, rect)


func get_decor_in_rect(rect: Rect2i) -> Array[Vector2i]:
	return get_cells_in_rect_from_index(decor_by_chunk, rect)


func _init(p_bounds: Rect2i = Rect2i(0, 0, 70, 42)) -> void:
	playable_bounds = p_bounds


func expand_bounds(extra_rect: Rect2i) -> void:
	playable_bounds = playable_bounds.merge(extra_rect)


func is_in_bounds(cell: Vector2i) -> bool:
	if not use_bounds:
		return true
	return playable_bounds.has_point(cell)


func get_world_pixel_rect() -> Rect2:
	var ts := float(TILE_SIZE)
	return Rect2(
		Vector2(playable_bounds.position.x * ts, playable_bounds.position.y * ts),
		Vector2(playable_bounds.size.x * ts, playable_bounds.size.y * ts)
	)


func cell_to_world_origin(cell: Vector2i) -> Vector2:
	return Vector2(cell.x * TILE_SIZE, cell.y * TILE_SIZE)


func cell_to_world_center(cell: Vector2i) -> Vector2:
	return Vector2((cell.x + 0.5) * TILE_SIZE, (cell.y + 0.5) * TILE_SIZE)


func world_to_cell(world_pos: Vector2) -> Vector2i:
	return Vector2i(int(floor(world_pos.x / float(TILE_SIZE))), int(floor(world_pos.y / float(TILE_SIZE))))


func set_terrain(cell: Vector2i, terrain_id: StringName) -> void:
	if terrain_id == TERRAIN_SAND or terrain_id == &"":
		terrain_tiles.erase(cell)
	else:
		terrain_tiles[cell] = terrain_id


func get_terrain(cell: Vector2i) -> StringName:
	return terrain_tiles.get(cell, TERRAIN_SAND)


func is_water(cell: Vector2i) -> bool:
	return get_terrain(cell) == TERRAIN_WATER


func set_deposit(cell: Vector2i, item_id: StringName, amount: int = -1, max_amount: int = -1) -> void:
	if item_id == &"":
		deposits.erase(cell)
		deposit_amounts.erase(cell)
		deposit_max_amounts.erase(cell)
		_chunk_index_remove(deposits_by_chunk, cell)
	else:
		deposits[cell] = item_id
		_chunk_index_add(deposits_by_chunk, cell)
		if amount >= 0:
			deposit_amounts[cell] = amount
			deposit_max_amounts[cell] = maxi(amount, max_amount if max_amount > 0 else amount)
		elif not deposit_amounts.has(cell):
			var fallback := max_amount if max_amount > 0 else 200
			deposit_amounts[cell] = fallback
			deposit_max_amounts[cell] = fallback


func get_gatherable_item(cell: Vector2i) -> StringName:
	var item := get_deposit(cell)
	return DataRegistry.ITEM_WATER if item == &"" and is_water(cell) else item


func get_deposit(cell: Vector2i) -> StringName:
	return deposits.get(cell, &"")


func get_deposit_amount(cell: Vector2i) -> int:
	if not deposits.has(cell):
		return 0
	return maxi(0, int(deposit_amounts.get(cell, 0)))


func get_deposit_max_amount(cell: Vector2i) -> int:
	if not deposits.has(cell):
		return 0
	return maxi(1, int(deposit_max_amounts.get(cell, maxi(1, get_deposit_amount(cell)))))


func get_deposit_ratio(cell: Vector2i) -> float:
	if not deposits.has(cell):
		return 0.0
	var max_amt := get_deposit_max_amount(cell)
	return clampf(float(get_deposit_amount(cell)) / float(max_amt), 0.0, 1.0)


func consume_deposit_at(cell: Vector2i, qty: int) -> Dictionary:
	if not deposits.has(cell) or qty <= 0:
		return {"consumed": 0, "depleted": false}
	var cur := get_deposit_amount(cell)
	var taken := mini(cur, qty)
	var remaining := cur - taken
	if remaining <= 0:
		deposits.erase(cell)
		deposit_amounts.erase(cell)
		deposit_max_amounts.erase(cell)
		_chunk_index_remove(deposits_by_chunk, cell)
		return {"consumed": taken, "depleted": true}
	deposit_amounts[cell] = remaining
	return {"consumed": taken, "depleted": false}


func get_deposit_cells_in_radius(start_cells: Array[Vector2i], item_id: StringName, radius: int = EXTRACTION_RADIUS_TILES) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if item_id == &"" or start_cells.is_empty():
		return result
	var min_x := start_cells[0].x
	var max_x := start_cells[0].x
	var min_y := start_cells[0].y
	var max_y := start_cells[0].y
	for c in start_cells:
		min_x = mini(min_x, c.x)
		max_x = maxi(max_x, c.x)
		min_y = mini(min_y, c.y)
		max_y = maxi(max_y, c.y)
	var max_d_sq := (float(radius) + 0.35) * (float(radius) + 0.35)
	for y in range(min_y - radius, max_y + radius + 1):
		for x in range(min_x - radius, max_x + radius + 1):
			var cand := Vector2i(x, y)
			if get_deposit(cand) != item_id:
				continue
			var cx := clampi(x, min_x, max_x)
			var cy := clampi(y, min_y, max_y)
			var dx := float(x - cx)
			var dy := float(y - cy)
			if dx * dx + dy * dy <= max_d_sq:
				result.append(cand)
	return result


func get_connected_deposit_cells(start_cells: Array[Vector2i], item_id: StringName) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if item_id == &"":
		return result
	var visited: Dictionary = {}
	var queue: Array[Vector2i] = []
	for seed_c in get_deposit_cells_in_radius(start_cells, item_id, EXTRACTION_RADIUS_TILES):
		if not visited.has(seed_c):
			visited[seed_c] = true
			queue.append(seed_c)
	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		result.append(cur)
		for dir in CARDINAL_DIRS:
			var nb := cur + dir
			if not visited.has(nb) and get_deposit(nb) == item_id:
				visited[nb] = true
				queue.append(nb)
	return result


func get_connected_deposit_totals(start_cells: Array[Vector2i], item_id: StringName) -> Dictionary:
	var cells := get_connected_deposit_cells(start_cells, item_id)
	var rem := 0
	var max_tot := 0
	for c in cells:
		rem += get_deposit_amount(c)
		max_tot += get_deposit_max_amount(c)
	return {
		"remaining": rem,
		"max_total": max_tot,
		"tile_count": cells.size(),
	}


func set_decor(cell: Vector2i, kind: StringName, variant: int = 0, scale: float = 1.0, offset: Vector2 = Vector2.ZERO) -> void:
	decor[cell] = {
		"kind": kind,
		"variant": variant,
		"scale": scale,
		"offset": offset,
	}
	_chunk_index_add(decor_by_chunk, cell)


func has_decor(cell: Vector2i) -> bool:
	return decor.has(cell)


func get_decor_kind(cell: Vector2i) -> StringName:
	if not decor.has(cell):
		return &""
	return StringName(decor[cell].get("kind", &""))


static func is_decor_kind_blocking(kind: StringName) -> bool:
	return kind in [&"ruins", &"mesa_rock", &"rock", &"dune_boulder"]


func is_blocking_decor(cell: Vector2i) -> bool:
	return has_decor(cell) and is_decor_kind_blocking(get_decor_kind(cell))


func is_fertile(cell: Vector2i) -> bool:
	return get_terrain(cell) == TERRAIN_FERTILE


func is_dune(cell: Vector2i) -> bool:
	return get_terrain(cell) == TERRAIN_DUNE


func is_rock(cell: Vector2i) -> bool:
	return get_terrain(cell) == TERRAIN_ROCK


func remove_decor(cell: Vector2i) -> Dictionary:
	if not decor.has(cell):
		return {}
	var removed: Dictionary = decor[cell]
	decor.erase(cell)
	_chunk_index_remove(decor_by_chunk, cell)
	return removed


static func get_decor_display_name_fr(kind: StringName) -> String:
	match kind:
		&"palm":
			return "Palmier"
		&"rock", &"mesa_rock":
			return "Massif rocheux"
		&"ruins":
			return "Ruines antiques"
		&"scrub", &"micro_scrub":
			return "Broussailles"
		&"bones":
			return "Ossements et bois mort"
		&"dune_boulder":
			return "Éboulis de grès"
		&"micro_grass":
			return "Herbes du Nil"
		&"micro_pebbles":
			return "Galets du désert"
		&"micro_bush":
			return "Buisson d'oasis"
	return "Obstacle naturel"


func has_road(cell: Vector2i) -> bool:
	return roads.has(cell)


func get_road_type(cell: Vector2i) -> StringName:
	return roads.get(cell, &"")


func get_road_speed_multiplier(cell: Vector2i) -> float:
	var rt := get_road_type(cell)
	if rt == ROAD_ROYAL:
		return SPEED_MULT_ROYAL
	if rt == ROAD_PAVED:
		return SPEED_MULT_PAVED
	return SPEED_MULT_DIRT


func set_road(cell: Vector2i, road_type: StringName) -> void:
	if road_type == &"":
		roads.erase(cell)
		_chunk_index_remove(roads_by_chunk, cell)
	else:
		if has_decor(cell) and not is_blocking_decor(cell):
			remove_decor(cell)
		roads[cell] = road_type
		_chunk_index_add(roads_by_chunk, cell)


func clear_road(cell: Vector2i) -> void:
	roads.erase(cell)
	_chunk_index_remove(roads_by_chunk, cell)


func has_building(cell: Vector2i) -> bool:
	return building_cells.has(cell)


func get_building_id_at(cell: Vector2i) -> int:
	return building_cells.get(cell, -1)


func occupy_building(building_id: int, cells: Array[Vector2i]) -> void:
	for cell in cells:
		if has_decor(cell) and not is_blocking_decor(cell):
			remove_decor(cell)
		building_cells[cell] = building_id


func release_building(cells: Array[Vector2i]) -> void:
	for cell in cells:
		building_cells.erase(cell)


func can_place_road(cell: Vector2i, road_type: StringName = ROAD_DIRT) -> Dictionary:
	if not is_in_bounds(cell):
		return {"ok": false, "reason_fr": "Hors de la zone de jeu", "is_upgrade": false, "existing_road": &""}
	if sector_manager != null and not sector_manager.is_cell_discovered(cell):
		return {"ok": false, "reason_fr": "Secteur voilé — explorez avec un Obélisque", "is_upgrade": false, "existing_road": &""}
	if is_water(cell):
		return {"ok": false, "reason_fr": "Impossible de tracer une route sur le Nil", "is_upgrade": false, "existing_road": &""}
	if is_rock(cell):
		return {"ok": false, "reason_fr": "Massif rocheux infranchissable", "is_upgrade": false, "existing_road": &""}
	if saplings.has(cell):
		return {"ok": false, "reason_fr": "Jeune arbre en croissance", "is_upgrade": false, "existing_road": &""}
	if get_deposit(cell) != &"":
		return {"ok": false, "reason_fr": "Impossible de tracer une route sur un gisement", "is_upgrade": false, "existing_road": &""}
	if has_building(cell):
		return {"ok": false, "reason_fr": "Case occupée par un bâtiment", "is_upgrade": false, "existing_road": &""}
	if is_blocking_decor(cell):
		return {"ok": false, "reason_fr": "Obstacle naturel (%s)" % get_decor_display_name_fr(get_decor_kind(cell)), "is_upgrade": false, "existing_road": &""}
	if has_road(cell):
		var existing := get_road_type(cell)
		if road_type == ROAD_ROYAL and (existing == ROAD_DIRT or existing == ROAD_PAVED):
			return {"ok": true, "reason_fr": "", "is_upgrade": true, "existing_road": existing}
		if road_type == ROAD_PAVED and existing == ROAD_DIRT:
			return {"ok": true, "reason_fr": "", "is_upgrade": true, "existing_road": existing}
		if existing == ROAD_ROYAL:
			return {"ok": false, "reason_fr": "Route royale déjà présente", "is_upgrade": false, "existing_road": existing}
		if existing == ROAD_PAVED:
			return {"ok": false, "reason_fr": "Route pavée déjà présente", "is_upgrade": false, "existing_road": existing}
		return {"ok": false, "reason_fr": "Route déjà présente", "is_upgrade": false, "existing_road": existing}
	return {"ok": true, "reason_fr": "", "is_upgrade": false, "existing_road": &""}


func can_place_building(data: BuildingData, origin: Vector2i, existing_count: int, deposit_display_name: String = "") -> Dictionary:
	if data == null:
		return {"ok": false, "reason_fr": "Bâtiment inconnu"}
	if data.max_count > 0 and existing_count >= data.max_count:
		return {"ok": false, "reason_fr": "Nombre maximum atteint (%d)" % data.max_count}

	var cells := data.get_occupied_cells(origin)
	var touches_required_deposit := false
	var touches_water := false

	var is_obelisk := (data.category == BuildingData.Category.EXPLORATION or data.placement_mode == BuildingData.PlacementMode.ADJACENT_TO_FOG)

	for cell in cells:
		if not is_in_bounds(cell):
			return {"ok": false, "reason_fr": "Hors de la zone de jeu"}
		if not is_obelisk and sector_manager != null and not sector_manager.is_cell_discovered(cell):
			return {"ok": false, "reason_fr": "Secteur voilé — explorez avec un Obélisque"}
		if is_water(cell):
			return {"ok": false, "reason_fr": "Ne peut pas être posé dans l'eau"}
		if is_rock(cell):
			return {"ok": false, "reason_fr": "Massif rocheux infranchissable"}
		if is_dune(cell):
			return {"ok": false, "reason_fr": "Dune instable : routes uniquement"}
		if data.category == BuildingData.Category.MONUMENT and is_fertile(cell):
			return {"ok": false, "reason_fr": "Sol alluvial trop meuble : fondez vos monuments sur le plateau désertique"}
		if has_building(cell):
			return {"ok": false, "reason_fr": "Case déjà occupée"}
		if has_road(cell):
			return {"ok": false, "reason_fr": "Route présente sur cette case"}
		if is_blocking_decor(cell):
			return {"ok": false, "reason_fr": "Obstacle naturel (%s)" % get_decor_display_name_fr(get_decor_kind(cell))}

		if saplings.has(cell):
			return {"ok": false, "reason_fr": "Jeune arbre en croissance"}
		var dep := get_deposit(cell)
		if dep != &"":
			return {"ok": false, "reason_fr": "Impossible de construire sur un gisement"}

	if data.placement_mode == BuildingData.PlacementMode.NEAR_OR_ON_DEPOSIT:
		touches_required_deposit = not get_deposit_cells_in_radius(cells, data.required_deposit_id, EXTRACTION_RADIUS_TILES).is_empty()
		if not touches_required_deposit:
			var dep_label := deposit_display_name if not deposit_display_name.is_empty() else String(data.required_deposit_id)
			return {"ok": false, "reason_fr": "Aucun gisement (%s) dans un rayon de %d cases" % [dep_label, EXTRACTION_RADIUS_TILES]}

	if data.placement_mode == BuildingData.PlacementMode.ADJACENT_TO_WATER:
		for cell in cells:
			for dir in CARDINAL_DIRS:
				if is_water(cell + dir):
					touches_water = true
					break
			if touches_water:
				break
		if not touches_water:
			return {"ok": false, "reason_fr": "Doit être posé sur la berge du Nil"}

	if data.placement_mode == BuildingData.PlacementMode.NEAR_WATER:
		var max_dist := maxi(1, data.water_proximity_range)
		for cell in cells:
			for dy in range(-max_dist, max_dist + 1):
				for dx in range(-max_dist, max_dist + 1):
					if absi(dx) + absi(dy) <= max_dist and is_water(cell + Vector2i(dx, dy)):
						touches_water = true
						break
				if touches_water:
					break
			if touches_water:
				break
		if not touches_water:
			return {"ok": false, "reason_fr": "Doit être posé près du Nil"}

	if data.placement_mode == BuildingData.PlacementMode.ADJACENT_TO_FOG:
		# Obelisks can be placed anywhere free of resources, water, decor, roads, and buildings.
		var target_sector := sector_manager.find_adjacent_hidden_sector(cells) if sector_manager != null else Vector2i(-1, -1)
		return {"ok": true, "reason_fr": "", "target_sector": target_sector}

	return {"ok": true, "reason_fr": ""}


func get_building_edge_anchor(occupied_cells: Array[Vector2i], road_cell: Vector2i) -> Vector2:
	for cell in occupied_cells:
		var delta := road_cell - cell
		if absi(delta.x) + absi(delta.y) == 1:
			var b_center := cell_to_world_center(cell)
			var r_center := cell_to_world_center(road_cell)
			return b_center.lerp(r_center, 0.48)
	return cell_to_world_center(road_cell)

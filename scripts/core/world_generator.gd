class_name WorldGenerator
extends RefCounted

## Deterministic, chunked procedural world generator for Kemet.
## Uses coherent FastNoiseLite fields + macro geographic anchors (Nile, branches, oases, veins)
## so chunks can be generated lazily on demand while guaranteeing 100% seed reproducibility
## and viable starting conditions.

var world_seed: int = 1337
var config: WorldGenConfig = null

var spawn_cell: Vector2i = Vector2i(28, 80)
var mastaba_origin: Vector2i = Vector2i(29, 78)

var generated_chunks: Dictionary = {} # Vector2i -> bool
var _nile_center_by_y: PackedFloat32Array = PackedFloat32Array()
var _nile_hw_by_y: PackedFloat32Array = PackedFloat32Array()
var _branches: Array[Dictionary] = [] # {points: PackedVector2Array, width: float}
var _oases: Array[Dictionary] = []    # {center: Vector2, rx: float, ry: float}
var _veins: Array[Dictionary] = []    # {center: Vector2, item_id: StringName, radius: float, richness: float, seed: int}

var _noise_nile: FastNoiseLite
var _noise_moisture: FastNoiseLite
var _noise_rock: FastNoiseLite
var _noise_decor: FastNoiseLite
var _noise_vein_warp: FastNoiseLite


func _init(p_seed: int = 0, p_config: WorldGenConfig = null) -> void:
	config = p_config if p_config != null else WorldGenConfig.new()
	setup_seed(p_seed)


static func parse_seed_string(seed_text: String) -> int:
	var cleaned := seed_text.strip_edges()
	if cleaned.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		return int(rng.randi_range(100000, 999999999))
	if cleaned.is_valid_int():
		return absi(int(cleaned))
	# Deterministic hash for arbitrary text seeds (e.g. "Kemet", "Pharaon")
	var h: int = 2166136261
	for i in range(cleaned.length()):
		h = int((h ^ cleaned.unicode_at(i)) * 16777619) & 0x7FFFFFFF
	return maxi(1, h)


func setup_seed(p_seed: int) -> void:
	world_seed = p_seed if p_seed > 0 else parse_seed_string("")
	generated_chunks.clear()
	_build_validated_macro_plan(world_seed)


func restore_from_save(p_seed: int, saved_chunks: Array, p_spawn: Vector2i, p_mastaba: Vector2i) -> void:
	world_seed = maxi(1, p_seed)
	generated_chunks.clear()
	_build_validated_macro_plan(world_seed)
	if p_spawn != Vector2i(-1, -1):
		spawn_cell = p_spawn
	if p_mastaba != Vector2i(-1, -1):
		mastaba_origin = p_mastaba
	for entry in saved_chunks:
		if entry is Vector2i:
			generated_chunks[entry] = true
		elif entry is Array and entry.size() >= 2:
			generated_chunks[Vector2i(int(entry[0]), int(entry[1]))] = true


func cell_to_chunk(cell: Vector2i) -> Vector2i:
	var cs := maxi(4, config.chunk_size)
	return Vector2i(
		int(floor(float(cell.x) / float(cs))),
		int(floor(float(cell.y) / float(cs)))
	)


func is_valid_chunk(chunk: Vector2i) -> bool:
	return chunk.x >= 0 and chunk.y >= 0 and chunk.x < config.world_chunks.x and chunk.y < config.world_chunks.y


func ensure_chunks_in_radius(center_cell: Vector2i, tile_radius: float, grid: WorldGrid) -> int:
	var r_i := int(ceil(tile_radius)) + 2
	var min_c := cell_to_chunk(center_cell - Vector2i(r_i, r_i))
	var max_c := cell_to_chunk(center_cell + Vector2i(r_i, r_i))
	var count := 0
	for cy in range(maxi(0, min_c.y), mini(config.world_chunks.y - 1, max_c.y) + 1):
		for cx in range(maxi(0, min_c.x), mini(config.world_chunks.x - 1, max_c.x) + 1):
			if ensure_chunk_generated(Vector2i(cx, cy), grid):
				count += 1
	return count


func ensure_chunk_generated(chunk: Vector2i, grid: WorldGrid) -> bool:
	if not is_valid_chunk(chunk) or generated_chunks.has(chunk):
		return false
	generated_chunks[chunk] = true

	var cs := config.chunk_size
	var x0 := chunk.x * cs
	var y0 := chunk.y * cs
	var x1 := x0 + cs
	var y1 := y0 + cs

	# Pre-filter veins and oases intersecting this chunk for O(1) cell checks!
	var chunk_rect := Rect2(float(x0) - 2.0, float(y0) - 2.0, float(cs) + 4.0, float(cs) + 4.0)
	var local_veins: Array[Dictionary] = []
	for v in _veins:
		var vc: Vector2 = v["center"]
		var vr: float = float(v["radius"]) + 3.0
		if chunk_rect.intersects(Rect2(vc.x - vr, vc.y - vr, vr * 2.0, vr * 2.0)):
			local_veins.append(v)

	var local_oases: Array[Dictionary] = []
	for oa in _oases:
		var oc: Vector2 = oa["center"]
		var orad: float = maxf(float(oa["rx"]), float(oa["ry"])) + 8.0
		if chunk_rect.intersects(Rect2(oc.x - orad, oc.y - orad, orad * 2.0, orad * 2.0)):
			local_oases.append(oa)

	var spawn_f := Vector2(float(spawn_cell.x) + 0.5, float(spawn_cell.y) + 0.5)
	var mastaba_rect := Rect2i(mastaba_origin - Vector2i(2, 2), Vector2i(7, 7))

	for y in range(y0, y1):
		for x in range(x0, x1):
			var cell := Vector2i(x, y)
			var cf := Vector2(float(x) + 0.5, float(y) + 0.5)

			# 1. Water: Nile main channel, western border, secondary branches, or desert oasis
			if _is_water_cell(x, y, local_oases):
				grid.set_terrain(cell, WorldGrid.TERRAIN_WATER)
				continue

			# Protect existing player structures/roads if ever re-entering
			if grid.has_building(cell) or grid.has_road(cell):
				continue

			# 2. Deposits (never inside Mastaba pad; forests never on black fertile Nile silt!)
			var dist_spawn := cf.distance_to(spawn_f)
			var in_safe_start := dist_spawn < config.starter_clearing_radius or mastaba_rect.has_point(cell)
			var in_starter_ring := dist_spawn < (config.starting_reveal_radius + 1.0) or mastaba_rect.has_point(cell)
			var placed_dep := false
			var near_vein := false
			if not mastaba_rect.has_point(cell):
				for v in local_veins:
					var vc: Vector2 = v["center"]
					var vr: float = float(v["radius"]) + 2.5
					if cf.distance_squared_to(vc) <= vr * vr:
						near_vein = true
					var cap := _vein_capacity(v, cf)
					if cap > 0:
						var item_id: StringName = v["item_id"]
						if item_id == &"raw_wood" and _classify_land_terrain(x, y, cf, local_oases, in_starter_ring, false) == WorldGrid.TERRAIN_FERTILE:
							continue
						grid.set_deposit(cell, item_id, cap, cap)
						placed_dep = true
						break
			if placed_dep:
				continue

			# 3. Soil differentiation & Natural Terrain Obstacles (Fertile Silt, Sandstone Mesas, Shifting Dunes)
			var soil := _classify_land_terrain(x, y, cf, local_oases, in_starter_ring, near_vein)
			if soil != WorldGrid.TERRAIN_SAND:
				grid.set_terrain(cell, soil)

			# 4. Permanent Ancient Ruins & Light Auto-Clearing Micro-Decor
			if in_safe_start:
				continue
			_maybe_place_decor(cell, x, y, soil, near_vein or in_starter_ring, grid)

	add_wild_resources(grid, chunk)
	return true


func add_wild_resources(grid: WorldGrid, chunk: Vector2i, reserved: Dictionary = {}) -> void:
	var start := chunk * config.chunk_size
	var pad := Rect2i(mastaba_origin - Vector2i(2, 2), Vector2i(7, 7))
	for y in range(start.y, start.y + config.chunk_size):
		var east_bank := floori(_get_nile_east_bank(y))
		var west_bank := ceili(_get_nile_west_bank(y))
		for x in range(start.x, start.x + config.chunk_size):
			var cell := Vector2i(x, y)
			if not grid.is_in_bounds(cell) or reserved.has(cell) or pad.has_point(cell):
				continue
			if grid.has_building(cell) or grid.has_road(cell) or grid.has_decor(cell) or grid.get_deposit(cell) != &"":
				continue
			if grid.is_water(cell):
				if x == east_bank and (y - spawn_cell.y) % 7 == 0 and not _is_water_cell(x + 1, y, _oases):
					grid.set_deposit(cell, &"fish", 6, 6)
				elif x == west_bank and (y - spawn_cell.y + 3) % 7 == 0 and not _is_water_cell(x - 1, y, _oases):
					grid.set_deposit(cell, &"fish", 6, 6)
				continue


func get_vein_macro_summary() -> Dictionary:
	var counts: Dictionary = {}
	var min_dists: Dictionary = {}
	var spawn_f := Vector2(float(spawn_cell.x), float(spawn_cell.y))
	for v in _veins:
		var iid: StringName = v["item_id"]
		counts[iid] = int(counts.get(iid, 0)) + 1
		var d := (v["center"] as Vector2).distance_to(spawn_f)
		if not min_dists.has(iid) or d < float(min_dists[iid]):
			min_dists[iid] = d
	return {"counts": counts, "min_dists": min_dists, "oases": _oases.size(), "branches": _branches.size()}


func get_macro_veins() -> Array[Dictionary]:
	return _veins


func validate_current_plan() -> Dictionary:
	var issues: PackedStringArray = []
	var bounds := config.get_map_bounds()

	# 1. Spawn & Mastaba must be inside bounds and dry
	for dy in range(-1, 4):
		for dx in range(-1, 4):
			var c := mastaba_origin + Vector2i(dx, dy)
			if not bounds.has_point(c):
				issues.append("Mastaba hors limites")
			elif _is_water_cell(c.x, c.y, _oases):
				issues.append("Mastaba dans l'eau")

	# 2. Nile water within starter_max_water_dist
	var spawn_f := Vector2(float(spawn_cell.x), float(spawn_cell.y))
	var bank_x := _get_nile_east_bank(spawn_cell.y)
	if absf(spawn_f.x - bank_x) > config.starter_max_water_dist:
		issues.append("Nil trop éloigné du départ")

	# 3. Essential starter resources present nearby & Era II-IV ores absent from immediate spawn
	var summary := get_vein_macro_summary()
	var counts: Dictionary = summary["counts"]
	var min_dists: Dictionary = summary["min_dists"]
	for req_start in [DataRegistry.ITEM_CLAY, DataRegistry.ITEM_PAPYRUS_REED, DataRegistry.ITEM_LIMESTONE, &"raw_wood"]:
		if not min_dists.has(req_start) or float(min_dists[req_start]) > config.starter_max_resource_dist:
			issues.append("Ressource de départ manquante : %s" % String(req_start))
	for req_far in [DataRegistry.ITEM_COPPER_ORE, DataRegistry.ITEM_TIN_ORE, DataRegistry.ITEM_GOLD_ORE]:
		if int(counts.get(req_far, 0)) < 3:
			issues.append("Trop peu de gisements : %s" % String(req_far))
		if min_dists.has(req_far) and float(min_dists[req_far]) < 20.0:
			issues.append("Minerai avancé trop proche du départ : %s" % String(req_far))

	return {
		"ok": issues.is_empty(),
		"issues": issues,
		"summary": summary,
	}


# ==============================================================================
# INTERNAL MACRO WORLD PLANNER (Deterministic from seed)
# ==============================================================================

func _build_validated_macro_plan(base_seed: int) -> void:
	for attempt in range(16):
		var try_seed := base_seed + attempt * 7919
		_plan_macro_world(try_seed)
		var check := validate_current_plan()
		if check["ok"]:
			return


func _plan_macro_world(plan_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = plan_seed

	_init_noises(plan_seed)
	var sz := config.get_map_size()
	var W := sz.x
	var H := sz.y

	# 1. Meandering Nile River splitting the map into East Bank (Eras I-II) & West Bank (Eras III-IV)
	_nile_center_by_y.resize(H)
	_nile_hw_by_y.resize(H)
	var min_cx := maxf(24.0, float(W) * 0.40)
	var max_cx := minf(float(W) - 24.0, float(W) * 0.60)
	for y in range(H):
		var n_pos := _noise_nile.get_noise_1d(float(y) * 1.15)
		var n_w := _noise_nile.get_noise_1d(float(y) * 2.4 + 410.0)
		var cx := clampf(config.nile_base_x + n_pos * config.nile_meander_amp, min_cx, max_cx)
		var hw := lerpf(config.nile_half_width_min, config.nile_half_width_max, clampf(n_w * 0.5 + 0.5, 0.0, 1.0))
		_nile_center_by_y[y] = cx
		_nile_hw_by_y[y] = hw

	# 2. Pick natural Starter Spawn & Mastaba on open eastern floodplain near center Y
	var start_y := clampi(int(H * 0.5) + rng.randi_range(-12, 12), 20, H - 21)
	var east_bank := int(ceil(_get_nile_east_bank(start_y)))
	spawn_cell = Vector2i(east_bank + 10, start_y)
	mastaba_origin = Vector2i(east_bank + 11, start_y - 2)
	var spawn_f := Vector2(float(spawn_cell.x) + 0.5, float(spawn_cell.y) + 0.5)

	# 3. Secondary Nile Branches curving organically eastward (away from spawn clearing!)
	_branches.clear()
	for b_idx in range(config.secondary_branch_count):
		var by: int = int(lerpf(18.0, float(H - 18), (float(b_idx) + 0.5) / float(maxi(1, config.secondary_branch_count)))) + rng.randi_range(-10, 10)
		by = clampi(by, 14, H - 14)
		if abs(by - start_y) < 18:
			by = clampi(start_y + (22 if b_idx % 2 == 0 else -22), 14, H - 14)
		var bx := _get_nile_east_bank(by) - 1.0
		var pts := PackedVector2Array()
		var cur := Vector2(bx, float(by))
		var branch_len := rng.randi_range(18, 34)
		var drift_y := rng.randf_range(-0.35, 0.35)
		for step in range(branch_len):
			pts.append(cur)
			var bend := _noise_nile.get_noise_2d(cur.x * 2.2, cur.y * 2.2) * 0.65
			cur += Vector2(1.0, clampf(drift_y + bend, -0.75, 0.75)).normalized() * 1.4
			if cur.x >= float(W - 14) or cur.y < 10.0 or cur.y > float(H - 10):
				break
		_branches.append({"points": pts, "width": rng.randf_range(1.6, 2.5)})

	# 4. Desert Oases scattered organically across BOTH East and West banks
	_oases.clear()
	for _oi in range(config.oasis_count * 8):
		if _oases.size() >= config.oasis_count:
			break
		var on_west := (_oases.size() % 2 == 1)
		var oy := rng.randf_range(14.0, float(H - 14))
		var ox := 0.0
		if on_west:
			var wb := _get_nile_west_bank(int(oy))
			ox = rng.randf_range(14.0, maxf(18.0, wb - 14.0))
		else:
			var eb := _get_nile_east_bank(int(oy))
			ox = rng.randf_range(minf(float(W - 18), eb + 20.0), float(W - 14))
		var oc := Vector2(ox, oy)
		if oc.distance_to(spawn_f) < 28.0:
			continue
		var too_close := false
		for prev in _oases:
			if oc.distance_to(prev["center"] as Vector2) < 24.0:
				too_close = true
				break
		if too_close:
			continue
		_oases.append({
			"center": oc,
			"rx": rng.randf_range(3.0, 4.6),
			"ry": rng.randf_range(2.4, 4.0),
		})

	# 5. Guaranteed Starter Era-I Veins (compact early-game patches so expansion becomes necessary!)
	_veins.clear()
	# Starter Papyrus Reeds hugging Nile bank near spawn
	var reed_y := clampi(start_y + (rng.randi_range(5, 9) if rng.randf() > 0.5 else -rng.randi_range(5, 9)), 12, H - 12)
	_add_vein(Vector2(_get_nile_east_bank(reed_y) + 2.2, float(reed_y)), DataRegistry.ITEM_PAPYRUS_REED, rng.randf_range(1.45, 1.75), 0.65, rng.randi())

	# Starter Wet Clay on floodplain near spawn (opposite side from reeds)
	var clay_sign := -1 if reed_y > start_y else 1
	var clay_y := clampi(start_y + clay_sign * rng.randi_range(5, 8), 12, H - 12)
	_add_vein(Vector2(_get_nile_east_bank(clay_y) + 5.8, float(clay_y)), DataRegistry.ITEM_CLAY, rng.randf_range(1.55, 1.85), 0.65, rng.randi())

	# Starter Limestone outcrop east/north-east of Mastaba
	var lime_ang := rng.randf_range(-1.1, 1.1)
	var lime_dist := rng.randf_range(12.5, 16.5)
	var lime_c := Vector2(
		clampf(spawn_f.x + cos(lime_ang) * lime_dist, float(east_bank + 10), float(W - 14)),
		clampf(spawn_f.y + sin(lime_ang) * lime_dist, 14.0, float(H - 14))
	)
	_add_vein(lime_c, DataRegistry.ITEM_LIMESTONE, rng.randf_range(1.50, 1.80), 0.65, rng.randi())

	# 6. Macro World Resource Veins (Compact <= 4x4 footprints so a full 8-extractor + 4-corner ring always fits!)
	# 6a. Wetlands: Extra Reeds & Clay along BOTH Nile banks, secondary branches, and oases
	for i in range(config.extra_reed_veins):
		var ry := rng.randi_range(10, H - 10)
		var rc := Vector2(_get_nile_west_bank(ry) - rng.randf_range(2.0, 3.6), float(ry)) if (i % 2 == 1) else Vector2(_get_nile_east_bank(ry) + rng.randf_range(1.8, 3.4), float(ry))
		if rc.distance_to(spawn_f) > 22.0:
			_try_add_vein(rc, DataRegistry.ITEM_PAPYRUS_REED, rng.randf_range(1.45, 1.90), spawn_f, rng)
	for i in range(config.extra_clay_veins):
		var cy := rng.randi_range(10, H - 10)
		var cc := Vector2(_get_nile_west_bank(cy) - rng.randf_range(4.5, 10.5), float(cy)) if (i % 2 == 1) else Vector2(_get_nile_east_bank(cy) + rng.randf_range(4.5, 10.5), float(cy))
		if cc.distance_to(spawn_f) > 22.0:
			_try_add_vein(cc, DataRegistry.ITEM_CLAY, rng.randf_range(1.50, 1.95), spawn_f, rng)
	for oa in _oases:
		var oc: Vector2 = oa["center"]
		var ang1 := rng.randf_range(0.0, TAU)
		_try_add_vein(oc + Vector2(cos(ang1), sin(ang1)) * (float(oa["rx"]) + 2.4), DataRegistry.ITEM_PAPYRUS_REED, rng.randf_range(1.45, 1.85), spawn_f, rng)
		_try_add_vein(oc - Vector2(cos(ang1), sin(ang1)) * (float(oa["rx"]) + 3.2), DataRegistry.ITEM_CLAY, rng.randf_range(1.50, 1.90), spawn_f, rng)

	# 6b. Limestone across both banks (East for Eras I-II + West for Era III-IV outposts)
	_scatter_biome_veins(DataRegistry.ITEM_LIMESTONE, maxi(3, config.limestone_veins / 2), 20.0, float(W), 0.05, 1.55, 1.95, spawn_f, rng, 0)
	_scatter_biome_veins(DataRegistry.ITEM_LIMESTONE, maxi(2, config.limestone_veins - config.limestone_veins / 2), 20.0, float(W), 0.05, 1.55, 1.95, spawn_f, rng, 1)
	# 6c. Copper strictly on East Bank (Era II homeland!)
	_scatter_biome_veins(DataRegistry.ITEM_COPPER_ORE, config.copper_veins, config.copper_min_dist, float(W), -0.15, 1.55, 1.95, spawn_f, rng, 0)
	# 6d. Tin strictly on West Bank (Era III — requires crossing the Nile by boat!)
	_scatter_biome_veins(DataRegistry.ITEM_TIN_ORE, config.tin_veins, config.tin_min_dist, float(W), -0.10, 1.50, 1.95, spawn_f, rng, 1)
	# 6e. Gold strictly on West Bank (Era IV — deep western frontier across the Nile!)
	_scatter_biome_veins(DataRegistry.ITEM_GOLD_ORE, config.gold_veins, config.gold_min_dist, float(W), -0.05, 1.50, 1.90, spawn_f, rng, 1)

	# Plan wood on both banks so West Bank outposts can also harvest timber.
	var sign_y := -1.0 if lime_c.y > spawn_f.y else 1.0
	_add_vein(spawn_f + Vector2(4.0, sign_y * 10.0), &"raw_wood", 1.75, 0.85, rng.randi())
	for y in range(8, H - 6, 13):
		var east_b := Vector2(_get_nile_east_bank(y) + rng.randf_range(6.5, 10.5), y)
		if east_b.distance_to(spawn_f) > 16.0:
			_add_vein(east_b, &"raw_wood", rng.randf_range(1.45, 1.90), 1.05, rng.randi())
		var west_b := Vector2(_get_nile_west_bank(y) - rng.randf_range(6.5, 10.5), y)
		if west_b.x > 8.0:
			_add_vein(west_b, &"raw_wood", rng.randf_range(1.45, 1.90), 1.05, rng.randi())
	for oasis in _oases:
		var center: Vector2 = oasis["center"]
		for side in [-1, 1]:
			var edge := center + Vector2(0, side * (float(oasis["ry"]) + 3.2))
			_add_vein(edge, &"raw_wood", 1.80, 1.25, rng.randi())


func _vein_capacity(v: Dictionary, cf: Vector2) -> int:
	if v.has("bounds"):
		var cell := Vector2i(int(floorf(cf.x)), int(floorf(cf.y)))
		var bounds: Rect2i = v["bounds"]
		if not bounds.has_point(cell):
			return 0
	var radius := float(v["radius"])
	var d := cf.distance_to(v["center"])
	if d > radius * 1.32:
		return 0
	var warp := _noise_vein_warp.get_noise_2d(floorf(cf.x) + float(v["seed"]) * 0.13, floorf(cf.y)) * (radius * 0.30)
	if d + warp > radius:
		return 0
	var bonus := clampf(1.25 - d / maxf(radius, 1.0) * 0.45, 0.75, 1.30)
	return maxi(45, roundi(config.get_base_capacity(v["item_id"]) * float(v["richness"]) * bonus))


func restore_legacy_groves(grid: WorldGrid, reserved: Dictionary) -> void:
	for vein in _veins:
		if vein["item_id"] != &"raw_wood":
			continue
		var center := Vector2i(vein["center"])
		var reach := ceili(float(vein["radius"]) * 1.42)
		for y in range(center.y - reach, center.y + reach + 1):
			for x in range(center.x - reach, center.x + reach + 1):
				var cell := Vector2i(x, y)
				if not grid.is_in_bounds(cell) or not generated_chunks.has(cell_to_chunk(cell)):
					continue
				if reserved.has(cell) or grid.is_water(cell) or grid.has_road(cell) or grid.has_building(cell):
					continue
				if grid.has_decor(cell) or grid.get_deposit(cell) != &"":
					continue
				var cap := _vein_capacity(vein, Vector2(cell) + Vector2.ONE * 0.5)
				if cap > 0 and grid.get_terrain(cell) != WorldGrid.TERRAIN_FERTILE:
					grid.set_deposit(cell, &"raw_wood", cap, cap)


func _scatter_biome_veins(item_id: StringName, target_count: int, min_dist: float, max_dist: float, min_rock: float, r_min: float, r_max: float, spawn_f: Vector2, rng: RandomNumberGenerator, bank_filter: int = -1) -> void:
	var sz := config.get_map_size()
	var placed := 0
	var attempts := 0
	while placed < target_count and attempts < target_count * 60:
		attempts += 1
		var cy := rng.randf_range(10.0, float(sz.y - 10))
		var cx := 0.0
		if bank_filter == 0:
			var eb := _get_nile_east_bank(int(cy))
			cx = rng.randf_range(minf(float(sz.x - 12), eb + 6.0), float(sz.x - 10))
		elif bank_filter == 1:
			var wb := _get_nile_west_bank(int(cy))
			cx = rng.randf_range(10.0, maxf(12.0, wb - 6.0))
		else:
			cx = rng.randf_range(10.0, float(sz.x - 10))
		var c := Vector2(cx, cy)
		var d := c.distance_to(spawn_f)
		if d < min_dist or d > max_dist:
			continue
		if _is_water_cell(int(cx), int(cy), _oases):
			continue
		# Prefer rocky regions for limestone/ores (relax on late attempts so we never fail)
		if attempts < target_count * 30:
			var rock_val := _noise_rock.get_noise_2d(cx, cy)
			if rock_val < min_rock:
				continue
		if _try_add_vein(c, item_id, rng.randf_range(r_min, r_max), spawn_f, rng):
			placed += 1


func _try_add_vein(center: Vector2, item_id: StringName, radius: float, spawn_f: Vector2, rng: RandomNumberGenerator) -> bool:
	for existing in _veins:
		var ec: Vector2 = existing["center"]
		var min_sep := maxf(float(existing["radius"]) + radius + 6.5, 9.5)
		if center.distance_to(ec) < min_sep:
			return false
	var dist := center.distance_to(spawn_f)
	var richness := 1.0 + dist * config.richness_distance_scale * rng.randf_range(0.85, 1.25)
	_add_vein(center, item_id, radius, richness, rng.randi())
	return true


func _add_vein(center: Vector2, item_id: StringName, radius: float, richness: float, v_seed: int) -> void:
	# Strictly guarantee every deposit cluster fits inside a 4x4 tile box (so a symmetric 2x2 ring always fits).
	var bx := int(floorf(center.x)) - 2
	var by := int(floorf(center.y)) - 2
	var bounds := Rect2i(bx, by, 4, 4)
	var aligned_center := Vector2(float(bx) + 2.0, float(by) + 2.0)
	_veins.append({
		"center": aligned_center,
		"bounds": bounds,
		"item_id": item_id,
		"radius": clampf(radius, 1.35, 1.95),
		"richness": richness,
		"seed": v_seed,
	})


func _init_noises(plan_seed: int) -> void:
	_noise_nile = FastNoiseLite.new()
	_noise_nile.seed = plan_seed + 101
	_noise_nile.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_nile.frequency = 0.022
	_noise_nile.fractal_octaves = 3

	_noise_moisture = FastNoiseLite.new()
	_noise_moisture.seed = plan_seed + 211
	_noise_moisture.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_moisture.frequency = 0.030
	_noise_moisture.fractal_octaves = 3

	_noise_rock = FastNoiseLite.new()
	_noise_rock.seed = plan_seed + 307
	_noise_rock.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_rock.frequency = 0.028
	_noise_rock.fractal_octaves = 4

	_noise_decor = FastNoiseLite.new()
	_noise_decor.seed = plan_seed + 409
	_noise_decor.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_decor.frequency = 0.11
	_noise_decor.fractal_octaves = 2

	_noise_vein_warp = FastNoiseLite.new()
	_noise_vein_warp.seed = plan_seed + 521
	_noise_vein_warp.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_vein_warp.frequency = 0.24
	_noise_vein_warp.fractal_octaves = 2


func _get_nile_east_bank(y: int) -> float:
	if _nile_center_by_y.is_empty():
		return config.nile_base_x + 3.0
	var cy := clampi(y, 0, _nile_center_by_y.size() - 1)
	return _nile_center_by_y[cy] + _nile_hw_by_y[cy]


func _get_nile_west_bank(y: int) -> float:
	if _nile_center_by_y.is_empty():
		return config.nile_base_x - 3.0
	var cy := clampi(y, 0, _nile_center_by_y.size() - 1)
	return _nile_center_by_y[cy] - _nile_hw_by_y[cy]


func get_nile_center_x(y: int) -> float:
	if _nile_center_by_y.is_empty():
		return config.nile_base_x
	var cy := clampi(y, 0, _nile_center_by_y.size() - 1)
	return _nile_center_by_y[cy]


## Returns 0 for East Bank (starting homeland, Eras I-II) and 1 for West Bank (across the Nile, Eras III-IV).
func get_bank_for_cell(cell: Vector2i) -> int:
	return 0 if float(cell.x) >= get_nile_center_x(cell.y) else 1


func find_opposite_bank_landing_cell(grid: WorldGrid, from_cell: Vector2i) -> Vector2i:
	if grid == null:
		return from_cell
	var from_bank := get_bank_for_cell(from_cell)
	var target_x := int(floor(_get_nile_west_bank(from_cell.y))) - 1 if from_bank == 0 else int(ceil(_get_nile_east_bank(from_cell.y))) + 1
	var step_x := -1 if from_bank == 0 else 1
	for dy: int in [0, -1, 1, -2, 2, -3, 3, -4, 4]:
		var y: int = from_cell.y + dy
		for off in range(0, 8):
			var c := Vector2i(target_x + step_x * off, y)
			if not grid.is_in_bounds(c):
				continue
			if not grid.is_water(c) and not grid.is_rock(c) and not grid.has_building(c) and not grid.is_blocking_decor(c) and grid.get_deposit(c) == &"":
				return c
	return Vector2i(target_x, from_cell.y)


func _is_water_cell(x: int, y: int, local_oases: Array[Dictionary]) -> bool:
	if y >= 0 and y < _nile_center_by_y.size():
		var cx := _nile_center_by_y[y]
		var hw := _nile_hw_by_y[y]
		if absf(float(x) - cx) <= hw:
			return true

	var cf := Vector2(float(x) + 0.5, float(y) + 0.5)
	for oa in local_oases:
		var oc: Vector2 = oa["center"]
		var rx: float = float(oa["rx"])
		var ry: float = float(oa["ry"])
		var dx := (cf.x - oc.x) / rx
		var dy := (cf.y - oc.y) / ry
		if dx * dx + dy * dy <= 1.0:
			return true

	for br in _branches:
		var pts: PackedVector2Array = br["points"]
		var bw: float = float(br["width"])
		var bw2 := bw * bw
		for p in pts:
			if cf.distance_squared_to(p) <= bw2:
				return true

	return false


func _min_oasis_norm_dist(cf: Vector2, local_oases: Array[Dictionary]) -> float:
	var best := 999.0
	for oa in local_oases:
		var oc: Vector2 = oa["center"]
		var rx: float = maxf(1.0, float(oa["rx"]))
		var ry: float = maxf(1.0, float(oa["ry"]))
		var dx := (cf.x - oc.x) / rx
		var dy := (cf.y - oc.y) / ry
		var d := sqrt(dx * dx + dy * dy)
		if d < best:
			best = d
	return best


func _is_near_branch(cf: Vector2, extra_margin: float) -> bool:
	for br in _branches:
		var pts: PackedVector2Array = br["points"]
		var r := float(br["width"]) + extra_margin
		var r2 := r * r
		for p in pts:
			if cf.distance_squared_to(p) <= r2:
				return true
	return false


func _classify_land_terrain(x: int, y: int, cf: Vector2, local_oases: Array[Dictionary], in_safe_start: bool, near_vein: bool) -> StringName:
	var dist_nile := minf(absf(float(x) - _get_nile_east_bank(y)), absf(float(x) - _get_nile_west_bank(y)))
	var moist_n := _noise_moisture.get_noise_2d(float(x), float(y))
	var oasis_d := _min_oasis_norm_dist(cf, local_oases)

	# 1. Fertile black Nile silt ("Kemet") along riverbanks, branches, and oasis rims (never under Mastaba pad).
	var mastaba_rect := Rect2i(mastaba_origin - Vector2i(2, 2), Vector2i(7, 7))
	if not mastaba_rect.has_point(Vector2i(x, y)):
		if in_safe_start:
			if dist_nile <= 1.1:
				return WorldGrid.TERRAIN_FERTILE
		else:
			var nile_fertile_w := 3.0 + moist_n * 1.2
			if dist_nile <= nile_fertile_w or oasis_d <= 1.45 or _is_near_branch(cf, 2.2):
				return WorldGrid.TERRAIN_FERTILE

	if in_safe_start or near_vein:
		return WorldGrid.TERRAIN_SAND

	# 2. Impassable Sandstone Mesas / Cliff Outcrops in dry inland highlands.
	if dist_nile > 13.0 and oasis_d > 2.05 and not _is_near_branch(cf, 5.0):
		var rock_n := _noise_rock.get_noise_2d(float(x), float(y))
		if rock_n > 0.45:
			return WorldGrid.TERRAIN_ROCK

	# 3. Shifting Sahara Sand Dunes (Erg) in deep desert — roads allowed, buildings blocked.
	if dist_nile > 15.0 and oasis_d > 1.95 and not _is_near_branch(cf, 4.5):
		if moist_n < -0.33:
			return WorldGrid.TERRAIN_DUNE

	return WorldGrid.TERRAIN_SAND


func _cell_hash(x: int, y: int) -> int:
	var h := int(x * 73856093) ^ int(y * 19349663) ^ int(world_seed * 83492791)
	h = ((h >> 16) ^ h) * 0x45d9f3b
	h = ((h >> 16) ^ h) * 0x45d9f3b
	return absi((h >> 16) ^ h)


func _maybe_place_decor(cell: Vector2i, x: int, y: int, soil: StringName, near_vein: bool, grid: WorldGrid) -> void:
	if soil == WorldGrid.TERRAIN_ROCK or soil == WorldGrid.TERRAIN_DUNE:
		return
	var h := _cell_hash(x, y)
	var dec_n := _noise_decor.get_noise_2d(float(x), float(y))
	var variant := h % 4
	var ox := (float((h >> 4) % 100) / 50.0 - 1.0) * 8.0
	var oy := (float((h >> 11) % 100) / 50.0 - 1.0) * 8.0
	var sc := 0.86 + (float((h >> 18) % 100) / 100.0) * 0.28

	# Permanent blocking Ancient Ruins landmarks (sparse, never near deposits)
	if soil == WorldGrid.TERRAIN_SAND and not near_vein and dec_n > 0.42 and (h % 53) == 0:
		grid.set_decor(cell, &"ruins", variant, 0.95 + (float((h >> 18) % 30) / 100.0), Vector2(ox * 0.4, oy * 0.4))
		return

	# Light auto-clearing micro-decor for visual richness (automatically vanishes on build/road!)
	if soil == WorldGrid.TERRAIN_FERTILE:
		if dec_n > 0.08 and (h % 9) == 0:
			var kind := &"micro_grass" if (h % 3) != 0 else &"micro_bush"
			grid.set_decor(cell, kind, variant, sc, Vector2(ox, oy))
	elif soil == WorldGrid.TERRAIN_SAND:
		if dec_n > 0.16 and (h % 14) == 0:
			var kind := &"micro_scrub" if (h % 2) == 0 else &"micro_pebbles"
			grid.set_decor(cell, kind, variant, sc, Vector2(ox, oy))

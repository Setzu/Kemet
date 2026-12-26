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

			# 2. Deposits (never inside Mastaba pad!)
			var placed_dep := false
			if not mastaba_rect.has_point(cell):
				for v in local_veins:
					var vc: Vector2 = v["center"]
					var vr: float = float(v["radius"])
					var d := cf.distance_to(vc)
					var warp := _noise_vein_warp.get_noise_2d(float(x) + float(v["seed"]) * 0.13, float(y)) * (vr * 0.42)
					if d + warp <= vr:
						var item_id: StringName = v["item_id"]
						var base_cap := config.get_base_capacity(item_id)
						var core_bonus := clampf(1.25 - (d / maxf(vr, 1.0)) * 0.45, 0.75, 1.30)
						var cap := maxi(80, int(round(float(base_cap) * float(v["richness"]) * core_bonus)))
						grid.set_deposit(cell, item_id, cap, cap)
						placed_dep = true
						break
			if placed_dep:
				continue

			# 3. Natural Biome Decor (clustered organically by coherent noise, clear around spawn!)
			if cf.distance_to(spawn_f) < config.starter_clearing_radius or mastaba_rect.has_point(cell):
				continue
			_maybe_place_decor(cell, x, y, local_oases, grid)

	add_wild_resources(grid, chunk)
	return true


func add_wild_resources(grid: WorldGrid, chunk: Vector2i, reserved: Dictionary = {}) -> void:
	var start := chunk * config.chunk_size
	var pad := Rect2i(mastaba_origin - Vector2i(2, 2), Vector2i(7, 7))
	for y in range(start.y, start.y + config.chunk_size):
		var bank := floori(_get_nile_east_bank(y))
		for x in range(start.x, start.x + config.chunk_size):
			var cell := Vector2i(x, y)
			if not grid.is_in_bounds(cell) or reserved.has(cell) or pad.has_point(cell):
				continue
			if grid.has_building(cell) or grid.has_road(cell) or grid.has_decor(cell) or grid.get_deposit(cell) != &"":
				continue
			if grid.is_water(cell):
				if x == bank and (y - spawn_cell.y) % 7 == 0 and not _is_water_cell(x + 1, y, _oases):
					grid.set_deposit(cell, &"fish", 6, 6)
				continue
			var distance := cell.distance_to(spawn_cell)
			if distance < config.starter_clearing_radius:
				continue
			var roll := posmod(hash(Vector3i(x, y, world_seed)), 1000)
			var near_start := distance <= config.starting_reveal_radius
			if x - bank <= 12 or near_start:
				if roll < (34 if near_start else 14):
					grid.set_deposit(cell, &"raw_wood", 10, 10)
				elif roll < (60 if near_start else 24):
					grid.set_deposit(cell, &"dates", 8, 8)
			if x - bank > 4 and roll >= (975 if near_start else 995):
				grid.set_deposit(cell, &"sand", 12, 12)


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
	for req_start in [DataRegistry.ITEM_CLAY, DataRegistry.ITEM_PAPYRUS_REED, DataRegistry.ITEM_LIMESTONE]:
		if not min_dists.has(req_start) or float(min_dists[req_start]) > config.starter_max_resource_dist:
			issues.append("Ressource de départ manquante : %s" % String(req_start))
	for req_far in [DataRegistry.ITEM_COPPER_ORE, DataRegistry.ITEM_TIN_ORE, DataRegistry.ITEM_GOLD_ORE]:
		if int(counts.get(req_far, 0)) < 3:
			issues.append("Trop peu de gisements : %s" % String(req_far))
		if min_dists.has(req_far) and float(min_dists[req_far]) < 22.0:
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

	# 1. Meandering Nile River along western region
	_nile_center_by_y.resize(H)
	_nile_hw_by_y.resize(H)
	for y in range(H):
		var n_pos := _noise_nile.get_noise_1d(float(y) * 1.15)
		var n_w := _noise_nile.get_noise_1d(float(y) * 2.4 + 410.0)
		var cx := clampf(config.nile_base_x + n_pos * config.nile_meander_amp, 8.0, 28.0)
		var hw := lerpf(config.nile_half_width_min, config.nile_half_width_max, clampf(n_w * 0.5 + 0.5, 0.0, 1.0))
		_nile_center_by_y[y] = cx
		_nile_hw_by_y[y] = hw

	# 2. Pick natural Starter Spawn & Mastaba on open eastern floodplain near center Y
	var start_y := clampi(int(H * 0.5) + rng.randi_range(-16, 16), 24, H - 25)
	var east_bank := int(ceil(_get_nile_east_bank(start_y)))
	spawn_cell = Vector2i(east_bank + 10, start_y)
	mastaba_origin = Vector2i(east_bank + 11, start_y - 2)
	var spawn_f := Vector2(float(spawn_cell.x) + 0.5, float(spawn_cell.y) + 0.5)

	# 3. Secondary Nile Branches curving organically eastward (away from spawn clearing!)
	_branches.clear()
	for b_idx in range(config.secondary_branch_count):
		var by: int = int(lerpf(22.0, float(H - 22), (float(b_idx) + 0.5) / float(maxi(1, config.secondary_branch_count)))) + rng.randi_range(-14, 14)
		by = clampi(by, 18, H - 18)
		if abs(by - start_y) < 22:
			by = clampi(start_y + (28 if b_idx % 2 == 0 else -28), 18, H - 18)
		var bx := _get_nile_east_bank(by) - 1.0
		var pts := PackedVector2Array()
		var cur := Vector2(bx, float(by))
		var branch_len := rng.randi_range(26, 48)
		var drift_y := rng.randf_range(-0.35, 0.35)
		for step in range(branch_len):
			pts.append(cur)
			var bend := _noise_nile.get_noise_2d(cur.x * 2.2, cur.y * 2.2) * 0.65
			cur += Vector2(1.0, clampf(drift_y + bend, -0.75, 0.75)).normalized() * 1.4
			if cur.x >= float(W - 14) or cur.y < 10.0 or cur.y > float(H - 10):
				break
		_branches.append({"points": pts, "width": rng.randf_range(1.6, 2.5)})

	# 4. Desert Oases scattered organically across mid-to-far desert
	_oases.clear()
	for _oi in range(config.oasis_count * 4):
		if _oases.size() >= config.oasis_count:
			break
		var ox := rng.randf_range(float(east_bank + 38), float(W - 20))
		var oy := rng.randf_range(18.0, float(H - 18))
		var oc := Vector2(ox, oy)
		if oc.distance_to(spawn_f) < 36.0:
			continue
		var too_close := false
		for prev in _oases:
			if oc.distance_to(prev["center"] as Vector2) < 34.0:
				too_close = true
				break
		if too_close:
			continue
		_oases.append({
			"center": oc,
			"rx": rng.randf_range(3.2, 5.2),
			"ry": rng.randf_range(2.6, 4.4),
		})

	# 5. Guaranteed Starter Era-I Veins (organic positions around spawn, never identical!)
	_veins.clear()
	# Starter Papyrus Reeds hugging Nile bank near spawn
	var reed_y := clampi(start_y + (rng.randi_range(5, 9) if rng.randf() > 0.5 else -rng.randi_range(5, 9)), 12, H - 12)
	_add_vein(Vector2(_get_nile_east_bank(reed_y) + 2.2, float(reed_y)), DataRegistry.ITEM_PAPYRUS_REED, rng.randf_range(2.3, 2.8), 1.0, rng.randi())

	# Starter Wet Clay on floodplain near spawn (opposite side from reeds)
	var clay_sign := -1 if reed_y > start_y else 1
	var clay_y := clampi(start_y + clay_sign * rng.randi_range(5, 8), 12, H - 12)
	_add_vein(Vector2(_get_nile_east_bank(clay_y) + 5.8, float(clay_y)), DataRegistry.ITEM_CLAY, rng.randf_range(2.8, 3.3), 1.0, rng.randi())

	# Starter Limestone outcrop east/north-east of Mastaba
	var lime_ang := rng.randf_range(-1.1, 1.1)
	var lime_dist := rng.randf_range(12.5, 16.5)
	var lime_c := Vector2(
		clampf(spawn_f.x + cos(lime_ang) * lime_dist, float(east_bank + 10), float(W - 14)),
		clampf(spawn_f.y + sin(lime_ang) * lime_dist, 14.0, float(H - 14))
	)
	_add_vein(lime_c, DataRegistry.ITEM_LIMESTONE, rng.randf_range(2.5, 3.0), 1.0, rng.randi())

	# 6. Macro World Resource Veins (Geography + Progressive Distance + Varying Size/Richness!)
	# 6a. Wetlands: Extra Reeds & Clay along Nile banks, secondary branches, and oases
	for _i in range(config.extra_reed_veins):
		var ry := rng.randi_range(10, H - 10)
		var rc := Vector2(_get_nile_east_bank(ry) + rng.randf_range(1.8, 3.4), float(ry))
		if rc.distance_to(spawn_f) > 15.0:
			_try_add_vein(rc, DataRegistry.ITEM_PAPYRUS_REED, rng.randf_range(2.1, 3.2), spawn_f, rng)
	for _i in range(config.extra_clay_veins):
		var cy := rng.randi_range(10, H - 10)
		var cc := Vector2(_get_nile_east_bank(cy) + rng.randf_range(4.5, 10.5), float(cy))
		if cc.distance_to(spawn_f) > 16.0:
			_try_add_vein(cc, DataRegistry.ITEM_CLAY, rng.randf_range(2.5, 4.0), spawn_f, rng)
	for oa in _oases:
		var oc: Vector2 = oa["center"]
		var ang1 := rng.randf_range(0.0, TAU)
		_try_add_vein(oc + Vector2(cos(ang1), sin(ang1)) * (float(oa["rx"]) + 2.4), DataRegistry.ITEM_PAPYRUS_REED, rng.randf_range(1.9, 2.6), spawn_f, rng)
		_try_add_vein(oc - Vector2(cos(ang1), sin(ang1)) * (float(oa["rx"]) + 3.2), DataRegistry.ITEM_CLAY, rng.randf_range(2.3, 3.2), spawn_f, rng)

	# 6b. Limestone in rocky regions across the whole desert
	_scatter_biome_veins(DataRegistry.ITEM_LIMESTONE, config.limestone_veins, 22.0, float(W), 0.05, 2.6, 4.2, spawn_f, rng)
	# 6c. Copper requiring first exploration wave
	_scatter_biome_veins(DataRegistry.ITEM_COPPER_ORE, config.copper_veins, config.copper_min_dist, float(W), -0.15, 2.5, 4.4, spawn_f, rng)
	# 6d. Tin rarer and deeper
	_scatter_biome_veins(DataRegistry.ITEM_TIN_ORE, config.tin_veins, config.tin_min_dist, float(W), -0.10, 2.4, 4.2, spawn_f, rng)
	# 6e. Gold rare & distant — huge rich veins rewarding expansion!
	_scatter_biome_veins(DataRegistry.ITEM_GOLD_ORE, config.gold_veins, config.gold_min_dist, float(W), -0.05, 2.4, 4.0, spawn_f, rng)


func _scatter_biome_veins(item_id: StringName, target_count: int, min_dist: float, max_dist: float, min_rock: float, r_min: float, r_max: float, spawn_f: Vector2, rng: RandomNumberGenerator) -> void:
	var sz := config.get_map_size()
	var placed := 0
	var attempts := 0
	while placed < target_count and attempts < target_count * 35:
		attempts += 1
		var cx := rng.randf_range(24.0, float(sz.x - 10))
		var cy := rng.randf_range(10.0, float(sz.y - 10))
		var c := Vector2(cx, cy)
		var d := c.distance_to(spawn_f)
		if d < min_dist or d > max_dist:
			continue
		if _is_water_cell(int(cx), int(cy), _oases):
			continue
		# Prefer rocky regions for limestone/ores (relax on late attempts so we never fail)
		if attempts < target_count * 22:
			var rock_val := _noise_rock.get_noise_2d(cx, cy)
			if rock_val < min_rock:
				continue
		if _try_add_vein(c, item_id, rng.randf_range(r_min, r_max), spawn_f, rng):
			placed += 1


func _try_add_vein(center: Vector2, item_id: StringName, radius: float, spawn_f: Vector2, rng: RandomNumberGenerator) -> bool:
	for existing in _veins:
		var ec: Vector2 = existing["center"]
		var min_sep := float(existing["radius"]) + radius + 5.5
		if center.distance_to(ec) < min_sep:
			return false
	var dist := center.distance_to(spawn_f)
	var richness := 1.0 + dist * config.richness_distance_scale * rng.randf_range(0.85, 1.25)
	_add_vein(center, item_id, radius, richness, rng.randi())
	return true


func _add_vein(center: Vector2, item_id: StringName, radius: float, richness: float, v_seed: int) -> void:
	_veins.append({
		"center": center,
		"item_id": item_id,
		"radius": radius,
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
		return config.nile_base_x + 4.0
	var cy := clampi(y, 0, _nile_center_by_y.size() - 1)
	return _nile_center_by_y[cy] + _nile_hw_by_y[cy]


func _is_water_cell(x: int, y: int, local_oases: Array[Dictionary]) -> bool:
	if y >= 0 and y < _nile_center_by_y.size():
		var east_b := _nile_center_by_y[y] + _nile_hw_by_y[y]
		if float(x) <= east_b:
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


func _maybe_place_decor(cell: Vector2i, x: int, y: int, local_oases: Array[Dictionary], grid: WorldGrid) -> void:
	# Deterministic per-cell hash in [0, 1)
	var h := int((x * 374761393 + y * 668265263 + world_seed * 1442695041) & 0x7FFFFFFF)
	var r := float(h % 10000) / 10000.0

	var east_bank := _get_nile_east_bank(y)
	var dist_nile := float(x) - east_bank
	var near_oasis := false
	for oa in local_oases:
		var oc: Vector2 = oa["center"]
		if Vector2(float(x) + 0.5, float(y) + 0.5).distance_to(oc) <= maxf(float(oa["rx"]), float(oa["ry"])) + 4.5:
			near_oasis = true
			break

	var rock_n := _noise_rock.get_noise_2d(float(x), float(y))
	var veg_n := _noise_decor.get_noise_2d(float(x), float(y))
	var variant := h % 4
	var ox := float(((h >> 4) % 15) - 7)
	var oy := float(((h >> 8) % 15) - 7)
	var sc := 0.82 + float((h >> 12) % 36) / 100.0

	# 1. Lush Palms & Scrub along Nile floodplain & Desert Oases
	if near_oasis or (dist_nile > 0.8 and dist_nile < 7.5):
		if veg_n > 0.14 and r < 0.24:
			grid.set_decor(cell, &"palm", variant, sc, Vector2(ox, oy))
			return
		if veg_n > 0.02 and r < 0.10:
			grid.set_decor(cell, &"scrub", variant, sc * 0.9, Vector2(ox, oy))
			return

	# 2. Rocky Plateaus: Boulders & Sandstone Rocks clustered naturally
	if rock_n > 0.26:
		if r < 0.15:
			grid.set_decor(cell, &"dune_boulder" if (h % 2 == 0) else &"rock", variant, sc, Vector2(ox, oy))
			return

	# 3. Open Desert Plains: Sparse Ruins, Bones, and occasional Desert Scrub (keeps space buildable!)
	if veg_n > 0.34 and r < 0.032:
		grid.set_decor(cell, &"scrub", variant, sc * 0.85, Vector2(ox, oy))
	elif r < 0.008:
		grid.set_decor(cell, &"ruins", variant, sc, Vector2(ox, oy))
	elif r < 0.013:
		grid.set_decor(cell, &"bones", variant, sc * 0.9, Vector2(ox, oy))

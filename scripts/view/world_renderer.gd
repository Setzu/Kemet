class_name WorldRenderer
extends Node2D

const BANDIT_CAMP := preload("res://assets/sprites/bandits/camp.png")
const RAIDER_WALK := preload("res://assets/sprites/bandits/raider_walk.png")
const GUARD_WALK := preload("res://assets/sprites/guards/guard_walk.png")
const FISH_SWIM := preload("res://assets/tiles/fish_swim.png")
const FOOTPRINT_SANDAL := preload("res://assets/tiles/footprint_sandal.png")
const BIRD_FLY := preload("res://assets/sprites/ambient/bird_fly.png")
const CONSTRUCTION_STAGES := preload("res://assets/sprites/buildings/construction_stages.png")
const POI_SPRITES := {
	&"ancient_ruins": preload("res://assets/sprites/pois/ancient_ruins.png"),
	&"abandoned_camp": preload("res://assets/sprites/pois/abandoned_camp.png"),
	&"hidden_oasis": preload("res://assets/sprites/pois/hidden_oasis.png"),
	&"ancient_village": preload("res://assets/sprites/pois/ancient_village.png"),
	&"forgotten_tomb": preload("res://assets/sprites/pois/forgotten_tomb.png"),
	&"forgotten_temple": preload("res://assets/sprites/pois/forgotten_temple.png"),
}
const BOAT_LENGTHS := {&"skiff": 39.0, &"cargo_boat": 50.0, &"barge": 62.0}

enum InfoOverlay {
	NONE = 0,
	GOODS_FLOW = 1,
	TRAFFIC_DENSITY = 2,
	UNDER_SUPPLIED = 3,
	SATURATED = 4,
	STORAGE_ZONES = 5,
	LOGISTICS_NETWORK = 6,
	FERTILITY = 7,
	NATURAL_RESOURCES = 8,
	DEFENSE_COVERAGE = 9,
	RIVER_ROUTES = 10,
}

const SHADOW_COLOR := Color(0.28, 0.17, 0.08, 0.34)
const SHADOW_DIR := Vector2(0.86, 1.0) # Late afternoon sun from upper-left
const PLAYER_FOG_VISION_INNER: float = 135.0
const PLAYER_FOG_VISION_OUTER: float = 235.0
const OBELISK_FOG_VISION_INNER: float = 75.0
const OBELISK_FOG_VISION_OUTER: float = 140.0

var simulation: SimulationEngine = null
var player_world_pos: Vector2 = Vector2.ZERO

var preview_tool: StringName = &"" # &"select", &"road", &"paved_road", &"royal_road", &"erase", or building id
var preview_cell: Vector2i = Vector2i(-1, -1)
var preview_valid: bool = false
var preview_reason_fr: String = ""
var preview_cost_fr: String = ""
var interaction_highlight_rect: Rect2 = Rect2()
var interaction_highlight_progress: float = 0.0
var selected_building_id: int = -1
var selected_worker_id: int = -1
var active_info_overlay: int = InfoOverlay.NONE
var blueprint_select_rect: Rect2i = Rect2i()
var blueprint_paste_data: Dictionary = {}


func set_info_overlay(overlay_mode: int) -> void:
	active_info_overlay = clampi(overlay_mode, InfoOverlay.NONE, InfoOverlay.RIVER_ROUTES)
	queue_redraw()

var _terrain := preload("res://scripts/view/terrain_layer.gd").new()
var _sky_layer: Node2D = null
var _fog_texture: ImageTexture = null
var _cloud_shadow_tex: ImageTexture = null
var _fog_mask_image: Image = null
var _fog_mask_tex: ImageTexture = null
var _fog_mask_dirty: bool = true
var _fog_dirty_rects: Array[Rect2i] = []
var _vis_bounds: Rect2i = Rect2i()
var _fog_fade_alphas: Dictionary = {} # Vector2i -> float (1.0 -> 0.0 during Tween reveal)
var _visual_time: float = 0.0
var _nile := preload("res://scripts/view/nile_effects.gd").new()
var _activity_particle_timer: float = 0.0
var _particles: Array[Dictionary] = []
var _footprints: Array[Dictionary] = []
var _last_footprint_pos: Vector2 = Vector2(-99999.0, -99999.0)
var _next_foot_right: bool = false
var _ambient_birds: Array[Dictionary] = []
var _bird_spawn_timer: float = 4.0
var _floating_popups: Array[Dictionary] = []
var _ui_font: Font = null


func _ready() -> void:
	_ui_font = ThemeDB.fallback_font
	add_child(_terrain)
	_sky_layer = Node2D.new()
	_sky_layer.z_index = 20
	_sky_layer.draw.connect(_draw_sky_layer)
	add_child(_sky_layer)
	add_child(preload("res://scripts/view/daylight.gd").new())
	_fog_texture = _generate_sand_fog_texture(256)
	_cloud_shadow_tex = _generate_soft_cloud_shadow_texture(128)


func bind_simulation(p_sim: SimulationEngine) -> void:
	simulation = p_sim
	_fog_fade_alphas.clear()
	_footprints.clear()
	_last_footprint_pos = Vector2(-99999.0, -99999.0)
	if simulation != null:
		_nile.reset(simulation.environment)
		simulation.tech_unlocked.connect(_on_science_effect)
		simulation.building_placed.connect(_on_building_placed)
		simulation.poi_discovered.connect(_on_poi_discovered_juice)
		simulation.poi_excavated.connect(_on_poi_excavated_juice)
		simulation.nile_crossed.connect(_on_nile_crossed_juice)
		simulation.boat_launched.connect(_on_boat_launched_juice)
		simulation.building_constructed.connect(_on_building_constructed)
		simulation.building_upgraded.connect(_on_building_upgraded)
		simulation.building_removed.connect(_on_building_removed)
		simulation.road_changed.connect(_on_road_changed)
		simulation.resource_delivered.connect(_on_resource_delivered)
		simulation.monument_tier_reached.connect(_on_monument_tier_reached)
		simulation.sector_discovered.connect(_on_sector_discovered)
		simulation.decor_cleared.connect(_on_decor_cleared)
		simulation.deposit_tile_depleted.connect(_on_deposit_tile_depleted)
		simulation.map_changed.connect(_on_map_changed_for_fog)
	_fog_mask_dirty = true
	_fog_dirty_rects.clear()
	queue_redraw()


func _on_map_changed_for_fog() -> void:
	if simulation != null and simulation.grid != null:
		var pc := simulation.grid.world_to_cell(player_world_pos)
		_fog_dirty_rects.append(Rect2i(pc - Vector2i(28, 28), Vector2i(56, 56)))
	_fog_mask_dirty = true


func update_visuals(delta: float) -> void:
	_visual_time += delta
	if simulation != null: _nile.advance(simulation.environment, delta)
	_update_footprints(delta)
	_update_ambient_birds(delta)
	_update_activity_particles(delta)
	_update_particles(delta)
	_update_popups(delta)
	queue_redraw()


func _update_ambient_birds(delta: float) -> void:
	for i in range(_ambient_birds.size() - 1, -1, -1):
		var bd: Dictionary = _ambient_birds[i]
		bd["pos"] = Vector2(bd["pos"]) + Vector2(bd["vel"]) * delta
		bd["age"] = float(bd["age"]) + delta
		if float(bd["age"]) >= float(bd["lifetime"]):
			_ambient_birds.remove_at(i)
	if simulation == null or simulation.grid == null or delta <= 0.0 or _vis_bounds.size == Vector2i.ZERO:
		return
	_bird_spawn_timer -= delta
	if _bird_spawn_timer > 0.0 or _ambient_birds.size() >= 6:
		return
	_bird_spawn_timer = randf_range(11.0, 22.0)
	var ts := float(WorldGrid.TILE_SIZE)
	var vis_px := Rect2(
		Vector2(_vis_bounds.position) * ts,
		Vector2(_vis_bounds.size) * ts
	)
	var from_left := randf() > 0.45
	var start_x := vis_px.position.x - 90.0 if from_left else vis_px.end.x + 90.0
	var start_y := randf_range(vis_px.position.y + 40.0, vis_px.end.y - 40.0)
	var dir := Vector2(1.0 if from_left else -1.0, randf_range(-0.28, 0.28)).normalized()
	var spd := randf_range(76.0, 108.0)
	var flock_size := randi_range(2, 4)
	var perp := Vector2(-dir.y, dir.x)
	for fi in range(flock_size):
		var side := -1.0 if (fi % 2 == 0) else 1.0
		var rank := float((fi + 1) / 2)
		var off := -dir * (rank * 22.0) + perp * (side * rank * 18.0)
		_ambient_birds.append({
			"pos": Vector2(start_x, start_y) + off,
			"vel": dir * spd,
			"wing_phase": randf_range(0.0, TAU),
			"scale": randf_range(0.85, 1.15),
			"age": 0.0,
			"lifetime": (vis_px.size.x + 360.0) / spd,
		})


func _draw_water_glints() -> void:
	if simulation == null or simulation.grid == null:
		return
	var grid := simulation.grid
	var ts := float(WorldGrid.TILE_SIZE)
	for y in range(_vis_bounds.position.y, _vis_bounds.end.y, 2):
		for x in range(_vis_bounds.position.x, _vis_bounds.end.x, 2):
			var c := Vector2i(x, y)
			if not grid.is_water(c) or not _is_cell_revealed_for_draw(c):
				continue
			var h := hash(c)
			if (h & 3) != 0:
				continue
			var phase := sin(_visual_time * (1.8 + float((h >> 2) & 7) * 0.25) + float(h & 63))
			if phase < 0.45:
				continue
			var strength := (phase - 0.45) / 0.55
			var pos := Vector2(float(x) + 0.5, float(y) + 0.5) * ts + Vector2(float((h >> 5) & 31) - 16.0, float((h >> 10) & 31) - 16.0)
			var w := 5.0 + strength * 6.5
			draw_line(pos - Vector2(w, 0.0), pos + Vector2(w, 0.0), Color(0.98, 0.96, 0.84, strength * 0.34), 1.4)


func _generate_soft_cloud_shadow_texture(size_px: int) -> ImageTexture:
	var img := Image.create_empty(size_px, size_px, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 4099
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.032
	noise.fractal_octaves = 3
	var half := float(size_px) * 0.5
	for y in range(size_px):
		var dy := (float(y) - half) / half
		for x in range(size_px):
			var dx := (float(x) - half) / half
			var r := sqrt(dx * dx + dy * dy)
			if r >= 1.0:
				continue
			# Ultra-soft organic radial falloff warped by smooth simplex noise (zero hard edges!)
			var n := clampf(noise.get_noise_2d(float(x), float(y)) * 0.5 + 0.5, 0.0, 1.0)
			var falloff := pow(1.0 - smoothstep(0.12, 1.0, r), 1.8)
			var a := clampf(falloff * smoothstep(0.28, 0.78, n), 0.0, 1.0)
			img.set_pixel(x, y, Color(0.14, 0.15, 0.24, a))
	return ImageTexture.create_from_image(img)


func _draw_cloud_shadows() -> void:
	if simulation == null or simulation.grid == null or _cloud_shadow_tex == null:
		return
	var ts := float(WorldGrid.TILE_SIZE)
	var map_b := simulation.grid.playable_bounds
	var span_x := float(map_b.size.x) * ts + 1400.0
	var span_y := float(map_b.size.y) * ts + 1000.0
	var origin_x := float(map_b.position.x) * ts - 700.0
	var origin_y := float(map_b.position.y) * ts - 500.0
	var vis_px := Rect2(
		Vector2(_vis_bounds.position) * ts - Vector2(700.0, 500.0),
		Vector2(_vis_bounds.size) * ts + Vector2(1400.0, 1000.0)
	)
	for ci in range(10):
		var h := hash(ci * 7919 + 313)
		var speed_x := 16.0 + float(h & 15) * 1.1
		var speed_y := 5.0 + float((h >> 4) & 7) * 0.7
		var start_x := float((h >> 8) & 16383)
		var start_y := float((h >> 14) & 16383)
		var cx := origin_x + fposmod(start_x + _visual_time * speed_x, span_x)
		var cy := origin_y + fposmod(start_y + _visual_time * speed_y, span_y)
		var w := 620.0 + float((h >> 2) & 7) * 55.0
		var h_px := w * 0.66
		var rect := Rect2(cx - w * 0.5, cy - h_px * 0.5, w, h_px)
		if not vis_px.intersects(rect):
			continue
		draw_texture_rect(_cloud_shadow_tex, rect, false, Color(1.0, 1.0, 1.0, 0.085))


func _draw_ambient_birds() -> void:
	if _ambient_birds.is_empty():
		return
	var frame_sz := BIRD_FLY.get_size() * 0.5
	for bd in _ambient_birds:
		var pos: Vector2 = bd["pos"]
		var vel: Vector2 = bd["vel"]
		var sc: float = float(bd["scale"])
		var rot := vel.angle() + PI * 0.5
		var frame := int(_visual_time * 6.5 + float(bd["wing_phase"])) % 4
		var src := Rect2(Vector2(frame % 2, frame >> 1) * frame_sz, frame_sz).grow(-1.0)
		var bsize := Vector2(36.0, 36.0) * sc

		# High-altitude soft shadow projected on the desert/Nile below (under player & buildings)
		draw_set_transform(pos + Vector2(48.0, 60.0), rot, Vector2.ONE)
		draw_texture_rect_region(BIRD_FLY, Rect2(-bsize * 0.5, bsize), src, Color(0.14, 0.09, 0.05, 0.22))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_sky_layer() -> void:
	if _sky_layer == null or _ambient_birds.is_empty():
		return
	var frame_sz := BIRD_FLY.get_size() * 0.5
	for bd in _ambient_birds:
		var pos: Vector2 = bd["pos"]
		var vel: Vector2 = bd["vel"]
		var sc: float = float(bd["scale"])
		var rot := vel.angle() + PI * 0.5
		var frame := int(_visual_time * 6.5 + float(bd["wing_phase"])) % 4
		var src := Rect2(Vector2(frame % 2, frame >> 1) * frame_sz, frame_sz).grow(-1.0)
		var bsize := Vector2(36.0, 36.0) * sc

		# Hand-painted Sacred Nile Ibis soaring overhead above player & buildings
		_sky_layer.draw_set_transform(pos, rot, Vector2.ONE)
		_sky_layer.draw_texture_rect_region(BIRD_FLY, Rect2(-bsize * 0.5, bsize), src, Color.WHITE)
	_sky_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _update_footprints(delta: float) -> void:
	for i in range(_footprints.size() - 1, -1, -1):
		var fp: Dictionary = _footprints[i]
		fp["age"] = float(fp["age"]) + delta
		if float(fp["age"]) >= float(fp["lifetime"]):
			_footprints.remove_at(i)
	if simulation == null or simulation.grid == null or player_world_pos == Vector2.ZERO:
		return
	if _last_footprint_pos.x < -90000.0:
		_last_footprint_pos = player_world_pos
		return
	var diff := player_world_pos - _last_footprint_pos
	var dist := diff.length()
	if dist > 180.0:
		# Teleport / new game / load: reset anchor without leaving a streak.
		_last_footprint_pos = player_world_pos
		return
	if dist < 15.0:
		return
	var dir := diff / dist
	var step_pos := player_world_pos
	_last_footprint_pos = step_pos
	var cell := simulation.grid.world_to_cell(step_pos)
	if not simulation.grid.is_in_bounds(cell) or simulation.grid.is_water(cell):
		return
	var rtype := simulation.grid.get_road_type(cell) if simulation.grid.has_road(cell) else &""
	if rtype == WorldGrid.ROAD_PAVED or rtype == WorldGrid.ROAD_ROYAL:
		return
	var perp := Vector2(-dir.y, dir.x)
	var lat := (3.8 if _next_foot_right else -3.8)
	var foot_pos := step_pos + perp * lat + Vector2(0.0, 5.0) - dir * 2.0
	_footprints.append({
		"pos": foot_pos,
		"rot": dir.angle() + PI * 0.5,
		"is_right": _next_foot_right,
		"age": 0.0,
		"lifetime": 8.0,
		"on_dirt": rtype == WorldGrid.ROAD_DIRT,
	})
	_next_foot_right = not _next_foot_right
	if _footprints.size() > 90:
		_footprints.remove_at(0)


func _draw_footprints() -> void:
	if _footprints.is_empty():
		return
	var half_w := FOOTPRINT_SANDAL.get_width() * 0.5
	var h := float(FOOTPRINT_SANDAL.get_height())
	var fsize := Vector2(10.5, 10.5)
	for fp in _footprints:
		var age := float(fp["age"])
		var life := float(fp["lifetime"])
		var fade := clampf((life - age) / 3.5, 0.0, 1.0)
		var base_a := 0.22 if bool(fp["on_dirt"]) else 0.16
		var col := Color(1.0, 1.0, 1.0, base_a * fade)
		var src := Rect2(half_w if bool(fp["is_right"]) else 0.0, 0.0, half_w, h)
		draw_set_transform(Vector2(fp["pos"]), float(fp["rot"]), Vector2.ONE)
		draw_texture_rect_region(FOOTPRINT_SANDAL, Rect2(-fsize * 0.5, fsize), src, col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _update_activity_particles(delta: float) -> void:
	if simulation == null or delta <= 0.0 or _particles.size() >= 60:
		return
	_activity_particle_timer += delta
	if _activity_particle_timer < 0.26:
		return
	_activity_particle_timer = 0.0
	for b_id in simulation.buildings:
		if _particles.size() >= 110:
			break
		var b: BuildingInstance = simulation.buildings[b_id]
		if not _vis_bounds.intersects(Rect2i(b.origin, b.data.footprint)):
			continue
		if (b.is_under_construction and b.construction_progress > 0.0) or (b.is_upgrading and b.upgrade_progress > 0.0):
			if randf() <= 0.60:
				var c_site := b.get_world_center()
				_particles.append({
					"pos": c_site + Vector2(randf_range(-18.0, 18.0), randf_range(-12.0, 12.0)),
					"vel": Vector2(randf_range(-16.0, 16.0), randf_range(-24.0, -10.0)),
					"radius": randf_range(2.4, 4.4),
					"color": Color(0.98, 0.88, 0.58, 0.52),
					"age": 0.0,
					"lifetime": randf_range(0.35, 0.65),
				})
			continue
		if b.is_under_construction or not b.is_working:
			continue
		var center := b.get_world_center()
		var bid := String(b.data.id)
		var is_furnace := (
			bid.contains("kiln") or bid.contains("smelter") or bid.contains("foundry")
			or bid.contains("bakery") or bid.contains("brick") or bid.contains("furnace")
			or bid.contains("refinery") or bid.contains("glass") or bid.contains("forge")
		)
		if is_furnace:
			if randf() <= 0.78:
				# Billowing warm charcoal-cream smoke rising with gentle desert breeze
				_particles.append({
					"pos": center + Vector2(randf_range(-12.0, 12.0), randf_range(-16.0, -6.0)),
					"vel": Vector2(randf_range(6.0, 15.0), randf_range(-30.0, -18.0)),
					"radius": randf_range(4.2, 7.6),
					"color": Color(0.88, 0.83, 0.75, 0.36),
					"age": 0.0,
					"lifetime": randf_range(0.95, 1.55),
				})
			if randf() <= 0.45:
				# Warm glowing orange-gold ember spark rising from active hearth
				_particles.append({
					"pos": center + Vector2(randf_range(-10.0, 10.0), randf_range(-12.0, -2.0)),
					"vel": Vector2(randf_range(-8.0, 14.0), randf_range(-38.0, -24.0)),
					"radius": randf_range(1.5, 2.5),
					"color": Color(1.0, 0.64, 0.18, 0.85),
					"age": 0.0,
					"lifetime": randf_range(0.42, 0.78),
				})
		elif b.data.category == BuildingData.Category.HOUSING and b.data.service_radius <= 0 and b.road_connected and not b.is_paused:
			# Cozy gentle hearth smoke above satisfied residences (visually quiet when unhappy!)
			if simulation.citizen_needs != null and simulation.citizen_needs.overall_satisfaction >= 0.40 and simulation.citizen_needs.productivity_penalty <= 0.001:
				if randf() <= 0.24:
					_particles.append({
						"pos": center + Vector2(randf_range(-10.0, 10.0), randf_range(-18.0, -10.0)),
						"vel": Vector2(randf_range(4.0, 10.0), randf_range(-20.0, -12.0)),
						"radius": randf_range(3.0, 5.2),
						"color": Color(0.95, 0.91, 0.84, 0.26),
						"age": 0.0,
						"lifetime": randf_range(0.95, 1.45),
					})
		elif b.data.category == BuildingData.Category.EXTRACTION or b.data.category == BuildingData.Category.PRODUCTION:
			if randf() <= 0.42:
				_particles.append({
					"pos": center + Vector2(randf_range(-14.0, 14.0), randf_range(-8.0, 10.0)),
					"vel": Vector2(randf_range(-10.0, 10.0), randf_range(-18.0, -10.0)),
					"radius": randf_range(2.2, 3.8),
					"color": Color(0.96, 0.84, 0.56, 0.38),
					"age": 0.0,
					"lifetime": randf_range(0.45, 0.80),
				})

	# Animated foaming wake droplets behind sailing Nile boats
	if simulation.river_logistics != null:
		for bid in simulation.river_logistics.boats:
			if _particles.size() >= 115:
				break
			var boat: Dictionary = simulation.river_logistics.boats[bid]
			var b_state: int = int(boat.get("state", 0))
			if b_state != RiverLogisticsSystem.BoatState.SAILING_TO_DEST and b_state != RiverLogisticsSystem.BoatState.SAILING_TO_ORIGIN:
				continue
			var bp: Vector2 = boat["world_pos"]
			if not _vis_bounds.has_point(simulation.grid.world_to_cell(bp)):
				continue
			var facing: Vector2 = boat.get("facing", Vector2.UP)
			var back := -facing.normalized()
			var side := Vector2(-back.y, back.x)
			for sgn in [-1.0, 1.0]:
				_particles.append({
					"pos": bp + back * 16.0 + side * (sgn * randf_range(3.0, 7.0)),
					"vel": back * randf_range(8.0, 16.0) + side * (sgn * randf_range(6.0, 14.0)),
					"radius": randf_range(2.2, 4.0),
					"color": Color(0.90, 0.98, 1.0, 0.42),
					"age": 0.0,
					"lifetime": randf_range(0.45, 0.85),
				})

	# Soft golden-sand dust puffs behind moving carts on dirt roads
	for w_id in simulation.workers:
		if _particles.size() >= 110:
			break
		var w: WorkerAgent = simulation.workers[w_id]
		if not w.is_cart() or w.is_loading() or w.is_building_on_site():
			continue
		var wcell := simulation.grid.world_to_cell(w.world_position)
		if not _vis_bounds.has_point(wcell):
			continue
		if simulation.grid.get_road(wcell) != WorldGrid.ROAD_DIRT:
			continue
		if randf() <= 0.52:
			_particles.append({
				"pos": w.world_position - w.facing_dir * 10.0 + Vector2(randf_range(-5.0, 5.0), randf_range(-4.0, 4.0)),
				"vel": -w.facing_dir * randf_range(6.0, 14.0) + Vector2(randf_range(-5.0, 5.0), randf_range(-6.0, -2.0)),
				"radius": randf_range(2.8, 5.0),
				"color": Color(0.86, 0.72, 0.48, 0.34),
				"age": 0.0,
				"lifetime": randf_range(0.45, 0.80),
			})


func _on_sector_discovered(sector: Vector2i, _sector_name_fr: String, _found_deposits: Array[StringName]) -> void:
	_fog_fade_alphas[sector] = 1.0
	if simulation != null and simulation.sector_manager != null:
		var s_rect := simulation.sector_manager.get_sector_world_rect(sector)
		_spawn_dust_burst(s_rect.get_center(), 24, 160.0, Color(0.98, 0.85, 0.45, 0.80))
	if is_inside_tree():
		var tw := create_tween()
		tw.set_trans(Tween.TRANS_SINE)
		tw.set_ease(Tween.EASE_OUT)
		tw.tween_method(func(a: float) -> void:
			_fog_fade_alphas[sector] = a
		, 1.0, 0.0, 1.05)
		tw.tween_callback(func() -> void:
			_fog_fade_alphas.erase(sector)
		)
	else:
		_fog_fade_alphas.erase(sector)


func _on_building_placed(building: BuildingInstance) -> void:
	var center := building.get_world_center()
	var radius := float(maxi(building.data.footprint.x, building.data.footprint.y)) * 22.0
	_spawn_dust_burst(center, 14, radius, Color(0.92, 0.80, 0.56, 0.72))


func _on_poi_discovered_juice(_poi_id: int, world_pos: Vector2) -> void:
	_spawn_dust_burst(world_pos, 12, 34.0, Color(0.38, 0.92, 0.96, 0.80))


func _on_poi_excavated_juice(_poi_id: int, world_pos: Vector2) -> void:
	_spawn_dust_burst(world_pos, 18, 42.0, Color(1.0, 0.86, 0.28, 0.92))
	_floating_popups.append({
		"pos": world_pos + Vector2(0.0, -24.0),
		"text": "Trésor découvert !",
		"color": Color(1.0, 0.90, 0.42, 1.0),
		"age": 0.0,
		"lifetime": 1.35,
	})


func _on_nile_crossed_juice(world_pos: Vector2, _dest_bank: int) -> void:
	_spawn_dust_burst(world_pos, 14, 34.0, Color(0.75, 0.95, 1.0, 0.82))


func _on_boat_launched_juice(world_pos: Vector2) -> void:
	_spawn_dust_burst(world_pos, 16, 38.0, Color(0.84, 0.97, 1.0, 0.85))


func _on_building_constructed(building: BuildingInstance) -> void:
	var center := building.get_world_center()
	var radius := float(maxi(building.data.footprint.x, building.data.footprint.y)) * 24.0
	_spawn_dust_burst(center, 18, radius, Color(0.98, 0.86, 0.42, 0.86))
	_floating_popups.append({
		"pos": center + Vector2(0, -18),
		"text": "Construit !",
		"color": Color(1.0, 0.92, 0.52),
		"age": 0.0,
		"lifetime": 1.0,
	})


func _on_science_effect(_tech: StringName, _label: String) -> void:
	for lab: BuildingInstance in simulation.buildings.values():
		if lab.data.category == BuildingData.Category.RESEARCH and not lab.is_under_construction and not lab.is_paused:
			_nile.celebrate(lab.get_world_center(), _nile.JADE, 78.0)


func _on_building_upgraded(building: BuildingInstance) -> void:
	_nile.celebrate(building.get_world_center(), _nile.GOLD, 64.0)
	var center := building.get_world_center()
	var radius := float(maxi(building.data.footprint.x, building.data.footprint.y)) * 24.0
	_spawn_dust_burst(center, 18, radius, Color(0.98, 0.84, 0.34, 0.84))


func _on_building_removed(building_id: int, world_center: Vector2) -> void:
	if selected_building_id == building_id:
		selected_building_id = -1
	_spawn_dust_burst(world_center, 14, 34.0, Color(0.84, 0.68, 0.45, 0.75))


func _on_road_changed(cell: Vector2i, placed: bool) -> void:
	if simulation == null:
		return
	var center := simulation.grid.cell_to_world_center(cell)
	var rt := simulation.grid.get_road_type(cell)
	var col := Color(0.80, 0.65, 0.42, 0.65)
	if placed:
		if rt == WorldGrid.ROAD_ROYAL:
			col = Color(0.98, 0.88, 0.48, 0.82)
		elif rt == WorldGrid.ROAD_PAVED:
			col = Color(0.88, 0.86, 0.78, 0.70)
		else:
			col = Color(0.88, 0.74, 0.48, 0.65)
	_spawn_dust_burst(center, 6, 14.0, col)


func _on_resource_delivered(_item_id: StringName, world_pos: Vector2, target_category: int) -> void:
	if target_category == BuildingData.Category.MONUMENT:
		_floating_popups.append({
			"pos": world_pos + Vector2(0, -14),
			"text": "+1",
			"color": Color(0.96, 0.82, 0.36),
			"age": 0.0,
			"lifetime": 0.95,
		})
		_spawn_dust_burst(world_pos, 5, 10.0, Color(0.96, 0.82, 0.42, 0.75))


func _on_monument_tier_reached(_tier: int, _tier_name_fr: String, world_center: Vector2) -> void:
	_nile.celebrate(world_center, _nile.GOLD, 146.0)
	_spawn_dust_burst(world_center, 28, 72.0, Color(0.98, 0.84, 0.38, 0.88))


func _on_decor_cleared(_cell: Vector2i, kind: StringName, world_pos: Vector2) -> void:
	var col := Color(0.84, 0.70, 0.46, 0.80)
	match kind:
		&"palm", &"scrub":
			col = Color(0.46, 0.66, 0.28, 0.82)
		&"ruins", &"rock", &"dune_boulder":
			col = Color(0.80, 0.66, 0.46, 0.85)
		&"bones":
			col = Color(0.92, 0.86, 0.72, 0.82)
	_spawn_dust_burst(world_pos, 14, 28.0, col)
	_floating_popups.append({
		"pos": world_pos + Vector2(0, -10),
		"text": "Défriché",
		"color": Color(0.98, 0.92, 0.68),
		"age": 0.0,
		"lifetime": 0.85,
	})


func _on_deposit_tile_depleted(_cell: Vector2i, _item_id: StringName, world_pos: Vector2) -> void:
	_spawn_dust_burst(world_pos, 16, 30.0, Color(0.92, 0.79, 0.54, 0.85))
	_floating_popups.append({
		"pos": world_pos + Vector2(0, -10),
		"text": "Zone libérée",
		"color": Color(0.98, 0.86, 0.46),
		"age": 0.0,
		"lifetime": 1.1,
	})


func _spawn_dust_burst(center: Vector2, count: int, spread: float, color: Color) -> void:
	for i in range(count):
		var angle := (TAU * float(i) / float(maxi(count, 1))) + randf_range(-0.25, 0.25)
		var speed := randf_range(22.0, 62.0)
		var start_offset := Vector2(cos(angle), sin(angle)) * randf_range(0.0, spread * 0.45)
		_particles.append({
			"pos": center + start_offset,
			"vel": Vector2(cos(angle), sin(angle)) * speed,
			"radius": randf_range(4.0, 9.5),
			"color": color,
			"age": 0.0,
			"lifetime": randf_range(0.32, 0.62),
		})


func _update_particles(delta: float) -> void:
	for i in range(_particles.size() - 1, -1, -1):
		var p: Dictionary = _particles[i]
		p["age"] = float(p["age"]) + delta
		if float(p["age"]) >= float(p["lifetime"]):
			_particles.remove_at(i)
			continue
		p["pos"] = Vector2(p["pos"]) + Vector2(p["vel"]) * delta
		p["vel"] = Vector2(p["vel"]) * (1.0 - minf(1.0, delta * 3.8))


func _update_popups(delta: float) -> void:
	for i in range(_floating_popups.size() - 1, -1, -1):
		var pop: Dictionary = _floating_popups[i]
		pop["age"] = float(pop["age"]) + delta
		if float(pop["age"]) >= float(pop["lifetime"]):
			_floating_popups.remove_at(i)
			continue
		pop["pos"] = Vector2(pop["pos"]) + Vector2(0.0, -28.0 * delta)


func _draw() -> void:
	if simulation == null:
		return

	_vis_bounds = _get_visible_cell_bounds(3)
	_terrain.refresh(simulation, _vis_bounds)
	_draw_water_glints()
	_nile.river(self, simulation, _vis_bounds)
	_draw_grid_overlay()
	_draw_footprints()
	_draw_clay_deposits()
	_draw_limestone_deposits()
	_draw_mesa_rocks()
	_draw_reed_deposits()
	_draw_ore_deposits()
	_draw_wild_deposits()
	_draw_saplings()
	_draw_salvage_piles()
	_draw_decor_shadows()
	_draw_buildings()
	_draw_workers()
	_draw_bandits_and_expeditions()
	_draw_decor()
	_draw_cloud_shadows()
	_draw_ambient_birds()
	if _sky_layer != null:
		_sky_layer.queue_redraw()
	_nile.atmosphere(self, simulation, _vis_bounds)
	_draw_sand_fog()
	_draw_placement_hints()
	_draw_compass_hints()
	_draw_selection_flow_lines()
	_draw_info_overlay()
	_draw_selection_highlight()
	_draw_building_progress_bars()
	_draw_status_badges()
	_draw_particles_and_popups()
	_draw_tool_preview()


func _get_visible_cell_bounds(margin: int = 4) -> Rect2i:
	var bounds := simulation.grid.playable_bounds
	var vp := get_viewport()
	if vp == null:
		return bounds
	var cam := vp.get_camera_2d()
	if cam == null:
		return bounds
	var vp_size := vp.get_visible_rect().size
	var zoom := cam.zoom
	var half_w := (vp_size.x / maxf(zoom.x, 0.05)) * 0.5
	var half_h := (vp_size.y / maxf(zoom.y, 0.05)) * 0.5
	var center := cam.get_screen_center_position()
	var ts := float(WorldGrid.TILE_SIZE)
	var min_x := maxi(bounds.position.x, int(floor((center.x - half_w) / ts)) - margin)
	var max_x := mini(bounds.end.x, int(ceil((center.x + half_w) / ts)) + margin)
	var min_y := maxi(bounds.position.y, int(floor((center.y - half_h) / ts)) - margin)
	var max_y := mini(bounds.end.y, int(ceil((center.y + half_h) / ts)) + margin)
	return Rect2i(min_x, min_y, maxi(0, max_x - min_x), maxi(0, max_y - min_y))


func _is_cell_revealed_for_draw(cell: Vector2i) -> bool:
	if simulation == null or simulation.sector_manager == null:
		return true
	if simulation.sector_manager.is_cell_discovered(cell):
		return true
	var sc := simulation.sector_manager.cell_to_sector(cell)
	return _fog_fade_alphas.has(sc)


func _draw_grid_overlay() -> void:
	var bounds := _get_visible_cell_bounds(2)
	var ts := float(WorldGrid.TILE_SIZE)
	var building_tool_active := preview_tool != &"" and preview_tool != &"select"
	var line_alpha := 0.15 if building_tool_active else 0.05
	var line_color := Color(0.54, 0.36, 0.16, line_alpha)
	var left_px := float(bounds.position.x) * ts
	var right_px := float(bounds.end.x) * ts
	var top_px := float(bounds.position.y) * ts
	var bottom_px := float(bounds.end.y) * ts

	for x in range(bounds.position.x, bounds.end.x + 1):
		var px := float(x) * ts
		draw_line(Vector2(px, top_px), Vector2(px, bottom_px), line_color, 1.0)
	for y in range(bounds.position.y, bounds.end.y + 1):
		var py := float(y) * ts
		draw_line(Vector2(left_px, py), Vector2(right_px, py), line_color, 1.0)


func _get_deposit_visual_scale(cell: Vector2i) -> float:
	var ratio := simulation.grid.get_deposit_ratio(cell)
	return lerpf(0.28, 1.0, sqrt(clampf(ratio, 0.0, 1.0)))


const ROCK_SHEETS := {
	DataRegistry.ITEM_CLAY: preload("res://assets/tiles/rocks_clay.png"),
	DataRegistry.ITEM_LIMESTONE: preload("res://assets/tiles/rocks_limestone.png"),
	DataRegistry.ITEM_COPPER_ORE: preload("res://assets/tiles/rocks_copper_ore.png"),
	DataRegistry.ITEM_TIN_ORE: preload("res://assets/tiles/rocks_tin_ore.png"),
	DataRegistry.ITEM_GOLD_ORE: preload("res://assets/tiles/rocks_gold_ore.png"),
}


func _draw_rock_piece(sheet: Texture2D, piece: int, center: Vector2, size: Vector2, angle: float, tint: Color = Color.WHITE) -> void:
	var half := sheet.get_size() * 0.5
	var source := Rect2(Vector2(piece % 2, piece >> 1) * half, half).grow(-1.0)
	draw_set_transform(center, angle)
	draw_texture_rect_region(sheet, Rect2(-size * 0.5, size), source, tint)


func _draw_rock_cluster(sheet: Texture2D, scales: Dictionary[Vector2i, float]) -> void:
	var ts := float(WorldGrid.TILE_SIZE)
	# Lay down each shared seam once, behind the larger outcrops.
	for cell in scales:
		var center := (Vector2(cell) + Vector2.ONE * 0.5) * ts
		for dir in [Vector2i.RIGHT, Vector2i.DOWN]:
			var other: Vector2i = cell + dir
			if not scales.has(other):
				continue
			var axis := Vector2(dir)
			var strength := minf(scales[cell], scales[other])
			if strength < 0.62:
				continue
			var seam := center + axis * ts * 0.5
			var tilt := float(hash(other) % 31 - 15) * 0.01
			_draw_rock_piece(sheet, 2, seam, Vector2(1.02, 1.24) * ts * strength, axis.angle() + tilt, Color(0.82, 0.79, 0.76))

	for cell in scales:
		var center := (Vector2(cell) + Vector2.ONE * 0.5) * ts
		var inward := Vector2.ZERO
		var density := 0.0
		for dir in WorldGrid.CARDINAL_DIRS:
			var weight: float = scales.get(cell + dir, 0.0)
			inward += Vector2(dir) * weight
			density += weight
		# Anchor variation to world coordinates, independent of camera and frame.
		var h := hash(cell)
		var offset := Vector2((h >> 4) & 255, (h >> 12) & 255) / 255.0 - Vector2.ONE * 0.5
		var size := ts * scales[cell] * (1.01 + density * 0.135 + float(h & 15) * 0.012)
		center += ts * scales[cell] * (inward * 0.135 + offset * 0.21)
		var angle := float((h >> 20) & 255) * TAU / 256.0
		var piece := (h >> 28) & 3
		var extent := Vector2(size, size * 0.92)
		_draw_rock_piece(sheet, piece, center + SHADOW_DIR * size * 0.045, extent * 1.035, angle, SHADOW_COLOR)
		_draw_rock_piece(sheet, piece, center, extent, angle)
	draw_set_transform(Vector2.ZERO, 0.0)


func _draw_painted_deposit_tiles(item_id: StringName) -> bool:
	if ROCK_SHEETS.has(item_id):
		var scales: Dictionary[Vector2i, float] = {}
		for cell in simulation.grid.get_deposits_in_rect(_vis_bounds.grow(2)):
			if simulation.grid.deposits[cell] == item_id and _is_cell_revealed_for_draw(cell):
				scales[cell] = _get_deposit_visual_scale(cell)
		_draw_rock_cluster(ROCK_SHEETS[item_id], scales)
		return true
	var variants: Array[Texture2D] = []
	var is_clay := (item_id == DataRegistry.ITEM_CLAY)
	var is_reed := (item_id == DataRegistry.ITEM_PAPYRUS_REED)
	if is_clay:
		for vi in range(4):
			var vt := AssetLibrary.get_tile_texture(StringName("deposit_clay_v%d" % vi))
			if vt != null:
				variants.append(vt)
	elif is_reed:
		for vi in range(4):
			var vt := AssetLibrary.get_tile_texture(StringName("deposit_reed_v%d" % vi))
			if vt != null:
				variants.append(vt)

	if variants.is_empty():
		var fallback := AssetLibrary.get_tile_texture(StringName("deposit_" + String(item_id)))
		if fallback == null:
			return false
		variants.append(fallback)

	var grid := simulation.grid
	var vis := _vis_bounds
	var ts := float(WorldGrid.TILE_SIZE)
	var v_count := variants.size()

	# Larger organic overlap for continuous clay beds (1.78x) and interwoven Nile reeds (1.48x)!
	var scale_mult := 1.78 if is_clay else (1.48 if is_reed else 1.18)
	var jitter_amp := 5.0 if is_clay else (7.0 if is_reed else 0.0)

	var vis_deposits := grid.get_deposits_in_rect(vis)
	for cell in vis_deposits:
		if grid.deposits[cell] != item_id or not _is_cell_revealed_for_draw(cell):
			continue
		var c := grid.cell_to_world_center(cell)
		var sc := _get_deposit_visual_scale(cell)
		var draw_sz := ts * scale_mult * sc
		var h := absi((cell.x * 73856093) ^ (cell.y * 19349663))
		var tex: Texture2D = variants[h % v_count]
		var rot := float((h >> 3) % 360) * (PI / 180.0) if (is_clay or is_reed) else float((h & 3)) * (PI * 0.5)
		var jx := (float((h >> 8) % 100) / 50.0 - 1.0) * jitter_amp if jitter_amp > 0.0 else 0.0
		var jy := (float((h >> 15) % 100) / 50.0 - 1.0) * jitter_amp if jitter_amp > 0.0 else 0.0
		draw_set_transform(c + Vector2(jx, jy), rot, Vector2.ONE)
		draw_texture_rect(tex, Rect2(Vector2(-draw_sz * 0.5, -draw_sz * 0.5), Vector2(draw_sz, draw_sz)), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	return true


func _draw_clay_deposits() -> void:
	if _draw_painted_deposit_tiles(DataRegistry.ITEM_CLAY):
		return
	var grid := simulation.grid
	var half := float(WorldGrid.TILE_SIZE) * 0.5
	var rim_col := Color(0.79, 0.56, 0.34)
	var body_col := Color(0.64, 0.34, 0.18)
	var wet_col := Color(0.54, 0.25, 0.13)

	for cell_key in grid.deposits:
		if grid.deposits[cell_key] != DataRegistry.ITEM_CLAY or not _is_cell_revealed_for_draw(cell_key):
			continue
		var cell: Vector2i = cell_key
		var c := grid.cell_to_world_center(cell)
		var mask := _get_deposit_mask(cell, DataRegistry.ITEM_CLAY)
		var sc := _get_deposit_visual_scale(cell)
		_draw_organic_blob_tile(c, half, mask, 34.0 * sc, rim_col)

	for cell_key in grid.deposits:
		if grid.deposits[cell_key] != DataRegistry.ITEM_CLAY or not _is_cell_revealed_for_draw(cell_key):
			continue
		var cell: Vector2i = cell_key
		var c := grid.cell_to_world_center(cell)
		var mask := _get_deposit_mask(cell, DataRegistry.ITEM_CLAY)
		var sc := _get_deposit_visual_scale(cell)
		_draw_organic_blob_tile(c, half, mask, 27.5 * sc, body_col)

	for cell_key in grid.deposits:
		if grid.deposits[cell_key] != DataRegistry.ITEM_CLAY or not _is_cell_revealed_for_draw(cell_key):
			continue
		var cell: Vector2i = cell_key
		var c := grid.cell_to_world_center(cell)
		var mask := _get_deposit_mask(cell, DataRegistry.ITEM_CLAY)
		var sc := _get_deposit_visual_scale(cell)
		_draw_organic_blob_tile(c, half, mask, 19.5 * sc, wet_col)

	for cell_key in grid.deposits:
		if grid.deposits[cell_key] != DataRegistry.ITEM_CLAY or not _is_cell_revealed_for_draw(cell_key):
			continue
		var cell: Vector2i = cell_key
		var c := grid.cell_to_world_center(cell)
		var ratio := grid.get_deposit_ratio(cell)
		var sc := _get_deposit_visual_scale(cell)
		var seed_val := int(cell.x * 53 + cell.y * 29)
		if (seed_val % 2) == 0 and ratio > 0.25:
			var sheen_pos := c + Vector2(float((seed_val % 19) - 9), float(((seed_val / 3) % 19) - 9)) * sc
			draw_circle(sheen_pos, (6.0 + float(seed_val % 4)) * sc, Color(0.78, 0.48, 0.29, 0.32))
		var lump_pos := c + Vector2(float(((seed_val * 5) % 27) - 13), float(((seed_val * 7) % 27) - 13)) * sc
		draw_circle(lump_pos + Vector2(2.0, 2.2) * sc, 4.0 * sc, Color(0.30, 0.13, 0.06, 0.35))
		draw_circle(lump_pos, 3.8 * sc, Color(0.71, 0.38, 0.21))
		draw_circle(lump_pos + Vector2(-1.0, -1.0) * sc, 1.4 * sc, Color(0.88, 0.59, 0.38, 0.72))


func _draw_limestone_deposits() -> void:
	if _draw_painted_deposit_tiles(DataRegistry.ITEM_LIMESTONE):
		return
	var grid := simulation.grid
	var half := float(WorldGrid.TILE_SIZE) * 0.5
	var rim_col := Color(0.84, 0.77, 0.61)
	var body_col := Color(0.89, 0.85, 0.74)
	var top_col := Color(0.95, 0.92, 0.84)

	for cell_key in grid.deposits:
		if grid.deposits[cell_key] != DataRegistry.ITEM_LIMESTONE or not _is_cell_revealed_for_draw(cell_key):
			continue
		var cell: Vector2i = cell_key
		var c := grid.cell_to_world_center(cell)
		var mask := _get_deposit_mask(cell, DataRegistry.ITEM_LIMESTONE)
		var sc := _get_deposit_visual_scale(cell)
		_draw_organic_blob_tile(c, half, mask, 34.0 * sc, rim_col)

	for cell_key in grid.deposits:
		if grid.deposits[cell_key] != DataRegistry.ITEM_LIMESTONE or not _is_cell_revealed_for_draw(cell_key):
			continue
		var cell: Vector2i = cell_key
		var c := grid.cell_to_world_center(cell)
		var mask := _get_deposit_mask(cell, DataRegistry.ITEM_LIMESTONE)
		var sc := _get_deposit_visual_scale(cell)
		_draw_organic_blob_tile(c, half, mask, 27.5 * sc, body_col)

	for cell_key in grid.deposits:
		if grid.deposits[cell_key] != DataRegistry.ITEM_LIMESTONE or not _is_cell_revealed_for_draw(cell_key):
			continue
		var cell: Vector2i = cell_key
		var c := grid.cell_to_world_center(cell)
		var mask := _get_deposit_mask(cell, DataRegistry.ITEM_LIMESTONE)
		var sc := _get_deposit_visual_scale(cell)
		_draw_organic_blob_tile(c, half, mask, 19.5 * sc, top_col)

	for cell_key in grid.deposits:
		if grid.deposits[cell_key] != DataRegistry.ITEM_LIMESTONE or not _is_cell_revealed_for_draw(cell_key):
			continue
		var cell: Vector2i = cell_key
		var c := grid.cell_to_world_center(cell)
		var sc := _get_deposit_visual_scale(cell)
		var seed_val := int(cell.x * 37 + cell.y * 61)
		# Crisp pale limestone rock ledges & quarry fissures shrinking proportionally.
		var off := Vector2(float((seed_val % 21) - 10), float(((seed_val / 3) % 21) - 10)) * sc
		var sz := Vector2(16.0, 11.0) * sc
		var chunk_rect := Rect2(c + off - sz * 0.5, sz)
		draw_rect(Rect2(chunk_rect.position + Vector2(2.5, 3.0) * sc, chunk_rect.size), Color(0.45, 0.39, 0.29, 0.30))
		draw_rect(chunk_rect, Color(0.93, 0.90, 0.81))
		draw_rect(chunk_rect, Color(0.66, 0.61, 0.50), false, 1.3)
		if sc > 0.55:
			draw_line(c + Vector2(-14, 4) * sc, c + Vector2(-4, -3) * sc, Color(0.68, 0.63, 0.52, 0.55), 1.4)


func _draw_reed_deposits() -> void:
	if _draw_painted_deposit_tiles(DataRegistry.ITEM_PAPYRUS_REED):
		return
	var grid := simulation.grid
	var half := float(WorldGrid.TILE_SIZE) * 0.5
	var bank_col := Color(0.72, 0.75, 0.44)
	var marsh_col := Color(0.45, 0.67, 0.31)
	var deep_col := Color(0.32, 0.54, 0.24)

	for cell_key in grid.deposits:
		if grid.deposits[cell_key] != DataRegistry.ITEM_PAPYRUS_REED or not _is_cell_revealed_for_draw(cell_key):
			continue
		var cell: Vector2i = cell_key
		var c := grid.cell_to_world_center(cell)
		var mask := _get_deposit_mask(cell, DataRegistry.ITEM_PAPYRUS_REED)
		var sc := _get_deposit_visual_scale(cell)
		_draw_organic_blob_tile(c, half, mask, 34.0 * sc, bank_col)

	for cell_key in grid.deposits:
		if grid.deposits[cell_key] != DataRegistry.ITEM_PAPYRUS_REED or not _is_cell_revealed_for_draw(cell_key):
			continue
		var cell: Vector2i = cell_key
		var c := grid.cell_to_world_center(cell)
		var mask := _get_deposit_mask(cell, DataRegistry.ITEM_PAPYRUS_REED)
		var sc := _get_deposit_visual_scale(cell)
		_draw_organic_blob_tile(c, half, mask, 27.0 * sc, marsh_col)

	for cell_key in grid.deposits:
		if grid.deposits[cell_key] != DataRegistry.ITEM_PAPYRUS_REED or not _is_cell_revealed_for_draw(cell_key):
			continue
		var cell: Vector2i = cell_key
		var c := grid.cell_to_world_center(cell)
		var mask := _get_deposit_mask(cell, DataRegistry.ITEM_PAPYRUS_REED)
		var sc := _get_deposit_visual_scale(cell)
		_draw_organic_blob_tile(c, half, mask, 18.0 * sc, deep_col)

	for cell_key in grid.deposits:
		if grid.deposits[cell_key] != DataRegistry.ITEM_PAPYRUS_REED or not _is_cell_revealed_for_draw(cell_key):
			continue
		var cell: Vector2i = cell_key
		var c := grid.cell_to_world_center(cell)
		var ratio := grid.get_deposit_ratio(cell)
		var sc := _get_deposit_visual_scale(cell)
		var seed_val := int(cell.x * 23 + cell.y * 41)
		var sway := sin(simulation.sim_time * 2.0 + float(seed_val)) * 2.0
		var stalk_count := clampi(int(ceil(ratio * 3.0)), 1, 3)
		for j in range(stalk_count):
			var off := Vector2(float(((seed_val + j * 13) % 29) - 14), float(((seed_val * 3 + j * 17) % 29) - 14)) * sc
			var base_p := c + off
			var top_p := base_p + Vector2(-2.0 + sway, -7.0 * lerpf(0.65, 1.0, ratio))
			draw_line(base_p, top_p, Color(0.24, 0.44, 0.17), 2.2)
			draw_circle(top_p, 4.2 * lerpf(0.7, 1.0, ratio), Color(0.55, 0.80, 0.36))
			draw_circle(top_p + Vector2(-1, -1), 1.8 * lerpf(0.7, 1.0, ratio), Color(0.76, 0.92, 0.50))


const WILD_SHEETS := {
	&"raw_wood": preload("res://assets/tiles/deposit_raw_wood.png"),
	&"dates": preload("res://assets/tiles/deposit_dates.png"),
	&"sand": preload("res://assets/tiles/deposit_sand.png"),
	&"fish": preload("res://assets/tiles/deposit_fish.png"),
}


var _fish_sheet: Texture2D


func _get_fish_sheet() -> Texture2D:
	if _fish_sheet == null:
		# Fade the translucent wake before the edge of each atlas frame.
		var img: Image = WILD_SHEETS[&"fish"].get_image()
		img.clear_mipmaps()
		var frame := img.get_width() >> 1
		for y in img.get_height():
			for x in img.get_width():
				var edge := mini(mini(x % frame, y % frame), mini(frame - 1 - x % frame, frame - 1 - y % frame))
				if edge < frame / 5.0:
					var pixel := img.get_pixel(x, y)
					pixel.a *= smoothstep(0.0, frame / 5.0, edge)
					img.set_pixel(x, y, pixel)
		img.generate_mipmaps()
		_fish_sheet = ImageTexture.create_from_image(img)
	return _fish_sheet


func _draw_saplings() -> void:
	var grid := simulation.grid
	for cell in grid.saplings:
		if not _vis_bounds.has_point(cell) or not _is_cell_revealed_for_draw(cell):
			continue
		var growth := 1.0 - grid.saplings[cell] / WorldGrid.TREE_GROWTH_SECONDS
		var center := grid.cell_to_world_center(cell)
		var size := Vector2.ONE * lerpf(20.0, 62.0, growth)
		var sheet: Texture2D = WILD_SHEETS[&"raw_wood"]
		var frame := sheet.get_size() * 0.5
		var index := (hash(cell) >> 12) & 3
		var src := Rect2(Vector2(index & 1, index >> 1) * frame, frame).grow(-1)
		draw_circle(center, 18.0, Color("83532cb0"))
		draw_arc(center, 19.0, -PI / 2, TAU * growth - PI / 2, 36, Color("48e5d6"), 2.5, true)
		draw_texture_rect_region(sheet, Rect2(center - size * 0.5, size), src)


var _grove_ground: GradientTexture2D


func _draw_animated_fish_school(cell: Vector2i, center: Vector2, ratio: float) -> void:
	# Age of Empires-style circling Nile fish school with tail-swish animation & water ripples!
	var h := hash(cell)
	var fish_count := clampi(int(ceil(ratio * 4.0)), 1, 4)
	var dir_sign := 1.0 if ((h & 1) == 0) else -1.0
	var frame_sz := FISH_SWIM.get_size() * 0.5

	# Subtle expanding concentric water ripples around the school
	for ri in range(2):
		var phase := fposmod(_visual_time * 0.42 + float(ri) * 0.5 + float((h >> 3) & 31) * 0.03, 1.0)
		var r_px := lerpf(10.0, 29.0, phase)
		var alpha := sin(phase * PI) * 0.30
		draw_arc(center, r_px, 0.0, TAU, 24, Color(0.84, 0.96, 0.98, alpha), 1.2, true)

	for fi in range(fish_count):
		var base_ang := (TAU * float(fi) / float(fish_count)) + float((h >> (4 + fi * 3)) & 31) * 0.09
		var angular_speed := dir_sign * (0.95 + float(fi % 2) * 0.22)
		var ang := base_ang + _visual_time * angular_speed
		var rx := 13.0 + float(fi % 2) * 6.5
		var ry := 10.5 + float((fi + 1) % 2) * 5.5
		var pos := center + Vector2(cos(ang) * rx, sin(ang) * ry)

		# Tangent velocity vector -> sprite points UP (0, -1), so rotation = tangent.angle() + PI/2
		var tangent := Vector2(-sin(ang) * rx * angular_speed, cos(ang) * ry * angular_speed)
		var rot := tangent.angle() + PI * 0.5

		# 4-frame tail-swish cycle (0: left, 1: center, 2: right, 3: center)
		var frame := int(_visual_time * 7.5 + float(fi) * 1.9 + float(h & 7)) % 4
		var src := Rect2(Vector2(frame % 2, frame >> 1) * frame_sz, frame_sz).grow(-1.0)
		var fsize := Vector2(21.0, 21.0) * (0.86 + float(fi % 3) * 0.11)

		# Underwater shadow slightly offset down-right
		draw_set_transform(pos + Vector2(2.5, 4.0), rot, Vector2.ONE)
		draw_texture_rect_region(FISH_SWIM, Rect2(-fsize * 0.5, fsize), src, Color(0.03, 0.16, 0.20, 0.42))
		# Fish slightly tinted by Nile water clarity
		draw_set_transform(pos, rot, Vector2.ONE)
		draw_texture_rect_region(FISH_SWIM, Rect2(-fsize * 0.5, fsize), src, Color(0.92, 0.98, 1.0, 0.95))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_wild_deposits() -> void:
	var grid := simulation.grid
	var cells := grid.get_deposits_in_rect(_vis_bounds)
	# Blend the soil beneath all crowns first, including across chunk seams.
	for cell in cells:
		if grid.get_deposit(cell) != &"raw_wood" or not _is_cell_revealed_for_draw(cell):
			continue
		if _grove_ground == null:
			_grove_ground = GradientTexture2D.new()
			_grove_ground.fill = GradientTexture2D.FILL_RADIAL
			_grove_ground.fill_from = Vector2(0.5, 0.5)
			_grove_ground.fill_to = Vector2(1.0, 0.5)
			_grove_ground.gradient = Gradient.new()
			_grove_ground.gradient.colors = PackedColorArray([Color("515a20db"), Color("85853500")])
		var radius := 68.0 * lerpf(0.65, 1.0, grid.get_deposit_ratio(cell))
		draw_texture_rect(_grove_ground, Rect2(grid.cell_to_world_center(cell) - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), false)
	for cell in cells:
		var item := grid.get_deposit(cell)
		if not WILD_SHEETS.has(item) or not _is_cell_revealed_for_draw(cell):
			continue
		if item == &"fish":
			_draw_animated_fish_school(cell, grid.cell_to_world_center(cell), grid.get_deposit_ratio(cell))
			continue
		var sheet: Texture2D = WILD_SHEETS[item]
		var frame := sheet.get_size() * 0.5
		var index := (hash(cell) >> 12) & 3
		var src := Rect2(Vector2(index & 1, index >> 1) * frame, frame).grow(-1)
		var side := 76.0 if item in [&"raw_wood", &"dates"] else 62.0
		var size := Vector2.ONE * side * lerpf(0.78, 1.0, grid.get_deposit_ratio(cell))
		var center := grid.cell_to_world_center(cell)
		if item == &"raw_wood":
			var variation := hash(cell)
			center += Vector2(variation & 31, (variation >> 5) & 31) * 0.72 - Vector2.ONE * 11.0
			size *= 0.91 + float((variation >> 16) & 31) * 0.01
		var rect := Rect2(center - size * 0.5, size)
		if item != &"fish":
			var shadow := Rect2(rect.position + Vector2(3, 5), size)
			draw_texture_rect_region(sheet, shadow, src, Color(0.22, 0.11, 0.05, 0.24))
		draw_texture_rect_region(sheet, rect, src)


func _draw_ore_deposits() -> void:
	_draw_mineral_deposit(
		DataRegistry.ITEM_COPPER_ORE,
		Color(0.74, 0.58, 0.42),
		Color(0.54, 0.36, 0.25),
		Color(0.41, 0.27, 0.19),
		Color(0.27, 0.72, 0.58),
		Color(0.86, 0.48, 0.26)
	)
	_draw_mineral_deposit(
		DataRegistry.ITEM_TIN_ORE,
		Color(0.76, 0.72, 0.63),
		Color(0.56, 0.59, 0.62),
		Color(0.42, 0.46, 0.51),
		Color(0.80, 0.86, 0.91),
		Color(0.66, 0.72, 0.77)
	)
	_draw_mineral_deposit(
		DataRegistry.ITEM_GOLD_ORE,
		Color(0.74, 0.63, 0.42),
		Color(0.48, 0.41, 0.31),
		Color(0.36, 0.30, 0.22),
		Color(0.99, 0.85, 0.26),
		Color(1.0, 0.96, 0.62)
	)


func _draw_mineral_deposit(
	item_id: StringName,
	rim_col: Color,
	body_col: Color,
	core_col: Color,
	vein_col: Color,
	glint_col: Color
) -> void:
	if _draw_painted_deposit_tiles(item_id):
		return
	var grid := simulation.grid
	var half := float(WorldGrid.TILE_SIZE) * 0.5
	var matching_cells: Array[Vector2i] = []
	for cell_key in grid.deposits:
		if grid.deposits[cell_key] == item_id and _is_cell_revealed_for_draw(cell_key):
			matching_cells.append(cell_key)
	if matching_cells.is_empty():
		return

	for cell in matching_cells:
		var c := grid.cell_to_world_center(cell)
		var mask := _get_deposit_mask(cell, item_id)
		var sc := _get_deposit_visual_scale(cell)
		_draw_organic_blob_tile(c, half, mask, 34.0 * sc, rim_col)
	for cell in matching_cells:
		var c := grid.cell_to_world_center(cell)
		var mask := _get_deposit_mask(cell, item_id)
		var sc := _get_deposit_visual_scale(cell)
		_draw_organic_blob_tile(c, half, mask, 27.0 * sc, body_col)
	for cell in matching_cells:
		var c := grid.cell_to_world_center(cell)
		var mask := _get_deposit_mask(cell, item_id)
		var sc := _get_deposit_visual_scale(cell)
		_draw_organic_blob_tile(c, half, mask, 19.0 * sc, core_col)

	for cell in matching_cells:
		var c := grid.cell_to_world_center(cell)
		var ratio := grid.get_deposit_ratio(cell)
		var sc := _get_deposit_visual_scale(cell)
		var seed_val := int(cell.x * 43 + cell.y * 71)
		var shimmer := 0.75 + 0.25 * sin(simulation.sim_time * 2.6 + float(seed_val))
		var vein_count := clampi(int(ceil(ratio * 3.0)), 1, 3)
		for j in range(vein_count):
			var ox := float(((seed_val + j * 19) % 27) - 13) * sc
			var oy := float(((seed_val * 3 + j * 13) % 27) - 13) * sc
			var p := c + Vector2(ox, oy)
			var vr := 4.6 * lerpf(0.62, 1.0, ratio)
			draw_circle(p + Vector2(1.8, 2.2) * sc, vr + 0.2, Color(0.18, 0.12, 0.06, 0.35))
			draw_circle(p, vr, vein_col)
			var g_col := glint_col
			g_col.a *= shimmer
			draw_circle(p + Vector2(-1.4, -1.4) * sc, 2.1 * lerpf(0.62, 1.0, ratio), g_col)


func _get_deposit_mask(cell: Vector2i, item_id: StringName) -> int:
	if simulation.grid.get_deposit_ratio(cell) < 0.55:
		return 0
	var mask := 0
	for i in range(4):
		var nb := cell + WorldGrid.CARDINAL_DIRS[i]
		if simulation.grid.get_deposit(nb) == item_id and simulation.grid.get_deposit_ratio(nb) >= 0.55:
			mask |= WorldGrid.DIR_BITS[i]
	return mask


func _draw_organic_blob_tile(center: Vector2, half: float, mask: int, radius: float, color: Color) -> void:
	draw_circle(center, radius, color)
	if (mask & WorldGrid.BIT_NORTH) != 0:
		draw_rect(Rect2(center.x - radius, center.y - half, radius * 2.0, half), color)
	if (mask & WorldGrid.BIT_SOUTH) != 0:
		draw_rect(Rect2(center.x - radius, center.y, radius * 2.0, half), color)
	if (mask & WorldGrid.BIT_EAST) != 0:
		draw_rect(Rect2(center.x, center.y - radius, half, radius * 2.0), color)
	if (mask & WorldGrid.BIT_WEST) != 0:
		draw_rect(Rect2(center.x - half, center.y - radius, half, radius * 2.0), color)
	if (mask & WorldGrid.BIT_NORTH) != 0 and (mask & WorldGrid.BIT_EAST) != 0:
		draw_rect(Rect2(center.x, center.y - half, half, half), color)
	if (mask & WorldGrid.BIT_NORTH) != 0 and (mask & WorldGrid.BIT_WEST) != 0:
		draw_rect(Rect2(center.x - half, center.y - half, half, half), color)
	if (mask & WorldGrid.BIT_SOUTH) != 0 and (mask & WorldGrid.BIT_EAST) != 0:
		draw_rect(Rect2(center.x, center.y, half, half), color)
	if (mask & WorldGrid.BIT_SOUTH) != 0 and (mask & WorldGrid.BIT_WEST) != 0:
		draw_rect(Rect2(center.x - half, center.y, half, half), color)


func _draw_decor_shadows() -> void:
	var grid := simulation.grid

	for cell_key in grid.decor:
		var cell: Vector2i = cell_key
		if not _vis_bounds.has_point(cell) or not _is_cell_revealed_for_draw(cell):
			continue
		var item: Dictionary = grid.decor[cell_key]
		var center := grid.cell_to_world_center(cell) + Vector2(item["offset"])
		var s := float(item["scale"])
		if item["kind"] == &"palm":
			var sway := sin(simulation.sim_time * 1.45 + float(cell.x) * 0.7 + float(cell.y) * 0.5) * 2.0
			var crown_shadow := center + SHADOW_DIR * (21.0 * s) + Vector2(sway, sway * 0.4)
			draw_line(center + Vector2(2, 2), crown_shadow, SHADOW_COLOR, 6.0 * s)
			var base_rot := float(item["variant"]) * 0.45
			for i in range(7):
				var ang := base_rot + float(i) * TAU / 7.0
				var fdir := Vector2(cos(ang), sin(ang))
				var fperp := Vector2(-fdir.y, fdir.x)
				var flen := 21.0 * s
				var tip := crown_shadow + fdir * flen
				var mid := crown_shadow + fdir * (flen * 0.50)
				var shadow_poly := PackedVector2Array([
					crown_shadow,
					mid + fperp * (4.6 * s),
					tip,
					mid - fperp * (4.6 * s),
				])
				draw_colored_polygon(shadow_poly, SHADOW_COLOR)
		elif item["kind"] == &"rock":
			var r_shadow := center + SHADOW_DIR * (8.0 * s)
			draw_circle(r_shadow, 15.0 * s, SHADOW_COLOR)
			draw_circle(r_shadow + Vector2(8.0 * s, -4.0 * s), 9.0 * s, SHADOW_COLOR)
		elif item["kind"] == &"ruins":
			var ru_sh := center + SHADOW_DIR * (7.5 * s)
			draw_rect(Rect2(ru_sh - Vector2(15.0, 9.0) * s, Vector2(22.0, 14.0) * s), SHADOW_COLOR)
			draw_circle(ru_sh + Vector2(9.0 * s, 5.0 * s), 8.5 * s, SHADOW_COLOR)
		elif item["kind"] == &"scrub":
			var sc_sh := center + SHADOW_DIR * (5.5 * s)
			draw_circle(sc_sh + Vector2(-5.0, 2.0) * s, 9.0 * s, SHADOW_COLOR)
			draw_circle(sc_sh + Vector2(7.0, -3.0) * s, 7.5 * s, SHADOW_COLOR)
		elif item["kind"] == &"bones":
			var bn_sh := center + SHADOW_DIR * (4.0 * s)
			draw_circle(bn_sh, 10.5 * s, SHADOW_COLOR)
		elif item["kind"] == &"dune_boulder":
			var db_sh := center + SHADOW_DIR * (7.5 * s)
			draw_circle(db_sh + Vector2(-4.0, 2.0) * s, 12.0 * s, SHADOW_COLOR)
			draw_circle(db_sh + Vector2(9.0, 4.0) * s, 9.0 * s, SHADOW_COLOR)
			draw_circle(db_sh + Vector2(2.0, -8.0) * s, 8.0 * s, SHADOW_COLOR)


const SPRITE_MARGIN := 6.0


func _world_sprite(data: BuildingData, tier: int) -> Texture2D:
	if data.sprite_texture != null:
		return data.sprite_texture
	# The catalogue uses the completed monument. Only the map shows construction stages.
	if data.category == BuildingData.Category.MONUMENT and tier < data.tier_requirements.size():
		var stage := AssetLibrary.get_building_sprite(StringName("%s_%d" % [data.visual_style, tier]))
		if stage != null:
			return stage
	return AssetLibrary.get_building_sprite(data.visual_style)


func _draw_buildings() -> void:
	for b_id in simulation.buildings:
		var b: BuildingInstance = simulation.buildings[b_id]
		if not _vis_bounds.intersects(Rect2i(b.origin, b.data.footprint)):
			continue
		var rect := b.get_world_rect()
		var center := rect.get_center()
		var scale_f := _get_building_pop_scale(b)

		draw_set_transform(center, 0.0, Vector2(scale_f, scale_f))
		var local_rect := Rect2(-rect.size * 0.5, rect.size)

		if b.is_under_construction:
			_draw_construction_site(b, local_rect)
			if b.is_paused:
				draw_rect(local_rect.grow(-4.0), Color(0.10, 0.14, 0.22, 0.30))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			continue

		var b_tex := _world_sprite(b.data, b.tier)
		if b_tex != null:
			draw_texture_rect(b_tex, local_rect.grow(SPRITE_MARGIN), false)
			for item_id in b.data.get_output_item_ids():
				var visible_count := mini(b.get_output_count(item_id), 4)
				for i in range(visible_count):
					var offset := (float(i) - float(visible_count - 1) * 0.5) * 12.0
					_draw_item_by_id(item_id, Vector2(local_rect.get_center().x + offset, local_rect.end.y - 17.0), 0.55)
			if b.is_working:
				if b.data.category == BuildingData.Category.EXTRACTION and b.data.placement_mode == BuildingData.PlacementMode.NEAR_OR_ON_DEPOSIT and not b.is_paused:
					_draw_extractor_miner_sprite(b, local_rect)
		else:
			match b.data.visual_style:
				&"clay_extractor":
					_draw_clay_extractor(b, local_rect)
				&"water_pump":
					_draw_water_pump(b, local_rect)
				&"reed_harvester":
					_draw_reed_harvester(b, local_rect)
				&"limestone_quarry":
					_draw_limestone_quarry(b, local_rect)
				&"wheat_field":
					_draw_wheat_field(b, local_rect)
				&"brick_workshop":
					_draw_brick_workshop(b, local_rect)
				&"stone_mason":
					_draw_stone_mason(b, local_rect)
				&"scribe_workshop":
					_draw_scribe_workshop(b, local_rect)
				&"bakery":
					_draw_bakery(b, local_rect)
				&"copper_mine":
					_draw_ore_mine(b, local_rect, DataRegistry.ITEM_COPPER_ORE, Color(0.76, 0.42, 0.22), Color(0.24, 0.64, 0.56))
				&"tin_mine":
					_draw_ore_mine(b, local_rect, DataRegistry.ITEM_TIN_ORE, Color(0.54, 0.60, 0.66), Color(0.42, 0.47, 0.54))
				&"gold_mine":
					_draw_ore_mine(b, local_rect, DataRegistry.ITEM_GOLD_ORE, Color(0.95, 0.78, 0.20), Color(0.68, 0.49, 0.14))
				&"copper_smelter":
					_draw_foundry(b, local_rect, DataRegistry.ITEM_COPPER_ORE, DataRegistry.ITEM_WATER, DataRegistry.ITEM_COPPER_INGOT, Color(0.84, 0.42, 0.18), Color(0.96, 0.58, 0.24))
				&"bronze_foundry":
					_draw_foundry(b, local_rect, DataRegistry.ITEM_COPPER_INGOT, DataRegistry.ITEM_TIN_ORE, DataRegistry.ITEM_BRONZE_INGOT, Color(0.75, 0.54, 0.20), Color(0.94, 0.74, 0.30))
				&"gold_refinery":
					_draw_foundry(b, local_rect, DataRegistry.ITEM_GOLD_ORE, DataRegistry.ITEM_BRONZE_INGOT, DataRegistry.ITEM_GOLD_BAR, Color(0.96, 0.78, 0.20), Color(1.0, 0.92, 0.46))
				&"warehouse":
					_draw_warehouse(b, local_rect)
				&"worker_hut":
					_draw_worker_hut(b, local_rect)
				&"artisan_house":
					_draw_artisan_house(b, local_rect)
				&"survey_obelisk":
					_draw_survey_obelisk(b, local_rect)
				&"mastaba":
					_draw_mastaba(b, local_rect)
				&"step_pyramid":
					_draw_step_pyramid(b, local_rect)
				&"great_pyramid":
					_draw_great_pyramid(b, local_rect)
				_:
					_draw_generic_building(b, local_rect)

		if b.data.building_tier >= 2:
			_draw_tier2_ornament(local_rect)

		if b.is_paused:
			draw_rect(local_rect.grow(-4.0), Color(0.10, 0.14, 0.22, 0.30))

		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_building_progress_bars() -> void:
	if simulation == null:
		return
	for b_id in simulation.buildings:
		var b: BuildingInstance = simulation.buildings[b_id]
		if not _vis_bounds.intersects(Rect2i(b.origin, b.data.footprint)):
			continue
		if not _is_cell_revealed_for_draw(b.origin):
			continue
		var rect := b.get_world_rect()
		if b.is_under_construction:
			_draw_construction_progress_bar(b, rect)
			continue
		if b.data.category == BuildingData.Category.MONUMENT:
			_draw_mastaba_overlay(b, rect)
		elif b.is_upgrading:
			var up_ratio := b.upgrade_progress if b.is_upgrade_funded() else b.get_upgrade_funding_ratio()
			var up_col := Color(0.32, 0.86, 0.78) if b.is_upgrade_funded() else Color(0.92, 0.64, 0.24)
			_draw_mini_progress_bar(Rect2(rect.position.x + 14.0, rect.position.y - 10.0, rect.size.x - 28.0, 6.0), up_ratio, up_col)
		if b.is_working:
			_draw_mini_progress_bar(Rect2(rect.position.x + 14.0, rect.end.y - 8.0, rect.size.x - 28.0, 5.0), b.work_progress, Color(0.95, 0.78, 0.24))


func _get_building_pop_scale(b: BuildingInstance) -> float:
	var s := 1.0
	if b.pop_anim_timer > 0.0:
		var t := 1.0 - (b.pop_anim_timer / 0.30)
		s = 1.0 + sin(t * PI) * 0.14 - (1.0 - t) * (1.0 - t) * 0.30
	return s


func _draw_generic_building(b: BuildingInstance, r: Rect2) -> void:
	var base := r.grow(-6.0)
	draw_rect(base, Color(0.80, 0.68, 0.48))
	draw_rect(base, Color(0.50, 0.36, 0.20), false, 2.0)
	if b.is_working:
		_draw_mini_progress_bar(Rect2(r.position.x + 12.0, r.end.y - 12.0, r.size.x - 24.0, 6.0), b.work_progress, Color(0.90, 0.62, 0.24))


func _draw_construction_site(b: BuildingInstance, r: Rect2) -> void:
	var funded := b.is_construction_funded()
	var p := clampf(b.construction_progress, 0.0, 1.0)
	var draw_r := r.grow(5.0)
	var frame_sz := CONSTRUCTION_STAGES.get_size() * 0.5
	var target_tex := _world_sprite(b.data, b.tier)

	# Subtle lively hammer-tap micro-pulse when builders are actively raising the site!
	if funded and p > 0.0 and not b.is_paused:
		var pulse := 1.0 + sin(_visual_time * 10.5 + float(b.id) * 1.7) * 0.012
		var ps := draw_r.size * pulse
		draw_r = Rect2(draw_r.get_center() - ps * 0.5, ps)

	var draw_stage := func(stage_idx: int, alpha: float) -> void:
		if alpha <= 0.01:
			return
		var src := Rect2(Vector2(stage_idx % 2, stage_idx >> 1) * frame_sz, frame_sz).grow(-2.0)
		draw_texture_rect_region(CONSTRUCTION_STAGES, draw_r, src, Color(1.0, 1.0, 1.0, alpha))

	if not funded:
		# Unfunded foundation: faint blueprint ghost of the target building inside the staked rope yard!
		if target_tex != null:
			draw_texture_rect(target_tex, draw_r.grow(-4.0), false, Color(0.95, 0.90, 0.78, 0.24))
		draw_stage.call(0, 0.96)
		var rim_a := 0.50 + 0.25 * sin(_visual_time * 3.2 + float(b.id))
		draw_rect(r.grow(-5.0), Color(0.95, 0.76, 0.30, rim_a), false, 1.8)
		return

	# Funded & actively building: smooth 4-stage progression -> reveals the real finished building!
	if p < 0.32:
		var t := clampf(p / 0.32, 0.0, 1.0)
		if target_tex != null:
			draw_texture_rect(target_tex, draw_r.grow(-4.0), false, Color(1.0, 1.0, 1.0, lerpf(0.24, 0.14, t)))
		draw_stage.call(0, 1.0 - t * 0.85)
		draw_stage.call(1, t)
	elif p < 0.65:
		var t := clampf((p - 0.32) / 0.33, 0.0, 1.0)
		draw_stage.call(1, 1.0 - t * 0.85)
		draw_stage.call(2, t)
	elif p < 0.88:
		var t := clampf((p - 0.65) / 0.23, 0.0, 1.0)
		draw_stage.call(2, 1.0 - t * 0.85)
		draw_stage.call(3, t)
	else:
		var t := clampf((p - 0.88) / 0.12, 0.0, 1.0)
		if target_tex != null:
			draw_texture_rect(target_tex, draw_r, false, Color(1.0, 1.0, 1.0, t))
			draw_stage.call(3, 1.0 - t * 0.85)
		else:
			draw_stage.call(3, 1.0)


func _draw_construction_progress_bar(b: BuildingInstance, rect: Rect2) -> void:
	var funded := b.is_construction_funded()
	var bar_w := minf(rect.size.x - 16.0, 96.0)
	var bar_h := 9.0
	var bar_pos := Vector2(rect.get_center().x - bar_w * 0.5, rect.position.y - 14.0)
	var bg_r := Rect2(bar_pos, Vector2(bar_w, bar_h))
	draw_rect(bg_r, Color(0.16, 0.11, 0.07, 0.92))
	draw_rect(bg_r, Color(0.88, 0.54, 0.24) if not funded else Color(0.92, 0.74, 0.30), false, 1.5)
	var inner := bg_r.grow(-2.0)
	var ratio := b.construction_progress if funded else b.get_construction_funding_ratio()
	var fill_col := Color(0.44, 0.72, 0.94) if b.is_paused else (Color(0.88, 0.54, 0.24) if not funded else Color(0.96, 0.78, 0.26))
	if ratio > 0.0:
		draw_rect(Rect2(inner.position, Vector2(inner.size.x * clampf(ratio, 0.0, 1.0), inner.size.y)), fill_col)


func _draw_worker_hut(b: BuildingInstance, r: Rect2) -> void:
	# Authentic top-down mudbrick courtyard house with reed shade awning, palm mat & clay amphora.
	var compound := r.grow(-6.0)
	draw_rect(compound, Color(0.82, 0.69, 0.48))
	draw_rect(compound, Color(0.54, 0.39, 0.22), false, 2.0)

	# Sun-baked mudbrick main dwelling on the left/top-left.
	var roof := Rect2(compound.position + Vector2(5.0, 5.0), Vector2(compound.size.x * 0.56, compound.size.y - 10.0))
	draw_rect(Rect2(roof.position + Vector2(4.0, 5.0), roof.size), Color(0.28, 0.17, 0.08, 0.30))
	draw_rect(roof, Color(0.87, 0.74, 0.52))
	draw_rect(roof.grow(-5.0), Color(0.79, 0.65, 0.44))
	draw_rect(roof, Color(0.50, 0.34, 0.18), false, 2.0)
	# Roof parapet wooden beams.
	for i in range(4):
		var by := roof.position.y + 12.0 + float(i) * 24.0
		draw_line(Vector2(roof.position.x + 6.0, by), Vector2(roof.end.x - 6.0, by), Color(0.62, 0.45, 0.26, 0.75), 2.2)

	# Courtyard woven reed shade awning on right.
	var awning := Rect2(Vector2(roof.end.x + 5.0, compound.position.y + 8.0), Vector2(compound.size.x * 0.34, 42.0))
	draw_rect(Rect2(awning.position + Vector2(3.0, 4.0), awning.size), Color(0.28, 0.17, 0.08, 0.26))
	draw_rect(awning, Color(0.94, 0.87, 0.70))
	draw_rect(Rect2(awning.position.x, awning.position.y + 6.0, awning.size.x, 4.0), Color(0.78, 0.40, 0.22, 0.85))
	draw_rect(Rect2(awning.position.x, awning.end.y - 10.0, awning.size.x, 4.0), Color(0.78, 0.40, 0.22, 0.85))
	draw_rect(awning, Color(0.52, 0.36, 0.20), false, 1.6)

	# Courtyard clay water jar & woven mat.
	var mat := Rect2(Vector2(roof.end.x + 8.0, awning.end.y + 12.0), Vector2(awning.size.x - 6.0, 22.0))
	draw_rect(mat, Color(0.74, 0.58, 0.33))
	draw_rect(mat, Color(0.55, 0.40, 0.20), false, 1.3)
	var jar_p := Vector2(mat.get_center().x + 6.0, mat.end.y + 12.0)
	draw_circle(jar_p, 5.2, Color(0.66, 0.34, 0.18))
	draw_circle(jar_p + Vector2(-1.2, -1.2), 2.0, Color(0.86, 0.56, 0.36))
	if b.road_connected and not b.is_paused:
		# Subtle warm hearth glow indicator in courtyard showing inhabited house.
		draw_circle(Vector2(mat.position.x + 4.0, mat.end.y + 12.0), 3.6, Color(0.98, 0.72, 0.24, 0.85))


func _draw_artisan_house(b: BuildingInstance, r: Rect2) -> void:
	# Tier-2 whitewashed lime-plaster courtyard villa with lapis-blue awning & garden pool.
	var compound := r.grow(-5.5)
	draw_rect(compound, Color(0.93, 0.89, 0.79))
	draw_rect(compound, Color(0.56, 0.45, 0.28), false, 2.2)

	# Two-level whitewashed plaster wings forming an L-shaped noble villa.
	var main_wing := Rect2(compound.position + Vector2(5.0, 5.0), Vector2(compound.size.x - 10.0, 44.0))
	draw_rect(Rect2(main_wing.position + Vector2(4.0, 5.0), main_wing.size), Color(0.24, 0.15, 0.08, 0.30))
	draw_rect(main_wing, Color(0.97, 0.94, 0.86))
	draw_rect(main_wing.grow(-5.0), Color(0.88, 0.83, 0.72))
	draw_rect(main_wing, Color(0.56, 0.44, 0.26), false, 1.8)
	# Lapis-blue decorative frieze band along roof terrace.
	draw_rect(Rect2(main_wing.position.x + 5.0, main_wing.position.y + 5.0, main_wing.size.x - 10.0, 5.0), Color(0.18, 0.46, 0.64))

	var west_wing := Rect2(compound.position + Vector2(5.0, 51.0), Vector2(44.0, compound.size.y - 56.0))
	draw_rect(Rect2(west_wing.position + Vector2(3.0, 4.0), west_wing.size), Color(0.24, 0.15, 0.08, 0.26))
	draw_rect(west_wing, Color(0.96, 0.92, 0.83))
	draw_rect(west_wing.grow(-4.0), Color(0.86, 0.80, 0.68))
	draw_rect(west_wing, Color(0.56, 0.44, 0.26), false, 1.6)

	# Shaded courtyard with turquoise lotus basin & lush palms.
	var court := Rect2(Vector2(west_wing.end.x + 6.0, main_wing.end.y + 6.0), Vector2(compound.end.x - west_wing.end.x - 12.0, compound.end.y - main_wing.end.y - 12.0))
	draw_rect(court, Color(0.84, 0.76, 0.60))
	var pool := court.grow(-8.0)
	draw_rect(pool, Color(0.18, 0.58, 0.72))
	draw_rect(pool.grow(-3.0), Color(0.30, 0.74, 0.86, 0.70))
	draw_rect(pool, Color(0.76, 0.68, 0.50), false, 1.6)
	if b.road_connected and not b.is_paused:
		draw_circle(pool.get_center(), 3.2, Color(0.98, 0.86, 0.36, 0.90))


func _draw_clay_extractor(b: BuildingInstance, r: Rect2) -> void:
	var apron := r.grow(-6.0)
	draw_rect(apron, Color(0.75, 0.57, 0.36))
	draw_rect(apron, Color(0.55, 0.38, 0.20), false, 2.0)

	var pit_center := Vector2(r.position.x + 34.0, r.end.y - 34.0)
	draw_circle(pit_center, 21.0, Color(0.54, 0.27, 0.14))
	draw_circle(pit_center + Vector2(-2, -2), 14.5, Color(0.45, 0.20, 0.10))
	draw_circle(pit_center + Vector2(-5, -5), 5.0, Color(0.76, 0.45, 0.26, 0.55))

	var dig_bob := sin(b.work_anim_phase) * 2.5 if b.is_working else 0.0
	draw_line(pit_center + Vector2(-10, 6), pit_center + Vector2(10 + dig_bob, -12 + dig_bob), Color(0.49, 0.31, 0.16), 3.5)
	draw_circle(pit_center + Vector2(10 + dig_bob, -12 + dig_bob), 4.5, Color(0.68, 0.36, 0.19))

	var roof := Rect2(r.position.x + 10.0, r.position.y + 10.0, r.size.x - 20.0, 54.0)
	var pulse := sin(b.work_anim_phase * 0.8) * 1.4 if b.is_working else 0.0
	roof = roof.grow(pulse)

	draw_rect(Rect2(roof.position + Vector2(5, 6), roof.size), Color(0.32, 0.20, 0.10, 0.32))
	draw_rect(roof, Color(0.72, 0.55, 0.31))
	var awning := roof.grow(-4.0)
	draw_rect(awning, Color(0.95, 0.89, 0.75))
	draw_rect(Rect2(awning.position.x, awning.position.y + 6.0, awning.size.x, 5.0), Color(0.78, 0.37, 0.22, 0.85))
	draw_rect(Rect2(awning.position.x, awning.end.y - 11.0, awning.size.x, 5.0), Color(0.78, 0.37, 0.22, 0.85))
	draw_line(Vector2(awning.position.x + 28.0, awning.position.y), Vector2(awning.position.x + 28.0, awning.end.y), Color(0.84, 0.75, 0.58), 2.0)
	draw_line(Vector2(awning.end.x - 28.0, awning.position.y), Vector2(awning.end.x - 28.0, awning.end.y), Color(0.84, 0.75, 0.58), 2.0)
	draw_rect(roof, Color(0.46, 0.30, 0.16), false, 2.0)

	for corner in [roof.position, Vector2(roof.end.x, roof.position.y), Vector2(roof.position.x, roof.end.y), roof.end]:
		draw_circle(corner, 4.0, Color(0.42, 0.25, 0.12))

	var basket_rect := Rect2(r.end.x - 56.0, r.end.y - 52.0, 44.0, 38.0)
	draw_rect(basket_rect, Color(0.67, 0.49, 0.27))
	draw_rect(basket_rect, Color(0.45, 0.30, 0.14), false, 2.0)

	var clay_count := b.get_output_count(DataRegistry.ITEM_CLAY)
	var slots: Array[Vector2] = [
		basket_rect.position + Vector2(11, 11),
		basket_rect.position + Vector2(22, 11),
		basket_rect.position + Vector2(33, 11),
		basket_rect.position + Vector2(15, 27),
		basket_rect.position + Vector2(29, 27),
	]
	for i in range(mini(clay_count, slots.size())):
		_draw_clay_ball(slots[i], 6.0)

	if b.is_working:
		_draw_mini_progress_bar(Rect2(r.position.x + 14.0, r.end.y - 10.0, r.size.x - 28.0, 5.0), b.work_progress, Color(0.85, 0.50, 0.24))


func _draw_water_pump(b: BuildingInstance, r: Rect2) -> void:
	var quay := r.grow(-6.0)
	draw_rect(quay, Color(0.83, 0.75, 0.58))
	draw_rect(quay, Color(0.54, 0.45, 0.30), false, 2.0)

	var basin := Rect2(r.position.x + 12.0, r.position.y + 14.0, 46.0, r.size.y - 34.0)
	draw_rect(basin, Color(0.62, 0.54, 0.39))
	var water_rect := basin.grow(-5.0)
	draw_rect(water_rect, Color(0.18, 0.55, 0.74))
	draw_rect(water_rect.grow(-4.0), Color(0.26, 0.67, 0.84, 0.65))
	draw_rect(basin, Color(0.45, 0.37, 0.24), false, 1.8)

	var basin_c := water_rect.get_center()
	if b.is_working:
		var r_wave := fposmod(simulation.sim_time * 18.0 + float(b.id) * 5.0, 14.0)
		var r_alpha := clampf(1.0 - r_wave / 14.0, 0.0, 1.0) * 0.72
		draw_arc(basin_c, 3.0 + r_wave, 0.0, TAU, 20, Color(0.80, 0.96, 1.0, r_alpha), 1.8)

	var swing := sin(b.work_anim_phase) * 6.0 if b.is_working else 0.0
	var pivot := Vector2(basin.end.x + 4.0, basin_c.y)
	var bucket_pt := Vector2(basin_c.x - 4.0, basin_c.y + swing)
	var weight_pt := Vector2(pivot.x + 14.0, basin_c.y - swing * 0.5)

	draw_line(bucket_pt, weight_pt, Color(0.50, 0.32, 0.16), 4.0)
	draw_circle(pivot, 5.0, Color(0.42, 0.26, 0.13))
	draw_circle(bucket_pt, 5.5, Color(0.16, 0.48, 0.68))
	draw_circle(weight_pt, 4.8, Color(0.65, 0.52, 0.35))

	var roof := Rect2(r.position.x + 64.0, r.position.y + 12.0, 50.0, 44.0)
	draw_rect(Rect2(roof.position + Vector2(4, 5), roof.size), Color(0.28, 0.18, 0.09, 0.30))
	draw_rect(roof, Color(0.68, 0.55, 0.36))
	var awning := roof.grow(-3.5)
	draw_rect(awning, Color(0.95, 0.91, 0.80))
	draw_rect(Rect2(awning.position.x, awning.position.y + 5.0, awning.size.x, 5.0), Color(0.17, 0.54, 0.70))
	draw_rect(Rect2(awning.position.x, awning.end.y - 10.0, awning.size.x, 5.0), Color(0.17, 0.54, 0.70))
	draw_rect(roof, Color(0.42, 0.32, 0.18), false, 1.8)

	var rack := Rect2(r.position.x + 64.0, r.end.y - 58.0, 50.0, 42.0)
	draw_rect(rack, Color(0.68, 0.52, 0.31))
	draw_rect(rack, Color(0.44, 0.30, 0.15), false, 1.8)

	var water_count := b.get_output_count(DataRegistry.ITEM_WATER)
	var jar_slots: Array[Vector2] = [
		rack.position + Vector2(12, 12),
		rack.position + Vector2(25, 12),
		rack.position + Vector2(38, 12),
		rack.position + Vector2(18, 29),
		rack.position + Vector2(33, 29),
	]
	for i in range(mini(water_count, jar_slots.size())):
		_draw_water_jar(jar_slots[i], 0.92)

	if b.is_working:
		_draw_mini_progress_bar(Rect2(r.position.x + 14.0, r.end.y - 10.0, r.size.x - 28.0, 5.0), b.work_progress, Color(0.24, 0.72, 0.90))


func _draw_limestone_quarry(b: BuildingInstance, r: Rect2) -> void:
	# Pale dusty limestone quarry apron.
	var apron := r.grow(-6.0)
	draw_rect(apron, Color(0.84, 0.79, 0.67))
	draw_rect(apron, Color(0.54, 0.49, 0.39), false, 2.0)

	# Stepped recessed limestone quarry pit (left half).
	var pit := Rect2(r.position.x + 12.0, r.position.y + 14.0, 50.0, r.size.y - 34.0)
	draw_rect(pit, Color(0.75, 0.70, 0.59))
	var ledge := pit.grow(-7.0)
	draw_rect(ledge, Color(0.65, 0.60, 0.50))
	var deep := ledge.grow(-8.0)
	draw_rect(deep, Color(0.55, 0.50, 0.41))
	draw_rect(pit, Color(0.46, 0.41, 0.32), false, 1.8)

	# Wooden quarry derrick crane arm swinging gently while cutting stone.
	var pivot := Vector2(pit.end.x + 4.0, pit.get_center().y - 10.0)
	var swing := sin(b.work_anim_phase) * 5.0 if b.is_working else 0.0
	var tip := Vector2(pit.get_center().x - 2.0 + swing, pit.get_center().y + 10.0)

	draw_line(pivot, tip, Color(0.48, 0.32, 0.17), 4.5)
	draw_circle(pivot, 5.5, Color(0.40, 0.25, 0.12))
	_draw_limestone_chunk(tip, 0.78)

	# Top-right slate-striped quarry shelter canopy.
	var roof := Rect2(r.position.x + 68.0, r.position.y + 12.0, 46.0, 42.0)
	draw_rect(Rect2(roof.position + Vector2(4, 5), roof.size), Color(0.28, 0.20, 0.10, 0.28))
	draw_rect(roof, Color(0.66, 0.58, 0.44))
	var awning := roof.grow(-3.5)
	draw_rect(awning, Color(0.95, 0.93, 0.86))
	draw_rect(Rect2(awning.position.x, awning.position.y + 5.0, awning.size.x, 5.0), Color(0.48, 0.47, 0.44))
	draw_rect(Rect2(awning.position.x, awning.end.y - 10.0, awning.size.x, 5.0), Color(0.48, 0.47, 0.44))
	draw_rect(roof, Color(0.44, 0.39, 0.30), false, 1.8)

	# Bottom-right timber output pallet with raw limestone chunks (0..5).
	var pallet := Rect2(r.position.x + 68.0, r.end.y - 58.0, 46.0, 42.0)
	draw_rect(pallet, Color(0.69, 0.54, 0.34))
	draw_rect(pallet, Color(0.46, 0.32, 0.16), false, 1.8)

	var stone_count := b.get_output_count(DataRegistry.ITEM_LIMESTONE)
	var slots: Array[Vector2] = [
		pallet.position + Vector2(11, 12),
		pallet.position + Vector2(23, 12),
		pallet.position + Vector2(35, 12),
		pallet.position + Vector2(16, 29),
		pallet.position + Vector2(30, 29),
	]
	for i in range(mini(stone_count, slots.size())):
		_draw_limestone_chunk(slots[i], 0.85)

	if b.is_working:
		_draw_mini_progress_bar(Rect2(r.position.x + 14.0, r.end.y - 10.0, r.size.x - 28.0, 5.0), b.work_progress, Color(0.86, 0.82, 0.68))


func _draw_brick_workshop(b: BuildingInstance, r: Rect2) -> void:
	var base := r.grow(-6.0)
	draw_rect(base, Color(0.79, 0.65, 0.44))
	draw_rect(base, Color(0.54, 0.39, 0.22), false, 2.0)

	var shed := Rect2(r.position.x + 10.0, r.position.y + 10.0, 54.0, r.size.y - 26.0)
	draw_rect(Rect2(shed.position + Vector2(5, 6), shed.size), Color(0.30, 0.18, 0.09, 0.30))
	draw_rect(shed, Color(0.78, 0.62, 0.38))
	var shed_top := shed.grow(-4.0)
	draw_rect(shed_top, Color(0.91, 0.80, 0.59))

	for i in range(4):
		var by := shed_top.position.y + 10.0 + float(i) * 22.0
		draw_line(Vector2(shed_top.position.x, by), Vector2(shed_top.end.x, by), Color(0.67, 0.48, 0.27), 3.0)
	draw_rect(shed, Color(0.45, 0.29, 0.15), false, 2.0)

	var clay_trough := Rect2(shed.position.x + 6.0, shed.end.y - 48.0, 42.0, 20.0)
	draw_rect(clay_trough, Color(0.55, 0.37, 0.21))
	draw_rect(clay_trough.grow(-2.5), Color(0.44, 0.27, 0.14))
	var clay_in := b.get_input_count(DataRegistry.ITEM_CLAY)
	for i in range(mini(clay_in, 5)):
		var lx := clay_trough.position.x + 7.5 + float(i) * 6.8
		var ly := clay_trough.get_center().y + (2.0 if i % 2 == 1 else -2.0)
		_draw_clay_ball(Vector2(lx, ly), 4.0)

	var water_trough := Rect2(shed.position.x + 6.0, shed.end.y - 25.0, 42.0, 20.0)
	draw_rect(water_trough, Color(0.58, 0.50, 0.36))
	draw_rect(water_trough.grow(-2.5), Color(0.18, 0.46, 0.63))
	var water_in := b.get_input_count(DataRegistry.ITEM_WATER)
	for i in range(mini(water_in, 5)):
		var wx := water_trough.position.x + 7.5 + float(i) * 6.8
		var wy := water_trough.get_center().y + (1.5 if i % 2 == 1 else -1.5)
		_draw_water_jar(Vector2(wx, wy), 0.62)

	if b.is_working:
		var pulse := 0.5 + 0.5 * sin(b.work_anim_phase)
		var mold_rect := Rect2(shed.position.x + 12.0, shed.position.y + 12.0, 30.0, 22.0).grow(pulse * 1.8)
		draw_rect(mold_rect, Color(0.84, 0.42, 0.22, 0.90))
		draw_rect(mold_rect, Color(0.98, 0.84, 0.46), false, 2.0)

	var yard := Rect2(r.position.x + 68.0, r.position.y + 12.0, 48.0, r.size.y - 28.0)
	draw_rect(yard, Color(0.86, 0.74, 0.52))
	draw_rect(yard, Color(0.64, 0.49, 0.30), false, 1.5)

	for row in range(3):
		for col in range(2):
			var bx := yard.position.x + 6.0 + float(col) * 20.0
			var by := yard.position.y + 6.0 + float(row) * 11.5
			var drying_col := Color(0.75, 0.39, 0.23) if b.is_working else Color(0.72, 0.46, 0.30, 0.65)
			draw_rect(Rect2(bx, by, 15.0, 7.5), drying_col)
			draw_rect(Rect2(bx, by, 15.0, 7.5), Color(0.46, 0.21, 0.11, 0.7), false, 1.0)

	var brick_out := b.get_output_count(DataRegistry.ITEM_BRICK)
	var brick_slots: Array[Vector2] = [
		Vector2(yard.position.x + 13.0, yard.end.y - 34.0),
		Vector2(yard.position.x + 34.0, yard.end.y - 34.0),
		Vector2(yard.position.x + 13.0, yard.end.y - 21.0),
		Vector2(yard.position.x + 34.0, yard.end.y - 21.0),
		Vector2(yard.position.x + 23.5, yard.end.y - 9.0),
	]
	for i in range(mini(brick_out, brick_slots.size())):
		_draw_brick_item(brick_slots[i], 15.5, 9.0)

	if b.is_working:
		_draw_mini_progress_bar(Rect2(r.position.x + 12.0, r.end.y - 12.0, r.size.x - 24.0, 6.0), b.work_progress, Color(0.92, 0.48, 0.24))


func _draw_stone_mason(b: BuildingInstance, r: Rect2) -> void:
	# Dressed pale limestone courtyard floor.
	var base := r.grow(-6.0)
	draw_rect(base, Color(0.84, 0.80, 0.69))
	draw_rect(base, Color(0.52, 0.47, 0.38), false, 2.0)

	# Left half: Stone-carving timber pavilion with dark ochre/slate roof.
	var shed := Rect2(r.position.x + 10.0, r.position.y + 10.0, 54.0, r.size.y - 26.0)
	draw_rect(Rect2(shed.position + Vector2(5, 6), shed.size), Color(0.28, 0.18, 0.09, 0.30))
	draw_rect(shed, Color(0.58, 0.54, 0.46))
	var shed_top := shed.grow(-4.0)
	draw_rect(shed_top, Color(0.92, 0.89, 0.80))
	draw_rect(Rect2(shed_top.position.x, shed_top.position.y + 4.0, shed_top.size.x, 5.0), Color(0.45, 0.47, 0.52))
	draw_rect(shed, Color(0.39, 0.35, 0.29), false, 2.0)

	# Raw limestone input rack inside lower-left.
	var in_rack := Rect2(shed.position.x + 6.0, shed.end.y - 34.0, 42.0, 26.0)
	draw_rect(in_rack, Color(0.65, 0.60, 0.49))
	draw_rect(in_rack.grow(-2.5), Color(0.55, 0.50, 0.40))
	var raw_in := b.get_input_count(DataRegistry.ITEM_LIMESTONE)
	for i in range(mini(raw_in, 5)):
		var ix := in_rack.position.x + 8.0 + float(i % 3) * 12.5
		var iy := in_rack.position.y + 8.0 + float(i / 3) * 11.0
		_draw_limestone_chunk(Vector2(ix, iy), 0.68)

	# Active chisel workbench pulse when carving.
	if b.is_working:
		var pulse := 0.5 + 0.5 * sin(b.work_anim_phase)
		var bench := Rect2(shed.position.x + 13.0, shed.position.y + 16.0, 28.0, 20.0).grow(pulse * 1.6)
		draw_rect(bench, Color(0.95, 0.92, 0.82))
		draw_rect(bench, Color(0.92, 0.75, 0.28), false, 2.2)

	# Right half: Dressed cut-stone yard with crisp ashlar blocks (0..5).
	var yard := Rect2(r.position.x + 68.0, r.position.y + 12.0, 48.0, r.size.y - 28.0)
	draw_rect(yard, Color(0.89, 0.86, 0.77))
	draw_rect(yard, Color(0.60, 0.55, 0.45), false, 1.5)

	# Guide masonry workbench mark at top of yard.
	draw_rect(Rect2(yard.position.x + 8, yard.position.y + 8, 32, 20), Color(0.76, 0.72, 0.62))
	draw_rect(Rect2(yard.position.x + 8, yard.position.y + 8, 32, 20), Color(0.52, 0.48, 0.40), false, 1.2)

	var cut_out := b.get_output_count(DataRegistry.ITEM_CUT_STONE)
	var out_slots: Array[Vector2] = [
		Vector2(yard.position.x + 13.0, yard.end.y - 38.0),
		Vector2(yard.position.x + 34.0, yard.end.y - 38.0),
		Vector2(yard.position.x + 13.0, yard.end.y - 23.0),
		Vector2(yard.position.x + 34.0, yard.end.y - 23.0),
		Vector2(yard.position.x + 23.5, yard.end.y - 9.0),
	]
	for i in range(mini(cut_out, out_slots.size())):
		_draw_cut_stone_block(out_slots[i], 15.0, 10.5)

	if b.is_working:
		_draw_mini_progress_bar(Rect2(r.position.x + 12.0, r.end.y - 12.0, r.size.x - 24.0, 6.0), b.work_progress, Color(0.94, 0.84, 0.42))


func _draw_warehouse(b: BuildingInstance, r: Rect2) -> void:
	# Grand sandstone-and-lapis Egyptian depot courtyard!
	var outer := r.grow(-5.0)
	draw_rect(outer, Color(0.76, 0.64, 0.44))
	draw_rect(outer, Color(0.46, 0.34, 0.19), false, 2.2)

	# Twin vaulted storage roofs on north and south wings.
	var north_bay := Rect2(r.position.x + 10.0, r.position.y + 10.0, r.size.x - 20.0, 34.0)
	draw_rect(Rect2(north_bay.position + Vector2(4, 5), north_bay.size), Color(0.26, 0.16, 0.08, 0.30))
	draw_rect(north_bay, Color(0.89, 0.81, 0.63))
	draw_rect(Rect2(north_bay.position.x + 3.0, north_bay.position.y + 12.0, north_bay.size.x - 6.0, 8.0), Color(0.18, 0.42, 0.56))
	draw_rect(north_bay, Color(0.48, 0.36, 0.20), false, 2.0)

	# Central open loading & inventory courtyard displaying stored item variety!
	var court := Rect2(r.position.x + 12.0, r.position.y + 48.0, r.size.x - 24.0, 44.0)
	draw_rect(court, Color(0.68, 0.55, 0.36))
	draw_rect(court, Color(0.48, 0.35, 0.20), false, 1.5)

	# South storage wing with gold-trimmed eaves.
	var south_bay := Rect2(r.position.x + 10.0, r.end.y - 32.0, r.size.x - 20.0, 22.0)
	draw_rect(Rect2(south_bay.position + Vector2(3, 4), south_bay.size), Color(0.26, 0.16, 0.08, 0.26))
	draw_rect(south_bay, Color(0.89, 0.81, 0.63))
	draw_rect(Rect2(south_bay.position.x + 3.0, south_bay.position.y + 8.0, south_bay.size.x - 6.0, 5.0), Color(0.85, 0.64, 0.24))
	draw_rect(south_bay, Color(0.48, 0.36, 0.20), false, 1.8)

	# Render up to 5 distinct stored items cleanly inside the central depot courtyard!
	var stored_ids := b.get_stored_item_ids()
	var slot_positions: Array[Vector2] = [
		court.position + Vector2(18, 13),
		court.position + Vector2(52, 13),
		court.position + Vector2(86, 13),
		court.position + Vector2(34, 31),
		court.position + Vector2(70, 31),
	]
	for i in range(mini(stored_ids.size(), slot_positions.size())):
		_draw_item_by_id(stored_ids[i], slot_positions[i], 0.82)


func _draw_survey_obelisk(b: BuildingInstance, r: Rect2) -> void:
	# Ceremonial sandstone survey courtyard.
	var plaza := r.grow(-6.0)
	draw_rect(plaza, Color(0.84, 0.76, 0.56))
	draw_rect(plaza, Color(0.55, 0.44, 0.25), false, 2.0)

	# Carved compass stone floor lines.
	var c := Vector2.ZERO
	draw_line(Vector2(plaza.position.x + 8.0, 0.0), Vector2(plaza.end.x - 8.0, 0.0), Color(0.68, 0.56, 0.34, 0.65), 1.6)
	draw_line(Vector2(0.0, plaza.position.y + 8.0), Vector2(0.0, plaza.end.y - 8.0), Color(0.68, 0.56, 0.34, 0.65), 1.6)

	# Stepped granite pedestal.
	var ped1 := Rect2(c - Vector2(28, 28), Vector2(56, 56))
	draw_rect(ped1, Color(0.75, 0.65, 0.48))
	draw_rect(ped1, Color(0.46, 0.36, 0.22), false, 1.8)
	if b.survey_completed:
		draw_rect(ped1.grow(-4.0), Color(0.18, 0.52, 0.62), false, 2.4)

	var ped2 := Rect2(c - Vector2(18, 18), Vector2(36, 36))
	draw_rect(ped2, Color(0.62, 0.40, 0.31))
	draw_rect(ped2, Color(0.38, 0.22, 0.16), false, 1.6)

	# Tapered red-granite obelisk shaft converging to golden pyramidion apex!
	var shaft := Rect2(c - Vector2(12, 12), Vector2(24, 24))
	var apex := Rect2(c - Vector2(6, 6), Vector2(12, 12))
	_draw_sloped_pyramid_frustum(shaft, apex, Color(0.78, 0.50, 0.38), Color(0.66, 0.40, 0.30), Color(0.50, 0.29, 0.21), Color(0.72, 0.44, 0.34))

	# Gleaming golden pyramidion tip (brighter & pulsing when completed).
	var glow := 0.7 + 0.3 * sin(_visual_time * 3.2)
	var cap_col := Color(1.0, 0.90, 0.34) if b.survey_completed else Color(0.92, 0.72, 0.24)
	draw_rect(apex, cap_col)
	draw_rect(apex.grow(-2.2), Color(1.0, 0.98, 0.70, glow if b.survey_completed else 0.72))
	draw_rect(apex, Color(0.56, 0.38, 0.08), false, 1.4)

	# Corner survey braziers.
	for corner in [Vector2(-36, -36), Vector2(36, -36), Vector2(-36, 36), Vector2(36, 36)]:
		draw_circle(corner, 5.2, Color(0.48, 0.34, 0.18))
		if b.survey_completed:
			draw_circle(corner, 3.0, Color(1.0, 0.80, 0.24))


func _draw_obelisk_overlay(b: BuildingInstance, rect: Rect2) -> void:
	if b.tier_up_timer > 0.0:
		var t := 1.0 - (b.tier_up_timer / 1.8)
		var ring_r := 44.0 + t * 180.0
		var alpha := (1.0 - t) * 0.88
		draw_arc(rect.get_center(), ring_r, 0.0, TAU, 48, Color(1.0, 0.86, 0.34, alpha), 6.0 * (1.0 - t * 0.5))

	if b.survey_completed:
		return

	# Mini delivery progress bar right above active Survey Obelisk.
	var bar_w := 92.0
	var bar_h := 9.0
	var bar_pos := Vector2(rect.get_center().x - bar_w * 0.5, rect.position.y - 16.0)
	var panel_rect := Rect2(bar_pos, Vector2(bar_w, bar_h))
	draw_rect(Rect2(panel_rect.position + Vector2(1.5, 2.0), panel_rect.size), Color(0.15, 0.09, 0.04, 0.32))
	draw_rect(panel_rect, Color(0.20, 0.14, 0.09, 0.92))
	draw_rect(panel_rect, Color(0.88, 0.70, 0.34), false, 1.5)
	var inner := panel_rect.grow(-2.0)
	var ratio := b.get_survey_progress_ratio()
	if ratio > 0.0:
		draw_rect(Rect2(inner.position, Vector2(inner.size.x * ratio, inner.size.y)), Color(0.95, 0.74, 0.24))


func _draw_reed_harvester(b: BuildingInstance, r: Rect2) -> void:
	var deck := r.grow(-6.0)
	draw_rect(deck, Color(0.73, 0.62, 0.40))
	draw_rect(deck, Color(0.45, 0.36, 0.20), false, 2.0)

	# Lush marsh harvest patch (bottom-left).
	var patch := Rect2(r.position.x + 12.0, r.end.y - 58.0, 46.0, 44.0)
	draw_rect(patch, Color(0.36, 0.58, 0.25))
	var sway := sin(b.work_anim_phase) * 2.5 if b.is_working else 0.0
	for i in range(4):
		var rx := patch.position.x + 9.0 + float(i % 2) * 22.0
		var ry := patch.position.y + 12.0 + float(i / 2) * 20.0
		draw_circle(Vector2(rx + sway, ry), 7.5, Color(0.52, 0.78, 0.34))
		draw_circle(Vector2(rx + sway - 1.5, ry - 1.5), 3.0, Color(0.76, 0.92, 0.48))

	# Green-striped reed cutter awning (top half).
	var roof := Rect2(r.position.x + 10.0, r.position.y + 10.0, r.size.x - 20.0, 48.0)
	draw_rect(Rect2(roof.position + Vector2(4, 5), roof.size), Color(0.26, 0.18, 0.09, 0.30))
	draw_rect(roof, Color(0.68, 0.56, 0.34))
	var awning := roof.grow(-3.5)
	draw_rect(awning, Color(0.95, 0.91, 0.78))
	draw_rect(Rect2(awning.position.x, awning.position.y + 5.0, awning.size.x, 5.0), Color(0.26, 0.56, 0.23))
	draw_rect(Rect2(awning.position.x, awning.end.y - 10.0, awning.size.x, 5.0), Color(0.26, 0.56, 0.23))
	draw_rect(roof, Color(0.42, 0.32, 0.17), false, 1.8)

	# Output reed rack (bottom-right, 0..5 bundles).
	var rack := Rect2(r.end.x - 56.0, r.end.y - 56.0, 44.0, 42.0)
	draw_rect(rack, Color(0.64, 0.49, 0.28))
	draw_rect(rack, Color(0.42, 0.30, 0.15), false, 1.8)
	var count := b.get_output_count(DataRegistry.ITEM_PAPYRUS_REED)
	var slots: Array[Vector2] = [
		rack.position + Vector2(11, 12), rack.position + Vector2(22, 12), rack.position + Vector2(33, 12),
		rack.position + Vector2(16, 29), rack.position + Vector2(29, 29),
	]
	for i in range(mini(count, slots.size())):
		_draw_reed_bundle(slots[i], 0.85)

	if b.is_working:
		_draw_mini_progress_bar(Rect2(r.position.x + 14.0, r.end.y - 10.0, r.size.x - 28.0, 5.0), b.work_progress, Color(0.42, 0.78, 0.32))


func _draw_wheat_field(b: BuildingInstance, r: Rect2) -> void:
	# Fertile dark Nile silt plot with thin turquoise irrigation ditch.
	var base := r.grow(-5.0)
	draw_rect(base, Color(0.56, 0.42, 0.24))
	draw_rect(Rect2(base.position.x + 3, base.position.y + 3, 8, base.size.y - 6), Color(0.22, 0.62, 0.78))
	draw_rect(base, Color(0.44, 0.31, 0.16), false, 2.0)

	# Swaying golden wheat rows.
	var field := Rect2(base.position.x + 15.0, base.position.y + 8.0, base.size.x - 23.0, base.size.y - 50.0)
	draw_rect(field, Color(0.84, 0.65, 0.20))
	var sway := sin(simulation.sim_time * 2.2 + float(b.id)) * 2.0
	for row in range(4):
		var ry := field.position.y + 8.0 + float(row) * 14.0
		draw_line(Vector2(field.position.x + 3, ry), Vector2(field.end.x - 3 + sway, ry), Color(0.98, 0.85, 0.36), 6.0)
		draw_line(Vector2(field.position.x + 3, ry + 3), Vector2(field.end.x - 3 + sway, ry + 3), Color(0.72, 0.52, 0.14), 1.6)
	draw_rect(field, Color(0.56, 0.42, 0.14), false, 1.5)

	# Harvested wheat sheaf pallet along the bottom edge (0..5).
	var pallet := Rect2(base.position.x + 15.0, base.end.y - 36.0, base.size.x - 23.0, 26.0)
	draw_rect(pallet, Color(0.68, 0.52, 0.30))
	draw_rect(pallet, Color(0.45, 0.31, 0.16), false, 1.5)
	var count := b.get_output_count(DataRegistry.ITEM_WHEAT)
	for i in range(mini(count, 5)):
		_draw_wheat_sheaf(Vector2(pallet.position.x + 13.0 + float(i) * 17.5, pallet.get_center().y), 0.85)

	if b.is_working:
		_draw_mini_progress_bar(Rect2(r.position.x + 14.0, r.end.y - 10.0, r.size.x - 28.0, 5.0), b.work_progress, Color(0.95, 0.78, 0.24))


func _draw_scribe_workshop(b: BuildingInstance, r: Rect2) -> void:
	# Refined cream-and-lapis scribe courtyard.
	var base := r.grow(-6.0)
	draw_rect(base, Color(0.86, 0.80, 0.64))
	draw_rect(base, Color(0.48, 0.39, 0.25), false, 2.0)

	# Left pavilion with lapis roof stripe.
	var shed := Rect2(r.position.x + 10.0, r.position.y + 10.0, 56.0, r.size.y - 26.0)
	draw_rect(Rect2(shed.position + Vector2(5, 6), shed.size), Color(0.26, 0.18, 0.09, 0.30))
	draw_rect(shed, Color(0.72, 0.62, 0.44))
	var top := shed.grow(-3.5)
	draw_rect(top, Color(0.96, 0.92, 0.80))
	draw_rect(Rect2(top.position.x, top.position.y + 5.0, top.size.x, 6.0), Color(0.16, 0.42, 0.60))
	draw_rect(Rect2(top.position.x, top.position.y + 13.0, top.size.x, 3.0), Color(0.90, 0.71, 0.24))
	draw_rect(shed, Color(0.40, 0.32, 0.20), false, 1.8)

	# Input 1: Reeds tray; Input 2: Water basin.
	var reed_tray := Rect2(shed.position.x + 6.0, shed.end.y - 46.0, 44.0, 19.0)
	draw_rect(reed_tray, Color(0.54, 0.43, 0.26))
	for i in range(mini(b.get_input_count(DataRegistry.ITEM_PAPYRUS_REED), 5)):
		_draw_reed_bundle(Vector2(reed_tray.position.x + 8.0 + float(i) * 7.0, reed_tray.get_center().y), 0.55)

	var water_tray := Rect2(shed.position.x + 6.0, shed.end.y - 24.0, 44.0, 18.0)
	draw_rect(water_tray, Color(0.18, 0.48, 0.66))
	for i in range(mini(b.get_input_count(DataRegistry.ITEM_WATER), 5)):
		_draw_water_jar(Vector2(water_tray.position.x + 8.0 + float(i) * 7.0, water_tray.get_center().y), 0.55)

	# Active scribe desk glow while crafting scroll.
	if b.is_working:
		var pulse := 0.5 + 0.5 * sin(b.work_anim_phase)
		var desk := Rect2(shed.position.x + 12.0, shed.position.y + 22.0, 32.0, 18.0).grow(pulse * 1.5)
		draw_rect(desk, Color(0.99, 0.94, 0.76))
		draw_rect(desk, Color(0.92, 0.72, 0.22), false, 2.0)

	# Right side: papyrus drying & finished scrolls rack (0..5).
	var yard := Rect2(r.position.x + 70.0, r.position.y + 12.0, 46.0, r.size.y - 28.0)
	draw_rect(yard, Color(0.91, 0.85, 0.69))
	draw_rect(yard, Color(0.60, 0.50, 0.34), false, 1.5)
	var scroll_slots: Array[Vector2] = [
		Vector2(yard.position.x + 13, yard.position.y + 22),
		Vector2(yard.position.x + 33, yard.position.y + 22),
		Vector2(yard.position.x + 13, yard.position.y + 44),
		Vector2(yard.position.x + 33, yard.position.y + 44),
		Vector2(yard.position.x + 23, yard.position.y + 66),
	]
	for i in range(mini(b.get_output_count(DataRegistry.ITEM_PAPYRUS_SCROLL), scroll_slots.size())):
		_draw_scroll(scroll_slots[i], 0.90)

	if b.is_working:
		_draw_mini_progress_bar(Rect2(r.position.x + 12.0, r.end.y - 12.0, r.size.x - 24.0, 6.0), b.work_progress, Color(0.24, 0.60, 0.82))


func _draw_bakery(b: BuildingInstance, r: Rect2) -> void:
	# Warm terracotta-and-sandstone bakery & brewery courtyard.
	var base := r.grow(-6.0)
	draw_rect(base, Color(0.82, 0.69, 0.48))
	draw_rect(base, Color(0.52, 0.37, 0.21), false, 2.0)

	# Round domed mudbrick bread oven (top-left).
	var oven_c := Vector2(r.position.x + 38.0, r.position.y + 38.0)

	draw_circle(oven_c, 22.0, Color(0.66, 0.36, 0.20))
	draw_circle(oven_c + Vector2(-2, -2), 16.0, Color(0.80, 0.48, 0.28))
	if b.is_working:
		var glow := 0.6 + 0.4 * sin(b.work_anim_phase * 1.3)
		draw_circle(oven_c, 7.5 + glow * 2.0, Color(0.99, 0.72, 0.22, 0.85))
		draw_circle(oven_c, 4.5, Color(1.0, 0.93, 0.56))
	else:
		draw_circle(oven_c, 6.0, Color(0.32, 0.18, 0.10))

	# Wheat & water input troughs (bottom-left).
	var w_box := Rect2(r.position.x + 12.0, r.end.y - 48.0, 50.0, 16.0)
	draw_rect(w_box, Color(0.60, 0.45, 0.24))
	for i in range(mini(b.get_input_count(DataRegistry.ITEM_WHEAT), 5)):
		_draw_wheat_sheaf(Vector2(w_box.position.x + 8.0 + float(i) * 8.5, w_box.get_center().y), 0.55)

	var h2o_box := Rect2(r.position.x + 12.0, r.end.y - 29.0, 50.0, 16.0)
	draw_rect(h2o_box, Color(0.18, 0.48, 0.66))
	for i in range(mini(b.get_input_count(DataRegistry.ITEM_WATER), 5)):
		_draw_water_jar(Vector2(h2o_box.position.x + 8.0 + float(i) * 8.5, h2o_box.get_center().y), 0.52)

	# Right half: Bread & Beer table + warm orange-gold awning.
	var roof := Rect2(r.position.x + 68.0, r.position.y + 12.0, 48.0, 38.0)
	draw_rect(Rect2(roof.position + Vector2(4, 5), roof.size), Color(0.28, 0.18, 0.09, 0.28))
	draw_rect(roof, Color(0.95, 0.88, 0.70))
	draw_rect(Rect2(roof.position.x + 3, roof.position.y + 7, roof.size.x - 6, 6), Color(0.88, 0.54, 0.18))
	draw_rect(roof, Color(0.50, 0.34, 0.16), false, 1.8)

	var table := Rect2(r.position.x + 68.0, r.position.y + 56.0, 48.0, 54.0)
	draw_rect(table, Color(0.72, 0.54, 0.32))
	draw_rect(table, Color(0.46, 0.31, 0.16), false, 1.5)
	var r_slots: Array[Vector2] = [
		table.position + Vector2(13, 14), table.position + Vector2(35, 14),
		table.position + Vector2(13, 30), table.position + Vector2(35, 30),
		table.position + Vector2(24, 44),
	]
	for i in range(mini(b.get_output_count(DataRegistry.ITEM_RATION), r_slots.size())):
		_draw_ration_pack(r_slots[i], 0.85)

	if b.is_working:
		_draw_mini_progress_bar(Rect2(r.position.x + 12.0, r.end.y - 12.0, r.size.x - 24.0, 6.0), b.work_progress, Color(0.95, 0.64, 0.20))


func _draw_ore_mine(b: BuildingInstance, r: Rect2, ore_id: StringName, accent_col: Color, stripe_col: Color) -> void:
	var apron := r.grow(-6.0)
	draw_rect(apron, Color(0.74, 0.66, 0.51))
	draw_rect(apron, Color(0.45, 0.38, 0.28), false, 2.0)

	# Timber-shored mine shaft opening (left side).
	var shaft := Rect2(r.position.x + 12.0, r.position.y + 14.0, 50.0, r.size.y - 34.0)
	draw_rect(shaft, Color(0.46, 0.39, 0.30))
	draw_rect(shaft.grow(-6.0), Color(0.24, 0.19, 0.14))
	draw_rect(shaft.grow(-13.0), Color(0.11, 0.08, 0.06))
	# Timber support beams across shaft entrance.
	for beam_y in [shaft.position.y + 6.0, shaft.end.y - 10.0]:
		draw_rect(Rect2(shaft.position.x + 3.0, beam_y, shaft.size.x - 6.0, 4.5), Color(0.56, 0.37, 0.18))
	draw_rect(shaft, Color(0.36, 0.24, 0.12), false, 2.0)

	# Animated hoist winch beam over mine mouth.
	var winch_y := shaft.get_center().y + (sin(b.work_anim_phase) * 7.0 if b.is_working else 0.0)
	var winch_pt := Vector2(shaft.get_center().x, winch_y)
	draw_line(Vector2(shaft.position.x + 4.0, winch_y), Vector2(shaft.end.x - 4.0, winch_y), Color(0.48, 0.31, 0.16), 3.2)
	draw_circle(winch_pt, 5.5, accent_col)
	draw_circle(winch_pt, 2.6, Color(0.98, 0.94, 0.80))

	# Mining shelter canopy (top-right).
	var roof := Rect2(r.position.x + 68.0, r.position.y + 12.0, 46.0, 42.0)
	draw_rect(Rect2(roof.position + Vector2(4, 5), roof.size), Color(0.26, 0.17, 0.08, 0.30))
	draw_rect(roof, Color(0.65, 0.54, 0.38))
	var awning := roof.grow(-3.5)
	draw_rect(awning, Color(0.95, 0.91, 0.80))
	draw_rect(Rect2(awning.position.x, awning.position.y + 5.0, awning.size.x, 5.5), stripe_col)
	draw_rect(Rect2(awning.position.x, awning.end.y - 10.5, awning.size.x, 5.5), accent_col)
	draw_rect(roof, Color(0.40, 0.30, 0.18), false, 1.8)

	# Ore bin output pallet (bottom-right).
	var pallet := Rect2(r.position.x + 68.0, r.end.y - 58.0, 46.0, 42.0)
	draw_rect(pallet, Color(0.62, 0.48, 0.30))
	draw_rect(pallet, Color(0.40, 0.28, 0.14), false, 1.8)
	var count := b.get_output_count(ore_id)
	var slots: Array[Vector2] = [
		pallet.position + Vector2(11, 12), pallet.position + Vector2(23, 12), pallet.position + Vector2(35, 12),
		pallet.position + Vector2(16, 29), pallet.position + Vector2(30, 29),
	]
	for i in range(mini(count, slots.size())):
		_draw_item_by_id(ore_id, slots[i], 0.80)

	if b.is_working:
		_draw_mini_progress_bar(Rect2(r.position.x + 14.0, r.end.y - 10.0, r.size.x - 28.0, 5.0), b.work_progress, accent_col)


func _draw_foundry(
	b: BuildingInstance,
	r: Rect2,
	in1_id: StringName,
	in2_id: StringName,
	out_id: StringName,
	furnace_col: Color,
	bar_col: Color
) -> void:
	var base := r.grow(-6.0)
	draw_rect(base, Color(0.75, 0.64, 0.48))
	draw_rect(base, Color(0.44, 0.33, 0.20), false, 2.2)

	# Left half: Stone smelting furnace & crucible dome.
	var kiln_c := Vector2(r.position.x + 38.0, r.position.y + 38.0)

	draw_circle(kiln_c, 22.0, Color(0.45, 0.36, 0.28))
	draw_circle(kiln_c, 16.5, Color(0.60, 0.48, 0.38))
	if b.is_working:
		var glow := 0.55 + 0.45 * sin(b.work_anim_phase * 1.4)
		draw_circle(kiln_c, 9.5 + glow * 2.2, furnace_col)
		draw_circle(kiln_c, 5.2, Color(1.0, 0.94, 0.58))
	else:
		draw_circle(kiln_c, 7.2, Color(0.24, 0.16, 0.11))

	# Twin input bins (bottom-left).
	var in1_box := Rect2(r.position.x + 12.0, r.end.y - 48.0, 50.0, 16.0)
	draw_rect(in1_box, Color(0.50, 0.40, 0.28))
	for i in range(mini(b.get_input_count(in1_id), 5)):
		_draw_item_by_id(in1_id, Vector2(in1_box.position.x + 8.0 + float(i) * 8.5, in1_box.get_center().y), 0.50)

	var in2_box := Rect2(r.position.x + 12.0, r.end.y - 29.0, 50.0, 16.0)
	draw_rect(in2_box, Color(0.26, 0.42, 0.52) if in2_id == DataRegistry.ITEM_WATER else Color(0.46, 0.38, 0.30))
	for i in range(mini(b.get_input_count(in2_id), 5)):
		_draw_item_by_id(in2_id, Vector2(in2_box.position.x + 8.0 + float(i) * 8.5, in2_box.get_center().y), 0.50)

	# Right half: Metal-trimmed casting shed + finished ingot rack.
	var roof := Rect2(r.position.x + 68.0, r.position.y + 12.0, 48.0, 36.0)
	draw_rect(Rect2(roof.position + Vector2(4, 5), roof.size), Color(0.25, 0.16, 0.08, 0.30))
	draw_rect(roof, Color(0.86, 0.78, 0.62))
	draw_rect(Rect2(roof.position.x + 3.0, roof.position.y + 6.0, roof.size.x - 6.0, 7.0), furnace_col)
	draw_rect(Rect2(roof.position.x + 3.0, roof.end.y - 10.0, roof.size.x - 6.0, 4.0), bar_col)
	draw_rect(roof, Color(0.42, 0.30, 0.16), false, 1.8)

	var rack := Rect2(r.position.x + 68.0, r.position.y + 54.0, 48.0, 56.0)
	draw_rect(rack, Color(0.60, 0.48, 0.32))
	draw_rect(rack, Color(0.42, 0.30, 0.16), false, 1.6)
	var out_slots: Array[Vector2] = [
		rack.position + Vector2(13, 14), rack.position + Vector2(35, 14),
		rack.position + Vector2(13, 30), rack.position + Vector2(35, 30),
		rack.position + Vector2(24, 45),
	]
	for i in range(mini(b.get_output_count(out_id), out_slots.size())):
		_draw_item_by_id(out_id, out_slots[i], 0.85)

	if b.is_working:
		_draw_mini_progress_bar(Rect2(r.position.x + 12.0, r.end.y - 12.0, r.size.x - 24.0, 6.0), b.work_progress, bar_col)


func _draw_tier2_ornament(r: Rect2) -> void:
	var badge_c := Vector2(r.position.x + 16.0, r.position.y + 16.0)
	draw_circle(badge_c + Vector2(1.5, 2.0), 10.5, Color(0.18, 0.10, 0.03, 0.45))
	draw_circle(badge_c, 10.5, Color(0.97, 0.80, 0.24))
	draw_circle(badge_c, 8.2, Color(0.24, 0.16, 0.08))
	draw_arc(badge_c, 10.5, 0.0, TAU, 20, Color(1.0, 0.95, 0.64), 1.5)
	# Crisp Roman numeral "II" inside crest.
	draw_line(badge_c + Vector2(-2.6, -4.4), badge_c + Vector2(-2.6, 4.4), Color(1.0, 0.92, 0.56), 2.2)
	draw_line(badge_c + Vector2(2.6, -4.4), badge_c + Vector2(2.6, 4.4), Color(1.0, 0.92, 0.56), 2.2)
	draw_line(badge_c + Vector2(-5.0, -4.6), badge_c + Vector2(5.0, -4.6), Color(1.0, 0.92, 0.56), 1.4)
	draw_line(badge_c + Vector2(-5.0, 4.6), badge_c + Vector2(5.0, 4.6), Color(1.0, 0.92, 0.56), 1.4)


func _draw_great_pyramid(b: BuildingInstance, r: Rect2) -> void:
	# Imperial 3x3 Giza Great Pyramid with smooth limestone faces & golden pyramidion!
	var terrace := r.grow(-1.0)
	draw_rect(terrace, Color(0.88, 0.81, 0.62))
	draw_rect(terrace, Color(0.76, 0.58, 0.22), false, 2.6)

	var tier := b.tier
	if tier == 0:
		# Sacred surveyed golden-bordered foundation plaza.
		var inner := terrace.grow(-8.0)
		draw_rect(inner, Color(0.82, 0.75, 0.56))
		draw_rect(inner, Color(0.98, 0.86, 0.40), false, 2.4)
		# Diagonal Giza ridge blueprints.
		draw_line(inner.position, inner.end, Color(0.98, 0.92, 0.72, 0.65), 1.8)
		draw_line(Vector2(inner.end.x, inner.position.y), Vector2(inner.position.x, inner.end.y), Color(0.98, 0.92, 0.72, 0.65), 1.8)
		_draw_cut_stone_block(Vector2(-26, -16), 16.0, 11.0)
		_draw_ingot_item(Vector2(26, 16), 15.0, 9.0, Color(0.75, 0.56, 0.24), Color(0.94, 0.78, 0.42), Color(0.40, 0.28, 0.10))
		_draw_scroll(Vector2(0, 0), 1.0)

	elif tier == 1:
		# Broad dressed limestone lower pyramid trunk with wide flat plateau top.
		_draw_sloped_pyramid_frustum(terrace.grow(-5.0), terrace.grow(-38.0), Color(0.95, 0.91, 0.78), Color(0.85, 0.79, 0.63), Color(0.74, 0.66, 0.49), Color(0.90, 0.85, 0.70))
		draw_rect(terrace.grow(-38.0), Color(0.60, 0.52, 0.36), false, 1.8)
		# Royal construction causeway on south edge.
		draw_rect(Rect2(-20, terrace.end.y - 16, 40, 16), Color(0.82, 0.72, 0.52))
		draw_rect(Rect2(-20, terrace.end.y - 16, 40, 16), Color(0.56, 0.44, 0.24), false, 1.5)

	elif tier == 2:
		# Soaring white Tura limestone pyramid rising nearly to the summit, awaiting its golden cap!
		_draw_sloped_pyramid_frustum(terrace.grow(-3.0), terrace.grow(-70.0), Color(0.98, 0.95, 0.85), Color(0.89, 0.84, 0.69), Color(0.76, 0.68, 0.50), Color(0.94, 0.90, 0.76))
		# Lapis & bronze ceremonial base trim.
		draw_rect(terrace.grow(-6.0), Color(0.14, 0.46, 0.60), false, 3.0)
		draw_rect(terrace.grow(-70.0), Color(0.86, 0.68, 0.24), false, 2.2)

	else:
		# COMPLETED GREAT PYRAMID: gleaming polished white Tura limestone faces converging to a radiant pure-gold pyramidion!
		var base_r := terrace.grow(-2.0)
		var apex_r := terrace.grow(-78.0)
		_draw_sloped_pyramid_frustum(base_r, apex_r, Color(1.0, 0.98, 0.90), Color(0.92, 0.87, 0.72), Color(0.78, 0.70, 0.52), Color(0.97, 0.94, 0.82))
		# Radiant 4-faceted pure-gold pyramidion capstone!
		var p_center := Vector2.ZERO
		var tl := apex_r.position
		var tr := Vector2(apex_r.end.x, apex_r.position.y)
		var br := apex_r.end
		var bl := Vector2(apex_r.position.x, apex_r.end.y)
		draw_colored_polygon(PackedVector2Array([tl, tr, p_center]), Color(1.0, 0.95, 0.52))
		draw_colored_polygon(PackedVector2Array([tl, p_center, bl]), Color(0.99, 0.86, 0.30))
		draw_colored_polygon(PackedVector2Array([tr, br, p_center]), Color(0.90, 0.70, 0.16))
		draw_colored_polygon(PackedVector2Array([bl, p_center, br]), Color(0.80, 0.58, 0.11))
		draw_rect(apex_r, Color(0.62, 0.43, 0.08), false, 1.8)
		# Shimmering solar glint at the golden apex.
		var glint := 0.65 + 0.35 * sin(simulation.sim_time * 3.2)
		draw_circle(p_center, 4.2 + glint * 1.8, Color(1.0, 0.99, 0.82, 0.85 * glint))
		# Royal sphinx & obelisk avenue markers at south entrance.
		for cx in [-30.0, -14.0, 14.0, 30.0]:
			draw_circle(Vector2(cx, terrace.end.y - 5.0), 5.5, Color(0.99, 0.96, 0.86))
			draw_circle(Vector2(cx, terrace.end.y - 5.0), 3.2, Color(0.96, 0.78, 0.22))


func _draw_sloped_pyramid_frustum(
	outer: Rect2,
	inner: Rect2,
	north_col: Color,
	west_col: Color,
	east_col: Color,
	south_col: Color
) -> void:
	var otl := outer.position
	var otr := Vector2(outer.end.x, outer.position.y)
	var obr := outer.end
	var obl := Vector2(outer.position.x, outer.end.y)
	var itl := inner.position
	var itr := Vector2(inner.end.x, inner.position.y)
	var ibr := inner.end
	var ibl := Vector2(inner.position.x, inner.end.y)

	# Four sloped triangular/trapezoidal faces lit from upper-left afternoon sun.
	draw_colored_polygon(PackedVector2Array([otl, otr, itr, itl]), north_col)
	draw_colored_polygon(PackedVector2Array([otl, itl, ibl, obl]), west_col)
	draw_colored_polygon(PackedVector2Array([otr, obr, ibr, itr]), east_col)
	draw_colored_polygon(PackedVector2Array([obl, ibl, ibr, obr]), south_col)
	# Crisp diagonal ridge lines.
	var ridge_col := Color(0.56, 0.46, 0.30, 0.82)
	draw_line(otl, itl, ridge_col, 1.8)
	draw_line(otr, itr, ridge_col, 1.8)
	draw_line(obr, ibr, ridge_col, 1.8)
	draw_line(obl, ibl, ridge_col, 1.8)
	draw_rect(outer, Color(0.50, 0.40, 0.24), false, 2.2)
	draw_rect(inner, north_col.lerp(west_col, 0.35))


func _draw_step_pyramid(b: BuildingInstance, r: Rect2) -> void:
	# Grand 3x3 monumental royal Step Pyramid terrace (visually distinct & broader than Mastaba!).
	var terrace := r.grow(-2.0)
	draw_rect(terrace, Color(0.84, 0.77, 0.59))
	draw_rect(terrace, Color(0.55, 0.45, 0.29), false, 2.2)

	var tier := b.tier
	if tier == 0:
		# Surveyed monumental pyramid base with royal cruciform chalk lines & stone corner pylons.
		var inner := terrace.grow(-10.0)
		draw_rect(inner, Color(0.77, 0.69, 0.50))
		draw_rect(inner, Color(0.97, 0.93, 0.80), false, 2.0)
		draw_line(Vector2(inner.position.x, 0), Vector2(inner.end.x, 0), Color(0.95, 0.90, 0.74, 0.65), 1.6)
		draw_line(Vector2(0, inner.position.y), Vector2(0, inner.end.y), Color(0.95, 0.90, 0.74, 0.65), 1.6)
		for corner in [inner.position, Vector2(inner.end.x - 20, inner.position.y), Vector2(inner.position.x, inner.end.y - 20), inner.end - Vector2(20, 20)]:
			draw_rect(Rect2(corner, Vector2(20, 20)), Color(0.92, 0.87, 0.74))
			draw_rect(Rect2(corner, Vector2(20, 20)), Color(0.54, 0.46, 0.32), false, 1.6)
		_draw_cut_stone_block(Vector2(-24, -14), 16.0, 11.0)
		_draw_cut_stone_block(Vector2(24, 14), 16.0, 11.0)
		_draw_scroll(Vector2(0, 0), 1.0)

	elif tier == 1:
		# Step 1 + Step 2 broad limestone base!
		_draw_pyramid_step_layer(terrace.grow(-6.0), Color(0.78, 0.70, 0.52), Color(0.91, 0.86, 0.71))
		_draw_pyramid_step_layer(terrace.grow(-24.0), Color(0.76, 0.67, 0.49), Color(0.93, 0.88, 0.74))
		# Construction ramp on south face.
		draw_rect(Rect2(-18, terrace.end.y - 16, 36, 16), Color(0.79, 0.64, 0.42))
		draw_rect(Rect2(-18, terrace.end.y - 16, 36, 16), Color(0.48, 0.35, 0.19), false, 1.5)

	elif tier == 2:
		# 4 majestic rising limestone pyramid steps with lapis-gold frieze!
		_draw_pyramid_step_layer(terrace.grow(-4.0), Color(0.78, 0.70, 0.52), Color(0.92, 0.87, 0.73))
		draw_rect(terrace.grow(-14.0), Color(0.16, 0.45, 0.56), false, 3.5)
		_draw_pyramid_step_layer(terrace.grow(-22.0), Color(0.77, 0.68, 0.50), Color(0.94, 0.89, 0.76))
		_draw_pyramid_step_layer(terrace.grow(-40.0), Color(0.75, 0.66, 0.48), Color(0.96, 0.91, 0.79))
		_draw_pyramid_step_layer(terrace.grow(-58.0), Color(0.80, 0.68, 0.44), Color(0.98, 0.94, 0.82))

	else:
		# Completed 6-step Royal Step Pyramid of Saqqara with gilded pyramidion & ceremonial colonnade!
		_draw_pyramid_step_layer(terrace.grow(-2.0), Color(0.81, 0.73, 0.55), Color(0.95, 0.91, 0.78))
		draw_rect(terrace.grow(-11.0), Color(0.15, 0.50, 0.54), false, 4.0)
		draw_rect(terrace.grow(-15.0), Color(0.94, 0.75, 0.25), false, 1.8)
		_draw_pyramid_step_layer(terrace.grow(-20.0), Color(0.80, 0.72, 0.54), Color(0.96, 0.92, 0.80))
		_draw_pyramid_step_layer(terrace.grow(-36.0), Color(0.79, 0.71, 0.53), Color(0.97, 0.94, 0.83))
		_draw_pyramid_step_layer(terrace.grow(-52.0), Color(0.78, 0.70, 0.52), Color(0.98, 0.95, 0.86))
		_draw_pyramid_step_layer(terrace.grow(-68.0), Color(0.84, 0.70, 0.34), Color(0.99, 0.90, 0.48))
		# Gleaming golden royal apex pyramidion!
		var apex := terrace.grow(-80.0)
		draw_rect(apex, Color(0.99, 0.84, 0.26))
		draw_rect(apex.grow(-3.0), Color(1.0, 0.96, 0.68))
		draw_rect(apex, Color(0.62, 0.44, 0.10), false, 1.8)

		for cx in [-26.0, -10.0, 10.0, 26.0]:
			draw_circle(Vector2(cx, terrace.end.y - 5.0), 5.5, Color(0.97, 0.93, 0.82))
			draw_circle(Vector2(cx, terrace.end.y - 5.0), 3.0, Color(0.94, 0.75, 0.25))


func _draw_pyramid_step_layer(rect: Rect2, bevel_col: Color, top_col: Color) -> void:

	draw_rect(rect, bevel_col)
	draw_rect(rect.grow(-6.0), top_col)
	draw_rect(rect, Color(0.49, 0.39, 0.25), false, 1.8)


func _draw_mastaba(b: BuildingInstance, r: Rect2) -> void:
	var terrace := r.grow(-6.0)
	draw_rect(terrace, Color(0.82, 0.71, 0.50))
	draw_rect(terrace, Color(0.62, 0.48, 0.29), false, 2.0)

	var tier := b.tier
	if tier == 0:
		var inner := terrace.grow(-14.0)
		draw_rect(inner, Color(0.75, 0.61, 0.41))
		draw_rect(inner, Color(0.95, 0.90, 0.76), false, 2.0)
		for corner in [inner.position, Vector2(inner.end.x - 18, inner.position.y), Vector2(inner.position.x, inner.end.y - 18), inner.end - Vector2(18, 18)]:
			draw_rect(Rect2(corner, Vector2(18, 18)), Color(0.88, 0.80, 0.63))
			draw_rect(Rect2(corner, Vector2(18, 18)), Color(0.56, 0.45, 0.29), false, 1.5)
		draw_rect(Rect2(inner.position.x + 26, inner.position.y + 26, inner.size.x - 52, inner.size.y - 52), Color(0.68, 0.52, 0.33))
		draw_rect(Rect2(-34, -8, 42, 8), Color(0.60, 0.39, 0.20))
		draw_rect(Rect2(-30, 4, 38, 8), Color(0.66, 0.44, 0.23))
		_draw_brick_item(Vector2(24, -10), 15.0, 9.0)
		_draw_brick_item(Vector2(26, 4), 15.0, 9.0)

	elif tier == 1:
		var base_mass := terrace.grow(-10.0)
		draw_rect(base_mass, Color(0.68, 0.38, 0.22))
		var top_slab := base_mass.grow(-12.0)
		draw_rect(top_slab, Color(0.84, 0.52, 0.32))
		for i in range(1, 5):
			var ly := top_slab.position.y + (top_slab.size.y * float(i) / 5.0)
			draw_line(Vector2(top_slab.position.x, ly), Vector2(top_slab.end.x, ly), Color(0.64, 0.34, 0.19, 0.55), 1.5)
		var core := top_slab.grow(-24.0)
		draw_rect(core, Color(0.75, 0.44, 0.26))
		draw_rect(core, Color(0.49, 0.24, 0.13), false, 2.0)
		draw_rect(Rect2(-20, base_mass.end.y - 10, 40, 18), Color(0.76, 0.60, 0.39))
		draw_rect(Rect2(-20, base_mass.end.y - 10, 40, 18), Color(0.48, 0.33, 0.17), false, 1.5)
		draw_rect(base_mass, Color(0.44, 0.21, 0.11), false, 2.0)

	elif tier == 2:
		var lower := terrace.grow(-8.0)
		draw_rect(lower, Color(0.76, 0.65, 0.47))
		var lower_top := lower.grow(-12.0)
		draw_rect(lower_top, Color(0.90, 0.82, 0.64))
		draw_rect(lower, Color(0.48, 0.37, 0.23), false, 2.0)
		draw_rect(lower_top.grow(-4.0), Color(0.18, 0.41, 0.54), false, 4.0)

		var upper := lower_top.grow(-20.0)

		draw_rect(upper, Color(0.73, 0.53, 0.33))
		var upper_top := upper.grow(-10.0)
		draw_rect(upper_top, Color(0.93, 0.86, 0.69))
		draw_rect(upper, Color(0.47, 0.33, 0.19), false, 2.0)

		var sanct := upper_top.grow(-14.0)
		draw_rect(sanct, Color(0.84, 0.68, 0.34))
		draw_rect(sanct.grow(-6.0), Color(0.94, 0.88, 0.72))

	else:
		var lower := terrace.grow(-6.0)
		draw_rect(lower, Color(0.81, 0.72, 0.54))
		var lower_top := lower.grow(-11.0)
		draw_rect(lower_top, Color(0.95, 0.90, 0.76))
		draw_rect(lower, Color(0.50, 0.39, 0.24), false, 2.5)
		draw_rect(lower_top.grow(-4.0), Color(0.16, 0.49, 0.52), false, 5.0)
		draw_rect(lower_top.grow(-9.0), Color(0.91, 0.71, 0.24), false, 2.0)

		var upper := lower_top.grow(-22.0)

		draw_rect(upper, Color(0.82, 0.73, 0.54))
		var upper_top := upper.grow(-10.0)
		draw_rect(upper_top, Color(0.98, 0.94, 0.83))
		draw_rect(upper, Color(0.52, 0.40, 0.24), false, 2.0)

		var cap := upper_top.grow(-16.0)
		draw_rect(Rect2(cap.position + Vector2(3, 4), cap.size), Color(0.30, 0.19, 0.08, 0.30))
		draw_rect(cap, Color(0.94, 0.75, 0.26))
		draw_rect(cap.grow(-6.0), Color(0.99, 0.88, 0.46))
		draw_rect(cap, Color(0.62, 0.43, 0.11), false, 2.0)

		for cx in [-18.0, 18.0]:

			draw_circle(Vector2(cx, lower.end.y - 4.0), 7.5, Color(0.96, 0.91, 0.78))
			draw_circle(Vector2(cx, lower.end.y - 4.0), 4.5, Color(0.91, 0.71, 0.24))


func _draw_mastaba_overlay(b: BuildingInstance, rect: Rect2) -> void:
	if b.tier_up_timer > 0.0:
		var t := 1.0 - (b.tier_up_timer / 1.6)
		var ring_radius := 55.0 + t * 115.0
		var alpha := (1.0 - t) * 0.85
		draw_arc(rect.get_center(), ring_radius, 0.0, TAU, 48, Color(0.98, 0.82, 0.30, alpha), 6.0 * (1.0 - t * 0.5))

	var bar_w := 144.0
	var bar_h := 13.0
	var bar_pos := Vector2(rect.get_center().x - bar_w * 0.5, rect.position.y - 22.0)
	var panel_rect := Rect2(bar_pos, Vector2(bar_w, bar_h))

	draw_rect(Rect2(panel_rect.position + Vector2(2, 3), panel_rect.size), Color(0.15, 0.09, 0.04, 0.32))
	draw_rect(panel_rect, Color(0.20, 0.14, 0.09, 0.92))
	draw_rect(panel_rect, Color(0.88, 0.70, 0.34), false, 1.8)

	var inner := panel_rect.grow(-2.5)
	var ratio := b.get_tier_progress_ratio()
	var fill_col := Color(0.27, 0.76, 0.54) if b.is_monument_complete() else Color(0.94, 0.70, 0.24)
	if ratio > 0.0:
		draw_rect(Rect2(inner.position, Vector2(inner.size.x * ratio, inner.size.y)), fill_col)
		draw_rect(Rect2(inner.position, Vector2(inner.size.x * ratio, inner.size.y * 0.38)), Color(1.0, 0.96, 0.78, 0.35))

	var max_t := b.get_max_tier()
	if max_t > 0:
		var pip_spacing := 16.0
		var start_x := rect.get_center().x - float(max_t - 1) * pip_spacing * 0.5
		var pip_y := bar_pos.y - 8.5
		for i in range(max_t):
			var px := start_x + float(i) * pip_spacing
			var unlocked := b.tier > i
			var diamond := PackedVector2Array([
				Vector2(px, pip_y - 5.0),
				Vector2(px + 5.0, pip_y),
				Vector2(px, pip_y + 5.0),
				Vector2(px - 5.0, pip_y),
			])
			var fill_pip := Color(0.98, 0.80, 0.28) if unlocked else Color(0.24, 0.18, 0.12, 0.90)
			draw_colored_polygon(diamond, fill_pip)
			draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]), Color(0.88, 0.70, 0.34), 1.4)


func _draw_selection_highlight() -> void:
	if selected_building_id == -1 or not simulation.buildings.has(selected_building_id):
		return
	var b: BuildingInstance = simulation.buildings[selected_building_id]
	var pulse := 0.5 + 0.5 * sin(simulation.sim_time * 4.5)
	var rect := b.get_world_rect().grow(3.0 + pulse * 2.0)

	# Soft warm golden aura + crisp corner brackets.
	draw_rect(rect, Color(0.98, 0.84, 0.34, 0.12))
	draw_rect(rect, Color(0.98, 0.82, 0.30, 0.78), false, 2.4)

	var corner_len := 18.0
	var c_col := Color(1.0, 0.92, 0.52, 0.96)
	var tl := rect.position
	var tr := Vector2(rect.end.x, rect.position.y)
	var bl := Vector2(rect.position.x, rect.end.y)
	var br := rect.end
	draw_line(tl, tl + Vector2(corner_len, 0), c_col, 3.6)
	draw_line(tl, tl + Vector2(0, corner_len), c_col, 3.6)
	draw_line(tr, tr + Vector2(-corner_len, 0), c_col, 3.6)
	draw_line(tr, tr + Vector2(0, corner_len), c_col, 3.6)
	draw_line(bl, bl + Vector2(corner_len, 0), c_col, 3.6)
	draw_line(bl, bl + Vector2(0, -corner_len), c_col, 3.6)
	draw_line(br, br + Vector2(-corner_len, 0), c_col, 3.6)
	draw_line(br, br + Vector2(0, -corner_len), c_col, 3.6)

	# Anno 1800 road-network coverage highlight for selected civic services!
	if b.data.service_radius > 0:
		_draw_service_road_coverage(b.origin, b.data.footprint, b.data.service_radius)
	elif b.data.placement_mode == BuildingData.PlacementMode.NEAR_OR_ON_DEPOSIT and b.data.required_deposit_id != &"":
		_draw_extraction_radius_preview(b.origin, b.data.footprint, b.data.required_deposit_id)
	elif b.data.id == &"fishery":
		_draw_extraction_radius_preview(b.origin, b.data.footprint, &"fish")


func _draw_extraction_radius_preview(origin: Vector2i, footprint: Vector2i, dep_id: StringName) -> void:
	if simulation == null or simulation.grid == null or dep_id == &"":
		return
	var ts := float(WorldGrid.TILE_SIZE)
	var center := Vector2((float(origin.x) + float(footprint.x) * 0.5) * ts, (float(origin.y) + float(footprint.y) * 0.5) * ts)
	var rad_px := (float(WorldGrid.EXTRACTION_RADIUS_TILES) + float(maxi(footprint.x, footprint.y)) * 0.5) * ts
	draw_circle(center, rad_px, Color(0.96, 0.78, 0.28, 0.10))
	draw_arc(center, rad_px, 0.0, TAU, 56, Color(0.98, 0.84, 0.36, 0.78), 2.2, true)
	var occ: Array[Vector2i] = []
	for dy in range(footprint.y):
		for dx in range(footprint.x):
			occ.append(origin + Vector2i(dx, dy))
	for dc in simulation.grid.get_deposit_cells_in_radius(occ, dep_id, WorldGrid.EXTRACTION_RADIUS_TILES):
		if not _vis_bounds.has_point(dc):
			continue
		var dr := Rect2(Vector2(dc.x * ts, dc.y * ts), Vector2(ts, ts)).grow(-3.0)
		draw_rect(dr, Color(0.98, 0.86, 0.34, 0.24))
		draw_rect(dr, Color(1.0, 0.90, 0.42, 0.88), false, 2.0)


func _draw_service_road_coverage(origin: Vector2i, footprint: Vector2i, radius_tiles: int) -> void:
	if simulation == null or simulation.grid == null or radius_tiles <= 0:
		return
	var road_cells := CitizenNeedsSystem.compute_service_road_cells(simulation.grid, origin, footprint, radius_tiles)
	if road_cells.is_empty():
		return
	var ts := float(WorldGrid.TILE_SIZE)
	var inv_r := 1.0 / float(maxi(1, radius_tiles))
	for cell_v in road_cells:
		var c: Vector2i = cell_v
		if not _vis_bounds.has_point(c):
			continue
		var t := clampf(float(road_cells[cell_v]) * inv_r, 0.0, 1.0)
		var fill_c := Color(0.22, 0.88, 0.48, 0.44).lerp(Color(0.86, 0.88, 0.28, 0.24), t)
		var r := Rect2(Vector2(c.x * ts, c.y * ts), Vector2(ts, ts)).grow(-4.0)
		draw_rect(r, fill_c)
		draw_rect(r, Color(fill_c.r, fill_c.g, fill_c.b, fill_c.a + 0.28), false, 1.6)
	# Highlight all covered houses with a crisp emerald-gold aura!
	for b_id in simulation.buildings:
		var h: BuildingInstance = simulation.buildings[b_id]
		if h.data.id != DataRegistry.BUILDING_WORKER_HUT and h.data.id != DataRegistry.BUILDING_ARTISAN_HOUSE:
			continue
		if not _vis_bounds.intersects(Rect2i(h.origin, h.data.footprint)):
			continue
		var covered := false
		for hc in h.occupied_cells:
			for d in WorldGrid.CARDINAL_DIRS:
				if road_cells.has(hc + d):
					covered = true
					break
			if covered:
				break
		if covered:
			var hr := h.get_world_rect().grow(2.0)
			draw_rect(hr, Color(0.24, 0.90, 0.52, 0.16))
			draw_rect(hr, Color(0.34, 0.96, 0.58, 0.86), false, 2.2)


func _draw_extractor_miner_sprite(b: BuildingInstance, r: Rect2) -> void:
	var sheet := AssetLibrary.get_worker_spritesheet()
	if sheet == null:
		return
	var frame_col := int(floor(b.work_anim_phase * 1.15)) % AssetLibrary.WORKER_COLS
	var region := AssetLibrary.get_worker_frame_region(AssetLibrary.WORKER_ROW_MINE, frame_col)
	var miner_pos := Vector2(r.position.x + 28.0, r.end.y - 32.0)
	draw_circle(miner_pos + Vector2(3.0, 4.0), 10.0, SHADOW_COLOR)
	draw_texture_rect_region(sheet, Rect2(miner_pos - Vector2(21.0, 21.0), Vector2(42.0, 42.0)), region)


func _draw_workers() -> void:
	var w_sheet := AssetLibrary.get_worker_spritesheet()
	for w_id in simulation.workers:
		var w: WorkerAgent = simulation.workers[w_id]
		var w_cell := simulation.grid.world_to_cell(w.world_pos)
		if not _vis_bounds.has_point(w_cell):
			continue
		if w.is_cart():
			_draw_cart_unit(w)
			continue
		var pos := w.world_pos
		var dir := w.facing if w.facing.length_squared() > 0.001 else Vector2.RIGHT
		var perp := Vector2(-dir.y, dir.x)
		var stride := sin(w.walk_phase) * 3.2
		var bob := absf(cos(w.walk_phase)) * 1.4

		if w_sheet == null:
			draw_circle(pos + SHADOW_DIR * 7.5, 9.0, SHADOW_COLOR)
		if simulation.is_ration_buff_active():
			draw_arc(pos, 10.5, 0.0, TAU, 16, Color(0.98, 0.82, 0.28, 0.48), 1.8)
		if w.state == WorkerAgent.State.LOADING or w.state == WorkerAgent.State.UNLOADING:
			var prog := w.get_action_progress()
			draw_arc(pos, 11.5, -PI * 0.5, -PI * 0.5 + TAU * prog, 16, Color(0.98, 0.90, 0.50, 0.85), 2.2)

		if w_sheet == null and w.carried_resource_id != &"":
			draw_circle(pos + SHADOW_DIR * 11.0, 6.5, Color(0.26, 0.15, 0.07, 0.24))

		if w_sheet != null:
			var anim_row := AssetLibrary.WORKER_ROW_WALK
			if w.state == WorkerAgent.State.BUILDING:
				anim_row = AssetLibrary.WORKER_ROW_BUILD
			elif w.is_builder():
				anim_row = AssetLibrary.WORKER_ROW_BUILDER_WALK
			elif w.carried_resource_id != &"":
				anim_row = AssetLibrary.WORKER_ROW_CARRY

			var anim_col := 0
			if w.state != WorkerAgent.State.LOADING and w.state != WorkerAgent.State.UNLOADING:
				anim_col = int(floor(w.walk_phase * 1.35)) % AssetLibrary.WORKER_COLS
			var region := AssetLibrary.get_worker_frame_region(anim_row, anim_col)
			var sprite_sz := 44.0
			var sprite_center := pos - Vector2(0, bob * 0.5)
			draw_set_transform(sprite_center, dir.angle() - PI * 0.5, Vector2.ONE)
			draw_texture_rect_region(w_sheet, Rect2(-sprite_sz * 0.5, -sprite_sz * 0.5, sprite_sz, sprite_sz), region)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

			if anim_row == AssetLibrary.WORKER_ROW_CARRY:
				# The basket is 28 pixels below the pivot in each 128 px frame.
				var item_pos := sprite_center + dir * (sprite_sz * 28.0 / region.size.y)
				_draw_item_by_id(w.carried_resource_id, item_pos, 0.78)
			continue

		var left_foot := pos + perp * -3.6 + dir * stride
		var right_foot := pos + perp * 3.6 - dir * stride
		draw_circle(left_foot, 2.8, Color(0.55, 0.34, 0.18))
		draw_circle(right_foot, 2.8, Color(0.55, 0.34, 0.18))

		var tunic_col := Color(0.94, 0.76, 0.36) if w.is_builder() else (Color(0.97, 0.94, 0.85) if w.skin_variant != 2 else Color(0.93, 0.88, 0.75))
		var left_sh := pos + perp * -7.0 - Vector2(0, bob)
		var right_sh := pos + perp * 7.0 - Vector2(0, bob)
		draw_line(left_sh, right_sh, Color(0.38, 0.28, 0.18), 11.2)
		draw_line(left_sh, right_sh, tunic_col, 8.6)

		var head_pos := pos + dir * 1.2 - Vector2(0, bob)
		draw_circle(head_pos, 5.4, Color(0.30, 0.18, 0.10))
		draw_circle(head_pos, 4.4, Color(0.64, 0.39, 0.21))
		if w.is_builder():
			draw_circle(head_pos - dir * 0.8, 3.8, Color(0.92, 0.72, 0.24))
			# Animated wooden mallet swinging while constructing!
			var swing := sin(w.walk_phase) * 0.9 if w.state == WorkerAgent.State.BUILDING else 0.2
			var tool_dir := dir.rotated(swing)
			var handle_base := pos + perp * 5.0 - Vector2(0, bob + 2.0)
			var handle_tip := handle_base + tool_dir * 10.5
			draw_line(handle_base, handle_tip, Color(0.48, 0.30, 0.14), 2.4)
			var mal_perp := Vector2(-tool_dir.y, tool_dir.x)
			draw_line(handle_tip - mal_perp * 3.6, handle_tip + mal_perp * 3.6, Color(0.76, 0.56, 0.30), 4.2)
		elif w.skin_variant == 1:
			draw_circle(head_pos - dir * 0.9, 3.6, Color(0.94, 0.89, 0.76))
		else:
			draw_circle(head_pos - dir * 0.9, 3.3, Color(0.18, 0.14, 0.12))

		if w.carried_resource_id != &"":
			var item_pos := pos + dir * 2.8 - Vector2(0, 8.2 + bob * 1.2)
			_draw_item_by_id(w.carried_resource_id, item_pos, 1.0)


func _draw_cart_unit(w: WorkerAgent) -> void:
	var pos := w.world_pos
	var dir := w.facing if w.facing.length_squared() > 0.001 else Vector2.RIGHT
	var perp := Vector2(-dir.y, dir.x)
	var bob := absf(cos(w.walk_phase * 0.8)) * 0.8

	# Cart center sits slightly behind the pulling worker.
	var cart_c := pos - dir * 4.0 - Vector2(0, bob)
	var puller_c := pos + dir * 11.5 - Vector2(0, bob * 1.2)

	# Ground shadow for cart bed + puller.
	var half_l := 11.5
	var half_w := 8.5
	var shadow_off := SHADOW_DIR * 7.5
	var sh_poly := PackedVector2Array([
		cart_c + shadow_off + dir * half_l + perp * half_w,
		cart_c + shadow_off + dir * half_l - perp * half_w,
		cart_c + shadow_off - dir * half_l - perp * half_w,
		cart_c + shadow_off - dir * half_l + perp * half_w,
	])
	draw_colored_polygon(sh_poly, SHADOW_COLOR)
	draw_circle(puller_c + SHADOW_DIR * 6.0, 6.0, SHADOW_COLOR)

	if simulation.is_ration_buff_active():
		draw_arc(cart_c, 15.5, 0.0, TAU, 20, Color(0.98, 0.82, 0.28, 0.52), 2.0)
	if w.state == WorkerAgent.State.LOADING or w.state == WorkerAgent.State.UNLOADING:
		var prog := w.get_action_progress()
		draw_arc(cart_c, 16.5, -PI * 0.5, -PI * 0.5 + TAU * prog, 20, Color(0.98, 0.90, 0.50, 0.88), 2.4)

	# Twin timber pulling shafts connecting cart bed to puller.
	draw_line(cart_c + dir * 8.0 + perp * 4.5, puller_c + perp * 4.0, Color(0.46, 0.29, 0.14), 2.2)
	draw_line(cart_c + dir * 8.0 - perp * 4.5, puller_c - perp * 4.0, Color(0.46, 0.29, 0.14), 2.2)

	# 2 heavy dark-wood wheels flanking the axle.
	for side_f: float in [-1.0, 1.0]:
		var wc: Vector2 = cart_c + perp * (side_f * (half_w + 2.2))
		draw_line(wc - dir * 5.8, wc + dir * 5.8, Color(0.28, 0.17, 0.08), 3.8)
		draw_line(wc - dir * 4.0, wc + dir * 4.0, Color(0.58, 0.40, 0.20), 1.8)

	# Rectangular timber cart bed with bronze corner brackets.
	var bed_poly := PackedVector2Array([
		cart_c + dir * half_l + perp * half_w,
		cart_c + dir * half_l - perp * half_w,
		cart_c - dir * half_l - perp * half_w,
		cart_c - dir * half_l + perp * half_w,
	])
	draw_colored_polygon(bed_poly, Color(0.68, 0.49, 0.26))
	var inner_poly := PackedVector2Array([
		cart_c + dir * (half_l - 2.4) + perp * (half_w - 2.2),
		cart_c + dir * (half_l - 2.4) - perp * (half_w - 2.2),
		cart_c - dir * (half_l - 2.4) - perp * (half_w - 2.2),
		cart_c - dir * (half_l - 2.4) + perp * (half_w - 2.2),
	])
	draw_colored_polygon(inner_poly, Color(0.56, 0.38, 0.19))
	draw_polyline(PackedVector2Array([bed_poly[0], bed_poly[1], bed_poly[2], bed_poly[3], bed_poly[0]]), Color(0.36, 0.22, 0.10), 1.8)

	# Pulling worker silhouette ahead of the cart.
	draw_line(puller_c + perp * -4.8, puller_c + perp * 4.8, Color(0.96, 0.92, 0.82), 6.2)
	draw_circle(puller_c + dir * 0.8, 3.6, Color(0.62, 0.38, 0.20))
	draw_circle(puller_c - dir * 0.4, 2.6, Color(0.18, 0.14, 0.12))

	# Draw 1..4 stacked cargo items cleanly inside the cart bed!
	if w.carried_resource_id != &"" and w.carried_amount > 0:
		var cargo_offsets: Array[Vector2] = [
			dir * 4.2 + perp * -3.5,
			dir * 4.2 + perp * 3.5,
			dir * -4.2 + perp * -3.5,
			dir * -4.2 + perp * 3.5,
		]
		var shown := mini(w.carried_amount, cargo_offsets.size())
		for i in range(shown):
			var slot_p := cart_c + (Vector2.ZERO if shown == 1 else cargo_offsets[i]) - Vector2(0, 2.5)
			_draw_item_by_id(w.carried_resource_id, slot_p, 0.68 if shown > 1 else 0.90)


func _draw_item_by_id(item_id: StringName, pos: Vector2, scale_f: float) -> void:
	var lib_icon := AssetLibrary.get_resource_icon(item_id)
	if lib_icon != null:
		var icon_size := 18.0 * scale_f
		draw_circle(pos + Vector2(1.4, 2.0) * scale_f, icon_size * 0.36, Color(0.20, 0.11, 0.05, 0.34))
		draw_texture_rect(lib_icon, Rect2(pos - Vector2.ONE * icon_size * 0.5, Vector2.ONE * icon_size), false)
		return
	var item_data := simulation.registry.get_item(item_id)
	if item_data != null and item_data.icon_texture != null:
		var icon_size := 18.0 * scale_f
		draw_texture_rect(item_data.icon_texture, Rect2(pos - Vector2.ONE * icon_size * 0.5, Vector2.ONE * icon_size), false)
		return

	var shape := item_data.icon_shape if item_data != null else &"clay_ball"
	match shape:
		&"clay_ball":
			_draw_clay_ball(pos, 7.6 * scale_f)
		&"water_jar":
			_draw_water_jar(pos, 1.08 * scale_f)
		&"brick":
			_draw_brick_item(pos, 17.0 * scale_f, 10.5 * scale_f)
		&"limestone_chunk":
			_draw_limestone_chunk(pos, 1.05 * scale_f)
		&"cut_stone_block":
			_draw_cut_stone_block(pos, 17.0 * scale_f, 12.0 * scale_f)
		&"reed_bundle":
			_draw_reed_bundle(pos, 1.08 * scale_f)
		&"scroll":
			_draw_scroll(pos, 1.08 * scale_f)
		&"wheat_sheaf":
			_draw_wheat_sheaf(pos, 1.08 * scale_f)
		&"ration_pack":
			_draw_ration_pack(pos, 1.08 * scale_f)
		&"copper_ore":
			_draw_ore_chunk(pos, scale_f, Color(0.66, 0.38, 0.24), Color(0.28, 0.72, 0.56), Color(0.32, 0.19, 0.12))
		&"copper_ingot":
			_draw_ingot_item(pos, 16.5 * scale_f, 9.5 * scale_f, Color(0.84, 0.46, 0.24), Color(0.98, 0.69, 0.44), Color(0.44, 0.21, 0.09))
		&"tin_ore":
			_draw_ore_chunk(pos, scale_f, Color(0.56, 0.62, 0.66), Color(0.82, 0.87, 0.90), Color(0.27, 0.31, 0.35))
		&"bronze_ingot":
			_draw_ingot_item(pos, 16.5 * scale_f, 9.5 * scale_f, Color(0.75, 0.56, 0.24), Color(0.94, 0.78, 0.42), Color(0.40, 0.28, 0.10))
		&"gold_ore":
			_draw_ore_chunk(pos, scale_f, Color(0.48, 0.42, 0.34), Color(0.99, 0.84, 0.26), Color(0.26, 0.22, 0.16))
		&"gold_bar":
			_draw_ingot_item(pos, 17.0 * scale_f, 10.0 * scale_f, Color(0.96, 0.78, 0.18), Color(1.0, 0.96, 0.56), Color(0.56, 0.40, 0.06))
		_:
			var col := item_data.primary_color if item_data != null else Color.WHITE
			draw_circle(pos, 6.5 * scale_f, col)


func _draw_mesa_rocks() -> void:
	var grid := simulation.grid
	var sheet := AssetLibrary.get_tile_texture(&"rocks_mesa")
	if sheet == null:
		return
	var scales: Dictionary[Vector2i, float] = {}
	for y in range(_vis_bounds.position.y, _vis_bounds.end.y):
		for x in range(_vis_bounds.position.x, _vis_bounds.end.x):
			var cell := Vector2i(x, y)
			if grid.is_rock(cell) and _is_cell_revealed_for_draw(cell):
				scales[cell] = 1.06
	if not scales.is_empty():
		_draw_rock_cluster(sheet, scales)


func _draw_decor() -> void:
	var grid := simulation.grid
	var ruins_sheet := AssetLibrary.get_tile_texture(&"ruins_obstacles")
	var micro_sheet := AssetLibrary.get_tile_texture(&"desert_micro_props")
	for cell in grid.get_decor_in_rect(_vis_bounds):
		if not _is_cell_revealed_for_draw(cell):
			continue
		var item: Dictionary = grid.decor[cell]
		var center := grid.cell_to_world_center(cell) + Vector2(item["offset"])
		var s := float(item["scale"])
		var variant := int(item["variant"])
		var kind: StringName = item["kind"]
		if kind == &"ruins" and ruins_sheet != null:
			var half := ruins_sheet.get_size() * 0.5
			var idx := variant % 4
			var src := Rect2(Vector2(idx % 2, idx >> 1) * half, half).grow(-2.0)
			var draw_sz := Vector2.ONE * (62.0 * s)
			draw_texture_rect_region(ruins_sheet, Rect2(center - draw_sz * 0.5 + Vector2(5.0, 6.0), draw_sz), src, Color(0.18, 0.10, 0.04, 0.28))
			draw_texture_rect_region(ruins_sheet, Rect2(center - draw_sz * 0.5, draw_sz), src, Color.WHITE)
		elif kind in [&"micro_grass", &"micro_scrub", &"micro_pebbles", &"micro_bush"] and micro_sheet != null:
			var half := micro_sheet.get_size() * 0.5
			var q_idx := 0 if kind == &"micro_grass" else (1 if kind == &"micro_scrub" else (2 if kind == &"micro_pebbles" else 3))
			var src := Rect2(Vector2(q_idx % 2, q_idx >> 1) * half, half).grow(-2.0)
			var draw_sz := Vector2.ONE * (36.0 * s)
			draw_texture_rect_region(micro_sheet, Rect2(center - draw_sz * 0.5, draw_sz), src, Color(1.0, 1.0, 1.0, 0.90))
		elif kind == &"rock":
			_draw_desert_rock(center, s, variant)
		elif kind == &"palm":
			_draw_palm_tree(center, s, variant, float(cell.x) * 0.7 + float(cell.y) * 0.5)
		elif kind == &"ruins":
			_draw_ancient_ruins(center, s, variant)
		elif kind == &"scrub":
			_draw_desert_scrub(center, s, variant, float(cell.x) * 0.9 + float(cell.y) * 0.6)
		elif kind == &"bones":
			_draw_desert_bones(center, s, variant)
		elif kind == &"dune_boulder":
			_draw_dune_boulder(center, s, variant)


func _rebuild_fog_mask_texture() -> void:
	var sm := simulation.sector_manager
	var bounds := simulation.grid.playable_bounds
	var w := bounds.size.x
	var h := bounds.size.y
	if w <= 0 or h <= 0:
		return

	var full_rebuild := (_fog_mask_image == null or _fog_mask_image.get_width() != w or _fog_mask_image.get_height() != h or _fog_dirty_rects.is_empty())
	if _fog_mask_image == null or _fog_mask_image.get_width() != w or _fog_mask_image.get_height() != h:
		_fog_mask_image = Image.create(w, h, false, Image.FORMAT_RGBA8)
		_fog_mask_tex = null
		full_rebuild = true

	var fog_col := Color(0.86, 0.72, 0.46, 1.0)
	var fog_alt := Color(0.83, 0.69, 0.43, 1.0)
	var clear_col := Color(0.0, 0.0, 0.0, 0.0)

	if full_rebuild:
		for y in range(h):
			for x in range(w):
				var cell := Vector2i(bounds.position.x + x, bounds.position.y + y)
				if sm.is_cell_discovered(cell):
					_fog_mask_image.set_pixel(x, y, clear_col)
				else:
					_fog_mask_image.set_pixel(x, y, fog_col if ((x + y) & 1) == 0 else fog_alt)
	else:
		for dr in _fog_dirty_rects:
			var x0 := maxi(0, dr.position.x - bounds.position.x)
			var y0 := maxi(0, dr.position.y - bounds.position.y)
			var x1 := mini(w, dr.end.x - bounds.position.x)
			var y1 := mini(h, dr.end.y - bounds.position.y)
			for y in range(y0, y1):
				for x in range(x0, x1):
					var cell := Vector2i(bounds.position.x + x, bounds.position.y + y)
					if sm.is_cell_discovered(cell):
						_fog_mask_image.set_pixel(x, y, clear_col)
					else:
						_fog_mask_image.set_pixel(x, y, fog_col if ((x + y) & 1) == 0 else fog_alt)

	_fog_dirty_rects.clear()
	_fog_mask_dirty = false
	if _fog_mask_tex == null:
		_fog_mask_tex = ImageTexture.create_from_image(_fog_mask_image)
	else:
		_fog_mask_tex.update(_fog_mask_image)


func _draw_sand_fog() -> void:
	if simulation == null or simulation.sector_manager == null:
		return
	if _fog_mask_dirty or _fog_mask_tex == null:
		_rebuild_fog_mask_texture()
	if _fog_mask_tex != null:
		# 1 SINGLE GPU DRAW CALL for the entire 224x160 Fog of War with smooth bilinear edges!
		draw_texture_rect(_fog_mask_tex, simulation.grid.get_world_pixel_rect(), false)


func _draw_placement_hints() -> void:
	if simulation == null or preview_tool == &"" or preview_tool == &"select" or preview_tool == &"erase":
		return
	if preview_tool == &"clear":
		var grid_c := simulation.grid
		var ts_c := float(WorldGrid.TILE_SIZE)
		var pulse_c := 0.45 + 0.55 * sin(_visual_time * 4.5)
		var fill_clr := Color(0.95, 0.76, 0.28, 0.14 + 0.08 * pulse_c)
		var border_clr := Color(0.98, 0.82, 0.34, 0.55 + 0.30 * pulse_c)
		for cell_key in grid_c.decor:
			var c: Vector2i = cell_key
			if simulation.sector_manager != null and not simulation.sector_manager.is_cell_discovered(c):
				continue
			var r := Rect2(grid_c.cell_to_world_origin(c), Vector2(ts_c, ts_c)).grow(-4.0)
			draw_rect(r, fill_clr)
			draw_rect(r, border_clr, false, 1.8)
		return
	if preview_tool == &"road" or preview_tool == &"paved_road" or preview_tool == &"royal_road":
		return
	var b_data := simulation.registry.get_building(preview_tool)
	if b_data == null:
		return

	var grid := simulation.grid
	var ts := float(WorldGrid.TILE_SIZE)
	var pulse := 0.45 + 0.55 * sin(_visual_time * 4.2)

	if b_data.placement_mode == BuildingData.PlacementMode.NEAR_OR_ON_DEPOSIT and b_data.required_deposit_id != &"":
		var dep_border := Color(0.98, 0.82, 0.34, 0.45 + 0.30 * pulse)
		var adj_fill := Color(0.32, 0.88, 0.48, 0.14 + 0.10 * pulse)
		var adj_border := Color(0.50, 0.96, 0.58, 0.52 + 0.32 * pulse)
		var highlighted_adj: Dictionary = {}
		for cell_key in grid.deposits:
			if grid.deposits[cell_key] != b_data.required_deposit_id:
				continue
			var cell: Vector2i = cell_key
			if simulation.sector_manager != null and not simulation.sector_manager.is_cell_discovered(cell):
				continue
			var r := Rect2(grid.cell_to_world_origin(cell), Vector2(ts, ts)).grow(-2.0)
			draw_rect(r, dep_border, false, 1.8)
			for dir in WorldGrid.CARDINAL_DIRS:
				var nb := cell + dir
				if highlighted_adj.has(nb) or not grid.is_in_bounds(nb):
					continue
				if simulation.sector_manager != null and not simulation.sector_manager.is_cell_discovered(nb):
					continue
				if grid.is_water(nb) or grid.get_deposit(nb) != &"" or grid.has_building(nb) or grid.has_decor(nb) or grid.has_road(nb):
					continue
				highlighted_adj[nb] = true
				var nr := Rect2(grid.cell_to_world_origin(nb), Vector2(ts, ts)).grow(-3.0)
				draw_rect(nr, adj_fill)
				draw_rect(nr, adj_border, false, 2.0)

	elif b_data.placement_mode == BuildingData.PlacementMode.ADJACENT_TO_WATER or b_data.placement_mode == BuildingData.PlacementMode.NEAR_WATER:
		var border_c := Color(0.34, 0.86, 0.98, 0.52 + 0.34 * pulse)
		var fill_c := Color(0.24, 0.78, 0.94, 0.12 + 0.10 * pulse)
		for cell_key in grid.terrain_tiles:
			if grid.terrain_tiles[cell_key] != WorldGrid.TERRAIN_WATER:
				continue
			var cell: Vector2i = cell_key
			var east := cell + Vector2i(1, 0)
			if not grid.is_in_bounds(east) or grid.is_water(east):
				continue
			if simulation.sector_manager != null and not simulation.sector_manager.is_cell_discovered(east):
				continue
			if grid.has_building(east) or grid.has_decor(east) or grid.get_deposit(east) != &"":
				continue
			var r := Rect2(grid.cell_to_world_origin(east), Vector2(ts, ts)).grow(-3.0)
			draw_rect(r, fill_c)
			draw_rect(r, border_c, false, 2.0)

	elif b_data.placement_mode == BuildingData.PlacementMode.ADJACENT_TO_FOG and simulation.sector_manager != null:
		var sm := simulation.sector_manager
		var guide_col := Color(0.99, 0.85, 0.34, 0.55 + 0.35 * pulse)
		for sc in sm.get_discovered_sectors():
			var s_rect := sm.get_sector_world_rect(sc)
			for dir in WorldGrid.CARDINAL_DIRS:
				var nb := sc + dir
				if not sm.is_valid_sector(nb) or sm.is_sector_discovered(nb):
					continue
				var strip := Rect2()
				if dir == Vector2i(1, 0):
					strip = Rect2(s_rect.end.x - ts * 2.0, s_rect.position.y, ts * 2.0, s_rect.size.y)
				elif dir == Vector2i(-1, 0):
					strip = Rect2(s_rect.position.x, s_rect.position.y, ts * 2.0, s_rect.size.y)
				elif dir == Vector2i(0, -1):
					strip = Rect2(s_rect.position.x, s_rect.position.y, s_rect.size.x, ts * 2.0)
				elif dir == Vector2i(0, 1):
					strip = Rect2(s_rect.position.x, s_rect.end.y - ts * 2.0, s_rect.size.x, ts * 2.0)
				draw_rect(strip, Color(0.99, 0.86, 0.36, 0.08 + 0.06 * pulse))
				draw_rect(strip.grow(-2.0), guide_col, false, 2.5)


func _draw_selection_flow_lines() -> void:
	if simulation == null:
		return

	# 1. Selected Worker: golden halo + animated dashed line directly to its active destination!
	if selected_worker_id != -1:
		if not simulation.workers.has(selected_worker_id):
			selected_worker_id = -1
		else:
			var sw: WorkerAgent = simulation.workers[selected_worker_id]
			var pulse := 0.5 + 0.5 * sin(_visual_time * 5.0)
			draw_arc(sw.world_pos, 15.0 + pulse * 3.0, 0.0, TAU, 24, Color(1.0, 0.88, 0.34, 0.95), 2.5)
			var dest_id := sw.home_building_id if sw.state == WorkerAgent.State.RETURNING else sw.target_building_id
			if simulation.buildings.has(dest_id):
				var dest_b: BuildingInstance = simulation.buildings[dest_id]
				var dest_c := dest_b.get_world_center()
				var line_col := Color(0.99, 0.80, 0.28, 0.92) if (sw.is_builder() or sw.state == WorkerAgent.State.RETURNING) else Color(0.32, 0.92, 0.96, 0.92)
				_draw_dashed_line_to(sw.world_pos, dest_c, line_col, 2.8)
				draw_arc(dest_c, 18.0 + pulse * 4.0, 0.0, TAU, 28, line_col, 2.4)

	# 2. Selected Building: show every active worker/builder currently serving or departing from it!
	if selected_building_id == -1 or not simulation.buildings.has(selected_building_id):
		return
	var sel_b: BuildingInstance = simulation.buildings[selected_building_id]
	var sel_c := sel_b.get_world_center()

	for w_id in simulation.workers:
		var w: WorkerAgent = simulation.workers[w_id]
		var is_incoming := (w.target_building_id == selected_building_id and w.state != WorkerAgent.State.RETURNING)
		var is_outgoing := (w.home_building_id == selected_building_id)
		if not is_incoming and not is_outgoing:
			continue
		if is_incoming:
			var in_col := Color(0.36, 0.94, 0.68, 0.90) if w.is_builder() else Color(0.32, 0.88, 0.98, 0.88)
			draw_arc(w.world_pos, 13.0, 0.0, TAU, 20, in_col, 2.2)
			_draw_dashed_line_to(w.world_pos, sel_c, in_col, 2.4)
		elif is_outgoing:
			var out_col := Color(0.99, 0.82, 0.30, 0.85)
			var tgt_pos := sel_c
			if w.state != WorkerAgent.State.RETURNING and simulation.buildings.has(w.target_building_id):
				tgt_pos = (simulation.buildings[w.target_building_id] as BuildingInstance).get_world_center()
			draw_arc(w.world_pos, 12.0, 0.0, TAU, 20, out_col, 2.0)
			_draw_dashed_line_to(w.world_pos, tgt_pos, out_col, 2.2)


func _draw_dashed_line_to(from_pt: Vector2, to_pt: Vector2, col: Color, width: float = 2.4) -> void:
	var diff := to_pt - from_pt
	var length := diff.length()
	if length < 14.0:
		return
	var dir := diff / length
	var perp := Vector2(-dir.y, dir.x)
	var dash_len := 10.0
	var gap_len := 8.0
	var cycle := dash_len + gap_len
	var phase := fposmod(_visual_time * 38.0, cycle)
	var d := phase
	while d < length - 8.0:
		var p0 := from_pt + dir * d
		var p1 := from_pt + dir * minf(d + dash_len, length - 6.0)
		draw_line(p0, p1, col, width, true)
		d += cycle
	# Crisp arrowhead at destination
	var tip := to_pt - dir * 8.0
	draw_polyline(PackedVector2Array([
		tip - dir * 9.0 + perp * 5.5,
		tip,
		tip - dir * 9.0 - perp * 5.5,
	]), col, width, true)


func _draw_animated_flow_arrow(from_pt: Vector2, to_pt: Vector2, col: Color) -> void:
	var diff := to_pt - from_pt
	var length := diff.length()
	if length < 32.0:
		return
	var dir := diff / length
	var perp := Vector2(-dir.y, dir.x)
	var start := from_pt + dir * 32.0
	var finish := to_pt - dir * 32.0
	var span := finish.distance_to(start)
	if span < 12.0:
		return

	draw_line(start, finish, Color(col.r, col.g, col.b, col.a * 0.35), 4.0)
	var step := 28.0
	var phase := fposmod(_visual_time * 48.0, step)
	var d := phase
	while d < span - 8.0:
		var tip := start + dir * d
		draw_colored_polygon(PackedVector2Array([
			tip,
			tip - dir * 8.0 + perp * 4.5,
			tip - dir * 8.0 - perp * 4.5,
		]), col)
		d += step


func _draw_compass_hints() -> void:
	if simulation == null or _ui_font == null:
		return
	var hints := simulation.get_active_compass_hints()
	if hints.is_empty():
		return

	var bob := sin(_visual_time * 3.0) * 4.0
	for i in range(hints.size()):
		var h: Dictionary = hints[i]
		var item_id: StringName = h["item_id"]
		var pos: Vector2 = Vector2(h["border_world_pos"]) + Vector2(0.0, bob + float(i) * 46.0)
		var dir_vec: Vector2 = Vector2(h["direction"])
		if dir_vec.length_squared() < 0.001:
			dir_vec = Vector2.RIGHT
		var label_fr: String = str(h["label_fr"])

		var font_size := 14
		var text_sz := _ui_font.get_string_size(label_fr, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		var pill_w := text_sz.x + 68.0
		var pill_h := 32.0
		var box := Rect2(pos - Vector2(pill_w * 0.5, pill_h * 0.5), Vector2(pill_w, pill_h))

		# Warm dark-sandstone compass medallion pill on the fog border.
		draw_rect(Rect2(box.position + Vector2(2.5, 3.5), box.size), Color(0.12, 0.07, 0.03, 0.45))
		draw_rect(box, Color(0.18, 0.13, 0.08, 0.93))
		draw_rect(box, Color(0.98, 0.82, 0.30, 0.95), false, 2.2)

		# Ore icon on left.
		_draw_item_by_id(item_id, Vector2(box.position.x + 17.0, box.get_center().y), 1.0)

		# Label in center.
		var text_pos := Vector2(box.position.x + 32.0, box.get_center().y + 5.0)
		draw_string(_ui_font, text_pos, label_fr, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(1.0, 0.94, 0.72))

		# Bold golden directional arrow on right pointing toward the hidden vein!
		var arrow_c := Vector2(box.end.x - 16.0, box.get_center().y)
		var perp := Vector2(-dir_vec.y, dir_vec.x)
		var tip := arrow_c + dir_vec * 9.0
		var tail := arrow_c - dir_vec * 7.0
		draw_line(tail, tip - dir_vec * 2.5, Color(1.0, 0.86, 0.30), 3.0)
		draw_colored_polygon(PackedVector2Array([
			tip,
			tip - dir_vec * 7.5 + perp * 5.2,
			tip - dir_vec * 7.5 - perp * 5.2,
		]), Color(1.0, 0.86, 0.30))


func _draw_desert_rock(center: Vector2, s: float, variant: int) -> void:
	var r1 := 14.5 * s
	draw_circle(center, r1, Color(0.56, 0.39, 0.23))
	draw_circle(center + Vector2(-1.5, -1.5), r1 * 0.86, Color(0.78, 0.60, 0.39))
	draw_circle(center + Vector2(-4.0 * s, -4.0 * s), r1 * 0.48, Color(0.89, 0.74, 0.52, 0.85))
	if variant != 1:
		var sub := center + Vector2(10.0 * s, -5.0 * s)
		draw_circle(sub, 8.5 * s, Color(0.54, 0.37, 0.21))
		draw_circle(sub + Vector2(-1.0, -1.2), 7.0 * s, Color(0.75, 0.57, 0.37))


func _draw_ancient_ruins(center: Vector2, s: float, variant: int) -> void:
	# Fallen carved sandstone lintel + column drum + weathered masonry rubble.
	var slab := Rect2(center - Vector2(15.0, 9.0) * s, Vector2(22.0, 14.0) * s)
	draw_rect(slab, Color(0.84, 0.74, 0.55))
	draw_rect(slab.grow(-2.2 * s), Color(0.92, 0.84, 0.67))
	draw_rect(slab, Color(0.52, 0.41, 0.25), false, 1.6)
	# Subtle weathered hieroglyph chisel grooves.
	draw_line(slab.position + Vector2(4.0, 5.0) * s, slab.position + Vector2(16.0, 5.0) * s, Color(0.62, 0.50, 0.33, 0.70), 1.4)
	draw_line(slab.position + Vector2(5.0, 9.0) * s, slab.position + Vector2(13.0, 9.0) * s, Color(0.62, 0.50, 0.33, 0.65), 1.3)

	var drum := center + Vector2(9.0 * s, 5.0 * s)
	draw_circle(drum, 8.5 * s, Color(0.54, 0.43, 0.27))
	draw_circle(drum + Vector2(-0.8, -0.8), 7.2 * s, Color(0.88, 0.79, 0.61))
	draw_circle(drum + Vector2(-1.5, -1.5), 4.0 * s, Color(0.95, 0.89, 0.74))
	if variant != 0:
		var chip := center + Vector2(-11.0 * s, 9.0 * s)
		draw_rect(Rect2(chip - Vector2(4.5, 3.5) * s, Vector2(9.0, 7.0) * s), Color(0.78, 0.66, 0.46))
		draw_rect(Rect2(chip - Vector2(4.5, 3.5) * s, Vector2(9.0, 7.0) * s), Color(0.48, 0.36, 0.21), false, 1.2)


func _draw_desert_scrub(center: Vector2, s: float, variant: int, phase: float) -> void:
	var sway := sin(simulation.sim_time * 1.8 + phase) * 1.4
	# Dry woody twigs beneath dusty olive/ochre desert foliage.
	for i in range(5):
		var ang := float(variant) * 0.6 + float(i) * TAU / 5.0
		var tip := center + Vector2(cos(ang), sin(ang)) * (13.0 * s) + Vector2(sway, 0.0)
		draw_line(center, tip, Color(0.48, 0.35, 0.20), 2.2 * s)
	var puffs: Array[Array] = [
		[Vector2(-6.0, 2.0), 8.2, Color(0.46, 0.54, 0.24)],
		[Vector2(6.5, -3.0), 7.2, Color(0.56, 0.61, 0.28)],
		[Vector2(1.0, 5.5), 6.2, Color(0.64, 0.58, 0.30)],
		[Vector2(-2.0, -5.0), 6.8, Color(0.42, 0.50, 0.22)],
	]
	for p in puffs:
		var pos := center + Vector2(p[0]) * s + Vector2(sway * 0.6, 0.0)
		var r := float(p[1]) * s
		var col: Color = p[2]
		draw_circle(pos, r, col.darkened(0.24))
		draw_circle(pos + Vector2(-1.0, -1.0), r * 0.80, col)
		draw_circle(pos + Vector2(-2.2, -2.2) * s, r * 0.35, col.lightened(0.18))


func _draw_desert_bones(center: Vector2, s: float, variant: int) -> void:
	# Weathered driftwood beam + sun-bleached bones & broken terracotta pottery shards.
	var beam_a := center + Vector2(-13.0, 5.0) * s
	var beam_b := center + Vector2(12.0, -6.0) * s
	draw_line(beam_a, beam_b, Color(0.44, 0.31, 0.19), 5.2 * s)
	draw_line(beam_a, beam_b, Color(0.68, 0.54, 0.38), 2.8 * s)

	# Sun-bleached curved rib / horn pieces.
	var bone_col := Color(0.95, 0.91, 0.80)
	var bone_rim := Color(0.66, 0.58, 0.44)
	draw_arc(center + Vector2(-3.0, -3.0) * s, 7.5 * s, -0.4, 2.1, 10, bone_rim, 3.6 * s)
	draw_arc(center + Vector2(-3.0, -3.0) * s, 7.5 * s, -0.4, 2.1, 10, bone_col, 2.2 * s)
	if variant != 2:
		# Broken terracotta amphora shard half-buried in sand.
		var shard := PackedVector2Array([
			center + Vector2(5.0, 3.0) * s,
			center + Vector2(13.0, 6.0) * s,
			center + Vector2(9.0, 13.0) * s,
			center + Vector2(3.0, 9.0) * s,
		])
		draw_colored_polygon(shard, Color(0.76, 0.42, 0.25))
		draw_polyline(PackedVector2Array([shard[0], shard[1], shard[2], shard[3], shard[0]]), Color(0.44, 0.20, 0.11), 1.3)


func _draw_dune_boulder(center: Vector2, s: float, variant: int) -> void:
	# Clustered angular terracotta-sandstone scree & jagged desert boulders.
	var stones: Array[Array] = [
		[Vector2(-4.0, 2.0), 11.5, Color(0.72, 0.52, 0.33)],
		[Vector2(8.5, 4.0), 8.5, Color(0.66, 0.47, 0.29)],
		[Vector2(2.0, -7.5), 7.8, Color(0.78, 0.59, 0.38)],
	]
	for st in stones:
		var pos := center + Vector2(st[0]) * s
		var r := float(st[1]) * s
		var col: Color = st[2]
		var poly := PackedVector2Array([
			pos + Vector2(-r * 0.9, -r * 0.2),
			pos + Vector2(-r * 0.2, -r * 0.95),
			pos + Vector2(r * 0.85, -r * 0.45),
			pos + Vector2(r * 0.78, r * 0.72),
			pos + Vector2(-r * 0.6, r * 0.82),
		])
		draw_colored_polygon(poly, col)
		draw_circle(pos + Vector2(-r * 0.25, -r * 0.28), r * 0.36, col.lightened(0.18))
		draw_polyline(PackedVector2Array([poly[0], poly[1], poly[2], poly[3], poly[4], poly[0]]), Color(0.46, 0.31, 0.17), 1.4)
	if variant != 1:
		draw_circle(center + Vector2(-12.0, -8.0) * s, 3.2 * s, Color(0.64, 0.46, 0.29))
		draw_circle(center + Vector2(13.0, -5.0) * s, 2.8 * s, Color(0.70, 0.51, 0.32))


func _draw_palm_tree(center: Vector2, s: float, variant: int, phase: float) -> void:
	var sway := sin(simulation.sim_time * 1.45 + phase) * 2.2
	var crown := center + Vector2(-3.0 * s + sway, -5.0 * s + sway * 0.4)

	draw_line(center, crown, Color(0.49, 0.32, 0.17), 7.5 * s)
	draw_line(center, crown, Color(0.64, 0.45, 0.26), 4.5 * s)

	var frond_count := 7
	var base_rot := float(variant) * 0.45
	for i in range(frond_count):
		var ang := base_rot + float(i) * TAU / float(frond_count)
		var dir := Vector2(cos(ang), sin(ang))
		var perp := Vector2(-dir.y, dir.x)
		var length := (22.0 + float((i + variant) % 2) * 3.5) * s
		var tip := crown + dir * length
		var mid := crown + dir * (length * 0.52)
		var poly := PackedVector2Array([
			crown,
			mid + perp * (5.2 * s),
			tip,
			mid - perp * (5.2 * s),
		])
		var frond_col := Color(0.32, 0.53, 0.22) if i % 2 == 0 else Color(0.42, 0.65, 0.27)
		draw_colored_polygon(poly, frond_col)
		draw_line(crown, tip, Color(0.60, 0.79, 0.36, 0.75), 1.6 * s)

	draw_circle(crown, 4.8 * s, Color(0.52, 0.34, 0.16))
	draw_circle(crown + Vector2(-1.2, -1.2), 2.2 * s, Color(0.78, 0.54, 0.24))


func _draw_status_badges() -> void:
	var bob := sin(simulation.sim_time * 3.6) * 2.6
	var has_wf_shortage := simulation.get_workforce_efficiency() < 0.999
	var no_free_builders := simulation.get_available_worker_count() == 0
	for b_id in simulation.buildings:
		var b: BuildingInstance = simulation.buildings[b_id]
		var rect := b.get_world_rect()

		# Compact top-left priority chevron badge whenever priority != NORMAL!
		if b.priority != BuildingInstance.Priority.NORMAL:
			var is_done_mon := (b.data.category == BuildingData.Category.MONUMENT and b.is_monument_complete())
			var is_done_ob := (b.data.category == BuildingData.Category.EXPLORATION and b.survey_completed)
			if not is_done_mon and not is_done_ob:
				var p_anchor := Vector2(rect.position.x + 15.0, rect.position.y + 15.0)
				var is_hi := b.priority == BuildingInstance.Priority.HIGH
				var p_ring := Color(0.96, 0.72, 0.14) if is_hi else Color(0.48, 0.56, 0.66)
				var p_bg := Color(0.24, 0.14, 0.05, 0.94) if is_hi else Color(0.16, 0.18, 0.22, 0.92)
				var p_arrow := Color(1.0, 0.88, 0.32) if is_hi else Color(0.76, 0.82, 0.90)
				draw_circle(p_anchor + Vector2(1.5, 2.0), 10.5, Color(0.12, 0.07, 0.03, 0.35))
				draw_circle(p_anchor, 10.5, p_bg)
				draw_arc(p_anchor, 10.5, 0.0, TAU, 20, p_ring, 2.0)
				if is_hi:
					# Double upward chevron for High priority!
					draw_polyline(PackedVector2Array([
						p_anchor + Vector2(-4.5, 1.5),
						p_anchor + Vector2(0.0, -3.5),
						p_anchor + Vector2(4.5, 1.5),
					]), p_arrow, 2.2)
					draw_polyline(PackedVector2Array([
						p_anchor + Vector2(-4.5, 5.2),
						p_anchor + Vector2(0.0, 0.2),
						p_anchor + Vector2(4.5, 5.2),
					]), p_arrow, 2.0)
				else:
					# Downward chevron for Low priority!
					draw_polyline(PackedVector2Array([
						p_anchor + Vector2(-4.5, -2.5),
						p_anchor + Vector2(0.0, 2.8),
						p_anchor + Vector2(4.5, -2.5),
					]), p_arrow, 2.2)

		if b.status_flag == BuildingInstance.StatusFlag.NONE:
			if b.data.category == BuildingData.Category.HOUSING and b.data.service_radius <= 0 and b.road_connected and not b.is_paused and not b.is_under_construction and simulation.citizen_needs != null:
				var missing_ess := simulation.citizen_needs.get_house_missing_essential_items(b.data.id)
				if not missing_ess.is_empty():
					var h_anchor := Vector2(rect.end.x - 16.0, rect.position.y + 14.0 + bob)
					var m_count := missing_ess.size()
					for idx in range(m_count):
						var offset_x := -float(m_count - 1 - idx) * 28.0
						_draw_missing_item_badge(h_anchor + Vector2(offset_x, 0.0), missing_ess[idx], true)
			elif has_wf_shortage and SimulationEngine.get_building_workforce_required(b) > 0:
				var wf_anchor := Vector2(rect.end.x - 16.0, rect.position.y + 14.0 + bob)
				_draw_workforce_shortage_badge(wf_anchor, false)
			continue

		if b.status_flag == BuildingInstance.StatusFlag.UNDER_CONSTRUCTION or b.status_flag == BuildingInstance.StatusFlag.AWAITING_MATERIALS:
			if no_free_builders and simulation.is_construction_site_awaiting_worker(b):
				var site_anchor := Vector2(rect.end.x - 16.0, rect.position.y + 14.0 + bob)
				_draw_workforce_shortage_badge(site_anchor, true)
			continue

		var anchor := Vector2(rect.end.x - 16.0, rect.position.y + 14.0 + bob)
		if b.data.category == BuildingData.Category.MONUMENT:
			anchor = Vector2(rect.end.x - 18.0, rect.position.y + 18.0 + bob)

		if b.status_flag == BuildingInstance.StatusFlag.MISSING_INPUTS:
			var count := b.missing_input_items.size()
			for idx in range(count):
				var item_id := b.missing_input_items[idx]
				var offset_x := -float(count - 1 - idx) * 28.0
				_draw_missing_item_badge(anchor + Vector2(offset_x, 0.0), item_id)
			continue

		var badge_r := 13.0
		var ring_col := Color(0.86, 0.26, 0.20)
		match b.status_flag:
			BuildingInstance.StatusFlag.NO_ROAD:
				ring_col = Color(0.86, 0.26, 0.20)
			BuildingInstance.StatusFlag.NO_ROUTE_TARGET:
				ring_col = Color(0.88, 0.56, 0.16)
			BuildingInstance.StatusFlag.OUTPUT_FULL:
				ring_col = Color(0.85, 0.42, 0.16)
			BuildingInstance.StatusFlag.DEPLETED:
				ring_col = Color(0.82, 0.46, 0.18)
			BuildingInstance.StatusFlag.PAUSED:
				ring_col = Color(0.36, 0.64, 0.88)

		draw_circle(anchor + Vector2(2, 3), badge_r, Color(0.15, 0.08, 0.03, 0.35))
		draw_circle(anchor, badge_r, Color(0.99, 0.96, 0.89))
		draw_arc(anchor, badge_r, 0.0, TAU, 24, ring_col, 2.6)

		match b.status_flag:
			BuildingInstance.StatusFlag.NO_ROAD:
				draw_line(anchor + Vector2(-6, 4), anchor + Vector2(-1, -4), Color(0.45, 0.34, 0.22), 3.0)
				draw_line(anchor + Vector2(1, 4), anchor + Vector2(6, -4), Color(0.45, 0.34, 0.22), 3.0)
				draw_line(anchor + Vector2(-7, -7), anchor + Vector2(7, 7), ring_col, 2.4)
			BuildingInstance.StatusFlag.NO_ROUTE_TARGET:
				draw_line(anchor + Vector2(0, -6), anchor + Vector2(0, 1), ring_col, 2.8)
				draw_circle(anchor + Vector2(0, 5.5), 1.8, ring_col)
			BuildingInstance.StatusFlag.OUTPUT_FULL:
				draw_rect(Rect2(anchor + Vector2(-6, 0), Vector2(12, 5)), Color(0.80, 0.34, 0.19))
				draw_rect(Rect2(anchor + Vector2(-6, -6), Vector2(12, 5)), Color(0.86, 0.42, 0.24))
			BuildingInstance.StatusFlag.DEPLETED:
				# Empty deposit hollow + bold slash indicating exhausted resource vein.
				draw_arc(anchor, 5.5, 0.0, TAU, 16, Color(0.48, 0.36, 0.24), 2.2)
				draw_line(anchor + Vector2(-6.5, 6.5), anchor + Vector2(6.5, -6.5), Color(0.86, 0.26, 0.20), 2.4)
			BuildingInstance.StatusFlag.PAUSED:
				# Crisp twin pause bars!
				draw_rect(Rect2(anchor + Vector2(-5.2, -5.5), Vector2(3.6, 11.0)), Color(0.20, 0.46, 0.70))
				draw_rect(Rect2(anchor + Vector2(1.6, -5.5), Vector2(3.6, 11.0)), Color(0.20, 0.46, 0.70))


func _draw_workforce_shortage_badge(anchor: Vector2, is_construction_wait: bool) -> void:
	var badge_r := 13.0
	var ring_col := Color(0.92, 0.56, 0.14) if is_construction_wait else Color(0.88, 0.22, 0.18)
	draw_circle(anchor + Vector2(2, 3), badge_r, Color(0.15, 0.08, 0.03, 0.38))
	draw_circle(anchor, badge_r, Color(0.99, 0.95, 0.88))
	draw_arc(anchor, badge_r, 0.0, TAU, 24, ring_col, 2.8)
	# Crisp worker head & shoulders silhouette
	var fig_col := Color(0.32, 0.20, 0.12)
	draw_circle(anchor + Vector2(-2.2, -3.5), 2.8, fig_col)
	draw_arc(anchor + Vector2(-2.2, 5.2), 5.0, PI + 0.25, TAU - 0.25, 12, fig_col, 2.8)
	# Bold alert exclamation mark on the right side
	draw_line(anchor + Vector2(5.2, -5.8), anchor + Vector2(5.2, 1.2), ring_col, 2.5)
	draw_circle(anchor + Vector2(5.2, 4.6), 1.5, ring_col)


func _draw_missing_item_badge(anchor: Vector2, item_id: StringName, is_citizen_need: bool = false) -> void:
	var badge_r := 13.0
	var item_data := simulation.registry.get_item(item_id)
	var ring_col := Color(0.84, 0.25, 0.18) if is_citizen_need else Color(0.88, 0.58, 0.16)
	if not is_citizen_need and item_data != null and item_data.icon_shape == &"water_jar":
		ring_col = Color(0.20, 0.62, 0.82)
	elif not is_citizen_need and item_data != null and item_data.icon_shape == &"limestone_chunk":
		ring_col = Color(0.55, 0.51, 0.43)

	draw_circle(anchor + Vector2(2, 3), badge_r, Color(0.15, 0.08, 0.03, 0.35))
	draw_circle(anchor, badge_r, Color(0.99, 0.96, 0.89))
	draw_arc(anchor, badge_r, 0.0, TAU, 24, ring_col, 2.6)

	# Match inventory icons. Keep the shortage marker outside the illustration.
	var icon := item_data.icon_texture if item_data != null and item_data.icon_texture != null else AssetLibrary.get_resource_icon(item_id)
	if icon != null:
		draw_texture_rect(icon, Rect2(anchor - Vector2(10, 10), Vector2(20, 20)), false)
	else:
		_draw_item_by_id(item_id, anchor, 0.9)

	var mark := anchor + Vector2(8, 8)
	if is_citizen_need:
		var mood_tex := AssetLibrary.get_ui_icon(&"mood_unhappy")
		if mood_tex != null:
			draw_texture_rect(mood_tex, Rect2(mark - Vector2(7, 7), Vector2(14, 14)), false)
			return
	draw_circle(mark, 5.4, Color("fff3db"), true, -1.0, true)
	draw_circle(mark, 4.5, Color("cd3925"), true, -1.0, true)
	draw_line(mark - Vector2(2.7, 0), mark + Vector2(2.7, 0), Color.WHITE, 1.7, true)


func _draw_particles_and_popups() -> void:
	for p in _particles:
		var t := float(p["age"]) / float(p["lifetime"])
		var col: Color = p["color"]
		col.a *= (1.0 - t)
		var r := float(p["radius"]) * (0.7 + t * 0.7)
		draw_circle(Vector2(p["pos"]), r, col)

	if _ui_font == null:
		return
	for pop in _floating_popups:
		var t := float(pop["age"]) / float(pop["lifetime"])
		var col: Color = pop["color"]
		col.a = 1.0 - t * t
		var pos := Vector2(pop["pos"])
		draw_string(_ui_font, pos + Vector2(1, 1), str(pop["text"]), HORIZONTAL_ALIGNMENT_CENTER, -1, 15, Color(0.15, 0.08, 0.03, col.a))
		draw_string(_ui_font, pos, str(pop["text"]), HORIZONTAL_ALIGNMENT_CENTER, -1, 15, col)


func _draw_tool_preview() -> void:
	_draw_player_interaction_hint()
	if preview_tool == &"" or not simulation.grid.is_in_bounds(preview_cell):
		return

	var grid := simulation.grid
	var ts := float(WorldGrid.TILE_SIZE)

	if preview_tool == &"select":
		var b_id := grid.get_building_id_at(preview_cell)
		if b_id != -1 and b_id != selected_building_id and simulation.buildings.has(b_id):
			var b: BuildingInstance = simulation.buildings[b_id]
			draw_rect(b.get_world_rect().grow(2.0), Color(0.98, 0.88, 0.55, 0.45), false, 2.0)
		elif b_id == -1 and _is_cell_revealed_for_draw(preview_cell):
			var hovered_poi := simulation.exploration_pois.get_any_poi_at_cell(preview_cell) if simulation.exploration_pois != null else {}
			if not hovered_poi.is_empty() and bool(hovered_poi.get("discovered", false)):
				var p_kind := StringName(hovered_poi["kind"])
				var p_name := str(simulation.exploration_pois.POI_DEFS.get(p_kind, {}).get("name_fr", "Vestige"))
				var p_wp: Vector2 = hovered_poi["world_pos"]
				if bool(hovered_poi["excavated"]):
					var cd_txt := ExplorationPoiSystem.format_cooldown_mmss(float(hovered_poi.get("respawn_remaining", 0.0)))
					_draw_preview_badge(p_wp + Vector2(0, 56), "%s — Régénération : %s" % [p_name, cd_txt], false)
				else:
					_draw_preview_badge(p_wp + Vector2(0, 56), "%s — Prêt à récolter (E)" % p_name, false)
				return
			var dep_id := grid.get_deposit(preview_cell)
			if dep_id != &"":
				var dep_name := simulation.registry.get_item_display_name(dep_id)
				var rem := grid.get_deposit_amount(preview_cell)
				var max_a := grid.get_deposit_max_amount(preview_cell)
				var cell_rect := Rect2(grid.cell_to_world_origin(preview_cell), Vector2(ts, ts))
				draw_rect(cell_rect.grow(-2.0), Color(0.98, 0.86, 0.42, 0.65), false, 2.0)
				var dep_badge := ("%s — Gisement durable" % dep_name) if simulation.sustainable_deposits else ("%s : %d / %d" % [dep_name, rem, max_a])
				_draw_preview_badge(cell_rect.get_center() + Vector2(0, 44), dep_badge, false)
		return

	if preview_tool == &"blueprint_copy":
		if blueprint_select_rect.size != Vector2i.ZERO:
			var sel_px := Rect2(
				grid.cell_to_world_origin(blueprint_select_rect.position),
				Vector2(blueprint_select_rect.size.x * ts, blueprint_select_rect.size.y * ts)
			)
			draw_rect(sel_px, Color(0.98, 0.84, 0.32, 0.16), true)
			draw_rect(sel_px, KemetTheme.GOLD_BRIGHT, false, 2.8)
			_draw_preview_badge(Vector2(sel_px.get_center().x, sel_px.end.y + 18.0), "Copie : %d×%d cases" % [blueprint_select_rect.size.x, blueprint_select_rect.size.y], false)
		else:
			var cell_rect := Rect2(grid.cell_to_world_origin(preview_cell), Vector2(ts, ts))
			draw_rect(cell_rect, Color(0.98, 0.84, 0.32, 0.18), true)
			draw_rect(cell_rect, KemetTheme.GOLD_BRIGHT, false, 2.2)
			_draw_preview_badge(cell_rect.get_center() + Vector2(0, 44), "Glissez pour copier un plan (Ctrl+C)", false)
		return

	if preview_tool == &"blueprint_paste":
		var bp_roads: Array = blueprint_paste_data.get("roads", [])
		for r_entry in bp_roads:
			var rc: Vector2i = preview_cell + (r_entry["offset"] as Vector2i)
			if not grid.is_in_bounds(rc):
				continue
			var rtype: StringName = r_entry["road_type"]
			var ok_r := bool(simulation.can_place_road(rc, rtype)["ok"])
			var r_rect := Rect2(grid.cell_to_world_origin(rc), Vector2(ts, ts))
			draw_rect(r_rect, Color(0.26, 0.80, 0.36, 0.34) if ok_r else Color(0.92, 0.24, 0.19, 0.30), true)
			draw_rect(r_rect, Color(0.22, 0.78, 0.32, 0.85) if ok_r else Color(0.95, 0.25, 0.20, 0.85), false, 1.8)
		var bp_blds: Array = blueprint_paste_data.get("buildings", [])
		for b_entry in bp_blds:
			var bid: StringName = b_entry["building_id"]
			var b_origin: Vector2i = preview_cell + (b_entry["offset"] as Vector2i)
			var bd := simulation.registry.get_building(bid)
			if bd == null or not grid.is_in_bounds(b_origin):
				continue
			var ok_b := bool(simulation.can_place_building(bid, b_origin, true)["ok"])
			var b_rect := Rect2(grid.cell_to_world_origin(b_origin), Vector2(bd.footprint.x * ts, bd.footprint.y * ts))
			var b_tex := _world_sprite(bd, simulation.persisted_monument_tier)
			if b_tex != null:
				draw_texture_rect(b_tex, b_rect, false, Color(1.0, 1.0, 1.0, 0.58 if ok_b else 0.32))
			draw_rect(b_rect, Color(0.26, 0.80, 0.36, 0.26) if ok_b else Color(0.92, 0.24, 0.19, 0.32), true)
			draw_rect(b_rect, Color(0.22, 0.78, 0.32, 0.92) if ok_b else Color(0.95, 0.25, 0.20, 0.92), false, 2.5)
		var bp_sz: Vector2i = blueprint_paste_data.get("size", Vector2i(1, 1))
		var anchor_px := grid.cell_to_world_origin(preview_cell) + Vector2(bp_sz.x * ts * 0.5, bp_sz.y * ts + 18.0)
		_draw_preview_badge(anchor_px, "Plan : %d bât., %d route(s) — Clic gauche pour poser" % [bp_blds.size(), bp_roads.size()], false)
		return

	if preview_tool == &"erase":
		var b_id := grid.get_building_id_at(preview_cell)
		if b_id != -1 and simulation.buildings.has(b_id):
			var b: BuildingInstance = simulation.buildings[b_id]
			var rect := b.get_world_rect()
			draw_rect(rect, Color(0.92, 0.22, 0.18, 0.28))
			draw_rect(rect, Color(0.96, 0.26, 0.20, 0.92), false, 3.0)
			if not preview_cost_fr.is_empty():
				_draw_preview_badge(Vector2(rect.get_center().x, rect.end.y + 18.0), preview_cost_fr, false)
		else:
			var cell_rect := Rect2(grid.cell_to_world_origin(preview_cell), Vector2(ts, ts))
			var col := Color(0.92, 0.22, 0.18, 0.30) if grid.has_road(preview_cell) else Color(0.92, 0.22, 0.18, 0.14)
			draw_rect(cell_rect, col)
			draw_rect(cell_rect, Color(0.94, 0.28, 0.22, 0.80), false, 2.2)
			if not preview_cost_fr.is_empty():
				_draw_preview_badge(cell_rect.get_center() + Vector2(0, 44), preview_cost_fr, false)
		return

	if preview_tool == &"road" or preview_tool == &"paved_road" or preview_tool == &"royal_road":
		var cell_rect := Rect2(grid.cell_to_world_origin(preview_cell), Vector2(ts, ts))
		var fill_c := Color(0.28, 0.78, 0.36, 0.30) if preview_valid else Color(0.92, 0.25, 0.20, 0.30)
		var border_c := Color(0.22, 0.72, 0.30, 0.90) if preview_valid else Color(0.94, 0.28, 0.22, 0.90)
		draw_rect(cell_rect, fill_c)
		if preview_tool == &"royal_road":
			draw_rect(cell_rect.grow(-14.0), Color(0.98, 0.95, 0.85, 0.88))
			draw_rect(cell_rect.grow(-14.0), Color(0.92, 0.72, 0.22, 0.95), false, 2.2)
		elif preview_tool == &"paved_road":
			draw_rect(cell_rect.grow(-16.0), Color(0.89, 0.86, 0.78, 0.80))
		else:
			draw_circle(cell_rect.get_center(), 15.0, Color(0.84, 0.68, 0.45, 0.65))
		draw_rect(cell_rect, border_c, false, 2.5)
		if not preview_valid and not preview_reason_fr.is_empty():
			_draw_preview_badge(cell_rect.get_center() + Vector2(0, 44), preview_reason_fr, true)
		elif preview_valid and not preview_cost_fr.is_empty():
			_draw_preview_badge(cell_rect.get_center() + Vector2(0, 44), preview_cost_fr, false)
		return

	var b_data := simulation.registry.get_building(preview_tool)
	if b_data == null:
		return

	var ghost_rect := Rect2(
		grid.cell_to_world_origin(preview_cell),
		Vector2(b_data.footprint.x * ts, b_data.footprint.y * ts)
	)
	var ghost_texture := _world_sprite(b_data, simulation.persisted_monument_tier)
	if ghost_texture != null:
		draw_texture_rect(ghost_texture, ghost_rect, false, Color(1.0, 1.0, 1.0, 0.65))
	var fill_col := Color(0.28, 0.78, 0.36, 0.28) if preview_valid else Color(0.92, 0.24, 0.19, 0.32)
	var stroke_col := Color(0.20, 0.72, 0.30, 0.92) if preview_valid else Color(0.95, 0.25, 0.20, 0.95)
	draw_rect(ghost_rect, fill_col)
	draw_rect(ghost_rect.grow(-8.0), Color(0.96, 0.90, 0.76, 0.45))
	draw_rect(ghost_rect, stroke_col, false, 3.0)

	# Preview road connection indicators on adjacent road tiles!
	if preview_valid:
		var occ := b_data.get_occupied_cells(preview_cell)
		var adj_roads: Dictionary = {}
		for oc in occ:
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nc: Vector2i = oc + d
				if simulation.grid.has_road(nc) and not adj_roads.has(nc):
					adj_roads[nc] = true
					var rc := simulation.grid.cell_to_world_center(nc)
					draw_circle(rc, 6.5, Color(0.24, 0.88, 0.78, 0.88))
					draw_arc(rc, 6.5, 0.0, TAU, 16, Color(0.98, 0.94, 0.78, 0.95), 1.5)

	# Preview coverage / influence radius for civic services (Anno road-BFS), extractors (4-tile radius), defense, nursery & survey buildings!
	var preview_center := ghost_rect.get_center()
	if b_data.service_radius > 0:
		_draw_service_road_coverage(preview_cell, b_data.footprint, b_data.service_radius)
	elif b_data.placement_mode == BuildingData.PlacementMode.NEAR_OR_ON_DEPOSIT and b_data.required_deposit_id != &"":
		_draw_extraction_radius_preview(preview_cell, b_data.footprint, b_data.required_deposit_id)
	elif b_data.id == &"fishery":
		_draw_extraction_radius_preview(preview_cell, b_data.footprint, &"fish")
	elif b_data.defense_radius > 0.0:
		var rad_px := b_data.defense_radius * ts
		draw_circle(preview_center, rad_px, Color(0.18, 0.78, 0.68, 0.13))
		draw_arc(preview_center, rad_px, 0.0, TAU, 56, Color(0.24, 0.90, 0.78, 0.78), 2.2, true)
	elif b_data.id == &"tree_nursery":
		var rad_px := float(SimulationEngine.NURSERY_RADIUS) * ts
		draw_circle(preview_center, rad_px, Color(0.32, 0.78, 0.34, 0.13))
		draw_arc(preview_center, rad_px, 0.0, TAU, 48, Color(0.42, 0.90, 0.40, 0.78), 2.2, true)
	elif b_data.placement_mode == BuildingData.PlacementMode.ADJACENT_TO_FOG and simulation.world_gen_config != null:
		var rad_px := simulation.world_gen_config.obelisk_reveal_radius * ts
		draw_arc(preview_center, rad_px, 0.0, TAU, 64, Color(0.98, 0.84, 0.32, 0.55), 2.0, true)

	# Highlight ALL veiled target sectors (North, South, East, West) when previewing a valid Survey Obelisk placement!
	if preview_valid and b_data.placement_mode == BuildingData.PlacementMode.ADJACENT_TO_FOG and simulation.sector_manager != null:
		var cells := b_data.get_occupied_cells(preview_cell)
		var target_secs := simulation.sector_manager.find_obelisk_target_sectors(
			cells,
			simulation.balance.obelisk_cardinal_reveal_radius,
			simulation.balance.obelisk_diagonal_reveal_radius
		)
		for target_sec in target_secs:
			var sec_rect := simulation.sector_manager.get_sector_world_rect(target_sec)
			draw_rect(sec_rect, Color(0.98, 0.84, 0.32, 0.15))
			draw_rect(sec_rect, Color(0.99, 0.86, 0.34, 0.92), false, 4.0)

	if not preview_valid and not preview_reason_fr.is_empty():
		_draw_preview_badge(Vector2(ghost_rect.get_center().x, ghost_rect.end.y + 20.0), preview_reason_fr, true)
	elif preview_valid and not preview_cost_fr.is_empty():
		_draw_preview_badge(Vector2(ghost_rect.get_center().x, ghost_rect.end.y + 20.0), preview_cost_fr, false)


func _draw_salvage_piles() -> void:
	if simulation == null or simulation.salvage_piles.is_empty():
		return
	var font := KemetTheme.get_body_font()
	for pid in simulation.salvage_piles:
		var pile: Dictionary = simulation.salvage_piles[pid]
		var cell: Vector2i = pile.get("cell", Vector2i(-1, -1))
		if not _vis_bounds.has_point(cell):
			continue
		var wp: Vector2 = pile.get("world_pos", simulation.grid.cell_to_world_center(cell))
		var items: Dictionary = pile.get("items", {})
		var total_qty := 0
		for k in items:
			total_qty += int(items[k])
		if total_qty <= 0:
			continue
		# Warm sandstone/wooden crate cluster for physical salvage
		draw_circle(wp + Vector2(0, 3), 13.0, Color(0.14, 0.10, 0.06, 0.35))
		draw_rect(Rect2(wp + Vector2(-11, -7), Vector2(12, 10)), Color(0.68, 0.46, 0.24, 0.96), true)
		draw_rect(Rect2(wp + Vector2(-11, -7), Vector2(12, 10)), Color(0.92, 0.76, 0.40, 0.95), false, 1.4)
		draw_rect(Rect2(wp + Vector2(0, -3), Vector2(11, 10)), Color(0.76, 0.56, 0.30, 0.96), true)
		draw_rect(Rect2(wp + Vector2(0, -3), Vector2(11, 10)), Color(0.94, 0.80, 0.44, 0.95), false, 1.4)
		draw_string(font, wp + Vector2(-14, -10), "%d (E)" % total_qty, HORIZONTAL_ALIGNMENT_CENTER, 28.0, 9, Color(1.0, 0.94, 0.76))


func _draw_player_interaction_hint() -> void:
	if not interaction_highlight_rect.has_area():
		return
	var highlight := interaction_highlight_rect.grow(-2.0)
	draw_rect(highlight, Color(0.94, 0.72, 0.32, 0.12))
	draw_rect(highlight, Color(0.96, 0.76, 0.34, 0.82), false, 2.0)
	if interaction_highlight_progress <= 0.0:
		return
	var bar_rect := Rect2(highlight.position + Vector2(6.0, highlight.size.y - 12.0), Vector2(highlight.size.x - 12.0, 5.0))
	draw_rect(bar_rect, Color(0.16, 0.10, 0.06, 0.9))
	draw_rect(Rect2(bar_rect.position, Vector2(bar_rect.size.x * interaction_highlight_progress, bar_rect.size.y)), Color(0.96, 0.73, 0.29))


func _draw_preview_badge(pos: Vector2, text: String, is_error: bool) -> void:
	if _ui_font == null:
		return
	var font_size := 14 if not is_error else 15
	var t_size := _ui_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var pad := Vector2(12.0, 6.0)
	var box := Rect2(pos - Vector2(t_size.x * 0.5 + pad.x, t_size.y * 0.5 + pad.y), t_size + pad * 2.0)
	draw_rect(Rect2(box.position + Vector2(2.5, 3.5), box.size), Color(0.08, 0.02, 0.02, 0.48))
	var bg_col := Color(0.24, 0.06, 0.05, 0.96) if is_error else Color(0.14, 0.11, 0.07, 0.94)
	var bd_col := Color(1.0, 0.44, 0.34) if is_error else Color(0.88, 0.74, 0.36)
	var txt_col := Color(1.0, 0.97, 0.94) if is_error else Color(0.96, 0.94, 0.82)
	draw_rect(box, bg_col)
	draw_rect(box, bd_col, false, 2.0)
	var text_pos := Vector2(box.position.x + pad.x, box.end.y - pad.y - 2.0)
	draw_string(_ui_font, text_pos + Vector2(1, 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.08, 0.02, 0.02, 0.85))
	draw_string(_ui_font, text_pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, txt_col)


func _draw_clay_ball(pos: Vector2, radius: float) -> void:
	draw_circle(pos + Vector2(1.5, 2.0), radius, Color(0.25, 0.12, 0.05, 0.35))
	draw_circle(pos, radius, Color(0.42, 0.18, 0.08))
	draw_circle(pos, radius * 0.82, Color(0.67, 0.33, 0.17))
	draw_circle(pos + Vector2(-radius * 0.28, -radius * 0.28), radius * 0.32, Color(0.88, 0.57, 0.36))


func _draw_water_jar(pos: Vector2, scale_f: float) -> void:
	var r := 6.8 * scale_f
	draw_circle(pos + Vector2(1.5, 2.0) * scale_f, r, Color(0.12, 0.22, 0.30, 0.35))
	draw_circle(pos, r, Color(0.09, 0.28, 0.44))
	draw_circle(pos, r * 0.84, Color(0.18, 0.58, 0.80))
	draw_circle(pos + Vector2(-r * 0.26, -r * 0.26), r * 0.36, Color(0.62, 0.90, 0.99))
	draw_circle(pos, r * 0.34, Color(0.84, 0.64, 0.42))
	draw_circle(pos, r * 0.19, Color(0.12, 0.40, 0.58))


func _draw_limestone_chunk(pos: Vector2, scale_f: float) -> void:
	var s := 7.0 * scale_f
	var shadow_poly := PackedVector2Array([
		pos + Vector2(-s * 0.85, -s * 0.2) + Vector2(1.6, 2.2),
		pos + Vector2(-s * 0.2, -s * 0.95) + Vector2(1.6, 2.2),
		pos + Vector2(s * 0.9, -s * 0.45) + Vector2(1.6, 2.2),
		pos + Vector2(s * 0.75, s * 0.75) + Vector2(1.6, 2.2),
		pos + Vector2(-s * 0.55, s * 0.85) + Vector2(1.6, 2.2),
	])
	draw_colored_polygon(shadow_poly, Color(0.28, 0.23, 0.16, 0.35))

	var body := PackedVector2Array([
		pos + Vector2(-s * 0.85, -s * 0.2),
		pos + Vector2(-s * 0.2, -s * 0.95),
		pos + Vector2(s * 0.9, -s * 0.45),
		pos + Vector2(s * 0.75, s * 0.75),
		pos + Vector2(-s * 0.55, s * 0.85),
	])
	draw_colored_polygon(body, Color(0.86, 0.82, 0.71))
	var hi := PackedVector2Array([
		pos + Vector2(-s * 0.65, -s * 0.15),
		pos + Vector2(-s * 0.15, -s * 0.75),
		pos + Vector2(s * 0.55, -s * 0.35),
		pos + Vector2(s * 0.1, s * 0.1),
	])
	draw_colored_polygon(hi, Color(0.98, 0.96, 0.89))
	draw_polyline(PackedVector2Array([body[0], body[1], body[2], body[3], body[4], body[0]]), Color(0.49, 0.44, 0.35), 1.4)


func _draw_cut_stone_block(pos: Vector2, w: float, h: float) -> void:
	var r := Rect2(pos - Vector2(w * 0.5, h * 0.5), Vector2(w, h))
	draw_rect(Rect2(r.position + Vector2(1.6, 2.2), r.size), Color(0.26, 0.20, 0.12, 0.36))
	draw_rect(r, Color(0.84, 0.79, 0.66))
	draw_rect(r.grow(-2.0), Color(0.97, 0.94, 0.84))
	draw_rect(Rect2(r.position + Vector2(2.0, 2.0), Vector2(r.size.x - 4.0, r.size.y * 0.36)), Color(1.0, 0.99, 0.94))
	draw_rect(r, Color(0.48, 0.42, 0.32), false, 1.5)


func _draw_brick_item(pos: Vector2, w: float, h: float) -> void:
	var r := Rect2(pos - Vector2(w * 0.5, h * 0.5), Vector2(w, h))
	draw_rect(Rect2(r.position + Vector2(1.5, 2.0), r.size), Color(0.26, 0.12, 0.05, 0.36))
	draw_rect(r, Color(0.79, 0.34, 0.19))
	draw_rect(Rect2(r.position + Vector2(1.5, 1.5), Vector2(r.size.x - 3.0, r.size.y * 0.42)), Color(0.93, 0.54, 0.34))
	draw_rect(r, Color(0.42, 0.16, 0.08), false, 1.4)


func _draw_reed_bundle(pos: Vector2, scale_f: float) -> void:
	var w := 14.0 * scale_f
	var h := 7.0 * scale_f
	var r := Rect2(pos - Vector2(w * 0.5, h * 0.5), Vector2(w, h))
	draw_rect(Rect2(r.position + Vector2(1.4, 1.8), r.size), Color(0.18, 0.24, 0.10, 0.34))
	draw_rect(r, Color(0.32, 0.64, 0.26))
	draw_line(Vector2(r.position.x, pos.y - 1.5 * scale_f), Vector2(r.end.x, pos.y - 1.5 * scale_f), Color(0.62, 0.86, 0.44), 1.6 * scale_f)
	draw_rect(Rect2(pos.x - 1.5 * scale_f, r.position.y - 0.5, 3.0 * scale_f, h + 1.0), Color(0.76, 0.58, 0.30))
	draw_rect(r, Color(0.18, 0.36, 0.13), false, 1.2)


func _draw_scroll(pos: Vector2, scale_f: float) -> void:
	var w := 15.0 * scale_f
	var h := 8.0 * scale_f
	var r := Rect2(pos - Vector2(w * 0.5, h * 0.5), Vector2(w, h))
	draw_rect(Rect2(r.position + Vector2(1.4, 1.8), r.size), Color(0.24, 0.16, 0.08, 0.34))
	draw_rect(r, Color(0.96, 0.89, 0.68))
	draw_rect(Rect2(r.position.x + 1.5, r.position.y + 1.2, r.size.x - 3.0, r.size.y * 0.38), Color(1.0, 0.97, 0.86))
	# Royal crimson ribbon around scroll center.
	draw_rect(Rect2(pos.x - 1.8 * scale_f, r.position.y, 3.6 * scale_f, h), Color(0.78, 0.22, 0.18))
	draw_rect(r, Color(0.55, 0.42, 0.20), false, 1.3)


func _draw_wheat_sheaf(pos: Vector2, scale_f: float) -> void:
	var w := 14.0 * scale_f
	var h := 7.5 * scale_f
	var r := Rect2(pos - Vector2(w * 0.5, h * 0.5), Vector2(w, h))
	draw_rect(Rect2(r.position + Vector2(1.4, 1.8), r.size), Color(0.26, 0.18, 0.06, 0.34))
	draw_rect(r, Color(0.92, 0.74, 0.22))
	draw_line(Vector2(r.position.x, pos.y - 1.5 * scale_f), Vector2(r.end.x, pos.y - 1.5 * scale_f), Color(1.0, 0.91, 0.48), 1.8 * scale_f)
	draw_rect(Rect2(pos.x - 1.5 * scale_f, r.position.y, 3.0 * scale_f, h), Color(0.68, 0.38, 0.16))
	draw_rect(r, Color(0.52, 0.38, 0.09), false, 1.2)


func _draw_ration_pack(pos: Vector2, scale_f: float) -> void:
	# Golden bread loaf + terracotta beer jug side-by-side!
	draw_circle(pos + Vector2(-3.0, 0.5) * scale_f + Vector2(1.4, 1.8), 5.0 * scale_f, Color(0.24, 0.14, 0.06, 0.34))
	draw_circle(pos + Vector2(-3.0, 0.5) * scale_f, 5.2 * scale_f, Color(0.52, 0.28, 0.10))
	draw_circle(pos + Vector2(-3.0, 0.5) * scale_f, 4.2 * scale_f, Color(0.90, 0.62, 0.24))
	draw_circle(pos + Vector2(-4.2, -0.8) * scale_f, 1.8 * scale_f, Color(1.0, 0.84, 0.46))

	var jug_p := pos + Vector2(4.2, 0.0) * scale_f
	draw_circle(jug_p, 4.4 * scale_f, Color(0.44, 0.20, 0.10))
	draw_circle(jug_p, 3.4 * scale_f, Color(0.76, 0.42, 0.20))
	draw_circle(jug_p, 1.5 * scale_f, Color(0.98, 0.85, 0.42))


func _draw_ore_chunk(pos: Vector2, scale_f: float, base_col: Color, vein_col: Color, border_col: Color) -> void:
	var s := 7.0 * scale_f
	var body := PackedVector2Array([
		pos + Vector2(-s * 0.85, -s * 0.15),
		pos + Vector2(-s * 0.25, -s * 0.92),
		pos + Vector2(s * 0.85, -s * 0.42),
		pos + Vector2(s * 0.75, s * 0.72),
		pos + Vector2(-s * 0.58, s * 0.82),
	])
	var sh := PackedVector2Array()
	for pt in body:
		sh.append(pt + Vector2(1.5, 2.0))
	draw_colored_polygon(sh, Color(0.22, 0.15, 0.08, 0.35))
	draw_colored_polygon(body, base_col)
	draw_circle(pos + Vector2(-s * 0.22, -s * 0.22), s * 0.32, vein_col)
	draw_circle(pos + Vector2(s * 0.28, s * 0.18), s * 0.24, vein_col)
	draw_polyline(PackedVector2Array([body[0], body[1], body[2], body[3], body[4], body[0]]), border_col, 1.4)


func _draw_ingot_item(pos: Vector2, w: float, h: float, base_col: Color, hi_col: Color, border_col: Color) -> void:
	var hw := w * 0.5
	var hh := h * 0.5
	var trap := PackedVector2Array([
		pos + Vector2(-hw * 0.78, -hh),
		pos + Vector2(hw * 0.78, -hh),
		pos + Vector2(hw, hh),
		pos + Vector2(-hw, hh),
	])
	var sh := PackedVector2Array()
	for pt in trap:
		sh.append(pt + Vector2(1.5, 2.0))
	draw_colored_polygon(sh, Color(0.22, 0.13, 0.06, 0.36))
	draw_colored_polygon(trap, base_col)
	var top := PackedVector2Array([
		pos + Vector2(-hw * 0.65, -hh + 1.5),
		pos + Vector2(hw * 0.65, -hh + 1.5),
		pos + Vector2(hw * 0.76, -hh * 0.05),
		pos + Vector2(-hw * 0.76, -hh * 0.05),
	])
	draw_colored_polygon(top, hi_col)
	draw_polyline(PackedVector2Array([trap[0], trap[1], trap[2], trap[3], trap[0]]), border_col, 1.4)


func _draw_mini_progress_bar(rect: Rect2, ratio: float, fill_color: Color) -> void:
	draw_rect(rect, Color(0.18, 0.12, 0.07, 0.82))
	var inner := rect.grow(-1.0)
	draw_rect(Rect2(inner.position, Vector2(inner.size.x * clampf(ratio, 0.0, 1.0), inner.size.y)), fill_color)


func _generate_sand_fog_texture(size: int) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var base := Color(0.84, 0.70, 0.45)
	var mist_hi := Color(0.96, 0.86, 0.62)
	var mist_lo := Color(0.74, 0.59, 0.35)

	for y in range(size):
		var v := float(y) / float(size)
		for x in range(size):
			var u := float(x) / float(size)
			var w1 := sin((u * 2.0 + v * 3.0) * TAU + cos(u * 2.0 * TAU) * 1.1)
			var w2 := cos((u * 4.0 - v * 2.0) * TAU) * 0.45
			var swirl := clampf((w1 + w2) * 0.45 + 0.5, 0.0, 1.0)
			var h := int((x * 1664525 + y * 1013904223) ^ (x * 2246822519))
			var grain := (float(h & 255) / 255.0 - 0.5) * 0.04
			var col := mist_lo.lerp(mist_hi, swirl)
			col = base.lerp(col, 0.72)
			col.r = clampf(col.r + grain, 0.0, 1.0)
			col.g = clampf(col.g + grain, 0.0, 1.0)
			col.b = clampf(col.b + grain, 0.0, 1.0)
			col.a = 0.88
			img.set_pixel(x, y, col)

	return ImageTexture.create_from_image(img)


func _draw_info_overlay() -> void:
	if active_info_overlay == InfoOverlay.NONE or simulation == null:
		return
	var grid := simulation.grid
	var ts := float(WorldGrid.TILE_SIZE)

	match active_info_overlay:
		InfoOverlay.GOODS_FLOW:
			for w_id in simulation.workers:
				var w: WorkerAgent = simulation.workers[w_id]
				if w.is_builder() or not w.is_carrying_to_target():
					continue
				var home_b: BuildingInstance = simulation.buildings.get(w.home_building_id, null)
				var tgt_b: BuildingInstance = simulation.buildings.get(w.target_building_id, null)
				if home_b != null and tgt_b != null:
					var item_d := simulation.registry.get_item(w.carried_resource_id)
					var col := item_d.primary_color if item_d != null else Color(0.95, 0.80, 0.30)
					col.a = 0.65
					draw_line(home_b.get_world_center(), tgt_b.get_world_center(), col, 3.0)

		InfoOverlay.TRAFFIC_DENSITY:
			if simulation.stats != null:
				var vis_roads := grid.get_roads_in_rect(_vis_bounds)
				for c in vis_roads:
					var density := float(simulation.stats.road_traffic.get(c, 0.0))
					if density <= 0.05:
						continue
					var t := clampf(density / 8.0, 0.0, 1.0)
					var col := Color(0.25, 0.85, 0.45, 0.42).lerp(Color(0.96, 0.25, 0.18, 0.68), t)
					draw_rect(Rect2(grid.cell_to_world_origin(c), Vector2(ts, ts)), col, true)

		InfoOverlay.UNDER_SUPPLIED:
			for b_id in simulation.buildings:
				var b: BuildingInstance = simulation.buildings[b_id]
				if b.status_flag == BuildingInstance.StatusFlag.MISSING_INPUTS or b.status_flag == BuildingInstance.StatusFlag.NO_ROAD:
					draw_rect(b.get_world_rect().grow(3.0), Color(0.95, 0.30, 0.22, 0.45), true)
					draw_rect(b.get_world_rect().grow(3.0), Color(1.0, 0.45, 0.30, 0.95), false, 3.0)

		InfoOverlay.SATURATED:
			for b_id in simulation.buildings:
				var b: BuildingInstance = simulation.buildings[b_id]
				if b.status_flag == BuildingInstance.StatusFlag.OUTPUT_FULL or b.status_flag == BuildingInstance.StatusFlag.NO_ROUTE_TARGET:
					draw_rect(b.get_world_rect().grow(3.0), Color(0.98, 0.72, 0.18, 0.45), true)
					draw_rect(b.get_world_rect().grow(3.0), Color(1.0, 0.84, 0.28, 0.95), false, 3.0)

		InfoOverlay.STORAGE_ZONES:
			for b_id in simulation.buildings:
				var b: BuildingInstance = simulation.buildings[b_id]
				if b.data.category == BuildingData.Category.STORAGE:
					var c := b.get_world_center()
					draw_circle(c, ts * 4.5, Color(0.18, 0.66, 0.82, 0.16))
					draw_arc(c, ts * 4.5, 0.0, TAU, 36, Color(0.32, 0.84, 0.96, 0.65), 2.0)

		InfoOverlay.LOGISTICS_NETWORK:
			for r_id in simulation.logistics_routes:
				var r: Variant = simulation.logistics_routes[r_id]
				if not r.enabled:
					continue
				var orig_b: BuildingInstance = simulation.buildings.get(r.origin_id, null)
				var dst_b: BuildingInstance = simulation.buildings.get(r.destination_id, null)
				if orig_b != null and dst_b != null:
					draw_line(orig_b.get_world_center(), dst_b.get_world_center(), Color(0.98, 0.82, 0.30, 0.85), 3.5)
					draw_circle(dst_b.get_world_center(), 8.0, Color(0.98, 0.82, 0.30, 0.92))

		InfoOverlay.FERTILITY:
			for y in range(_vis_bounds.position.y, _vis_bounds.end.y):
				for x in range(_vis_bounds.position.x, _vis_bounds.end.x):
					var cell := Vector2i(x, y)
					if grid.is_water(cell) or not _is_cell_revealed_for_draw(cell):
						continue
					var near_w := false
					for dy in range(-3, 4):
						for dx in range(-3, 4):
							if absi(dx) + absi(dy) <= 3 and grid.is_water(cell + Vector2i(dx, dy)):
								near_w = true
								break
						if near_w:
							break
					if near_w:
						draw_rect(Rect2(grid.cell_to_world_origin(cell), Vector2(ts, ts)), Color(0.32, 0.78, 0.30, 0.28), true)

		InfoOverlay.NATURAL_RESOURCES:
			var vis_deps := grid.get_deposits_in_rect(_vis_bounds)
			for cell in vis_deps:
				if not _is_cell_revealed_for_draw(cell):
					continue
				var item_d := simulation.registry.get_item(grid.get_deposit(cell))
				var col := item_d.primary_color if item_d != null else Color.WHITE
				col.a = 0.48
				draw_rect(Rect2(grid.cell_to_world_origin(cell), Vector2(ts, ts)), col, true)

		InfoOverlay.DEFENSE_COVERAGE:
			for b_id in simulation.buildings:
				var b: BuildingInstance = simulation.buildings[b_id]
				if b.is_under_construction or b.is_paused or b.data.category != BuildingData.Category.DEFENSE:
					continue
				var rad_px := b.data.defense_radius * ts
				if rad_px > 0.0:
					var c := b.get_world_center()
					draw_circle(c, rad_px, Color(0.18, 0.78, 0.68, 0.14))
					draw_arc(c, rad_px, 0.0, TAU, 48, Color(0.26, 0.90, 0.78, 0.72), 2.0)
			if simulation.threats != null:
				for cid in simulation.threats.bandit_camps:
					var camp: Dictionary = simulation.threats.bandit_camps[cid]
					if not bool(camp["discovered"]) or bool(camp["neutralized"]):
						continue
					var cp: Vector2 = camp["world_pos"]
					draw_circle(cp, 10.0 * ts, Color(0.92, 0.24, 0.18, 0.16))
					draw_arc(cp, 10.0 * ts, 0.0, TAU, 36, Color(0.96, 0.34, 0.26, 0.80), 2.2)

		InfoOverlay.RIVER_ROUTES:
			if simulation.river_logistics != null:
				for rid in simulation.river_logistics.routes:
					var r: Dictionary = simulation.river_logistics.routes[rid]
					var ob: BuildingInstance = simulation.buildings.get(int(r["origin_port_id"]), null)
					var db: BuildingInstance = simulation.buildings.get(int(r["dest_port_id"]), null)
					if ob != null and db != null:
						var p1 := ob.get_world_center()
						var p2 := db.get_world_center()
						draw_line(p1, p2, Color(0.24, 0.86, 0.96, 0.85), 3.0)
						draw_circle(p1, 8.0, KemetTheme.GOLD_BRIGHT)
						draw_circle(p2, 8.0, Color(0.24, 0.86, 0.96, 0.95))


func _draw_bandits_and_expeditions() -> void:
	if simulation == null or simulation.threats == null:
		return
	var font := KemetTheme.get_body_font()
	for cid in simulation.threats.bandit_camps:
		var camp: Dictionary = simulation.threats.bandit_camps[cid]
		if not bool(camp["discovered"]) or bool(camp["neutralized"]):
			continue
		var c: Vector2i = camp["cell"]
		if not _vis_bounds.grow(2).has_point(c):
			continue
		var wp: Vector2 = camp["world_pos"]
		var camp_sz := Vector2(WorldGrid.TILE_SIZE * 2, WorldGrid.TILE_SIZE * 2)
		var camp_rect := Rect2(wp - camp_sz * 0.5, camp_sz)
		draw_texture_rect(BANDIT_CAMP, Rect2(camp_rect.position + Vector2(4.0, 6.0), camp_sz), false, Color(0.20, 0.11, 0.05, 0.28))
		draw_texture_rect(BANDIT_CAMP, camp_rect, false)
		draw_string_outline(font, wp + Vector2(-64, -66), "Camp de bandits", HORIZONTAL_ALIGNMENT_CENTER, 128, 12, 3, Color("451910"))
		draw_string(font, wp + Vector2(-64, -66), "Camp de bandits", HORIZONTAL_ALIGNMENT_CENTER, 128, 12, Color("ffe4ad"))

	for rid in simulation.threats.bandit_raiders:
		var r: Dictionary = simulation.threats.bandit_raiders[rid]
		var rp: Vector2 = r["world_pos"]
		if not _vis_bounds.has_point(simulation.grid.world_to_cell(rp)):
			continue
		var destination: Vector2 = r["target_pos"]
		if r["state"] == "retreating":
			var home: Dictionary = simulation.threats.bandit_camps.get(r["camp_id"], {})
			destination = home.get("world_pos", rp)
		var heading := rp.direction_to(destination)
		var frame := (int(simulation.sim_time * 8.0) + int(rid)) % 4
		var size := RAIDER_WALK.get_size() * 0.5
		var region := Rect2(Vector2(frame % 2, frame >> 1) * size, size)
		draw_circle(rp, 13.0, Color(0.32, 0.05, 0.02, 0.32))
		draw_arc(rp, 13.0, 0.0, TAU, 24, Color("cf3423"), 1.5, true)
		draw_set_transform(rp, heading.angle() - PI * 0.5, Vector2.ONE)
		draw_texture_rect_region(RAIDER_WALK, Rect2(-20, -18, 40, 40), region)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	for eid in simulation.threats.expeditions:
		var ex: Dictionary = simulation.threats.expeditions[eid]
		var ep: Vector2 = ex["world_pos"]
		if not _vis_bounds.has_point(simulation.grid.world_to_cell(ep)):
			continue
		var dest: Vector2 = ex.get("target_pos", ep)
		var camp_d: Dictionary = simulation.threats.bandit_camps.get(ex.get("target_camp_id", -1), {})
		if not camp_d.is_empty():
			dest = camp_d.get("world_pos", dest)
		var heading := ep.direction_to(dest)
		if heading.length_squared() < 0.001:
			heading = Vector2.DOWN
		var frame := (int(simulation.sim_time * 8.0) + int(eid)) % 4
		var gsize := GUARD_WALK.get_size() * 0.5
		var gregion := Rect2(Vector2(frame % 2, frame >> 1) * gsize, gsize)
		draw_circle(ep, 13.5, Color(0.08, 0.24, 0.42, 0.34))
		draw_arc(ep, 13.5, 0.0, TAU, 24, KemetTheme.GOLD_BRIGHT, 1.8, true)
		draw_set_transform(ep, heading.angle() - PI * 0.5, Vector2.ONE)
		draw_texture_rect_region(GUARD_WALK, Rect2(-21, -19, 42, 42), gregion)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Phase 4 Exploration POIs (ruins, tombs, forgotten temples, oases)
	if simulation.exploration_pois != null:
		for pid in simulation.exploration_pois.pois:
			var p: Dictionary = simulation.exploration_pois.pois[pid]
			if not bool(p["discovered"]):
				continue
			var c: Vector2i = p["cell"]
			if not _vis_bounds.has_point(c):
				continue
			var wp: Vector2 = p["world_pos"]
			var done := bool(p["excavated"])
			var kind := StringName(p["kind"])
			var tex: Texture2D = POI_SPRITES.get(kind, null)
			if tex != null:
				var spr_size := Vector2(114.0, 114.0)
				var spr_rect := Rect2(wp - spr_size * 0.5, spr_size)
				draw_texture_rect(tex, Rect2(spr_rect.position + Vector2(3.0, 5.0), spr_size), false, Color(0.20, 0.11, 0.05, 0.24))
				var tint := Color(0.76, 0.74, 0.70, 0.84) if done else Color.WHITE
				draw_texture_rect(tex, spr_rect, false, tint)
			else:
				var fill_c := Color(0.45, 0.45, 0.48, 0.65) if done else Color(0.18, 0.54, 0.64, 0.92)
				draw_rect(Rect2(wp + Vector2(-12, -12), Vector2(24, 24)), fill_c, true)
			var def_name := str(simulation.exploration_pois.POI_DEFS.get(kind, {}).get("name_fr", "Vestige"))
			if not done:
				var label_txt := "%s (E)" % def_name
				var txt_w := maxf(88.0, float(label_txt.length()) * 5.6 + 14.0)
				var pill := Rect2(wp.x - txt_w * 0.5, wp.y - 72.0, txt_w, 17.0)
				draw_rect(pill, Color(0.055, 0.135, 0.220, 0.88), true)
				draw_rect(pill, KemetTheme.GOLD_BASE, false, 1.2)
				draw_string(font, Vector2(pill.position.x, pill.position.y + 12.5), label_txt, HORIZONTAL_ALIGNMENT_CENTER, txt_w, 10, KemetTheme.GOLD_BRIGHT)
			else:
				var cd_txt := ExplorationPoiSystem.format_cooldown_mmss(float(p.get("respawn_remaining", 0.0)))
				var label_txt := "%s · %s" % [def_name, cd_txt]
				var txt_w := maxf(96.0, float(label_txt.length()) * 5.4 + 14.0)
				var pill := Rect2(wp.x - txt_w * 0.5, wp.y - 72.0, txt_w, 17.0)
				draw_rect(pill, Color(0.06, 0.11, 0.17, 0.78), true)
				draw_rect(pill, Color(0.62, 0.56, 0.42, 0.72), false, 1.0)
				draw_string(font, Vector2(pill.position.x, pill.position.y + 12.5), label_txt, HORIZONTAL_ALIGNMENT_CENTER, txt_w, 10, Color(0.84, 0.80, 0.70, 0.92))

	# Phase 7 Nile River Boats
	if simulation.river_logistics != null:
		for bid in simulation.river_logistics.boats:
			var boat: Dictionary = simulation.river_logistics.boats[bid]
			var bp: Vector2 = boat["world_pos"]
			if not _vis_bounds.has_point(simulation.grid.world_to_cell(bp)):
				continue
			var kind := StringName(boat["kind"])
			if not AssetLibrary.BOAT_SPRITES.has(kind):
				kind = &"skiff"
			var sprite: Texture2D = AssetLibrary.BOAT_SPRITES[kind]
			var extent := sprite.get_size() * (float(BOAT_LENGTHS[kind]) / sprite.get_height())
			var facing: Vector2 = boat.get("facing", Vector2.UP)
			var b_state: int = int(boat.get("state", 0))
			if b_state == RiverLogisticsSystem.BoatState.SAILING_TO_DEST or b_state == RiverLogisticsSystem.BoatState.SAILING_TO_ORIGIN:
				var back := -facing.normalized()
				var side := Vector2(-back.y, back.x)
				var stern := bp + back * (extent.y * 0.42)
				var wobble := sin(_visual_time * 5.5 + float(bid) * 1.3) * 1.8
				var wake_len := extent.y * 0.85
				var spread := extent.x * 0.48
				draw_line(stern + side * 2.5, stern + back * wake_len + side * (spread + wobble), Color(0.90, 0.98, 1.0, 0.38), 2.0, true)
				draw_line(stern - side * 2.5, stern + back * wake_len - side * (spread - wobble), Color(0.90, 0.98, 1.0, 0.38), 2.0, true)
				draw_line(stern, stern + back * (wake_len * 0.65), Color(0.94, 0.99, 1.0, 0.24), 2.6, true)
			draw_set_transform(bp, Vector2.UP.angle_to(facing), Vector2.ONE)
			draw_texture_rect(sprite, Rect2(-extent * 0.5, extent), false)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		# Automatic cross-Nile construction supply ferries (skiffs founding opposite-bank River Ports)
		var f_sprite: Texture2D = AssetLibrary.BOAT_SPRITES[&"skiff"]
		var f_extent := f_sprite.get_size() * (float(BOAT_LENGTHS[&"skiff"]) / f_sprite.get_height())
		for ferry in simulation.river_logistics.supply_ferries:
			var fp: Vector2 = ferry["world_pos"]
			if not _vis_bounds.has_point(simulation.grid.world_to_cell(fp)):
				continue
			var f_face: Vector2 = ferry.get("facing", Vector2.LEFT)
			var f_back := -f_face.normalized()
			var f_side := Vector2(-f_back.y, f_back.x)
			var f_stern := fp + f_back * (f_extent.y * 0.42)
			draw_line(f_stern + f_side * 2.5, f_stern + f_back * (f_extent.y * 0.80) + f_side * (f_extent.x * 0.45), Color(0.90, 0.98, 1.0, 0.42), 2.0, true)
			draw_line(f_stern - f_side * 2.5, f_stern + f_back * (f_extent.y * 0.80) - f_side * (f_extent.x * 0.45), Color(0.90, 0.98, 1.0, 0.42), 2.0, true)
			draw_set_transform(fp, Vector2.UP.angle_to(f_face), Vector2.ONE)
			draw_texture_rect(f_sprite, Rect2(-f_extent * 0.5, f_extent), false)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


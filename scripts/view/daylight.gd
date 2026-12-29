extends CanvasLayer

const FIRES := preload("res://assets/vfx/night_fires.png")
enum Fire { LOGS, BOWL, TORCH, ROYAL }
# Individual painted bounds in the atlas, excluding adjacent flames.
const REGIONS := [Rect2(116, 14, 410, 535), Rect2(720, 0, 410, 565),
	Rect2(190, 596, 260, 624), Rect2(681, 570, 470, 660)]
var props := Node2D.new()
var sources: Array[Rect2] = []
var destinations: Array[Rect2] = []

# Draw after the player and before the interface. Light positions follow the camera.
var grade := ColorRect.new()
var lamps := Node2D.new()
var glow := GradientTexture2D.new()
var spill_texture := GradientTexture2D.new()
var strength := 0.0


func _ready() -> void:
	layer = 1
	grade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grade.material = ShaderMaterial.new()
	grade.material.shader = preload("res://scripts/view/daylight.gdshader")
	var clouds := NoiseTexture2D.new()
	var noise := FastNoiseLite.new()
	noise.frequency = 0.012
	noise.fractal_octaves = 3
	clouds.noise = noise
	clouds.seamless = true
	grade.material.set_shader_parameter("clouds", clouds)
	add_child(grade)
	grade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.025, 0.06, 0.15, 0.36, 0.68, 1.0])
	ramp.colors = PackedColorArray([
		Color("fffce0"), Color("ffdc87"), Color("ff963fba"), Color("ff8c345e"),
		Color("ff923428"), Color("ff84200b"), Color("ff820000")
	])
	glow.width = 256
	glow.height = 256
	glow.gradient = ramp
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(0.5, 0.5)
	glow.fill_to = Vector2(1.0, 0.5)
	spill_texture.fill = glow.fill
	spill_texture.fill_from = glow.fill_from
	spill_texture.fill_to = glow.fill_to
	spill_texture.gradient = Gradient.new()
	spill_texture.gradient.colors = PackedColorArray([Color("ff932e"), Color("ff932e00")])
	lamps.material = CanvasItemMaterial.new()
	lamps.material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	# Follow the final camera transform, including pans applied after _process.
	var fire_layer := CanvasLayer.new()
	fire_layer.layer = 2
	fire_layer.follow_viewport_enabled = true
	add_child(fire_layer)
	fire_layer.add_child(lamps)
	lamps.draw.connect(_draw_lamps)
	# Normal alpha keeps the dark bronze and blue enamel intact above the additive halos.
	fire_layer.add_child(props)
	props.material = ShaderMaterial.new()
	props.material.shader = preload("res://scripts/view/flames.gdshader")
	props.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	props.draw.connect(_draw_props)


func _process(_delta: float) -> void:
	var sim: SimulationEngine = get_parent().simulation
	if sim == null:
		hide()
		return
	var hour := fposmod(sim.calendar_days(), 1.0) * 24.0
	var altitude := sim.solar_altitude()
	strength = sim.night_strength()
	var twilight := 1.0 - smoothstep(0.0, 0.55, absf(altitude - 0.09))
	if hour >= 12.0:
		twilight = 4.0 * strength * (1.0 - strength)
	visible = strength + twilight > 0.001
	lamps.visible = strength > 0.001
	props.visible = lamps.visible
	if not visible:
		return
	grade.material.set_shader_parameter("night", strength)
	grade.material.set_shader_parameter("gold", twilight)
	grade.material.set_shader_parameter("evening", hour > 12.0)
	var camera := get_viewport().canvas_transform.affine_inverse()
	grade.material.set_shader_parameter("origin", camera.origin + Vector2(sim.sim_time * 7.0, 0))
	grade.material.set_shader_parameter("span", camera.get_scale() * get_viewport().get_visible_rect().size)
	if lamps.visible:
		props.material.set_shader_parameter("seconds", fposmod(sim.sim_time, TAU * 10.0))
		lamps.queue_redraw()
		props.queue_redraw()


func _draw_lamps() -> void:
	sources.clear()
	destinations.clear()
	var world := get_parent()
	var sim: SimulationEngine = world.simulation
	if sim == null:
		return
	var bounds: Rect2i = world._vis_bounds
	for b: BuildingInstance in sim.buildings.values():
		if not bounds.intersects(Rect2i(b.origin, b.data.footprint)):
			continue
		if b.is_paused or b.data.category == BuildingData.Category.EXPLORATION:
			continue
		var rect := b.get_world_rect()
		var door := rect.get_center() + Vector2(0, rect.size.y * 0.34)
		var phase := sim.sim_time * 4.2 + b.id * 2.4
		var flicker := 0.94 + 0.04 * sin(phase) + 0.02 * sin(phase * 2.37)
		if not b.is_under_construction:
			# Broad reflected firelight reveals brickwork behind the point flame.
			var radius := rect.size.x * 0.64
			var spill := Rect2(rect.get_center() - Vector2.ONE * radius, Vector2.ONE * radius * 2)
			lamps.draw_texture_rect(spill_texture, spill, false, Color(1, 1, 1, strength * 0.19))
		if b.data.category == BuildingData.Category.MONUMENT:
			for side in [-1, 1]:
				_fire(door + Vector2(rect.size.x * 0.28 * side, 0), Fire.ROYAL, 29, 94, flicker)
			if b.is_monument_complete():
				_light(rect.get_center(), clampf(rect.size.x * 0.62, 70.0, 175.0), flicker * 0.46)
		elif b.is_under_construction:
			_fire(door, Fire.LOGS, 17, 42, flicker * 0.72)
		elif b.data.id == &"worker_hut":
			# The fire ring is in the northeast courtyard of the painted hut.
			door = rect.get_center() + (rect.size + Vector2(12, 12)) * Vector2(0.285, -0.17) - Vector2(0, 5)
			_fire(door, Fire.LOGS, 22, 86, flicker)
		elif b.data.id == &"artisan_house":
			# Warm inhabited courtyard lamp + soft candlelit interior glow.
			door = rect.get_center() + Vector2(rect.size.x * 0.22, rect.size.y * 0.26)
			_fire(door, Fire.BOWL, 20, 92, flicker)
			_light(rect.get_center() + Vector2(-rect.size.x * 0.14, -rect.size.y * 0.12), 48.0, flicker * 0.52)
			_light(rect.get_center() + Vector2(rect.size.x * 0.14, -rect.size.y * 0.10), 42.0, flicker * 0.44)
		elif b.data.id in [&"bazaar", &"shrine_maat"]:
			# Twin welcoming lanterns flanking civic plazas and sanctuaries.
			for side in [-1, 1]:
				_fire(door + Vector2(rect.size.x * 0.26 * side, -2.0), Fire.BOWL, 22, 96, flicker)
			_light(rect.get_center(), rect.size.x * 0.56, flicker * 0.36)
		elif b.data.id == &"city_well":
			_fire(rect.get_center() + Vector2(rect.size.x * 0.22, rect.size.y * 0.22), Fire.BOWL, 18, 72, flicker)
		else:
			door.x += rect.size.x * 0.18
			_fire(door, Fire.BOWL, 20, clampf(rect.size.x * 0.72, 54.0, 114.0), flicker)
			if b.is_working and b.data.category == BuildingData.Category.PRODUCTION:
				_light(rect.get_center() - rect.size * 0.16, 54.0, flicker * 0.83)
		if b.data.category != BuildingData.Category.MONUMENT:
			for i in 3:
				var age := fposmod(phase * 0.17 + i * 0.33, 1.0)
				var spark := door + Vector2(sin(phase + i) * 4.0, -22.0) * age
				lamps.draw_circle(spark, 1.2 - age * 0.6, Color(1, 0.56, 0.16, strength * (1.0 - age)))
	_draw_nile_fireflies(sim, bounds)
	if world.player_world_pos != Vector2.ZERO:
		_fire(world.player_world_pos + Vector2(13, -2), Fire.TORCH, 19, 82, 0.88 + 0.06 * sin(sim.sim_time * 7.0))


func _draw_nile_fireflies(sim: SimulationEngine, bounds: Rect2i) -> void:
	if strength < 0.08 or sim.grid == null:
		return
	var t := sim.sim_time
	var fly_alpha := smoothstep(0.08, 0.55, strength)
	var drawn := 0
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var c := Vector2i(x, y)
			var h := hash(c)
			if (h & 7) != 0:
				continue
			if not sim.grid.is_water(c):
				continue
			if sim.sector_manager != null and not sim.sector_manager.is_cell_discovered(c):
				continue
			# Spawn fireflies only along Nile riverbanks (water cell touching land).
			var land_dir := Vector2.ZERO
			for dir: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
				var nb := c + dir
				if sim.grid.is_in_bounds(nb) and not sim.grid.is_water(nb):
					land_dir = Vector2(dir)
					break
			if land_dir == Vector2.ZERO:
				continue
			var base := sim.grid.cell_to_world_center(c) + land_dir * float(WorldGrid.TILE_SIZE) * 0.58
			var seed_f := float(h & 255) * 0.061
			var drift := Vector2(sin(t * 0.72 + seed_f) * 14.0, cos(t * 0.58 + seed_f * 1.3) * 11.0)
			var pos := base + drift
			var pulse := 0.25 + 0.75 * pow(0.5 + 0.5 * sin(t * 2.1 + seed_f * 2.4), 2.0)
			var a := fly_alpha * pulse
			lamps.draw_circle(pos, 5.2, Color(0.95, 0.86, 0.36, a * 0.22))
			lamps.draw_circle(pos, 1.8, Color(1.0, 0.96, 0.68, a * 0.88))
			drawn += 1
			if drawn >= 28:
				return


func _fire(pos: Vector2, kind: Fire, height: float, radius: float, intensity: float) -> void:
	_light(pos, radius, intensity)
	var source: Rect2 = REGIONS[kind]
	var size := source.size * (height / source.size.y)
	sources.append(source)
	destinations.append(Rect2(pos - size * Vector2(0.5, 0.34), size))


func _draw_props() -> void:
	for i in sources.size():
		# Encode a stable phase per world anchor, independent of visibility order.
		var anchor := destinations[i].position
		var phase := fposmod(anchor.dot(Vector2(0.017, 0.031)), 1.0)
		var tint := Color(phase, 1, 1, smoothstep(0.0, 0.85, strength))
		props.draw_texture_rect_region(FIRES, destinations[i], sources[i], tint)


func _light(pos: Vector2, radius: float, intensity: float) -> void:
	var extent := Vector2.ONE * radius
	lamps.draw_texture_rect(glow, Rect2(pos - extent, extent * 2.0), false, Color(1, 1, 1, strength * intensity))

class_name Minimap
extends PanelContainer

## Interactive bottom-left minimap.
## Static layers (terrain, fog, deposits, roads, buildings, compass hints) are rebuilt only when
## the simulation emits `map_changed`; the camera frame is redrawn whenever the camera moves.

signal camera_focus_requested(world_pos: Vector2)
signal collapsed_changed(collapsed: bool)
signal player_recenter_requested()

const CELL_PX := 3.0

const COLOR_PANEL_BG: Color = Color(0.063, 0.173, 0.271, 0.96)
const COLOR_PANEL_BORDER: Color = Color(0.824, 0.635, 0.275, 1.0)
const COLOR_TITLE: Color = Color(0.988, 0.953, 0.871, 1.0)
const COLOR_MAP_BORDER: Color = Color(0.043, 0.114, 0.180, 0.96)

const COLOR_SAND: Color = Color(0.93, 0.78, 0.50)
const COLOR_SAND_ALT: Color = Color(0.90, 0.74, 0.46)
const COLOR_FERTILE: Color = Color(0.42, 0.46, 0.24)
const COLOR_FERTILE_ALT: Color = Color(0.38, 0.42, 0.22)
const COLOR_DUNE: Color = Color(0.85, 0.64, 0.32)
const COLOR_DUNE_ALT: Color = Color(0.81, 0.59, 0.29)
const COLOR_ROCK: Color = Color(0.54, 0.30, 0.19)
const COLOR_ROCK_ALT: Color = Color(0.49, 0.27, 0.17)
const COLOR_RUINS: Color = Color(0.75, 0.70, 0.60)
const COLOR_BANDIT_CAMP: Color = Color(0.88, 0.20, 0.16)
const COLOR_BOAT: Color = Color(0.98, 0.96, 0.88)
const COLOR_FOG: Color = Color(0.32, 0.36, 0.42)
const COLOR_FOG_ALT: Color = Color(0.28, 0.32, 0.38)
const COLOR_NILE: Color = Color(0.114, 0.714, 0.788)
const COLOR_NILE_FOG: Color = Color(0.14, 0.34, 0.44)

const COLOR_SECTOR_LINE: Color = Color(0.22, 0.32, 0.42, 0.40)
const COLOR_SECTOR_LINE_FOG: Color = Color(0.12, 0.20, 0.28, 0.65)

const COLOR_ROAD_DIRT: Color = Color(0.62, 0.42, 0.22)
const COLOR_ROAD_PAVED: Color = Color(0.92, 0.87, 0.76)
const COLOR_ROAD_ROYAL: Color = Color(0.96, 0.78, 0.32)

const COLOR_BUILDING_OUTLINE: Color = Color(0.07, 0.14, 0.22, 0.95)
const CATEGORY_COLORS: Dictionary = {
	BuildingData.Category.EXTRACTION: Color(0.82, 0.48, 0.24),
	BuildingData.Category.PRODUCTION: Color(0.80, 0.33, 0.20),
	BuildingData.Category.STORAGE: Color(0.15, 0.56, 0.72),
	BuildingData.Category.MONUMENT: Color(0.99, 0.95, 0.85),
	BuildingData.Category.EXPLORATION: Color(0.96, 0.78, 0.32),
	BuildingData.Category.HOUSING: Color(0.90, 0.62, 0.34),
}
const COLOR_MONUMENT_BORDER: Color = Color(0.95, 0.78, 0.36)

const COLOR_CAMERA_FRAME: Color = Color(0.99, 0.95, 0.86, 0.96)
const COLOR_CAMERA_FRAME_SHADOW: Color = Color(0.04, 0.10, 0.16, 0.65)

const TOOLTIP_HINT_FR: String = "Clic gauche pour viser · Glisser avec le bouton droit pour explorer"

signal calendar_requested()

const CENTER := Vector2(115, 124)
const TRACK := 109.0
const SEASONS := ["Montée", "Crue", "Décrue", "Sèche"]
@onready var _calendar: Button = %Calendar
var _last_minute := -1
var _last_season := -1
var _last_event := -1
@onready var _recenter_button: Button = %CameraRecenterButton
@onready var _collapse_button: Button = %CollapseButton
@onready var _map_view: Control = %MapView
@onready var _map_layer: Control = %MapLayer
@onready var _camera_frame: Control = %CameraFrame

var _simulation: SimulationEngine = null
var _camera: Camera2D = null

var _collapsed: bool = false
var _dial_open := 1.0
var _dirty: bool = true
var _full_terrain_dirty: bool = true
var _dirty_terrain_rect: Rect2i = Rect2i()
var _rebuild_cooldown: float = 0.0
var _dragging: bool = false
var _is_drag_motion: bool = false

var _map_image: Image = null
var _map_texture: ImageTexture = null
var _bounds: Rect2i = Rect2i(0, 0, 1, 1)
var _panning := false
var _last_camera_rect: Rect2 = Rect2()
var _player_world_pos: Vector2 = Vector2(-99999.0, -99999.0)


func set_player_world_pos(world_pos: Vector2) -> void:
	if _player_world_pos != world_pos:
		_player_world_pos = world_pos
		if _camera_frame != null:
			follow_player()
			_camera_frame.queue_redraw()


func follow_player() -> void:
	_panning = false
	if _player_world_pos.x > -90000.0:
		_center_layers(world_to_map(_player_world_pos))


func _center_layers(point: Vector2) -> void:
	_map_layer.position = _map_view.size * 0.5 - point
	_camera_frame.position = _map_layer.position

# Cached vector data for the static layer (rebuilt only when dirty).
var _road_segments: Dictionary = {} # StringName -> PackedVector2Array
var _road_dots: Dictionary = {} # StringName -> Array[Rect2]
var _building_blocks: Array[Dictionary] = []
var _hint_markers: Array[Dictionary] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = KemetTheme.get_theme()
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_calendar.focus_mode = Control.FOCUS_NONE
	_calendar.add_theme_font_size_override("font_size", 12)
	_calendar.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT)
	_calendar.add_theme_stylebox_override("normal", KemetTheme.hud_box("lapis", 8, 3))
	_calendar.add_theme_stylebox_override("hover", KemetTheme.hud_box("bright", 8, 3))
	_calendar.pressed.connect(func() -> void: calendar_requested.emit())
	KemetTheme.style_hud_icon(_collapse_button, KemetTheme.UNFOLD_ICON)
	_collapse_button.pressed.connect(toggle_collapsed)
	KemetTheme.style_hud_icon(_recenter_button, preload("res://assets/ui/hud_controls/compass.svg"))
	_recenter_button.tooltip_text = "Recentrer sur le personnage"
	_recenter_button.pressed.connect(func() -> void: player_recenter_requested.emit())

	_map_view.mouse_filter = Control.MOUSE_FILTER_STOP
	_map_view.clip_contents = true
	_map_view.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_map_view.tooltip_text = TOOLTIP_HINT_FR
	_map_view.gui_input.connect(_on_map_view_gui_input)

	_map_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_map_layer.draw.connect(_draw_map_layer)

	_camera_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_camera_frame.draw.connect(_draw_camera_frame)

	var sm := get_node_or_null("/root/SettingsManager")
	var start_collapsed := false
	if sm != null and "minimap_collapsed" in sm:
		start_collapsed = bool(sm.minimap_collapsed)
	_apply_collapsed(start_collapsed, false)


func bind(simulation: SimulationEngine, camera: Camera2D) -> void:
	if _simulation != null and _simulation.map_changed.is_connected(mark_dirty):
		_simulation.map_changed.disconnect(mark_dirty)
	_simulation = simulation
	_camera = camera
	if _simulation != null:
		_simulation.map_changed.connect(mark_dirty)
	refresh_all()


## Full reset: used after New Game / Load (grid & sector manager instances are replaced).
func refresh_all() -> void:
	_dragging = false
	_panning = false
	_last_camera_rect = Rect2()
	_full_terrain_dirty = true
	_dirty_terrain_rect = Rect2i()
	_rebuild_cooldown = 0.0
	_dirty = true


func mark_dirty() -> void:
	_dirty = true
	if _player_world_pos.x > -90000.0 and _simulation != null and _simulation.grid != null and _map_image != null:
		var pc := _simulation.grid.world_to_cell(_player_world_pos)
		var r := Rect2i(pc - Vector2i(28, 28), Vector2i(56, 56))
		if _dirty_terrain_rect.size == Vector2i.ZERO:
			_dirty_terrain_rect = r
		else:
			_dirty_terrain_rect = _dirty_terrain_rect.merge(r)
	else:
		_full_terrain_dirty = true


func is_dirty() -> bool:
	return _dirty


func is_collapsed() -> bool:
	return _collapsed


func toggle_collapsed() -> void:
	UiAudio.play(&"toggle")
	set_collapsed(not _collapsed)


func set_collapsed(collapsed: bool, persist: bool = true) -> void:
	if collapsed == _collapsed:
		return
	_apply_collapsed(collapsed, persist, true)


func get_map_size() -> Vector2:
	return Vector2(float(_bounds.size.x), float(_bounds.size.y)) * CELL_PX


## Converts a full terrain layer position to a world pixel position (clamped to the playable map).
func map_to_world(local_pos: Vector2) -> Vector2:
	var map_size := get_map_size()
	var p := Vector2(clampf(local_pos.x, 0.0, map_size.x), clampf(local_pos.y, 0.0, map_size.y))
	var cell_f := p / CELL_PX + Vector2(_bounds.position)
	return cell_f * float(WorldGrid.TILE_SIZE)


func world_to_map(world_pos: Vector2) -> Vector2:
	var cell_f := world_pos / float(WorldGrid.TILE_SIZE) - Vector2(_bounds.position)
	return cell_f * CELL_PX


func get_static_layer_stats() -> Dictionary:
	return {
		"buildings": _building_blocks.size(),
		"hints": _hint_markers.size(),
		"road_cells": _count_road_cells(),
	}


func _process(delta: float) -> void:
	if _simulation == null:
		return
	_update_calendar()
	if _collapsed:
		return
	if _rebuild_cooldown > 0.0:
		_rebuild_cooldown = maxf(0.0, _rebuild_cooldown - delta)
	if _dirty and _rebuild_cooldown <= 0.0:
		_rebuild_static_layer()
		_rebuild_cooldown = 0.16
	var cam_rect := _compute_camera_world_rect()
	if cam_rect != _last_camera_rect:
		_last_camera_rect = cam_rect
		_camera_frame.queue_redraw()


func _set_dial_open(amount: float) -> void:
	_dial_open = amount
	var height := roundf(226.0 * amount)
	custom_minimum_size = Vector2(230, 34 + height)
	_calendar.position = Vector2(29, height)
	_calendar.size = Vector2(172, 34)
	_map_view.visible = amount > 0.0
	_map_view.modulate.a = amount
	self_modulate.a = amount
	clip_contents = amount > 0.0 and amount < 1.0
	queue_redraw()


func _apply_collapsed(collapsed: bool, persist: bool, animate := false) -> void:
	_collapsed = collapsed
	_dragging = false
	follow_player()
	var target := 0.0 if collapsed else 1.0
	if animate:
		var tw := KemetTheme.motion(self, &"_dial_motion")
		tw.tween_method(_set_dial_open, _dial_open, target, 0.18)
	else:
		_set_dial_open(target)
	_recenter_button.position = Vector2(0, 5)
	_collapse_button.position = Vector2(204, 5)
	queue_redraw()
	_collapse_button.icon = KemetTheme.FOLD_ICON if collapsed else KemetTheme.UNFOLD_ICON
	_collapse_button.tooltip_text = "Déplier la mini-carte (N)" if collapsed else "Replier la mini-carte (N)"
	if not collapsed:
		_last_camera_rect = Rect2()
	if persist:
		var sm := get_node_or_null("/root/SettingsManager")
		if sm != null and sm.has_method("set_minimap_collapsed"):
			sm.set_minimap_collapsed(collapsed)
			sm.save_settings()
	reset_size()
	collapsed_changed.emit(collapsed)


# --- STATIC LAYER -------------------------------------------------------------------------

func _rebuild_static_layer() -> void:
	_dirty = false
	var grid := _simulation.grid
	var sectors := _simulation.sector_manager
	if grid == null:
		return

	var reset_center := _map_image == null or _bounds != grid.playable_bounds or _full_terrain_dirty
	_bounds = grid.playable_bounds
	if _bounds.size.x <= 0 or _bounds.size.y <= 0:
		_bounds = Rect2i(0, 0, 1, 1)
	if reset_center:
		follow_player()
	_map_layer.size = get_map_size()
	_camera_frame.size = get_map_size()

	_rebuild_terrain_image(grid, sectors)
	_rebuild_roads(grid)
	_rebuild_buildings()
	_rebuild_hints()
	_map_layer.queue_redraw()
	_camera_frame.queue_redraw()


func _rebuild_terrain_image(grid: WorldGrid, sectors: SectorManager) -> void:
	var w := _bounds.size.x
	var h := _bounds.size.y
	var needs_full := _full_terrain_dirty or _map_image == null or _map_image.get_width() != w or _map_image.get_height() != h or _dirty_terrain_rect.size == Vector2i.ZERO
	if _map_image == null or _map_image.get_width() != w or _map_image.get_height() != h:
		_map_image = Image.create(w, h, false, Image.FORMAT_RGBA8)
		_map_texture = null
		needs_full = true

	var x0 := 0 if needs_full else maxi(0, _dirty_terrain_rect.position.x - _bounds.position.x)
	var y0 := 0 if needs_full else maxi(0, _dirty_terrain_rect.position.y - _bounds.position.y)
	var x1 := w if needs_full else mini(w, _dirty_terrain_rect.end.x - _bounds.position.x)
	var y1 := h if needs_full else mini(h, _dirty_terrain_rect.end.y - _bounds.position.y)

	var registry := _simulation.registry
	var deposit_colors: Dictionary = {} # StringName -> Color
	for y in range(y0, y1):
		for x in range(x0, x1):
			var cell := _bounds.position + Vector2i(x, y)
			var discovered := sectors == null or sectors.is_cell_discovered(cell)
			var checker := ((x + y) & 1) == 0
			var col: Color
			if not discovered:
				col = COLOR_FOG if checker else COLOR_FOG_ALT
			elif grid.is_water(cell) and grid.get_deposit(cell) == &"":
				col = COLOR_NILE
			else:
				var terr := grid.get_terrain(cell)
				if terr == WorldGrid.TERRAIN_FERTILE:
					col = COLOR_FERTILE if checker else COLOR_FERTILE_ALT
				elif terr == WorldGrid.TERRAIN_DUNE:
					col = COLOR_DUNE if checker else COLOR_DUNE_ALT
				elif terr == WorldGrid.TERRAIN_ROCK:
					col = COLOR_ROCK if checker else COLOR_ROCK_ALT
				else:
					col = COLOR_SAND if checker else COLOR_SAND_ALT
				if grid.get_decor_kind(cell) == &"ruins":
					col = COLOR_RUINS
				var dep := grid.get_deposit(cell)
				if dep != &"":
					if not deposit_colors.has(dep):
						deposit_colors[dep] = _get_item_color(registry, dep)
					var ratio := grid.get_deposit_ratio(cell)
					col = col.lerp(deposit_colors[dep], lerpf(0.35, 1.0, ratio))
			_map_image.set_pixel(x, y, col)

	_full_terrain_dirty = false
	_dirty_terrain_rect = Rect2i()
	if _map_texture == null:
		_map_texture = ImageTexture.create_from_image(_map_image)
	else:
		_map_texture.update(_map_image)


func _rebuild_roads(grid: WorldGrid) -> void:
	_road_segments.clear()
	_road_dots.clear()
	for road_type in [WorldGrid.ROAD_DIRT, WorldGrid.ROAD_PAVED, WorldGrid.ROAD_ROYAL]:
		_road_segments[road_type] = PackedVector2Array()
		_road_dots[road_type] = []

	for cell_key in grid.roads:
		var cell: Vector2i = cell_key
		var road_type: StringName = grid.roads[cell_key]
		if not _road_segments.has(road_type):
			road_type = WorldGrid.ROAD_DIRT
		var center := _cell_center_on_map(cell)
		var has_link := false
		for dir in [Vector2i(1, 0), Vector2i(0, 1)]:
			if grid.has_road(cell + dir):
				var seg: PackedVector2Array = _road_segments[road_type]
				seg.append(center)
				seg.append(_cell_center_on_map(cell + dir))
				_road_segments[road_type] = seg
				has_link = true
		if not has_link and not grid.has_road(cell - Vector2i(1, 0)) and not grid.has_road(cell - Vector2i(0, 1)):
			var half := maxf(0.75, CELL_PX * 0.3)
			(_road_dots[road_type] as Array).append(Rect2(center - Vector2(half, half), Vector2(half, half) * 2.0))


func _rebuild_buildings() -> void:
	_building_blocks.clear()
	for b_key in _simulation.buildings:
		var b: BuildingInstance = _simulation.buildings[b_key]
		if b == null or b.data == null:
			continue
		var top_left := _cell_origin_on_map(b.origin)
		var size := Vector2(b.data.footprint) * CELL_PX
		var category := b.data.category
		_building_blocks.append({
			"rect": Rect2(top_left, size).grow(-0.5),
			"color": CATEGORY_COLORS.get(category, Color(0.6, 0.5, 0.4)),
			"category": category,
		})


func _rebuild_hints() -> void:
	_hint_markers.clear()
	for hint in _simulation.get_active_compass_hints():
		var item_id: StringName = hint.get("item_id", &"")
		var border_world_pos: Vector2 = hint.get("border_world_pos", Vector2.ZERO)
		var direction: Vector2 = hint.get("direction", Vector2.RIGHT)
		_hint_markers.append({
			"pos": world_to_map(border_world_pos),
			"dir": direction,
			"color": _get_item_color(_simulation.registry, item_id),
		})


func _draw_map_layer() -> void:
	if _map_texture == null:
		return
	var map_rect := Rect2(Vector2.ZERO, get_map_size())
	_map_layer.draw_texture_rect(_map_texture, map_rect, false)

	# Sector separators: subtle on discovered land, darker on veiled sectors.
	var sectors := _simulation.sector_manager if _simulation != null else null
	if sectors != null:
		for sc in sectors.get_all_sectors():
			var cr := sectors.get_sector_cell_rect(sc)
			var r := Rect2(_cell_origin_on_map(cr.position), Vector2(cr.size) * CELL_PX)
			var line_col := COLOR_SECTOR_LINE if sectors.is_sector_discovered(sc) else COLOR_SECTOR_LINE_FOG
			_map_layer.draw_rect(r, line_col, false, 1.0)

	# Roads (thin lines, one batched call per road type).
	var road_width := maxf(1.0, CELL_PX * 0.5)
	var road_colors := {
		WorldGrid.ROAD_DIRT: COLOR_ROAD_DIRT,
		WorldGrid.ROAD_PAVED: COLOR_ROAD_PAVED,
		WorldGrid.ROAD_ROYAL: COLOR_ROAD_ROYAL,
	}
	for road_type in road_colors:
		var seg: PackedVector2Array = _road_segments.get(road_type, PackedVector2Array())
		if seg.size() >= 2:
			_map_layer.draw_multiline(seg, road_colors[road_type], road_width)
		for dot in _road_dots.get(road_type, []):
			_map_layer.draw_rect(dot, road_colors[road_type], true)

	# Buildings (distinct blocks per category).
	for block in _building_blocks:
		var r: Rect2 = block["rect"]
		var category: int = block["category"]
		_map_layer.draw_rect(r, block["color"], true)
		if category == BuildingData.Category.MONUMENT:
			_map_layer.draw_rect(r, COLOR_MONUMENT_BORDER, false, 1.5)
			var apex := r.get_center()
			var tri := PackedVector2Array([
				Vector2(apex.x, r.position.y + r.size.y * 0.2),
				Vector2(r.position.x + r.size.x * 0.22, r.end.y - r.size.y * 0.2),
				Vector2(r.end.x - r.size.x * 0.22, r.end.y - r.size.y * 0.2),
			])
			_map_layer.draw_colored_polygon(tri, COLOR_MONUMENT_BORDER)
		elif category == BuildingData.Category.EXPLORATION:
			_map_layer.draw_rect(r, COLOR_BUILDING_OUTLINE, false, 1.0)
			var c := r.get_center()
			var hs := minf(r.size.x, r.size.y) * 0.32
			var diamond := PackedVector2Array([c + Vector2(0, -hs), c + Vector2(hs, 0), c + Vector2(0, hs), c + Vector2(-hs, 0)])
			_map_layer.draw_colored_polygon(diamond, Color(1.0, 0.97, 0.80))
		else:
			_map_layer.draw_rect(r, COLOR_BUILDING_OUTLINE, false, 1.0)

	# Discovered active Bandit Camps (2x2 crimson markers)
	if _simulation != null and _simulation.threats != null:
		for cid in _simulation.threats.bandit_camps:
			var camp: Dictionary = _simulation.threats.bandit_camps[cid]
			if not bool(camp.get("discovered", false)) or bool(camp.get("neutralized", false)):
				continue
			var cc: Vector2i = camp["cell"]
			var cr := Rect2(_cell_origin_on_map(cc), Vector2(2.0, 2.0) * CELL_PX)
			_map_layer.draw_rect(cr, COLOR_BANDIT_CAMP, true)
			_map_layer.draw_rect(cr, COLOR_BUILDING_OUTLINE, false, 1.0)

	# Compass prospecting hints on veiled sectors (ore-coloured dot + small arrow).
	for marker in _hint_markers:
		var p: Vector2 = marker["pos"]
		var d: Vector2 = (marker["dir"] as Vector2).normalized()
		if d == Vector2.ZERO:
			d = Vector2.RIGHT
		var col: Color = marker["color"]
		_map_layer.draw_circle(p, 3.2, COLOR_BUILDING_OUTLINE)
		_map_layer.draw_circle(p, 2.3, col)
		var tip := p + d * 8.0
		var side := Vector2(-d.y, d.x) * 2.4
		var base := p + d * 4.5
		_map_layer.draw_colored_polygon(PackedVector2Array([tip, base + side, base - side]), col)

	_map_layer.draw_rect(map_rect, COLOR_MAP_BORDER, false, 1.0)


# --- CAMERA FRAME -------------------------------------------------------------------------

func _compute_camera_world_rect() -> Rect2:
	if _camera == null or not is_instance_valid(_camera) or not _camera.is_inside_tree():
		return Rect2()
	var z := _camera.zoom
	if z.x <= 0.0 or z.y <= 0.0:
		return Rect2()
	var view_size := _camera.get_viewport_rect().size / z
	var center := _camera.get_screen_center_position()
	return Rect2(center - view_size * 0.5, view_size)


func _draw_camera_frame() -> void:
	if _last_camera_rect.size == Vector2.ZERO:
		return
	var p0 := world_to_map(_last_camera_rect.position)
	var p1 := world_to_map(_last_camera_rect.end)
	var map_rect := Rect2(Vector2.ZERO, get_map_size()).grow(-0.5)
	var r := Rect2(p0, p1 - p0).intersection(map_rect)
	if r.size.x <= 0.0 or r.size.y <= 0.0:
		return
	_camera_frame.draw_rect(r.grow(1.0), COLOR_CAMERA_FRAME_SHADOW, false, 1.0)
	_camera_frame.draw_rect(r, COLOR_CAMERA_FRAME, false, 1.0)

	if _simulation != null and _simulation.river_logistics != null:
		for bid in _simulation.river_logistics.boats:
			var bp := world_to_map(_simulation.river_logistics.boats[bid]["world_pos"] as Vector2)
			_camera_frame.draw_circle(bp, 2.4, COLOR_BUILDING_OUTLINE)
			_camera_frame.draw_circle(bp, 1.6, COLOR_BOAT)
		for ferry in _simulation.river_logistics.supply_ferries:
			var fp := world_to_map(ferry["world_pos"] as Vector2)
			_camera_frame.draw_circle(fp, 2.2, COLOR_BUILDING_OUTLINE)
			_camera_frame.draw_circle(fp, 1.4, Color(0.55, 0.95, 1.0))

	if _player_world_pos.x > -90000.0:
		var pm := world_to_map(_player_world_pos)
		if map_rect.has_point(pm):
			_camera_frame.draw_circle(pm, 4.2, KemetTheme.LAPIS_DARK)
			_camera_frame.draw_circle(pm, 3.0, KemetTheme.GOLD_BRIGHT)
			_camera_frame.draw_circle(pm, 1.5, KemetTheme.TURQUOISE)


# --- INPUT --------------------------------------------------------------------------------

func is_drag_focus() -> bool:
	return _is_drag_motion


func _on_map_view_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_panning = mb.pressed
			_dragging = false
			_is_drag_motion = false
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			_panning = false
			_dragging = mb.pressed
			if _dragging:
				_is_drag_motion = false
				_request_focus_at(mb.position)
		# Wheel and other buttons are swallowed so they never reach the game world.
		_map_view.accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _panning and mm.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			_is_drag_motion = true
			var center := _map_view.size * 0.5 - _map_layer.position - mm.relative
			_center_layers(center.clamp(Vector2.ZERO, get_map_size()))
			_request_focus_at(_map_view.size * 0.5)
		elif _dragging:
			if mm.button_mask & MOUSE_BUTTON_MASK_LEFT:
				_is_drag_motion = true
				_request_focus_at(mm.position)
			else:
				_dragging = false
				_is_drag_motion = false
		_update_hover_tooltip(mm.position)
		_map_view.accept_event()


func _request_focus_at(local_pos: Vector2) -> void:
	if _simulation == null:
		return
	camera_focus_requested.emit(map_to_world(local_pos - _map_layer.position))


func _update_hover_tooltip(local_pos: Vector2) -> void:
	if _simulation == null or _simulation.sector_manager == null:
		return
	var world := map_to_world(local_pos - _map_layer.position)
	var cell := Vector2i(int(floor(world.x / float(WorldGrid.TILE_SIZE))), int(floor(world.y / float(WorldGrid.TILE_SIZE))))
	var sectors := _simulation.sector_manager
	var sc := sectors.cell_to_sector(cell)
	if not sectors.is_valid_sector(sc):
		_map_view.tooltip_text = TOOLTIP_HINT_FR
		return
	var name_fr := sectors.get_sector_name_fr(sc)
	if sectors.is_sector_discovered(sc):
		_map_view.tooltip_text = "%s\n%s" % [name_fr, TOOLTIP_HINT_FR]
	else:
		_map_view.tooltip_text = "%s (secteur voilé)\n%s" % [name_fr, TOOLTIP_HINT_FR]


# --- HELPERS ------------------------------------------------------------------------------

func _cell_origin_on_map(cell: Vector2i) -> Vector2:
	return Vector2(cell - _bounds.position) * CELL_PX


func _cell_center_on_map(cell: Vector2i) -> Vector2:
	return (Vector2(cell - _bounds.position) + Vector2(0.5, 0.5)) * CELL_PX


func _count_road_cells() -> int:
	if _simulation == null or _simulation.grid == null:
		return 0
	return _simulation.grid.roads.size()


func _get_item_color(registry: DataRegistry, item_id: StringName) -> Color:
	if registry != null:
		var item := registry.get_item(item_id)
		if item != null:
			return item.primary_color
	return Color(0.8, 0.8, 0.8)


func _make_panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = COLOR_PANEL_BG
	sb.border_color = COLOR_PANEL_BORDER
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(9)
	sb.content_margin_left = 7
	sb.content_margin_right = 7
	sb.content_margin_top = 4
	sb.content_margin_bottom = 7
	return sb


func _make_button_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 0
	sb.content_margin_bottom = 1
	return sb

func _has_point(point: Vector2) -> bool:
	if not is_node_ready():
		return false
	return _calendar.get_rect().has_point(point) or _collapse_button.get_rect().has_point(point) or _recenter_button.get_rect().has_point(point) or (not _collapsed and point.distance_to(CENTER) <= 116.0)


func _update_calendar() -> void:
	var minute := floori(_simulation.calendar_days() * 1440.0)
	var env := _simulation.environment
	if minute == _last_minute and env.current_season == _last_season and env.active_event == _last_event:
		return
	_last_minute = minute
	_last_season = env.current_season
	_last_event = env.active_event
	var season: String = SEASONS[_last_season]
	if env.active_event == env.EventKind.SANDSTORM:
		season = "Tempête"
	_calendar.text = "%s  ·  %s" % [_simulation.clock_text(), season]
	_calendar.tooltip_text = "An %d · %s\n%s\nVoir les prévisions du Nil" % [env.year_count, env.get_season_name_fr(), env.get_forecast_text_fr()]
	if not _collapsed:
		queue_redraw()


func _draw() -> void:
	if _dial_open <= 0.0 or _simulation == null:
		return
	var gold := Color("dfb767")
	var ink := Color("081929")
	var lapis := Color("10354a")
	var phase := fposmod(_simulation.calendar_days() - 0.25, 1.0)
	var day := phase < 0.5
	var angle := PI + fposmod(phase * 2.0, 1.0) * PI
	var light := Color("ffcf57") if day else Color("c2e9ff")
	draw_circle(CENTER, 103, ink, true, -1, true)
	draw_circle(CENTER, 101, gold, false, 2, true)
	draw_circle(CENTER, 99, lapis, true, -1, true)
	draw_arc(CENTER, TRACK, PI, TAU, 96, ink, 15, true)
	draw_arc(CENTER, TRACK + 7, PI, TAU, 96, gold, 1.5, true)
	draw_arc(CENTER, TRACK, PI, TAU, 96, Color("597182"), 1.5, true)
	draw_arc(CENTER, TRACK, PI, angle, 96, light, 2, true)
	for i in range(13):
		var ray := Vector2.from_angle(PI + i * PI / 12.0)
		var length := 4.0 if i % 3 == 0 else 2.0
		draw_line(CENTER + ray * (TRACK - length), CENTER + ray * (TRACK + length), gold, 1.5, true)
	var pos := CENTER + Vector2.from_angle(angle) * TRACK
	draw_circle(pos, 11, ink, true, -1, true)
	if day:
		for i in range(12):
			var ray := Vector2.from_angle(i * TAU / 12.0)
			draw_line(pos + ray * 7, pos + ray * 10, light, 1.6, true)
		draw_circle(pos, 6, Color("ef9330"), true, -1, true)
		draw_circle(pos, 4.6, Color("fff498"), true, -1, true)
	else:
		draw_circle(pos, 8, light, true, -1, true)
		draw_circle(pos + Vector2(3, -2), 6.7, ink, true, -1, true)

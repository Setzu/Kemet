class_name CameraController
extends Camera2D

signal middle_clicked(screen_pos: Vector2)

@export var pan_speed: float = 640.0
@export var min_zoom: float = 0.38
@export var max_zoom: float = 1.85
@export var zoom_step: float = 0.12

var map_bounds: Rect2 = Rect2(0, 0, 4480, 2688)
var _target_zoom: float = 0.86
var _zoom_anchor_world: Vector2 = Vector2.ZERO
var _zoom_anchor_screen_offset: Vector2 = Vector2.ZERO
var _has_zoom_anchor: bool = false

var _smooth_focus_active: bool = false
var _smooth_focus_target: Vector2 = Vector2.ZERO
var _recentering_on_parent: bool = false

var _middle_down: bool = false
var _middle_dragged: bool = false
var _middle_press_pos: Vector2 = Vector2.ZERO
var _last_drag_screen_pos: Vector2 = Vector2.ZERO


func _ready() -> void:
	enabled = true
	if get_parent() is CharacterBody2D:
		position_smoothing_enabled = true
	zoom = Vector2(_target_zoom, _target_zoom)
	_sync_from_settings()
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null and sm.has_signal("settings_changed"):
		sm.settings_changed.connect(_sync_from_settings)


func _sync_from_settings() -> void:
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null:
		pan_speed = float(sm.camera_pan_speed)


func configure_bounds(world_rect: Rect2, initial_focus: Vector2, initial_zoom: float = 0.86) -> void:
	map_bounds = world_rect
	_target_zoom = clampf(initial_zoom, min_zoom, max_zoom)
	zoom = Vector2(_target_zoom, _target_zoom)
	_has_zoom_anchor = false
	_smooth_focus_active = false
	global_position = initial_focus
	_clamp_to_bounds()


func is_parent_moving() -> bool:
	var parent_body := get_parent() as CharacterBody2D
	return parent_body != null and parent_body.velocity.length_squared() > 4.0


func _process(delta: float) -> void:
	var parent_body := get_parent() as CharacterBody2D
	if parent_body == null:
		var move_dir := Vector2.ZERO
		var sm := get_node_or_null("/root/SettingsManager")
		if sm != null:
			if sm.is_action_key_pressed(&"move_up"):
				move_dir.y -= 1.0
			if sm.is_action_key_pressed(&"move_down"):
				move_dir.y += 1.0
			if sm.is_action_key_pressed(&"move_left"):
				move_dir.x -= 1.0
			if sm.is_action_key_pressed(&"move_right"):
				move_dir.x += 1.0
		else:
			if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_Z) or Input.is_key_pressed(KEY_UP):
				move_dir.y -= 1.0
			if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
				move_dir.y += 1.0
			if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_Q) or Input.is_key_pressed(KEY_LEFT):
				move_dir.x -= 1.0
			if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
				move_dir.x += 1.0

		if move_dir.length_squared() > 0.0:
			_has_zoom_anchor = false
			_smooth_focus_active = false
			global_position += move_dir.normalized() * (pan_speed / zoom.x) * delta
			_clamp_to_bounds()
	else:
		if parent_body.velocity.length_squared() > 4.0:
			_has_zoom_anchor = false
			_smooth_focus_active = false
			_middle_dragged = false
			if position.length_squared() > 1.0:
				_recentering_on_parent = true
		if _recentering_on_parent:
			position = position.lerp(Vector2.ZERO, minf(1.0, delta * 14.0))
			if position.length_squared() <= 2.25:
				position = Vector2.ZERO
				_recentering_on_parent = false
			_clamp_to_bounds()

	if _smooth_focus_active:
		global_position = global_position.lerp(_smooth_focus_target, minf(1.0, delta * 11.0))
		_clamp_to_bounds()
		if global_position.distance_to(_smooth_focus_target) < 3.0:
			global_position = _smooth_focus_target
			_smooth_focus_active = false

	var current_z := zoom.x
	if absf(current_z - _target_zoom) > 0.001:
		var next_z := lerpf(current_z, _target_zoom, minf(1.0, delta * 15.0))
		zoom = Vector2(next_z, next_z)
		if _has_zoom_anchor and not _smooth_focus_active:
			global_position = _zoom_anchor_world - _zoom_anchor_screen_offset / next_z
			_clamp_to_bounds()
	else:
		_has_zoom_anchor = false


func handle_unhandled_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_apply_zoom_delta(zoom_step, mb.position)
			return true
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_apply_zoom_delta(-zoom_step, mb.position)
			return true
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			if mb.pressed:
				_middle_down = true
				_middle_dragged = false
				_middle_press_pos = mb.position
				_last_drag_screen_pos = mb.position
			else:
				var was_click := _middle_down and not _middle_dragged
				_middle_down = false
				_middle_dragged = false
				if was_click:
					middle_clicked.emit(mb.position)
			return true

	if event is InputEventMouseMotion and _middle_down:
		if is_parent_moving():
			_middle_dragged = false
			_last_drag_screen_pos = (event as InputEventMouseMotion).position
			return true
		var mm := event as InputEventMouseMotion
		if not _middle_dragged and mm.position.distance_to(_middle_press_pos) > 6.0:
			_middle_dragged = true
		if _middle_dragged:
			var delta_screen := mm.position - _last_drag_screen_pos
			_last_drag_screen_pos = mm.position
			pan_by_screen_delta(delta_screen)
		return true

	return false


func pan_by_screen_delta(delta_screen: Vector2) -> void:
	if is_parent_moving():
		return
	_has_zoom_anchor = false
	_smooth_focus_active = false
	_recentering_on_parent = false
	global_position -= delta_screen / maxf(zoom.x, 0.01)
	_clamp_to_bounds()


## Instantly centres the view on a world position (used by the minimap), respecting map bounds.
func center_on(world_pos: Vector2) -> void:
	_has_zoom_anchor = false
	_smooth_focus_active = false
	_recentering_on_parent = false
	global_position = world_pos
	_clamp_to_bounds()


## Smoothly glides the camera to a target world position (used by alerts, monument focus, etc.).
func smooth_focus_on(world_pos: Vector2) -> void:
	if is_parent_moving():
		return
	_has_zoom_anchor = false
	_recentering_on_parent = false
	var pad := 160.0
	_smooth_focus_target = Vector2(
		clampf(world_pos.x, map_bounds.position.x + pad, map_bounds.end.x - pad),
		clampf(world_pos.y, map_bounds.position.y + pad, map_bounds.end.y - pad)
	)
	_smooth_focus_active = true


func _apply_zoom_delta(delta_z: float, cursor_screen_pos: Vector2 = Vector2.ZERO) -> void:
	var prev_target := _target_zoom
	_target_zoom = clampf(_target_zoom + delta_z, min_zoom, max_zoom)
	if is_equal_approx(prev_target, _target_zoom):
		return
	if is_inside_tree():
		var vp_center := get_viewport_rect().size * 0.5
		_zoom_anchor_screen_offset = cursor_screen_pos - vp_center
		_zoom_anchor_world = global_position + _zoom_anchor_screen_offset / maxf(zoom.x, 0.01)
		_has_zoom_anchor = true
		_smooth_focus_active = false


func _clamp_to_bounds() -> void:
	var pad := 160.0
	var camera_position := global_position
	camera_position.x = clampf(camera_position.x, map_bounds.position.x + pad, map_bounds.end.x - pad)
	camera_position.y = clampf(camera_position.y, map_bounds.position.y + pad, map_bounds.end.y - pad)
	global_position = camera_position

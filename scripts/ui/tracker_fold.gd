extends Control

# Only the detail area is clipped. The title and progress remain stationary.
var _body: VBoxContainer
var _expanded := true
var _motion: Tween


func attach(body: VBoxContainer) -> void:
	_body = body
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(body)
	body.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	body.minimum_size_changed.connect(_fit_contents)
	resized.connect(_fit_contents)
	_fit_contents()


func _fit_contents() -> void:
	if not _expanded or (_motion != null and _motion.is_running()):
		return
	custom_minimum_size.y = _body.get_combined_minimum_size().y


func set_expanded(expanded: bool, animate := true) -> void:
	if expanded == _expanded:
		return
	_expanded = expanded
	if _motion != null:
		_motion.kill()
	show()
	_body.show()
	_body.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_ENABLED if expanded else Control.MOUSE_BEHAVIOR_DISABLED
	if not animate or not is_visible_in_tree():
		_finish()
		return
	var target := _body.get_combined_minimum_size().y if expanded else 0.0
	_motion = create_tween().set_parallel()
	_motion.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_motion.tween_property(self, "custom_minimum_size:y", target, 0.18)
	_motion.tween_property(_body, "modulate:a", float(expanded), 0.15)
	_motion.finished.connect(_finish)


func _finish() -> void:
	_motion = null
	_body.visible = _expanded
	_body.modulate.a = float(_expanded)
	custom_minimum_size.y = _body.get_combined_minimum_size().y if _expanded else 0.0
	visible = _expanded

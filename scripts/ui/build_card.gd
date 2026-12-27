class_name BuildCard
extends Button

## Illustrated Ancient Egyptian construction catalog card (Ivory parchment card inside Lapis tray).
## Displays a large hand-painted asset thumbnail, French label, keyboard shortcut pill,
## and distinct visual states (normal, hover, selected, insufficient funds, locked, newly unlocked).

var tool_id: StringName = &""
var is_selected_card: bool = false
var is_locked_card: bool = false
var is_unaffordable_card: bool = false
var is_danger_tool: bool = false

var _icon_rect: TextureRect
var _name_label: Label
var _hotkey_badge: PanelContainer
var _hotkey_label: Label
var _status_dot: ColorRect
var _lock_overlay: Label
var _accent_bar: ColorRect

var _sb_normal: StyleBoxTexture
var _sb_hover: StyleBoxTexture
var _sb_selected: StyleBoxFlat
var _sb_danger_selected: StyleBoxFlat
var _sb_unaffordable: StyleBoxFlat
var _sb_locked: StyleBoxFlat


func _init(p_tool_id: StringName, label_fr: String, hotkey_text: String, icon_tex: Texture2D, danger_tool: bool = false) -> void:
	tool_id = p_tool_id
	is_danger_tool = danger_tool
	custom_minimum_size = Vector2(92, 98)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	clip_contents = false

	_build_styles()
	_build_contents(label_fr, hotkey_text, icon_tex)
	_apply_visual_state()

	mouse_entered.connect(_on_hover_changed.bind(true))
	mouse_exited.connect(_on_hover_changed.bind(false))
	KemetTheme.bind_button_feel(self)


func _build_styles() -> void:
	_sb_normal = KemetTheme.hud_box("papyrus", 6, 5)
	_sb_hover = KemetTheme.hud_box("gold", 6, 5)
	_sb_selected = KemetTheme.make_box(KemetTheme.IVORY_HOVER, KemetTheme.TURQUOISE, 11, 3, 5, 4, 10, Vector2(0, 3))
	_sb_danger_selected = KemetTheme.make_box(Color(1.0, 0.92, 0.89, 1.0), KemetTheme.CRIMSON, 11, 3, 5, 4, 10, Vector2(0, 3))
	_sb_unaffordable = KemetTheme.make_box(Color(0.95, 0.88, 0.78, 0.96), KemetTheme.TERRACOTTA, 11, 2, 6, 5, 4, Vector2(0, 2))
	_sb_locked = KemetTheme.make_box(Color(0.76, 0.72, 0.65, 0.72), Color(0.45, 0.42, 0.38, 0.70), 11, 1, 6, 5, 0)


func _build_contents(label_fr: String, hotkey_text: String, icon_tex: Texture2D) -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Top selection accent bar (visible when selected)
	_accent_bar = ColorRect.new()
	_accent_bar.color = KemetTheme.CRIMSON if is_danger_tool else KemetTheme.TURQUOISE
	_accent_bar.anchor_left = 0.16
	_accent_bar.anchor_right = 0.84
	_accent_bar.offset_top = 0.0
	_accent_bar.offset_bottom = 3.0
	_accent_bar.visible = false
	_accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_accent_bar)

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 3
	vb.offset_right = -3
	vb.offset_top = 4
	vb.offset_bottom = -3
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 3)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(vb)

	_icon_rect = TextureRect.new()
	_icon_rect.texture = icon_tex
	_icon_rect.custom_minimum_size = Vector2(54, 54)
	_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_icon_rect)

	_name_label = Label.new()
	_name_label.text = label_fr
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_name_label.max_lines_visible = 2
	_name_label.custom_minimum_size = Vector2(80, 26)
	_name_label.add_theme_font_override("font", KemetTheme.get_body_font())
	_name_label.add_theme_font_size_override("font_size", 11)
	_name_label.add_theme_color_override("font_color", KemetTheme.TEXT_ON_IVORY)
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_name_label)

	# Keyboard shortcut pill (top-right corner)
	if not hotkey_text.is_empty():
		_hotkey_badge = PanelContainer.new()
		_hotkey_badge.add_theme_stylebox_override("panel", KemetTheme.make_box(KemetTheme.LAPIS_DEEP, KemetTheme.GOLD_DIM, 5, 1, 4, 1, 0))
		_hotkey_badge.anchor_left = 1.0
		_hotkey_badge.anchor_right = 1.0
		_hotkey_badge.offset_left = -24
		_hotkey_badge.offset_right = -2
		_hotkey_badge.offset_top = 2
		_hotkey_badge.offset_bottom = 18
		_hotkey_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(_hotkey_badge)

		_hotkey_label = Label.new()
		_hotkey_label.text = hotkey_text
		_hotkey_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_hotkey_label.add_theme_font_size_override("font_size", 10)
		_hotkey_label.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
		_hotkey_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hotkey_badge.add_child(_hotkey_label)

	# Terracotta insufficient-resource indicator dot (top-left)
	_status_dot = ColorRect.new()
	_status_dot.color = KemetTheme.TERRACOTTA
	_status_dot.offset_left = 5
	_status_dot.offset_top = 5
	_status_dot.offset_right = 13
	_status_dot.offset_bottom = 13
	_status_dot.visible = false
	_status_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_status_dot)

	# Lock overlay (when locked by research)
	_lock_overlay = Label.new()
	_lock_overlay.text = "🔒"
	_lock_overlay.offset_left = 4
	_lock_overlay.offset_top = 2
	_lock_overlay.add_theme_font_size_override("font_size", 13)
	_lock_overlay.visible = false
	_lock_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_lock_overlay)


func set_card_state(selected: bool, locked: bool, unaffordable: bool, flash_alpha: float = 0.0) -> void:
	is_selected_card = selected
	is_locked_card = locked
	is_unaffordable_card = unaffordable
	disabled = locked
	_apply_visual_state(flash_alpha)


func _apply_visual_state(flash_alpha: float = 0.0) -> void:
	_accent_bar.visible = is_selected_card and not is_locked_card
	_lock_overlay.visible = is_locked_card
	_status_dot.visible = (not is_locked_card) and is_unaffordable_card

	if is_locked_card:
		add_theme_stylebox_override("normal", _sb_locked)
		add_theme_stylebox_override("hover", _sb_locked)
		add_theme_stylebox_override("pressed", _sb_locked)
		add_theme_stylebox_override("disabled", _sb_locked)
		_icon_rect.modulate = Color(0.55, 0.55, 0.55, 0.65)
		_name_label.add_theme_color_override("font_color", Color(0.35, 0.34, 0.32, 0.85))
		return

	_icon_rect.modulate = Color(0.95, 0.82, 0.78, 0.92) if is_unaffordable_card else Color.WHITE
	_name_label.add_theme_color_override("font_color", KemetTheme.TERRACOTTA_DARK if is_unaffordable_card else KemetTheme.TEXT_ON_IVORY)

	if is_selected_card:
		var sel := _sb_danger_selected if is_danger_tool else _sb_selected
		add_theme_stylebox_override("normal", sel)
		add_theme_stylebox_override("hover", sel)
		add_theme_stylebox_override("pressed", sel)
	elif flash_alpha > 0.02:
		var fl := KemetTheme.make_box(KemetTheme.IVORY_HOVER, KemetTheme.GOLD_BRIGHT.lerp(KemetTheme.TURQUOISE, flash_alpha), 11, 3, 5, 4, 10, Vector2(0, 3))
		add_theme_stylebox_override("normal", fl)
		add_theme_stylebox_override("hover", _sb_hover)
		add_theme_stylebox_override("pressed", _sb_selected)
	elif is_unaffordable_card:
		add_theme_stylebox_override("normal", _sb_unaffordable)
		add_theme_stylebox_override("hover", _sb_hover)
		add_theme_stylebox_override("pressed", _sb_selected)
	else:
		add_theme_stylebox_override("normal", _sb_normal)
		add_theme_stylebox_override("hover", _sb_hover)
		add_theme_stylebox_override("pressed", _sb_selected)


func _on_hover_changed(hovered: bool) -> void:
	if not is_inside_tree() or is_locked_card:
		return
	var target_y := -4.0 if hovered else 0.0
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_QUAD)
	tw.set_ease(Tween.EASE_OUT)
	tw.tween_property(_icon_rect, "position:y", 4.0 + target_y, 0.10)

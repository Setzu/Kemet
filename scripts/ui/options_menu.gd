class_name OptionsMenu
extends Control

signal closed()

const Art := preload("res://scripts/ui/menu_art.gd")

var _fullscreen_check: CheckBox
var _master_slider: HSlider
var _master_value_lbl: Label
var _music_slider: HSlider
var _music_value_lbl: Label
var _sfx_slider: HSlider
var _audio_alerts: CheckBox
var _sfx_value_lbl: Label
var _camera_slider: HSlider
var _camera_value_lbl: Label
var _autosave_check: CheckBox

var _syncing_ui: bool = false
var _style_btn: StyleBoxFlat
var _style_btn_hover: StyleBoxFlat


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = KemetTheme.get_theme()
	_init_styles()
	_build_ui()
	refresh_from_settings()


func open_menu() -> void:
	UiAudio.play(&"open")
	refresh_from_settings()
	KemetTheme.animate_show(self, 0.16)


func close_menu(save_to_disk: bool = true) -> void:
	if visible:
		UiAudio.play(&"close")
	if save_to_disk:
		var sm := _get_settings_manager()
		if sm != null:
			sm.save_settings()
	visible = false
	closed.emit()


func refresh_from_settings() -> void:
	var sm := _get_settings_manager()
	if sm == null or _fullscreen_check == null:
		return
	_syncing_ui = true
	_fullscreen_check.button_pressed = bool(sm.fullscreen)
	_master_slider.value = float(sm.master_volume) * 100.0
	_music_slider.value = float(sm.music_volume) * 100.0
	_sfx_slider.value = float(sm.sfx_volume) * 100.0
	_audio_alerts.set_pressed_no_signal(sm.audio_alerts)
	_camera_slider.value = float(sm.camera_pan_speed)
	_autosave_check.button_pressed = bool(sm.autosave_enabled)
	_update_value_labels()
	_syncing_ui = false


func _get_settings_manager() -> Node:
	return get_node_or_null("/root/SettingsManager")


func _init_styles() -> void:
	_style_btn = KemetTheme.make_box(KemetTheme.LAPIS_BASE, KemetTheme.GOLD_DIM, 9, 2, 14, 8, 4, Vector2(0, 2))
	_style_btn_hover = KemetTheme.make_box(KemetTheme.LAPIS_LIGHT, KemetTheme.GOLD_BRIGHT, 9, 2, 14, 8, 6, Vector2(0, 3))


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.07, 0.12, 0.72)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(490, 0)
	Art.frame(panel)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)

	# Header.
	var hdr := HBoxContainer.new()
	vbox.add_child(hdr)

	var title := Art.heading("Options", 23)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", Color(0.99, 0.92, 0.72))

	hdr.add_child(title)

	var close_x := Button.new()
	close_x.text = "✕"
	close_x.focus_mode = Control.FOCUS_NONE
	close_x.custom_minimum_size = Vector2(30, 30)
	close_x.add_theme_color_override("font_color", Color(0.98, 0.91, 0.76))
	close_x.add_theme_stylebox_override("normal", _style_btn)
	close_x.add_theme_stylebox_override("hover", _style_btn_hover)
	close_x.pressed.connect(func() -> void:
		close_menu(true)
	)
	hdr.add_child(close_x)

	vbox.add_child(KemetTheme.make_ornament_divider())

	# Display section.
	vbox.add_child(_make_section_label("AFFICHAGE"))
	_fullscreen_check = _make_checkbox("Mode plein écran")
	_fullscreen_check.toggled.connect(func(pressed: bool) -> void:
		if _syncing_ui:
			return
		var sm := _get_settings_manager()
		if sm != null:
			sm.set_fullscreen(pressed)
	)
	vbox.add_child(_fullscreen_check)

	vbox.add_child(_make_divider())

	# Audio section.
	vbox.add_child(_make_section_label("AUDIO"))
	var master_row := _make_slider_row("Volume général", 0.0, 100.0, 1.0)
	_master_slider = master_row["slider"]
	_master_value_lbl = master_row["value_label"]
	_master_slider.value_changed.connect(func(v: float) -> void:
		_update_value_labels()
		if _syncing_ui:
			return
		var sm := _get_settings_manager()
		if sm != null:
			sm.set_master_volume(v / 100.0)
	)
	vbox.add_child(master_row["row"])

	var music_row := _make_slider_row("Musique", 0.0, 100.0, 1.0)
	_music_slider = music_row["slider"]
	_music_value_lbl = music_row["value_label"]
	_music_slider.value_changed.connect(func(v: float) -> void:
		_update_value_labels()
		if _syncing_ui:
			return
		var sm := _get_settings_manager()
		if sm != null:
			sm.set_music_volume(v / 100.0)
	)
	vbox.add_child(music_row["row"])

	var sfx_row := _make_slider_row("Effets sonores", 0.0, 100.0, 1.0)
	_sfx_slider = sfx_row["slider"]
	_sfx_value_lbl = sfx_row["value_label"]
	_sfx_slider.value_changed.connect(func(v: float) -> void:
		_update_value_labels()
		if _syncing_ui:
			return
		var sm := _get_settings_manager()
		if sm != null:
			sm.set_sfx_volume(v / 100.0)
	)
	vbox.add_child(sfx_row["row"])
	_audio_alerts = _make_checkbox("Alertes sonores de production")
	_audio_alerts.toggled.connect(func(enabled: bool) -> void:
		var sm := _get_settings_manager()
		if sm != null:
			sm.audio_alerts = enabled
	)
	vbox.add_child(_audio_alerts)

	vbox.add_child(_make_divider())

	# Camera section.
	vbox.add_child(_make_section_label("CAMÉRA"))
	var cam_row := _make_slider_row("Vitesse de la caméra", 320.0, 1100.0, 20.0)
	_camera_slider = cam_row["slider"]
	_camera_value_lbl = cam_row["value_label"]
	_camera_slider.value_changed.connect(func(v: float) -> void:
		_update_value_labels()
		if _syncing_ui:
			return
		var sm := _get_settings_manager()
		if sm != null:
			sm.set_camera_pan_speed(v)
	)
	vbox.add_child(cam_row["row"])

	vbox.add_child(_make_divider())

	# Gameplay section.
	vbox.add_child(_make_section_label("PARTIE"))
	_autosave_check = _make_checkbox("Sauvegarde automatique (à chaque palier du monument)")
	_autosave_check.toggled.connect(func(pressed: bool) -> void:
		if _syncing_ui:
			return
		var sm := _get_settings_manager()
		if sm != null:
			sm.set_autosave_enabled(pressed)
	)
	vbox.add_child(_autosave_check)

	vbox.add_child(_make_divider())

	# Footer buttons.
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 10)
	vbox.add_child(footer)

	var apply_btn := Button.new()
	apply_btn.text = "Appliquer"
	apply_btn.focus_mode = Control.FOCUS_NONE
	Art.style(apply_btn, "gold", 42)
	apply_btn.pressed.connect(func() -> void:
		var sm := _get_settings_manager()
		if sm != null:
			sm.apply_all_settings()
		close_menu(true)
	)
	footer.add_child(apply_btn)

	var close_btn := Button.new()
	close_btn.text = "Fermer"
	close_btn.focus_mode = Control.FOCUS_NONE
	Art.style(close_btn, "lapis", 42)
	close_btn.pressed.connect(func() -> void:
		close_menu(true)
	)
	footer.add_child(close_btn)


func _update_value_labels() -> void:
	if _master_value_lbl != null:
		_master_value_lbl.text = "%d %%" % int(round(_master_slider.value))
	if _music_value_lbl != null:
		_music_value_lbl.text = "%d %%" % int(round(_music_slider.value))
	if _sfx_value_lbl != null:
		_sfx_value_lbl.text = "%d %%" % int(round(_sfx_slider.value))
	if _camera_value_lbl != null:
		_camera_value_lbl.text = "%d px/s" % int(round(_camera_slider.value))


func _make_section_label(title: String) -> Label:
	var lbl := Label.new()
	lbl.text = title
	lbl.add_theme_font_override("font", KemetTheme.get_title_font())
	lbl.add_theme_color_override("font_color", Color(0.90, 0.74, 0.36))
	lbl.add_theme_font_size_override("font_size", 12)
	return lbl


func _make_checkbox(label_text: String) -> CheckBox:
	var cb := CheckBox.new()
	cb.text = label_text
	cb.add_theme_icon_override("checked", preload("res://assets/ui/menu_checked.svg"))
	cb.add_theme_icon_override("unchecked", preload("res://assets/ui/menu_unchecked.svg"))
	cb.add_theme_constant_override("h_separation", 10)
	for state in ["normal", "pressed", "hover", "hover_pressed"]:
		var bg := KemetTheme.LAPIS_LIGHT if state.begins_with("hover") else Color.TRANSPARENT
		cb.add_theme_stylebox_override(state, KemetTheme.make_box(bg, Color.TRANSPARENT, 4, 0, 0, 5, 0))
	cb.focus_mode = Control.FOCUS_NONE
	cb.add_theme_font_size_override("font_size", 14)
	cb.add_theme_color_override("font_color", Color(0.97, 0.93, 0.82))
	cb.add_theme_color_override("font_hover_color", Color(1.0, 0.97, 0.88))
	cb.add_theme_color_override("font_pressed_color", Color(0.99, 0.86, 0.44))
	return cb


func _make_slider_row(label_text: String, min_v: float, max_v: float, step_v: float) -> Dictionary:
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(165, 0)
	lbl.add_theme_color_override("font_color", Color(0.96, 0.91, 0.80))
	lbl.add_theme_font_size_override("font_size", 14)
	hbox.add_child(lbl)

	var slider := HSlider.new()
	var gem := preload("res://assets/ui/menu_gem.svg")
	slider.add_theme_icon_override("grabber", gem)
	slider.add_theme_icon_override("grabber_highlight", gem)
	slider.add_theme_stylebox_override("slider", KemetTheme.make_box(KemetTheme.LAPIS_DARK, KemetTheme.GOLD_DIM, 3, 1, 0, 3, 0))
	slider.add_theme_stylebox_override("grabber_area", KemetTheme.make_box(KemetTheme.TURQUOISE, KemetTheme.GOLD_DIM, 3, 1, 0, 3, 0))
	slider.add_theme_stylebox_override("grabber_area_highlight", KemetTheme.make_box(KemetTheme.GOLD_BRIGHT, KemetTheme.GOLD_BASE, 3, 1, 0, 3, 0))
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_NONE
	hbox.add_child(slider)

	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(74, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.add_theme_color_override("font_color", Color(0.98, 0.84, 0.40))
	val_lbl.add_theme_font_size_override("font_size", 13)
	hbox.add_child(val_lbl)

	return {"row": hbox, "slider": slider, "value_label": val_lbl}


func _make_divider() -> HSeparator:
	var sep := HSeparator.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.55, 0.43, 0.24, 0.55)
	sb.content_margin_top = 1
	sb.content_margin_bottom = 1
	sep.add_theme_stylebox_override("separator", sb)
	return sep

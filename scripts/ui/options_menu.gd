class_name OptionsMenu
extends Control

signal closed()

const Art := preload("res://scripts/ui/menu_art.gd")
const CAMERA_SPEED_MIN: float = 320.0
const CAMERA_SPEED_MAX: float = 1100.0
const CAMERA_LEVEL_MIN: int = 1
const CAMERA_LEVEL_MAX: int = 10

var _tab_general_btn: Button
var _tab_controls_btn: Button
var _general_page: VBoxContainer
var _controls_page: VBoxContainer

var _lang_buttons: Dictionary = {} # String -> Button
var _window_mode_buttons: Dictionary = {} # int -> Button
var _ui_scale_slider: HSlider
var _ui_scale_value_lbl: Label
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

var _keybind_buttons: Dictionary = {} # StringName -> Button
var _rebinding_action: StringName = &""
var _rebind_hint_lbl: Label

var _syncing_ui: bool = false
var _style_btn: StyleBoxFlat
var _style_btn_hover: StyleBoxFlat
var _style_tab_active: StyleBoxFlat
var _style_tab_idle: StyleBoxFlat


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = KemetTheme.get_theme()
	_init_styles()
	_build_ui()
	refresh_from_settings()


func _input(event: InputEvent) -> void:
	if not visible or _rebinding_action == &"":
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		get_viewport().set_input_as_handled()
		if ke.keycode == KEY_ESCAPE:
			_cancel_rebind()
			UiAudio.play(&"close")
			return
		var sm := _get_settings_manager()
		if sm != null:
			sm.set_key_for_action(_rebinding_action, ke.keycode)
			UiAudio.play(&"confirm")
		_rebinding_action = &""
		_refresh_keybind_buttons()


func open_menu() -> void:
	_cancel_rebind()
	_switch_tab(0)
	UiAudio.play(&"open")
	refresh_from_settings()
	KemetTheme.animate_show(self, 0.16)


func close_menu(save_to_disk: bool = true) -> void:
	_cancel_rebind()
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
	if sm == null or _master_slider == null:
		return
	_syncing_ui = true
	_refresh_lang_buttons(str(sm.language))
	_refresh_window_mode_buttons(int(sm.window_mode))
	if _ui_scale_slider != null:
		_ui_scale_slider.value = round(float(sm.ui_scale) * 100.0)
	_master_slider.value = float(sm.master_volume) * 100.0
	_music_slider.value = float(sm.music_volume) * 100.0
	_sfx_slider.value = float(sm.sfx_volume) * 100.0
	_audio_alerts.set_pressed_no_signal(sm.audio_alerts)
	_camera_slider.value = float(_camera_speed_to_level(float(sm.camera_pan_speed)))
	_autosave_check.button_pressed = bool(sm.autosave_enabled)
	_update_value_labels()
	_refresh_keybind_buttons()
	_syncing_ui = false


func _get_settings_manager() -> Node:
	return get_node_or_null("/root/SettingsManager")


func _init_styles() -> void:
	_style_btn = KemetTheme.make_box(KemetTheme.LAPIS_BASE, KemetTheme.GOLD_DIM, 9, 2, 14, 8, 4, Vector2(0, 2))
	_style_btn_hover = KemetTheme.make_box(KemetTheme.LAPIS_LIGHT, KemetTheme.GOLD_BRIGHT, 9, 2, 14, 8, 6, Vector2(0, 3))
	_style_tab_active = KemetTheme.make_box(KemetTheme.GOLD_BASE, KemetTheme.GOLD_BRIGHT, 7, 2, 12, 6, 0)
	_style_tab_idle = KemetTheme.make_box(KemetTheme.LAPIS_DARK, KemetTheme.GOLD_DIM, 7, 1, 12, 6, 0)


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.07, 0.12, 0.72)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(540, 0)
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

	# Tab switcher: Général / Contrôles.
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 8)
	vbox.add_child(tab_row)

	_tab_general_btn = _make_tab_button(Locale.t("Général"), 0)
	_tab_controls_btn = _make_tab_button(Locale.t("Contrôles & Clavier"), 1)
	tab_row.add_child(_tab_general_btn)
	tab_row.add_child(_tab_controls_btn)

	vbox.add_child(KemetTheme.make_ornament_divider())

	# ===== TAB 0: GENERAL =====
	_general_page = VBoxContainer.new()
	_general_page.add_theme_constant_override("separation", 7)
	vbox.add_child(_general_page)

	# Display section.
	_general_page.add_child(_make_section_label(Locale.t("AFFICHAGE")))

	var lang_row := HBoxContainer.new()
	lang_row.add_theme_constant_override("separation", 6)
	_general_page.add_child(lang_row)
	var lang_lbl := Label.new()
	lang_lbl.text = Locale.t("Langue")
	lang_lbl.custom_minimum_size = Vector2(165, 0)
	lang_lbl.add_theme_color_override("font_color", Color(0.96, 0.91, 0.80))
	lang_lbl.add_theme_font_size_override("font_size", 14)
	lang_row.add_child(lang_lbl)
	for lpair in [["fr", "Français"], ["en", "English"]]:
		var lcode: String = str(lpair[0])
		var lb := Button.new()
		lb.text = str(lpair[1])
		lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lb.focus_mode = Control.FOCUS_NONE
		lb.add_theme_font_size_override("font_size", 12)
		lb.pressed.connect(func() -> void:
			if _syncing_ui:
				return
			var sm := _get_settings_manager()
			if sm != null:
				sm.set_language(lcode)
			_refresh_lang_buttons(lcode)
			UiAudio.play(&"click")
		)
		lang_row.add_child(lb)
		_lang_buttons[lcode] = lb

	var wm_row := HBoxContainer.new()
	wm_row.add_theme_constant_override("separation", 6)
	_general_page.add_child(wm_row)
	var wm_lbl := Label.new()
	wm_lbl.text = Locale.t("Mode d'affichage")
	wm_lbl.custom_minimum_size = Vector2(165, 0)
	wm_lbl.add_theme_color_override("font_color", Color(0.96, 0.91, 0.80))
	wm_lbl.add_theme_font_size_override("font_size", 14)
	wm_row.add_child(wm_lbl)

	for pair in [[0, Locale.t("Fenêtré")], [1, Locale.t("Sans bordure")], [2, Locale.t("Plein écran")]]:
		var mode_id: int = int(pair[0])
		var mb := Button.new()
		mb.text = str(pair[1])
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mb.focus_mode = Control.FOCUS_NONE
		mb.add_theme_font_size_override("font_size", 12)
		mb.pressed.connect(func() -> void:
			if _syncing_ui:
				return
			var sm := _get_settings_manager()
			if sm != null:
				sm.set_window_mode(mode_id)
			_refresh_window_mode_buttons(mode_id)
			UiAudio.play(&"click")
		)
		wm_row.add_child(mb)
		_window_mode_buttons[mode_id] = mb

	var scale_row := _make_slider_row(Locale.t("Échelle de l'interface"), 85.0, 125.0, 5.0)
	_ui_scale_slider = scale_row["slider"]
	_ui_scale_slider.tick_count = 9
	_ui_scale_slider.ticks_on_borders = true
	_ui_scale_value_lbl = scale_row["value_label"]
	_ui_scale_slider.value_changed.connect(func(v: float) -> void:
		_update_value_labels()
		if _syncing_ui:
			return
		var sm := _get_settings_manager()
		if sm != null:
			sm.set_ui_scale(v / 100.0)
	)
	_general_page.add_child(scale_row["row"])

	_general_page.add_child(_make_divider())

	# Audio section.
	_general_page.add_child(_make_section_label(Locale.t("AUDIO")))
	var master_row := _make_slider_row(Locale.t("Volume général"), 0.0, 100.0, 1.0)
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
	_general_page.add_child(master_row["row"])

	var music_row := _make_slider_row(Locale.t("Musique"), 0.0, 100.0, 1.0)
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
	_general_page.add_child(music_row["row"])

	var sfx_row := _make_slider_row(Locale.t("Effets sonores"), 0.0, 100.0, 1.0)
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
	_general_page.add_child(sfx_row["row"])
	_audio_alerts = _make_checkbox(Locale.t("Alertes sonores de production"))
	_audio_alerts.toggled.connect(func(enabled: bool) -> void:
		var sm := _get_settings_manager()
		if sm != null:
			sm.audio_alerts = enabled
	)
	_general_page.add_child(_audio_alerts)

	_general_page.add_child(_make_divider())

	# Camera section.
	_general_page.add_child(_make_section_label(Locale.t("CAMÉRA")))
	var cam_row := _make_slider_row(Locale.t("Vitesse de la caméra"), float(CAMERA_LEVEL_MIN), float(CAMERA_LEVEL_MAX), 1.0)
	_camera_slider = cam_row["slider"]
	_camera_slider.tick_count = CAMERA_LEVEL_MAX
	_camera_slider.ticks_on_borders = true
	_camera_value_lbl = cam_row["value_label"]
	_camera_slider.value_changed.connect(func(v: float) -> void:
		_update_value_labels()
		if _syncing_ui:
			return
		var sm := _get_settings_manager()
		if sm != null:
			sm.set_camera_pan_speed(_camera_level_to_speed(int(round(v))))
	)
	_general_page.add_child(cam_row["row"])

	_general_page.add_child(_make_divider())

	# Gameplay section.
	_general_page.add_child(_make_section_label(Locale.t("PARTIE")))
	_autosave_check = _make_checkbox(Locale.t("Sauvegarde automatique (à chaque palier du monument)"))
	_autosave_check.toggled.connect(func(pressed: bool) -> void:
		if _syncing_ui:
			return
		var sm := _get_settings_manager()
		if sm != null:
			sm.set_autosave_enabled(pressed)
	)
	_general_page.add_child(_autosave_check)

	# ===== TAB 1: CONTROLS =====
	_controls_page = VBoxContainer.new()
	_controls_page.visible = false
	_controls_page.add_theme_constant_override("separation", 8)
	vbox.add_child(_controls_page)

	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 6)
	_controls_page.add_child(preset_row)

	var az_btn := Button.new()
	az_btn.text = "AZERTY (ZQSD)"
	az_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	az_btn.focus_mode = Control.FOCUS_NONE
	Art.style(az_btn, "lapis", 34)
	az_btn.pressed.connect(func() -> void:
		_cancel_rebind()
		var sm := _get_settings_manager()
		if sm != null:
			sm.apply_keyboard_layout(&"azerty")
		_refresh_keybind_buttons()
		UiAudio.play(&"click")
	)
	preset_row.add_child(az_btn)

	var qw_btn := Button.new()
	qw_btn.text = "QWERTY (WASD)"
	qw_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	qw_btn.focus_mode = Control.FOCUS_NONE
	Art.style(qw_btn, "lapis", 34)
	qw_btn.pressed.connect(func() -> void:
		_cancel_rebind()
		var sm := _get_settings_manager()
		if sm != null:
			sm.apply_keyboard_layout(&"qwerty")
		_refresh_keybind_buttons()
		UiAudio.play(&"click")
	)
	preset_row.add_child(qw_btn)

	var rst_btn := Button.new()
	rst_btn.text = Locale.t("Réinitialiser")
	rst_btn.focus_mode = Control.FOCUS_NONE
	Art.style(rst_btn, "clay", 34)
	rst_btn.pressed.connect(func() -> void:
		_cancel_rebind()
		var sm := _get_settings_manager()
		if sm != null:
			sm.reset_keybindings()
		_refresh_keybind_buttons()
		UiAudio.play(&"click")
	)
	preset_row.add_child(rst_btn)

	_rebind_hint_lbl = Label.new()
	_rebind_hint_lbl.text = Locale.t("Cliquez sur une touche pour la modifier (les flèches restent toujours actives).")
	_rebind_hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rebind_hint_lbl.add_theme_font_size_override("font_size", 12)
	_rebind_hint_lbl.add_theme_color_override("font_color", Color(0.86, 0.80, 0.66))
	_controls_page.add_child(_rebind_hint_lbl)

	var kb_scroll := ScrollContainer.new()
	kb_scroll.custom_minimum_size = Vector2(0, 320)
	kb_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_controls_page.add_child(kb_scroll)

	var kb_list := VBoxContainer.new()
	kb_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kb_list.add_theme_constant_override("separation", 5)
	kb_scroll.add_child(kb_list)

	var sm_ref := _get_settings_manager()
	var order: Array = sm_ref.KEYBINDING_ORDER if sm_ref != null else []
	var labels: Dictionary = sm_ref.KEYBINDING_LABELS_FR if sm_ref != null else {}
	for action in order:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var lbl := Label.new()
		lbl.text = Locale.t(str(labels.get(action, String(action))))
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 13)
		lbl.add_theme_color_override("font_color", Color(0.96, 0.91, 0.80))
		row.add_child(lbl)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(128, 30)
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 12)
		var act_id: StringName = action
		btn.pressed.connect(func() -> void:
			_begin_rebind(act_id)
		)
		row.add_child(btn)
		kb_list.add_child(row)
		_keybind_buttons[act_id] = btn

	vbox.add_child(_make_divider())

	# Footer buttons.
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 10)
	vbox.add_child(footer)

	var apply_btn := Button.new()
	apply_btn.text = Locale.t("Appliquer")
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
	close_btn.text = Locale.t("Fermer")
	close_btn.focus_mode = Control.FOCUS_NONE
	Art.style(close_btn, "lapis", 42)
	close_btn.pressed.connect(func() -> void:
		close_menu(true)
	)
	footer.add_child(close_btn)

	_switch_tab(0)


func _make_tab_button(label_text: String, tab_idx: int) -> Button:
	var b := Button.new()
	b.text = label_text
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 13)
	b.pressed.connect(func() -> void:
		_switch_tab(tab_idx)
		UiAudio.play(&"click")
	)
	return b


func _switch_tab(tab_idx: int) -> void:
	_cancel_rebind()
	if _general_page != null:
		_general_page.visible = (tab_idx == 0)
	if _controls_page != null:
		_controls_page.visible = (tab_idx == 1)
	if _tab_general_btn != null:
		_tab_general_btn.add_theme_stylebox_override("normal", _style_tab_active if tab_idx == 0 else _style_tab_idle)
		_tab_general_btn.add_theme_color_override("font_color", KemetTheme.LAPIS_DEEP if tab_idx == 0 else Color(0.95, 0.90, 0.78))
	if _tab_controls_btn != null:
		_tab_controls_btn.add_theme_stylebox_override("normal", _style_tab_active if tab_idx == 1 else _style_tab_idle)
		_tab_controls_btn.add_theme_color_override("font_color", KemetTheme.LAPIS_DEEP if tab_idx == 1 else Color(0.95, 0.90, 0.78))


func _begin_rebind(action: StringName) -> void:
	_rebinding_action = action
	UiAudio.play(&"click")
	if _rebind_hint_lbl != null:
		_rebind_hint_lbl.text = "Appuyez sur la nouvelle touche souhaitée (Échap pour annuler)..."
		_rebind_hint_lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	_refresh_keybind_buttons()


func _cancel_rebind() -> void:
	_rebinding_action = &""
	if _rebind_hint_lbl != null:
		_rebind_hint_lbl.text = "Cliquez sur une touche pour la modifier (les flèches restent toujours actives)."
		_rebind_hint_lbl.add_theme_color_override("font_color", Color(0.86, 0.80, 0.66))
	_refresh_keybind_buttons()


func _refresh_keybind_buttons() -> void:
	var sm := _get_settings_manager()
	for action in _keybind_buttons:
		var btn: Button = _keybind_buttons[action]
		if action == _rebinding_action:
			btn.text = "Appuyez..."
			btn.add_theme_stylebox_override("normal", _style_tab_active)
			btn.add_theme_color_override("font_color", KemetTheme.LAPIS_DEEP)
		else:
			var kc := int(sm.get_key_for_action(action)) if sm != null else 0
			btn.text = sm.get_key_display_name(kc) if sm != null else "—"
			btn.add_theme_stylebox_override("normal", _style_tab_idle)
			btn.add_theme_color_override("font_color", Color(0.98, 0.88, 0.56))


func _refresh_lang_buttons(active_lang: String) -> void:
	for lcode in _lang_buttons:
		var btn: Button = _lang_buttons[lcode]
		var is_active := (str(lcode) == active_lang)
		btn.add_theme_stylebox_override("normal", _style_tab_active if is_active else _style_tab_idle)
		btn.add_theme_color_override("font_color", KemetTheme.LAPIS_DEEP if is_active else Color(0.95, 0.90, 0.78))


func _refresh_window_mode_buttons(active_mode: int) -> void:
	for mode_id in _window_mode_buttons:
		var btn: Button = _window_mode_buttons[mode_id]
		var is_active := (int(mode_id) == active_mode)
		btn.add_theme_stylebox_override("normal", _style_tab_active if is_active else _style_tab_idle)
		btn.add_theme_color_override("font_color", KemetTheme.LAPIS_DEEP if is_active else Color(0.95, 0.90, 0.78))


func _update_value_labels() -> void:
	if _ui_scale_value_lbl != null and _ui_scale_slider != null:
		_ui_scale_value_lbl.text = "%d %%" % int(round(_ui_scale_slider.value))
	if _master_value_lbl != null:
		_master_value_lbl.text = "%d %%" % int(round(_master_slider.value))
	if _music_value_lbl != null:
		_music_value_lbl.text = "%d %%" % int(round(_music_slider.value))
	if _sfx_value_lbl != null:
		_sfx_value_lbl.text = "%d %%" % int(round(_sfx_slider.value))
	if _camera_value_lbl != null:
		_camera_value_lbl.text = "%d / %d" % [int(round(_camera_slider.value)), CAMERA_LEVEL_MAX]


static func _camera_level_to_speed(level: int) -> float:
	var t := float(clampi(level, CAMERA_LEVEL_MIN, CAMERA_LEVEL_MAX) - CAMERA_LEVEL_MIN) / float(CAMERA_LEVEL_MAX - CAMERA_LEVEL_MIN)
	return lerpf(CAMERA_SPEED_MIN, CAMERA_SPEED_MAX, t)


static func _camera_speed_to_level(speed: float) -> int:
	var t := clampf((speed - CAMERA_SPEED_MIN) / maxf(1.0, CAMERA_SPEED_MAX - CAMERA_SPEED_MIN), 0.0, 1.0)
	return clampi(int(round(lerpf(float(CAMERA_LEVEL_MIN), float(CAMERA_LEVEL_MAX), t))), CAMERA_LEVEL_MIN, CAMERA_LEVEL_MAX)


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

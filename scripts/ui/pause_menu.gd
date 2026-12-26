class_name PauseMenu
extends Control

signal resume_requested()
signal save_requested()
signal load_requested()
signal new_game_requested()
signal main_menu_requested()
signal quit_requested()

const OPTIONS_SCENE := preload("res://scenes/ui/options_menu.tscn")

var has_unsaved_changes: bool = false

var _main_panel: PanelContainer
var _feedback_label: Label
var _load_button: Button

var _confirm_overlay: Control
var _confirm_message_label: Label
var _pending_confirm_action: Callable

var _options_menu: OptionsMenu

var _style_btn: StyleBoxFlat
var _style_btn_hover: StyleBoxFlat
var _style_cta: StyleBoxFlat
var _style_danger: StyleBoxFlat
var _style_disabled: StyleBoxFlat


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = KemetTheme.get_theme()
	_init_styles()
	_build_ui()


func open_menu(p_has_unsaved_changes: bool) -> void:
	has_unsaved_changes = p_has_unsaved_changes
	_clear_feedback()
	_confirm_overlay.visible = false
	_options_menu.visible = false
	_main_panel.visible = true
	_refresh_load_button()
	KemetTheme.animate_show(self, 0.16)


func close_menu() -> void:
	_confirm_overlay.visible = false
	_options_menu.visible = false
	visible = false


func is_options_open() -> bool:
	return _options_menu != null and _options_menu.visible


func is_confirm_open() -> bool:
	return _confirm_overlay != null and _confirm_overlay.visible


func handle_escape() -> void:
	if is_options_open():
		_options_menu.close_menu(true)
		return
	if is_confirm_open():
		_confirm_overlay.visible = false
		_main_panel.visible = true
		return
	resume_requested.emit()


func show_feedback(message_fr: String, is_success: bool = true) -> void:
	if _feedback_label == null:
		return
	_feedback_label.text = message_fr
	_feedback_label.add_theme_color_override("font_color", Color(0.45, 0.90, 0.58) if is_success else Color(0.96, 0.72, 0.34))
	_feedback_label.visible = true
	_refresh_load_button()


func _clear_feedback() -> void:
	if _feedback_label != null:
		_feedback_label.text = ""
		_feedback_label.visible = false


func _refresh_load_button() -> void:
	if _load_button == null:
		return
	var save_exists := SaveManager.has_save()
	_load_button.modulate = Color.WHITE if save_exists else Color(0.72, 0.68, 0.62, 0.85)


func _init_styles() -> void:
	_style_btn = KemetTheme.make_box(KemetTheme.LAPIS_BASE, KemetTheme.GOLD_DIM, 9, 2, 16, 9, 4, Vector2(0, 2))
	_style_btn_hover = KemetTheme.make_box(KemetTheme.LAPIS_LIGHT, KemetTheme.GOLD_BRIGHT, 9, 2, 16, 9, 6, Vector2(0, 3))
	_style_cta = KemetTheme.make_box(KemetTheme.GOLD_BASE, KemetTheme.GOLD_BRIGHT, 9, 2, 16, 9, 6, Vector2(0, 2))
	_style_danger = KemetTheme.make_box(KemetTheme.TERRACOTTA_DARK, KemetTheme.TERRACOTTA, 9, 2, 16, 9, 4, Vector2(0, 2))
	_style_disabled = KemetTheme.make_box(Color(0.11, 0.16, 0.21, 0.78), Color(0.32, 0.36, 0.40, 0.65), 9, 1, 16, 9, 0)
	_style_disabled.border_color = Color(0.38, 0.32, 0.24)


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.08, 0.05, 0.03, 0.58)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_main_panel = PanelContainer.new()
	_main_panel.custom_minimum_size = Vector2(330, 0)
	_main_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.17, 0.12, 0.08, 0.97), Color(0.90, 0.73, 0.35), 12, 22, 18))
	center.add_child(_main_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 9)
	_main_panel.add_child(vbox)

	var title := Label.new()
	title.text = "Menu — Pause"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color(0.99, 0.92, 0.72))
	title.add_theme_font_size_override("font_size", 21)
	vbox.add_child(title)

	_feedback_label = Label.new()
	_feedback_label.visible = false
	_feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback_label.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_feedback_label)

	vbox.add_child(_make_divider())

	_add_menu_button(vbox, "Reprendre", _style_cta, func() -> void:
		resume_requested.emit()
	)
	_add_menu_button(vbox, "Sauvegarder", _style_btn, func() -> void:
		save_requested.emit()
	)
	_load_button = _add_menu_button(vbox, "Charger", _style_btn, func() -> void:
		load_requested.emit()
	)
	_add_menu_button(vbox, "Options", _style_btn, func() -> void:
		_main_panel.visible = false
		_options_menu.open_menu()
	)

	vbox.add_child(_make_divider())

	_add_menu_button(vbox, "Nouvelle partie", _style_btn, func() -> void:
		_show_confirm(
			"Lancer une nouvelle partie ?\nLa progression non sauvegardée sera perdue.",
			func() -> void:
				new_game_requested.emit()
		)
	)
	_add_menu_button(vbox, "Menu principal", _style_btn, func() -> void:
		if has_unsaved_changes:
			_show_confirm(
				"Retourner au menu principal ?\nDes modifications n'ont pas été sauvegardées.",
				func() -> void:
					main_menu_requested.emit()
			)
		else:
			main_menu_requested.emit()
	)
	_add_menu_button(vbox, "Quitter", _style_danger, func() -> void:
		if has_unsaved_changes:
			_show_confirm(
				"Quitter Kemet ?\nDes modifications n'ont pas été sauvegardées.",
				func() -> void:
					quit_requested.emit()
			)
		else:
			quit_requested.emit()
	)

	# Confirmation sub-panel.
	_build_confirm_dialog()

	# Reusable OptionsMenu overlay.
	_options_menu = OPTIONS_SCENE.instantiate() as OptionsMenu
	_options_menu.visible = false
	_options_menu.closed.connect(func() -> void:
		_main_panel.visible = true
	)
	add_child(_options_menu)


func _build_confirm_dialog() -> void:
	_confirm_overlay = CenterContainer.new()
	_confirm_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm_overlay.visible = false
	add_child(_confirm_overlay)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(390, 0)
	panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.18, 0.12, 0.08, 0.98), Color(0.94, 0.72, 0.30), 12, 22, 18))
	_confirm_overlay.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	var hdr := Label.new()
	hdr.text = "Confirmation"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_color_override("font_color", Color(0.99, 0.88, 0.56))
	hdr.add_theme_font_size_override("font_size", 18)
	vbox.add_child(hdr)

	_confirm_message_label = Label.new()
	_confirm_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_message_label.add_theme_color_override("font_color", Color(0.96, 0.91, 0.82))
	_confirm_message_label.add_theme_font_size_override("font_size", 14)
	vbox.add_child(_confirm_message_label)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	vbox.add_child(row)

	var cancel_btn := Button.new()
	cancel_btn.text = "Annuler"
	cancel_btn.focus_mode = Control.FOCUS_NONE
	cancel_btn.custom_minimum_size = Vector2(124, 34)
	cancel_btn.add_theme_color_override("font_color", Color(0.96, 0.91, 0.80))
	cancel_btn.add_theme_stylebox_override("normal", _style_btn)
	cancel_btn.add_theme_stylebox_override("hover", _style_btn_hover)
	cancel_btn.pressed.connect(func() -> void:
		_confirm_overlay.visible = false
		_main_panel.visible = true
	)
	row.add_child(cancel_btn)

	var confirm_btn := Button.new()
	confirm_btn.text = "Confirmer"
	confirm_btn.focus_mode = Control.FOCUS_NONE
	confirm_btn.custom_minimum_size = Vector2(124, 34)
	confirm_btn.add_theme_color_override("font_color", Color(1.0, 0.96, 0.84))
	confirm_btn.add_theme_stylebox_override("normal", _style_cta)
	confirm_btn.add_theme_stylebox_override("hover", _style_btn_hover)
	confirm_btn.pressed.connect(func() -> void:
		UiAudio.play(&"confirm")
		_confirm_overlay.visible = false
		if _pending_confirm_action.is_valid():
			_pending_confirm_action.call()
	)
	row.add_child(confirm_btn)


func _show_confirm(message_fr: String, on_confirm: Callable) -> void:
	UiAudio.play(&"open")
	_confirm_message_label.text = message_fr
	_pending_confirm_action = on_confirm
	_main_panel.visible = false
	_confirm_overlay.visible = true


func _add_menu_button(parent: VBoxContainer, text: String, normal_style: StyleBoxFlat, callback: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 15)
	btn.add_theme_color_override("font_color", Color(0.98, 0.94, 0.84))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.98, 0.90))
	btn.add_theme_stylebox_override("normal", normal_style)
	btn.add_theme_stylebox_override("hover", _style_btn_hover)
	btn.add_theme_stylebox_override("pressed", _style_cta)
	btn.pressed.connect(callback)
	parent.add_child(btn)
	return btn


func _make_divider() -> HSeparator:
	var sep := HSeparator.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.55, 0.43, 0.24, 0.55)
	sb.content_margin_top = 1
	sb.content_margin_bottom = 1
	sep.add_theme_stylebox_override("separator", sb)
	return sep


func _make_panel_style(_bg: Color, border: Color, radius: int, pad_x: int, pad_y: int) -> StyleBoxFlat:
	return KemetTheme.make_box(KemetTheme.LAPIS_DARK, border, radius, 2, pad_x, pad_y, 18, Vector2(0, 6))

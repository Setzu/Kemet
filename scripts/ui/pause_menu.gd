class_name PauseMenu
extends Control

signal resume_requested()
signal help_requested()
signal save_requested()
signal load_requested()
signal new_game_requested()
signal main_menu_requested()
signal quit_requested()

const Art := preload("res://scripts/ui/menu_art.gd")
const OPTIONS_SCENE := preload("res://scenes/ui/options_menu.tscn")

var has_unsaved_changes: bool = false

var _main_panel: PanelContainer
var _feedback_label: Label
var _load_button: Button

var _confirm_overlay: Control
var _confirm_message_label: Label
var _pending_confirm_action: Callable

var _options_menu: OptionsMenu


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = KemetTheme.get_theme()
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


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.015, 0.05, 0.095, 0.66)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_main_panel = PanelContainer.new()
	_main_panel.custom_minimum_size.x = 404
	Art.frame(_main_panel)
	center.add_child(_main_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 9)
	_main_panel.add_child(vbox)

	vbox.add_child(Art.logo(73))
	vbox.add_child(Art.heading(Locale.t("Partie en pause"), 21))

	_feedback_label = Label.new()
	_feedback_label.visible = false
	_feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback_label.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_feedback_label)

	vbox.add_child(KemetTheme.make_ornament_divider())

	Art.action(vbox, Locale.t("Reprendre"), resume_requested.emit, "gold", 48)
	var saves := HBoxContainer.new()
	saves.add_theme_constant_override("separation", 8)
	vbox.add_child(saves)
	Art.action(saves, Locale.t("Sauvegarder"), save_requested.emit, "lapis", 42)
	_load_button = Art.action(saves, Locale.t("Charger"), load_requested.emit, "lapis", 42)
	Art.action(vbox, Locale.t("Options"), func() -> void:
		_main_panel.visible = false
		_options_menu.open_menu()
	)
	Art.action(vbox, Locale.t("Aide & raccourcis (F1)"), help_requested.emit)

	vbox.add_child(KemetTheme.make_ornament_divider())

	Art.action(vbox, Locale.t("Nouvelle partie"), func() -> void:
		_show_confirm(
			Locale.t("Lancer une nouvelle partie ?\nLa progression non sauvegardée sera perdue."),
			func() -> void:
				new_game_requested.emit()
		)
	)
	Art.action(vbox, Locale.t("Menu principal"), func() -> void:
		if has_unsaved_changes:
			_show_confirm(
				Locale.t("Retourner au menu principal ?\nDes modifications n'ont pas été sauvegardées."),
				func() -> void:
					main_menu_requested.emit()
			)
		else:
			main_menu_requested.emit()
	)
	Art.action(vbox, Locale.t("Quitter"), func() -> void:
		if has_unsaved_changes:
			_show_confirm(
				Locale.t("Quitter Kemet ?\nDes modifications n'ont pas été sauvegardées."),
				func() -> void:
					quit_requested.emit()
			)
		else:
			quit_requested.emit()
	, "clay")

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
	Art.frame(panel)
	_confirm_overlay.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	vbox.add_child(Art.heading("Confirmation", 21))
	vbox.add_child(KemetTheme.make_ornament_divider())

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
	cancel_btn.text = Locale.t("Annuler")
	cancel_btn.focus_mode = Control.FOCUS_NONE
	cancel_btn.custom_minimum_size = Vector2(124, 34)
	Art.style(cancel_btn, "lapis", 42)
	cancel_btn.pressed.connect(func() -> void:
		_confirm_overlay.visible = false
		_main_panel.visible = true
	)
	row.add_child(cancel_btn)

	var confirm_btn := Button.new()
	confirm_btn.text = Locale.t("Confirmer")
	confirm_btn.focus_mode = Control.FOCUS_NONE
	confirm_btn.custom_minimum_size = Vector2(124, 34)
	Art.style(confirm_btn, "gold", 42)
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

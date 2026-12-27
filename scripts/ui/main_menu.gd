class_name MainMenu
extends Control

const GAME_SCENE_PATH: String = "res://scenes/main.tscn"
const OPTIONS_SCENE := preload("res://scenes/ui/options_menu.tscn")
const BACKGROUND := preload("res://assets/ui/nile_panorama.png")

const Art := preload("res://scripts/ui/menu_art.gd")

var _continue_btn: Button
var _new_game_btn: Button
var _seed_input: LineEdit
var _selected_mode_preset: StringName = &"standard"
var _mode_events_enabled: bool = true
var _mode_buttons: Dictionary = {}
var _status_label: Label
var _menu_card: PanelContainer
var _options_menu: OptionsMenu

var _home: VBoxContainer
var _setup: VBoxContainer


func _ready() -> void:
	add_child(preload("res://scripts/view/ambient_audio.gd").new())
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = KemetTheme.get_theme()
	var breeze := ShaderMaterial.new()
	breeze.shader = preload("res://assets/ui/nile_breeze.gdshader")
	material = breeze
	resized.connect(queue_redraw)
	_build_ui()
	refresh_save_state()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.keycode == KEY_ESCAPE:
			if _options_menu.visible:
				_options_menu.close_menu(true)
			elif _setup.visible:
				_toggle_setup(false)


func refresh_save_state() -> void:
	var has_save := SaveManager.has_save()
	_continue_btn.visible = has_save
	Art.style(_new_game_btn, "lapis" if has_save else "gold", 48)


func _toggle_setup(enabled: bool) -> void:
	_status_label.hide()
	_home.visible = not enabled
	_setup.visible = enabled
	if not enabled:
		_new_game_btn.grab_focus()


func start_new_game() -> void:
	UiAudio.play(&"load")
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null:
		sm.pending_load_save = false
		var seed_txt := _seed_input.text if _seed_input != null else ""
		sm.pending_world_seed = WorldGenerator.parse_seed_string(seed_txt) if not seed_txt.strip_edges().is_empty() else 0
		var cfg := preload("res://scripts/data/game_mode_config.gd").new()
		cfg.apply_preset(_selected_mode_preset)
		cfg.events_enabled = _mode_events_enabled
		sm.pending_game_mode = cfg.to_dict()
	get_tree().change_scene_to_file(GAME_SCENE_PATH)


func continue_or_load_game() -> void:
	if not SaveManager.has_save():
		UiAudio.play(&"denied")
		_show_status("Aucune sauvegarde disponible.", false)
		return
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null:
		sm.pending_load_save = true
	get_tree().change_scene_to_file(GAME_SCENE_PATH)


func open_options() -> void:
	if _options_menu != null:
		_menu_card.get_parent().hide()
		_options_menu.open_menu()


func _show_status(msg: String, is_ok: bool = true) -> void:
	if _status_label == null:
		return
	_status_label.text = msg
	_status_label.add_theme_color_override("font_color", Color(0.46, 0.90, 0.60) if is_ok else Color(0.96, 0.72, 0.34))
	_status_label.visible = true


func _build_ui() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var stack := VBoxContainer.new()
	stack.custom_minimum_size.x = 510
	stack.add_theme_constant_override("separation", 6)
	center.add_child(stack)
	stack.add_child(Art.logo(166))
	var subtitle := Art.heading("LES CHEMINS DU NIL", 19)
	var lettering := FontVariation.new()
	lettering.base_font = KemetTheme.get_title_font()
	lettering.spacing_glyph = 3
	subtitle.add_theme_font_override("font", lettering)
	stack.add_child(subtitle)
	stack.add_spacer(false).custom_minimum_size.y = 12

	_menu_card = PanelContainer.new()
	_menu_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_menu_card.custom_minimum_size.x = 354
	Art.frame(_menu_card)
	stack.add_child(_menu_card)
	var content := VBoxContainer.new()
	_menu_card.add_child(content)
	_status_label = Label.new()
	_status_label.hide()
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override("font_size", 13)
	content.add_child(_status_label)

	_home = VBoxContainer.new()
	_home.add_theme_constant_override("separation", 8)
	content.add_child(_home)
	_continue_btn = Art.action(_home, "Continuer", continue_or_load_game, "gold", 48)
	_new_game_btn = Art.action(_home, "Nouvelle partie", _toggle_setup.bind(true))
	Art.action(_home, "Options", open_options, "lapis", 48)
	_home.add_child(KemetTheme.make_ornament_divider(KemetTheme.GOLD_DIM))
	Art.action(_home, "Quitter", get_tree().quit, "clay", 44)

	_setup = VBoxContainer.new()
	_setup.hide()
	_setup.add_theme_constant_override("separation", 10)
	content.add_child(_setup)
	_setup.add_child(Art.heading("Nouvelle partie", 21))
	_setup.add_child(KemetTheme.make_ornament_divider(KemetTheme.GOLD_DIM))
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 6)
	_setup.add_child(mode_row)
	for pair in [[&"peaceful", "Paisible"], [&"standard", "Standard"], [&"hard", "Difficile"]]:
		var mb := Button.new()
		mb.text = str(pair[1])
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mb.focus_mode = Control.FOCUS_NONE
		mb.add_theme_font_size_override("font_size", 12)
		var pid: StringName = pair[0]
		mb.pressed.connect(func() -> void:
			_selected_mode_preset = pid
			for k in _mode_buttons:
				(_mode_buttons[k] as Button).theme_type_variation = &"GoldAction" if (k == _selected_mode_preset) else &""
		)
		mode_row.add_child(mb)
		_mode_buttons[pid] = mb
	(_mode_buttons[&"standard"] as Button).theme_type_variation = &"GoldAction"

	# Optional World Seed selector for reproducible procedural worlds
	var seed_row := HBoxContainer.new()
	seed_row.add_theme_constant_override("separation", 6)
	_setup.add_child(seed_row)

	_seed_input = LineEdit.new()
	_seed_input.placeholder_text = "Graine du monde (aléatoire)"
	_seed_input.tooltip_text = "Laissez vide pour un monde aléatoire, ou saisissez un nombre / mot-clé."
	_seed_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seed_input.add_theme_font_size_override("font_size", 13)
	_seed_input.add_theme_color_override("font_color", KemetTheme.TEXT_ON_IVORY)
	_seed_input.add_theme_color_override("font_placeholder_color", KemetTheme.TEXT_ON_IVORY_MUTED)
	_seed_input.add_theme_stylebox_override("normal", KemetTheme.make_box(KemetTheme.IVORY_LIGHT, KemetTheme.GOLD_DIM, 8, 1, 10, 6, 0))
	_seed_input.add_theme_stylebox_override("focus", KemetTheme.make_box(KemetTheme.IVORY_HOVER, KemetTheme.GOLD_BRIGHT, 8, 2, 10, 6, 0))
	seed_row.add_child(_seed_input)

	var rand_seed_btn := Button.new()
	rand_seed_btn.text = "Aléa"
	rand_seed_btn.tooltip_text = "Générer une graine aléatoire"
	rand_seed_btn.add_theme_font_size_override("font_size", 12)
	KemetTheme.bind_button_feel(rand_seed_btn)
	rand_seed_btn.pressed.connect(func() -> void:
		_seed_input.text = str(WorldGenerator.parse_seed_string(""))
	)
	seed_row.add_child(rand_seed_btn)

	Art.action(_setup, "Fonder la cité", start_new_game, "gold")
	Art.action(_setup, "Retour", _toggle_setup.bind(false), "lapis", 40)

	_options_menu = OPTIONS_SCENE.instantiate() as OptionsMenu
	_options_menu.visible = false
	_options_menu.closed.connect(func() -> void:
		_menu_card.get_parent().show()
	)
	add_child(_options_menu)


func _draw() -> void:
	# Keep the horizon and pyramid tip in view when cropping for ultrawide screens.
	var native := BACKGROUND.get_size()
	var scaled := native * maxf(size.x / native.x, size.y / native.y)
	var origin := (size - scaled) * Vector2(0.5, 0.1)
	draw_texture_rect(BACKGROUND, Rect2(origin, scaled), false)

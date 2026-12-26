class_name MainMenu
extends Control

const GAME_SCENE_PATH: String = "res://scenes/main.tscn"
const OPTIONS_SCENE := preload("res://scenes/ui/options_menu.tscn")
const BACKGROUND := preload("res://assets/ui/nile_panorama.png")

var _continue_btn: Button
var _new_game_btn: Button
var _seed_input: LineEdit
var _selected_mode_preset: StringName = &"standard"
var _mode_events_enabled: bool = true
var _mode_buttons: Dictionary = {}
var _status_label: Label
var _menu_card: PanelContainer
var _options_menu: OptionsMenu

var _style_btn: StyleBoxFlat
var _style_btn_hover: StyleBoxFlat
var _style_cta: StyleBoxFlat
var _style_danger: StyleBoxFlat
var _style_disabled: StyleBoxFlat


func _ready() -> void:
	add_child(preload("res://scripts/view/ambient_audio.gd").new())
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = KemetTheme.get_theme()
	resized.connect(queue_redraw)
	_init_styles()
	_build_ui()
	refresh_save_state()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.keycode == KEY_ESCAPE and _options_menu != null and _options_menu.visible:
			_options_menu.close_menu(true)


func refresh_save_state() -> void:
	var has_save := SaveManager.has_save()
	if _continue_btn != null:
		_continue_btn.disabled = not has_save
		if has_save:
			_continue_btn.add_theme_stylebox_override("normal", _style_cta)
			_continue_btn.add_theme_color_override("font_color", Color(1.0, 0.96, 0.84))
		else:
			_continue_btn.add_theme_stylebox_override("disabled", _style_disabled)
			_continue_btn.add_theme_color_override("font_disabled_color", Color(0.58, 0.53, 0.45))

	if _new_game_btn != null:
		_new_game_btn.add_theme_stylebox_override("normal", _style_btn if has_save else _style_cta)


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
		_menu_card.visible = false
		_options_menu.open_menu()


func _show_status(msg: String, is_ok: bool = true) -> void:
	if _status_label == null:
		return
	_status_label.text = msg
	_status_label.add_theme_color_override("font_color", Color(0.46, 0.90, 0.60) if is_ok else Color(0.96, 0.72, 0.34))
	_status_label.visible = true


func _init_styles() -> void:
	_style_btn = KemetTheme.make_box(KemetTheme.LAPIS_BASE, KemetTheme.GOLD_DIM, 10, 2, 18, 10, 5, Vector2(0, 2))
	_style_btn_hover = KemetTheme.make_box(KemetTheme.LAPIS_LIGHT, KemetTheme.GOLD_BRIGHT, 10, 2, 18, 10, 7, Vector2(0, 3))
	_style_cta = KemetTheme.make_box(KemetTheme.GOLD_BASE, KemetTheme.GOLD_BRIGHT, 10, 2, 18, 10, 7, Vector2(0, 2))
	_style_danger = KemetTheme.make_box(KemetTheme.TERRACOTTA_DARK, KemetTheme.TERRACOTTA, 10, 2, 18, 10, 5, Vector2(0, 2))
	_style_disabled = KemetTheme.make_box(Color(0.11, 0.16, 0.21, 0.75), Color(0.32, 0.36, 0.40, 0.65), 10, 1, 18, 10, 0)


func _build_ui() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_menu_card = PanelContainer.new()
	_menu_card.custom_minimum_size = Vector2(360, 0)
	_menu_card.add_theme_stylebox_override("panel", _make_panel_style(Color(0.16, 0.11, 0.08, 0.94), Color(0.90, 0.73, 0.35), 14, 28, 24))
	center.add_child(_menu_card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_menu_card.add_child(vbox)

	# Title & subtitle.
	var title := Label.new()
	title.text = "KEMET"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color(0.98, 0.82, 0.34))
	title.add_theme_color_override("font_shadow_color", Color(0.08, 0.04, 0.02, 0.85))
	title.add_theme_constant_override("shadow_offset_x", 2)
	title.add_theme_constant_override("shadow_offset_y", 3)
	title.add_theme_font_size_override("font_size", 46)
	vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Les Chemins du Nil"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_color_override("font_color", Color(0.92, 0.85, 0.69))
	subtitle.add_theme_font_size_override("font_size", 16)
	vbox.add_child(subtitle)

	var sep := HSeparator.new()
	var sep_sb := StyleBoxFlat.new()
	sep_sb.bg_color = Color(0.76, 0.60, 0.30, 0.65)
	sep_sb.content_margin_top = 2
	sep_sb.content_margin_bottom = 2
	sep.add_theme_stylebox_override("separator", sep_sb)
	vbox.add_child(sep)

	_status_label = Label.new()
	_status_label.visible = false
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_status_label)

	_continue_btn = _add_btn(vbox, "Continuer", _style_cta, continue_or_load_game)
	_new_game_btn = _add_btn(vbox, "Nouvelle partie", _style_btn, start_new_game)

	# Phase 11 Game Mode preset selector (Paisible / Standard / Difficile)
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 6)
	vbox.add_child(mode_row)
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
	vbox.add_child(seed_row)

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

	_add_btn(vbox, "Charger", _style_btn, continue_or_load_game)
	_add_btn(vbox, "Options", _style_btn, open_options)
	_add_btn(vbox, "Quitter", _style_danger, func() -> void:
		get_tree().quit()
	)

	# Bottom subtle footer.
	var footer := Label.new()
	footer.text = "Kemet • Prototype d'automatisation en Égypte antique"
	footer.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	footer.offset_top = -34
	footer.offset_bottom = -10
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_theme_color_override("font_color", Color("ffe9b9"))
	footer.add_theme_color_override("font_outline_color", KemetTheme.LAPIS_DARK)
	footer.add_theme_constant_override("outline_size", 4)
	footer.add_theme_font_size_override("font_size", 12)
	add_child(footer)

	# Reusable OptionsMenu overlay.
	_options_menu = OPTIONS_SCENE.instantiate() as OptionsMenu
	_options_menu.visible = false
	_options_menu.closed.connect(func() -> void:
		_menu_card.visible = true
	)
	add_child(_options_menu)


func _add_btn(parent: VBoxContainer, text: String, normal_style: StyleBoxFlat, callback: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 16)
	btn.add_theme_color_override("font_color", Color(0.98, 0.94, 0.84))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.98, 0.90))
	btn.add_theme_stylebox_override("normal", normal_style)
	btn.add_theme_stylebox_override("hover", _style_btn_hover)
	btn.add_theme_stylebox_override("pressed", _style_cta)
	btn.pressed.connect(callback)
	parent.add_child(btn)
	return btn


func _draw() -> void:
	# Keep the horizon and pyramid tip in view when cropping for ultrawide screens.
	var native := BACKGROUND.get_size()
	var scaled := native * maxf(size.x / native.x, size.y / native.y)
	var origin := (size - scaled) * Vector2(0.5, 0.1)
	draw_texture_rect(BACKGROUND, Rect2(origin, scaled), false)


func _make_panel_style(_bg: Color, border: Color, radius: int, pad_x: int, pad_y: int) -> StyleBoxFlat:
	return KemetTheme.make_box(KemetTheme.LAPIS_DARK, border, radius, 2, pad_x, pad_y, 20, Vector2(0, 8))

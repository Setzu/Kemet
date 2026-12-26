class_name MainMenu
extends Control

const GAME_SCENE_PATH: String = "res://scenes/main.tscn"
const OPTIONS_SCENE := preload("res://scenes/ui/options_menu.tscn")

var _continue_btn: Button
var _new_game_btn: Button
var _seed_input: LineEdit
var _selected_mode_preset: StringName = &"standard"
var _mode_events_enabled: bool = true
var _mode_buttons: Dictionary = {}
var _status_label: Label
var _menu_card: PanelContainer
var _options_menu: OptionsMenu

var _anim_time: float = 0.0
var _sand_texture: Texture2D = null

var _style_btn: StyleBoxFlat
var _style_btn_hover: StyleBoxFlat
var _style_cta: StyleBoxFlat
var _style_danger: StyleBoxFlat
var _style_disabled: StyleBoxFlat


func _ready() -> void:
	add_child(preload("res://scripts/view/ambient_audio.gd").new())
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = KemetTheme.get_theme()
	_sand_texture = AssetLibrary.get_tile_texture(&"sand_tile")
	_init_styles()
	_build_ui()
	refresh_save_state()


func _process(delta: float) -> void:
	_anim_time += delta
	queue_redraw()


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
	footer.add_theme_color_override("font_color", Color(0.24, 0.16, 0.08, 0.82))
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
	var vp := size
	if vp.x <= 1.0 or vp.y <= 1.0:
		return

	# 1. Warm golden desert sand background.
	if _sand_texture != null:
		draw_texture_rect(_sand_texture, Rect2(Vector2.ZERO, vp), true)
	else:
		draw_rect(Rect2(Vector2.ZERO, vp), Color(0.90, 0.78, 0.54))

	# 2. Nile River flowing gracefully along the western edge.
	var river_w := clampf(vp.x * 0.20, 180.0, 290.0)
	draw_rect(Rect2(0, 0, river_w + 18.0, vp.y), Color(0.82, 0.68, 0.43))
	draw_rect(Rect2(0, 0, river_w + 6.0, vp.y), Color(0.35, 0.69, 0.77))
	draw_rect(Rect2(0, 0, river_w - 8.0, vp.y), Color(0.20, 0.54, 0.70))
	draw_rect(Rect2(0, 0, river_w - 48.0, vp.y), Color(0.15, 0.45, 0.61))

	# Gentle animated northward river current glints.
	for i in range(18):
		var rx := 24.0 + fposmod(float(i * 53), river_w - 42.0)
		var ry := fposmod(float(i * 89) - _anim_time * 18.0, vp.y + 40.0) - 20.0
		var alpha := 0.25 + 0.14 * sin(_anim_time * 2.0 + float(i))
		draw_line(Vector2(rx, ry + 10.0), Vector2(rx + 2.0, ry - 10.0), Color(0.72, 0.93, 0.98, alpha), 2.5)

	# 3. Decorative paved stone royal avenue curving toward the right monument!
	var road_y := vp.y * 0.76
	var road_start_x := river_w + 26.0
	var road_end_x := vp.x * 0.84
	draw_rect(Rect2(road_start_x, road_y - 21.0, road_end_x - road_start_x, 42.0), Color(0.58, 0.54, 0.46))
	draw_rect(Rect2(road_start_x, road_y - 17.0, road_end_x - road_start_x, 34.0), Color(0.85, 0.82, 0.75))
	var slab_x := road_start_x + 4.0
	while slab_x < road_end_x - 16.0:
		draw_rect(Rect2(slab_x, road_y - 13.0, 14.0, 12.0), Color(0.92, 0.90, 0.84, 0.82))
		draw_rect(Rect2(slab_x, road_y - 13.0, 14.0, 12.0), Color(0.67, 0.63, 0.55, 0.70), false, 1.0)
		draw_rect(Rect2(slab_x, road_y + 1.0, 14.0, 12.0), Color(0.92, 0.90, 0.84, 0.82))
		draw_rect(Rect2(slab_x, road_y + 1.0, 14.0, 12.0), Color(0.67, 0.63, 0.55, 0.70), false, 1.0)
		slab_x += 18.0

	# Tiny peaceful workers walking along the avenue!
	for i in range(4):
		var span := maxf(road_end_x - road_start_x - 40.0, 100.0)
		var wx := road_start_x + 20.0 + fposmod(_anim_time * 52.0 + float(i) * (span * 0.25), span)
		var wy := road_y + (7.0 if i % 2 == 0 else -7.0)
		draw_circle(Vector2(wx + 6, wy + 7), 8.0, Color(0.28, 0.17, 0.08, 0.30))
		draw_circle(Vector2(wx, wy), 6.5, Color(0.96, 0.92, 0.82))
		draw_circle(Vector2(wx, wy), 4.0, Color(0.60, 0.36, 0.18))
		if i % 2 == 0:
			draw_rect(Rect2(wx - 7, wy - 11, 14, 8), Color(0.80, 0.35, 0.20))
		else:
			draw_circle(Vector2(wx, wy - 8), 5.5, Color(0.18, 0.58, 0.80))

	# 4. Grand stylized top-down Step Pyramid landmark on the right side.
	var pyr_c := Vector2(vp.x * 0.85, vp.y * 0.38)
	var shadow_dir := Vector2(0.86, 1.0)
	var shadow_col := Color(0.28, 0.17, 0.08, 0.32)
	var base_r := Rect2(pyr_c - Vector2(96, 96), Vector2(192, 192))
	draw_rect(Rect2(base_r.position + shadow_dir * 24.0, base_r.size), shadow_col)
	draw_rect(base_r, Color(0.81, 0.73, 0.55))
	draw_rect(base_r.grow(-7.0), Color(0.94, 0.90, 0.77))
	draw_rect(base_r.grow(-13.0), Color(0.15, 0.50, 0.54), false, 4.0)
	for step_i in range(1, 5):
		var sr := base_r.grow(-float(step_i) * 19.0)
		draw_rect(Rect2(sr.position + shadow_dir * 6.0, sr.size), Color(0.26, 0.16, 0.08, 0.26))
		draw_rect(sr, Color(0.80, 0.72, 0.54))
		draw_rect(sr.grow(-5.0), Color(0.97, 0.93, 0.81))
		draw_rect(sr, Color(0.49, 0.39, 0.25), false, 1.6)
	var apex := base_r.grow(-82.0)
	draw_rect(apex, Color(0.98, 0.82, 0.26))
	draw_rect(apex.grow(-3.0), Color(1.0, 0.95, 0.68))

	# 5. Decorative swaying palm trees framing the Nile bank and desert corners.
	var palms: Array[Vector2] = [
		Vector2(river_w + 46.0, vp.y * 0.16),
		Vector2(river_w + 88.0, vp.y * 0.24),
		Vector2(river_w + 54.0, vp.y * 0.62),
		Vector2(river_w + 76.0, vp.y * 0.88),
		Vector2(vp.x * 0.72, vp.y * 0.14),
		Vector2(vp.x * 0.92, vp.y * 0.84),
	]
	for idx in range(palms.size()):
		_draw_decor_palm(palms[idx], 1.15, idx)


func _draw_decor_palm(center: Vector2, s: float, idx: int) -> void:
	var sway := sin(_anim_time * 1.4 + float(idx) * 1.3) * 2.4
	var shadow_col := Color(0.28, 0.17, 0.08, 0.30)
	var crown_shadow := center + Vector2(0.86, 1.0) * (22.0 * s) + Vector2(sway, sway * 0.4)
	draw_line(center + Vector2(2, 2), crown_shadow, shadow_col, 6.0 * s)
	for i in range(7):
		var ang := float(idx) * 0.5 + float(i) * TAU / 7.0
		var d := Vector2(cos(ang), sin(ang))
		var p := Vector2(-d.y, d.x)
		var tip := crown_shadow + d * (22.0 * s)
		var mid := crown_shadow + d * (11.0 * s)
		draw_colored_polygon(PackedVector2Array([crown_shadow, mid + p * (4.5 * s), tip, mid - p * (4.5 * s)]), shadow_col)

	var crown := center + Vector2(-3.0 * s + sway, -5.0 * s + sway * 0.4)
	draw_line(center, crown, Color(0.50, 0.33, 0.17), 7.5 * s)
	for i in range(7):
		var ang := float(idx) * 0.5 + float(i) * TAU / 7.0
		var d := Vector2(cos(ang), sin(ang))
		var p := Vector2(-d.y, d.x)
		var tip := crown + d * (23.0 * s)
		var mid := crown + d * (12.0 * s)
		var col := Color(0.32, 0.54, 0.22) if i % 2 == 0 else Color(0.43, 0.66, 0.27)
		draw_colored_polygon(PackedVector2Array([crown, mid + p * (5.0 * s), tip, mid - p * (5.0 * s)]), col)
	draw_circle(crown, 4.8 * s, Color(0.52, 0.34, 0.16))


func _make_panel_style(_bg: Color, border: Color, radius: int, pad_x: int, pad_y: int) -> StyleBoxFlat:
	return KemetTheme.make_box(KemetTheme.LAPIS_DARK, border, radius, 2, pad_x, pad_y, 20, Vector2(0, 8))

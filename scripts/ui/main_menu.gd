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
var _selected_map_profile: StringName = &"classic"
var _mode_events_enabled: bool = true
var _mode_buttons: Dictionary = {}
var _map_profile_buttons: Dictionary = {}
var _status_label: Label
var _menu_card: PanelContainer
var _options_menu: OptionsMenu
var _achievements_btn: Button
var _achievements_modal: Control
var _achievements_list: VBoxContainer
var _achievements_summary_lbl: Label
var _achievements_bar: ProgressBar
var _credits_modal: Control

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
			elif _achievements_modal != null and _achievements_modal.visible:
				_close_achievements()
			elif _credits_modal != null and _credits_modal.visible:
				_close_credits()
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
		sm.pending_tutorial_mode = false
		var seed_txt := _seed_input.text if _seed_input != null else ""
		sm.pending_world_seed = WorldGenerator.parse_seed_string(seed_txt) if not seed_txt.strip_edges().is_empty() else 0
		sm.pending_map_profile = _selected_map_profile
		var cfg := preload("res://scripts/data/game_mode_config.gd").new()
		cfg.apply_preset(_selected_mode_preset)
		cfg.events_enabled = _mode_events_enabled
		sm.pending_game_mode = cfg.to_dict()
	get_tree().change_scene_to_file(GAME_SCENE_PATH)


func start_tutorial_game() -> void:
	UiAudio.play(&"load")
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null:
		sm.pending_load_save = false
		sm.pending_tutorial_mode = true
		sm.pending_world_seed = 4242
		sm.pending_map_profile = &"classic"
		var cfg := preload("res://scripts/data/game_mode_config.gd").new()
		cfg.apply_preset(GameModeConfig.PRESET_PEACEFUL)
		cfg.events_enabled = false
		sm.pending_game_mode = cfg.to_dict()
	get_tree().change_scene_to_file(GAME_SCENE_PATH)


func continue_or_load_game() -> void:
	if not SaveManager.has_save():
		UiAudio.play(&"denied")
		_show_status(Locale.t("Aucune sauvegarde disponible."), false)
		return
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null:
		sm.pending_load_save = true
		sm.pending_tutorial_mode = false
	get_tree().change_scene_to_file(GAME_SCENE_PATH)


func open_options() -> void:
	if _options_menu != null:
		_menu_card.get_parent().hide()
		_options_menu.open_menu()


func open_achievements() -> void:
	if _achievements_modal == null:
		_build_achievements_modal()
	_refresh_achievements_modal()
	_menu_card.get_parent().hide()
	UiAudio.play(&"open")
	KemetTheme.animate_show(_achievements_modal, 0.16)


func _close_achievements() -> void:
	if _achievements_modal != null and _achievements_modal.visible:
		UiAudio.play(&"close")
		_achievements_modal.visible = false
	_menu_card.get_parent().show()


func open_credits() -> void:
	if _credits_modal == null:
		_build_credits_modal()
	_menu_card.get_parent().hide()
	UiAudio.play(&"open")
	KemetTheme.animate_show(_credits_modal, 0.16)


func _close_credits() -> void:
	if _credits_modal != null and _credits_modal.visible:
		UiAudio.play(&"close")
		_credits_modal.visible = false
	_menu_card.get_parent().show()


func _build_credits_modal() -> void:
	_credits_modal = Control.new()
	_credits_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_credits_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_credits_modal.visible = false
	add_child(_credits_modal)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.05, 0.09, 0.78)
	_credits_modal.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_credits_modal.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(520, 0)
	Art.frame(panel)
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)

	vb.add_child(Art.logo(84))
	vb.add_child(Art.heading(Locale.t("Crédits"), 22))
	vb.add_child(KemetTheme.make_ornament_divider(KemetTheme.GOLD_DIM))

	var ver := str(ProjectSettings.get_setting("application/config/version", "1.0.0"))
	var body := Label.new()
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 13)
	body.add_theme_color_override("font_color", Color(0.95, 0.90, 0.78))
	if Locale.is_en():
		body.text = (
			"Kemet: Paths of the Nile — v%s\n\n"
			+ "Game Design, Direction & Development\nDavid & Kemet Studio\n\n"
			+ "Engine\nGodot Engine 4.7\n\n"
			+ "Music & Sound Design\nOriginal Ancient Egyptian Ambience & Custom SFX\n\n"
			+ "Thank you for building the eternal monuments of Kemet!"
		) % ver
	else:
		body.text = (
			"Kemet : Les Chemins du Nil — v%s\n\n"
			+ "Conception, Direction & Développement\nDavid & Kemet Studio\n\n"
			+ "Moteur de jeu\nGodot Engine 4.7\n\n"
			+ "Musique & Design Sonore\nAmbiances originales d'Égypte antique & bruitages sur mesure\n\n"
			+ "Merci d'avoir bâti les monuments éternels de Kemet !"
		) % ver
	vb.add_child(body)

	vb.add_child(KemetTheme.make_ornament_divider(KemetTheme.GOLD_DIM))
	Art.action(vb, Locale.t("Fermer"), _close_credits, "lapis", 40)


func _build_achievements_modal() -> void:
	_achievements_modal = Control.new()
	_achievements_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_achievements_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_achievements_modal.visible = false
	add_child(_achievements_modal)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.07, 0.12, 0.74)
	_achievements_modal.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_achievements_modal.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(580, 520)
	Art.frame(panel)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)

	var hdr := HBoxContainer.new()
	vbox.add_child(hdr)
	var title := Art.heading("Hauts Faits", 23)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", Color(0.99, 0.92, 0.72))
	hdr.add_child(title)

	var close_x := Button.new()
	close_x.text = "✕"
	close_x.focus_mode = Control.FOCUS_NONE
	close_x.custom_minimum_size = Vector2(30, 30)
	close_x.pressed.connect(_close_achievements)
	hdr.add_child(close_x)

	vbox.add_child(KemetTheme.make_ornament_divider())

	_achievements_summary_lbl = Label.new()
	_achievements_summary_lbl.add_theme_font_size_override("font_size", 13)
	_achievements_summary_lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	vbox.add_child(_achievements_summary_lbl)

	_achievements_bar = ProgressBar.new()
	_achievements_bar.min_value = 0.0
	_achievements_bar.max_value = 100.0
	_achievements_bar.show_percentage = false
	_achievements_bar.custom_minimum_size = Vector2(0, 10)
	vbox.add_child(_achievements_bar)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	_achievements_list = VBoxContainer.new()
	_achievements_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_achievements_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_achievements_list)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_child(footer)
	var close_btn := Button.new()
	close_btn.text = "Fermer"
	close_btn.focus_mode = Control.FOCUS_NONE
	Art.style(close_btn, "lapis", 42)
	close_btn.pressed.connect(_close_achievements)
	footer.add_child(close_btn)


func _refresh_achievements_modal() -> void:
	var ach := AchievementSystem.new()
	ach.reset(true)
	var done_cnt := ach.get_unlocked_count()
	var tot_cnt := ach.get_total_count()
	var pct := int(round(float(done_cnt) / float(maxi(1, tot_cnt)) * 100.0))
	if _achievements_btn != null:
		_achievements_btn.text = (Locale.t("Hauts Faits", "Achievements") + " (%d / %d)") % [done_cnt, tot_cnt]
	if _achievements_summary_lbl != null:
		_achievements_summary_lbl.text = (
			"Global Progress: %d / %d Achievements Unlocked (%d %%)" % [done_cnt, tot_cnt, pct]
			if Locale.is_en()
			else "Progression globale : %d / %d Hauts Faits accomplis (%d %%)" % [done_cnt, tot_cnt, pct]
		)
	if _achievements_bar != null:
		_achievements_bar.value = float(pct)
	if _achievements_list == null:
		return
	for ch in _achievements_list.get_children():
		ch.queue_free()

	var trophy_tex := AssetLibrary.get_ui_icon(&"prosperity")
	for def in AchievementSystem.ACHIEVEMENT_DEFS:
		var aid: StringName = def["id"]
		var is_done := ach.is_unlocked(aid)
		var card := PanelContainer.new()
		var bg := Color(0.15, 0.13, 0.05, 0.95) if is_done else Color(0.055, 0.135, 0.215, 0.90)
		var bd := KemetTheme.GOLD_BRIGHT if is_done else Color(KemetTheme.GOLD_DIM, 0.40)
		card.add_theme_stylebox_override("panel", KemetTheme.make_box(bg, bd, 8, 1, 10, 8, 0))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)

		if trophy_tex != null:
			var ic := TextureRect.new()
			ic.texture = trophy_tex
			ic.custom_minimum_size = Vector2(28, 28)
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ic.modulate = Color.WHITE if is_done else Color(0.45, 0.50, 0.58, 0.45)
			row.add_child(ic)

		var tvb := VBoxContainer.new()
		tvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tvb.add_theme_constant_override("separation", 2)
		row.add_child(tvb)

		var tl := Label.new()
		tl.text = Locale.t(str(def["title_fr"]))
		tl.add_theme_font_size_override("font_size", 13)
		tl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT if is_done else KemetTheme.IVORY_LIGHT)
		tvb.add_child(tl)

		var dl := Label.new()
		dl.text = Locale.t(str(def["desc_fr"]))
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.add_theme_font_size_override("font_size", 11)
		dl.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS)
		tvb.add_child(dl)

		var st := Label.new()
		st.text = ("★ " + Locale.t("Accompli")) if is_done else Locale.t("Verrouillé")
		st.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		st.add_theme_font_size_override("font_size", 11)
		st.add_theme_color_override("font_color", Color(0.45, 0.94, 0.62) if is_done else KemetTheme.TEXT_ON_LAPIS_MUTED)
		row.add_child(st)

		_achievements_list.add_child(card)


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
	var subtitle := Art.heading(Locale.t("LES CHEMINS DU NIL"), 19)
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
	_continue_btn = Art.action(_home, Locale.t("Continuer"), continue_or_load_game, "gold", 48)
	_new_game_btn = Art.action(_home, Locale.t("Nouvelle partie"), _toggle_setup.bind(true))
	Art.action(_home, Locale.t("Didacticiel", "Tutorial"), start_tutorial_game, "lapis", 46)
	var init_ach := AchievementSystem.new()
	init_ach.reset(true)
	_achievements_btn = Art.action(_home, (Locale.t("Hauts Faits", "Achievements") + " (%d / %d)") % [init_ach.get_unlocked_count(), init_ach.get_total_count()], open_achievements, "lapis", 46)
	Art.action(_home, Locale.t("Options"), open_options, "lapis", 46)
	Art.action(_home, Locale.t("Crédits"), open_credits, "lapis", 42)
	_home.add_child(KemetTheme.make_ornament_divider(KemetTheme.GOLD_DIM))
	Art.action(_home, Locale.t("Quitter"), get_tree().quit, "clay", 44)

	_setup = VBoxContainer.new()
	_setup.hide()
	_setup.add_theme_constant_override("separation", 10)
	content.add_child(_setup)
	_setup.add_child(Art.heading(Locale.t("Nouvelle partie"), 21))
	_setup.add_child(KemetTheme.make_ornament_divider(KemetTheme.GOLD_DIM))
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 6)
	_setup.add_child(mode_row)
	for pair in [[&"peaceful", Locale.t("Paisible")], [&"standard", Locale.t("Standard")], [&"hard", Locale.t("Difficile")]]:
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

	# Map Profile selector (Classic Valley / Fertile Delta / Arid Desert)
	var profile_row := HBoxContainer.new()
	profile_row.add_theme_constant_override("separation", 6)
	_setup.add_child(profile_row)
	for ppair in [[&"classic", Locale.t("Vallée classique")], [&"delta", Locale.t("Delta fertile")], [&"arid", Locale.t("Désert aride")]]:
		var pb := Button.new()
		pb.text = str(ppair[1])
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.focus_mode = Control.FOCUS_NONE
		pb.add_theme_font_size_override("font_size", 11)
		var pr_id: StringName = ppair[0]
		pb.pressed.connect(func() -> void:
			_selected_map_profile = pr_id
			for k in _map_profile_buttons:
				(_map_profile_buttons[k] as Button).theme_type_variation = &"GoldAction" if (k == _selected_map_profile) else &""
		)
		profile_row.add_child(pb)
		_map_profile_buttons[pr_id] = pb
	(_map_profile_buttons[&"classic"] as Button).theme_type_variation = &"GoldAction"

	# Optional World Seed selector for reproducible procedural worlds
	var seed_row := HBoxContainer.new()
	seed_row.add_theme_constant_override("separation", 6)
	_setup.add_child(seed_row)

	_seed_input = LineEdit.new()
	_seed_input.placeholder_text = Locale.t("Graine du monde (aléatoire)")
	_seed_input.tooltip_text = Locale.t("Laissez vide pour un monde aléatoire, ou saisissez un nombre / mot-clé.")
	_seed_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seed_input.add_theme_font_size_override("font_size", 13)
	_seed_input.add_theme_color_override("font_color", KemetTheme.TEXT_ON_IVORY)
	_seed_input.add_theme_color_override("font_placeholder_color", KemetTheme.TEXT_ON_IVORY_MUTED)
	_seed_input.add_theme_stylebox_override("normal", KemetTheme.make_box(KemetTheme.IVORY_LIGHT, KemetTheme.GOLD_DIM, 8, 1, 10, 6, 0))
	_seed_input.add_theme_stylebox_override("focus", KemetTheme.make_box(KemetTheme.IVORY_HOVER, KemetTheme.GOLD_BRIGHT, 8, 2, 10, 6, 0))
	seed_row.add_child(_seed_input)

	var rand_seed_btn := Button.new()
	rand_seed_btn.text = Locale.t("Aléa")
	rand_seed_btn.tooltip_text = Locale.t("Générer une graine aléatoire")
	rand_seed_btn.add_theme_font_size_override("font_size", 12)
	KemetTheme.bind_button_feel(rand_seed_btn)
	rand_seed_btn.pressed.connect(func() -> void:
		_seed_input.text = str(WorldGenerator.parse_seed_string(""))
	)
	seed_row.add_child(rand_seed_btn)

	Art.action(_setup, Locale.t("Fonder la cité"), start_new_game, "gold")
	Art.action(_setup, Locale.t("Retour"), _toggle_setup.bind(false), "lapis", 40)

	_options_menu = OPTIONS_SCENE.instantiate() as OptionsMenu
	_options_menu.visible = false
	var init_lang := TranslationServer.get_locale()
	_options_menu.closed.connect(func() -> void:
		if TranslationServer.get_locale() != init_lang:
			get_tree().reload_current_scene()
			return
		_menu_card.get_parent().show()
	)
	add_child(_options_menu)

	var ver_lbl := Label.new()
	ver_lbl.text = "v%s" % str(ProjectSettings.get_setting("application/config/version", "1.0.0"))
	ver_lbl.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ver_lbl.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	ver_lbl.grow_vertical = Control.GROW_DIRECTION_BEGIN
	ver_lbl.offset_right = -14
	ver_lbl.offset_bottom = -10
	ver_lbl.add_theme_font_size_override("font_size", 12)
	ver_lbl.add_theme_color_override("font_color", Color(0.95, 0.88, 0.70, 0.72))
	add_child(ver_lbl)


func _draw() -> void:
	# Keep the horizon and pyramid tip in view when cropping for ultrawide screens.
	var native := BACKGROUND.get_size()
	var scaled := native * maxf(size.x / native.x, size.y / native.y)
	var origin := (size - scaled) * Vector2(0.5, 0.1)
	draw_texture_rect(BACKGROUND, Rect2(origin, scaled), false)

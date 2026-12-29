class_name IndustrialDashboardPanel
extends PanelContainer

## Phase 3 Industrial Dashboard ("Économie & Diagnostics"):
## Tab 0: Production stats & historical charts (1m / 5m / 15m)
## Tab 1: Automatic Bottleneck Diagnostics (click to locate building)
## Tab 2: 8 Optional WorldRenderer Info Overlays + Routes Manager overview

signal close_requested()
signal resources_requested()
signal focus_building_requested(building_id: int, world_pos: Vector2)
signal overlay_selected(overlay_mode: int)

const StatisticsTrackerScript := preload("res://scripts/core/systems/statistics_tracker.gd")

const OVERLAY_DEFS: Array[Array] = [
	[WorldRenderer.InfoOverlay.NONE, "Aucun calque", "Désactive tous les calques d'analyse."],
	[WorldRenderer.InfoOverlay.TRAFFIC_DENSITY, "Densité du trafic", "Heatmap verte→rouge de l'utilisation des routes."],
	[WorldRenderer.InfoOverlay.GOODS_FLOW, "Flux de marchandises", "Affiche les lignes de transport actives par ressource."],
	[WorldRenderer.InfoOverlay.DEFENSE_COVERAGE, "Couverture défensive", "Visualise les zones protégées par vos gardes et les camps de bandits découverts."],
	[WorldRenderer.InfoOverlay.FERTILITY, "Fertilité des sols", "Met en évidence les terres fertiles irriguées par le Nil."],
	[WorldRenderer.InfoOverlay.NATURAL_RESOURCES, "Ressources naturelles", "Surligne tous les gisements découverts par couleur."],
]

var _simulation: SimulationEngine = null
var _registry: DataRegistry = null
var _icon_fn: Callable = Callable()

var _active_tab: int = 0
var _tab_buttons: Array[Button] = []
var _tab_containers: Array[Control] = []

# Tab 0: Charts & Production
var _selected_chart_item_id: StringName = &""
var _chart_picker_btn: Button
var _chart_picker_popup: PopupPanel
var _chart_item_grid: HFlowContainer
var _chart_item_buttons: Dictionary = {} # StringName -> Button
var _chart_period_samples: int = StatisticsTrackerScript.WINDOW_SAMPLES_5M
var _chart_period_btns: Dictionary = {}
var _chart_canvas: _HistoryChartControl
var _chart_summary_lbl: Label
var _prod_list_vbox: VBoxContainer

# Tab 1: Diagnostics
var _diag_list_vbox: VBoxContainer
var _diag_count_lbl: Label

# Tab 2: Overlays & Routes
var _overlay_buttons: Dictionary = {}
var _active_overlay: int = WorldRenderer.InfoOverlay.NONE
var _routes_list_vbox: VBoxContainer

# Tab 3: Prosperity & Threat
var _prosp_stage_lbl: Label
var _prosp_bar: ProgressBar
var _prosp_threat_lbl: Label
var _prosp_factors_vbox: VBoxContainer

# Tab 4: Royal Commissions
var _comm_status_lbl: Label
var _comm_list_vbox: VBoxContainer
var _citizens_summary_lbl: Label
var _citizens_list_vbox: VBoxContainer
var _wonders_summary_lbl: Label
var _wonders_list_vbox: VBoxContainer
const Focus := preload("res://scripts/core/systems/kingdom_focus.gd")
var _focus_tab: Button
var _focus_status: Label
var _focus_buttons := {}
var _focus_cards := {}
var _focus_context := {}
var _ach_summary_lbl: Label
var _ach_list_vbox: VBoxContainer


func _init() -> void:
	theme_type_variation = &"LapisModal"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()


func bind(sim: SimulationEngine, registry: DataRegistry, icon_fn: Callable) -> void:
	_simulation = sim
	_registry = registry
	_icon_fn = icon_fn
	_populate_chart_items()
	refresh()


func set_active_overlay_state(overlay_mode: int) -> void:
	_active_overlay = overlay_mode
	_refresh_overlay_buttons()


func _build_ui() -> void:
	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 8)
	add_child(root_vb)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	root_vb.add_child(hdr)

	var title := Label.new()
	title.text = "Empire — Tableau de bord"
	title.theme_type_variation = &"RegalTitle"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT)
	title.add_theme_font_size_override("font_size", 16)
	hdr.add_child(title)

	_focus_tab = Button.new()
	_focus_tab.text = "Spécialisation"
	_focus_tab.add_theme_font_size_override("font_size", 12)
	_focus_tab.focus_mode = Control.FOCUS_NONE
	_focus_tab.pressed.connect(func() -> void: _set_tab(_tab_buttons.find(_focus_tab)))
	KemetTheme.bind_button_feel(_focus_tab)
	hdr.add_child(_focus_tab)

	var stocks_btn := Button.new()
	stocks_btn.text = "Stocks & Codex (I)"
	stocks_btn.tooltip_text = "Ouvrir l'inventaire complet, vos favoris et le Codex de Kemet (I)"
	stocks_btn.focus_mode = Control.FOCUS_NONE
	stocks_btn.add_theme_font_size_override("font_size", 12)
	stocks_btn.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	KemetTheme.bind_button_feel(stocks_btn)
	stocks_btn.pressed.connect(func() -> void:
		resources_requested.emit()
	)
	hdr.add_child(stocks_btn)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.custom_minimum_size = Vector2(28, 28)
	close_btn.pressed.connect(func() -> void:
		close_requested.emit()
	)
	hdr.add_child(close_btn)

	# Tab selector bar
	var tabs_hb := HBoxContainer.new()
	tabs_hb.add_theme_constant_override("separation", 6)
	root_vb.add_child(tabs_hb)

	var tab_names := ["Débits", "Alertes", "Calques", "Prospérité", "Commerce", "Citoyens", "Merveilles", "Hauts Faits"]
	for i in range(tab_names.size()):
		var btn := Button.new()
		btn.text = tab_names[i]
		btn.focus_mode = Control.FOCUS_NONE
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 12)
		var idx := i
		btn.pressed.connect(func() -> void:
			_set_tab(idx)
		)
		tabs_hb.add_child(btn)
		_tab_buttons.append(btn)

	root_vb.add_child(KemetTheme.make_ornament_divider(KemetTheme.GOLD_DIM))

	_build_tab_charts(root_vb)
	_build_tab_diagnostics(root_vb)
	_build_tab_overlays(root_vb)
	_build_tab_prosperity(root_vb)
	_build_tab_commissions(root_vb)
	_build_tab_citizens(root_vb)
	_build_tab_wonders(root_vb)
	_build_tab_achievements(root_vb)
	_tab_buttons.append(_focus_tab)
	_build_focus_tab(root_vb)
	_set_tab(0)


func set_active_tab(idx: int) -> void:
	_set_tab(idx)


func _set_tab(idx: int) -> void:
	_active_tab = clampi(idx, 0, _tab_containers.size() - 1)
	for i in range(_tab_containers.size()):
		_tab_containers[i].visible = (i == _active_tab)
		_tab_buttons[i].theme_type_variation = &"IvoryTabActive" if (i == _active_tab) else &"LapisTab"
	refresh()


func _build_tab_charts(parent: VBoxContainer) -> void:
	var vb := VBoxContainer.new()
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 6)
	parent.add_child(vb)
	_tab_containers.append(vb)

	var ctrl_row := HBoxContainer.new()
	ctrl_row.add_theme_constant_override("separation", 6)
	vb.add_child(ctrl_row)

	_chart_picker_btn = Button.new()
	_chart_picker_btn.text = "Argile  ▾"
	_chart_picker_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_chart_picker_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chart_picker_btn.focus_mode = Control.FOCUS_NONE
	_chart_picker_btn.add_theme_font_size_override("font_size", 12)
	_chart_picker_btn.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT)
	_chart_picker_btn.tooltip_text = "Choisir la ressource à afficher dans le graphique"
	KemetTheme.bind_button_feel(_chart_picker_btn)
	_chart_picker_btn.pressed.connect(_open_chart_item_picker)
	ctrl_row.add_child(_chart_picker_btn)

	for pair in [[StatisticsTrackerScript.WINDOW_SAMPLES_1M, "1 min"], [StatisticsTrackerScript.WINDOW_SAMPLES_5M, "5 min"], [StatisticsTrackerScript.WINDOW_SAMPLES_15M, "15 min"]]:
		var p_btn := Button.new()
		p_btn.text = str(pair[1])
		p_btn.focus_mode = Control.FOCUS_NONE
		p_btn.add_theme_font_size_override("font_size", 11)
		var p_val: int = int(pair[0])
		p_btn.pressed.connect(func() -> void:
			_chart_period_samples = p_val
			_refresh_chart()
		)
		ctrl_row.add_child(p_btn)
		_chart_period_btns[p_val] = p_btn

	_chart_picker_popup = PopupPanel.new()
	_chart_picker_popup.transparent_bg = true
	_chart_picker_popup.add_theme_stylebox_override("panel", KemetTheme.make_box(Color(0.05, 0.12, 0.21, 0.98), KemetTheme.GOLD_BRIGHT, 10, 2, 10, 10, 6))
	add_child(_chart_picker_popup)

	var pop_vb := VBoxContainer.new()
	pop_vb.add_theme_constant_override("separation", 6)
	_chart_picker_popup.add_child(pop_vb)

	var pop_hdr := Label.new()
	pop_hdr.text = "Choisir une ressource"
	pop_hdr.add_theme_font_size_override("font_size", 11)
	pop_hdr.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	pop_vb.add_child(pop_hdr)

	var grid_scroll := ScrollContainer.new()
	grid_scroll.custom_minimum_size = Vector2(360, 180)
	grid_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pop_vb.add_child(grid_scroll)

	_chart_item_grid = HFlowContainer.new()
	_chart_item_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chart_item_grid.add_theme_constant_override("h_separation", 4)
	_chart_item_grid.add_theme_constant_override("v_separation", 4)
	grid_scroll.add_child(_chart_item_grid)

	var chart_frame := PanelContainer.new()
	chart_frame.custom_minimum_size = Vector2(0, 140)
	chart_frame.add_theme_stylebox_override("panel", KemetTheme.hud_box("panel", 12, 10))
	vb.add_child(chart_frame)

	_chart_canvas = _HistoryChartControl.new()
	_chart_canvas.custom_minimum_size = Vector2(0, 126)
	_chart_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chart_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chart_frame.add_child(_chart_canvas)

	_chart_summary_lbl = Label.new()
	_chart_summary_lbl.add_theme_font_size_override("font_size", 11)
	_chart_summary_lbl.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT)
	vb.add_child(_chart_summary_lbl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)

	_prod_list_vbox = VBoxContainer.new()
	_prod_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_prod_list_vbox.add_theme_constant_override("separation", 4)
	scroll.add_child(_prod_list_vbox)


func _build_tab_diagnostics(parent: VBoxContainer) -> void:
	var vb := VBoxContainer.new()
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 6)
	parent.add_child(vb)
	_tab_containers.append(vb)

	_diag_count_lbl = Label.new()
	_diag_count_lbl.add_theme_font_size_override("font_size", 12)
	_diag_count_lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	vb.add_child(_diag_count_lbl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)

	_diag_list_vbox = VBoxContainer.new()
	_diag_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_diag_list_vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(_diag_list_vbox)


func _build_tab_overlays(parent: VBoxContainer) -> void:
	var vb := VBoxContainer.new()
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	parent.add_child(vb)
	_tab_containers.append(vb)

	var ov_hdr := Label.new()
	ov_hdr.text = "CALQUES D'INFORMATION (CARTE)"
	ov_hdr.add_theme_font_override("font", KemetTheme.get_title_font())
	ov_hdr.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	ov_hdr.add_theme_font_size_override("font_size", 11)
	vb.add_child(ov_hdr)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	vb.add_child(grid)

	for ov in OVERLAY_DEFS:
		var mode: int = int(ov[0])
		var btn := Button.new()
		btn.text = str(ov[1])
		btn.tooltip_text = str(ov[2])
		btn.focus_mode = Control.FOCUS_NONE
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 11)
		btn.pressed.connect(func() -> void:
			_active_overlay = mode
			_refresh_overlay_buttons()
			overlay_selected.emit(mode)
		)
		grid.add_child(btn)
		_overlay_buttons[mode] = btn
	_refresh_overlay_buttons()

	vb.add_child(KemetTheme.make_ornament_divider(KemetTheme.GOLD_DIM))

	var rt_hdr := Label.new()
	rt_hdr.text = "ROUTES LOGISTIQUES ACTIVES"
	rt_hdr.add_theme_font_override("font", KemetTheme.get_title_font())
	rt_hdr.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	rt_hdr.add_theme_font_size_override("font_size", 11)
	vb.add_child(rt_hdr)

	var rt_scroll := ScrollContainer.new()
	rt_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rt_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(rt_scroll)

	_routes_list_vbox = VBoxContainer.new()
	_routes_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_routes_list_vbox.add_theme_constant_override("separation", 4)
	rt_scroll.add_child(_routes_list_vbox)


func _refresh_overlay_buttons() -> void:
	for mode in _overlay_buttons:
		var btn: Button = _overlay_buttons[mode]
		btn.theme_type_variation = &"GoldAction" if (mode == _active_overlay) else &""


func _populate_chart_items() -> void:
	if _chart_item_grid == null or _registry == null:
		return
	for c in _chart_item_grid.get_children():
		c.queue_free()
	_chart_item_buttons.clear()
	var first_id: StringName = &""
	for iid in _registry.get_all_item_ids():
		var item := _registry.get_item(iid)
		if item == null:
			continue
		if first_id == &"":
			first_id = iid
		var btn := Button.new()
		btn.text = ""
		btn.icon = _icon_fn.call(item, 22) if _icon_fn.is_valid() else AssetLibrary.get_resource_icon(iid)
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.expand_icon = false
		btn.tooltip_text = item.display_name
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(32, 32)
		KemetTheme.bind_button_feel(btn)
		var cap_id: StringName = iid
		btn.pressed.connect(func() -> void:
			_selected_chart_item_id = cap_id
			if _chart_picker_popup != null:
				_chart_picker_popup.hide()
			_refresh_chart()
		)
		_chart_item_grid.add_child(btn)
		_chart_item_buttons[iid] = btn
	if _selected_chart_item_id == &"" or not _chart_item_buttons.has(_selected_chart_item_id):
		_selected_chart_item_id = first_id


func _open_chart_item_picker() -> void:
	if _chart_picker_popup == null or _chart_picker_btn == null:
		return
	_style_chart_item_buttons()
	var btn_rect: Rect2 = _chart_picker_btn.get_global_rect()
	var pop_w: int = maxi(380, int(btn_rect.size.x))
	_chart_picker_popup.popup(Rect2i(
		int(btn_rect.position.x),
		int(btn_rect.end.y) + 4,
		pop_w,
		224
	))


func _style_chart_item_buttons() -> void:
	var sb_norm := KemetTheme.make_box(Color(0.08, 0.17, 0.27, 0.90), Color(0.32, 0.44, 0.56, 0.65), 6, 1, 3, 3, 0)
	var sb_hov := KemetTheme.make_box(Color(0.13, 0.26, 0.39, 0.96), KemetTheme.GOLD_BRIGHT, 6, 1, 3, 3, 0)
	var sb_sel := KemetTheme.make_box(KemetTheme.TURQUOISE_DEEP, KemetTheme.GOLD_BRIGHT, 6, 2, 2, 2, 0)
	for iid in _chart_item_buttons:
		var btn: Button = _chart_item_buttons[iid]
		var is_sel: bool = (StringName(iid) == _selected_chart_item_id)
		btn.add_theme_stylebox_override("normal", sb_sel if is_sel else sb_norm)
		btn.add_theme_stylebox_override("hover", sb_sel if is_sel else sb_hov)
		btn.add_theme_stylebox_override("pressed", sb_sel)


func refresh() -> void:
	if _simulation == null or _registry == null:
		return
	var focus := _simulation.kingdom_focus
	_focus_tab.text = "Spécialisation" if focus.active == Focus.BALANCED else "◆ " + str(Focus.OPTIONS[focus.active].title)
	_focus_tab.tooltip_text = "Comparer les spécialisations du royaume"
	if _active_tab == _tab_buttons.find(_focus_tab):
		_refresh_focus()
	elif _active_tab == 0:
		_refresh_chart()
		_refresh_prod_table()
	elif _active_tab == 1:
		_refresh_diagnostics()
	elif _active_tab == 2:
		_refresh_routes_list()
	elif _active_tab == 3:
		_refresh_prosperity()
	elif _active_tab == 4:
		_refresh_commissions()
	elif _active_tab == 5:
		_refresh_citizens()
	elif _active_tab == 6:
		_refresh_wonders()
	elif _active_tab == 7:
		_refresh_achievements()


func _focus_label(parent: Control, text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 11)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _build_focus_tab(parent: VBoxContainer) -> void:
	var body := VBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(body)
	_tab_containers.append(body)
	var top := HBoxContainer.new()
	body.add_child(top)
	_focus_status = _focus_label(top, "", KemetTheme.GOLD_BRIGHT)
	var neutral := Button.new()
	neutral.text = "Revenir à l’équilibre"
	neutral.add_theme_font_size_override("font_size", 11)
	neutral.pressed.connect(_choose_focus.bind(Focus.BALANCED))
	top.add_child(neutral)
	_focus_buttons[Focus.BALANCED] = neutral
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)
	for id in Focus.OPTIONS:
		var option: Dictionary = Focus.OPTIONS[id]
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(card)
		_focus_cards[id] = card
		var content := VBoxContainer.new()
		card.add_child(content)
		var heading := HBoxContainer.new()
		content.add_child(heading)
		var icon := TextureRect.new()
		icon.texture = AssetLibrary.get_building_sprite(option.icon)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(32, 32)
		heading.add_child(icon)
		var title := _focus_label(heading, option.title, KemetTheme.IVORY_LIGHT)
		title.add_theme_font_size_override("font_size", 14)
		title.add_theme_font_override("font", KemetTheme.get_title_font())
		var pick := Button.new()
		pick.add_theme_font_size_override("font_size", 11)
		pick.pressed.connect(_choose_focus.bind(id))
		KemetTheme.bind_button_feel(pick)
		heading.add_child(pick)
		_focus_buttons[id] = pick
		_focus_label(content, option.gain, KemetTheme.TURQUOISE)
		_focus_label(content, option.loss, Color("f5b592"))
		_focus_context[id] = _focus_label(content, "", KemetTheme.TEXT_ON_LAPIS)


func _choose_focus(id: StringName) -> void:
	if _simulation.choose_kingdom_focus(id):
		UiAudio.play(&"confirm")
		refresh()


func _refresh_focus() -> void:
	var focus := _simulation.kingdom_focus
	var seconds := focus.remaining(_simulation.sim_time)
	var unlocked := _simulation.is_tech_unlocked(&"logistics")
	if not unlocked:
		_focus_status.text = "Recherchez Logistique pour choisir une spécialisation."
	elif seconds > 0:
		_focus_status.text = "Changement possible dans %d min %02d s de jeu." % [floori(seconds / 60.0), seconds % 60]
	else:
		_focus_status.text = "Une spécialisation à la fois, pour 3 min de jeu minimum. Changement gratuit."
	for id in _focus_buttons:
		var selected: bool = focus.active == id
		var button: Button = _focus_buttons[id]
		button.disabled = selected or not unlocked or seconds > 0
		if id == Focus.BALANCED:
			button.text = "Équilibre actif" if selected else "Revenir à l’équilibre"
			continue
		button.text = "Active" if selected else "Choisir"
		var card: PanelContainer = _focus_cards[id]
		if not card.has_meta("selected") or card.get_meta("selected") != selected:
			card.set_meta("selected", selected)
			var border := KemetTheme.GOLD_BRIGHT if selected else KemetTheme.GOLD_DIM
			card.add_theme_stylebox_override("panel", KemetTheme.make_box(Color("103846") if selected else Color("112439"), border, 7, 1, 9, 7, 2))
	_focus_context[&"economy"].text = "%d contrats · %d commandes en cours" % [_simulation.trade.contracts.size(), _simulation.commissions.active_commissions.size()]
	_focus_context[&"logistics"].text = "%d ouvriers en mission · %d bateaux" % [_simulation.workers.size(), _simulation.river_logistics.boats.size()]
	for id in [&"agriculture", &"industry"]:
		var group: Array = Focus.FOOD if id == &"agriculture" else Focus.MATERIALS
		var count := 0
		var names := PackedStringArray()
		for bid in group:
			count += _simulation.get_building_count(bid)
			names.append(_registry.get_building_display_name(bid))
		_focus_context[id].text = "%d bâtiments favorisés · survol pour la liste" % count
		_focus_context[id].mouse_filter = Control.MOUSE_FILTER_STOP
		_focus_context[id].tooltip_text = ", ".join(names)


func _build_tab_achievements(parent: VBoxContainer) -> void:
	var vb := VBoxContainer.new()
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	parent.add_child(vb)
	_tab_containers.append(vb)

	_ach_summary_lbl = Label.new()
	_ach_summary_lbl.text = "Hauts Faits du Pharaon : 0 / 10"
	_ach_summary_lbl.add_theme_font_override("font", KemetTheme.get_title_font())
	_ach_summary_lbl.add_theme_font_size_override("font_size", 14)
	_ach_summary_lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	vb.add_child(_ach_summary_lbl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)

	_ach_list_vbox = VBoxContainer.new()
	_ach_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ach_list_vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(_ach_list_vbox)


func _refresh_achievements() -> void:
	if _simulation == null or _simulation.achievements == null or _ach_list_vbox == null:
		return
	var ach := _simulation.achievements
	_ach_summary_lbl.text = "Hauts Faits du Pharaon : %d / %d accomplis" % [ach.get_unlocked_count(), ach.get_total_count()]
	for ch in _ach_list_vbox.get_children():
		ch.queue_free()

	for def in AchievementSystem.ACHIEVEMENT_DEFS:
		var aid: StringName = def["id"]
		var done := ach.is_unlocked(aid)
		var card := PanelContainer.new()
		var bg := Color(0.14, 0.12, 0.05, 0.94) if done else Color(0.055, 0.135, 0.215, 0.92)
		var bd := KemetTheme.GOLD_BRIGHT if done else Color(KemetTheme.GOLD_DIM, 0.45)
		card.add_theme_stylebox_override("panel", KemetTheme.make_box(bg, bd, 7, 1, 10, 7, 0))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)

		var text_vb := VBoxContainer.new()
		text_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_vb.add_theme_constant_override("separation", 2)
		row.add_child(text_vb)

		var title_l := Label.new()
		title_l.text = ("★ " if done else "○ ") + str(def["title_fr"])
		title_l.add_theme_font_size_override("font_size", 12)
		title_l.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT if done else KemetTheme.IVORY_LIGHT)
		text_vb.add_child(title_l)

		var desc_l := Label.new()
		desc_l.text = str(def["desc_fr"])
		desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_l.add_theme_font_size_override("font_size", 11)
		desc_l.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS)
		text_vb.add_child(desc_l)

		var prog_l := Label.new()
		prog_l.text = ach.get_progress_text(_simulation, aid)
		prog_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		prog_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		prog_l.add_theme_font_size_override("font_size", 11)
		prog_l.add_theme_color_override("font_color", Color(0.45, 0.94, 0.62) if done else KemetTheme.GOLD_DIM)
		row.add_child(prog_l)

		_ach_list_vbox.add_child(card)


func _build_tab_wonders(parent: VBoxContainer) -> void:
	var vb := VBoxContainer.new()
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	parent.add_child(vb)
	_tab_containers.append(vb)

	_wonders_summary_lbl = Label.new()
	_wonders_summary_lbl.text = "Panthéon des Merveilles de l'Empire"
	_wonders_summary_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_wonders_summary_lbl.add_theme_font_size_override("font_size", 12)
	_wonders_summary_lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	vb.add_child(_wonders_summary_lbl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)

	_wonders_list_vbox = VBoxContainer.new()
	_wonders_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wonders_list_vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(_wonders_list_vbox)


func _refresh_wonders() -> void:
	if _simulation == null or _registry == null or _wonders_list_vbox == null:
		return
	var bonuses := _simulation.get_monument_bonuses_summary()
	var completed_ids: Array = bonuses.get("completed_ids", [])
	var parts: Array[String] = []
	var ws := int(round(float(bonuses.get("worker_speed", 0.0)) * 100.0))
	var rs := int(round(float(bonuses.get("research_speed", 0.0)) * 100.0))
	var sat := int(round(float(bonuses.get("satisfaction", 0.0)) * 100.0))
	var wh := int(bonuses.get("warehouse_cap", 0))
	var pop := int(bonuses.get("bonus_population", 0))
	if ws > 0:
		parts.append("+%d %% vitesse ouvriers" % ws)
	if rs > 0:
		parts.append("+%d %% recherche" % rs)
	if sat > 0:
		parts.append("+%d %% satisfaction" % sat)
	if wh > 0:
		parts.append("+%d cap./entrepôt" % wh)
	if pop > 0:
		parts.append("+%d ouvriers impériaux" % pop)
	var active_str := " • ".join(parts) if not parts.is_empty() else "Aucun bonus encore débloqué — achevez votre premier monument !"
	_wonders_summary_lbl.text = "Merveilles achevées : %d / 6  |  Bonus actifs : %s" % [completed_ids.size(), active_str]

	for c in _wonders_list_vbox.get_children():
		c.queue_free()

	var order: Array[StringName] = [
		&"mastaba", &"grand_obelisk", &"step_pyramid",
		&"solar_temple", &"royal_palace", &"great_pyramid",
	]
	for mid in order:
		var b_data := _registry.get_building(mid)
		if b_data == null:
			continue
		var inst: BuildingInstance = null
		for b_id in _simulation.buildings:
			var cand: BuildingInstance = _simulation.buildings[b_id]
			if cand != null and cand.data != null and cand.data.id == mid:
				inst = cand
				if cand.is_monument_complete():
					break
		var is_done := inst != null and inst.is_monument_complete()
		var is_unlocked := _simulation.is_building_unlocked(mid)
		var bdef: Dictionary = SimulationEngine.MONUMENT_BONUSES.get(mid, {})
		var bonus_lbl := str(bdef.get("label", ""))

		var card := PanelContainer.new()
		var bg := Color(0.11, 0.24, 0.20, 0.92) if is_done else Color(0.08, 0.16, 0.25, 0.90)
		var bd := KemetTheme.GOLD_BRIGHT if is_done else (KemetTheme.TURQUOISE if inst != null else KemetTheme.GOLD_DIM)
		card.add_theme_stylebox_override("panel", KemetTheme.make_box(bg, bd, 8, 1, 10, 8, 2))
		_wonders_list_vbox.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 4)
		card.add_child(cv)

		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		cv.add_child(top)

		var name_l := Label.new()
		name_l.text = "%s (%d×%d)" % [b_data.display_name, b_data.footprint.x, b_data.footprint.y]
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_l.add_theme_font_size_override("font_size", 13)
		name_l.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT if is_done else KemetTheme.IVORY_LIGHT)
		top.add_child(name_l)

		var status_l := Label.new()
		status_l.add_theme_font_size_override("font_size", 11)
		if is_done:
			status_l.text = "Achevée — Bonus actif"
			status_l.add_theme_color_override("font_color", Color(0.46, 0.92, 0.62))
		elif inst != null:
			status_l.text = "En construction — Palier %d / %d" % [inst.tier, b_data.tier_requirements.size()]
			status_l.add_theme_color_override("font_color", Color(0.98, 0.78, 0.32))
		elif is_unlocked:
			status_l.text = "Prête à fonder"
			status_l.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS)
		else:
			var req_tech := _registry.get_tech(b_data.required_tech_id)
			status_l.text = "Requiert : %s" % (req_tech.display_name if req_tech != null else String(b_data.required_tech_id))
			status_l.add_theme_color_override("font_color", Color(0.62, 0.68, 0.74))
		top.add_child(status_l)

		var bonus_row := Label.new()
		bonus_row.text = "Bonus permanent : %s" % bonus_lbl
		bonus_row.add_theme_font_size_override("font_size", 12)
		bonus_row.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT if is_done else Color(0.82, 0.88, 0.92))
		cv.add_child(bonus_row)

		if inst != null and not is_done:
			var req := inst.get_current_tier_requirements()
			var req_tot := 0
			var del_tot := 0
			for k in req:
				var need := int(req[k])
				req_tot += need
				del_tot += mini(need, int(inst.delivered_items.get(k, 0)))
			var pb := ProgressBar.new()
			pb.min_value = 0.0
			pb.max_value = float(maxi(1, req_tot))
			pb.value = float(del_tot)
			pb.show_percentage = true
			pb.custom_minimum_size = Vector2(0, 14)
			cv.add_child(pb)


func _build_tab_citizens(parent: VBoxContainer) -> void:
	var vb := VBoxContainer.new()
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	parent.add_child(vb)
	_tab_containers.append(vb)

	_citizens_summary_lbl = Label.new()
	_citizens_summary_lbl.text = "Citoyens & Main-d'œuvre"
	_citizens_summary_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_citizens_summary_lbl.add_theme_font_size_override("font_size", 12)
	_citizens_summary_lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	vb.add_child(_citizens_summary_lbl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)

	_citizens_list_vbox = VBoxContainer.new()
	_citizens_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_citizens_list_vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(_citizens_list_vbox)


func _describe_item_source_fr(item_id: StringName) -> String:
	if _registry == null or _simulation == null:
		return ""
	for bid in _registry.get_all_building_ids():
		var bd := _registry.get_building(bid)
		if bd == null or not bd.buildable_directly:
			continue
		var produces := bd.output_items.has(item_id)
		var via_alt_recipe := false
		if not produces:
			for rec in _registry.get_recipes_for_building(bid):
				if rec.output_items.has(item_id):
					produces = true
					via_alt_recipe = true
					break
		if produces:
			var suffix := " (recette alt.)" if via_alt_recipe else ""
			if _simulation.is_building_unlocked(bid):
				return "✓ %s%s" % [bd.display_name, suffix]
			var tech_name := _registry.get_tech_display_name(bd.required_tech_id) if bd.required_tech_id != &"" else "Progression"
			return "🔒 %s%s (Tech : %s)" % [bd.display_name, suffix, tech_name]
	return ""


func _refresh_citizens() -> void:
	if _simulation == null or _registry == null or _citizens_list_vbox == null:
		return
	var cn := _simulation.citizen_needs
	var pop := _simulation.get_population_snapshot()
	var free_b := int(pop["total"]) - int(pop.get("assigned", 0))
	var free_str := ("+%d" % free_b) if free_b >= 0 else ("%d" % free_b)
	var prod_pct := int(round(cn.productivity_bonus * 100.0))
	var prod_str := "+%d %%" % prod_pct if prod_pct >= 0 else "%d %%" % prod_pct
	_citizens_summary_lbl.text = "Ouvriers : %d  •  Artisans : %d  •  Nobles : %d  •  Population : %d (Libre : %s)  •  Moral : %d %% (%s productivité)" % [
		cn.worker_hut_count,
		cn.artisan_house_count,
		cn.noble_villa_count,
		int(pop["total"]),
		free_str,
		int(round(cn.overall_satisfaction * 100.0)),
		prod_str,
	]

	for ch in _citizens_list_vbox.get_children():
		ch.queue_free()

	var unmet_essentials := cn.get_active_unmet_essential_summary()
	if not unmet_essentials.is_empty():
		var alert_box := PanelContainer.new()
		alert_box.add_theme_stylebox_override("panel", KemetTheme.make_box(Color(0.32, 0.10, 0.08, 0.94), KemetTheme.TERRACOTTA, 7, 1, 10, 8, 0))
		var alert_row := HBoxContainer.new()
		alert_row.add_theme_constant_override("separation", 10)
		alert_box.add_child(alert_row)
		var mood_ic := TextureRect.new()
		mood_ic.texture = AssetLibrary.get_ui_icon(&"mood_unhappy")
		mood_ic.custom_minimum_size = Vector2(28, 28)
		mood_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		mood_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		mood_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		alert_row.add_child(mood_ic)
		var alert_lines: PackedStringArray = []
		for u in unmet_essentials:
			alert_lines.append("• %s — %s" % [str(u["title_fr"]), str(u["detail_fr"])])
		var alert_lbl := Label.new()
		alert_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		alert_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		alert_lbl.text = "BESOINS ESSENTIELS EN RUPTURE (MALUS -%d %% PRODUCTIVITÉ) :\n%s" % [
			int(round(cn.productivity_penalty * 100.0)),
			"\n".join(alert_lines),
		]
		alert_lbl.add_theme_font_size_override("font_size", 11)
		alert_lbl.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT)
		alert_row.add_child(alert_lbl)
		_citizens_list_vbox.add_child(alert_box)

	var goods_order: Array[StringName] = [&"dates", &"fish", &"bread", &"linen_cloth", &"ration", &"oil", &"precious_goods"]
	var hdr := Label.new()
	hdr.text = "BIENS DE CONSOMMATION CITOYENS (STOCK PARTAGÉ DES ENTREPÔTS)"
	hdr.add_theme_font_size_override("font_size", 11)
	hdr.add_theme_color_override("font_color", KemetTheme.TURQUOISE)
	_citizens_list_vbox.add_child(hdr)

	var crit_worker_food := cn.is_essential_critically_unmet(&"worker_basic_food")
	var crit_artisan_bread := cn.is_essential_critically_unmet(&"artisan_bread")
	var crit_artisan_linen := cn.is_essential_critically_unmet(&"artisan_linen_cloth")

	for iid in goods_order:
		var item := _registry.get_item(iid)
		if item == null:
			continue
		var sat := float(cn.item_satisfaction.get(iid, 0.0))
		var bal := CitizenNeedsSystem.get_item_balance_summary(_simulation, iid)
		var prod_pm := float(bal["prod_per_min"])
		var cit_pm := float(bal["citizen_demand_per_min"])
		var stock_wh := int(_simulation.shared_warehouse_pool.get(iid, 0))

		var card := PanelContainer.new()
		var ok_sat := sat >= 0.5
		var is_crit := (not ok_sat) and (
			(crit_worker_food and (iid == &"dates" or iid == &"fish"))
			or (crit_artisan_bread and iid == &"bread")
			or (crit_artisan_linen and iid == &"linen_cloth")
		)
		var bd_col := KemetTheme.TERRACOTTA if is_crit else (Color(0.28, 0.84, 0.54, 0.78) if ok_sat else Color(KemetTheme.GOLD_DIM, 0.55))
		var bg_col := Color(0.20, 0.08, 0.07, 0.94) if is_crit else Color(0.055, 0.135, 0.215, 0.94)
		card.add_theme_stylebox_override("panel", KemetTheme.make_box(bg_col, bd_col, 7, 1, 10, 6, 0))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)

		var ic := TextureRect.new()
		ic.texture = AssetLibrary.get_resource_icon(iid)
		ic.custom_minimum_size = Vector2(22, 22)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(ic)

		var name_col := VBoxContainer.new()
		name_col.custom_minimum_size = Vector2(205, 0)
		name_col.add_theme_constant_override("separation", 1)
		row.add_child(name_col)

		var name_l := Label.new()
		name_l.text = _registry.get_item_display_name(iid)
		name_l.add_theme_font_size_override("font_size", 12)
		name_l.add_theme_color_override("font_color", Color(0.98, 0.95, 0.87))
		name_col.add_child(name_l)

		var src_l := Label.new()
		src_l.text = _describe_item_source_fr(iid)
		src_l.add_theme_font_size_override("font_size", 10)
		src_l.add_theme_color_override("font_color", Color(0.96, 0.78, 0.36) if "🔒" in src_l.text else Color(0.56, 0.88, 0.72))
		name_col.add_child(src_l)

		var bar := ProgressBar.new()
		bar.min_value = 0.0
		bar.max_value = 100.0
		bar.value = sat * 100.0
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(96, 8)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var b_bg := StyleBoxFlat.new()
		b_bg.bg_color = Color(0.025, 0.07, 0.12, 0.95)
		b_bg.set_corner_radius_all(4)
		var b_fill := StyleBoxFlat.new()
		b_fill.bg_color = Color(0.32, 0.88, 0.56) if ok_sat else Color(0.92, 0.68, 0.28)
		b_fill.set_corner_radius_all(4)
		bar.add_theme_stylebox_override("background", b_bg)
		bar.add_theme_stylebox_override("fill", b_fill)
		row.add_child(bar)

		var stat_l := Label.new()
		stat_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stat_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		stat_l.text = "Stock : %d   •   Prod : +%.1f/m   •   Demande : -%.1f/m" % [stock_wh, prod_pm, cit_pm]
		stat_l.add_theme_font_size_override("font_size", 11)
		stat_l.add_theme_color_override("font_color", Color(0.45, 0.92, 0.62) if (prod_pm >= cit_pm and cit_pm > 0.0) else KemetTheme.TEXT_ON_LAPIS)
		row.add_child(stat_l)

		_citizens_list_vbox.add_child(card)

	# Civic services summary
	_citizens_list_vbox.add_child(KemetTheme.make_ornament_divider(KemetTheme.GOLD_DIM))
	var srv_lbl := Label.new()
	srv_lbl.text = "SERVICES CIVIQUES : Puits urbains (%d)  •  Bazars du Nil (%d)  •  Sanctuaires de Maât (%d)  •  Bonus main-d'œuvre services : +%d" % [
		_simulation.get_building_count(DataRegistry.BUILDING_CITY_WELL),
		_simulation.get_building_count(DataRegistry.BUILDING_BAZAAR),
		_simulation.get_building_count(DataRegistry.BUILDING_SHRINE_MAAT),
		cn.service_bonus_population,
	]
	srv_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	srv_lbl.add_theme_font_size_override("font_size", 11)
	srv_lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	_citizens_list_vbox.add_child(srv_lbl)


func _build_tab_prosperity(parent: VBoxContainer) -> void:
	var vb := VBoxContainer.new()
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	parent.add_child(vb)
	_tab_containers.append(vb)

	_prosp_stage_lbl = Label.new()
	_prosp_stage_lbl.text = "Petit village — Prospérité : 0"
	_prosp_stage_lbl.add_theme_font_override("font", KemetTheme.get_title_font())
	_prosp_stage_lbl.add_theme_font_size_override("font_size", 15)
	_prosp_stage_lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	vb.add_child(_prosp_stage_lbl)

	_prosp_bar = ProgressBar.new()
	_prosp_bar.custom_minimum_size = Vector2(0, 12)
	_prosp_bar.show_percentage = false
	_prosp_bar.max_value = 100.0
	vb.add_child(_prosp_bar)

	_prosp_threat_lbl = Label.new()
	_prosp_threat_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prosp_threat_lbl.add_theme_font_size_override("font_size", 12)
	_prosp_threat_lbl.add_theme_color_override("font_color", Color(0.55, 0.90, 0.65))
	vb.add_child(_prosp_threat_lbl)

	vb.add_child(KemetTheme.make_ornament_divider(KemetTheme.GOLD_DIM))

	var f_hdr := Label.new()
	f_hdr.text = "Facteurs de prospérité du royaume"
	f_hdr.add_theme_font_size_override("font_size", 12)
	f_hdr.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT)
	vb.add_child(f_hdr)

	_prosp_factors_vbox = VBoxContainer.new()
	_prosp_factors_vbox.add_theme_constant_override("separation", 4)
	vb.add_child(_prosp_factors_vbox)


func _refresh_prosperity() -> void:
	if _simulation == null or _simulation.prosperity == null or _prosp_stage_lbl == null:
		return
	var snap := _simulation.prosperity.get_snapshot()
	var score := float(snap["score"])
	var next_t := maxf(1.0, float(snap["next_threshold"]))
	var stage_nm := str(snap["stage_name_fr"])
	var threat := float(snap["threat_level"])
	_prosp_stage_lbl.text = "✦ %s — Prospérité : %d (prochain palier : %d)" % [stage_nm, int(round(score)), int(round(next_t))]
	_prosp_bar.value = clampf((score / next_t) * 100.0, 0.0, 100.0)
	_prosp_threat_lbl.text = "Attractivité / Menace extérieure : %d %% — %s" % [int(round(threat)), str(snap["threat_desc_fr"])]
	var t_col := Color(0.45, 0.90, 0.60) if threat < 15.0 else (KemetTheme.GOLD_BRIGHT if threat < 50.0 else Color(0.96, 0.45, 0.36))
	_prosp_threat_lbl.add_theme_color_override("font_color", t_col)

	for ch in _prosp_factors_vbox.get_children():
		ch.queue_free()
	var labels: Dictionary = {
		"population": "Population",
		"infrastructure": "Infrastructures & niveaux",
		"production": "Volume de production / min",
		"precious_wealth": "Richesses précieuses",
		"monuments": "Monuments achevés",
		"territory": "Territoire exploré",
		"trade": "Activité commerciale",
	}
	var facs: Dictionary = snap["factors"]
	for k in ["population", "infrastructure", "production", "precious_wealth", "monuments", "territory", "trade"]:
		var val := float(facs.get(k, 0.0))
		var row := HBoxContainer.new()
		var n_lbl := Label.new()
		n_lbl.text = "• %s" % str(labels[k])
		n_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n_lbl.add_theme_font_size_override("font_size", 11)
		n_lbl.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS)
		row.add_child(n_lbl)
		var v_lbl := Label.new()
		v_lbl.text = "+%d pts" % int(round(val))
		v_lbl.add_theme_font_size_override("font_size", 11)
		v_lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT if val > 0.5 else KemetTheme.TEXT_ON_LAPIS_MUTED)
		row.add_child(v_lbl)
		_prosp_factors_vbox.add_child(row)

	# Phase 6 Nile Season & Weather Forecast section inside Prosperity & Threat tab
	if _simulation.environment != null:
		_prosp_factors_vbox.add_child(KemetTheme.make_ornament_divider(KemetTheme.GOLD_DIM))
		var env_lbl := Label.new()
		env_lbl.text = "Nil (An %d) : %s  •  %s" % [
			_simulation.environment.year_count,
			_simulation.environment.get_season_name_fr(),
			_simulation.environment.get_forecast_text_fr(),
		]
		env_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		env_lbl.add_theme_font_size_override("font_size", 11)
		env_lbl.add_theme_color_override("font_color", Color(0.62, 0.88, 0.96))
		_prosp_factors_vbox.add_child(env_lbl)

	# Phase 3 Defense & Bandit Camps section inside Prosperity & Threat tab!
	if _simulation.threats != null:
		_prosp_factors_vbox.add_child(KemetTheme.make_ornament_divider(KemetTheme.GOLD_DIM))
		var sec_lbl := Label.new()
		sec_lbl.text = "Sécurité : %d raids repoussés • %d camps neutralisés" % [_simulation.threats.total_raids_repelled, _simulation.threats.total_camps_neutralized]
		sec_lbl.add_theme_font_size_override("font_size", 11)
		sec_lbl.add_theme_color_override("font_color", KemetTheme.TURQUOISE)
		_prosp_factors_vbox.add_child(sec_lbl)

		var ready_barracks_id := -1
		for b_id in _simulation.buildings:
			var bb: BuildingInstance = _simulation.buildings[b_id]
			if not bb.is_under_construction and not bb.is_paused and bb.data.id == DataRegistry.BUILDING_BARRACKS:
				ready_barracks_id = bb.id
				break

		for camp in _simulation.threats.get_active_discovered_camps():
			var cid := int(camp["id"])
			var cp: Vector2 = camp["world_pos"]
			var crow := HBoxContainer.new()
			crow.add_theme_constant_override("separation", 6)
			var clbl := Label.new()
			clbl.text = "⚔ Camp de bandits #%d (force %.1f)" % [cid, float(camp["strength"])]
			clbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			clbl.add_theme_font_size_override("font_size", 11)
			clbl.add_theme_color_override("font_color", Color(0.98, 0.62, 0.54))
			crow.add_child(clbl)

			var loc_btn := Button.new()
			loc_btn.text = "Localiser"
			loc_btn.focus_mode = Control.FOCUS_NONE
			loc_btn.add_theme_font_size_override("font_size", 10)
			loc_btn.pressed.connect(func() -> void:
				focus_building_requested.emit(-1, cp)
				close_requested.emit()
			)
			crow.add_child(loc_btn)

			if ready_barracks_id != -1:
				var exp_btn := Button.new()
				var exp_check := _simulation.threats.can_launch_expedition(_simulation, ready_barracks_id, cid)
				exp_btn.text = "Expédition"
				exp_btn.disabled = not bool(exp_check["ok"])
				exp_btn.tooltip_text = str(exp_check["reason_fr"]) if not bool(exp_check["ok"]) else "Envoie une expédition automatisée depuis votre Caserne royale."
				exp_btn.focus_mode = Control.FOCUS_NONE
				exp_btn.add_theme_font_size_override("font_size", 10)
				var cap_bid := ready_barracks_id
				var cap_cid := cid
				exp_btn.pressed.connect(func() -> void:
					if _simulation.threats.launch_expedition_against_camp(_simulation, cap_bid, cap_cid):
						refresh()
				)
				crow.add_child(exp_btn)
			_prosp_factors_vbox.add_child(crow)


func _build_tab_commissions(parent: VBoxContainer) -> void:
	var vb := VBoxContainer.new()
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 6)
	parent.add_child(vb)
	_tab_containers.append(vb)

	_comm_status_lbl = Label.new()
	_comm_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_comm_status_lbl.add_theme_font_size_override("font_size", 12)
	_comm_status_lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	vb.add_child(_comm_status_lbl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)

	_comm_list_vbox = VBoxContainer.new()
	_comm_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_comm_list_vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(_comm_list_vbox)


func _refresh_commissions() -> void:
	if _simulation == null or _simulation.commissions == null or _comm_list_vbox == null:
		return
	var rc := _simulation.commissions
	var has_depot := rc.has_operational_depot(_simulation)
	if has_depot:
		_comm_status_lbl.text = "Comptoir royal opérationnel • %d commandes honorées • Actives : %d / %d" % [rc.total_completed, rc.active_commissions.size(), rc.MAX_ACTIVE]
		_comm_status_lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	else:
		_comm_status_lbl.text = "⚠ Construisez un Comptoir royal (onglet Logistique) pour livrer vos commandes royales."
		_comm_status_lbl.add_theme_color_override("font_color", Color(0.98, 0.72, 0.34))

	for child in _comm_list_vbox.get_children():
		child.queue_free()

	# Phase 1 Optional Intermediate Industrial Milestone (contextual guidance)
	if _simulation.milestones != null:
		var nxt := _simulation.milestones.get_next_milestone(_simulation)
		if not nxt.is_empty():
			var m_lbl := Label.new()
			m_lbl.text = "◈ Jalon industriel facultatif (%d/%d) : %s — %s" % [
				int(nxt["done_count"]),
				int(nxt["total_count"]),
				str(nxt["title_fr"]),
				str(nxt["progress_text"]),
			]
			m_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			m_lbl.add_theme_font_size_override("font_size", 12)
			m_lbl.add_theme_color_override("font_color", Color(0.54, 0.94, 0.72))
			_comm_list_vbox.add_child(m_lbl)
			var h_lbl := Label.new()
			h_lbl.text = "   %s" % str(nxt["hint_fr"])
			h_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			h_lbl.add_theme_font_size_override("font_size", 11)
			h_lbl.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS_MUTED)
			_comm_list_vbox.add_child(h_lbl)
			_comm_list_vbox.add_child(KemetTheme.make_ornament_divider(KemetTheme.GOLD_DIM))

	if not rc.active_commissions.is_empty():
		var ah := Label.new()
		ah.text = "Commandes en cours"
		ah.add_theme_font_size_override("font_size", 12)
		ah.add_theme_color_override("font_color", KemetTheme.TURQUOISE)
		_comm_list_vbox.add_child(ah)
		for c in rc.active_commissions:
			var card := VBoxContainer.new()
			card.add_theme_constant_override("separation", 2)
			var top_row := HBoxContainer.new()
			var t_lbl := Label.new()
			var t_rem := float(c.get("time_remaining", 0.0))
			var timer_txt := (" • %ds" % int(t_rem)) if float(c.get("time_limit", 0.0)) > 0.0 else " • Sans délai"
			t_lbl.text = "★ %s%s" % [str(c["title_fr"]), timer_txt]
			t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			t_lbl.add_theme_font_size_override("font_size", 12)
			t_lbl.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT)
			top_row.add_child(t_lbl)
			var ab_btn := Button.new()
			ab_btn.text = "Abandonner"
			ab_btn.focus_mode = Control.FOCUS_NONE
			ab_btn.add_theme_font_size_override("font_size", 10)
			var cid := int(c["id"])
			ab_btn.pressed.connect(func() -> void:
				rc.abandon_commission(_simulation, cid)
				_refresh_commissions()
			)
			top_row.add_child(ab_btn)
			card.add_child(top_row)
			var prog_parts: PackedStringArray = []
			for k in (c["req"] as Dictionary):
				var iid := StringName(k)
				prog_parts.append("%s %d/%d" % [_registry.get_item_display_name(iid), int(c["delivered"].get(iid, 0)), int(c["req"][k])])
			var d_lbl := Label.new()
			d_lbl.text = "   Livré : %s  |  Récompense : %s (+%.0f prosp.)" % [", ".join(prog_parts), _simulation.format_cost_fr(_simulation.kingdom_focus.rewards(c["reward"])), float(c["prosperity_bonus"])]
			d_lbl.add_theme_font_size_override("font_size", 11)
			d_lbl.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS_MUTED)
			card.add_child(d_lbl)
			_comm_list_vbox.add_child(card)

	var avh := Label.new()
	avh.text = "Offres disponibles"
	avh.add_theme_font_size_override("font_size", 12)
	avh.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT)
	_comm_list_vbox.add_child(avh)
	for c in rc.available_commissions:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var info := Label.new()
		info.text = "[Ère %d] %s — Demande : %s → Récompense : %s" % [int(c["era"]), str(c["title_fr"]), _simulation.format_cost_fr(c["req"]), _simulation.format_cost_fr(_simulation.kingdom_focus.rewards(c["reward"]))]
		var timed := float(c.time_limit) > 0
		info.text += " · %d min" % int(c.time_limit / 60) if timed else " · Sans délai"
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_theme_font_size_override("font_size", 11)
		info.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS)
		row.add_child(info)
		var acc_btn := Button.new()
		acc_btn.text = "Accepter"
		acc_btn.focus_mode = Control.FOCUS_NONE
		acc_btn.disabled = rc.active_commissions.size() >= rc.MAX_ACTIVE or (timed and not has_depot)
		if timed and not has_depot:
			acc_btn.tooltip_text = "Terminez ou réactivez le Comptoir royal avant de lancer le compte à rebours."
		acc_btn.add_theme_font_size_override("font_size", 10)
		var cid := int(c["id"])
		acc_btn.pressed.connect(func() -> void:
			rc.accept_commission(_simulation, cid)
			_refresh_commissions()
		)
		row.add_child(acc_btn)
		_comm_list_vbox.add_child(row)

	# Phase 8 External Trade section
	if _simulation.trade != null:
		_comm_list_vbox.add_child(KemetTheme.make_ornament_divider(KemetTheme.GOLD_DIM))
		var tr_hdr := Label.new()
		tr_hdr.text = "Commerce extérieur (%d échanges réalisés)" % _simulation.trade.total_exchanges
		tr_hdr.add_theme_font_size_override("font_size", 12)
		tr_hdr.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
		_comm_list_vbox.add_child(tr_hdr)

		var first_post_id := -1
		for b_id in _simulation.buildings:
			var bb: BuildingInstance = _simulation.buildings[b_id]
			if not bb.is_under_construction and (bb.data.id == DataRegistry.BUILDING_TRADING_POST or bb.data.id == DataRegistry.BUILDING_RIVER_PORT):
				first_post_id = bb.id
				break
		if first_post_id == -1:
			var hint := Label.new()
			hint.text = "Construisez un Comptoir commercial ou un Port fluvial pour activer des contrats d'échange automatisés."
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			hint.add_theme_font_size_override("font_size", 11)
			hint.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS_MUTED)
			_comm_list_vbox.add_child(hint)
		else:
			for oid in _simulation.trade.TRADE_OFFERS:
				var off: Dictionary = _simulation.trade.TRADE_OFFERS[oid]
				var orow := HBoxContainer.new()
				orow.add_theme_constant_override("separation", 6)
				var olbl := Label.new()
				olbl.text = "%s : %d %s → %d %s" % [
					str(off["partner_fr"]),
					int(off["export_qty"]),
					_registry.get_item_display_name(off["export_item"]),
					_simulation.kingdom_focus.trade_quantity(int(off["import_qty"])),
					_registry.get_item_display_name(off["import_item"]),
				]
				olbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				olbl.add_theme_font_size_override("font_size", 11)
				olbl.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS)
				orow.add_child(olbl)
				var add_btn := Button.new()
				add_btn.text = "+ Contrat"
				add_btn.focus_mode = Control.FOCUS_NONE
				add_btn.add_theme_font_size_override("font_size", 10)
				var cap_pid := first_post_id
				var cap_oid: StringName = oid
				add_btn.pressed.connect(func() -> void:
					_simulation.trade.create_contract(_simulation, cap_pid, cap_oid, 10, 120)
					_refresh_commissions()
				)
				orow.add_child(add_btn)
				_comm_list_vbox.add_child(orow)


func _refresh_chart() -> void:
	if _selected_chart_item_id == &"" or _simulation == null or _simulation.stats == null:
		return
	for p_val in _chart_period_btns:
		(_chart_period_btns[p_val] as Button).theme_type_variation = &"GoldAction" if (p_val == _chart_period_samples) else &""
	_style_chart_item_buttons()
	var iid: StringName = _selected_chart_item_id
	var item := _registry.get_item(iid) if _registry != null else null
	if _chart_picker_btn != null:
		_chart_picker_btn.icon = (_icon_fn.call(item, 20) if _icon_fn.is_valid() else AssetLibrary.get_resource_icon(iid)) if item != null else null
		_chart_picker_btn.text = "%s  ▾" % (item.display_name if item != null else String(iid))
	var series := _simulation.stats.get_item_history_series(iid, _chart_period_samples)
	var summary := _simulation.stats.get_item_summary(_simulation, iid, _chart_period_samples)
	_chart_canvas.set_series(series["prod_per_min"], series["cons_per_min"], series["stock"])
	_chart_summary_lbl.text = "● Prod: +%.1f/m  |  ● Cons: -%.1f/m  |  ● Stock: %d (cap. %d)  |  Transit: %d" % [
		float(summary["produced_per_min"]),
		float(summary["consumed_per_min"]),
		int(summary["stock"]),
		int(summary["storage_capacity"]),
		int(summary["in_transit"]),
	]


func _refresh_prod_table() -> void:
	if _prod_list_vbox == null or _simulation == null or _simulation.stats == null:
		return
	for c in _prod_list_vbox.get_children():
		c.queue_free()
	for iid in _registry.get_all_item_ids():
		var item := _registry.get_item(iid)
		if item == null:
			continue
		var s := _simulation.stats.get_item_summary(_simulation, iid, _chart_period_samples)
		var prod := float(s["produced_per_min"])
		var cons := float(s["consumed_per_min"])
		var stock := int(s["stock"])
		if prod < 0.05 and cons < 0.05 and stock == 0:
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_prod_list_vbox.add_child(row)

		var ic := TextureRect.new()
		ic.texture = _icon_fn.call(item, 18) if _icon_fn.is_valid() else AssetLibrary.get_resource_icon(iid)
		ic.custom_minimum_size = Vector2(18, 18)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(ic)

		var nl := Label.new()
		nl.text = item.display_name
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nl.add_theme_font_size_override("font_size", 11)
		nl.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT)
		row.add_child(nl)

		var dl := Label.new()
		var net := prod - cons
		dl.text = "+%.1f / -%.1f  (net %+.1f)" % [prod, cons, net]
		dl.add_theme_font_size_override("font_size", 11)
		dl.add_theme_color_override("font_color", Color(0.55, 0.90, 0.56) if net >= 0.0 else Color(0.96, 0.52, 0.44))
		row.add_child(dl)


func _refresh_diagnostics() -> void:
	if _diag_list_vbox == null or _simulation == null:
		return
	for c in _diag_list_vbox.get_children():
		c.queue_free()

	var issues := _simulation.get_industrial_diagnostics(32)
	_diag_count_lbl.text = "Aucun goulot détecté — votre industrie fonctionne à plein régime !" if issues.is_empty() else "%d problème(s) industriel(s) détecté(s)" % issues.size()

	for iss in issues:
		var card := PanelContainer.new()
		var sev := int(iss.get("severity", 1))
		var b_col := KemetTheme.CRIMSON if sev >= 3 else (KemetTheme.GOLD_BASE if sev == 2 else KemetTheme.TURQUOISE)
		card.add_theme_stylebox_override("panel", KemetTheme.make_box(KemetTheme.LAPIS_DEEP, b_col, 8, 1, 10, 6, 0))
		_diag_list_vbox.add_child(card)

		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		card.add_child(hb)

		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_theme_constant_override("separation", 2)
		hb.add_child(vb)

		var tl := Label.new()
		tl.text = str(iss.get("title_fr", ""))
		tl.add_theme_font_size_override("font_size", 12)
		tl.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT)
		vb.add_child(tl)

		var dl := Label.new()
		dl.text = str(iss.get("detail_fr", ""))
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.add_theme_font_size_override("font_size", 11)
		dl.add_theme_color_override("font_color", Color(0.76, 0.80, 0.84))
		vb.add_child(dl)

		var bid := int(iss.get("building_id", -1))
		var wpos: Vector2 = iss.get("world_pos", Vector2.ZERO)
		var loc_btn := Button.new()
		loc_btn.text = "Localiser"
		loc_btn.focus_mode = Control.FOCUS_NONE
		loc_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		loc_btn.add_theme_font_size_override("font_size", 11)
		loc_btn.pressed.connect(func() -> void:
			focus_building_requested.emit(bid, wpos)
		)
		hb.add_child(loc_btn)


func _refresh_routes_list() -> void:
	if _routes_list_vbox == null or _simulation == null:
		return
	for c in _routes_list_vbox.get_children():
		c.queue_free()

	if _simulation.logistics_routes.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "Aucune route logistique dédiée. Sélectionnez un bâtiment pour créer une liaison."
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.add_theme_font_size_override("font_size", 11)
		empty_lbl.add_theme_color_override("font_color", Color(0.70, 0.76, 0.82))
		_routes_list_vbox.add_child(empty_lbl)
		return

	for r_id in _simulation.logistics_routes:
		var r: Variant = _simulation.logistics_routes[r_id]
		var orig_b: BuildingInstance = _simulation.buildings.get(r.origin_id, null)
		var dst_b: BuildingInstance = _simulation.buildings.get(r.destination_id, null)
		if orig_b == null or dst_b == null:
			continue
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 6)
		_routes_list_vbox.add_child(hb)

		var items_txt := "Toutes"
		if not r.items.is_empty():
			var names: PackedStringArray = []
			for iid in r.items:
				names.append(_registry.get_item_display_name(iid))
			items_txt = ", ".join(names)

		var lbl := Label.new()
		lbl.text = "#%d  %s → %s (%s%s)" % [
			r.id,
			orig_b.data.display_name,
			dst_b.data.display_name,
			items_txt,
			(" • cible %d" % r.target_quantity) if r.target_quantity > 0 else "",
		]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT)
		hb.add_child(lbl)

		var del_btn := Button.new()
		del_btn.text = "✕"
		del_btn.focus_mode = Control.FOCUS_NONE
		del_btn.custom_minimum_size = Vector2(24, 24)
		var captured_rid: int = r.id
		del_btn.pressed.connect(func() -> void:
			_simulation.remove_logistics_route(captured_rid)
			_refresh_routes_list()
		)
		hb.add_child(del_btn)

	# Phase 9 Regional Industrial Centers & Quick Navigation
	if _simulation.regions != null:
		var regs := _simulation.regions.analyze_regions(_simulation)
		if not regs.is_empty():
			_routes_list_vbox.add_child(KemetTheme.make_ornament_divider(KemetTheme.GOLD_DIM))
			var rh := Label.new()
			rh.text = "Centres industriels régionaux (%d)" % regs.size()
			rh.add_theme_font_size_override("font_size", 11)
			rh.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
			_routes_list_vbox.add_child(rh)
			for reg in regs:
				var rrow := HBoxContainer.new()
				rrow.add_theme_constant_override("separation", 6)
				var rlbl := Label.new()
				rlbl.text = "• %s [%s] — %d bât., %.0f/m, %d alertes" % [
					str(reg["name_fr"]),
					str(reg["specialization_fr"]),
					int(reg["building_count"]),
					float(reg["throughput_per_min"]),
					int(reg["issues_count"]),
				]
				rlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				rlbl.add_theme_font_size_override("font_size", 11)
				rlbl.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS)
				rrow.add_child(rlbl)
				var nav_btn := Button.new()
				nav_btn.text = "Aller"
				nav_btn.focus_mode = Control.FOCUS_NONE
				nav_btn.add_theme_font_size_override("font_size", 10)
				var cp: Vector2 = reg["center_world"]
				nav_btn.pressed.connect(func() -> void:
					focus_building_requested.emit(-1, cp)
					close_requested.emit()
				)
				rrow.add_child(nav_btn)
				_routes_list_vbox.add_child(rrow)


class _HistoryChartControl extends Control:
	var _prod: PackedFloat32Array = PackedFloat32Array()
	var _cons: PackedFloat32Array = PackedFloat32Array()
	var _stock: PackedFloat32Array = PackedFloat32Array()

	func set_series(p: PackedFloat32Array, c: PackedFloat32Array, s: PackedFloat32Array) -> void:
		_prod = p
		_cons = c
		_stock = s
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if r.size.x < 10.0 or r.size.y < 10.0:
			return
		# Subtle horizontal grid lines
		for i in range(1, 4):
			var gy := r.size.y * (float(i) / 4.0)
			draw_line(Vector2(0, gy), Vector2(r.size.x, gy), Color(0.28, 0.40, 0.52, 0.30), 1.0)
		var n := _prod.size()
		if n < 2:
			return
		var max_rate := 1.0
		var max_stock := 1.0
		for i in range(n):
			max_rate = maxf(max_rate, maxf(_prod[i], _cons[i]))
			max_stock = maxf(max_stock, _stock[i])
		_draw_series(_stock, max_stock, Color(0.25, 0.78, 0.86, 0.75), 1.6)
		_draw_series(_prod, max_rate, Color(0.96, 0.82, 0.34, 0.95), 2.2)
		_draw_series(_cons, max_rate, Color(0.94, 0.42, 0.34, 0.90), 2.0)

	func _draw_series(arr: PackedFloat32Array, max_v: float, col: Color, width: float) -> void:
		var n := arr.size()
		if n < 2:
			return
		var pts := PackedVector2Array()
		for i in range(n):
			var x := (float(i) / float(n - 1)) * (size.x - 8.0) + 4.0
			var y := size.y - 6.0 - clampf(arr[i] / max_v, 0.0, 1.0) * (size.y - 12.0)
			pts.append(Vector2(x, y))
		draw_polyline(pts, col, width, true)

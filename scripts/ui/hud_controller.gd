class_name HudController
extends CanvasLayer

signal tool_selected(tool_id: StringName)
signal inspector_closed()
signal speed_selected(speed_scale: float)
signal camera_recenter_requested()
signal research_requested(tech_id: StringName)
signal active_research_toggled(tech_id: StringName)
signal monument_upgrade_requested()
signal monument_focus_requested()
signal alert_focus_requested(status_flag: int)
signal diagnostic_focus_requested(building_id: int, world_pos: Vector2)
signal overlay_selected(overlay_mode: int)
signal building_upgrade_requested(building_id: int)
signal building_upgrade_cancel_requested(building_id: int)
signal building_cart_toggled(building_id: int, enabled: bool)
signal building_pause_toggled(building_id: int, paused: bool)
signal building_priority_changed(building_id: int, priority: int)
signal building_duplicate_requested(building_id: int)
signal building_relocate_requested(building_id: int)
signal building_delete_requested(building_id: int)
signal building_delete_confirmed(building_id: int)
signal victory_continue_requested()
signal pause_menu_requested()
signal pause_resume_requested()
signal transfer_withdraw_requested(building_id: int, item_id: StringName, qty: int)
signal transfer_deposit_requested(building_id: int, item_id: StringName, qty: int)
signal transfer_deposit_all_requested(building_id: int)
signal save_requested()
signal load_requested()
signal new_game_requested()
signal main_menu_requested()
signal nile_crossing_requested(port_id: int)
signal quit_requested()

const PAUSE_MENU_SCENE := preload("res://scenes/ui/pause_menu.tscn")
const ROYAL_BANNER_TEX := preload("res://assets/ui/royal_monument_banner.png")
const NOTIF_BELL_ICON := preload("res://assets/icons/ui/notif_bell.png")
const ICON_PROSPERITY := preload("res://assets/icons/ui/prosperity.png")
const ICON_SEARCH_LENS := preload("res://assets/icons/ui/search_lens.png")
const ICON_ALERT_WARNING := preload("res://assets/icons/ui/alert_warning.png")
const ICON_ALERT_PICKAXE := preload("res://assets/icons/ui/alert_pickaxe.png")
const ICON_POCKET_SATCHEL := preload("res://assets/icons/ui/pocket_satchel.png")
const ResourceInventoryPanelScript := preload("res://scripts/ui/resource_inventory_panel.gd")
const IndustrialDashboardPanelScript := preload("res://scripts/ui/industrial_dashboard_panel.gd")
const InspectorLogisticsSectionScript := preload("res://scripts/ui/inspector_logistics_section.gd")

const TOOL_SELECT: StringName = &"select"
const TOOL_ROAD: StringName = &"road"
const TOOL_PAVED_ROAD: StringName = &"paved_road"
const TOOL_ROYAL_ROAD: StringName = &"royal_road"
const TOOL_CLEAR: StringName = &"clear"
const TOOL_ERASE: StringName = &"erase"
const TOOL_RELOCATE: StringName = &"relocate"
const TOOL_BLUEPRINT_COPY: StringName = &"blueprint_copy"
const TOOL_BLUEPRINT_PASTE: StringName = &"blueprint_paste"

const DOCK_CAT_ALL: StringName = &"all"
const DOCK_CAT_ROADS: StringName = &"roads"
const DOCK_CAT_EXTRACTION: StringName = &"extraction"
const DOCK_CAT_PRODUCTION: StringName = &"production"
const DOCK_CAT_LOGISTICS: StringName = &"logistics"
const DOCK_CAT_KNOWLEDGE: StringName = &"knowledge"
const DOCK_CAT_DEFENSE: StringName = &"defense"
const CATEGORY_ICONS := {
	DOCK_CAT_ROADS: preload("res://assets/ui/catalog/roads.svg"),
	DOCK_CAT_EXTRACTION: preload("res://assets/ui/catalog/extraction.svg"),
	DOCK_CAT_PRODUCTION: preload("res://assets/ui/catalog/production.svg"),
	DOCK_CAT_LOGISTICS: preload("res://assets/ui/catalog/logistics.svg"),
	DOCK_CAT_KNOWLEDGE: preload("res://assets/ui/catalog/knowledge.svg"),
	DOCK_CAT_DEFENSE: preload("res://assets/ui/catalog/defense.svg"),
	DOCK_CAT_ALL: preload("res://assets/ui/catalog/all.svg"),
}
const DOCK_CAT_ORDER: Array[StringName] = [
	DOCK_CAT_ROADS,
	DOCK_CAT_EXTRACTION,
	DOCK_CAT_PRODUCTION,
	DOCK_CAT_LOGISTICS,
	DOCK_CAT_KNOWLEDGE,
	DOCK_CAT_DEFENSE,
	DOCK_CAT_ALL,
]
const DOCK_CAT_LABELS: Dictionary = {
	DOCK_CAT_ROADS: "Routes",
	DOCK_CAT_EXTRACTION: "Extraction",
	DOCK_CAT_PRODUCTION: "Ateliers",
	DOCK_CAT_LOGISTICS: "Logistique",
	DOCK_CAT_KNOWLEDGE: "Savoirs",
	DOCK_CAT_DEFENSE: "Défense",
	DOCK_CAT_ALL: "Tout",
}

var active_tool: StringName = TOOL_SELECT
var active_dock_category: StringName = DOCK_CAT_EXTRACTION
var ordered_tool_ids: Array[StringName] = []

var _registry: DataRegistry = null
var _simulation: SimulationEngine = null

var _top_bar_panel: PanelContainer
var _monument_card: PanelContainer
var _monument_body: VBoxContainer
var _monument_collapse_btn: Button
var _monument_collapsed: bool = false
var _monument_thumb: TextureRect
var _monument_tier_subtitle: Label
var _monument_steps_hbox: HBoxContainer
var _last_monument_delivered: int = -1
var _last_monument_tier: int = -1
var _stock_cells: Dictionary = {}
var _stock_chest := Button.new()

var _top_title_label: Label
var _top_reqs_flow: HFlowContainer
var _top_progress_bar: ProgressBar
var _global_stock_clip: Control
var _global_stock_hbox: HBoxContainer
var _resources_toggle_btn: Button
var _prosperity_btn: Button
var _notif_bell_btn: Button
var _notif_panel: PanelContainer
var _notif_list_vbox: VBoxContainer
var _last_notif_count: int = -1
var _ind_milestone_panel: PanelContainer
var _ind_milestone_label: Label
var _ind_milestone_collapsed: bool = false
const Guide := preload("res://scripts/ui/progression_guide.gd")
var _guide_body := VBoxContainer.new()
var _guide_fold := preload("res://scripts/ui/tracker_fold.gd").new()
var _monument_fold := preload("res://scripts/ui/tracker_fold.gd").new()
var _research_track_id: StringName = &""
var _guide_thumb := TextureRect.new()
var _guide_progress := Label.new()
var _guide_recipe := Label.new()
var _guide_detail := Label.new()
var _guide_bar := ProgressBar.new()
var _guide_action := Button.new()
var _guide_timer := 0.0
var _pop_btn: Button
var _pop_cache: Vector2i = Vector2i(-1, -1)
var _satisfaction_btn: Button
var _sat_cache: Vector3i = Vector3i(-1, -1, -1)
var _ration_buff_panel: PanelContainer
var _ration_buff_label: Label
var _active_research_btn: Button
var _active_research_icon: TextureRect
var _active_research_name: Label
var _active_research_pct: Label
var _active_research_bar: ProgressBar
var _upgrade_monument_btn: Button

var _alert_grid: GridContainer
var _alert_counts_cache: Dictionary = {}
var _pocket_panel: PanelContainer
var _pocket_toggle_btn: Button
var _pocket_gauge := ProgressBar.new()
var _pocket_capacity_label: Label
var _pocket_popover: PanelContainer
var _pocket_pop_cap_lbl: Label
var _pocket_pop_bar: ProgressBar
var _pocket_pop_scroll: ScrollContainer
var _pocket_items_vbox: VBoxContainer

var _milestone_panel: PanelContainer
var _milestone_label: Label
var _milestone_timer: float = 0.0
var _royal_banner_root: Control
var _royal_banner_title: Label
var _royal_banner_subtitle: Label
var _royal_banner_timer: float = 0.0
var _edict_panel: PanelContainer = null
var _edict_title_lbl: Label = null
var _edict_body_lbl: Label = null
var _edict_btn_a: Button = null
var _edict_btn_b: Button = null
var _tutorial_panel: PanelContainer = null
var _tutorial_step_lbl: Label = null
var _tutorial_bar: ProgressBar = null
var _tutorial_title_lbl: Label = null
var _tutorial_desc_lbl: Label = null
var _tutorial_hint_lbl: Label = null
var _tutorial_skip_btn: Button = null
var _tutorial_dismiss_btn: Button = null
var _tutorial_last_key: String = ""

var _speed_buttons: Dictionary = {} # float -> Button
var _research_toggle_btn: Button
var _economy_toggle_btn: Button
var _menu_btn: Button

var _windows_layer: CanvasLayer = null
var _tooltip_layer: CanvasLayer = null
var _modal_layer: CanvasLayer = null
var _research_backdrop: ColorRect = null
var _resources_backdrop: ColorRect = null
var _help_backdrop: ColorRect = null
var _transfer_backdrop: ColorRect = null

var _research_panel: TechTreePanel
var _resources_panel: PanelContainer
var _economy_panel: PanelContainer
var _economy_list_vbox: VBoxContainer
var _help_panel: PanelContainer
var _transfer_panel: PanelContainer
var _transfer_title_label: Label
var _transfer_pocket_label: Label
var _transfer_search_edit: LineEdit
var _transfer_withdraw_vbox: VBoxContainer
var _transfer_deposit_vbox: VBoxContainer
var _transfer_deposit_all_btn: Button
var _transfer_building_id: int = -1
var _transfer_pocket_cache: Dictionary = {}
var _transfer_pocket_cap: int = 15
var _pause_menu: PauseMenu

var _victory_backdrop: ColorRect
var _victory_stats_label: Label
var _victory_prod_label: Label

var _delete_confirm_backdrop: ColorRect
var _delete_confirm_label: Label
var _pending_delete_building_id: int = -1

var _tooltip_panel: PanelContainer
var _tooltip_rows: VBoxContainer
var _tooltip_label: Label
var _dock_cat_hbox: HBoxContainer
var _dock_cat_buttons: Dictionary = {} # StringName -> Button
var _dock_search_btn: Button
var _dock_search_edit: LineEdit = null
var _dock_scroll: ScrollContainer = null
var _row1_hbox: HBoxContainer
var _row2_hbox: HBoxContainer
var _tool_buttons: Dictionary = {} # StringName -> Button
var _tool_meta: Dictionary = {} # StringName -> Dictionary
var _known_unlocked_tools: Dictionary = {} # StringName -> bool
var _unseen_tools: Dictionary = {}
var _empty_catalog := Label.new()
var _monument_relocate_btn: Button = null

var _inspector_panel: PanelContainer
var _inspected_building_id: int = -1
var _insp_title_label: Label
var _insp_category_label: Label
var _insp_status_label: Label
var _insp_control_section: VBoxContainer
var _insp_pause_btn: Button
var _insp_priority_buttons: Dictionary = {} # int -> Button
var _insp_prod_section: VBoxContainer
var _insp_recipe_label: RichTextLabel
var _insp_cycle_label: Label
var _insp_nominal_label: RichTextLabel
var _insp_cycle_bar: ProgressBar
var _insp_stocks_label: RichTextLabel
var _warehouse_grid: GridContainer
var _insp_workers_label: Label
var _insp_throughput_label: Label
var _insp_buff_label: Label
var _insp_logistics_section: VBoxContainer = null
var _insp_actions_section: VBoxContainer
var _insp_cart_btn: Button
var _insp_upgrade_btn: Button
var _insp_upgrade_cost_label: RichTextLabel
var _insp_special_vbox: VBoxContainer
var _insp_quick_hbox: HBoxContainer
var _insp_duplicate_btn: Button
var _insp_relocate_btn: Button
var _insp_delete_btn: Button

var _icon_cache: Dictionary = {} # String -> ImageTexture

const BOTTOM_MARGIN: float = 8.0
const SIDE_MARGIN: float = 10.0
const MINIMAP_DOCK_GAP: float = 10.0

var _root_control: Control = null
var _bottom_vbox: VBoxContainer = null
var _dock_panel: PanelContainer = null
var _minimap: Control = null
var _minimap_raised: bool = false

var _style_normal: StyleBoxTexture
var _style_hover: StyleBoxTexture
var _style_erase_active: StyleBoxTexture
var _style_locked: StyleBoxFlat
var _style_active: StyleBoxTexture


func _ready() -> void:
	layer = 10
	_init_styles()
	_build_ui()


func configure_from_simulation(sim: SimulationEngine) -> void:
	_guide_timer = 0.0
	_simulation = sim
	_registry = sim.registry
	_rebuild_toolbar()
	sync_known_unlocked_tools()
	if _research_panel != null:
		_research_panel.bind(_simulation, _registry, Callable(self, "_get_item_icon"))
	if _resources_panel != null and _resources_panel.has_method("bind"):
		_resources_panel.bind(_simulation, _registry, Callable(self, "_get_item_icon"))
	if _economy_panel != null and _economy_panel.has_method("bind"):
		_economy_panel.bind(_simulation, _registry, Callable(self, "_get_item_icon"))
	refresh_economy_and_locks()
	refresh_research_panel()
	set_active_tool(TOOL_SELECT)
	set_speed_indicator(1.0)


func update_player_inventory(inventory: Dictionary, capacity: int) -> void:
	if _pocket_capacity_label == null or _pocket_items_vbox == null:
		return
	var carried := 0
	for amount in inventory.values():
		carried += int(amount)
	_pocket_capacity_label.text = "%d / %d" % [carried, capacity]
	_pocket_gauge.max_value = maxi(1, capacity)
	KemetTheme.animate_progress(_pocket_gauge, carried)
	var full := capacity > 0 and carried >= capacity
	_pocket_capacity_label.add_theme_color_override("font_color", Color("ff986c") if full else KemetTheme.IVORY_LIGHT)
	_pocket_gauge.modulate = Color("ff8059") if full else Color.WHITE
	if _pocket_toggle_btn != null:
		_pocket_toggle_btn.tooltip_text = "Sacoche royale : %d / %d — Cliquez pour voir le contenu" % [carried, capacity]
	if _pocket_pop_cap_lbl != null:
		_pocket_pop_cap_lbl.text = "%d / %d" % [carried, capacity]
	if _pocket_pop_bar != null:
		_pocket_pop_bar.max_value = float(maxi(1, capacity))
		KemetTheme.animate_progress(_pocket_pop_bar, carried)

	for child in _pocket_items_vbox.get_children():
		_pocket_items_vbox.remove_child(child)
		child.queue_free()
	if _registry == null:
		return

	var shown := 0
	for item_id in _registry.get_all_item_ids():
		var amount := int(inventory.get(item_id, 0))
		if amount <= 0:
			continue
		var item_data := _registry.get_item(item_id)
		if item_data == null:
			continue
		shown += 1
		var row_btn := Button.new()
		row_btn.text = ""
		row_btn.focus_mode = Control.FOCUS_NONE
		row_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		row_btn.custom_minimum_size = Vector2(0, 32)
		row_btn.tooltip_text = "Cliquez pour ouvrir la fiche Codex : %s" % item_data.display_name
		var r_norm := KemetTheme.make_box(Color(0.06, 0.145, 0.23, 0.85), Color(KemetTheme.GOLD_DIM, 0.35), 6, 1, 6, 3, 0)
		var r_hov := KemetTheme.make_box(Color(0.09, 0.20, 0.31, 0.96), KemetTheme.GOLD_BRIGHT, 6, 1, 6, 3, 0)
		row_btn.add_theme_stylebox_override("normal", r_norm)
		row_btn.add_theme_stylebox_override("hover", r_hov)
		row_btn.add_theme_stylebox_override("pressed", r_hov)
		var cap_iid := item_id
		row_btn.pressed.connect(func() -> void:
			_pocket_popover.hide()
			set_resources_open(true)
			if _resources_panel != null and _resources_panel.has_method("open_item_wiki"):
				_resources_panel.open_item_wiki(cap_iid)
		)

		var rh := HBoxContainer.new()
		rh.set_anchors_preset(Control.PRESET_FULL_RECT)
		rh.offset_left = 6
		rh.offset_right = -8
		rh.offset_top = 3
		rh.offset_bottom = -3
		rh.add_theme_constant_override("separation", 8)
		rh.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row_btn.add_child(rh)

		var ic_box := PanelContainer.new()
		ic_box.custom_minimum_size = Vector2(24, 24)
		ic_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic_box.add_theme_stylebox_override("panel", KemetTheme.make_box(Color(0.03, 0.08, 0.14, 0.96), Color(KemetTheme.GOLD_DIM, 0.55), 5, 1, 2, 2, 0))
		var icon := TextureRect.new()
		icon.texture = _get_item_icon(item_data, 20)
		icon.custom_minimum_size = Vector2(20, 20)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic_box.add_child(icon)
		rh.add_child(ic_box)

		var nm_lbl := Label.new()
		nm_lbl.text = item_data.get_name_for_quantity(amount)
		nm_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm_lbl.clip_text = true
		nm_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nm_lbl.add_theme_font_size_override("font_size", 11)
		nm_lbl.add_theme_color_override("font_color", Color(0.97, 0.94, 0.86))
		nm_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rh.add_child(nm_lbl)

		var qty_lbl := Label.new()
		qty_lbl.text = "× %d" % amount
		qty_lbl.add_theme_font_size_override("font_size", 12)
		qty_lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
		qty_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rh.add_child(qty_lbl)

		_pocket_items_vbox.add_child(row_btn)

	if shown == 0:
		var empty_l := Label.new()
		empty_l.text = "Sacoche vide — récoltez un gisement ou retirez près d'un bâtiment (E)."
		empty_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_l.add_theme_font_size_override("font_size", 11)
		empty_l.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS_MUTED)
		_pocket_items_vbox.add_child(empty_l)
	if _pocket_pop_scroll != null:
		_pocket_pop_scroll.custom_minimum_size.y = clampf(float(maxi(1, shown)) * 36.0, 42.0, 224.0)


func sync_known_unlocked_tools() -> void:
	_known_unlocked_tools.clear()
	_unseen_tools.clear()
	if _simulation == null:
		return
	for tid in _tool_meta:
		var req_tech: StringName = _tool_meta[tid]["required_tech"]
		_known_unlocked_tools[tid] = _simulation.is_building_unlocked(tid) if _registry.get_building(tid) != null else _simulation.is_tech_unlocked(req_tech)


func is_research_open() -> bool:
	return _research_backdrop != null and _research_backdrop.visible


func set_research_open(open: bool) -> void:
	if open != is_research_open():
		UiAudio.play(&"open" if open else &"close")
	if _research_backdrop == null or _research_panel == null:
		return
	hide_floating_tooltip()
	if open:
		set_economy_open(false)
		set_resources_open(false)
		set_help_open(false)
		_research_panel.visible = true
		_research_panel.on_opened()
		KemetTheme.animate_show(_research_backdrop, 0.16)
	else:
		_research_panel.on_closed()
		_research_backdrop.visible = false
		_research_panel.visible = false


func is_resources_open() -> bool:
	return _resources_backdrop != null and _resources_backdrop.visible


func open_resource_wiki(item_id: StringName) -> void:
	if item_id == &"" or _resources_panel == null:
		return
	set_resources_open(true)
	_resources_panel.open_item_wiki(item_id, false)


func set_resources_open(open: bool) -> void:
	if open != is_resources_open():
		UiAudio.play(&"open" if open else &"close")
	if _resources_backdrop == null or _resources_panel == null:
		return
	hide_floating_tooltip()
	if open:
		set_research_open(false)
		set_economy_open(false)
		set_help_open(false)
		if _resources_panel.has_method("refresh"):
			_resources_panel.refresh()
		_resources_panel.visible = true
		KemetTheme.animate_show(_resources_backdrop, 0.16)
	else:
		_resources_backdrop.visible = false
		_resources_panel.visible = false


func is_economy_open() -> bool:
	return _economy_panel != null and _economy_panel.visible


func set_economy_open(open: bool) -> void:
	if open != is_economy_open():
		UiAudio.play(&"open" if open else &"close")
	if _economy_panel == null:
		return
	hide_floating_tooltip()
	if open:
		set_research_open(false)
		set_resources_open(false)
		set_help_open(false)
		refresh_economy_panel()
		KemetTheme.animate_show(_economy_panel, 0.16)
	else:
		_economy_panel.visible = false
	if _alert_grid != null:
		_alert_grid.visible = not open and _alert_grid.get_child_count() > 0


func is_help_open() -> bool:
	return _help_backdrop != null and _help_backdrop.visible


func set_help_open(open: bool) -> void:
	if open != is_help_open():
		UiAudio.play(&"open" if open else &"close")
	if _help_backdrop == null or _help_panel == null:
		return
	hide_floating_tooltip()
	if open:
		set_research_open(false)
		set_resources_open(false)
		set_economy_open(false)
		_help_panel.visible = true
		KemetTheme.animate_show(_help_backdrop, 0.16)
	else:
		_help_backdrop.visible = false
		_help_panel.visible = false


func is_delete_confirm_open() -> bool:
	return _delete_confirm_backdrop != null and _delete_confirm_backdrop.visible


func is_transfer_popup_open() -> bool:
	return _transfer_backdrop != null and _transfer_backdrop.visible


func get_transfer_building_id() -> int:
	return _transfer_building_id


func open_building_transfer_popup(building_id: int, player_pocket: Dictionary, pocket_cap: int) -> void:
	if _transfer_backdrop == null or _simulation == null or not _simulation.buildings.has(building_id):
		return
	set_research_open(false)
	set_resources_open(false)
	set_economy_open(false)
	set_help_open(false)
	_transfer_building_id = building_id
	_transfer_pocket_cache = player_pocket.duplicate()
	_transfer_pocket_cap = pocket_cap
	if _transfer_search_edit != null:
		_transfer_search_edit.text = ""
	_transfer_panel.visible = true
	KemetTheme.animate_show(_transfer_backdrop, 0.12)
	refresh_building_transfer_popup(player_pocket, pocket_cap)


func close_building_transfer_popup() -> void:
	if _transfer_backdrop != null:
		_transfer_backdrop.visible = false
	if _transfer_panel != null:
		_transfer_panel.visible = false
	_transfer_building_id = -1


func refresh_building_transfer_popup(player_pocket: Dictionary, pocket_cap: int) -> void:
	if not is_transfer_popup_open() or _simulation == null or not _simulation.buildings.has(_transfer_building_id):
		return
	_transfer_pocket_cache = player_pocket.duplicate()
	_transfer_pocket_cap = pocket_cap
	var b: BuildingInstance = _simulation.buildings[_transfer_building_id]
	var total_in_pocket := 0
	for k in player_pocket:
		total_in_pocket += int(player_pocket[k])
	var free_space := maxi(0, pocket_cap - total_in_pocket)
	_transfer_title_label.text = "%s — Transfert (E)" % b.data.display_name
	_transfer_pocket_label.text = "Poche : %d / %d" % [total_in_pocket, pocket_cap]

	var withdrawable: Dictionary = {}
	if b.data.category == BuildingData.Category.STORAGE:
		for iid in b.get_stored_item_ids():
			var q := b.get_stored_count(iid)
			if q > 0:
				withdrawable[iid] = q
	else:
		for k in b.output_storage:
			var iid := StringName(k)
			var q := b.get_output_count(iid)
			if q > 0:
				withdrawable[iid] = q

	var query := _transfer_search_edit.text.strip_edges().to_lower() if _transfer_search_edit != null else ""
	if _transfer_search_edit != null:
		_transfer_search_edit.visible = withdrawable.size() >= 5 or not query.is_empty()

	for c in _transfer_withdraw_vbox.get_children():
		c.queue_free()

	var sorted_ids: Array[StringName] = []
	for k in withdrawable:
		sorted_ids.append(StringName(k))
	sorted_ids.sort_custom(func(a: StringName, b_id: StringName) -> bool:
		return _registry.get_item_display_name(a).naturalnocasecmp_to(_registry.get_item_display_name(b_id)) < 0
	)

	var shown := 0
	for iid in sorted_ids:
		var item_d := _registry.get_item(iid)
		var disp := _registry.get_item_display_name(iid)
		if not query.is_empty() and not disp.to_lower().contains(query):
			continue
		shown += 1
		var qty: int = int(withdrawable[iid])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_transfer_withdraw_vbox.add_child(row)

		var ic := TextureRect.new()
		ic.texture = _get_item_icon(item_d, 20)
		ic.custom_minimum_size = Vector2(20, 20)
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(ic)

		var lbl := Label.new()
		lbl.text = "%s (%d)" % [disp, qty]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT)
		lbl.add_theme_font_size_override("font_size", 12)
		row.add_child(lbl)

		for pair in [[1, "+1"], [5, "+5"], [mini(qty, free_space), "Max"]]:
			var take_q: int = int(pair[0])
			var btn_txt: String = str(pair[1])
			var btn := Button.new()
			btn.text = btn_txt
			btn.focus_mode = Control.FOCUS_NONE
			btn.custom_minimum_size = Vector2(40, 24)
			btn.add_theme_font_size_override("font_size", 11)
			btn.add_theme_stylebox_override("normal", _style_normal)
			btn.add_theme_stylebox_override("hover", _style_hover)
			btn.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
			btn.disabled = free_space <= 0 or qty <= 0 or take_q <= 0
			var cap_iid := iid
			var cap_q := mini(take_q, qty)
			btn.pressed.connect(func() -> void:
				transfer_withdraw_requested.emit(_transfer_building_id, cap_iid, cap_q)
			)
			row.add_child(btn)

	if shown == 0:
		var empty_lbl := Label.new()
		empty_lbl.text = "Aucune ressource disponible à retirer." if query.is_empty() else "Aucune ressource ne correspond à « %s »." % query
		empty_lbl.add_theme_color_override("font_color", Color(0.75, 0.72, 0.65))
		empty_lbl.add_theme_font_size_override("font_size", 12)
		_transfer_withdraw_vbox.add_child(empty_lbl)

	for c in _transfer_deposit_vbox.get_children():
		c.queue_free()
	var pocket_items := 0
	for k in player_pocket:
		var iid := StringName(k)
		var have: int = int(player_pocket[k])
		if have <= 0:
			continue
		pocket_items += 1
		var item_d := _registry.get_item(iid)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_transfer_deposit_vbox.add_child(row)

		var ic := TextureRect.new()
		ic.texture = _get_item_icon(item_d, 18)
		ic.custom_minimum_size = Vector2(18, 18)
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(ic)

		var lbl := Label.new()
		lbl.text = "%s (%d)" % [_registry.get_item_display_name(iid), have]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT)
		lbl.add_theme_font_size_override("font_size", 12)
		row.add_child(lbl)

		for pair in [[1, "−1"], [have, "Tout"]]:
			var dep_q: int = int(pair[0])
			var btn := Button.new()
			btn.text = str(pair[1])
			btn.focus_mode = Control.FOCUS_NONE
			btn.custom_minimum_size = Vector2(42, 22)
			btn.add_theme_font_size_override("font_size", 11)
			btn.add_theme_stylebox_override("normal", _style_normal)
			btn.add_theme_stylebox_override("hover", _style_hover)
			btn.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT)
			var cap_iid := iid
			var cap_q := dep_q
			btn.pressed.connect(func() -> void:
				transfer_deposit_requested.emit(_transfer_building_id, cap_iid, cap_q)
			)
			row.add_child(btn)

	_transfer_deposit_all_btn.visible = pocket_items > 0
	if pocket_items == 0:
		var empty_p := Label.new()
		empty_p.text = "Votre poche est vide."
		empty_p.add_theme_color_override("font_color", Color(0.75, 0.72, 0.65))
		empty_p.add_theme_font_size_override("font_size", 11)
		_transfer_deposit_vbox.add_child(empty_p)


func is_any_modal_open() -> bool:
	return is_research_open() or is_resources_open() or is_help_open() or is_transfer_popup_open() or is_pause_menu_open() or is_delete_confirm_open() or is_victory_open()


func is_pointer_over_ui(screen_pos: Vector2) -> bool:
	if is_any_modal_open():
		return true
	var vp := get_viewport()
	if vp != null:
		var hovered := vp.gui_get_hovered_control()
		if hovered != null and hovered.is_visible_in_tree():
			return true
	var panels: Array[Control] = [
		_top_bar_panel,
		_monument_card,
		_pocket_toggle_btn,
		_pocket_popover,
		_alert_grid,
		_active_research_btn,
		_research_panel,
		_resources_panel,
		_economy_panel,
		_help_panel,
		_transfer_panel,
		_inspector_panel,
		_dock_panel,
		_dock_cat_hbox,
		_minimap,
		_pause_menu,
		_victory_backdrop,
		_delete_confirm_backdrop,
	]
	for p in panels:
		if p == _minimap and p != null and not p._has_point(screen_pos - p.global_position):
			continue
		if p != null and p.is_visible_in_tree() and p.get_global_rect().has_point(screen_pos):
			return true
	return false


func show_delete_confirmation(building: BuildingInstance, detail_fr: String) -> void:
	if _delete_confirm_backdrop == null or building == null:
		return
	_pending_delete_building_id = building.id
	UiAudio.play(&"open")
	_delete_confirm_label.text = "Voulez-vous vraiment supprimer « %s » ?\n%s" % [building.data.display_name, detail_fr]
	_delete_confirm_backdrop.visible = true


func hide_delete_confirmation() -> void:
	if is_delete_confirm_open():
		UiAudio.play(&"close")
	_pending_delete_building_id = -1
	if _delete_confirm_backdrop != null:
		_delete_confirm_backdrop.visible = false


func toggle_dock_search() -> void:
	if _dock_search_edit == null:
		return
	var opening := not _dock_search_edit.visible
	UiAudio.play(&"open" if opening else &"close")
	_dock_search_edit.visible = opening
	if _dock_search_btn != null:
		_dock_search_btn.theme_type_variation = &"IvoryTabActive" if opening else &"LapisTab"
	if opening:
		_dock_search_edit.grab_focus()
	else:
		_dock_search_edit.text = ""
		_refresh_toolbar_styles()
	_queue_bottom_layout()


func set_dock_category(cat_id: StringName) -> void:
	if not DOCK_CAT_ORDER.has(cat_id):
		cat_id = DOCK_CAT_EXTRACTION
	var changed := (active_dock_category != cat_id)
	active_dock_category = cat_id
	_refresh_toolbar_styles()
	if changed and _row1_hbox != null and _row1_hbox.is_inside_tree():
		_dock_scroll.scroll_horizontal = 0
		KemetTheme.animate_show(_row1_hbox, 0.14)
	_queue_bottom_layout()


func cycle_dock_category() -> void:
	UiAudio.play(&"click")
	var idx := DOCK_CAT_ORDER.find(active_dock_category)
	for offset in range(1, DOCK_CAT_ORDER.size()+1):
		var nxt := DOCK_CAT_ORDER[(idx + offset) % DOCK_CAT_ORDER.size()]
		if _dock_cat_buttons.has(nxt) and _dock_cat_buttons[nxt].visible:
			set_dock_category(nxt)
			break


func is_pause_menu_open() -> bool:
	return _pause_menu != null and _pause_menu.visible


func open_pause_menu(has_unsaved_changes: bool) -> void:
	if _pause_menu == null:
		return
	set_research_open(false)
	set_resources_open(false)
	set_economy_open(false)
	set_help_open(false)
	_pause_menu.open_menu(has_unsaved_changes)


func close_pause_menu() -> void:
	if _pause_menu != null:
		_pause_menu.close_menu()


func handle_pause_menu_escape() -> void:
	if _pause_menu != null:
		_pause_menu.handle_escape()


func show_pause_feedback(message_fr: String, is_success: bool = true) -> void:
	if _pause_menu != null:
		_pause_menu.show_feedback(message_fr, is_success)


func select_research_era(era: int) -> void:
	if _research_panel != null:
		_research_panel.scroll_to_era(clampi(era, 1, 4), true)


func is_victory_open() -> bool:
	return _victory_backdrop != null and _victory_backdrop.visible


func show_victory_screen(summary: Dictionary) -> void:
	if _victory_backdrop == null:
		return
	set_research_open(false)
	set_economy_open(false)
	close_pause_menu()

	var secs := int(round(float(summary.get("playtime_sec", 0.0))))
	var hours := secs / 3600
	var mins := (secs % 3600) / 60
	var rem_s := secs % 60
	var time_str := "%dh %02dm %02ds" % [hours, mins, rem_s] if hours > 0 else "%02dm %02ds" % [mins, rem_s]

	var unlocked_cnt := int(summary.get("unlocked_tech_count", 0))
	var total_techs := int(summary.get("total_tech_count", 16))
	var b_count := int(summary.get("building_count", 0))
	var pop_cnt := int(summary.get("population", 0))
	var prosp := int(summary.get("prosperity", 0))
	var mode_str := str(summary.get("game_mode_fr", "Mode Standard"))
	var raids_rep := int(summary.get("raids_repelled", 0))
	var exp_cnt := int(summary.get("expeditions_completed", 0))
	var cargo_cnt := int(summary.get("cargo_shipped", 0))
	var ach_done := int(summary.get("achievements_unlocked", 0))
	var ach_tot := int(summary.get("achievements_total", 10))

	if Locale.is_en():
		_victory_stats_label.text = (
			"Playtime: %s   •   Population: %d   •   Prosperity: %d\n"
			+ "Technologies: %d / %d   •   Buildings: %d   •   Achievements: %d / %d\n"
			+ "Raids Repelled: %d   •   Expeditions: %d   •   Nile Freight: %d"
		) % [time_str, pop_cnt, prosp, unlocked_cnt, total_techs, b_count, ach_done, ach_tot, raids_rep, exp_cnt, cargo_cnt]
	else:
		_victory_stats_label.text = (
			"%s   •   Temps joué : %s   •   Population : %d   •   Prospérité : %d\n"
			+ "Technologies : %d / %d   •   Bâtiments : %d   •   Hauts Faits : %d / %d\n"
			+ "Raids repoussés : %d   •   Expéditions : %d   •   Fret fluvial : %d"
		) % [mode_str, time_str, pop_cnt, prosp, unlocked_cnt, total_techs, b_count, ach_done, ach_tot, raids_rep, exp_cnt, cargo_cnt]

	var prod: Dictionary = summary.get("lifetime_produced", {})
	var key_items: Array[StringName] = [
		DataRegistry.ITEM_BRICK,
		DataRegistry.ITEM_CUT_STONE,
		DataRegistry.ITEM_PAPYRUS_SCROLL,
		DataRegistry.ITEM_RATION,
		DataRegistry.ITEM_COPPER_INGOT,
		DataRegistry.ITEM_BRONZE_INGOT,
		DataRegistry.ITEM_GOLD_BAR,
	]
	var lines: PackedStringArray = []
	for item_id in key_items:
		var qty := int(prod.get(item_id, 0))
		var nm := _registry.get_item_display_name_for_qty(item_id, qty) if _registry != null else String(item_id)
		lines.append("• %s : %d" % [nm, qty])
	_victory_prod_label.text = "\n".join(lines)
	_victory_backdrop.visible = true


func hide_victory_screen() -> void:
	if _victory_backdrop != null:
		_victory_backdrop.visible = false


func _rebuild_toolbar() -> void:
	if _row1_hbox == null or _row2_hbox == null or _registry == null:
		return

	for c in _row1_hbox.get_children():
		c.queue_free()
	for c in _row2_hbox.get_children():
		c.queue_free()
	_tool_buttons.clear()
	_tool_meta.clear()
	ordered_tool_ids.clear()
	_monument_relocate_btn = null

	# --- CATALOG CARDS (filtered by active category tab) ---
	_register_tool_btn(_row1_hbox, TOOL_ROAD, "Terre", "Route en terre", "Route en terre battue — Gratuite. Glissez pour tracer.", &"road", {}, &"", "Maj 2")
	ordered_tool_ids.append(TOOL_ROAD)

	var paved_cost := _registry.get_road_build_cost(WorldGrid.ROAD_PAVED)
	var paved_tech := _registry.get_required_tech_for_road(WorldGrid.ROAD_PAVED)
	_register_tool_btn(_row1_hbox, TOOL_PAVED_ROAD, "Pavée", "Route pavée", "Vitesse ×1,75. Posable directement sur une route en terre.", &"paved_road", paved_cost, paved_tech, "Maj 3")
	ordered_tool_ids.append(TOOL_PAVED_ROAD)

	var royal_cost := _registry.get_road_build_cost(WorldGrid.ROAD_ROYAL)
	var royal_tech := _registry.get_required_tech_for_road(WorldGrid.ROAD_ROYAL)
	_register_tool_btn(_row1_hbox, TOOL_ROYAL_ROAD, "Royale", "Route royale", "Vitesse ×2,30. Posable sur une route en terre ou pavée.", &"royal_road", royal_cost, royal_tech, "4")
	ordered_tool_ids.append(TOOL_ROYAL_ROAD)

	for b_id in _get_building_ids_by_category([
		BuildingData.Category.EXTRACTION,
		BuildingData.Category.PRODUCTION,
		BuildingData.Category.STORAGE,
		BuildingData.Category.HOUSING,
		BuildingData.Category.EXPLORATION,
		BuildingData.Category.RESEARCH,
		BuildingData.Category.DEFENSE,
		BuildingData.Category.MONUMENT,
	]):
		var bd := _registry.get_building(b_id)
		var short_txt := _compact_button_name(bd)
		_register_tool_btn(_row1_hbox, bd.id, short_txt, bd.display_name, bd.tooltip, bd.visual_style, bd.build_cost, bd.required_tech_id, "")
		ordered_tool_ids.append(bd.id)

	# Legacy _monument_relocate_btn removed: Mastaba, Step Pyramid & Great Pyramid are now
	# directly buildable (1 max each) in the Monuments catalog tab.

	# --- ALWAYS-AVAILABLE UTILITY TOOL (Right side of catalog tray) ---
	# Selection mode is always reached via Right-Click / Esc / Shift+1 — no redundant dock card needed!
	ordered_tool_ids.insert(0, TOOL_SELECT)

	_register_tool_btn(_row2_hbox, TOOL_ERASE, "Supprimer", "Supprimer", "Outil dédié pour supprimer une route ou démanteler un bâtiment (X / Suppr).", &"erase", {}, &"", "X")
	ordered_tool_ids.append(TOOL_ERASE)


func _get_building_ids_by_category(categories: Array) -> Array[StringName]:
	var result: Array[StringName] = []
	for b_id in _registry.get_all_building_ids():
		var bd := _registry.get_building(b_id)
		if bd != null and bd.buildable_directly and categories.has(bd.category):
			result.append(b_id)
	return result


func _compact_button_name(bd: BuildingData) -> String:
	match bd.id:
		DataRegistry.BUILDING_CLAY_EXTRACTOR:
			return "Argile"
		DataRegistry.BUILDING_WATER_PUMP:
			return "Eau"
		DataRegistry.BUILDING_REED_HARVESTER:
			return "Roseaux"
		DataRegistry.BUILDING_LIMESTONE_QUARRY:
			return "Calcaire"
		DataRegistry.BUILDING_WHEAT_FIELD:
			return "Blé"
		DataRegistry.BUILDING_HOUSE_OF_LIFE:
			return "Maison de Vie"
		DataRegistry.BUILDING_TABLET_WORKSHOP:
			return "Tablettes"
		DataRegistry.BUILDING_SCRIPTORIUM:
			return "Scriptorium"
		DataRegistry.BUILDING_INSTRUMENT_WORKSHOP:
			return "Instruments"
		DataRegistry.BUILDING_ARMORY:
			return "Armurerie"
		DataRegistry.BUILDING_GUARD_POST:
			return "Poste garde"
		DataRegistry.BUILDING_WATCHTOWER:
			return "Tour guet"
		DataRegistry.BUILDING_BARRACKS:
			return "Caserne"
		DataRegistry.BUILDING_FORTIFIED_WALL:
			return "Muraille"
		DataRegistry.BUILDING_COPPER_MINE:
			return "Cuivre"
		DataRegistry.BUILDING_TIN_MINE:
			return "Étain"
		DataRegistry.BUILDING_GOLD_MINE:
			return "Or"
		DataRegistry.BUILDING_COPPER_SMELTER:
			return "F. Cuivre"
		DataRegistry.BUILDING_BRONZE_FOUNDRY:
			return "F. Bronze"
		DataRegistry.BUILDING_GOLD_REFINERY:
			return "Raff. Or"
	return bd.short_label


func _process(delta: float) -> void:
	if _simulation != null:
		_guide_timer -= delta
		if _guide_timer <= 0.0: _refresh_guide()
		refresh_population_pill()
	if _milestone_timer > 0.0:
		_milestone_timer = maxf(0.0, _milestone_timer - delta)
		if _milestone_timer <= 0.0:
			_milestone_panel.visible = false
		elif _milestone_timer < 0.8:
			_milestone_panel.modulate.a = _milestone_timer / 0.8

	if _royal_banner_timer > 0.0 and _royal_banner_root != null:
		_royal_banner_timer = maxf(0.0, _royal_banner_timer - delta)
		if _royal_banner_timer <= 0.0:
			_royal_banner_root.visible = false
		elif _royal_banner_timer < 0.9:
			_royal_banner_root.modulate.a = _royal_banner_timer / 0.9



func set_active_tool(tool_id: StringName) -> void:
	active_tool = tool_id
	_unseen_tools.erase(tool_id)
	_refresh_toolbar_styles()


func refresh_population_pill() -> void:
	if _pop_btn == null or _simulation == null:
		return
	var snap := _simulation.get_population_snapshot()
	_refresh_satisfaction_pill(snap)
	var active := int(snap["active"])
	var total := int(snap["total"])
	var assigned := int(snap.get("assigned", 0))
	var hauler_cap := int(snap.get("hauler_cap", total))
	var eff_pct := int(round(float(snap.get("workforce_efficiency", 1.0)) * 100.0))
	var shortage := int(snap.get("shortage", 0))
	var free_balance := total - assigned
	var cit_bonus := int(snap.get("citizen_bonus", 0))
	var sat_pct := int(round(float(snap.get("citizen_satisfaction", 0.0)) * 100.0))
	var prod_pct := int(round(float(snap.get("citizen_productivity_bonus", 0.0)) * 100.0))
	var cur := Vector2i(free_balance * 1000 + active, total * 1000 + assigned + (sat_pct + 200) * 1000000)
	if cur == _pop_cache:
		return
	var was_deficit := _pop_cache.x < 0
	var increased := _pop_cache.y >= 0 and total > ((_pop_cache.y % 1000000) / 1000)
	_pop_cache = cur
	var is_deficit := shortage > 0
	var avail_haulers := int(snap.get("available", 0))
	var is_haulers_saturated := (not is_deficit) and hauler_cap > 0 and avail_haulers == 0
	var is_tight := (not is_deficit) and (free_balance == 0 or is_haulers_saturated)
	_pop_btn.text = "%d / %d" % [avail_haulers, total]
	var bg := KemetTheme.TERRACOTTA_DARK if is_deficit else (Color(0.32, 0.20, 0.06, 0.96) if is_haulers_saturated else KemetTheme.LAPIS_BASE)
	var bd := KemetTheme.TERRACOTTA if is_deficit else (Color(0.98, 0.68, 0.22) if is_haulers_saturated else (KemetTheme.GOLD_BRIGHT if is_tight else KemetTheme.GOLD_DIM))
	var tc := KemetTheme.IVORY_LIGHT if is_deficit else (Color(1.0, 0.86, 0.44) if is_haulers_saturated else (KemetTheme.GOLD_BRIGHT if is_tight else KemetTheme.TEXT_ON_LAPIS))
	_pop_btn.add_theme_stylebox_override("normal", KemetTheme.make_box(bg, bd, 8, 2 if (is_deficit or is_haulers_saturated) else 1, 10, 4, 0))
	_pop_btn.add_theme_stylebox_override("hover", KemetTheme.make_box(bg.lightened(0.12), KemetTheme.GOLD_BRIGHT, 8, 2 if (is_deficit or is_haulers_saturated) else 1, 10, 4, 0))
	_pop_btn.add_theme_color_override("font_color", tc)
	var staff_line := "\n• En poste dans les ateliers : %d (efficacité %d %%)" % [assigned, eff_pct]
	if shortage > 0:
		staff_line += " — Pénurie de %d !" % shortage
	var hauler_line := "\n• Porteurs & bâtisseurs : %d / %d occupés (%d %s)" % [active, hauler_cap, avail_haulers, "libre" if avail_haulers <= 1 else "libres"]
	if is_haulers_saturated:
		hauler_line += "\nTous vos porteurs sont occupés — bâtissez des habitations pour libérer du transport."
	var prod_sign := "+%d %%" % prod_pct if prod_pct >= 0 else "%d %%" % prod_pct
	var bonus_line := "\nSatisfaction citoyenne : %d %% (+%d ouvriers bonus, %s productivité)" % [sat_pct, cit_bonus, prod_sign] if (sat_pct > 0 or cit_bonus > 0 or prod_pct < 0) else "\nApprovisionnez vos entrepôts (Dattes, Poisson, Pain, Lin…) pour satisfaire vos citoyens !"
	_pop_btn.tooltip_text = "Ouvriers disponibles / effectif total\nPopulation totale : %d (Camp royal : %d • Habitations : %d)%s%s%s\nCliquez pour poser une Maison d'ouvriers (+6)." % [
		total, int(snap["base"]), int(snap["housing"]), staff_line, hauler_line, bonus_line,
	]
	if is_deficit and not was_deficit:
		KemetTheme.pulse_node(_pop_btn, 1.10, KemetTheme.TERRACOTTA)
	elif increased:
		KemetTheme.pulse_node(_pop_btn, 1.08, KemetTheme.GOLD_BRIGHT)


func _refresh_satisfaction_pill(snap: Dictionary) -> void:
	if _satisfaction_btn == null or _simulation == null or _simulation.citizen_needs == null:
		return
	var cn := _simulation.citizen_needs
	var sat_pct := int(round(float(snap.get("citizen_satisfaction", 0.0)) * 100.0))
	var prod_pct := int(round(float(snap.get("citizen_productivity_bonus", 0.0)) * 100.0))
	var mood := int(snap.get("citizen_mood", CitizenNeedsSystem.MoodState.NEUTRAL))
	var cur := Vector3i(sat_pct, prod_pct, mood)
	if cur == _sat_cache:
		return
	var became_unhappy := _sat_cache.z >= 0 and _sat_cache.z != CitizenNeedsSystem.MoodState.UNHAPPY and mood == CitizenNeedsSystem.MoodState.UNHAPPY
	_sat_cache = cur

	var icon_name := &"mood_neutral"
	var bg := KemetTheme.LAPIS_BASE
	var bd := KemetTheme.GOLD_DIM
	var tc := KemetTheme.TEXT_ON_LAPIS
	var mood_label := "Calme"
	if mood == CitizenNeedsSystem.MoodState.HAPPY:
		icon_name = &"mood_happy"
		bd = Color(0.28, 0.84, 0.54, 0.90)
		tc = Color(0.68, 0.98, 0.80)
		mood_label = "Épanoui"
	elif mood == CitizenNeedsSystem.MoodState.UNHAPPY:
		icon_name = &"mood_unhappy"
		bg = KemetTheme.TERRACOTTA_DARK
		bd = KemetTheme.TERRACOTTA
		tc = KemetTheme.IVORY_LIGHT
		mood_label = "Mécontent"

	var mood_tex := AssetLibrary.get_ui_icon(icon_name)
	if mood_tex != null:
		_satisfaction_btn.icon = _ui_icon(mood_tex, 20)
	_satisfaction_btn.text = "%d %%" % sat_pct
	_satisfaction_btn.add_theme_stylebox_override("normal", KemetTheme.make_box(bg, bd, 8, 1, 8, 4, 0))
	_satisfaction_btn.add_theme_stylebox_override("hover", KemetTheme.make_box(bg.lightened(0.12), KemetTheme.GOLD_BRIGHT, 8, 1, 8, 4, 0))
	_satisfaction_btn.add_theme_color_override("font_color", tc)

	var prod_sign := "+%d %%" % prod_pct if prod_pct >= 0 else "%d %%" % prod_pct
	var tt := "Moral citoyen : %s (%d %%)\nProductivité (ouvriers & ateliers) : %s" % [mood_label, sat_pct, prod_sign]
	var unmet := cn.get_active_unmet_essential_summary()
	if not unmet.is_empty():
		tt += "\n\nBesoins essentiels en rupture :"
		for u in unmet:
			tt += "\n• " + str(u["title_fr"])
	tt += "\n\nCliquez pour ouvrir l'onglet Citoyens."
	_satisfaction_btn.tooltip_text = tt
	if became_unhappy:
		KemetTheme.pulse_node(_satisfaction_btn, 1.12, KemetTheme.TERRACOTTA)


func signal_research_complete() -> void:
	KemetTheme.pulse_node(_research_toggle_btn, 1.06, KemetTheme.GOLD_BRIGHT)


func set_speed_indicator(speed_scale: float) -> void:
	for s_key in _speed_buttons:
		var btn: Button = _speed_buttons[s_key]
		var is_sel: bool = is_equal_approx(float(s_key), speed_scale)
		btn.theme_type_variation = &"SpeedBtnActive" if is_sel else &"SpeedBtn"
		if s_key == 0.0:
			btn.add_theme_color_override("icon_normal_color", KemetTheme.LAPIS_DARK if is_sel else KemetTheme.IVORY_LIGHT)
			btn.tooltip_text = "Reprendre (Espace)" if is_sel else "Pause active (Espace)"


func _refresh_guide() -> void:
	if _simulation == null or _ind_milestone_panel == null: return
	_guide_timer = 0.45
	var data := Guide.snapshot(_simulation)
	_ind_milestone_panel.visible = not data.is_empty()
	if data.is_empty(): return
	_ind_milestone_panel.tooltip_text = data.hint
	_guide_fold.set_expanded(not _ind_milestone_collapsed, false)
	var changed := _ind_milestone_label.text != str(data.title)
	_ind_milestone_label.text = data.title
	var illustration := StringName(data.get("illustration", data.get("build", &"")))
	if data.has("focus") and _simulation.buildings.has(data.focus):
		illustration = _simulation.buildings[data.focus].data.id
	_guide_thumb.texture = AssetLibrary.get_building_sprite(illustration) if illustration != &"" else AssetLibrary.get_resource_icon(&"papyrus_scroll")
	_guide_progress.text = data.progress
	_guide_bar.visible = data.has("ratio")
	KemetTheme.animate_progress(_guide_bar, data.get("ratio", 0.0), changed)
	_guide_recipe.text = data.get("recipe","")
	_guide_recipe.visible = not _guide_recipe.text.is_empty()
	_guide_detail.text = data.detail
	_guide_detail.add_theme_color_override("font_color",Color("ffb980") if data.get("warn",false) else KemetTheme.IVORY_LIGHT)
	_guide_action.visible = data.has("action")
	_guide_action.text = data.get("action","")
	_guide_action.set_meta("guide_target",data)


func _on_guide_action() -> void:
	var data: Dictionary = _guide_action.get_meta("guide_target",{})
	if data.has("focus"):
		var b: BuildingInstance = _simulation.buildings.get(data.focus)
		if b != null: diagnostic_focus_requested.emit(b.id,b.get_world_center())
	elif data.has("build") and _simulation.is_building_unlocked(data.build):
		set_active_tool(data.build)
		tool_selected.emit(data.build)
	elif data.get("trade",false):
		set_economy_open(true)
		_economy_panel.set_active_tab(4)
	elif data.get("research",false):
		set_research_open(true)
	_refresh_guide()


func _stock_hover(cell: Control, item_id: StringName) -> void:
	var stats := _simulation.stats.get_item_summary(_simulation, item_id)
	var entry: Dictionary = _simulation.get_global_economy_snapshot().get(item_id, {})
	cell.tooltip_text = "%s   ·   %d en stock\nProduction   %.1f / min\nConsommation   %.1f / min\nSolde   %+.1f / min\nCapacité théorique   %.1f / min\nCliquez pour consulter le Codex." % [
		_registry.get_item(item_id).display_name, stats.stock, stats.produced_per_min,
		stats.consumed_per_min, stats.net_per_min, entry.get("nominal_per_min", 0.0)
	]


func _create_stock_cell(item_id: StringName) -> HBoxContainer:
	var cell := HBoxContainer.new()
	cell.add_theme_constant_override("separation", 4)
	cell.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	cell.mouse_filter = Control.MOUSE_FILTER_STOP
	cell.mouse_entered.connect(_stock_hover.bind(cell, item_id))
	cell.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			open_resource_wiki(item_id)
	)
	var icon := TextureRect.new()
	icon.texture = _get_item_icon(_registry.get_item(item_id), 20)
	icon.custom_minimum_size = Vector2(20, 20)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(icon)
	var value := Label.new()
	value.add_theme_font_size_override("font_size", 13)
	value.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(value)
	_global_stock_hbox.add_child(cell)
	_stock_cells[item_id] = cell
	return cell


func _refresh_stock_strip() -> void:
	if _simulation == null or _registry == null or _global_stock_hbox == null:
		return
	var sm := get_node_or_null("/root/SettingsManager")
	var pins: Array[StringName] = [&"brick", &"cut_stone", &"papyrus_scroll", &"ration", &"copper_ingot", &"bronze_ingot", &"gold_bar"]
	if sm != null and "pinned_resources" in sm:
		pins = sm.pinned_resources
	var gap := _global_stock_hbox.get_theme_constant("separation")
	var room := _global_stock_clip.size.x - _stock_chest.get_combined_minimum_size().x
	var shown := 0
	for item_id in pins:
		if room < 30:
			break
		if _registry.get_item(item_id) == null:
			continue
		var cell: HBoxContainer = _stock_cells.get(item_id)
		if cell == null:
			cell = _create_stock_cell(item_id)
		var qty := _simulation.get_global_stock(item_id)
		var value: Label = cell.get_child(1)
		var prev := value.text.to_int()
		var changed := not value.text.is_empty() and qty != prev
		if value.text != str(qty):
			value.text = str(qty)
			cell.modulate.a = 1.0 if qty > 0 else 0.55
		# Measure the label itself because the container's cached width updates next frame.
		room -= 24 + value.get_combined_minimum_size().x + gap
		if room < 0:
			break
		if cell.get_index() != shown:
			_global_stock_hbox.move_child(cell, shown)
		cell.show()
		shown += 1
		if changed and (absi(qty - prev) >= 5 or qty == 0 or prev == 0):
			var tint := KemetTheme.GOLD_BRIGHT if qty > prev else Color("ff996e")
			KemetTheme.pulse_node(value, 1.10, tint)
	_global_stock_hbox.move_child(_stock_chest, shown)
	for idx in range(shown + 1, _global_stock_hbox.get_child_count()):
		_global_stock_hbox.get_child(idx).hide()
	_stock_chest.tooltip_text = "Stocks, favoris et Codex (I)"
	if shown < pins.size():
		_stock_chest.tooltip_text += "\n%d favoris hors de la barre" % (pins.size() - shown)


func refresh_economy_and_locks() -> void:
	if _simulation == null or _registry == null:
		return

	_refresh_stock_strip()

	# Live Prosperity & Population info on Empire button tooltip.
	if _economy_toggle_btn != null and _simulation.prosperity != null:
		var ps := _simulation.prosperity.get_snapshot()
		var p_score := int(round(float(ps["score"])))
		var p_threat := int(round(float(ps["threat_level"])))
		_economy_toggle_btn.tooltip_text = "Gestion de l'Empire (G) — %s • Prospérité : %d | Menace : %d %%\nStocks & Codex (I), économie, citoyens, calques & merveilles." % [
			str(ps["stage_name_fr"]), p_score, p_threat,
		]

		var focus := _simulation.kingdom_focus
		var label := str(focus.OPTIONS.get(focus.active, {}).get("title", "Équilibre"))
		_economy_toggle_btn.tooltip_text += "\nSpécialisation du royaume · " + label


	# Live Notification Bell badge & dropdown
	if _notif_bell_btn != null and _simulation.notifications != null:
		var n_cnt := _simulation.notifications.active.size()
		if _last_notif_count >= 0 and n_cnt > _last_notif_count:
			UiAudio.play(&"notif_bell")
			KemetTheme.pulse_node(_notif_bell_btn, 1.12, KemetTheme.GOLD_BRIGHT)
		_last_notif_count = n_cnt
		_notif_bell_btn.text = "%d" % n_cnt if n_cnt > 0 else ""
		var has_crit := false
		for n in _simulation.notifications.active:
			if int(n.get("severity", 0)) >= 2:
				has_crit = true
				break
		_notif_bell_btn.add_theme_color_override("font_color", Color(0.98, 0.45, 0.36) if has_crit else (KemetTheme.GOLD_BRIGHT if n_cnt > 0 else KemetTheme.TEXT_ON_LAPIS_MUTED))
		if _notif_panel != null and _notif_panel.visible:
			_refresh_notifications_dropdown()

	if _guide_timer <= 0.0:
		_refresh_guide()

	refresh_population_pill()

	# Ration buff indicator pill.
	if _ration_buff_panel != null:
		var buff_on := _simulation.is_ration_buff_active()
		_ration_buff_panel.visible = buff_on
		if buff_on:
			var pct := int(round(_simulation.get_effective_ration_speed_bonus() * 100.0))
			_ration_buff_label.text = "✦ Pain & Bière +%d%% (%.0fs)" % [pct, ceilf(_simulation.ration_buff_timer)]

	# Research button badge showing how many techs are affordable right now.
	if _research_toggle_btn != null:
		var avail := _simulation.get_affordable_tech_count()
		if avail > 0:
			_research_toggle_btn.text = "Recherche (%d)" % avail
			_research_toggle_btn.theme_type_variation = &"GoldAction"
		else:
			_research_toggle_btn.text = "Recherche"
			_research_toggle_btn.theme_type_variation = &""

	# Live Active Research Mini-Card (Civ VI / Anno-grade widget below alerts).
	if _active_research_btn != null:
		var act_tid := _simulation.active_research_id
		if act_tid != &"" and not _simulation.is_tech_unlocked(act_tid):
			var t_data := _registry.get_tech(act_tid)
			var ratio := _simulation.get_tech_progress_ratio(act_tid)
			var pct := int(round(ratio * 100.0))
			var nm := t_data.display_name if t_data != null else String(act_tid)
			if _active_research_name != null:
				_active_research_name.text = nm
			if _active_research_pct != null:
				_active_research_pct.text = "%d%%" % pct
			if _active_research_bar != null:
				KemetTheme.animate_progress(_active_research_bar, ratio * 100.0, act_tid != _research_track_id)
				_research_track_id = act_tid
			if _active_research_icon != null and t_data != null:
				var tex := AssetLibrary.get_tech_icon(t_data.id)
				if tex == null and not t_data.unlocks_buildings.is_empty():
					tex = AssetLibrary.get_building_sprite(t_data.unlocks_buildings[0])
				if tex == null:
					tex = AssetLibrary.get_resource_icon(DataRegistry.ITEM_PAPYRUS_SCROLL)
				_active_research_icon.texture = tex
			if not _active_research_btn.visible:
				KemetTheme.animate_show(_active_research_btn, 0.16)
		else:
			_active_research_btn.visible = false

	_refresh_toolbar_styles()
	if is_research_open():
		refresh_research_panel()
	if is_economy_open():
		refresh_economy_panel()
	if is_resources_open() and _resources_panel != null and _resources_panel.has_method("refresh"):
		_resources_panel.refresh()
	refresh_alerts()


# Priority is explicit so a new critical alert always appears first.
const ALERT_GROUPS := [
	[BuildingInstance.StatusFlag.NO_ROAD, "bâtiment isolé", "bâtiments isolés", Color("ff8067"), ICON_ALERT_WARNING,
		"Reliez le bâtiment au réseau routier."],
	[BuildingInstance.StatusFlag.DEPLETED, "gisement épuisé", "gisements épuisés", Color("ff8067"), ICON_ALERT_PICKAXE,
		"Déplacez l’extraction vers un gisement encore exploitable."],
	[BuildingInstance.StatusFlag.NO_ROUTE_TARGET, "envoi sans cible", "envois sans cible", Color("ffad5c"), preload("res://assets/ui/hud_controls/route.svg"),
		"Vérifiez les routes et les destinations autorisées pour cette production."],
	[BuildingInstance.StatusFlag.OUTPUT_FULL, "stock saturé", "stocks saturés", Color("ffad5c"), preload("res://assets/ui/hud_controls/crate.svg"),
		"Libérez de la place ou augmentez les livraisons vers un entrepôt."],
	[BuildingInstance.StatusFlag.MISSING_INPUTS, "atelier en attente", "ateliers en attente", Color("f6d36c"), preload("res://assets/ui/hud_controls/input.svg"),
		"Vérifiez les matières premières et les livraisons de l’atelier."],
]


func refresh_alerts() -> void:
	if _alert_grid == null or _simulation == null:
		return
	var counts := {}
	for b: BuildingInstance in _simulation.buildings.values():
		if not b.is_paused and not b.is_under_construction and b.status_flag != BuildingInstance.StatusFlag.NONE:
			counts[b.status_flag] = counts.get(b.status_flag, 0) + 1
	if counts != _alert_counts_cache:
		var previous := _alert_counts_cache
		_alert_counts_cache = counts
		for child in _alert_grid.get_children():
			_alert_grid.remove_child(child)
			child.queue_free()
		for group in ALERT_GROUPS:
			var count := int(counts.get(group[0], 0))
			if count > 0:
				_add_alert_pill(count, group[1] if count == 1 else group[2], group[3], group[0], group[4], group[5])
				if not previous.has(group[0]):
					KemetTheme.animate_show(_alert_grid.get_child(-1), 0.16)
	_alert_grid.visible = not is_economy_open() and _alert_grid.get_child_count() > 0


func _add_alert_pill(count_val: int, label_txt: String, accent_col: Color, flag_val: int, icon_tex: Texture2D, advice: String) -> void:
	var btn := Button.new()
	btn.tooltip_text = "%d %s\n%s\nCliquez pour localiser chaque bâtiment." % [count_val, label_txt, advice]
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(0, 26)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.045, 0.105, 0.165, 0.90)
	st.border_color = Color(accent_col.r, accent_col.g, accent_col.b, 0.72)
	st.border_width_left = 3
	st.border_width_top = 1
	st.border_width_right = 1
	st.border_width_bottom = 1
	st.set_corner_radius_all(6)
	st.content_margin_left = 8
	st.content_margin_right = 9
	st.content_margin_top = 3
	st.content_margin_bottom = 3
	st.shadow_color = Color(0.0, 0.0, 0.0, 0.26)
	st.shadow_size = 4
	st.shadow_offset = Vector2(0, 2)
	var st_hov := st.duplicate() as StyleBoxFlat
	st_hov.bg_color = Color(0.075, 0.165, 0.245, 0.96)
	st_hov.border_color = KemetTheme.GOLD_BRIGHT
	btn.add_theme_stylebox_override("normal", st)
	btn.add_theme_stylebox_override("hover", st_hov)
	btn.add_theme_stylebox_override("pressed", st_hov)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 5)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(h)
	if icon_tex != null:
		var ic := TextureRect.new()
		ic.texture = icon_tex
		ic.custom_minimum_size = Vector2(15, 15)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(ic)
	var cnt_l := Label.new()
	cnt_l.text = str(count_val)
	cnt_l.add_theme_font_size_override("font_size", 11)
	cnt_l.add_theme_color_override("font_color", accent_col)
	cnt_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(cnt_l)
	var txt_l := Label.new()
	txt_l.text = label_txt
	txt_l.add_theme_font_size_override("font_size", 11)
	txt_l.add_theme_color_override("font_color", Color(0.92, 0.90, 0.84))
	txt_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(txt_l)

	# Two columns fit the 348 px guide including the gap.
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 8
	h.offset_right = -9
	h.offset_top = 3
	h.offset_bottom = -3
	btn.custom_minimum_size.x = 171.0

	KemetTheme.bind_button_feel(btn)
	btn.pressed.connect(func() -> void:
		alert_focus_requested.emit(flag_val)
	)
	_alert_grid.add_child(btn)


func _tool_matches_dock_category(tid: StringName, cat_id: StringName) -> bool:
	if tid == TOOL_SELECT or tid == TOOL_CLEAR or tid == TOOL_ERASE:
		return true
	if cat_id == DOCK_CAT_ALL:
		return true
	if tid == TOOL_ROAD or tid == TOOL_PAVED_ROAD or tid == TOOL_ROYAL_ROAD:
		return cat_id == DOCK_CAT_ROADS
	var bd := _registry.get_building(tid) if _registry != null else null
	if bd == null:
		return false
	match bd.category:
		BuildingData.Category.EXTRACTION:
			return cat_id == DOCK_CAT_EXTRACTION
		BuildingData.Category.PRODUCTION:
			if bd.id == DataRegistry.BUILDING_ARMORY:
				return cat_id == DOCK_CAT_PRODUCTION or cat_id == DOCK_CAT_DEFENSE
			if bd.id in [DataRegistry.BUILDING_SCRIBE_WORKSHOP, DataRegistry.BUILDING_TABLET_WORKSHOP, DataRegistry.BUILDING_SCRIPTORIUM, DataRegistry.BUILDING_INSTRUMENT_WORKSHOP, &"ink_workshop", &"academy"]:
				return cat_id == DOCK_CAT_PRODUCTION or cat_id == DOCK_CAT_KNOWLEDGE
			return cat_id == DOCK_CAT_PRODUCTION
		BuildingData.Category.STORAGE, BuildingData.Category.EXPLORATION, BuildingData.Category.HOUSING, BuildingData.Category.MONUMENT:
			return cat_id == DOCK_CAT_LOGISTICS
		BuildingData.Category.RESEARCH:
			return cat_id == DOCK_CAT_KNOWLEDGE
		BuildingData.Category.DEFENSE:
			return cat_id == DOCK_CAT_DEFENSE
	return false


func _refresh_dock_category_tabs() -> void:
	for cat_id in _dock_cat_buttons:
		var tab: Button = _dock_cat_buttons[cat_id]
		if _simulation != null:
			if cat_id == DOCK_CAT_DEFENSE:
				tab.visible = _simulation.is_building_unlocked(&"guard_post") or _simulation.is_building_unlocked(&"watchtower") or _simulation.is_building_unlocked(&"fortified_wall") or _simulation.is_building_unlocked(&"barracks")
			elif cat_id == DOCK_CAT_KNOWLEDGE:
				tab.visible = _simulation.is_building_unlocked(&"scribe_workshop")
		var is_sel: bool = (cat_id == active_dock_category)
		var has_new := false
		if cat_id != DOCK_CAT_ALL:
			for tid in _unseen_tools:
				if _tool_matches_dock_category(tid, cat_id):
					has_new = true
					break
		tab.get_node("NewMarker").visible = has_new and not is_sel
		tab.add_theme_color_override("icon_normal_color", KemetTheme.LAPIS_DARK if is_sel else KemetTheme.GOLD_BRIGHT)
		tab.add_theme_color_override("icon_hover_color", KemetTheme.LAPIS_DARK if is_sel else KemetTheme.IVORY_LIGHT)
		tab.theme_type_variation = &"IvoryTabActive" if is_sel else &"LapisTab"


func _refresh_toolbar_styles() -> void:
	if _simulation == null:
		return
	var has_cards := false
	for tid in _tool_buttons:
		var btn: Button = _tool_buttons[tid]
		if btn == _monument_relocate_btn:
			continue
		var meta: Dictionary = _tool_meta[tid]
		var req_tech: StringName = meta["required_tech"]
		var cost: Dictionary = meta["cost"]
		var unlocked := _simulation.is_building_unlocked(tid) if _registry.get_building(tid) != null else _simulation.is_tech_unlocked(req_tech)
		if _registry.get_building(tid) != null:
			cost = _simulation.building_cost(tid)
		var is_sel: bool = (tid == active_tool)

		var was_known: bool = bool(_known_unlocked_tools.get(tid, false))
		if unlocked and not was_known:
			_unseen_tools[tid] = true
		elif not unlocked:
			_unseen_tools.erase(tid)
		_known_unlocked_tools[tid] = unlocked

		var show_btn := unlocked and _tool_matches_dock_category(tid, active_dock_category)
		if show_btn and _dock_search_edit != null:
			var q := _dock_search_edit.text.strip_edges().to_lower()
			if not q.is_empty() and tid != TOOL_SELECT and tid != TOOL_CLEAR and tid != TOOL_ERASE:
				var hay := (str(meta.get("full_name", "")) + " " + str(meta.get("base_label", "")) + " " + String(tid)).to_lower()
				if not hay.contains(q):
					show_btn = false
		btn.visible = show_btn
		if not show_btn:
			continue

		if btn is BuildCard:
			has_cards = has_cards or tid != TOOL_ERASE
			(btn as BuildCard).set_card_state(is_sel, not unlocked, not _simulation.can_afford(cost), _unseen_tools.has(tid))

	_empty_catalog.visible = not has_cards
	_refresh_dock_category_tabs()
	_queue_bottom_layout()


func is_tool_button_visible(tool_id: StringName) -> bool:
	if not _tool_buttons.has(tool_id):
		return false
	return (_tool_buttons[tool_id] as Button).visible


func refresh_economy_panel() -> void:
	if _economy_panel != null and _economy_panel.has_method("refresh"):
		_economy_panel.refresh()


func _add_economy_stat_row(item_id: StringName, entry: Dictionary, show_stock: bool) -> void:
	var item_data := _registry.get_item(item_id)
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	_economy_list_vbox.add_child(hbox)

	var ic := TextureRect.new()
	ic.texture = _get_item_icon(item_data, 16)
	ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	hbox.add_child(ic)

	var name_lbl := Label.new()
	name_lbl.text = item_data.display_name_plural if (item_data != null and not item_data.display_name_plural.is_empty()) else _registry.get_item_display_name(item_id)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.add_theme_color_override("font_color", Color(0.96, 0.92, 0.82))
	name_lbl.add_theme_font_size_override("font_size", 12)
	hbox.add_child(name_lbl)

	var actual := float(entry["actual_per_min"])
	var nominal := float(entry["nominal_per_min"])
	var count := int(entry["producer_count"])

	var rate_lbl := Label.new()
	rate_lbl.text = "~%.1f / min (cap. %.1f)" % [actual, nominal]
	rate_lbl.add_theme_color_override("font_color", Color(0.98, 0.82, 0.36) if actual > 0.05 else Color(0.68, 0.62, 0.52))
	rate_lbl.add_theme_font_size_override("font_size", 12)
	hbox.add_child(rate_lbl)

	var meta_lbl := Label.new()
	if show_stock:
		meta_lbl.text = "[%dx | stock %d]" % [count, int(entry["stock"])]
	else:
		meta_lbl.text = "[%dx]" % count
	meta_lbl.custom_minimum_size = Vector2(92 if show_stock else 36, 0)
	meta_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	meta_lbl.add_theme_color_override("font_color", Color(0.78, 0.72, 0.58))
	meta_lbl.add_theme_font_size_override("font_size", 11)
	hbox.add_child(meta_lbl)


func refresh_research_panel() -> void:
	if _research_panel == null or _simulation == null or _registry == null:
		return
	_research_panel.refresh()


func update_monument_progress(snapshot: Dictionary, registry: DataRegistry) -> void:
	if _top_title_label == null:
		return

	var mon_name := str(snapshot.get("monument_name_fr", "Mastaba"))
	var mon_id := StringName(snapshot.get("monument_id", DataRegistry.BUILDING_MASTABA))
	var tier := int(snapshot["tier"])
	var max_tier := int(snapshot["max_tier"])
	var tier_name_fr := str(snapshot["tier_name_fr"])
	var is_complete := bool(snapshot["is_complete"])
	var is_placed := bool(snapshot["is_placed"])
	var can_upgrade := bool(snapshot.get("can_upgrade", false))
	var next_name := str(snapshot.get("next_monument_name_fr", "Pyramide à degrés"))
	var ratio := float(snapshot["progress_ratio"])
	var total_deliv := int(snapshot.get("total_delivered", 0))
	var delivered_items: Dictionary = snapshot["delivered_items"]
	var current_reqs: Dictionary = snapshot["current_requirements"]

	if _monument_thumb != null:
		var mon_tex := AssetLibrary.get_building_sprite(mon_id)
		if mon_tex != null:
			_monument_thumb.texture = mon_tex

	_top_title_label.text = mon_name
	var romans: Array[String] = ["I", "II", "III", "IV"]
	if _monument_tier_subtitle != null:
		if not is_placed:
			_monument_tier_subtitle.text = "Emplacement à choisir"
		elif is_complete:
			var done_word := "Achevée !" if mon_name.contains("Pyramide") else "Achevé !"
			_monument_tier_subtitle.text = "%s (%d matériaux)" % [done_word, total_deliv]
		else:
			var next_tier := mini(tier + 1, max_tier)
			var rom: String = romans[clampi(next_tier - 1, 0, romans.size() - 1)]
			_monument_tier_subtitle.text = "%s · %s · %d %%" % [rom, tier_name_fr, roundi(ratio * 100)]

	# Step medallions (I / II / III)
	if _monument_steps_hbox != null:
		for c in _monument_steps_hbox.get_children():
			c.queue_free()
		for i in range(1, max_tier + 1):
			var done_step := i <= tier or is_complete
			var cur_step := (i == tier + 1) and not is_complete
			var badge := PanelContainer.new()
			var bg_c := KemetTheme.GOLD_BASE if done_step else (KemetTheme.LAPIS_BASE if cur_step else KemetTheme.IVORY_MUTED)
			var bd_c := KemetTheme.GOLD_BRIGHT if (done_step or cur_step) else KemetTheme.IVORY_SHADOW
			badge.add_theme_stylebox_override("panel", KemetTheme.make_box(bg_c, bd_c, 6, 1, 6, 1, 0))
			var bl := Label.new()
			bl.text = romans[clampi(i - 1, 0, romans.size() - 1)]
			bl.add_theme_font_size_override("font_size", 10)
			bl.add_theme_color_override("font_color", KemetTheme.LAPIS_DARK if done_step else (KemetTheme.GOLD_BRIGHT if cur_step else KemetTheme.TEXT_ON_IVORY_MUTED))
			badge.add_child(bl)
			_monument_steps_hbox.add_child(badge)

	_top_progress_bar.max_value = 100.0
	var target_val := clampf(ratio * 100.0, 0.0, 100.0)
	KemetTheme.animate_progress(_top_progress_bar, target_val, tier != _last_monument_tier)

	# Subtle delivery pulse & strong tier-up celebration!
	if _last_monument_tier >= 0 and tier > _last_monument_tier:
		KemetTheme.pulse_node(_monument_card, 1.05, KemetTheme.GOLD_BRIGHT)
	elif _last_monument_delivered >= 0 and total_deliv > _last_monument_delivered:
		KemetTheme.pulse_node(_top_progress_bar, 1.03, KemetTheme.GOLD_BRIGHT)
	_last_monument_delivered = total_deliv
	_last_monument_tier = tier

	for child in _top_reqs_flow.get_children():
		child.queue_free()

	if is_complete:
		var done_lbl := Label.new()
		done_lbl.text = "Monument terminé — %d matériaux livrés" % total_deliv
		done_lbl.add_theme_color_override("font_color", KemetTheme.SUCCESS)
		done_lbl.add_theme_font_size_override("font_size", 12)
		_top_reqs_flow.add_child(done_lbl)
	else:
		for key in current_reqs:
			var item_id := StringName(key)
			var req_qty := int(current_reqs[key])
			var have_qty := int(delivered_items.get(item_id, 0))
			var item_data := registry.get_item(item_id)
			var item_name := registry.get_item_display_name_for_qty(item_id, req_qty)

			var pill := HBoxContainer.new()
			pill.add_theme_constant_override("separation", 4)
			var icon_rect := TextureRect.new()
			icon_rect.texture = _get_item_icon(item_data, 16)
			icon_rect.custom_minimum_size = Vector2(16, 16)
			icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
			pill.add_child(icon_rect)

			var lbl := Label.new()
			lbl.text = "%s %d/%d" % [item_name, mini(have_qty, req_qty), req_qty]
			var met := have_qty >= req_qty
			lbl.add_theme_color_override("font_color", KemetTheme.SUCCESS if met else KemetTheme.IVORY_LIGHT)
			lbl.add_theme_font_size_override("font_size", 12)
			pill.add_child(lbl)
			_top_reqs_flow.add_child(pill)

	if _upgrade_monument_btn != null:
		if not is_placed:
			_upgrade_monument_btn.visible = true
			_upgrade_monument_btn.text = "Fonder · %s" % mon_name
		elif can_upgrade:
			_upgrade_monument_btn.visible = true
			_upgrade_monument_btn.text = "Fonder · %s" % next_name
		else:
			_upgrade_monument_btn.visible = false


func update_inspection_panel(snapshot: Dictionary, registry: DataRegistry) -> void:
	if _inspector_panel == null:
		return
	if snapshot.is_empty():
		_inspected_building_id = -1
		_inspector_panel.visible = false
		return

	_inspector_panel.visible = true
	var b: BuildingInstance = snapshot["building"]
	var b_data := b.data
	_inspected_building_id = b.id

	var storage_mult := float(snapshot.get("storage_multiplier", 1.0))
	var prod_speed_mult := float(snapshot.get("production_speed_multiplier", 1.0))

	_insp_title_label.text = b_data.display_name
	_insp_category_label.text = b_data.get_category_label_fr() + (" • Niv. %d" % b_data.building_tier if b_data.building_tier >= 2 else "")

	var status_txt := b.get_status_label_fr()
	if b.status_flag == BuildingInstance.StatusFlag.MISSING_INPUTS and not b.missing_input_items.is_empty():
		var miss_names: PackedStringArray = []
		for m_id in b.missing_input_items:
			miss_names.append(registry.get_item_display_name(m_id))
		status_txt = "En attente (%s)" % ", ".join(miss_names)
	_insp_status_label.text = "État : %s" % status_txt

	var status_col := Color(0.46, 0.88, 0.56)
	match b.status_flag:
		BuildingInstance.StatusFlag.NO_ROAD:
			status_col = Color(0.96, 0.42, 0.36)
		BuildingInstance.StatusFlag.MISSING_INPUTS, BuildingInstance.StatusFlag.NO_ROUTE_TARGET:
			status_col = Color(0.96, 0.74, 0.32)
		BuildingInstance.StatusFlag.OUTPUT_FULL:
			status_col = Color(0.96, 0.56, 0.28)
		BuildingInstance.StatusFlag.DEPLETED:
			status_col = Color(0.96, 0.62, 0.26)
		BuildingInstance.StatusFlag.PAUSED:
			status_col = Color(0.56, 0.80, 0.98)
		BuildingInstance.StatusFlag.UNDER_CONSTRUCTION:
			status_col = Color(0.98, 0.82, 0.32)
		BuildingInstance.StatusFlag.AWAITING_MATERIALS:
			status_col = Color(0.96, 0.64, 0.26)
		BuildingInstance.StatusFlag.NONE:
			status_col = Color(0.46, 0.88, 0.56) if (b.is_working or b_data.category == BuildingData.Category.STORAGE or b_data.category == BuildingData.Category.MONUMENT or b_data.category == BuildingData.Category.EXPLORATION or b_data.category == BuildingData.Category.HOUSING) else Color(0.86, 0.82, 0.70)
	_insp_status_label.add_theme_color_override("font_color", status_col)

	# Pause & Priority controls (shown for all active buildings, hidden for finished monuments/obelisks).
	var is_finished_site := (b_data.category == BuildingData.Category.MONUMENT and b.is_monument_complete()) or (b_data.category == BuildingData.Category.EXPLORATION and b.survey_completed)
	if _insp_control_section != null:
		_insp_control_section.visible = not is_finished_site
		if not is_finished_site:
			var is_paused_b := bool(snapshot.get("is_paused", b.is_paused))
			var is_construction := b.is_under_construction or b_data.category == BuildingData.Category.MONUMENT or b_data.category == BuildingData.Category.EXPLORATION
			if is_paused_b:
				_insp_pause_btn.text = "▶ Reprendre la construction" if is_construction else "▶ Reprendre"
				_insp_pause_btn.add_theme_stylebox_override("normal", _style_active)
				_insp_pause_btn.add_theme_stylebox_override("hover", _style_hover)
				_insp_pause_btn.add_theme_color_override("font_color", KemetTheme.LAPIS_DARK)
			else:
				_insp_pause_btn.text = "⏸ Mettre en pause la construction" if is_construction else "⏸ Mettre en pause"
				_insp_pause_btn.add_theme_stylebox_override("normal", _style_normal)
				_insp_pause_btn.add_theme_stylebox_override("hover", _style_hover)
				_insp_pause_btn.add_theme_color_override("font_color", Color(0.96, 0.91, 0.78))

			var cur_prio := int(snapshot.get("priority", b.priority))
			for p_key in _insp_priority_buttons:
				var p_btn: Button = _insp_priority_buttons[p_key]
				var p_val := int(p_key)
				var is_sel := (p_val == cur_prio)
				if is_sel:
					if p_val == BuildingInstance.Priority.HIGH:
						p_btn.add_theme_stylebox_override("normal", _style_active)
						p_btn.add_theme_stylebox_override("hover", _style_hover)
						p_btn.add_theme_color_override("font_color", KemetTheme.LAPIS_DARK)
					elif p_val == BuildingInstance.Priority.LOW:
						p_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.24, 0.27, 0.32, 0.96), Color(0.62, 0.72, 0.84), 6, 6, 3))
						p_btn.add_theme_stylebox_override("hover", _make_panel_style(Color(0.28, 0.31, 0.37, 0.96), Color(0.72, 0.82, 0.94), 6, 6, 3))
						p_btn.add_theme_color_override("font_color", Color(0.88, 0.93, 0.98))
					else:
						p_btn.add_theme_stylebox_override("normal", _style_active)
						p_btn.add_theme_stylebox_override("hover", _style_hover)
						p_btn.add_theme_color_override("font_color", KemetTheme.LAPIS_DARK)
				else:
					p_btn.add_theme_stylebox_override("normal", _style_normal)
					p_btn.add_theme_stylebox_override("hover", _style_hover)
					p_btn.add_theme_color_override("font_color", Color(0.84, 0.78, 0.66))

	var has_production := not b.is_under_construction and (b_data.category == BuildingData.Category.EXTRACTION or b_data.category == BuildingData.Category.PRODUCTION)
	_insp_prod_section.visible = has_production
	if has_production:
		var inputs := b.get_active_inputs()
		var outputs := b.get_active_outputs()
		var recipe := "1 jeune arbre" if b_data.id == &"tree_nursery" else _inspection_items(outputs)
		if not inputs.is_empty():
			recipe = _inspection_items(inputs) + "  →  " + recipe
		_insp_recipe_label.text = ("Extraction   " if inputs.is_empty() else "Recette   ") + recipe
		var cycle := b.get_active_craft_time()
		var eff_cycle := cycle / maxf(prod_speed_mult, 0.01)
		_insp_cycle_label.text = "Temps de cycle : %.1f s" % eff_cycle
		if prod_speed_mult > 1.001:
			_insp_cycle_label.text += " (bonus +%d %%)" % int(round((prod_speed_mult - 1.0) * 100.0))
		var rates := PackedStringArray()
		for id in outputs:
			var rate := 60.0 * float(outputs[id]) / eff_cycle if eff_cycle > 0 else 0.0
			rates.append(_inspection_item(id, "%.1f" % rate))
		_insp_nominal_label.text = "Cadence nominale   %s / min" % "   ".join(rates)
		if b_data.id == &"tree_nursery":
			_insp_nominal_label.text = "Rayon : 8 cases · Croissance : 90 s"
			if b.is_working:
				_insp_cycle_label.text = "Prochaine plantation possible dans %d s" % ceili(b.work_timer / maxf(prod_speed_mult, 0.01))
			elif _simulation.nursery_target(b).x < 0:
				_insp_cycle_label.text = "Aucun camp à reboiser à proximité"
			else:
				_insp_cycle_label.text = "En attente d’eau"
		_insp_cycle_bar.value = b.work_progress * 100.0

	var max_in := b.get_effective_max_input_storage(storage_mult)
	var max_out := b.get_effective_max_output_storage(storage_mult)
	var stock_lines: PackedStringArray = []
	var warehouse_items: Array = []
	if b.is_under_construction:
		if not b.is_construction_funded():
			var fund_pct := int(round(b.get_construction_funding_ratio() * 100.0))
			stock_lines.append("Fondations posées (%d %% financé) :" % fund_pct)
			for key in b.construction_cost:
				var item_id := StringName(key)
				var req_q := int(b.construction_cost[key])
				var paid_q := int(b.construction_paid.get(item_id, 0))
				stock_lines.append(_inspection_item(item_id, "%d/%d" % [mini(paid_q, req_q), req_q]))
			if b.get_remaining_construction_cost().has(&"brick") and not _simulation.has_brick_route(b):
				stock_lines.append("⚠ Reliez ce chantier à un atelier de briques ou à un entrepôt par une route continue.")
			else:
				stock_lines.append("• Les bâtisseurs commenceront dès que tous les matériaux seront réunis.")
		else:
			var c_pct := int(round(float(snapshot.get("construction_progress", b.construction_progress)) * 100.0))
			stock_lines.append("Chantier en cours : %d %%" % c_pct)
			stock_lines.append("• Des ouvriers bâtisseurs viennent ériger ce bâtiment automatiquement.")
			if not b.road_connected:
				stock_lines.append("• Astuce : reliez-le à une route pour qu'il démarre dès la fin des travaux.")
	elif b_data.category == BuildingData.Category.STORAGE:
		var eff_cap := b.get_effective_storage_capacity()
		if b.is_shared_warehouse() and _simulation != null:
			var bank := _simulation.get_bank_for_cell(b.origin)
			var bank_nm := SimulationEngine.get_bank_name_fr(bank)
			var other_nm := SimulationEngine.get_bank_name_fr(1 - bank)
			var wh_cnt := _simulation.get_shared_warehouse_count_on_bank(bank)
			stock_lines.append("Stock partagé — %s (%d entrepôt%s) — Capacité : %d / ressource" % [bank_nm, wh_cnt, "s" if wh_cnt > 1 else "", eff_cap])
			stock_lines.append("• Chaque rive a son propre stock ; reliez deux Ports fluviaux par bateau vers la %s." % other_nm)
		else:
			stock_lines.append("Capacité : %d par ressource" % eff_cap)
		var stored_ids := b.get_stored_item_ids()
		if stored_ids.is_empty():
			stock_lines.append("• Aucun stock entreposé")
		else:
			warehouse_items = stored_ids
	elif b_data.category == BuildingData.Category.HOUSING:
		if b_data.service_radius > 0:
			var served := _simulation.citizen_needs.get_service_served_count(b.id) if (_simulation != null and _simulation.citizen_needs != null) else 0
			if b.is_paused:
				stock_lines.append("Service civique en pause (0 habitation desservie).")
			elif not b.road_connected:
				stock_lines.append("Reliez ce service à une route pour rayonner sur %d cases." % b_data.service_radius)
			else:
				stock_lines.append("Service civique actif — Rayon routier : %d cases." % b_data.service_radius)
				stock_lines.append("• Habitations desservies : %d" % served)
			stock_lines.append("• " + b_data.tooltip)
		else:
			var provided := int(snapshot.get("housing_provided", 0))
			var needs_bonus: int = int(_simulation.citizen_needs.get_house_bonus_pop(b_data.id)) if (_simulation != null and _simulation.citizen_needs != null and not b.is_paused and b.road_connected) else 0
			var srv_bonus: int = int(_simulation.citizen_needs.get_house_service_bonus_pop(b)) if (_simulation != null and _simulation.citizen_needs != null and not b.is_paused and b.road_connected) else 0
			var bonus_p: int = needs_bonus + srv_bonus
			if b.is_paused:
				stock_lines.append("Habitation en pause (0 / +%d ouvriers)." % b_data.housing_capacity)
			elif not b.road_connected:
				stock_lines.append("Reliez cette habitation à une route pour loger +%d ouvriers." % b_data.housing_capacity)
			elif bonus_p > 0:
				stock_lines.append("Logement actif : +%d base + %d bonus = +%d ouvriers." % [provided, bonus_p, provided + bonus_p])
			else:
				stock_lines.append("Logement actif : +%d ouvriers pour le réseau." % provided)
			if _simulation != null and _simulation.citizen_needs != null:
				var covered_srvs: Array = _simulation.citizen_needs.get_house_covered_services(b.id)
				if not covered_srvs.is_empty():
					var srv_names: PackedStringArray = []
					for sid in covered_srvs:
						var sdef: Dictionary = CitizenNeedsSystem.SERVICE_BONUSES.get(StringName(sid), {})
						srv_names.append("[color=#2D7A4D]✓ %s[/color]" % str(sdef.get("name_fr", String(sid))))
					stock_lines.append("Services civiques : " + " · ".join(srv_names))
				else:
					stock_lines.append("Services civiques : [color=#8C6239]Aucun (posez Puits / Bazar / Sanctuaire à portée de route)[/color]")
				var needs_list: Array = _simulation.citizen_needs.get_house_needs_snapshot(b_data.id)
				if not needs_list.is_empty():
					stock_lines.append("Besoins citoyens (depuis vos entrepôts partagés) :")
					for nd in needs_list:
						var iid: StringName = nd["item_id"]
						var met := bool(nd["met"])
						var is_ess := bool(nd.get("essential", false))
						var is_crit := bool(nd.get("critical", false))
						var bpop := int(nd["bonus_pop"])
						var rpm := float(nd["rate_per_min"])
						var need_txt := ""
						if met:
							need_txt = "[color=#2D7A4D]✓ +%d ouvr.[/color] (%.1f/min)" % [bpop, rpm]
						elif is_crit:
							need_txt = "[color=#C94430]✗ Essentiel manquant — malus actif (%.1f/min)[/color]" % rpm
						elif is_ess:
							need_txt = "[color=#C97A2B]Essentiel en attente (+%d ouvr., %.1f/min)[/color]" % [bpop, rpm]
						else:
							need_txt = "[color=#8C6239]Confort en attente (+%d ouvr., %.1f/min)[/color]" % [bpop, rpm]
						stock_lines.append("• " + _inspection_item(iid, need_txt))
					var sat_pct := int(round(float(_simulation.citizen_needs.overall_satisfaction) * 100.0))
					var spd_pct := int(round(float(_simulation.citizen_needs.productivity_bonus) * 100.0))
					var spd_str := "+%d %%" % spd_pct if spd_pct >= 0 else "%d %%" % spd_pct
					if _simulation.citizen_needs.productivity_penalty > 0.001:
						stock_lines.append("[color=#C94430]Moral du royaume : %d %% (%s productivité — pénurie essentielle !)[/color]" % [sat_pct, spd_str])
					else:
						stock_lines.append("Moral du royaume : %d %% (%s productivité ouvriers & ateliers)" % [sat_pct, spd_str])
			var pop_s: Dictionary = snapshot.get("population_snapshot", {})
			if not pop_s.is_empty():
				stock_lines.append("Camp royal : +%d • Habitations : +%d" % [int(pop_s["base"]), int(pop_s["housing"])])
	elif b_data.category == BuildingData.Category.EXPLORATION:
		var sec_names: Array = snapshot.get("survey_target_names_fr", [])
		var sec_name := str(snapshot.get("survey_target_name_fr", "Secteur voisin"))
		var ring := int(snapshot.get("survey_ring", 1))
		var s_done := bool(snapshot.get("survey_completed", false))
		var multi := sec_names.size() > 1
		if s_done:
			stock_lines.append("%s : %s" % ["Secteurs révélés" if multi else "Secteur révélé", sec_name])
			stock_lines.append("• Prospection terminée ! Vous pouvez le garder comme repère ou le supprimer (remboursement 100 %).")
		else:
			var pct := int(round(float(snapshot.get("survey_progress_ratio", 0.0)) * 100.0))
			stock_lines.append("%s : %s (Anneau %d)" % ["Secteurs ciblés" if multi else "Secteur ciblé", sec_name, ring])
			stock_lines.append("Livraisons d'activation (%d %%) :" % pct)
			for key in b.survey_requirements:
				var item_id := StringName(key)
				var req_q := int(b.survey_requirements[key])
				var have_q := b.get_delivered_count(item_id)
				stock_lines.append(_inspection_item(item_id, "%d/%d" % [mini(have_q, req_q), req_q]))
	elif b_data.category == BuildingData.Category.RESEARCH:
		var active_tid: StringName = _simulation.active_research_id if _simulation != null else &""
		var cap_pm := b_data.research_rate_per_min if b_data.research_rate_per_min > 0.0 else 12.0
		var eff_pct := int(round((b.time_working_sec / maxf(0.1, b.time_tracked_sec)) * 100.0)) if b.time_tracked_sec > 0.5 else (100 if b.is_working else 0)
		stock_lines.append("Capacité : %.0f packs/min • Efficacité : %d %%" % [cap_pm, eff_pct])
		if b.is_paused:
			stock_lines.append("Maison de Vie en pause — aucune livraison reçue.")
		elif _simulation != null and _simulation.research_paused:
			stock_lines.append("Recherche du royaume en pause (reprendre dans l'Arbre des Savoirs).")
		elif active_tid == &"":
			stock_lines.append("Aucune recherche active.")
			stock_lines.append("• Sélectionnez ou mettez en file une technologie dans l'Arbre des Savoirs (R).")
		else:
			var t_data := registry.get_tech(active_tid)
			var t_name := t_data.display_name if t_data != null else String(active_tid)
			var prog_pct := int(round(_simulation.get_tech_progress_ratio(active_tid) * 100.0))
			stock_lines.append("Recherche active : %s (%d %%)" % [t_name, prog_pct])
			if not b.road_connected:
				stock_lines.append("• Non reliée à la route (dépôt manuel avec E uniquement).")
			var breakdown := _simulation.get_tech_supply_breakdown(active_tid)
			for key in breakdown:
				var iid := StringName(key)
				var st: Dictionary = breakdown[key]
				var in_lab := b.get_input_count(iid)
				var studied := _inspection_item(iid, "%d/%d" % [st["delivered"], st["required"]])
				stock_lines.append("%s étudiés · %d en labo · %d en transit · %d manq." % [
					studied, in_lab, st["in_transit"], st["missing"]
				])
	elif b_data.category == BuildingData.Category.DEFENSE:
		var eff_p := _simulation.threats.get_post_effective_power(b) if (_simulation != null and _simulation.threats != null) else b_data.defense_power
		stock_lines.append("Couverture : %.0f cases • Puissance : %.1f" % [b_data.defense_radius, eff_p])
		if b_data.surveillance_radius > b_data.defense_radius:
			stock_lines.append("Surveillance avancée : %.0f cases (détecte les camps)." % b_data.surveillance_radius)
		if not b_data.input_items.is_empty():
			stock_lines.append("Équipements   " + _inspection_stock(b, b_data.input_items.keys(), b_data.max_input_storage))
			stock_lines.append("Usure uniquement en cas d’interception.")
		if b_data.id == DataRegistry.BUILDING_BARRACKS and _simulation != null and _simulation.threats != null:
			var camps := _simulation.threats.get_active_discovered_camps()
			stock_lines.append("• Camps de bandits découverts : %d (expéditions disponibles dans l'onglet Prospérité & Menace)." % camps.size())
	elif b_data.category == BuildingData.Category.MONUMENT:
		var reqs := b.get_current_tier_requirements()
		if b.is_monument_complete():
			stock_lines.append("Monument achevé !")
			var final_reqs := b.get_monument_final_requirements()
			var ordered_keys: Array[StringName] = []
			for k in final_reqs:
				ordered_keys.append(StringName(k))
			for k in b.delivered_items:
				var sn := StringName(k)
				if not ordered_keys.has(sn):
					ordered_keys.append(sn)
			for item_id in ordered_keys:
				var qty := b.get_delivered_count(item_id)
				if qty <= 0 and not final_reqs.has(item_id):
					continue
				# Keep the final delivery record distinct from current inventory.
				var item := registry.get_item(item_id)
				var phrase := item.get_delivered_phrase_fr(qty) if item != null else str(item_id)
				stock_lines.append(_inspection_item(item_id, "%s : %d" % [phrase, qty]))
		else:
			stock_lines.append("Objectifs du palier %d :" % (b.tier + 1))
			for key in reqs:
				var item_id := StringName(key)
				var req_q := int(reqs[key])
				stock_lines.append(_inspection_item(item_id, "%d/%d" % [mini(b.get_delivered_count(item_id), req_q), req_q]))
	else:
		var input_ids := b.get_active_inputs().keys()
		var output_ids := b.get_active_outputs().keys()
		# A recipe change can leave ingredients or finished goods in storage.
		for id in b.input_storage:
			if b.get_input_count(id) > 0 and not input_ids.has(id):
				input_ids.append(id)
		for id in b.output_storage:
			if b.get_output_count(id) > 0 and not output_ids.has(id):
				output_ids.append(id)
		if not input_ids.is_empty():
			stock_lines.append("Entrées   " + _inspection_stock(b, input_ids, max_in))
		if not output_ids.is_empty():
			stock_lines.append("Sorties   " + _inspection_stock(b, output_ids, max_out, true))
		var dep_rem := int(snapshot.get("deposit_remaining", -1))
		var dep_max := int(snapshot.get("deposit_max", -1))
		if dep_rem >= 0:
			if dep_rem == 0:
				stock_lines.append("Gisement : Épuisé (terrain libéré)")
			else:
				var dep_pct := int(round(float(dep_rem) / float(maxi(1, dep_max)) * 100.0))
				stock_lines.append("Gisement adjacent : %d / %d (%d %%)" % [dep_rem, dep_max, dep_pct])

	_insp_stocks_label.text = "\n".join(stock_lines)
	_update_warehouse_grid(b, warehouse_items)

	var active_w := int(snapshot["active_workers"])
	var cap_w := int(snapshot["worker_capacity"])
	var incoming_w := int(snapshot["incoming_workers"])
	var throughput := float(snapshot["throughput_per_min"])
	var using_carts := bool(snapshot.get("use_carts", false)) and bool(snapshot.get("carts_unlocked", false))
	var unit_label := "Traîneaux actifs" if using_carts else "Porteurs actifs"

	if b.is_under_construction:
		if not b.is_construction_funded():
			_insp_workers_label.text = "Bâtisseurs : en attente de matériaux"
			_insp_throughput_label.text = "Financement : %d %%" % int(round(b.get_construction_funding_ratio() * 100.0))
		else:
			var asg := int(snapshot.get("assigned_builders", 0))
			var max_b := int(snapshot.get("max_builders", 2))
			_insp_workers_label.text = "Bâtisseurs affectés : %d / %d" % [asg, max_b]
			_insp_throughput_label.text = "Avancement : %d %%" % int(round(b.construction_progress * 100.0))
	elif b_data.category == BuildingData.Category.MONUMENT or b_data.category == BuildingData.Category.EXPLORATION:
		var is_finished := (b_data.category == BuildingData.Category.MONUMENT and b.is_monument_complete()) or (b_data.category == BuildingData.Category.EXPLORATION and b.survey_completed)
		if is_finished:
			_insp_workers_label.text = "Livraisons en approche : 0"
			_insp_throughput_label.text = "Débit reçu : 0.0 / min"
		else:
			_insp_workers_label.text = "Livraisons en approche : %d" % incoming_w
			_insp_throughput_label.text = "Débit reçu : ~%.1f / min" % throughput
	elif b_data.category == BuildingData.Category.HOUSING:
		var pop_s: Dictionary = snapshot.get("population_snapshot", {})
		var act_p := int(pop_s.get("active", 0))
		var tot_p := int(pop_s.get("total", 0))
		var avail_p := int(pop_s.get("available", 0))
		_insp_workers_label.text = "Main-d'œuvre : %d / %d actifs" % [act_p, tot_p]
		_insp_throughput_label.text = "Ouvriers disponibles : %d" % avail_p
	elif b_data.category == BuildingData.Category.STORAGE:
		_insp_workers_label.text = "%s : %d / %d (entrants : %d)" % [unit_label, active_w, cap_w, incoming_w]
		_insp_throughput_label.text = "Redistribution : ~%.1f / min" % throughput
	else:
		var wf_req := SimulationEngine.get_building_workforce_required(b)
		var wf_eff_pct := int(round(_simulation.get_workforce_efficiency() * 100.0)) if _simulation != null else 100
		if b.is_under_construction and _simulation != null and _simulation.is_construction_site_awaiting_worker(b):
			_insp_workers_label.text = "⚠ Chantier en attente d'ouvrier disponible (0 libre)"
			_insp_workers_label.add_theme_color_override("font_color", Color(0.98, 0.72, 0.28))
		elif wf_req > 0 and wf_eff_pct < 100:
			_insp_workers_label.text = "⚠ Pénurie d'ouvriers (%d %%) • %d requis — Bâtissez des habitations !" % [wf_eff_pct, wf_req]
			_insp_workers_label.add_theme_color_override("font_color", Color(0.98, 0.46, 0.38))
		elif wf_req > 0:
			_insp_workers_label.text = "Personnel : %d ouvr. (%d %%) • %s : %d / %d" % [wf_req, wf_eff_pct, unit_label, active_w, cap_w]
			_insp_workers_label.add_theme_color_override("font_color", Color(0.92, 0.88, 0.78))
		else:
			_insp_workers_label.text = "%s : %d / %d" % [unit_label, active_w, cap_w]
			_insp_workers_label.add_theme_color_override("font_color", Color(0.92, 0.88, 0.78))
		_insp_throughput_label.text = "Débit estimé : ~%.1f / min" % throughput

	# Active worker & production speed bonuses line.
	var bonuses: PackedStringArray = []
	if bool(snapshot.get("ration_buff_active", false)):
		var r_pct := int(round(float(snapshot.get("effective_ration_bonus", 0.5)) * 100.0))
		bonuses.append("Pain & Bière +%d %%" % r_pct)
	var tech_b := float(snapshot.get("tech_speed_bonus", 0.0))
	if tech_b > 0.0:
		bonuses.append("Chaussées +%d %%" % int(round(tech_b * 100.0)))
	if bonuses.is_empty():
		_insp_buff_label.text = "Bonus transport : aucun"
		_insp_buff_label.add_theme_color_override("font_color", Color(0.72, 0.67, 0.58))
	else:
		_insp_buff_label.text = "Bonus transport : %s" % " • ".join(bonuses)
		_insp_buff_label.add_theme_color_override("font_color", Color(0.99, 0.84, 0.34))

	if _insp_logistics_section != null and _insp_logistics_section.has_method("sync_building"):
		_insp_logistics_section.sync_building(_simulation, registry, b)

	_refresh_inspector_special_controls(b, registry)

	# Actions section: Cart toggle + Tier-2 workshop upgrade.
	var carts_unlocked := bool(snapshot.get("carts_unlocked", false))
	var show_cart := carts_unlocked and cap_w > 0
	var upg_check: Dictionary = snapshot.get("upgrade_check", {})
	var show_upgrade := bool(upg_check.get("has_upgrade", false))

	_insp_actions_section.visible = show_cart or show_upgrade
	if _insp_cart_btn != null:
		_insp_cart_btn.visible = show_cart
		if show_cart:
			var cart_cap := int(snapshot.get("cart_capacity", 4))
			if using_carts:
				_insp_cart_btn.text = "Traîneaux (%d/trajet) — Actifs" % cart_cap
				_insp_cart_btn.add_theme_stylebox_override("normal", _style_active)
				_insp_cart_btn.add_theme_color_override("font_color", KemetTheme.LAPIS_DARK)
			else:
				_insp_cart_btn.text = "Utiliser des traîneaux (%d/trajet)" % cart_cap
				_insp_cart_btn.add_theme_stylebox_override("normal", _style_normal)
				_insp_cart_btn.add_theme_color_override("font_color", Color(0.96, 0.91, 0.78))

	if _insp_upgrade_btn != null:
		_insp_upgrade_btn.visible = show_upgrade
		_insp_upgrade_cost_label.visible = show_upgrade
		if show_upgrade:
			var unlocked_upg := bool(upg_check.get("unlocked", false))
			var is_upg := bool(snapshot.get("is_upgrading", false))
			var can_upg := bool(upg_check.get("ok", false))
			var cost: Dictionary = upg_check.get("cost", {})
			var cost_text := "Coût   " + (_inspection_items(cost, true) if not cost.is_empty() else "Gratuit")
			if is_upg:
				_insp_upgrade_btn.text = "✕ Annuler l'amélioration"
				_insp_upgrade_btn.disabled = false
				_insp_upgrade_btn.tooltip_text = "Annule la demande d'amélioration et restitue au sol les matériaux déjà livrés."
				_insp_upgrade_btn.add_theme_stylebox_override("normal", _style_normal)
				_insp_upgrade_btn.add_theme_color_override("font_color", Color(0.98, 0.72, 0.56))
				var upg_funded := bool(snapshot.get("upgrade_funded", false))
				var target_nm := str(snapshot.get("upgrade_target_name_fr", "Niv. 2"))
				if upg_funded:
					var prog_pct := int(round(float(snapshot.get("upgrade_progress", 0.0)) * 100.0))
					_insp_upgrade_cost_label.text = "Travaux vers %s : %d %% (production suspendue)" % [target_nm, prog_pct]
					_insp_upgrade_cost_label.add_theme_color_override("default_color", Color(0.98, 0.84, 0.34))
				else:
					var lines: PackedStringArray = ["Approvisionnement vers %s (production active) :" % target_nm]
					var sup: Dictionary = snapshot.get("upgrade_supply", {})
					for k in sup:
						var iid := StringName(k)
						var st: Dictionary = sup[k]
						var delivered := _inspection_item(iid, "%d/%d" % [st["delivered"], st["required"]], int(st["missing"]) > 0)
						lines.append("%s · %d rés. · %d transit · %d manq." % [
							delivered, st["reserved"], st["in_transit"], st["missing"]
						])
					_insp_upgrade_cost_label.text = "\n".join(lines)
					_insp_upgrade_cost_label.add_theme_color_override("default_color", Color(0.56, 0.88, 0.96))
			elif not unlocked_upg:
				_insp_upgrade_btn.text = "🔒 Améliorer (Niv. 2)"
				_insp_upgrade_btn.disabled = true
				_insp_upgrade_btn.tooltip_text = str(upg_check.get("reason_fr", ""))
				_insp_upgrade_btn.add_theme_stylebox_override("disabled", _style_locked)
				_insp_upgrade_cost_label.text = str(upg_check.get("reason_fr", "")) + "\n" + cost_text
				_insp_upgrade_cost_label.add_theme_color_override("default_color", Color(0.88, 0.64, 0.34))
			elif can_upg:
				_insp_upgrade_btn.text = "⬆ Demander amélioration (Niv. 2)"
				_insp_upgrade_btn.disabled = false
				_insp_upgrade_btn.tooltip_text = "Lance l'approvisionnement physique des matériaux ; la production continue jusqu'au début des travaux."
				_insp_upgrade_btn.add_theme_stylebox_override("normal", _style_active)
				_insp_upgrade_btn.add_theme_color_override("font_color", KemetTheme.LAPIS_DARK)
				_insp_upgrade_cost_label.text = cost_text
				_insp_upgrade_cost_label.add_theme_color_override("default_color", Color(0.50, 0.90, 0.60))
			else:
				_insp_upgrade_btn.text = "⬆ Améliorer (Niv. 2)"
				_insp_upgrade_btn.disabled = true
				_insp_upgrade_btn.add_theme_stylebox_override("disabled", _style_locked)
				_insp_upgrade_cost_label.text = cost_text
				_insp_upgrade_cost_label.add_theme_color_override("default_color", KemetTheme.IVORY_LIGHT)

	if _insp_quick_hbox != null:
		var is_mon := b_data.category == BuildingData.Category.MONUMENT
		_insp_quick_hbox.visible = not is_mon
		if not is_mon:
			if _insp_relocate_btn != null:
				var rel_check := _simulation.can_relocate_building_start(b.id) if _simulation != null else {"ok": false, "reason_fr": ""}
				_insp_relocate_btn.disabled = not bool(rel_check["ok"])
				_insp_relocate_btn.tooltip_text = "Déplacer ce bâtiment vers un nouvel emplacement en conservant ses stocks et routes (M)." if bool(rel_check["ok"]) else str(rel_check["reason_fr"])
			var rec_dict := _simulation.get_building_dismantle_recovery(b) if _simulation != null else {}
			var refund_str := _simulation.format_cost_fr(rec_dict) if _simulation != null else ""
			_insp_delete_btn.tooltip_text = "Démanteler ce bâtiment (récupération physique au sol : %s)." % refund_str


func _layout_right_panels() -> void:
	const GAP := 8.0
	_monument_card.position = Vector2(_root_control.size.x - 12.0 - _monument_card.size.x, _top_bar_panel.get_rect().end.y + GAP)
	var below := _monument_card.get_rect().end.y + GAP
	_inspector_panel.offset_top = below
	var right := _monument_card.get_rect().end.x
	if _inspector_panel.visible:
		right = _inspector_panel.position.x - GAP
	var limit := clampf(_root_control.size.y - below - 164.0, 100.0, 242.0)
	var height := _notif_panel.get_combined_minimum_size().y + _notif_list_vbox.get_combined_minimum_size().y
	_notif_panel.size = Vector2(_monument_card.size.x, minf(height, limit))
	_notif_panel.position = Vector2(right - _notif_panel.size.x, below)


func _refresh_notifications_dropdown() -> void:
	if _notif_list_vbox == null or _simulation == null or _simulation.notifications == null:
		return
	for c in _notif_list_vbox.get_children():
		_notif_list_vbox.remove_child(c)
		c.queue_free()
	var items := _simulation.notifications.active
	if items.is_empty():
		var empty_l := Label.new()
		empty_l.text = "Aucune notification active."
		empty_l.add_theme_font_size_override("font_size", 11)
		empty_l.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS_MUTED)
		_notif_list_vbox.add_child(empty_l)
		return
	for n in items:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		var sev := int(n.get("severity", 0))
		var cnt := int(n.get("count", 1))
		var prefix := "⚠ " if sev >= 2 else ("◆ " if sev == 1 else "• ")
		var msg := "%s%s%s" % [prefix, str(n.get("message_fr", "")), (" (×%d)" % cnt) if cnt > 1 else ""]
		var lbl := Label.new()
		lbl.text = msg
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", Color(0.98, 0.56, 0.48) if sev >= 2 else (KemetTheme.GOLD_BRIGHT if sev == 1 else KemetTheme.IVORY_LIGHT))
		row.add_child(lbl)
		var wp: Vector2 = n.get("world_pos", Vector2.ZERO)
		if wp != Vector2.ZERO:
			var go_btn := Button.new()
			go_btn.text = "◎"
			go_btn.tooltip_text = "Recentrer la caméra"
			go_btn.focus_mode = Control.FOCUS_NONE
			go_btn.custom_minimum_size = Vector2(22, 22)
			var cap_wp := wp
			go_btn.pressed.connect(func() -> void:
				diagnostic_focus_requested.emit(-1, cap_wp)
				_notif_panel.visible = false
			)
			row.add_child(go_btn)
		var dis_btn := Button.new()
		dis_btn.text = "✕"
		dis_btn.focus_mode = Control.FOCUS_NONE
		dis_btn.custom_minimum_size = Vector2(22, 22)
		var cap_nid := int(n.get("id", 0))
		dis_btn.pressed.connect(func() -> void:
			_simulation.notifications.dismiss(cap_nid)
			_refresh_notifications_dropdown()
			refresh_economy_and_locks()
		)
		row.add_child(dis_btn)
		_notif_list_vbox.add_child(row)


func _refresh_inspector_special_controls(b: BuildingInstance, registry: DataRegistry) -> void:
	if _insp_special_vbox == null or _simulation == null or b == null or b.is_under_construction:
		if _insp_special_vbox != null:
			_insp_special_vbox.visible = false
		return
	for c in _insp_special_vbox.get_children():
		c.queue_free()

	var bid_type := b.data.id
	if bid_type == DataRegistry.BUILDING_RIVER_PORT and _simulation.river_logistics != null:
		_insp_special_vbox.visible = true
		var rl := _simulation.river_logistics
		var cur_bank := _simulation.get_bank_for_cell(b.origin)
		var dest_bank_name := SimulationEngine.get_bank_name_fr(1 - cur_bank)
		var cross_btn := Button.new()
		cross_btn.text = "Traverser le Nil → %s" % dest_bank_name
		cross_btn.tooltip_text = "Embarquer votre Architecte Royal vers la %s (ou appuyez sur E près du port)." % dest_bank_name
		cross_btn.focus_mode = Control.FOCUS_NONE
		cross_btn.add_theme_font_size_override("font_size", 11)
		cross_btn.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
		KemetTheme.bind_button_feel(cross_btn)
		var cap_port_id := b.id
		cross_btn.pressed.connect(func() -> void:
			nile_crossing_requested.emit(cap_port_id)
		)
		_insp_special_vbox.add_child(cross_btn)

		var hdr := Label.new()
		hdr.text = "Navigation fluviale — %s (%d livrés)" % [SimulationEngine.get_bank_name_fr(cur_bank), rl.total_cargo_shipped]
		hdr.add_theme_font_size_override("font_size", 11)
		hdr.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
		_insp_special_vbox.add_child(hdr)

		# Each unfinished site is independently addressable, including regional projects.
		for site_id in _simulation.buildings:
			var mon_b: BuildingInstance = _simulation.buildings[site_id]
			if mon_b.data.category != BuildingData.Category.MONUMENT or mon_b.is_monument_complete() or mon_b.is_under_construction or mon_b.is_paused:
				continue
			var target_id := mon_b.id
			var barge_btn := Button.new()
			barge_btn.text = "Convoi → %s (%d, %d) · %d max" % [mon_b.data.display_name, mon_b.origin.x, mon_b.origin.y, rl.monument_capacity(_simulation)]
			barge_btn.tooltip_text = "Expédier les matériaux manquants de cette étape depuis cette rive. Un convoi par port à la fois. Les livraisons en route sont déduites."
			barge_btn.focus_mode = Control.FOCUS_NONE
			barge_btn.add_theme_font_size_override("font_size", 10)
			KemetTheme.bind_button_feel(barge_btn)
			barge_btn.pressed.connect(func() -> void:
				var res := rl.dispatch_monument_barge(_simulation, cap_port_id, target_id)
				if bool(res.get("ok", false)):
					UiAudio.play(&"confirm")
					show_toast(str(res.get("message_fr", "")), 3.0)
				else:
					UiAudio.play(&"denied")
					show_toast(str(res.get("reason_fr", "")), 2.5)
				_refresh_inspector_special_controls(b, registry)
			)
			_insp_special_vbox.add_child(barge_btn)

		# Maritime Expeditions (Byblos, Punt, Kush)
		var active_ex: Dictionary = {}
		for ex in rl.maritime_expeditions:
			if int(ex["port_id"]) == b.id:
				active_ex = ex
				break
		if not active_ex.is_empty():
			var edef: Dictionary = RiverLogisticsSystem.MARITIME_EXPEDITIONS.get(active_ex["dest_id"], {})
			var ex_lbl := Label.new()
			ex_lbl.text = "%s en mer — retour dans %d s" % [str(edef.get("name_fr", "Expédition")), int(ceil(float(active_ex["remaining"])))]
			ex_lbl.add_theme_font_size_override("font_size", 10)
			ex_lbl.add_theme_color_override("font_color", KemetTheme.TURQUOISE)
			_insp_special_vbox.add_child(ex_lbl)
		else:
			var exp_row := HBoxContainer.new()
			exp_row.add_theme_constant_override("separation", 4)
			for did in [&"byblos", &"punt", &"kush"]:
				var edef: Dictionary = RiverLogisticsSystem.MARITIME_EXPEDITIONS[did]
				var ebtn := Button.new()
				ebtn.text = "Byblos" if did == &"byblos" else ("Pount" if did == &"punt" else "Koush")
				ebtn.tooltip_text = "%s (%d s)\nCoût : %s\nGain : %s (+%.0f prospérité)" % [
					str(edef["name_fr"]), int(rl.expedition_duration(_simulation, did)),
					_simulation.format_cost_fr(edef["cost"]),
					_simulation.format_cost_fr(edef["rewards"]),
					float(edef["prosperity"]),
				]
				ebtn.focus_mode = Control.FOCUS_NONE
				ebtn.add_theme_font_size_override("font_size", 10)
				ebtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				KemetTheme.bind_button_feel(ebtn)
				var cap_did: StringName = did
				ebtn.pressed.connect(func() -> void:
					var res := rl.launch_maritime_expedition(_simulation, cap_port_id, cap_did)
					if bool(res.get("ok", false)):
						UiAudio.play(&"confirm")
						show_toast(str(res.get("message_fr", "")), 3.0)
					else:
						UiAudio.play(&"denied")
						show_toast(str(res.get("reason_fr", "")), 2.5)
					_refresh_inspector_special_controls(b, registry)
				)
				exp_row.add_child(ebtn)
			_insp_special_vbox.add_child(exp_row)

		# Existing routes from/to this port
		var has_out_route := false
		for rid in rl.routes:
			var r: Dictionary = rl.routes[rid]
			var orig_id := int(r["origin_port_id"])
			var dst_id := int(r["dest_port_id"])
			if orig_id != b.id and dst_id != b.id:
				continue
			var rrow := HBoxContainer.new()
			rrow.add_theme_constant_override("separation", 4)
			var boat_cnt := 0
			for btid in rl.boats:
				if int(rl.boats[btid]["route_id"]) == int(rid):
					boat_cnt += 1
			var rlbl := Label.new()
			rlbl.text = "⛵ Ligne #%d : Port #%d → Port #%d (%d nav.)" % [int(rid), orig_id, dst_id, boat_cnt]
			rlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			rlbl.add_theme_font_size_override("font_size", 10)
			rlbl.add_theme_color_override("font_color", KemetTheme.TURQUOISE)
			rrow.add_child(rlbl)
			var del_r := Button.new()
			del_r.text = "✕"
			del_r.focus_mode = Control.FOCUS_NONE
			del_r.custom_minimum_size = Vector2(22, 22)
			var cap_rid := int(rid)
			del_r.pressed.connect(func() -> void:
				rl.remove_route(_simulation, cap_rid)
				_refresh_inspector_special_controls(b, registry)
			)
			rrow.add_child(del_r)
			_insp_special_vbox.add_child(rrow)

			if orig_id == b.id:
				has_out_route = true
				var b_hb := HBoxContainer.new()
				b_hb.add_theme_constant_override("separation", 4)
				for bkind in [&"skiff", &"cargo_boat", &"barge"]:
					var bdef: Dictionary = rl.BOAT_DEFS[bkind]
					var chk := rl.can_build_boat(_simulation, b.id, bkind, int(rid))
					var bbtn := Button.new()
					bbtn.icon = AssetLibrary.BOAT_SPRITES[bkind]
					bbtn.add_theme_constant_override("icon_max_width", 8)
					bbtn.text = "+ %s" % str(bdef["name_fr"]).split(" ")[0]
					bbtn.disabled = not bool(chk["ok"])
					bbtn.tooltip_text = "%s (cap. %d) — Coût : %s%s" % [
						str(bdef["name_fr"]),
						rl.boat_capacity(_simulation, bkind),
						_simulation.format_cost_fr(bdef["cost"]),
						"" if bool(chk["ok"]) else "\n" + str(chk["reason_fr"]),
					]
					bbtn.focus_mode = Control.FOCUS_NONE
					bbtn.add_theme_font_size_override("font_size", 10)
					var cap_bk: StringName = bkind
					bbtn.pressed.connect(func() -> void:
						if rl.build_boat(_simulation, b.id, cap_bk, cap_rid) > 0:
							show_toast("%s armé sur la ligne #%d !" % [str(bdef["name_fr"]), cap_rid], 2.2)
							_refresh_inspector_special_controls(b, registry)
					)
					b_hb.add_child(bbtn)
				_insp_special_vbox.add_child(b_hb)

		# Create new route to any other operational River Port
		var other_ports: Array[int] = []
		for other_id in _simulation.buildings:
			var ob: BuildingInstance = _simulation.buildings[other_id]
			if ob.id != b.id and ob.data.id == DataRegistry.BUILDING_RIVER_PORT and not ob.is_under_construction:
				other_ports.append(ob.id)
		if other_ports.is_empty():
			var h_no := Label.new()
			h_no.text = "Construisez un 2e Port fluvial sur le Nil pour ouvrir une ligne."
			h_no.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			h_no.add_theme_font_size_override("font_size", 10)
			h_no.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS_MUTED)
			_insp_special_vbox.add_child(h_no)
		elif not has_out_route:
			for op_id in other_ports:
				var mk_btn := Button.new()
				mk_btn.text = "+ Créer ligne fluviale → Port #%d" % op_id
				mk_btn.focus_mode = Control.FOCUS_NONE
				mk_btn.add_theme_font_size_override("font_size", 10)
				var cap_dst := op_id
				mk_btn.pressed.connect(func() -> void:
					var new_rid := rl.create_route(_simulation, b.id, cap_dst, [], 1)
					if new_rid > 0:
						show_toast("Ligne fluviale #%d créée vers Port #%d !" % [new_rid, cap_dst], 2.2)
						_refresh_inspector_special_controls(b, registry)
				)
				_insp_special_vbox.add_child(mk_btn)

	elif bid_type == DataRegistry.BUILDING_SHIPYARD and _simulation.river_logistics != null:
		_insp_special_vbox.visible = true
		var rl := _simulation.river_logistics
		var hdr := Label.new()
		hdr.text = "Armement naval (%d navires actifs)" % rl.boats.size()
		hdr.add_theme_font_size_override("font_size", 11)
		hdr.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
		_insp_special_vbox.add_child(hdr)
		if rl.routes.is_empty():
			var h_no := Label.new()
			h_no.text = "Créez d'abord une ligne fluviale depuis un Port fluvial."
			h_no.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			h_no.add_theme_font_size_override("font_size", 10)
			h_no.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS_MUTED)
			_insp_special_vbox.add_child(h_no)
		else:
			var first_rid: int = int(rl.routes.keys()[0])
			var b_hb := HBoxContainer.new()
			b_hb.add_theme_constant_override("separation", 4)
			for bkind in [&"skiff", &"cargo_boat", &"barge"]:
				var bdef: Dictionary = rl.BOAT_DEFS[bkind]
				var chk := rl.can_build_boat(_simulation, b.id, bkind, first_rid)
				var bbtn := Button.new()
				bbtn.icon = AssetLibrary.BOAT_SPRITES[bkind]
				bbtn.add_theme_constant_override("icon_max_width", 8)
				bbtn.text = "+ %s" % str(bdef["name_fr"]).split(" ")[0]
				bbtn.disabled = not bool(chk["ok"])
				bbtn.tooltip_text = "%s (cap. %d) — Coût : %s" % [str(bdef["name_fr"]), rl.boat_capacity(_simulation, bkind), _simulation.format_cost_fr(bdef["cost"])]
				bbtn.focus_mode = Control.FOCUS_NONE
				bbtn.add_theme_font_size_override("font_size", 10)
				var cap_bk: StringName = bkind
				bbtn.pressed.connect(func() -> void:
					if rl.build_boat(_simulation, b.id, cap_bk, first_rid) > 0:
						show_toast("%s construit et affecté à la ligne #%d !" % [str(bdef["name_fr"]), first_rid], 2.2)
						_refresh_inspector_special_controls(b, registry)
				)
				b_hb.add_child(bbtn)
			_insp_special_vbox.add_child(b_hb)

	elif bid_type == DataRegistry.BUILDING_TRADING_POST and _simulation.trade != null:
		_insp_special_vbox.visible = true
		var tr := _simulation.trade
		var hdr := Label.new()
		hdr.text = "Contrats commerciaux (%d échanges)" % tr.total_exchanges
		hdr.add_theme_font_size_override("font_size", 11)
		hdr.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
		_insp_special_vbox.add_child(hdr)
		for cid in tr.contracts:
			var c: Dictionary = tr.contracts[cid]
			if int(c["post_id"]) != b.id:
				continue
			var off: Dictionary = tr.TRADE_OFFERS.get(c["offer_id"], {})
			if off.is_empty():
				continue
			var crow := HBoxContainer.new()
			crow.add_theme_constant_override("separation", 4)
			var clbl := Label.new()
			clbl.text = "🐪 %s : %d %s → %d %s" % [
				str(off["partner_fr"]),
				int(off["export_qty"]),
				registry.get_item_display_name(off["export_item"]),
				_simulation.kingdom_focus.trade_quantity(int(off["import_qty"])),
				registry.get_item_display_name(off["import_item"]),
			]
			clbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			clbl.add_theme_font_size_override("font_size", 10)
			clbl.add_theme_color_override("font_color", KemetTheme.TURQUOISE)
			crow.add_child(clbl)
			var del_c := Button.new()
			del_c.text = "✕"
			del_c.focus_mode = Control.FOCUS_NONE
			del_c.custom_minimum_size = Vector2(22, 22)
			var cap_cid := int(cid)
			del_c.pressed.connect(func() -> void:
				tr.remove_contract(_simulation, cap_cid)
				_refresh_inspector_special_controls(b, registry)
			)
			crow.add_child(del_c)
			_insp_special_vbox.add_child(crow)
		var open_tr_btn := Button.new()
		open_tr_btn.text = "+ Gérer les offres (Commandes & Commerce)"
		open_tr_btn.focus_mode = Control.FOCUS_NONE
		open_tr_btn.add_theme_font_size_override("font_size", 10)
		open_tr_btn.pressed.connect(func() -> void:
			set_economy_open(true)
			if _economy_panel != null and _economy_panel.has_method("set_active_tab"):
				_economy_panel.set_active_tab(4)
		)
		_insp_special_vbox.add_child(open_tr_btn)
	else:
		_insp_special_vbox.visible = false


func _inspection_line(color: Color, font_size: int) -> RichTextLabel:
	var line := RichTextLabel.new()
	line.bbcode_enabled = true
	line.hint_underlined = false
	line.fit_content = true
	line.scroll_active = false
	line.mouse_filter = Control.MOUSE_FILTER_PASS
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_theme_color_override("default_color", color)
	line.add_theme_font_size_override("normal_font_size", font_size)
	line.add_theme_constant_override("line_separation", 2)
	return line


func _inspection_item(id: StringName, amount: String, shortage := false) -> String:
	var icon := AssetLibrary.get_resource_icon(id)
	var name_fr := _registry.get_item_display_name(id)
	var value := "[color=#ff9184]%s[/color]" % amount if shortage else amount
	if icon == null:
		return "%s %s" % [value, name_fr]
	return "[hint=\"%s\"]%s [img=22x22]%s[/img][/hint]" % [name_fr, value, icon.resource_path]


func _inspection_items(items: Dictionary, check_stock := false) -> String:
	var parts := PackedStringArray()
	for id in items:
		var qty := int(items[id])
		var missing := check_stock and _simulation != null and _simulation.get_global_stock(id) < qty
		parts.append(_inspection_item(id, str(qty), missing))
	return "   ".join(parts)


func _update_warehouse_grid(b: BuildingInstance, ids: Array) -> void:
	_warehouse_grid.visible = not ids.is_empty()
	if ids.is_empty():
		return
	var capacity := b.get_effective_storage_capacity()
	# Reuse cells and pad the last row so even one item occupies one third.
	var count := ceili(ids.size() / 3.0) * 3
	while _warehouse_grid.get_child_count() < count:
		var cell := _inspection_line(KemetTheme.IVORY_LIGHT, 12)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_warehouse_grid.add_child(cell)
	for i in _warehouse_grid.get_child_count():
		var cell := _warehouse_grid.get_child(i) as RichTextLabel
		cell.visible = i < count
		if i >= ids.size():
			cell.text = ""
			continue
		var amount := "%d/%d" % [b.get_input_count(ids[i]), capacity]
		var content := "[right]%s[/right]" % _inspection_item(ids[i], amount)
		if cell.text != content:
			cell.text = content


func _inspection_stock(b: BuildingInstance, ids: Array, capacity: int, output := false) -> String:
	var parts := PackedStringArray()
	for id in ids:
		var qty := b.get_output_count(id) if output else b.get_input_count(id)
		parts.append(_inspection_item(id, "%d/%d" % [qty, capacity]))
	return "    ".join(parts)


func show_toast(message_fr: String, duration: float = 4.8) -> void:
	if _milestone_panel == null:
		return
	_milestone_label.text = message_fr
	KemetTheme.animate_show(_milestone_panel, 0.16)
	# Ensure every toast remains comfortably readable based on its text length
	# (the last 0.8s is a fade-out, so short legacy durations like 2.0s vanished too fast).
	var reading_duration := 3.4 + clampf(float(message_fr.length()) * 0.045, 0.8, 5.0)
	_milestone_timer = maxf(duration, reading_duration)


func show_tier_milestone(tier: int, tier_name_fr: String) -> void:
	show_royal_monument_banner("Palier %d — %s" % [tier, tier_name_fr], "Gloire à votre royaume !")


func show_pharaoh_edict(edict: Dictionary) -> void:
	if edict.is_empty():
		if _edict_panel != null:
			_edict_panel.visible = false
		return
	if _edict_panel == null:
		_edict_panel = PanelContainer.new()
		_edict_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_edict_panel.offset_left = -210.0
		_edict_panel.offset_right = 210.0
		_edict_panel.offset_top = 62.0
		_edict_panel.offset_bottom = 216.0
		_edict_panel.add_theme_stylebox_override("panel", KemetTheme.make_box(Color(0.055, 0.135, 0.220, 0.96), KemetTheme.GOLD_BRIGHT, 10, 2, 14, 10, 8, Vector2(0, 4)))
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 6)
		_edict_panel.add_child(vb)

		var k_lbl := Label.new()
		k_lbl.text = "ÉDIT ROYAL DU PHARAON"
		k_lbl.add_theme_font_size_override("font_size", 10)
		k_lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
		vb.add_child(k_lbl)

		_edict_title_lbl = Label.new()
		_edict_title_lbl.add_theme_font_override("font", KemetTheme.get_title_font())
		_edict_title_lbl.add_theme_font_size_override("font_size", 15)
		_edict_title_lbl.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT)
		vb.add_child(_edict_title_lbl)

		_edict_body_lbl = Label.new()
		_edict_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_edict_body_lbl.add_theme_font_size_override("font_size", 11)
		_edict_body_lbl.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS)
		vb.add_child(_edict_body_lbl)

		_edict_btn_a = Button.new()
		_edict_btn_a.focus_mode = Control.FOCUS_NONE
		_edict_btn_a.add_theme_font_size_override("font_size", 11)
		KemetTheme.bind_button_feel(_edict_btn_a)
		_edict_btn_a.pressed.connect(func() -> void:
			_resolve_active_edict(true)
		)
		vb.add_child(_edict_btn_a)

		_edict_btn_b = Button.new()
		_edict_btn_b.focus_mode = Control.FOCUS_NONE
		_edict_btn_b.add_theme_font_size_override("font_size", 11)
		KemetTheme.bind_button_feel(_edict_btn_b)
		_edict_btn_b.pressed.connect(func() -> void:
			_resolve_active_edict(false)
		)
		vb.add_child(_edict_btn_b)
		add_child(_edict_panel)

	_edict_title_lbl.text = str(edict.get("title_fr", "Décision royale"))
	_edict_body_lbl.text = str(edict.get("body_fr", ""))
	_edict_btn_a.text = str(edict.get("opt_a_label", "Option A"))
	_edict_btn_b.text = str(edict.get("opt_b_label", "Option B"))
	KemetTheme.animate_show(_edict_panel, 0.18)


func _resolve_active_edict(choose_a: bool) -> void:
	if _simulation == null or _simulation.edicts == null:
		return
	var res := _simulation.edicts.resolve_edict(_simulation, choose_a)
	if _edict_panel != null:
		_edict_panel.visible = false
	if bool(res.get("ok", false)):
		UiAudio.play(&"confirm")
		show_toast(str(res.get("message_fr", "")), 3.6)
		refresh_economy_and_locks()


func show_royal_monument_banner(title_fr: String, subtitle_fr: String = "", duration: float = 5.2) -> void:
	if _royal_banner_root == null:
		show_toast(title_fr, duration)
		return
	_royal_banner_title.text = title_fr
	_royal_banner_subtitle.text = subtitle_fr
	_royal_banner_subtitle.visible = not subtitle_fr.is_empty()
	_royal_banner_root.visible = true
	_royal_banner_root.modulate.a = 0.0
	_royal_banner_root.offset_top = 48.0
	_royal_banner_timer = duration
	var tw := KemetTheme.motion(_royal_banner_root, &"_arrival")
	tw.set_parallel(true)
	tw.set_trans(Tween.TRANS_CUBIC)
	tw.set_ease(Tween.EASE_OUT)
	tw.tween_property(_royal_banner_root, "offset_top", 66.0, 0.35)
	tw.tween_property(_royal_banner_root, "modulate:a", 1.0, 0.30)


func _init_styles() -> void:
	_style_normal = KemetTheme.hud_box("lapis", 10, 6)
	_style_hover = KemetTheme.hud_box("bright", 10, 6)
	_style_erase_active = KemetTheme.hud_box("clay", 10, 6)
	_style_locked = KemetTheme.make_box(Color(0.11, 0.16, 0.21, 0.78), Color(0.32, 0.36, 0.40, 0.65), 8, 1, 10, 6, 0)
	_style_active = KemetTheme.hud_box("gold", 10, 6)


func _reserve_top_button_width(button: Button, sample: String) -> void:
	var original := button.text
	button.text = sample
	button.custom_minimum_size.x = ceilf(button.get_combined_minimum_size().x)
	button.text = original


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = KemetTheme.get_theme()
	add_child(root)
	_root_control = root
	root.resized.connect(func() -> void:
		_queue_bottom_layout()
		if _simulation != null:
			refresh_economy_and_locks()
	)

	# ==========================================================================
	# 1. FULL-WIDTH TOP LAPIS-LAZULI BAR (KEMET | Resources | Workers | Speed)
	# ==========================================================================
	_top_bar_panel = PanelContainer.new()
	_top_bar_panel.theme_type_variation = &"LapisBar"
	_top_bar_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top_bar_panel.offset_left = 12
	_top_bar_panel.offset_right = -12
	_top_bar_panel.offset_top = 8
	_top_bar_panel.offset_bottom = 54
	root.add_child(_top_bar_panel)

	var top_hbox := HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 6)
	top_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_top_bar_panel.add_child(top_hbox)

	var brand := preload("res://scripts/ui/menu_art.gd").logo(30)
	brand.custom_minimum_size.x = 84
	top_hbox.add_child(brand)

	_add_dock_separator(top_hbox)

	_global_stock_clip = Control.new()
	_global_stock_clip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_global_stock_clip.custom_minimum_size = Vector2(60, 28)
	_global_stock_clip.clip_contents = true
	top_hbox.add_child(_global_stock_clip)

	_global_stock_hbox = HBoxContainer.new()
	_global_stock_hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	_global_stock_hbox.add_theme_constant_override("separation", 12)
	_global_stock_clip.add_child(_global_stock_hbox)
	KemetTheme.style_hud_icon(_stock_chest, preload("res://assets/ui/hud_controls/chest.svg"))
	_stock_chest.custom_minimum_size = Vector2(32, 32)
	_stock_chest.pressed.connect(func() -> void: set_resources_open(true))
	_global_stock_hbox.add_child(_stock_chest)
	_global_stock_clip.resized.connect(_refresh_stock_strip, CONNECT_DEFERRED)
	_add_dock_separator(top_hbox)

	_economy_toggle_btn = Button.new()
	_economy_toggle_btn.text = "Empire"
	_economy_toggle_btn.tooltip_text = "Gestion de l'Empire : stocks, économie, citoyens, prospérité, calques & merveilles (G)"
	_economy_toggle_btn.focus_mode = Control.FOCUS_NONE
	_economy_toggle_btn.add_theme_font_size_override("font_size", 12)
	KemetTheme.bind_button_feel(_economy_toggle_btn)
	_economy_toggle_btn.pressed.connect(func() -> void:
		set_economy_open(not is_economy_open())
	)
	top_hbox.add_child(_economy_toggle_btn)

	_research_toggle_btn = Button.new()
	_research_toggle_btn.text = "Recherche"
	_research_toggle_btn.tooltip_text = "Ouvrir l'arbre de recherche — Maison de Vie (R)"
	_research_toggle_btn.focus_mode = Control.FOCUS_NONE
	_research_toggle_btn.add_theme_font_size_override("font_size", 12)
	KemetTheme.bind_button_feel(_research_toggle_btn)
	_research_toggle_btn.pressed.connect(func() -> void:
		set_research_open(not is_research_open())
	)
	top_hbox.add_child(_research_toggle_btn)


	_notif_bell_btn = Button.new()
	_notif_bell_btn.text = ""
	_notif_bell_btn.icon = _ui_icon(NOTIF_BELL_ICON, 22)
	_notif_bell_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notif_bell_btn.custom_minimum_size = Vector2(38, 30)
	_notif_bell_btn.tooltip_text = "Centre de notifications hiérarchisées"
	_notif_bell_btn.focus_mode = Control.FOCUS_NONE
	_notif_bell_btn.add_theme_font_size_override("font_size", 12)
	KemetTheme.bind_button_feel(_notif_bell_btn)
	_notif_bell_btn.pressed.connect(func() -> void:
		if _notif_panel != null:
			_notif_panel.visible = not _notif_panel.visible
			if _notif_panel.visible:
				KemetTheme.animate_show(_notif_panel, 0.15)
				_refresh_notifications_dropdown()
	)
	top_hbox.add_child(_notif_bell_btn)
	_add_dock_separator(top_hbox)

	_pop_btn = Button.new()
	_pop_btn.icon = preload("res://assets/ui/hud_controls/workforce.svg")
	_pop_btn.text = "0 / 10"
	_pop_btn.add_theme_font_size_override("font_size", 13)
	KemetTheme.bind_button_feel(_pop_btn)
	_pop_btn.pressed.connect(func() -> void:
		set_active_tool(DataRegistry.BUILDING_WORKER_HUT)
		tool_selected.emit(DataRegistry.BUILDING_WORKER_HUT)
	)
	top_hbox.add_child(_pop_btn)

	_satisfaction_btn = Button.new()
	_satisfaction_btn.text = "0 %"
	var init_mood_tex := AssetLibrary.get_ui_icon(&"mood_neutral")
	if init_mood_tex != null:
		_satisfaction_btn.icon = _ui_icon(init_mood_tex, 20)
	_satisfaction_btn.tooltip_text = "Moral & satisfaction des citoyens — Cliquez pour ouvrir l'onglet Citoyens."
	_satisfaction_btn.focus_mode = Control.FOCUS_NONE
	_satisfaction_btn.add_theme_font_size_override("font_size", 12)
	KemetTheme.bind_button_feel(_satisfaction_btn)
	_satisfaction_btn.pressed.connect(func() -> void:
		set_economy_open(true)
		if _economy_panel != null and _economy_panel.has_method("set_active_tab"):
			_economy_panel.set_active_tab(5)
	)
	top_hbox.add_child(_satisfaction_btn)
	_add_dock_separator(top_hbox)

	var speeds := HBoxContainer.new()
	speeds.add_theme_constant_override("separation", 4)
	top_hbox.add_child(speeds)
	for pair in [[0.0, ""], [1.0, "×1"], [2.0, "×2"], [3.0, "×3"]]:
		var speed: float = pair[0]
		var button := Button.new()
		button.text = pair[1]
		button.custom_minimum_size = Vector2(32, 32)
		if speed == 0.0:
			button.icon = _ui_icon(preload("res://assets/ui/hud_controls/pause.svg"), 14)
			button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.theme_type_variation = &"SpeedBtn"
		button.tooltip_text = "Vitesse %s (%d)" % [button.text, int(speed)]
		button.add_theme_font_size_override("font_size", 13)
		KemetTheme.bind_button_feel(button)
		button.pressed.connect(func() -> void: speed_selected.emit(speed))
		speeds.add_child(button)
		_speed_buttons[speed] = button

	_menu_btn = Button.new()
	KemetTheme.style_hud_icon(_menu_btn, preload("res://assets/ui/hud_controls/gear.svg"))
	_menu_btn.tooltip_text = "Menu (Échap) et aide (F1)"
	_menu_btn.custom_minimum_size = Vector2(34, 32)
	_menu_btn.pressed.connect(func() -> void:
		pause_menu_requested.emit()
	)
	top_hbox.add_child(_menu_btn)
	for control: Control in [_economy_toggle_btn, _research_toggle_btn, _notif_bell_btn, _pop_btn, _satisfaction_btn, speeds]:
		control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		control.custom_minimum_size.y = 32
	_reserve_top_button_width(_research_toggle_btn, "Recherche (88)")
	_reserve_top_button_width(_notif_bell_btn, "88")
	_reserve_top_button_width(_pop_btn, "888 / 888")
	_reserve_top_button_width(_satisfaction_btn, "100 %")

	# ==========================================================================
	# 2. TOP-LEFT: COMPACT ALERTS + PLAYER POCKET + AUTO-RESEARCH STATUS
	# ==========================================================================
	var left_stack := VBoxContainer.new()
	left_stack.set_anchors_preset(Control.PRESET_TOP_LEFT)
	left_stack.offset_left = 12
	left_stack.offset_top = 62
	left_stack.add_theme_constant_override("separation", 3)
	left_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(left_stack)
	left_stack.resized.connect(_queue_bottom_layout)

	_alert_grid = GridContainer.new()
	_alert_grid.columns = 2
	_alert_grid.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_alert_grid.visible = false
	_alert_grid.add_theme_constant_override("h_separation", 6)
	_alert_grid.add_theme_constant_override("v_separation", 4)
	left_stack.add_child(_alert_grid)

	_ration_buff_panel = PanelContainer.new()
	_ration_buff_panel.visible = false
	_ration_buff_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_ration_buff_panel.add_theme_stylebox_override("panel", KemetTheme.make_box(KemetTheme.TURQUOISE_DEEP, KemetTheme.GOLD_BRIGHT, 8, 1, 10, 3, 0))
	left_stack.add_child(_ration_buff_panel)

	_ration_buff_label = Label.new()
	_ration_buff_label.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT)
	_ration_buff_label.add_theme_font_size_override("font_size", 11)
	_ration_buff_panel.add_child(_ration_buff_label)

	_ind_milestone_panel = PanelContainer.new()
	_ind_milestone_panel.visible = false
	_ind_milestone_panel.add_theme_stylebox_override("panel", KemetTheme.hud_box("panel", 12, 8))
	_ind_milestone_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left_stack.add_child(_ind_milestone_panel)
	var ms_hb := HBoxContainer.new()
	ms_hb.add_theme_constant_override("separation", 6)
	var guide_box := VBoxContainer.new()
	guide_box.custom_minimum_size.x = 324
	guide_box.add_theme_constant_override("separation", 6)
	_ind_milestone_panel.add_child(guide_box)
	guide_box.add_child(ms_hb)
	_add_tracker_image(ms_hb, _guide_thumb)
	var guide_titles := VBoxContainer.new()
	guide_titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	guide_titles.add_theme_constant_override("separation", 1)
	ms_hb.add_child(guide_titles)
	_ind_milestone_label = Label.new()
	_style_tracker_title(_ind_milestone_label)
	guide_titles.add_child(_ind_milestone_label)
	guide_titles.add_child(_guide_progress)
	var ms_toggle := Button.new()
	ms_toggle.name = "GuideToggle"
	KemetTheme.style_hud_icon(ms_toggle, KemetTheme.FOLD_ICON)
	ms_toggle.tooltip_text = "Replier le guide de progression"
	ms_toggle.pressed.connect(func() -> void:
		_ind_milestone_collapsed = not _ind_milestone_collapsed
		ms_toggle.icon = KemetTheme.UNFOLD_ICON if _ind_milestone_collapsed else KemetTheme.FOLD_ICON
		ms_toggle.tooltip_text = "Déplier le guide" if _ind_milestone_collapsed else "Replier le guide"
		_guide_fold.set_expanded(not _ind_milestone_collapsed)
	)
	ms_hb.add_child(ms_toggle)
	guide_box.add_child(_guide_bar)
	guide_box.add_child(_guide_fold)
	_guide_fold.attach(_guide_body)
	_guide_body.add_theme_constant_override("separation", 5)
	KemetTheme.style_tracker_bar(_guide_bar)
	_guide_bar.max_value = 1.0
	_guide_bar.step = 0.001
	_guide_body.add_child(_guide_recipe)
	_guide_body.add_child(_guide_detail)
	for line in [_guide_progress, _guide_recipe, _guide_detail]:
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.add_theme_font_size_override("font_size", 13)
		line.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT)
	_guide_progress.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	_guide_progress.add_theme_font_size_override("font_size", 12)
	_guide_action.theme_type_variation = &"GoldAction"
	_guide_action.add_theme_font_size_override("font_size", 12)
	_guide_action.focus_mode = Control.FOCUS_NONE
	_guide_action.pressed.connect(_on_guide_action)
	_guide_body.add_child(_guide_action)

	# Floating Notification Center dropdown (top-right below top bar)
	_notif_panel = PanelContainer.new()
	_notif_panel.visible = false
	_notif_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_notif_panel.add_theme_stylebox_override("panel", KemetTheme.hud_box("panel", 10, 8))
	root.add_child(_notif_panel)
	var np_vb := VBoxContainer.new()
	np_vb.add_theme_constant_override("separation", 4)
	_notif_panel.add_child(np_vb)
	var np_hdr := Label.new()
	np_hdr.text = "Notifications du Royaume"
	np_hdr.add_theme_font_size_override("font_size", 12)
	np_hdr.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	np_vb.add_child(np_hdr)
	var np_scroll := ScrollContainer.new()
	np_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	np_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	np_vb.add_child(np_scroll)
	_notif_list_vbox = VBoxContainer.new()
	_notif_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_notif_list_vbox.add_theme_constant_override("separation", 4)
	np_scroll.add_child(_notif_list_vbox)
	_notif_list_vbox.minimum_size_changed.connect(_layout_right_panels, CONNECT_DEFERRED)

	# Keep the satchel anchored independently of the size of its contents.
	_pocket_panel = PanelContainer.new()
	_pocket_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_pocket_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_pocket_panel)

	_pocket_toggle_btn = Button.new()
	_pocket_toggle_btn.text = ""
	_pocket_toggle_btn.focus_mode = Control.FOCUS_NONE
	_pocket_toggle_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_pocket_toggle_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_pocket_toggle_btn.custom_minimum_size = Vector2(108, 38)
	_pocket_toggle_btn.tooltip_text = "Ouvrir la sacoche royale"
	var pt_norm := KemetTheme.make_box(KemetTheme.LAPIS_DARK, KemetTheme.GOLD_BASE, 19, 1, 0, 0, 3)
	var pt_hov := KemetTheme.make_box(KemetTheme.LAPIS_LIGHT, KemetTheme.GOLD_BRIGHT, 19, 1, 0, 0, 3)
	_pocket_toggle_btn.add_theme_stylebox_override("normal", pt_norm)
	_pocket_toggle_btn.add_theme_stylebox_override("hover", pt_hov)
	_pocket_toggle_btn.add_theme_stylebox_override("pressed", pt_hov)
	KemetTheme.bind_button_feel(_pocket_toggle_btn)
	_pocket_toggle_btn.pressed.connect(func() -> void:
		if _pocket_popover == null:
			return
		_pocket_popover.visible = not _pocket_popover.visible
		if _pocket_popover.visible:
			KemetTheme.animate_show(_pocket_popover, 0.14)
	)
	_pocket_panel.add_child(_pocket_toggle_btn)

	var pocket_hdr := HBoxContainer.new()
	pocket_hdr.set_anchors_preset(Control.PRESET_FULL_RECT)
	pocket_hdr.offset_left = 3
	pocket_hdr.offset_right = -12
	pocket_hdr.add_theme_constant_override("separation", 6)
	pocket_hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pocket_toggle_btn.add_child(pocket_hdr)
	var medallion := PanelContainer.new()
	medallion.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	medallion.mouse_filter = Control.MOUSE_FILTER_IGNORE
	medallion.add_theme_stylebox_override("panel", KemetTheme.make_box(KemetTheme.LAPIS_BASE, KemetTheme.GOLD_DIM, 16, 1, 1, 1, 0))
	pocket_hdr.add_child(medallion)
	var pocket_ic := TextureRect.new()
	pocket_ic.texture = _ui_icon(ICON_POCKET_SATCHEL, 30)
	pocket_ic.custom_minimum_size = Vector2(30, 30)
	pocket_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	medallion.add_child(pocket_ic)
	var load_box := VBoxContainer.new()
	load_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	load_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	load_box.add_theme_constant_override("separation", 2)
	load_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pocket_hdr.add_child(load_box)
	_pocket_capacity_label = Label.new()
	_pocket_capacity_label.text = "0 / 30"
	_pocket_capacity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pocket_capacity_label.add_theme_font_size_override("font_size", 12)
	_pocket_capacity_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	load_box.add_child(_pocket_capacity_label)
	KemetTheme.style_tracker_bar(_pocket_gauge)
	_pocket_gauge.custom_minimum_size.y = 5
	_pocket_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	load_box.add_child(_pocket_gauge)

	_pocket_popover = PanelContainer.new()
	_pocket_popover.visible = false
	_pocket_popover.custom_minimum_size = Vector2(252, 0)
	_pocket_popover.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var pop_sb := StyleBoxFlat.new()
	pop_sb.bg_color = Color(0.038, 0.098, 0.168, 0.97)
	pop_sb.border_color = KemetTheme.GOLD_DIM
	pop_sb.set_border_width_all(1)
	pop_sb.border_width_left = 3
	pop_sb.set_corner_radius_all(10)
	pop_sb.content_margin_left = 10
	pop_sb.content_margin_right = 10
	pop_sb.content_margin_top = 8
	pop_sb.content_margin_bottom = 8
	pop_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.42)
	pop_sb.shadow_size = 8
	pop_sb.shadow_offset = Vector2(0, 4)
	_pocket_popover.add_theme_stylebox_override("panel", pop_sb)
	root.add_child(_pocket_popover)
	_pocket_popover.minimum_size_changed.connect(_queue_bottom_layout)
	_pocket_popover.visibility_changed.connect(_queue_bottom_layout)

	var pop_v := VBoxContainer.new()
	pop_v.add_theme_constant_override("separation", 6)
	_pocket_popover.add_child(pop_v)

	var pop_hdr := HBoxContainer.new()
	pop_hdr.add_theme_constant_override("separation", 6)
	pop_v.add_child(pop_hdr)
	var pop_ic := TextureRect.new()
	pop_ic.texture = ICON_POCKET_SATCHEL
	pop_ic.custom_minimum_size = Vector2(20, 20)
	pop_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pop_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pop_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pop_hdr.add_child(pop_ic)
	var pop_title := Label.new()
	pop_title.text = "Sacoche royale"
	pop_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pop_title.add_theme_font_size_override("font_size", 12)
	pop_title.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	pop_hdr.add_child(pop_title)
	_pocket_pop_cap_lbl = Label.new()
	_pocket_pop_cap_lbl.text = "0 / 30"
	_pocket_pop_cap_lbl.add_theme_font_size_override("font_size", 11)
	_pocket_pop_cap_lbl.add_theme_color_override("font_color", KemetTheme.TURQUOISE)
	pop_hdr.add_child(_pocket_pop_cap_lbl)
	var pop_close := Button.new()
	KemetTheme.style_hud_icon(pop_close, preload("res://assets/ui/hud_controls/close.svg"))
	pop_close.tooltip_text = "Fermer la sacoche"
	pop_close.pressed.connect(func() -> void: _pocket_popover.visible = false)
	pop_hdr.add_child(pop_close)

	_pocket_pop_bar = ProgressBar.new()
	_pocket_pop_bar.min_value = 0.0
	_pocket_pop_bar.max_value = 30.0
	_pocket_pop_bar.value = 0.0
	_pocket_pop_bar.show_percentage = false
	_pocket_pop_bar.custom_minimum_size = Vector2(0, 5)
	var ppb_bg := StyleBoxFlat.new()
	ppb_bg.bg_color = Color(0.02, 0.06, 0.11, 0.96)
	ppb_bg.set_corner_radius_all(3)
	var ppb_fill := StyleBoxFlat.new()
	ppb_fill.bg_color = KemetTheme.GOLD_BRIGHT
	ppb_fill.set_corner_radius_all(3)
	_pocket_pop_bar.add_theme_stylebox_override("background", ppb_bg)
	_pocket_pop_bar.add_theme_stylebox_override("fill", ppb_fill)
	pop_v.add_child(_pocket_pop_bar)

	var pop_div := ColorRect.new()
	pop_div.custom_minimum_size = Vector2(0, 1)
	pop_div.color = Color(KemetTheme.GOLD_BASE.r, KemetTheme.GOLD_BASE.g, KemetTheme.GOLD_BASE.b, 0.28)
	pop_v.add_child(pop_div)

	_pocket_pop_scroll = ScrollContainer.new()
	_pocket_pop_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_pocket_pop_scroll.custom_minimum_size = Vector2(0, 42)
	_pocket_pop_scroll.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	pop_v.add_child(_pocket_pop_scroll)

	_pocket_items_vbox = VBoxContainer.new()
	_pocket_items_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pocket_items_vbox.add_theme_constant_override("separation", 4)
	_pocket_pop_scroll.add_child(_pocket_items_vbox)

	var pop_hint := Label.new()
	pop_hint.text = "Touche E près d'un bâtiment pour transférer"
	pop_hint.add_theme_font_size_override("font_size", 10)
	pop_hint.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS_MUTED)
	pop_v.add_child(pop_hint)

	_active_research_btn = Button.new()
	_active_research_btn.visible = false
	_active_research_btn.text = ""
	_active_research_btn.focus_mode = Control.FOCUS_NONE
	_active_research_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_active_research_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_active_research_btn.custom_minimum_size = Vector2(236, 44)
	_active_research_btn.tooltip_text = "Recherche en cours. Cliquez pour ouvrir l'Arbre des Savoirs (R)."
	var ar_st := StyleBoxFlat.new()
	ar_st.bg_color = Color(0.042, 0.112, 0.185, 0.94)
	ar_st.border_color = Color(KemetTheme.TURQUOISE.r, KemetTheme.TURQUOISE.g, KemetTheme.TURQUOISE.b, 0.78)
	ar_st.set_border_width_all(1)
	ar_st.border_width_left = 3
	ar_st.set_corner_radius_all(8)
	ar_st.shadow_color = Color(0.0, 0.0, 0.0, 0.30)
	ar_st.shadow_size = 5
	ar_st.shadow_offset = Vector2(0, 2)
	var ar_hov := ar_st.duplicate() as StyleBoxFlat
	ar_hov.bg_color = Color(0.068, 0.165, 0.255, 0.97)
	ar_hov.border_color = KemetTheme.GOLD_BRIGHT
	_active_research_btn.add_theme_stylebox_override("normal", ar_st)
	_active_research_btn.add_theme_stylebox_override("hover", ar_hov)
	_active_research_btn.add_theme_stylebox_override("pressed", ar_hov)
	KemetTheme.bind_button_feel(_active_research_btn)
	_active_research_btn.pressed.connect(func() -> void:
		set_research_open(true)
		if _simulation != null and _simulation.active_research_id != &"" and _research_panel != null:
			_research_panel.call_deferred("scroll_to_tech", _simulation.active_research_id, true)
	)
	var ar_hbox := HBoxContainer.new()
	ar_hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	ar_hbox.offset_left = 8
	ar_hbox.offset_right = -9
	ar_hbox.offset_top = 5
	ar_hbox.offset_bottom = -5
	ar_hbox.add_theme_constant_override("separation", 8)
	ar_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_active_research_btn.add_child(ar_hbox)

	var ar_ic_frame := PanelContainer.new()
	ar_ic_frame.custom_minimum_size = Vector2(32, 32)
	ar_ic_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ar_ic_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ar_ic_frame.add_theme_stylebox_override("panel", KemetTheme.make_box(Color(0.028, 0.078, 0.135, 0.96), Color(KemetTheme.GOLD_DIM, 0.78), 6, 1, 2, 2, 0))
	_active_research_icon = TextureRect.new()
	_active_research_icon.custom_minimum_size = Vector2(26, 26)
	_active_research_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_active_research_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_active_research_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ar_ic_frame.add_child(_active_research_icon)
	ar_hbox.add_child(ar_ic_frame)

	var ar_col := VBoxContainer.new()
	ar_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ar_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ar_col.add_theme_constant_override("separation", 4)
	ar_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ar_hbox.add_child(ar_col)

	var ar_top := HBoxContainer.new()
	ar_top.add_theme_constant_override("separation", 6)
	ar_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ar_col.add_child(ar_top)

	_active_research_name = Label.new()
	_active_research_name.text = "Recherche"
	_active_research_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_active_research_name.clip_text = true
	_active_research_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_active_research_name.add_theme_font_size_override("font_size", 11)
	_active_research_name.add_theme_color_override("font_color", Color(0.98, 0.95, 0.87))
	_active_research_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ar_top.add_child(_active_research_name)

	_active_research_pct = Label.new()
	_active_research_pct.text = "0%"
	_active_research_pct.add_theme_font_size_override("font_size", 11)
	_active_research_pct.add_theme_color_override("font_color", KemetTheme.TURQUOISE)
	_active_research_pct.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ar_top.add_child(_active_research_pct)

	_active_research_bar = ProgressBar.new()
	_active_research_bar.min_value = 0.0
	_active_research_bar.max_value = 100.0
	_active_research_bar.value = 0.0
	_active_research_bar.show_percentage = false
	_active_research_bar.custom_minimum_size = Vector2(0, 5)
	_active_research_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var arb_bg := StyleBoxFlat.new()
	arb_bg.bg_color = Color(0.022, 0.065, 0.115, 0.96)
	arb_bg.set_corner_radius_all(3)
	var arb_fill := StyleBoxFlat.new()
	arb_fill.bg_color = KemetTheme.TURQUOISE
	arb_fill.set_corner_radius_all(3)
	_active_research_bar.add_theme_stylebox_override("background", arb_bg)
	_active_research_bar.add_theme_stylebox_override("fill", arb_fill)
	ar_col.add_child(_active_research_bar)

	left_stack.add_child(_active_research_btn)
	left_stack.move_child(_active_research_btn, 1)

	# ==========================================================================
	# 3. TOP-RIGHT: IVORY COLLAPSIBLE MONUMENT PROGRESS CARD (Reference Layout!)
	# ==========================================================================
	_monument_card = PanelContainer.new()
	_monument_card.add_theme_stylebox_override("panel", KemetTheme.hud_box("panel", 12, 8))
	_monument_card.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_monument_card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_monument_card.offset_left = -360
	_monument_card.offset_right = -12
	_monument_card.custom_minimum_size = Vector2(348, 0)
	_monument_card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_monument_card.tooltip_text = "Cliquez pour centrer la caméra sur le Monument (H)."
	_monument_card.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			monument_focus_requested.emit()
	)
	root.add_child(_monument_card)

	var mon_vbox := VBoxContainer.new()
	mon_vbox.add_theme_constant_override("separation", 6)
	_monument_card.add_child(mon_vbox)

	var mon_hdr := HBoxContainer.new()
	mon_hdr.add_theme_constant_override("separation", 10)
	mon_vbox.add_child(mon_hdr)

	_monument_thumb = TextureRect.new()
	_add_tracker_image(mon_hdr, _monument_thumb)
	_monument_thumb.texture = AssetLibrary.get_building_sprite(&"mastaba")

	var mon_titles := VBoxContainer.new()
	mon_titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mon_titles.add_theme_constant_override("separation", 1)
	mon_hdr.add_child(mon_titles)

	_top_title_label = Label.new()
	_top_title_label.text = "Chantier du Mastaba"
	_style_tracker_title(_top_title_label)
	mon_titles.add_child(_top_title_label)

	_monument_tier_subtitle = Label.new()
	_monument_tier_subtitle.text = "I — Fondations"
	_monument_tier_subtitle.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	_monument_tier_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_monument_tier_subtitle.add_theme_font_size_override("font_size", 12)
	mon_titles.add_child(_monument_tier_subtitle)

	_monument_steps_hbox = HBoxContainer.new()
	_monument_steps_hbox.add_theme_constant_override("separation", 4)
	_monument_steps_hbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mon_hdr.add_child(_monument_steps_hbox)

	_monument_collapse_btn = Button.new()
	KemetTheme.style_hud_icon(_monument_collapse_btn, KemetTheme.FOLD_ICON)
	_monument_collapse_btn.tooltip_text = "Replier le suivi du monument"
	_monument_collapse_btn.pressed.connect(func() -> void:
		_monument_collapsed = not _monument_collapsed
		_monument_fold.set_expanded(not _monument_collapsed)
		_monument_collapse_btn.icon = KemetTheme.UNFOLD_ICON if _monument_collapsed else KemetTheme.FOLD_ICON
		_monument_collapse_btn.tooltip_text = "Déplier le suivi du monument" if _monument_collapsed else "Replier le suivi du monument"
	)
	mon_hdr.add_child(_monument_collapse_btn)

	_monument_body = VBoxContainer.new()
	_monument_body.add_theme_constant_override("separation", 6)
	_top_progress_bar = ProgressBar.new()
	KemetTheme.style_tracker_bar(_top_progress_bar)
	mon_vbox.add_child(_top_progress_bar)
	mon_vbox.add_child(_monument_fold)
	_monument_fold.attach(_monument_body)

	_top_reqs_flow = HFlowContainer.new()
	_top_reqs_flow.add_theme_constant_override("h_separation", 12)
	_top_reqs_flow.add_theme_constant_override("v_separation", 3)
	_monument_body.add_child(_top_reqs_flow)

	_upgrade_monument_btn = Button.new()
	_upgrade_monument_btn.visible = false
	_upgrade_monument_btn.theme_type_variation = &"GoldAction"
	_upgrade_monument_btn.text = "Construire la Pyramide à degrés"
	_upgrade_monument_btn.add_theme_font_size_override("font_size", 13)
	KemetTheme.bind_button_feel(_upgrade_monument_btn)
	_upgrade_monument_btn.pressed.connect(func() -> void:
		monument_upgrade_requested.emit()
	)
	_monument_body.add_child(_upgrade_monument_btn)

	# Center Milestone / Toast Banner (Top-Center below Top Bar)
	var toast_center := CenterContainer.new()
	toast_center.set_anchors_preset(Control.PRESET_TOP_WIDE)
	toast_center.offset_top = 64
	toast_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(toast_center)

	_milestone_panel = PanelContainer.new()
	_milestone_panel.theme_type_variation = &"ToastPill"
	_milestone_panel.visible = false
	_milestone_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_center.add_child(_milestone_panel)

	_milestone_label = Label.new()
	_milestone_label.add_theme_font_override("font", KemetTheme.get_title_font())
	_milestone_label.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	_milestone_label.add_theme_font_size_override("font_size", 15)
	_milestone_panel.add_child(_milestone_label)

	# --- RIGHT-SIDE LIVE INSPECTION PANEL (Layer 10: Permanent HUD) ---
	_build_inspector_panel(root)
	_top_bar_panel.resized.connect(_layout_right_panels)
	_monument_card.minimum_size_changed.connect(_monument_card.reset_size)
	_monument_card.resized.connect(_layout_right_panels)
	_inspector_panel.visibility_changed.connect(_layout_right_panels)
	root.resized.connect(_layout_right_panels)
	_layout_right_panels()

	# ==========================================================================
	# 5. BOTTOM-CENTER: TABBED ILLUSTRATED CONSTRUCTION CATALOG (Layer 10)
	#    Zero tooltip inside this container -> catalog NEVER moves on hover!
	# ==========================================================================
	var bottom_vbox := VBoxContainer.new()
	bottom_vbox.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_vbox.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom_vbox.offset_top = -152
	bottom_vbox.offset_bottom = -10
	bottom_vbox.alignment = BoxContainer.ALIGNMENT_END
	bottom_vbox.add_theme_constant_override("separation", 0)
	bottom_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bottom_vbox)
	_bottom_vbox = bottom_vbox

	# Tabs sitting flush above the Lapis catalog tray!
	var tabs_center := CenterContainer.new()
	tabs_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_vbox.add_child(tabs_center)

	_dock_cat_hbox = HBoxContainer.new()
	_dock_cat_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_dock_cat_hbox.add_theme_constant_override("separation", 5)
	tabs_center.add_child(_dock_cat_hbox)
	_dock_cat_buttons.clear()
	for cat_id in DOCK_CAT_ORDER:
		var cbtn := Button.new()
		cbtn.text = str(DOCK_CAT_LABELS[cat_id])
		cbtn.icon = CATEGORY_ICONS[cat_id]
		var marker := TextureRect.new()
		marker.name = "NewMarker"
		marker.texture = preload("res://assets/ui/catalog/new.svg")
		marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		marker.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		marker.offset_left = -13
		marker.offset_right = 5
		marker.offset_top = -5
		marker.offset_bottom = 13
		marker.hide()
		cbtn.add_child(marker)
		cbtn.theme_type_variation = &"LapisTab"
		cbtn.tooltip_text = "Catégorie %s (Tab pour basculer)" % str(DOCK_CAT_LABELS[cat_id])
		cbtn.add_theme_font_size_override("font_size", 13)
		KemetTheme.bind_button_feel(cbtn)
		var captured_cat := cat_id
		cbtn.pressed.connect(func() -> void:
			set_dock_category(captured_cat)
		)
		_dock_cat_hbox.add_child(cbtn)
		_dock_cat_buttons[cat_id] = cbtn

	_dock_search_btn = Button.new()
	_dock_search_btn.text = ""
	_dock_search_btn.icon = _ui_icon(ICON_SEARCH_LENS, 20)
	_dock_search_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dock_search_btn.theme_type_variation = &"LapisTab"
	_dock_search_btn.focus_mode = Control.FOCUS_NONE
	_dock_search_btn.custom_minimum_size = Vector2(36, 0)
	_dock_search_btn.tooltip_text = "Rechercher un bâtiment dans le catalogue (Ctrl+F)"
	_dock_search_btn.add_theme_font_size_override("font_size", 13)
	KemetTheme.bind_button_feel(_dock_search_btn)
	_dock_search_btn.pressed.connect(toggle_dock_search)
	_dock_cat_hbox.add_child(_dock_search_btn)

	_dock_search_edit = LineEdit.new()
	_dock_search_edit.placeholder_text = "Rechercher..."
	_dock_search_edit.visible = false
	_dock_search_edit.custom_minimum_size = Vector2(126, 26)
	_dock_search_edit.clear_button_enabled = true
	_dock_search_edit.add_theme_font_size_override("font_size", 11)
	_dock_search_edit.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS)
	_dock_search_edit.add_theme_color_override("font_placeholder_color", KemetTheme.TEXT_ON_LAPIS_MUTED)
	_dock_search_edit.add_theme_color_override("caret_color", KemetTheme.GOLD_BRIGHT)
	_dock_search_edit.add_theme_stylebox_override("normal", KemetTheme.make_box(KemetTheme.LAPIS_DEEP, KemetTheme.GOLD_BASE, 8, 1, 8, 3, 0))
	_dock_search_edit.add_theme_stylebox_override("focus", KemetTheme.make_box(KemetTheme.LAPIS_DEEP.lightened(0.08), KemetTheme.GOLD_BRIGHT, 8, 2, 8, 3, 4))
	_dock_search_edit.text_changed.connect(func(_txt: String) -> void:
		_dock_scroll.scroll_horizontal = 0
		_refresh_toolbar_styles()
	)
	_dock_cat_hbox.add_child(_dock_search_edit)

	var dock_center := CenterContainer.new()
	dock_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_vbox.add_child(dock_center)

	var dock_panel := PanelContainer.new()
	dock_panel.theme_type_variation = &"LapisDock"
	dock_center.add_child(dock_panel)
	_dock_panel = dock_panel
	dock_panel.resized.connect(_queue_bottom_layout)

	var dock_inner := HBoxContainer.new()
	dock_inner.alignment = BoxContainer.ALIGNMENT_CENTER
	dock_inner.add_theme_constant_override("separation", 10)
	dock_panel.add_child(dock_inner)

	_dock_scroll = ScrollContainer.new()
	_dock_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_dock_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_dock_scroll.custom_minimum_size = Vector2(360, 108)
	_dock_scroll.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed:
			var mb := ev as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				_dock_scroll.scroll_horizontal = maxi(0, _dock_scroll.scroll_horizontal - 100)
				_dock_scroll.accept_event()
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_dock_scroll.scroll_horizontal += 100
				_dock_scroll.accept_event()
	)
	dock_inner.add_child(_dock_scroll)
	_empty_catalog.text = "Aucun résultat dans cette catégorie"
	_empty_catalog.custom_minimum_size.y = 108
	_empty_catalog.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty_catalog.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT)
	_empty_catalog.add_theme_font_size_override("font_size", 12)
	_empty_catalog.hide()
	dock_inner.add_child(_empty_catalog)

	_row1_hbox = HBoxContainer.new()
	_row1_hbox.alignment = BoxContainer.ALIGNMENT_BEGIN
	_row1_hbox.add_theme_constant_override("separation", 8)
	_dock_scroll.add_child(_row1_hbox)

	_add_dock_separator(dock_inner)

	_row2_hbox = HBoxContainer.new()
	_row2_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_row2_hbox.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_row2_hbox.add_theme_constant_override("separation", 6)
	dock_inner.add_child(_row2_hbox)

	# ==========================================================================
	# LAYER 20: PRIMARY WINDOWS (Research, Economy, Help) — ALWAYS ABOVE HUD!
	# ==========================================================================
	_windows_layer = CanvasLayer.new()
	_windows_layer.layer = 20
	add_child(_windows_layer)
	var windows_root := Control.new()
	windows_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	windows_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	windows_root.theme = KemetTheme.get_theme()
	_windows_layer.add_child(windows_root)

	_build_economy_panel(windows_root)
	_build_resources_modal(windows_root)
	_build_research_modal(windows_root)
	_build_help_modal(windows_root)
	_build_transfer_modal(windows_root)

	# ==========================================================================
	# LAYER 30: INDEPENDENT FLOATING TOOLTIPS & TOASTS — NEVER SHIFTS LAYOUT!
	# ==========================================================================
	_tooltip_layer = CanvasLayer.new()
	_tooltip_layer.layer = 30
	add_child(_tooltip_layer)
	var tip_root := Control.new()
	tip_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	tip_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip_root.theme = KemetTheme.get_theme()
	_tooltip_layer.add_child(tip_root)

	_tooltip_panel = PanelContainer.new()
	_tooltip_panel.add_theme_stylebox_override("panel", KemetTheme.make_box(
		KemetTheme.IVORY_LIGHT, KemetTheme.GOLD_BASE, 7, 1, 9, 6, 4, Vector2(0, 2)))
	_tooltip_panel.visible = false
	_tooltip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip_root.add_child(_tooltip_panel)

	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 2)
	_tooltip_panel.add_child(content)
	_tooltip_rows = VBoxContainer.new()
	_tooltip_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_rows.add_theme_constant_override("separation", 2)
	content.add_child(_tooltip_rows)

	_tooltip_label = Label.new()
	_tooltip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tooltip_label.add_theme_constant_override("line_spacing", 1)
	_tooltip_label.add_theme_color_override("font_color", KemetTheme.TEXT_ON_IVORY)
	_tooltip_label.add_theme_font_size_override("font_size", 12)
	_tooltip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(_tooltip_label)

	# Reparent toast banner onto Layer 30 so notifications float cleanly above windows!
	if _milestone_panel != null and _milestone_panel.get_parent() != null:
		var old_tc := _milestone_panel.get_parent()
		old_tc.get_parent().remove_child(old_tc)
		tip_root.add_child(old_tc)

	# Royal Monument Celebration Banner (non-blocking, Layer 30, top-center)
	_royal_banner_root = CenterContainer.new()
	_royal_banner_root.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_royal_banner_root.offset_top = 66.0
	_royal_banner_root.offset_bottom = 240.0
	_royal_banner_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_royal_banner_root.visible = false
	tip_root.add_child(_royal_banner_root)

	var banner_holder := Control.new()
	banner_holder.custom_minimum_size = Vector2(560, 146)
	banner_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_royal_banner_root.add_child(banner_holder)

	var banner_tex := TextureRect.new()
	banner_tex.texture = ROYAL_BANNER_TEX
	banner_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	banner_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	banner_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	banner_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_holder.add_child(banner_tex)

	var banner_text_box := VBoxContainer.new()
	banner_text_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	banner_text_box.offset_left = 112.0
	banner_text_box.offset_right = -112.0
	banner_text_box.offset_top = 56.0
	banner_text_box.offset_bottom = -20.0
	banner_text_box.alignment = BoxContainer.ALIGNMENT_CENTER
	banner_text_box.add_theme_constant_override("separation", 2)
	banner_text_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_holder.add_child(banner_text_box)

	_royal_banner_title = Label.new()
	_royal_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_royal_banner_title.add_theme_font_override("font", KemetTheme.get_title_font())
	_royal_banner_title.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	_royal_banner_title.add_theme_color_override("font_shadow_color", Color(0.02, 0.06, 0.12, 0.85))
	_royal_banner_title.add_theme_constant_override("shadow_offset_y", 2)
	_royal_banner_title.add_theme_font_size_override("font_size", 17)
	_royal_banner_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_text_box.add_child(_royal_banner_title)

	_royal_banner_subtitle = Label.new()
	_royal_banner_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_royal_banner_subtitle.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT)
	_royal_banner_subtitle.add_theme_font_size_override("font_size", 11)
	_royal_banner_subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_text_box.add_child(_royal_banner_subtitle)

	# ==========================================================================
	# LAYER 40: CONFIRMATIONS, PAUSE MENU & VICTORY — TOPMOST OVERLAYS!
	# ==========================================================================
	_modal_layer = CanvasLayer.new()
	_modal_layer.layer = 40
	add_child(_modal_layer)
	var modal_root := Control.new()
	modal_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	modal_root.theme = KemetTheme.get_theme()
	_modal_layer.add_child(modal_root)

	_pause_menu = PAUSE_MENU_SCENE.instantiate() as PauseMenu
	_pause_menu.visible = false
	_pause_menu.resume_requested.connect(func() -> void:
		pause_resume_requested.emit()
	)
	_pause_menu.help_requested.connect(func() -> void:
		pause_resume_requested.emit()
		set_help_open(true)
	)
	_pause_menu.save_requested.connect(func() -> void:
		save_requested.emit()
	)
	_pause_menu.load_requested.connect(func() -> void:
		load_requested.emit()
	)
	_pause_menu.new_game_requested.connect(func() -> void:
		new_game_requested.emit()
	)
	_pause_menu.main_menu_requested.connect(func() -> void:
		main_menu_requested.emit()
	)
	_pause_menu.quit_requested.connect(func() -> void:
		quit_requested.emit()
	)
	modal_root.add_child(_pause_menu)

	_build_victory_overlay(modal_root)
	_build_tutorial_card(modal_root)
	_build_delete_confirm_overlay(modal_root)


# --- BOTTOM AREA LAYOUT (MINIMAP + BUILD DOCK + RIGHT ACTIONS) ---

func register_minimap(minimap: Control) -> void:
	_minimap = minimap
	if _minimap == null:
		return
	_minimap.calendar_requested.connect(func() -> void:
		set_economy_open(true)
		if _economy_panel != null:
			_economy_panel.set_active_tab(3)
	)
	if _minimap.has_signal("collapsed_changed"):
		_minimap.collapsed_changed.connect(func(_collapsed: bool) -> void:
			_queue_bottom_layout()
		)
	if _minimap.has_signal("player_recenter_requested"):
		_minimap.player_recenter_requested.connect(func() -> void:
			camera_recenter_requested.emit()
		)
	_minimap.minimum_size_changed.connect(_queue_bottom_layout)
	_queue_bottom_layout()


func is_minimap_raised() -> bool:
	return _minimap_raised


func _queue_bottom_layout() -> void:
	if not is_inside_tree():
		return
	_layout_bottom_area.call_deferred()


func _layout_bottom_area() -> void:
	if _minimap == null or _bottom_vbox == null or _dock_panel == null or _root_control == null:
		return
	var view_w := _root_control.size.x
	if view_w <= 10.0:
		view_w = 1280.0
	var mm_size := _minimap.get_combined_minimum_size()
	var right_w := 24.0
	var left_reserved := SIDE_MARGIN + mm_size.x + MINIMAP_DOCK_GAP

	# Clamp the horizontal ScrollContainer inside the dock so the dock NEVER overflows
	# into the minimap (left) or the Recherche/Économie/Menu stack (right), even with 100+ buildings!
	var free_center_w := maxf(320.0, view_w - left_reserved - right_w - 8.0)
	if _dock_scroll != null and _row1_hbox != null and _row2_hbox != null:
		var vis_cards := 0
		for ch in _row1_hbox.get_children():
			if ch is Control and (ch as Control).visible:
				vis_cards += 1
		_dock_scroll.visible = vis_cards > 0
		var fixed_tools_w := _row2_hbox.get_combined_minimum_size().x + 56.0
		var card_width := 92.0
		var gap := _row1_hbox.get_theme_constant("separation")
		var max_scroll_w := maxf(140.0, free_center_w - fixed_tools_w)
		var natural_cards_w := vis_cards * (card_width + gap) - gap
		var target_scroll_w := minf(maxf(card_width, natural_cards_w), max_scroll_w)
		if absf(_dock_scroll.custom_minimum_size.x - target_scroll_w) > 1.0:
			_dock_scroll.custom_minimum_size = Vector2(target_scroll_w, 108.0)

	var dock_size := _dock_panel.get_combined_minimum_size()
	dock_size.x = maxf(dock_size.x, _dock_cat_hbox.get_combined_minimum_size().x)
	var minimap_bottom := -BOTTOM_MARGIN
	_minimap_raised = false

	var dock_offset_left := left_reserved
	var dock_offset_right := -right_w
	if (view_w - dock_size.x) * 0.5 >= maxf(left_reserved, right_w):
		dock_offset_left = 0.0
		dock_offset_right = 0.0
	elif dock_size.x > free_center_w:
		_minimap_raised = true
		minimap_bottom = -(BOTTOM_MARGIN + dock_size.y + 44.0)
		dock_offset_left = 0.0
		dock_offset_right = -right_w

	_bottom_vbox.offset_left = dock_offset_left
	_bottom_vbox.offset_right = dock_offset_right
	_minimap.anchor_left = 0.0
	_minimap.anchor_right = 0.0
	_minimap.anchor_top = 1.0
	_minimap.anchor_bottom = 1.0
	_minimap.offset_left = SIDE_MARGIN
	_minimap.offset_right = SIDE_MARGIN + mm_size.x
	_minimap.offset_bottom = minimap_bottom
	_minimap.offset_top = minimap_bottom - mm_size.y
	var bag_size := _pocket_panel.get_combined_minimum_size()
	var map_rect := _minimap.get_global_rect()
	_pocket_panel.size = bag_size
	_pocket_panel.global_position = Vector2(map_rect.get_center().x - bag_size.x * 0.5, map_rect.position.y - bag_size.y - 5)
	if _pocket_popover.visible:
		_pocket_popover.reset_size()
		var bag := _pocket_panel.get_global_rect()
		var height := _pocket_popover.size.y
		var top := _top_bar_panel.get_global_rect().end.y + 6
		var bottom := _dock_cat_hbox.get_global_rect().position.y - 8
		var guide_end := _ind_milestone_panel.get_global_rect().end
		var pos := Vector2(SIDE_MARGIN, bag.position.y - height - 6)
		if pos.y < guide_end.y or not _minimap.is_collapsed():
			# Prefer a spot beside the map. Tall lists also need to clear the guide.
			var fits := bottom - height >= guide_end.y + 6
			pos.x = (map_rect.end.x if fits else maxf(map_rect.end.x, guide_end.x)) + 10
			var lower_limit := maxf(top, guide_end.y + 6) if fits else top
			pos.y = maxf(lower_limit, minf(bottom - height, bag.get_center().y - height * 0.5))
		_pocket_popover.global_position = pos



func _build_victory_overlay(root: Control) -> void:
	_victory_backdrop = ColorRect.new()
	_victory_backdrop.visible = false
	_victory_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_victory_backdrop.color = Color(0.08, 0.05, 0.02, 0.78)
	_victory_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(_victory_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_victory_backdrop.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(540, 0)
	preload("res://scripts/ui/menu_art.gd").frame(card)
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	card.add_child(vbox)

	var title := Label.new()
	title.text = Locale.t("GLOIRE À PHARAON !", "GLORY TO PHARAOH!")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.36))
	title.add_theme_font_size_override("font_size", 26)
	vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = Locale.t("La Grande Pyramide couronne désormais les sables de Kemet.", "The Great Pyramid now crowns the sands of Kemet.")
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_color_override("font_color", Color(0.96, 0.90, 0.74))
	subtitle.add_theme_font_size_override("font_size", 14)
	vbox.add_child(subtitle)

	vbox.add_child(_make_section_divider())

	_victory_stats_label = Label.new()
	_victory_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_victory_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_victory_stats_label.add_theme_color_override("font_color", Color(0.99, 0.94, 0.80))
	_victory_stats_label.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_victory_stats_label)

	var prod_hdr := _make_section_header(Locale.t("Chronique & Production totale du royaume", "Reign Chronicle & Total Kingdom Production"))
	prod_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(prod_hdr)

	var prod_box := PanelContainer.new()
	prod_box.add_theme_stylebox_override("panel", _make_panel_style(Color(0.13, 0.09, 0.06, 0.95), Color(0.64, 0.49, 0.25), 8, 16, 10))
	vbox.add_child(prod_box)

	_victory_prod_label = Label.new()
	_victory_prod_label.add_theme_color_override("font_color", Color(0.95, 0.89, 0.76))
	_victory_prod_label.add_theme_font_size_override("font_size", 13)
	prod_box.add_child(_victory_prod_label)

	vbox.add_child(_make_section_divider())

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 14)
	vbox.add_child(btn_row)

	var cont_btn := Button.new()
	cont_btn.text = Locale.t("Continuer en mode libre", "Continue in Sandbox Mode")
	cont_btn.focus_mode = Control.FOCUS_NONE
	cont_btn.custom_minimum_size = Vector2(210, 38)
	cont_btn.add_theme_font_size_override("font_size", 14)
	cont_btn.add_theme_color_override("font_color", KemetTheme.LAPIS_DARK)
	cont_btn.add_theme_stylebox_override("normal", _style_active)
	cont_btn.add_theme_stylebox_override("hover", _style_hover)
	cont_btn.pressed.connect(func() -> void:
		hide_victory_screen()
		victory_continue_requested.emit()
	)
	btn_row.add_child(cont_btn)

	var menu_btn := Button.new()
	menu_btn.text = Locale.t("Menu principal")
	menu_btn.focus_mode = Control.FOCUS_NONE
	menu_btn.custom_minimum_size = Vector2(160, 38)
	menu_btn.add_theme_font_size_override("font_size", 14)
	menu_btn.add_theme_color_override("font_color", Color(0.96, 0.90, 0.78))
	menu_btn.add_theme_stylebox_override("normal", _style_normal)
	menu_btn.add_theme_stylebox_override("hover", _style_hover)
	menu_btn.pressed.connect(func() -> void:
		hide_victory_screen()
		main_menu_requested.emit()
	)
	btn_row.add_child(menu_btn)


func _build_tutorial_card(root: Control) -> void:
	_tutorial_panel = PanelContainer.new()
	_tutorial_panel.visible = false
	_tutorial_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_tutorial_panel.offset_left = 14
	_tutorial_panel.offset_top = 66
	_tutorial_panel.offset_right = 354
	_tutorial_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_tutorial_panel.add_theme_stylebox_override("panel", KemetTheme.make_box(KemetTheme.LAPIS_DEEP, KemetTheme.GOLD_BRIGHT, 10, 2, 14, 12, 8, Vector2(0, 4)))
	root.add_child(_tutorial_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	_tutorial_panel.add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)

	_tutorial_step_lbl = Label.new()
	_tutorial_step_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tutorial_step_lbl.add_theme_font_size_override("font_size", 11)
	_tutorial_step_lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	hdr.add_child(_tutorial_step_lbl)

	_tutorial_dismiss_btn = Button.new()
	_tutorial_dismiss_btn.text = "✕"
	_tutorial_dismiss_btn.tooltip_text = Locale.t("Quitter le didacticiel", "Dismiss tutorial")
	_tutorial_dismiss_btn.focus_mode = Control.FOCUS_NONE
	_tutorial_dismiss_btn.custom_minimum_size = Vector2(24, 24)
	_tutorial_dismiss_btn.add_theme_font_size_override("font_size", 11)
	_tutorial_dismiss_btn.pressed.connect(func() -> void:
		if _simulation != null and _simulation.tutorial != null:
			_simulation.tutorial.dismiss()
			refresh_tutorial_card(_simulation)
		UiAudio.play(&"close")
	)
	hdr.add_child(_tutorial_dismiss_btn)

	_tutorial_bar = ProgressBar.new()
	_tutorial_bar.custom_minimum_size = Vector2(0, 7)
	_tutorial_bar.min_value = 0.0
	_tutorial_bar.max_value = 100.0
	_tutorial_bar.show_percentage = false
	_tutorial_bar.add_theme_stylebox_override("background", KemetTheme.make_box(KemetTheme.LAPIS_DARK, KemetTheme.GOLD_DIM, 4, 1, 0, 0, 0))
	_tutorial_bar.add_theme_stylebox_override("fill", KemetTheme.make_box(KemetTheme.GOLD_BRIGHT, KemetTheme.GOLD_BASE, 4, 0, 0, 0, 0))
	vb.add_child(_tutorial_bar)

	_tutorial_title_lbl = Label.new()
	_tutorial_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tutorial_title_lbl.add_theme_font_override("font", KemetTheme.get_title_font())
	_tutorial_title_lbl.add_theme_font_size_override("font_size", 15)
	_tutorial_title_lbl.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT)
	vb.add_child(_tutorial_title_lbl)

	_tutorial_desc_lbl = Label.new()
	_tutorial_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tutorial_desc_lbl.add_theme_font_size_override("font_size", 12)
	_tutorial_desc_lbl.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS)
	vb.add_child(_tutorial_desc_lbl)

	_tutorial_hint_lbl = Label.new()
	_tutorial_hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tutorial_hint_lbl.add_theme_font_size_override("font_size", 12)
	_tutorial_hint_lbl.add_theme_color_override("font_color", Color(0.45, 0.94, 0.68))
	vb.add_child(_tutorial_hint_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	btn_row.add_theme_constant_override("separation", 8)
	vb.add_child(btn_row)

	_tutorial_skip_btn = Button.new()
	_tutorial_skip_btn.text = Locale.t("Passer l'étape", "Skip step")
	_tutorial_skip_btn.focus_mode = Control.FOCUS_NONE
	_tutorial_skip_btn.add_theme_font_size_override("font_size", 11)
	_tutorial_skip_btn.pressed.connect(func() -> void:
		if _simulation != null and _simulation.tutorial != null:
			if _simulation.tutorial.completed:
				_simulation.tutorial.dismiss()
			else:
				_simulation.tutorial.skip_current_step()
			refresh_tutorial_card(_simulation)
		UiAudio.play(&"click")
	)
	btn_row.add_child(_tutorial_skip_btn)


func refresh_tutorial_card(sim: SimulationEngine) -> void:
	if _tutorial_panel == null or sim == null or sim.tutorial == null:
		return
	var tut := sim.tutorial
	if not tut.active:
		_tutorial_panel.visible = false
		_tutorial_last_key = ""
		return
	var key := "%s_%d_%s" % [str(tut.completed), tut.current_step_index, TranslationServer.get_locale()]
	if key == _tutorial_last_key and _tutorial_panel.visible:
		return
	var changed := not _tutorial_last_key.is_empty() and key != _tutorial_last_key
	_tutorial_last_key = key
	_tutorial_panel.visible = true

	var total := tut.get_step_count()
	if tut.completed:
		_tutorial_step_lbl.text = Locale.t("DIDACTICIEL ACCOMPLI", "TUTORIAL COMPLETE")
		_tutorial_bar.value = 100.0
		_tutorial_title_lbl.text = Locale.t("Félicitations, Vizir !", "Congratulations, Vizier!")
		_tutorial_desc_lbl.text = Locale.t(
			"Vous maîtrisez les bases de Kemet. Continuez cette partie librement ou lancez une Nouvelle partie en Mode Standard pour affronter les pillards et bâtir la Grande Pyramide.",
			"You have mastered the basics of Kemet. Keep playing freely or start a New Game in Standard Mode to face raiders and build the Great Pyramid."
		)
		_tutorial_hint_lbl.text = Locale.t("★ Prêt pour régner sur les Deux Rives", "★ Ready to rule the Two Banks")
		_tutorial_skip_btn.text = Locale.t("Fermer", "Close")
	else:
		var step := tut.get_current_step()
		var idx := tut.current_step_index + 1
		_tutorial_step_lbl.text = (
			"TUTORIAL  •  STEP %d / %d" % [idx, total]
			if Locale.is_en()
			else "DIDACTICIEL  •  ÉTAPE %d / %d" % [idx, total]
		)
		_tutorial_bar.value = (float(tut.current_step_index) / float(maxi(1, total))) * 100.0
		_tutorial_title_lbl.text = str(step["title_en"]) if Locale.is_en() else str(step["title_fr"])
		_tutorial_desc_lbl.text = str(step["desc_en"]) if Locale.is_en() else str(step["desc_fr"])
		_tutorial_hint_lbl.text = "▸ " + (str(step["hint_en"]) if Locale.is_en() else str(step["hint_fr"]))
		_tutorial_skip_btn.text = Locale.t("Passer l'étape", "Skip step")
	if changed:
		KemetTheme.pulse_node(_tutorial_panel, 1.04, KemetTheme.GOLD_BRIGHT)


func _build_delete_confirm_overlay(root: Control) -> void:
	_delete_confirm_backdrop = ColorRect.new()
	_delete_confirm_backdrop.visible = false
	_delete_confirm_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_delete_confirm_backdrop.color = Color(0.08, 0.05, 0.02, 0.62)
	_delete_confirm_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(_delete_confirm_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_delete_confirm_backdrop.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(430, 0)
	preload("res://scripts/ui/menu_art.gd").frame(card)
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	card.add_child(vbox)

	var title := Label.new()
	title.text = "Supprimer ce bâtiment ?"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color(0.99, 0.78, 0.48))
	title.add_theme_font_size_override("font_size", 18)
	vbox.add_child(title)

	vbox.add_child(_make_section_divider())

	_delete_confirm_label = Label.new()
	_delete_confirm_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_delete_confirm_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_delete_confirm_label.add_theme_color_override("font_color", Color(0.96, 0.91, 0.78))
	_delete_confirm_label.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_delete_confirm_label)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 14)
	vbox.add_child(btn_row)

	var cancel_btn := Button.new()
	cancel_btn.text = "Annuler"
	cancel_btn.focus_mode = Control.FOCUS_NONE
	cancel_btn.custom_minimum_size = Vector2(130, 34)
	cancel_btn.add_theme_font_size_override("font_size", 13)
	cancel_btn.add_theme_color_override("font_color", Color(0.96, 0.92, 0.82))
	cancel_btn.add_theme_stylebox_override("normal", _style_normal)
	cancel_btn.add_theme_stylebox_override("hover", _style_hover)
	cancel_btn.pressed.connect(func() -> void:
		hide_delete_confirmation()
	)
	btn_row.add_child(cancel_btn)

	var confirm_btn := Button.new()
	confirm_btn.text = "Supprimer"
	confirm_btn.focus_mode = Control.FOCUS_NONE
	confirm_btn.custom_minimum_size = Vector2(130, 34)
	confirm_btn.add_theme_font_size_override("font_size", 13)
	confirm_btn.add_theme_color_override("font_color", Color(1.0, 0.95, 0.92))
	confirm_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.52, 0.16, 0.13, 0.98), Color(0.96, 0.38, 0.30), 7, 12, 6))
	confirm_btn.add_theme_stylebox_override("hover", _style_erase_active)
	confirm_btn.pressed.connect(func() -> void:
		var bid := _pending_delete_building_id
		hide_delete_confirmation()
		if bid != -1:
			building_delete_confirmed.emit(bid)
	)
	btn_row.add_child(confirm_btn)


func _build_research_modal(root: Control) -> void:
	_research_backdrop = ColorRect.new()
	_research_backdrop.visible = false
	_research_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_research_backdrop.color = Color(0.02, 0.06, 0.11, 0.72)
	_research_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_research_backdrop.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			if _research_panel != null and not _research_panel.get_global_rect().has_point(get_viewport().get_mouse_position()):
				set_research_open(false)
	)
	root.add_child(_research_backdrop)

	_research_panel = TechTreePanel.new()
	_research_panel.visible = false
	_research_panel.anchor_left = 0.04
	_research_panel.anchor_top = 0.05
	_research_panel.anchor_right = 0.96
	_research_panel.anchor_bottom = 0.95
	_research_panel.offset_left = 0.0
	_research_panel.offset_top = 0.0
	_research_panel.offset_right = 0.0
	_research_panel.offset_bottom = 0.0
	_research_panel.close_requested.connect(func() -> void:
		set_research_open(false)
	)
	_research_panel.research_requested.connect(func(tid: StringName) -> void:
		research_requested.emit(tid)
	)
	_research_panel.active_research_toggled.connect(func(tid: StringName) -> void:
		active_research_toggled.emit(tid)
	)
	_research_backdrop.add_child(_research_panel)


func _build_resources_modal(root: Control) -> void:
	_resources_backdrop = ColorRect.new()
	_resources_backdrop.visible = false
	_resources_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_resources_backdrop.color = Color(0.02, 0.06, 0.11, 0.68)
	_resources_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_resources_backdrop.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			if _resources_panel != null and not _resources_panel.get_global_rect().has_point(get_viewport().get_mouse_position()):
				set_resources_open(false)
	)
	root.add_child(_resources_backdrop)

	_resources_panel = ResourceInventoryPanelScript.new()
	_resources_panel.visible = false
	_resources_panel.anchor_left = 0.08
	_resources_panel.anchor_top = 0.08
	_resources_panel.anchor_right = 0.92
	_resources_panel.anchor_bottom = 0.90
	_resources_panel.offset_left = 0.0
	_resources_panel.offset_top = 0.0
	_resources_panel.offset_right = 0.0
	_resources_panel.offset_bottom = 0.0
	_resources_panel.close_requested.connect(func() -> void:
		set_resources_open(false)
	)
	_resources_panel.pins_changed.connect(func() -> void:
		refresh_economy_and_locks()
	)
	_resources_backdrop.add_child(_resources_panel)


func _build_economy_panel(root: Control) -> void:
	_economy_panel = IndustrialDashboardPanelScript.new()
	_economy_panel.visible = false
	_economy_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_economy_panel.offset_left = 12
	_economy_panel.offset_top = 62
	_economy_panel.offset_right = 560
	_economy_panel.offset_bottom = 540
	_economy_panel.close_requested.connect(func() -> void:
		set_economy_open(false)
	)
	_economy_panel.resources_requested.connect(func() -> void:
		set_resources_open(true)
	)
	_economy_panel.focus_building_requested.connect(func(bid: int, wpos: Vector2) -> void:
		diagnostic_focus_requested.emit(bid, wpos)
	)
	_economy_panel.overlay_selected.connect(func(mode: int) -> void:
		overlay_selected.emit(mode)
	)
	root.add_child(_economy_panel)


func _build_inspector_panel(root: Control) -> void:
	_inspector_panel = PanelContainer.new()
	_inspector_panel.visible = false
	_inspector_panel.anchor_left = 1.0
	_inspector_panel.anchor_right = 1.0
	_inspector_panel.anchor_top = 0.0
	_inspector_panel.anchor_bottom = 1.0
	_inspector_panel.offset_left = -352
	_inspector_panel.offset_right = -12
	_inspector_panel.offset_bottom = -164
	_inspector_panel.theme_type_variation = &"LapisPanel"
	root.add_child(_inspector_panel)

	var outer_vbox := VBoxContainer.new()
	outer_vbox.add_theme_constant_override("separation", 6)
	_inspector_panel.add_child(outer_vbox)

	var title_row := HBoxContainer.new()
	outer_vbox.add_child(title_row)

	_insp_title_label = Label.new()
	_insp_title_label.add_theme_font_override("font", KemetTheme.get_title_font())
	_insp_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_insp_title_label.add_theme_color_override("font_color", Color(0.99, 0.93, 0.76))
	_insp_title_label.add_theme_font_size_override("font_size", 15)
	title_row.add_child(_insp_title_label)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.custom_minimum_size = Vector2(26, 26)
	close_btn.add_theme_color_override("font_color", Color(0.96, 0.88, 0.74))
	close_btn.add_theme_stylebox_override("normal", _style_normal)
	close_btn.add_theme_stylebox_override("hover", _style_hover)
	close_btn.pressed.connect(func() -> void:
		_inspector_panel.visible = false
		inspector_closed.emit()
	)
	title_row.add_child(close_btn)

	var insp_scroll := ScrollContainer.new()
	insp_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	insp_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	insp_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer_vbox.add_child(insp_scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 4)
	insp_scroll.add_child(vbox)

	_insp_category_label = Label.new()
	_insp_category_label.add_theme_color_override("font_color", Color(0.80, 0.71, 0.54))
	_insp_category_label.add_theme_font_size_override("font_size", 12)
	vbox.add_child(_insp_category_label)

	_insp_status_label = Label.new()
	_insp_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_insp_status_label.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_insp_status_label)

	_insp_control_section = VBoxContainer.new()
	_insp_control_section.add_theme_constant_override("separation", 5)
	vbox.add_child(_insp_control_section)

	_insp_pause_btn = Button.new()
	_insp_pause_btn.text = "⏸ Mettre en pause"
	_insp_pause_btn.tooltip_text = "Suspend temporairement les livraisons et l'activité de ce bâtiment sans le détruire."
	_insp_pause_btn.focus_mode = Control.FOCUS_NONE
	_insp_pause_btn.add_theme_font_size_override("font_size", 11)
	_insp_pause_btn.add_theme_stylebox_override("normal", _style_normal)
	_insp_pause_btn.add_theme_stylebox_override("hover", _style_hover)
	_insp_pause_btn.pressed.connect(func() -> void:
		if _inspected_building_id != -1 and _simulation != null and _simulation.buildings.has(_inspected_building_id):
			var cur_b: BuildingInstance = _simulation.buildings[_inspected_building_id]
			building_pause_toggled.emit(_inspected_building_id, not cur_b.is_paused)
	)
	_insp_control_section.add_child(_insp_pause_btn)

	var prio_row := HBoxContainer.new()
	prio_row.add_theme_constant_override("separation", 4)
	_insp_control_section.add_child(prio_row)

	var prio_lbl := Label.new()
	prio_lbl.text = "Priorité :"
	prio_lbl.add_theme_color_override("font_color", Color(0.86, 0.78, 0.60))
	prio_lbl.add_theme_font_size_override("font_size", 11)
	prio_row.add_child(prio_lbl)

	var prio_defs: Array[Array] = [
		[BuildingInstance.Priority.LOW, "↓ Basse", "Approvisionné et expédié en dernier."],
		[BuildingInstance.Priority.NORMAL, "Normale", "Priorité logistique standard."],
		[BuildingInstance.Priority.HIGH, "↑ Haute", "Approvisionné et expédié en priorité absolue !"],
	]
	for pd in prio_defs:
		var p_val: int = pd[0]
		var p_btn := Button.new()
		p_btn.text = str(pd[1])
		p_btn.tooltip_text = str(pd[2])
		p_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p_btn.focus_mode = Control.FOCUS_NONE
		p_btn.add_theme_font_size_override("font_size", 11)
		p_btn.add_theme_stylebox_override("normal", _style_normal)
		p_btn.add_theme_stylebox_override("hover", _style_hover)
		p_btn.pressed.connect(func() -> void:
			if _inspected_building_id != -1:
				building_priority_changed.emit(_inspected_building_id, p_val)
		)
		prio_row.add_child(p_btn)
		_insp_priority_buttons[p_val] = p_btn

	vbox.add_child(_make_section_divider())

	_insp_prod_section = VBoxContainer.new()
	_insp_prod_section.add_theme_constant_override("separation", 4)
	vbox.add_child(_insp_prod_section)

	_insp_prod_section.add_child(_make_section_header("Production"))

	_insp_recipe_label = _inspection_line(KemetTheme.IVORY_LIGHT, 12)
	_insp_prod_section.add_child(_insp_recipe_label)

	_insp_cycle_label = Label.new()
	_insp_cycle_label.add_theme_color_override("font_color", Color(0.84, 0.77, 0.63))
	_insp_cycle_label.add_theme_font_size_override("font_size", 12)
	_insp_prod_section.add_child(_insp_cycle_label)

	_insp_nominal_label = _inspection_line(KemetTheme.GOLD_BRIGHT, 12)
	_insp_prod_section.add_child(_insp_nominal_label)

	_insp_cycle_bar = _make_styled_progress_bar(10, Color(0.90, 0.56, 0.24))
	_insp_prod_section.add_child(_insp_cycle_bar)
	_insp_prod_section.add_child(_make_section_divider())

	vbox.add_child(_make_section_header("Stocks"))

	_insp_stocks_label = _inspection_line(KemetTheme.IVORY_LIGHT, 12)
	vbox.add_child(_insp_stocks_label)
	_warehouse_grid = GridContainer.new()
	_warehouse_grid.columns = 3
	_warehouse_grid.add_theme_constant_override("h_separation", 10)
	_warehouse_grid.add_theme_constant_override("v_separation", 4)
	_warehouse_grid.hide()
	vbox.add_child(_warehouse_grid)

	vbox.add_child(_make_section_divider())

	vbox.add_child(_make_section_header("Logistique"))

	_insp_workers_label = Label.new()
	_insp_workers_label.add_theme_color_override("font_color", Color(0.95, 0.90, 0.80))
	_insp_workers_label.add_theme_font_size_override("font_size", 12)
	vbox.add_child(_insp_workers_label)

	_insp_throughput_label = Label.new()
	_insp_throughput_label.add_theme_color_override("font_color", Color(0.96, 0.80, 0.38))
	_insp_throughput_label.add_theme_font_size_override("font_size", 12)
	vbox.add_child(_insp_throughput_label)

	_insp_buff_label = Label.new()
	_insp_buff_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_insp_buff_label.add_theme_font_size_override("font_size", 11)
	vbox.add_child(_insp_buff_label)

	_insp_logistics_section = InspectorLogisticsSectionScript.new()
	_insp_logistics_section.visible = false
	_insp_logistics_section.config_changed.connect(func(msg: String) -> void:
		show_toast(msg, 2.2)
	)
	vbox.add_child(_insp_logistics_section)

	_insp_actions_section = VBoxContainer.new()
	_insp_actions_section.visible = false
	_insp_actions_section.add_theme_constant_override("separation", 6)
	vbox.add_child(_insp_actions_section)

	_insp_actions_section.add_child(_make_section_divider())
	_insp_actions_section.add_child(_make_section_header("Améliorations"))

	_insp_cart_btn = Button.new()
	_insp_cart_btn.visible = false
	_insp_cart_btn.focus_mode = Control.FOCUS_NONE
	_insp_cart_btn.add_theme_font_size_override("font_size", 12)
	_insp_cart_btn.add_theme_stylebox_override("normal", _style_normal)
	_insp_cart_btn.add_theme_stylebox_override("hover", _style_hover)
	_insp_cart_btn.pressed.connect(func() -> void:
		if _inspected_building_id != -1 and _simulation != null and _simulation.buildings.has(_inspected_building_id):
			var cur_b: BuildingInstance = _simulation.buildings[_inspected_building_id]
			building_cart_toggled.emit(_inspected_building_id, not cur_b.use_carts)
	)
	_insp_actions_section.add_child(_insp_cart_btn)

	_insp_upgrade_btn = Button.new()
	_insp_upgrade_btn.visible = false
	_insp_upgrade_btn.focus_mode = Control.FOCUS_NONE
	_insp_upgrade_btn.add_theme_font_size_override("font_size", 12)
	_insp_upgrade_btn.add_theme_stylebox_override("normal", _style_active)
	_insp_upgrade_btn.add_theme_stylebox_override("hover", _style_hover)
	_insp_upgrade_btn.pressed.connect(func() -> void:
		if _inspected_building_id != -1 and _simulation != null and _simulation.buildings.has(_inspected_building_id):
			var cur_b: BuildingInstance = _simulation.buildings[_inspected_building_id]
			if cur_b.is_upgrading:
				building_upgrade_cancel_requested.emit(_inspected_building_id)
			else:
				building_upgrade_requested.emit(_inspected_building_id)
	)
	_insp_actions_section.add_child(_insp_upgrade_btn)

	_insp_upgrade_cost_label = _inspection_line(KemetTheme.IVORY_LIGHT, 11)
	_insp_upgrade_cost_label.visible = false
	_insp_actions_section.add_child(_insp_upgrade_cost_label)

	_insp_special_vbox = VBoxContainer.new()
	_insp_special_vbox.visible = false
	_insp_special_vbox.add_theme_constant_override("separation", 4)
	outer_vbox.add_child(_insp_special_vbox)

	_insp_quick_hbox = HBoxContainer.new()
	_insp_quick_hbox.visible = false
	_insp_quick_hbox.add_theme_constant_override("separation", 6)
	outer_vbox.add_child(_insp_quick_hbox)

	_insp_duplicate_btn = Button.new()
	_insp_duplicate_btn.text = "Poser un autre"
	_insp_duplicate_btn.tooltip_text = "Sélectionne ce bâtiment dans la barre de construction (Pipette : P)."
	_insp_duplicate_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_insp_duplicate_btn.focus_mode = Control.FOCUS_NONE
	_insp_duplicate_btn.add_theme_font_size_override("font_size", 11)
	_insp_duplicate_btn.add_theme_color_override("font_color", Color(0.98, 0.94, 0.82))
	_insp_duplicate_btn.add_theme_stylebox_override("normal", _style_normal)
	_insp_duplicate_btn.add_theme_stylebox_override("hover", _style_hover)
	_insp_duplicate_btn.pressed.connect(func() -> void:
		if _inspected_building_id != -1:
			building_duplicate_requested.emit(_inspected_building_id)
	)
	_insp_quick_hbox.add_child(_insp_duplicate_btn)

	_insp_relocate_btn = Button.new()
	_insp_relocate_btn.text = "⇄ Déplacer"
	_insp_relocate_btn.tooltip_text = "Déplacer ce bâtiment vers un nouvel emplacement en conservant ses stocks et routes (M)."
	_insp_relocate_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_insp_relocate_btn.focus_mode = Control.FOCUS_NONE
	_insp_relocate_btn.add_theme_font_size_override("font_size", 11)
	_insp_relocate_btn.add_theme_color_override("font_color", Color(0.98, 0.94, 0.82))
	_insp_relocate_btn.add_theme_stylebox_override("normal", _style_normal)
	_insp_relocate_btn.add_theme_stylebox_override("hover", _style_hover)
	_insp_relocate_btn.pressed.connect(func() -> void:
		if _inspected_building_id != -1:
			building_relocate_requested.emit(_inspected_building_id)
	)
	_insp_quick_hbox.add_child(_insp_relocate_btn)

	_insp_delete_btn = Button.new()
	_insp_delete_btn.text = "Supprimer"
	_insp_delete_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_insp_delete_btn.focus_mode = Control.FOCUS_NONE
	_insp_delete_btn.add_theme_font_size_override("font_size", 11)
	_insp_delete_btn.add_theme_color_override("font_color", Color(0.99, 0.72, 0.66))
	_insp_delete_btn.add_theme_stylebox_override("normal", KemetTheme.hud_box("clay", 8, 4))
	_insp_delete_btn.add_theme_stylebox_override("hover", _style_erase_active)
	_insp_delete_btn.pressed.connect(func() -> void:
		if _inspected_building_id != -1:
			building_delete_requested.emit(_inspected_building_id)
	)
	_insp_quick_hbox.add_child(_insp_delete_btn)


func _build_transfer_modal(root: Control) -> void:
	_transfer_backdrop = ColorRect.new()
	_transfer_backdrop.visible = false
	_transfer_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_transfer_backdrop.color = Color(0.03, 0.08, 0.14, 0.42)
	_transfer_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_transfer_backdrop.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			if _transfer_panel != null and not _transfer_panel.get_global_rect().has_point(get_viewport().get_mouse_position()):
				close_building_transfer_popup()
	)
	root.add_child(_transfer_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transfer_backdrop.add_child(center)

	_transfer_panel = PanelContainer.new()
	_transfer_panel.visible = false
	_transfer_panel.custom_minimum_size = Vector2(440, 0)
	_transfer_panel.theme_type_variation = &"LapisModal"
	center.add_child(_transfer_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_transfer_panel.add_child(vbox)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	vbox.add_child(hdr)

	_transfer_title_label = Label.new()
	_transfer_title_label.text = "Transfert"
	_transfer_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_transfer_title_label.add_theme_font_override("font", KemetTheme.get_title_font())
	_transfer_title_label.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	_transfer_title_label.add_theme_font_size_override("font_size", 15)
	hdr.add_child(_transfer_title_label)

	_transfer_pocket_label = Label.new()
	_transfer_pocket_label.text = "Poche : 0 / 15"
	_transfer_pocket_label.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT)
	_transfer_pocket_label.add_theme_font_size_override("font_size", 12)
	hdr.add_child(_transfer_pocket_label)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.custom_minimum_size = Vector2(28, 26)
	close_btn.add_theme_stylebox_override("normal", _style_normal)
	close_btn.add_theme_stylebox_override("hover", _style_hover)
	close_btn.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT)
	close_btn.pressed.connect(close_building_transfer_popup)
	hdr.add_child(close_btn)

	vbox.add_child(_make_section_divider())

	var w_hdr := Label.new()
	w_hdr.text = "Retirer vers la poche"
	w_hdr.add_theme_color_override("font_color", KemetTheme.GOLD_BASE)
	w_hdr.add_theme_font_size_override("font_size", 12)
	vbox.add_child(w_hdr)

	_transfer_search_edit = LineEdit.new()
	_transfer_search_edit.placeholder_text = "Filtrer une ressource..."
	_transfer_search_edit.clear_button_enabled = true
	_transfer_search_edit.visible = false
	_transfer_search_edit.text_changed.connect(func(_t: String) -> void:
		refresh_building_transfer_popup(_transfer_pocket_cache, _transfer_pocket_cap)
	)
	vbox.add_child(_transfer_search_edit)

	var w_scroll := ScrollContainer.new()
	w_scroll.custom_minimum_size = Vector2(416, 180)
	w_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(w_scroll)

	_transfer_withdraw_vbox = VBoxContainer.new()
	_transfer_withdraw_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_transfer_withdraw_vbox.add_theme_constant_override("separation", 4)
	w_scroll.add_child(_transfer_withdraw_vbox)

	vbox.add_child(_make_section_divider())

	var d_hdr_row := HBoxContainer.new()
	vbox.add_child(d_hdr_row)
	var d_hdr := Label.new()
	d_hdr.text = "Déposer depuis la poche"
	d_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	d_hdr.add_theme_color_override("font_color", KemetTheme.GOLD_BASE)
	d_hdr.add_theme_font_size_override("font_size", 12)
	d_hdr_row.add_child(d_hdr)

	_transfer_deposit_all_btn = Button.new()
	_transfer_deposit_all_btn.text = "Tout déposer"
	_transfer_deposit_all_btn.focus_mode = Control.FOCUS_NONE
	_transfer_deposit_all_btn.add_theme_font_size_override("font_size", 11)
	_transfer_deposit_all_btn.add_theme_stylebox_override("normal", _style_normal)
	_transfer_deposit_all_btn.add_theme_stylebox_override("hover", _style_hover)
	_transfer_deposit_all_btn.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	_transfer_deposit_all_btn.pressed.connect(func() -> void:
		if _transfer_building_id != -1:
			transfer_deposit_all_requested.emit(_transfer_building_id)
	)
	d_hdr_row.add_child(_transfer_deposit_all_btn)

	var d_scroll := ScrollContainer.new()
	d_scroll.custom_minimum_size = Vector2(416, 86)
	d_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(d_scroll)

	_transfer_deposit_vbox = VBoxContainer.new()
	_transfer_deposit_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_transfer_deposit_vbox.add_theme_constant_override("separation", 4)
	d_scroll.add_child(_transfer_deposit_vbox)


func _build_help_modal(root: Control) -> void:
	_help_backdrop = ColorRect.new()
	_help_backdrop.visible = false
	_help_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_help_backdrop.color = Color(0.03, 0.08, 0.14, 0.56)
	_help_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_help_backdrop.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			if _help_panel != null and not _help_panel.get_global_rect().has_point(get_viewport().get_mouse_position()):
				set_help_open(false)
	)
	root.add_child(_help_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_help_backdrop.add_child(center)

	_help_panel = PanelContainer.new()
	_help_panel.visible = false
	_help_panel.custom_minimum_size = Vector2(780, 0)
	_help_panel.theme_type_variation = &"LapisModal"
	center.add_child(_help_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_help_panel.add_child(vbox)

	var hdr := HBoxContainer.new()
	vbox.add_child(hdr)

	var title := Label.new()
	title.text = "Commandes & Raccourcis — Kemet"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_override("font", KemetTheme.get_title_font())
	title.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	title.add_theme_font_size_override("font_size", 16)
	hdr.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.custom_minimum_size = Vector2(26, 26)
	close_btn.add_theme_stylebox_override("normal", _style_normal)
	close_btn.add_theme_stylebox_override("hover", _style_hover)
	close_btn.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT)
	close_btn.pressed.connect(func() -> void:
		set_help_open(false)
	)
	hdr.add_child(close_btn)

	vbox.add_child(_make_section_divider())

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(752, 430)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	var cols := HBoxContainer.new()
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 18)
	scroll.add_child(cols)

	var left_col := VBoxContainer.new()
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.add_theme_constant_override("separation", 6)
	cols.add_child(left_col)

	var vsep := VSeparator.new()
	vsep.modulate = Color(0.82, 0.65, 0.28, 0.35)
	cols.add_child(vsep)

	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 6)
	cols.add_child(right_col)

	var add_section := func(parent_col: VBoxContainer, heading: String, rows: Array) -> void:
		var sh := Label.new()
		sh.text = heading
		sh.add_theme_font_override("font", KemetTheme.get_title_font())
		sh.add_theme_color_override("font_color", KemetTheme.GOLD_BASE)
		sh.add_theme_font_size_override("font_size", 12)
		parent_col.add_child(sh)
		for r in rows:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			parent_col.add_child(row)

			var key_pill := PanelContainer.new()
			key_pill.custom_minimum_size = Vector2(92, 0)
			key_pill.add_theme_stylebox_override("panel", KemetTheme.make_box(KemetTheme.LAPIS_DARK, KemetTheme.GOLD_DIM, 5, 1, 6, 2, 0))
			row.add_child(key_pill)

			var klbl := Label.new()
			klbl.text = str(r[0])
			klbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			klbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
			klbl.add_theme_font_size_override("font_size", 11)
			key_pill.add_child(klbl)

			var dlbl := Label.new()
			dlbl.text = str(r[1])
			dlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			dlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			dlbl.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT)
			dlbl.add_theme_font_size_override("font_size", 11)
			row.add_child(dlbl)

	add_section.call(left_col, "PERSONNAGE & CAMÉRA", [
		["ZQSD / Flèches", "Déplacer le personnage (+ Maj pour sprinter)."],
		["E", "Fouiller un vestige ancien (POI), ramasser des caisses au sol ou transférer avec un bâtiment proche."],
		["Clic droit", "Annule l'outil actif, désélectionne ou déplace la caméra (maintenu). Ne détruit jamais."],
		["Molette", "Zoom centré sur le curseur (clic molette glissé : déplacer la caméra)."],
		["H / ◎", "Recentrer sur le Monument (H) ou sur le personnage (◎ sur la mini-carte)."],
	])

	var sp_l := Control.new()
	sp_l.custom_minimum_size = Vector2(0, 4)
	left_col.add_child(sp_l)

	add_section.call(left_col, "PANNEAUX & RACCOURCIS", [
		["R / G / I", "Arbre des Savoirs (R), Hub Empire (G), Stocks & Codex (I)."],
		["N / Tab", "Replier la mini-carte (N) · Changer de catégorie du catalogue (Tab)."],
		["Espace", "Pause active ou reprise à la dernière vitesse. Construction et gestion restent accessibles."],
		["1 / 2 / 3", "Vitesse ×1, ×2 ou ×3. Maj + chiffre pour les outils de construction."],
		["Ctrl+F", "Rechercher un bâtiment dans le catalogue."],
		["Échap / F1", "Menu pause (Échap) · Aide & raccourcis (F1)."],
	])

	add_section.call(right_col, "CONSTRUCTION & LOGISTIQUE", [
		["Clic gauche", "Inspecter un bâtiment (Pause, Priorité, Recettes, Logistique)."],
		["Shift + Glisser", "Placement en série d'une rangée continue de bâtiments."],
		["P / Alt+Clic", "Pipette : copie un bâtiment (avec sa config) ou une route."],
		["M", "Déplacer la structure sélectionnée sans perdre ses stocks (hors monuments)."],
		["Ctrl+C / V", "Copier une zone (bâtiments + routes) et la coller en fondations physiques."],
		["X / Suppr", "Outil Supprimer (sans confirmation sur les chantiers non entamés)."],
		["Ctrl+Z", "Annuler rapidement le dernier placement récent."],
	])

	var sp_r := Control.new()
	sp_r.custom_minimum_size = Vector2(0, 4)
	right_col.add_child(sp_r)

	add_section.call(right_col, "CONSEILS CLÉS", [
		["Construction", "Libre partout dans le territoire découvert ; les entrepôts partagent un stock commun (+100/entrepôt)."],
		["Gisements", "Gisements durables (infinis) exploitables dans un rayon de 4 cases. Les bancs de poissons donnent +50 % aux Pêcheries !"],
		["Citoyens", "Maisons (+6 / +14) + Bazar/Puits/Sanctuaire + Dattes/Poisson/Pain/Lin = plus d'ouvriers libres et jusqu'à +20 % vitesse."],
	])


func _get_card_illustration(icon_kind: StringName) -> Texture2D:
	match icon_kind:
		&"select":
			return preload("res://assets/icons/tools/select.png")
		&"clear":
			return preload("res://assets/icons/tools/clear.png")
		&"erase":
			return preload("res://assets/icons/tools/erase.png")
		&"road":
			var t := AssetLibrary.get_tile_texture(&"road_dirt")
			if t != null:
				return t
		&"paved_road":
			var t := AssetLibrary.get_tile_texture(&"road_paved")
			if t != null:
				return t
		&"royal_road":
			var t := AssetLibrary.get_tile_texture(&"road_royal")
			if t != null:
				return t
	var b_tex := AssetLibrary.get_building_sprite(icon_kind)
	if b_tex != null:
		return b_tex
	return _make_tool_icon(icon_kind, 44)


func _register_tool_btn(parent: HBoxContainer, tool_id: StringName, base_label: String, full_name: String, desc: String, icon_kind: StringName, cost: Dictionary, required_tech: StringName, hotkey_text: String = "") -> Button:
	var card_tex := _get_card_illustration(icon_kind)
	var btn := BuildCard.new(tool_id, base_label, hotkey_text, card_tex, tool_id == TOOL_ERASE)

	_tool_meta[tool_id] = {
		"base_label": base_label,
		"full_name": full_name,
		"desc": desc,
		"cost": cost,
		"required_tech": required_tech,
	}

	btn.pressed.connect(func() -> void:
		if _simulation != null and not _simulation.is_tech_unlocked(required_tech):
			UiAudio.play(&"denied")
			show_toast("Recherche requise : %s" % _registry.get_tech_display_name(required_tech), 2.5)
			return
		set_active_tool(tool_id)
		tool_selected.emit(tool_id)
	)
	btn.mouse_entered.connect(func() -> void:
		if _unseen_tools.erase(tool_id):
			btn.set_card_state(btn.is_selected_card, btn.is_locked_card, btn.is_unaffordable_card)
			_refresh_dock_category_tabs()
		_show_tool_tooltip(tool_id, btn)
	)
	btn.mouse_exited.connect(func() -> void:
		hide_floating_tooltip()
	)

	parent.add_child(btn)
	_tool_buttons[tool_id] = btn
	return btn


func hide_floating_tooltip() -> void:
	if _tooltip_panel != null:
		_tooltip_panel.visible = false


func _tip_text(parent: Control, value: String, color := KemetTheme.TEXT_ON_IVORY) -> void:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)


func _tip_row(caption: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 7)
	_tooltip_rows.add_child(row)
	_tip_text(row, caption, KemetTheme.TEXT_ON_IVORY_MUTED)
	return row


func _tip_resources(row: HBoxContainer, items: Dictionary, check_stock := false) -> void:
	for key in items:
		var qty := int(items[key])
		var missing := check_stock and _simulation != null and _simulation.get_global_stock(key) < qty
		var pair := HBoxContainer.new()
		pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pair.add_theme_constant_override("separation", 1)
		row.add_child(pair)
		_tip_text(pair, str(qty), KemetTheme.CRIMSON if missing else KemetTheme.TEXT_ON_IVORY)
		var icon := TextureRect.new()
		icon.texture = AssetLibrary.get_resource_icon(key)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(22, 22)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pair.add_child(icon)


func show_floating_tooltip(anchor: Control, text: String, col: Color = KemetTheme.TEXT_ON_IVORY) -> void:
	if _tooltip_panel == null or _tooltip_label == null or anchor == null or not anchor.is_inside_tree():
		return
	_tooltip_label.text = text
	_tooltip_label.visible = not text.is_empty()
	_tooltip_label.add_theme_color_override("font_color", col)
	var font := _tooltip_label.get_theme_font("font")
	var font_size := _tooltip_label.get_theme_font_size("font_size")
	var max_width := minf(288.0, get_viewport().get_visible_rect().size.x - 48.0)
	var width := 0.0
	for line in text.split("\n"):
		width = maxf(width, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	_tooltip_label.custom_minimum_size.x = clampf(ceilf(width) + 2.0, 1.0, max_width)
	_tooltip_label.size.x = _tooltip_label.custom_minimum_size.x
	_tooltip_panel.reset_size()
	_tooltip_panel.visible = true
	_position_floating_tooltip.call_deferred(anchor)


func _position_floating_tooltip(anchor: Control) -> void:
	if _tooltip_panel == null or not _tooltip_panel.visible or anchor == null or not anchor.is_inside_tree():
		return
	var vp := get_viewport()
	if vp == null:
		return
	var vp_size := vp.get_visible_rect().size
	var tip_sz := _tooltip_panel.get_combined_minimum_size()
	_tooltip_panel.size = tip_sz
	var a_rect := anchor.get_global_rect()
	var top_ref_y := a_rect.position.y
	if anchor is BuildCard and _dock_cat_hbox != null and _dock_cat_hbox.is_visible_in_tree():
		top_ref_y = minf(top_ref_y, _dock_cat_hbox.get_global_rect().position.y)

	# Center horizontally above the hovered element (clearing dock tabs!), clamped safely inside viewport edges!
	var x := a_rect.get_center().x - tip_sz.x * 0.5
	var y := top_ref_y - tip_sz.y - 10.0
	if y < 12.0:
		y = a_rect.end.y + 12.0
	x = clampf(x, 12.0, maxf(12.0, vp_size.x - tip_sz.x - 12.0))
	y = clampf(y, 12.0, maxf(12.0, vp_size.y - tip_sz.y - 12.0))
	_tooltip_panel.global_position = Vector2(x, y)


func _show_tool_tooltip(tool_id: StringName, anchor: Control = null) -> void:
	if not _tool_meta.has(tool_id) or is_any_modal_open():
		return
	var meta: Dictionary = _tool_meta[tool_id]
	var full_name: String = meta["full_name"]
	var desc: String = meta["desc"]
	var cost: Dictionary = meta["cost"]
	var req_tech: StringName = meta["required_tech"]

	for child in _tooltip_rows.get_children():
		child.free()
	_tip_text(_tooltip_rows, full_name)
	if _simulation != null and _registry.get_building(tool_id) != null:
		cost = _simulation.building_cost(tool_id)
		if cost.is_empty() and tool_id in [&"clay_extractor", &"brick_workshop"]:
			_tip_text(_tooltip_rows, "Premier exemplaire gratuit")
	if _simulation != null and not _simulation.is_tech_unlocked(req_tech):
		_tip_text(_tooltip_rows, "Recherche requise : " + _registry.get_tech_display_name(req_tech), KemetTheme.GOLD_DIM)
	if not cost.is_empty():
		_tip_resources(_tip_row("Coût"), cost, true)
		if _simulation != null:
			var missing := {}
			for item in cost:
				var deficit := int(cost[item]) - _simulation.get_global_stock(item)
				if deficit > 0:
					missing[item] = deficit
			if not missing.is_empty():
				_tip_resources(_tip_row("Manque"), missing)

	var b_data := _registry.get_building(tool_id) if _registry != null else null
	if b_data != null:
		if b_data.service_radius > 0:
			_tip_text(_tooltip_rows, "Rayon routier : %d cases (aperçu vert sur les routes)" % b_data.service_radius, KemetTheme.TURQUOISE)
		elif b_data.category == BuildingData.Category.DEFENSE:
			desc = "Rayon %.0f cases  ·  Puissance %s" % [b_data.defense_radius, str(b_data.defense_power).replace(".", ",")]
			if not b_data.input_items.is_empty():
				desc += "\nÉquipement consommé à l’interception."
		elif tool_id == &"tree_nursery":
			var row := _tip_row("Plantation")
			_tip_resources(row, b_data.input_items)
			_tip_text(row, "→ 1 arbre · toutes les 30 s")
		elif not b_data.output_items.is_empty():
			var recipe := _tip_row("Production" if b_data.input_items.is_empty() else "Recette")
			if not b_data.input_items.is_empty():
				_tip_resources(recipe, b_data.input_items)
				_tip_text(recipe, "→")
			_tip_resources(recipe, b_data.output_items)
			var seconds := String.num(b_data.craft_time, 2).trim_suffix(".0").replace(".", ",")
			var out_total := 0
			for ok in b_data.output_items:
				out_total += int(b_data.output_items[ok])
			var rate_pm := (float(out_total) * 60.0 / b_data.craft_time) if b_data.craft_time > 0.0 else 0.0
			var rate_str := (" (%.1f/min)" % rate_pm).replace(".", ",") if rate_pm > 0.0 else ""
			_tip_text(recipe, "· %s s%s" % [seconds, rate_str], KemetTheme.TEXT_ON_IVORY_MUTED)
			desc = ""
			match b_data.placement_mode:
				BuildingData.PlacementMode.NEAR_OR_ON_DEPOSIT:
					desc = "Gisement à proximité : " + _registry.get_item_display_name(b_data.required_deposit_id)
				BuildingData.PlacementMode.ADJACENT_TO_WATER:
					desc = "Sur la berge du Nil."
				BuildingData.PlacementMode.NEAR_WATER:
					desc = "À proximité du Nil."
			if tool_id == &"bakery":
				desc = "Rations : +50 % de vitesse des ouvriers."
			elif tool_id == &"shipyard":
				desc = "Sur la berge du Nil. Permet d’armer les navires."

	var target_anchor := anchor if anchor != null else (_tool_buttons.get(tool_id, _dock_panel) as Control)
	show_floating_tooltip(target_anchor, "" if desc == full_name else desc)


func _make_section_header(title: String) -> Label:
	var lbl := Label.new()
	lbl.text = title.to_upper()
	lbl.add_theme_font_override("font", KemetTheme.get_title_font())
	lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	lbl.add_theme_font_size_override("font_size", 11)
	return lbl


func _make_section_divider() -> Control:
	return KemetTheme.make_ornament_divider(KemetTheme.GOLD_DIM)


func _add_dock_separator(parent: HBoxContainer) -> void:
	var sep := VSeparator.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(KemetTheme.GOLD_BASE.r, KemetTheme.GOLD_BASE.g, KemetTheme.GOLD_BASE.b, 0.45)
	sb.content_margin_left = 1
	sb.content_margin_right = 1
	sep.add_theme_stylebox_override("separator", sb)
	parent.add_child(sep)


func _make_styled_progress_bar(height_px: int, fill_col: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, height_px)
	bar.show_percentage = false
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = KemetTheme.LAPIS_DARK
	bar_bg.border_color = KemetTheme.GOLD_DIM
	bar_bg.set_border_width_all(1)
	bar_bg.set_corner_radius_all(5)
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = fill_col
	bar_fill.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background", bar_bg)
	bar.add_theme_stylebox_override("fill", bar_fill)
	return bar


func _make_panel_style(bg: Color, border: Color, radius: int, pad_x: int, pad_y: int) -> StyleBoxFlat:
	# Convert legacy dark-brown panel backgrounds automatically into Deep Lapis-Lazuli!
	var final_bg := bg
	if bg.r < 0.28 and bg.g < 0.22 and bg.b < 0.16:
		final_bg = KemetTheme.LAPIS_DEEP
	elif bg.r < 0.36 and bg.g < 0.27 and bg.b < 0.19:
		final_bg = KemetTheme.LAPIS_BASE
	return KemetTheme.make_box(final_bg, border, radius, 2, pad_x, pad_y, 8, Vector2(0, 3))


var _ui_icon_cache: Dictionary = {} # String -> Texture2D


func _ui_icon(tex: Texture2D, px: int = 20) -> Texture2D:
	if tex == null:
		return null
	var key := "%s_%d" % [tex.resource_path, px]
	if _ui_icon_cache.has(key):
		return _ui_icon_cache[key]
	var img := tex.get_image()
	if img == null:
		return tex
	img = img.duplicate()
	img.resize(px, px, Image.INTERPOLATE_LANCZOS)
	var out := ImageTexture.create_from_image(img)
	_ui_icon_cache[key] = out
	return out


func _get_item_icon(item_data: ItemData, size: int) -> ImageTexture:
	if item_data != null:
		var cache_key := "item_%s_%d" % [String(item_data.id), size]
		if _icon_cache.has(cache_key):
			return _icon_cache[cache_key]
		var src_tex := item_data.icon_texture if item_data.icon_texture != null else AssetLibrary.get_resource_icon(item_data.id)
		if src_tex != null:
			var img := src_tex.get_image()
			if img != null:
				img.resize(size, size, Image.INTERPOLATE_LANCZOS)
				var texture := ImageTexture.create_from_image(img)
				_icon_cache[cache_key] = texture
				return texture

	var shape := item_data.icon_shape if item_data != null else &"brick"
	match shape:
		&"brick":
			return _make_tool_icon(&"brick_workshop", size)
		&"cut_stone_block":
			return _make_tool_icon(&"stone_mason", size)
		&"water_jar":
			return _make_tool_icon(&"water_pump", size)
		&"limestone_chunk":
			return _make_tool_icon(&"limestone_quarry", size)
		&"reed_bundle":
			return _make_tool_icon(&"reed_harvester", size)
		&"scroll":
			return _make_tool_icon(&"scribe_workshop", size)
		&"wheat_sheaf":
			return _make_tool_icon(&"wheat_field", size)
		&"ration_pack":
			return _make_tool_icon(&"bakery", size)
		&"copper_ore":
			return _make_tool_icon(&"copper_mine", size)
		&"copper_ingot":
			return _make_tool_icon(&"copper_smelter", size)
		&"tin_ore":
			return _make_tool_icon(&"tin_mine", size)
		&"bronze_ingot":
			return _make_tool_icon(&"bronze_foundry", size)
		&"gold_ore":
			return _make_tool_icon(&"gold_mine", size)
		&"gold_bar":
			return _make_tool_icon(&"gold_refinery", size)
		_:
			return _make_tool_icon(&"clay_extractor", size)


func _make_tool_icon(icon_kind: StringName, size: int) -> ImageTexture:
	var cache_key := "%s_%d" % [String(icon_kind), size]
	if _icon_cache.has(cache_key):
		return _icon_cache[cache_key]

	var b_tex := AssetLibrary.get_building_sprite(icon_kind)
	if b_tex != null:
		var b_img := b_tex.get_image()
		if b_img != null:
			b_img.resize(size, size, Image.INTERPOLATE_LANCZOS)
			var b_out := ImageTexture.create_from_image(b_img)
			_icon_cache[cache_key] = b_out
			return b_out

	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var half := float(size) * 0.5

	match icon_kind:
		&"menu":
			# Crisp 3-bar golden menu icon.
			for y in range(3, size - 3):
				var is_bar := (y == 3 or y == 4 or y == int(half) or y == int(half) - 1 or y == size - 4 or y == size - 5)
				if is_bar:
					for x in range(2, size - 2):
						img.set_pixel(x, y, Color(0.96, 0.84, 0.42))
		&"recenter":
			var radius := float(size) * 0.28
			for y in range(size):
				for x in range(size):
					var distance := Vector2(float(x) - half + 0.5, float(y) - half + 0.5).length()
					if absf(distance - radius) <= 0.8:
						img.set_pixel(x, y, Color(0.98, 0.84, 0.42))
					elif distance <= float(size) * 0.12:
						img.set_pixel(x, y, Color(0.98, 0.94, 0.78))
			var center := int(half)
			for i in range(2, int(size * 0.18)):
				for offset in [-1, 0]:
					img.set_pixel(center + offset, center - int(radius) - i, Color(0.98, 0.84, 0.42))
					img.set_pixel(center + offset, center + int(radius) + i, Color(0.98, 0.84, 0.42))
					img.set_pixel(center - int(radius) - i, center + offset, Color(0.98, 0.84, 0.42))
					img.set_pixel(center + int(radius) + i, center + offset, Color(0.98, 0.84, 0.42))
		&"road":
			for y in range(size):
				for x in range(size):
					var in_h := absf(float(y) - half) <= float(size) * 0.22
					var in_v := absf(float(x) - half) <= float(size) * 0.22 and y >= size / 2
					if in_h or in_v:
						var is_edge := absf(float(y) - half) >= float(size) * 0.16 and not in_v
						img.set_pixel(x, y, Color(0.68, 0.50, 0.29) if is_edge else Color(0.88, 0.74, 0.49))
		&"paved_road":
			for y in range(3, size - 3):
				for x in range(2, size - 2):
					var mortar := (x == int(half) or y == int(half) or x == 2 or x == size - 3 or y == 3 or y == size - 4)
					img.set_pixel(x, y, Color(0.56, 0.52, 0.44) if mortar else Color(0.90, 0.87, 0.80))
		&"royal_road":
			for y in range(2, size - 2):
				for x in range(2, size - 2):
					var gold_rim := (x == 2 or x == size - 3 or y == 2 or y == size - 3)
					var diamond: bool = (absi(x - int(half)) + absi(y - int(half))) <= 3
					var col := Color(0.88, 0.68, 0.22) if gold_rim else (Color(0.16, 0.50, 0.66) if diamond else Color(0.98, 0.96, 0.89))
					img.set_pixel(x, y, col)
		&"copper_mine":
			_paint_ore_icon(img, size, Color(0.64, 0.37, 0.22), Color(0.26, 0.74, 0.58), Color(0.32, 0.19, 0.12))
		&"tin_mine":
			_paint_ore_icon(img, size, Color(0.54, 0.60, 0.65), Color(0.84, 0.89, 0.93), Color(0.26, 0.30, 0.34))
		&"gold_mine":
			_paint_ore_icon(img, size, Color(0.46, 0.40, 0.32), Color(0.99, 0.85, 0.24), Color(0.26, 0.21, 0.14))
		&"copper_smelter":
			_paint_ingot_icon(img, size, Color(0.84, 0.46, 0.24), Color(0.99, 0.70, 0.44), Color(0.44, 0.21, 0.09))
		&"bronze_foundry":
			_paint_ingot_icon(img, size, Color(0.75, 0.56, 0.24), Color(0.95, 0.80, 0.42), Color(0.40, 0.28, 0.10))
		&"gold_refinery":
			_paint_ingot_icon(img, size, Color(0.96, 0.78, 0.18), Color(1.0, 0.97, 0.58), Color(0.56, 0.40, 0.06))
		&"clay_extractor":
			for y in range(3, size - 3):
				for x in range(3, size - 3):
					if y < size * 0.55:
						var stripe := (y == 5 or y == 6)
						img.set_pixel(x, y, Color(0.80, 0.37, 0.22) if stripe else Color(0.95, 0.89, 0.74))
					else:
						img.set_pixel(x, y, Color(0.65, 0.31, 0.16))
		&"water_pump":
			for y in range(size):
				for x in range(size):
					var dx := (float(x) - half) / (float(size) * 0.34)
					var dy := (float(y) - half * 1.08) / (float(size) * 0.36)
					var dist := dx * dx + dy * dy
					if dist <= 1.0:
						var is_rim := dist >= 0.72
						var is_hi := (dx < -0.15 and dy < -0.10 and dist < 0.52)
						var col := Color(0.09, 0.28, 0.44) if is_rim else (Color(0.62, 0.90, 0.99) if is_hi else Color(0.18, 0.58, 0.80))
						img.set_pixel(x, y, col)
					elif y >= 3 and y <= 5 and absf(float(x) - half) <= float(size) * 0.14:
						img.set_pixel(x, y, Color(0.85, 0.65, 0.42))
		&"reed_harvester":
			# Green papyrus stalks bundle icon.
			for y in range(3, size - 3):
				for x in range(3, size - 3):
					var stalk: bool = (absi(x - int(half)) <= 4 and y >= 5) or (y <= 7 and absi(x - int(half)) <= 6)
					if stalk:
						var band := (y == int(half) + 1 or y == int(half) + 2)
						img.set_pixel(x, y, Color(0.82, 0.64, 0.32) if band else (Color(0.56, 0.84, 0.38) if y <= 7 else Color(0.28, 0.58, 0.23)))
		&"limestone_quarry":
			for y in range(4, size - 3):
				for x in range(3, size - 3):
					var dx := (float(x) - half) / (float(size) * 0.38)
					var dy := (float(y) - half) / (float(size) * 0.34)
					if absf(dx) + absf(dy) <= 1.25:
						var border := absf(dx) + absf(dy) >= 1.05
						var hi := dy < -0.1
						img.set_pixel(x, y, Color(0.49, 0.44, 0.35) if border else (Color(0.97, 0.95, 0.88) if hi else Color(0.85, 0.81, 0.70)))
		&"wheat_field":
			# Golden wheat sheaf icon.
			for y in range(3, size - 3):
				for x in range(4, size - 4):
					var is_head := y < size / 2
					var tie := (y == size / 2 + 1)
					var col := Color(0.68, 0.36, 0.14) if tie else (Color(0.99, 0.88, 0.38) if is_head else Color(0.84, 0.66, 0.20))
					if abs(x - int(half)) <= (4 if is_head else 3):
						img.set_pixel(x, y, col)
		&"brick_workshop":
			for y in range(4, size - 4):
				for x in range(2, size - 2):
					var border := (x == 2 or x == size - 3 or y == 4 or y == size - 5)
					var top_hi := (y <= 7)
					var col := Color(0.42, 0.16, 0.08) if border else (Color(0.94, 0.55, 0.35) if top_hi else Color(0.80, 0.35, 0.20))
					img.set_pixel(x, y, col)
		&"stone_mason":
			for y in range(4, size - 4):
				for x in range(2, size - 2):
					var border := (x == 2 or x == size - 3 or y == 4 or y == size - 5)
					var bevel := (x <= 4 or y <= 6)
					var col := Color(0.46, 0.41, 0.31) if border else (Color(1.0, 0.98, 0.90) if bevel else Color(0.89, 0.85, 0.74))
					img.set_pixel(x, y, col)
		&"scribe_workshop":
			# Rolled papyrus scroll with crimson ribbon.
			for y in range(5, size - 5):
				for x in range(2, size - 2):
					var border := (x == 2 or x == size - 3 or y == 5 or y == size - 6)
					var ribbon: bool = absi(x - int(half)) <= 1
					var col := Color(0.52, 0.38, 0.18) if border else (Color(0.80, 0.22, 0.18) if ribbon else Color(0.97, 0.91, 0.72))
					img.set_pixel(x, y, col)
		&"bakery":
			# Golden bread loaf icon.
			for y in range(4, size - 4):
				for x in range(3, size - 3):
					var dx := (float(x) - half) / (float(size) * 0.36)
					var dy := (float(y) - half) / (float(size) * 0.28)
					var d := dx * dx + dy * dy
					if d <= 1.0:
						var col := Color(0.50, 0.26, 0.10) if d > 0.72 else (Color(0.99, 0.82, 0.42) if dy < -0.1 else Color(0.88, 0.58, 0.22))
						img.set_pixel(x, y, col)
		&"warehouse":
			for y in range(3, size - 3):
				for x in range(2, size - 2):
					var border := (x == 2 or x == size - 3 or y == 3 or y == size - 4)
					var lapis := (y >= 5 and y <= 8)
					var gold := (y >= size - 7 and y <= size - 5)
					var col := Color(0.44, 0.32, 0.17) if border else (Color(0.18, 0.44, 0.58) if lapis else (Color(0.90, 0.69, 0.26) if gold else Color(0.90, 0.82, 0.65)))
					img.set_pixel(x, y, col)
		&"worker_hut", &"artisan_house":
			# Top-down mudbrick courtyard house with terracotta stripe & warm doorway.
			for y in range(3, size - 3):
				for x in range(3, size - 3):
					var border := (x == 3 or x == size - 4 or y == 3 or y == size - 4)
					var roof_part := (x <= size / 2 + 1)
					var awning_band := (not roof_part and (y == 5 or y == 6))
					var door := (y >= size - 6 and x >= size / 2 + 2 and x <= size - 6)
					var col := Color(0.48, 0.32, 0.16) if border else (Color(0.80, 0.38, 0.20) if awning_band else (Color(0.96, 0.78, 0.30) if door else (Color(0.88, 0.75, 0.53) if roof_part else Color(0.95, 0.89, 0.74))))
					img.set_pixel(x, y, col)
		&"mastaba", &"step_pyramid", &"great_pyramid":
			for y in range(3, size - 3):
				for x in range(3, size - 3):
					var inner := (x >= 6 and x < size - 6 and y >= 6 and y < size - 6)
					var core := (x >= 8 and x < size - 8 and y >= 8 and y < size - 8)
					if core:
						img.set_pixel(x, y, Color(0.98, 0.82, 0.24))
					elif inner:
						img.set_pixel(x, y, Color(0.96, 0.92, 0.80))
					else:
						img.set_pixel(x, y, Color(0.76, 0.62, 0.41))

	var tex := ImageTexture.create_from_image(img)
	_icon_cache[cache_key] = tex
	return tex


func _paint_ore_icon(img: Image, size: int, base_col: Color, vein_col: Color, border_col: Color) -> void:
	var half := float(size) * 0.5
	for y in range(3, size - 3):
		for x in range(3, size - 3):
			var dx := (float(x) - half) / (float(size) * 0.38)
			var dy := (float(y) - half) / (float(size) * 0.35)
			var d := absf(dx) + absf(dy)
			if d <= 1.22:
				var is_border := d >= 1.00
				var is_vein := (absf(dx + 0.18) < 0.28 and absf(dy + 0.15) < 0.28) or (absf(dx - 0.22) < 0.22 and absf(dy - 0.18) < 0.22)
				img.set_pixel(x, y, border_col if is_border else (vein_col if is_vein else base_col))


func _paint_ingot_icon(img: Image, size: int, base_col: Color, hi_col: Color, border_col: Color) -> void:
	for y in range(4, size - 4):
		var inset := 2 if y >= size / 2 else 3
		for x in range(inset, size - inset):
			var is_border := (x == inset or x == size - inset - 1 or y == 4 or y == size - 5)
			var is_hi := (y <= 6)
			img.set_pixel(x, y, border_col if is_border else (hi_col if is_hi else base_col))

func _add_tracker_image(row: HBoxContainer, image: TextureRect) -> void:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", KemetTheme.make_box(KemetTheme.LAPIS_DARK, KemetTheme.GOLD_DIM, 7, 1, 3, 3, 0))
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(frame)
	image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	image.custom_minimum_size = Vector2(34, 34)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(image)


func _style_tracker_title(label: Label) -> void:
	label.add_theme_font_override("font", KemetTheme.get_title_font())
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

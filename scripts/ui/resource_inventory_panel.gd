class_name ResourceInventoryPanel
extends PanelContainer

## Global Resource Inventory window ("Ressources") with 8 categories, search,
## filters (hide undiscovered / hide zero stock), Phase 3 production/consumption/transit stats,
## vertical scrolling, and one-click pin/unpin to the top HUD favorites bar.

signal close_requested()
signal pins_changed()

const CATEGORY_ORDER: Array[StringName] = [
	&"all",
	&"raw",
	&"construction",
	&"food",
	&"wood",
	&"textile",
	&"metallurgy",
	&"craft",
	&"knowledge",
]

const CATEGORY_LABELS: Dictionary = {
	&"all": "Toutes",
	&"raw": "Matières premières",
	&"construction": "Construction",
	&"food": "Agriculture & Alimentation",
	&"wood": "Bois & Menuiserie",
	&"textile": "Textile",
	&"metallurgy": "Métallurgie",
	&"craft": "Artisanat",
	&"knowledge": "Savoir & Administration",
}

var _simulation: SimulationEngine = null
var _registry: DataRegistry = null
var _icon_fn: Callable = Callable()

var _search_edit: LineEdit
var _hide_undiscovered_chk: CheckBox
var _hide_zero_chk: CheckBox
var _cat_buttons: Dictionary = {} # StringName -> Button
var _active_category: StringName = &"all"
var _list_vbox: VBoxContainer
var _count_label: Label


func _init() -> void:
	theme_type_variation = &"LapisModal"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()


func bind(sim: SimulationEngine, registry: DataRegistry, icon_fn: Callable) -> void:
	_simulation = sim
	_registry = registry
	_icon_fn = icon_fn
	refresh()


func _build_ui() -> void:
	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 8)
	add_child(root_vb)

	# Header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	root_vb.add_child(hdr)

	var title := Label.new()
	title.text = "Inventaire des Ressources"
	title.theme_type_variation = &"RegalTitle"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT)
	title.add_theme_font_size_override("font_size", 17)
	hdr.add_child(title)

	_count_label = Label.new()
	_count_label.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	_count_label.add_theme_font_size_override("font_size", 12)
	hdr.add_child(_count_label)

	var reset_pins_btn := Button.new()
	reset_pins_btn.text = "Favoris par défaut"
	reset_pins_btn.focus_mode = Control.FOCUS_NONE
	reset_pins_btn.add_theme_font_size_override("font_size", 11)
	reset_pins_btn.pressed.connect(func() -> void:
		var sm := get_node_or_null("/root/SettingsManager")
		if sm != null and sm.has_method("reset_pinned_resources"):
			sm.reset_pinned_resources()
		pins_changed.emit()
		refresh()
	)
	hdr.add_child(reset_pins_btn)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.custom_minimum_size = Vector2(28, 28)
	close_btn.pressed.connect(func() -> void:
		close_requested.emit()
	)
	hdr.add_child(close_btn)

	# Search & filter controls
	var filter_row := HBoxContainer.new()
	filter_row.add_theme_constant_override("separation", 10)
	root_vb.add_child(filter_row)

	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "Rechercher une ressource..."
	_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_edit.clear_button_enabled = true
	_search_edit.text_changed.connect(func(_txt: String) -> void:
		refresh()
	)
	filter_row.add_child(_search_edit)

	_hide_undiscovered_chk = CheckBox.new()
	_hide_undiscovered_chk.text = "Masquer non découvertes"
	_hide_undiscovered_chk.button_pressed = false
	_hide_undiscovered_chk.focus_mode = Control.FOCUS_NONE
	_hide_undiscovered_chk.add_theme_font_size_override("font_size", 11)
	_hide_undiscovered_chk.toggled.connect(func(_on: bool) -> void:
		refresh()
	)
	filter_row.add_child(_hide_undiscovered_chk)

	_hide_zero_chk = CheckBox.new()
	_hide_zero_chk.text = "Masquer stock nul"
	_hide_zero_chk.button_pressed = false
	_hide_zero_chk.focus_mode = Control.FOCUS_NONE
	_hide_zero_chk.add_theme_font_size_override("font_size", 11)
	_hide_zero_chk.toggled.connect(func(_on: bool) -> void:
		refresh()
	)
	filter_row.add_child(_hide_zero_chk)

	# Category filter pills (wrapped neatly so they never overflow!)
	var cat_flow := HFlowContainer.new()
	cat_flow.add_theme_constant_override("h_separation", 5)
	cat_flow.add_theme_constant_override("v_separation", 4)
	root_vb.add_child(cat_flow)

	for cat_id in CATEGORY_ORDER:
		var btn := Button.new()
		btn.text = str(CATEGORY_LABELS[cat_id])
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 11)
		var captured := cat_id
		btn.pressed.connect(func() -> void:
			_active_category = captured
			_refresh_category_buttons()
			refresh()
		)
		cat_flow.add_child(btn)
		_cat_buttons[cat_id] = btn
	_refresh_category_buttons()

	root_vb.add_child(KemetTheme.make_ornament_divider(KemetTheme.GOLD_DIM))

	# Column header
	var col_hdr := HBoxContainer.new()
	col_hdr.add_theme_constant_override("separation", 8)
	root_vb.add_child(col_hdr)

	var h_name := Label.new()
	h_name.text = "Ressource"
	h_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h_name.add_theme_font_size_override("font_size", 11)
	h_name.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	col_hdr.add_child(h_name)

	for pair in [["Stock", 66], ["Transit", 56], ["Prod/min", 72], ["Cons/min", 72], ["HUD", 42]]:
		var l := Label.new()
		l.text = str(pair[0])
		l.custom_minimum_size = Vector2(int(pair[1]), 0)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		l.add_theme_font_size_override("font_size", 11)
		l.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
		col_hdr.add_child(l)

	# Scrollable list
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vb.add_child(scroll)

	_list_vbox = VBoxContainer.new()
	_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_vbox.add_theme_constant_override("separation", 4)
	scroll.add_child(_list_vbox)


func _refresh_category_buttons() -> void:
	for cat_id in _cat_buttons:
		var btn: Button = _cat_buttons[cat_id]
		var is_sel: bool = (cat_id == _active_category)
		btn.theme_type_variation = &"IvoryTabActive" if is_sel else &"LapisTab"


func _is_item_discovered(item_id: StringName) -> bool:
	if _simulation == null:
		return true
	if _simulation.get_global_stock(item_id) > 0:
		return true
	if int(_simulation.lifetime_produced.get(item_id, 0)) > 0:
		return true
	# Also considered discovered if any unlocked building produces it
	for bid in _registry.get_all_building_ids():
		var bd := _registry.get_building(bid)
		if bd != null and bd.output_items.has(item_id) and _simulation.is_building_unlocked(bid):
			return true
	return false


func refresh() -> void:
	if _list_vbox == null or _simulation == null or _registry == null:
		return
	for c in _list_vbox.get_children():
		c.queue_free()

	var query := _search_edit.text.strip_edges().to_lower() if _search_edit != null else ""
	var hide_undisc := _hide_undiscovered_chk != null and _hide_undiscovered_chk.button_pressed
	var hide_zero := _hide_zero_chk != null and _hide_zero_chk.button_pressed
	var sm := get_node_or_null("/root/SettingsManager")

	var cats_to_show: Array[StringName] = []
	if _active_category == &"all":
		for c_id in CATEGORY_ORDER:
			if c_id != &"all":
				cats_to_show.append(c_id)
	else:
		cats_to_show.append(_active_category)

	var total_shown := 0
	var total_all := _registry.get_all_item_ids().size()

	for cat_id in cats_to_show:
		var matching_items: Array[ItemData] = []
		for iid in _registry.get_all_item_ids():
			var item := _registry.get_item(iid)
			if item == null:
				continue
			if item.category != cat_id:
				continue
			if not query.is_empty():
				var hay := (item.display_name + " " + item.display_name_plural + " " + String(iid)).to_lower()
				if not hay.contains(query):
					continue
			if hide_undisc and not _is_item_discovered(iid):
				continue
			var stock := _simulation.get_global_stock(iid)
			if hide_zero and stock <= 0:
				continue
			matching_items.append(item)

		if matching_items.is_empty():
			continue

		if _active_category == &"all":
			var hdr_lbl := Label.new()
			hdr_lbl.text = str(CATEGORY_LABELS.get(cat_id, String(cat_id))).to_upper()
			hdr_lbl.add_theme_font_override("font", KemetTheme.get_title_font())
			hdr_lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
			hdr_lbl.add_theme_font_size_override("font_size", 11)
			_list_vbox.add_child(hdr_lbl)

		for item in matching_items:
			total_shown += 1
			var summary: Dictionary = _simulation.stats.get_item_summary(_simulation, item.id) if _simulation.stats != null else {}
			var stock := int(summary.get("stock", _simulation.get_global_stock(item.id)))
			var in_transit := int(summary.get("in_transit", 0))
			var prod_pm := float(summary.get("produced_per_min", 0.0))
			var cons_pm := float(summary.get("consumed_per_min", 0.0))
			var pinned: bool = sm.is_resource_pinned(item.id) if (sm != null and sm.has_method("is_resource_pinned")) else false

			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			_list_vbox.add_child(row)

			var ic := TextureRect.new()
			if _icon_fn.is_valid():
				ic.texture = _icon_fn.call(item, 22)
			else:
				ic.texture = AssetLibrary.get_resource_icon(item.id)
			ic.custom_minimum_size = Vector2(22, 22)
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			row.add_child(ic)

			var name_lbl := Label.new()
			name_lbl.text = item.display_name
			name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			name_lbl.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT if stock > 0 else Color(0.70, 0.74, 0.78, 0.85))
			name_lbl.add_theme_font_size_override("font_size", 12)
			row.add_child(name_lbl)

			var stock_lbl := Label.new()
			stock_lbl.text = "%d" % stock
			stock_lbl.custom_minimum_size = Vector2(66, 0)
			stock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			stock_lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT if stock > 0 else Color(0.55, 0.62, 0.68))
			stock_lbl.add_theme_font_size_override("font_size", 12)
			row.add_child(stock_lbl)

			var trans_lbl := Label.new()
			trans_lbl.text = "%d" % in_transit
			trans_lbl.custom_minimum_size = Vector2(56, 0)
			trans_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			trans_lbl.add_theme_color_override("font_color", KemetTheme.TURQUOISE if in_transit > 0 else Color(0.55, 0.62, 0.68))
			trans_lbl.add_theme_font_size_override("font_size", 12)
			row.add_child(trans_lbl)

			var prod_lbl := Label.new()
			prod_lbl.text = "+%.1f" % prod_pm
			prod_lbl.custom_minimum_size = Vector2(72, 0)
			prod_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			prod_lbl.add_theme_color_override("font_color", Color(0.54, 0.90, 0.56) if prod_pm > 0.05 else Color(0.55, 0.62, 0.68))
			prod_lbl.add_theme_font_size_override("font_size", 12)
			row.add_child(prod_lbl)

			var cons_lbl := Label.new()
			cons_lbl.text = "-%.1f" % cons_pm
			cons_lbl.custom_minimum_size = Vector2(72, 0)
			cons_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			cons_lbl.add_theme_color_override("font_color", Color(0.96, 0.52, 0.44) if cons_pm > 0.05 else Color(0.55, 0.62, 0.68))
			cons_lbl.add_theme_font_size_override("font_size", 12)
			row.add_child(cons_lbl)

			var pin_btn := Button.new()
			pin_btn.text = "★" if pinned else "☆"
			pin_btn.tooltip_text = "Désépingler de la barre supérieure" if pinned else "Épingler dans la barre supérieure"
			pin_btn.custom_minimum_size = Vector2(36, 24)
			pin_btn.focus_mode = Control.FOCUS_NONE
			pin_btn.add_theme_font_size_override("font_size", 13)
			pin_btn.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT if pinned else Color(0.65, 0.70, 0.76))
			var captured_iid := item.id
			pin_btn.pressed.connect(func() -> void:
				var s_mgr := get_node_or_null("/root/SettingsManager")
				if s_mgr != null and s_mgr.has_method("toggle_resource_pinned"):
					s_mgr.toggle_resource_pinned(captured_iid)
				pins_changed.emit()
				refresh()
			)
			row.add_child(pin_btn)

	if _count_label != null:
		_count_label.text = "%d / %d ressources" % [total_shown, total_all]

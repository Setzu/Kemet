class_name ResourceInventoryPanel
extends PanelContainer

## Global Resource Inventory & Interactive Codex ("Ressources & Codex de Kemet"):
## - Left pane: searchable, filterable resource inventory across 8 categories with live stats & HUD pins.
## - Right pane (Codex / Wiki): click ANY resource (or any linked building/ingredient) to inspect:
##   * For a Resource: how to obtain it (natural deposits, producing buildings, alternative recipes, trade),
##     and where it is used (consuming recipes, construction/upgrade costs, technologies, monuments).
##   * For a Building: sprite, footprint, placement rule, tech unlock, construction/upgrade cost,
##     all recipes (clickable ingredients & outputs), housing/research/defense/monument details.
## - Full Back navigation history ("← Retour") between resources and buildings!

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

const NATURAL_SOURCES_FR: Dictionary = {
	&"clay": "Gisement d'argile durable (exploitable dans un rayon de 4 cases via Cabane d'extraction).",
	&"water": "Fleuve du Nil (puisé via Pompe à eau sur la berge du fleuve).",
	&"papyrus_reed": "Roseaux durables près du Nil (exploitable dans un rayon de 4 cases via Récolteur de roseaux).",
	&"limestone": "Gisement de calcaire durable (exploitable dans un rayon de 4 cases via Carrière de calcaire).",
	&"copper_ore": "Gisement de minerai de cuivre durable (Mine de cuivre — Ère II).",
	&"tin_ore": "Gisement de minerai d'étain durable (Mine d'étain — Ère III).",
	&"gold_ore": "Gisement de minerai d'or durable dans le désert profond (Mine d'or — Ère IV).",
	&"sand": "Sable du désert (Drague à sable sur n'importe quelle case de sable).",
	&"raw_wood": "Bosquets durables du Nil et des oasis (Camp de bûcherons dans un rayon de 4 cases ou commerce).",
	&"fish": "Fleuve du Nil (Pêcherie du Nil sur la berge ; +50 % près des bancs de poissons).",
	&"dates": "Palmeraies près du Nil (Palmeraie de dattes ou commerce avec les Oasis).",
	&"wheat": "Berges fertiles du Nil (Champ de blé près de l'eau).",
	&"barley": "Berges fertiles du Nil (Champ d'orge près de l'eau).",
	&"flax": "Berges fertiles du Nil (Champ de lin près de l'eau).",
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

# Interactive Wiki / Codex state
var _wiki_panel: PanelContainer
var _wiki_back_btn: Button
var _wiki_kind_lbl: Label
var _wiki_content_vbox: VBoxContainer
var _wiki_history: Array[Dictionary] = [] # [{ "kind": &"item"|&"building", "id": StringName }]
var _current_wiki_entry: Dictionary = {}


func _init() -> void:
	theme_type_variation = &"LapisModal"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()


func bind(sim: SimulationEngine, registry: DataRegistry, icon_fn: Callable) -> void:
	_simulation = sim
	_registry = registry
	_icon_fn = icon_fn
	refresh()


func open_item_wiki(item_id: StringName, push_history: bool = true) -> void:
	if _registry == null or _registry.get_item(item_id) == null:
		return
	if push_history and not _current_wiki_entry.is_empty():
		if _current_wiki_entry["kind"] != &"item" or _current_wiki_entry["id"] != item_id:
			_wiki_history.append(_current_wiki_entry.duplicate())
	_current_wiki_entry = {"kind": &"item", "id": item_id}
	_render_wiki()
	refresh()


func open_building_wiki(building_id: StringName, push_history: bool = true) -> void:
	if _registry == null or _registry.get_building(building_id) == null:
		return
	if push_history and not _current_wiki_entry.is_empty():
		if _current_wiki_entry["kind"] != &"building" or _current_wiki_entry["id"] != building_id:
			_wiki_history.append(_current_wiki_entry.duplicate())
	_current_wiki_entry = {"kind": &"building", "id": building_id}
	_render_wiki()


func navigate_wiki_back() -> bool:
	if _wiki_history.is_empty():
		return false
	var prev: Dictionary = _wiki_history.pop_back()
	_current_wiki_entry = prev
	_render_wiki()
	if prev["kind"] == &"item":
		refresh()
	return true


func close_wiki_detail() -> void:
	_current_wiki_entry.clear()
	_wiki_history.clear()
	if _wiki_panel != null:
		_wiki_panel.visible = false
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
	title.text = "Inventaire & Codex des Ressources"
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
	_search_edit.placeholder_text = "Rechercher une ressource (cliquez sur un nom pour ouvrir sa fiche Codex)..."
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

	# Category filter pills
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

	# Main split body: Left = Resource Table, Right = Interactive Codex / Wiki detail pane
	var body_hb := HBoxContainer.new()
	body_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_hb.add_theme_constant_override("separation", 12)
	root_vb.add_child(body_hb)

	var left_vb := VBoxContainer.new()
	left_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_vb.size_flags_stretch_ratio = 1.35
	left_vb.add_theme_constant_override("separation", 4)
	body_hb.add_child(left_vb)

	# Column header
	var col_hdr := HBoxContainer.new()
	col_hdr.add_theme_constant_override("separation", 8)
	left_vb.add_child(col_hdr)

	var h_name := Label.new()
	h_name.text = "Ressource (cliquez pour le Codex)"
	h_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h_name.add_theme_font_size_override("font_size", 11)
	h_name.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	col_hdr.add_child(h_name)

	for pair in [["Stock", 58], ["Transit", 50], ["Prod/m", 60], ["Cons/m", 60], ["HUD", 38]]:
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
	left_vb.add_child(scroll)

	_list_vbox = VBoxContainer.new()
	_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_vbox.add_theme_constant_override("separation", 4)
	scroll.add_child(_list_vbox)

	# Right pane: Interactive Wiki / Codex
	_wiki_panel = PanelContainer.new()
	_wiki_panel.visible = false
	_wiki_panel.custom_minimum_size = Vector2(360, 0)
	_wiki_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wiki_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_wiki_panel.size_flags_stretch_ratio = 1.0
	_wiki_panel.add_theme_stylebox_override("panel", KemetTheme.hud_box("panel", 12, 10))
	body_hb.add_child(_wiki_panel)

	var wiki_vb := VBoxContainer.new()
	wiki_vb.add_theme_constant_override("separation", 6)
	_wiki_panel.add_child(wiki_vb)

	var wiki_nav := HBoxContainer.new()
	wiki_nav.add_theme_constant_override("separation", 6)
	wiki_vb.add_child(wiki_nav)

	_wiki_back_btn = Button.new()
	_wiki_back_btn.text = "← Retour"
	_wiki_back_btn.focus_mode = Control.FOCUS_NONE
	_wiki_back_btn.add_theme_font_size_override("font_size", 11)
	_wiki_back_btn.pressed.connect(func() -> void:
		navigate_wiki_back()
	)
	wiki_nav.add_child(_wiki_back_btn)

	_wiki_kind_lbl = Label.new()
	_wiki_kind_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wiki_kind_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wiki_kind_lbl.add_theme_font_size_override("font_size", 11)
	_wiki_kind_lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	wiki_nav.add_child(_wiki_kind_lbl)

	var wiki_close := Button.new()
	wiki_close.text = "✕"
	wiki_close.focus_mode = Control.FOCUS_NONE
	wiki_close.custom_minimum_size = Vector2(24, 24)
	wiki_close.pressed.connect(func() -> void:
		close_wiki_detail()
	)
	wiki_nav.add_child(wiki_close)

	wiki_vb.add_child(KemetTheme.make_ornament_divider(KemetTheme.GOLD_DIM))

	var wiki_scroll := ScrollContainer.new()
	wiki_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	wiki_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wiki_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	wiki_vb.add_child(wiki_scroll)

	_wiki_content_vbox = VBoxContainer.new()
	_wiki_content_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wiki_content_vbox.add_theme_constant_override("separation", 8)
	wiki_scroll.add_child(_wiki_content_vbox)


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
	var selected_item_id: StringName = _current_wiki_entry.get("id", &"") if _current_wiki_entry.get("kind", &"") == &"item" else &""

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
			row.add_theme_constant_override("separation", 6)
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

			# Clickable resource name button opens the Codex / Wiki detail pane!
			var name_btn := Button.new()
			name_btn.text = item.display_name
			name_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			name_btn.flat = (item.id != selected_item_id)
			name_btn.focus_mode = Control.FOCUS_NONE
			name_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			name_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			name_btn.tooltip_text = "Cliquez pour ouvrir la fiche Codex de « %s » (sources, recettes, utilisations)." % item.display_name
			name_btn.add_theme_font_size_override("font_size", 12)
			name_btn.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT if item.id == selected_item_id else (KemetTheme.IVORY_LIGHT if stock > 0 else Color(0.74, 0.78, 0.82, 0.90)))
			var cap_open_id := item.id
			name_btn.pressed.connect(func() -> void:
				open_item_wiki(cap_open_id)
			)
			row.add_child(name_btn)

			var stock_lbl := Label.new()
			stock_lbl.text = "%d" % stock
			stock_lbl.custom_minimum_size = Vector2(58, 0)
			stock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			stock_lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT if stock > 0 else Color(0.55, 0.62, 0.68))
			stock_lbl.add_theme_font_size_override("font_size", 12)
			row.add_child(stock_lbl)

			var trans_lbl := Label.new()
			trans_lbl.text = "%d" % in_transit
			trans_lbl.custom_minimum_size = Vector2(50, 0)
			trans_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			trans_lbl.add_theme_color_override("font_color", KemetTheme.TURQUOISE if in_transit > 0 else Color(0.55, 0.62, 0.68))
			trans_lbl.add_theme_font_size_override("font_size", 12)
			row.add_child(trans_lbl)

			var prod_lbl := Label.new()
			prod_lbl.text = "+%.1f" % prod_pm
			prod_lbl.custom_minimum_size = Vector2(60, 0)
			prod_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			prod_lbl.add_theme_color_override("font_color", Color(0.54, 0.90, 0.56) if prod_pm > 0.05 else Color(0.55, 0.62, 0.68))
			prod_lbl.add_theme_font_size_override("font_size", 12)
			row.add_child(prod_lbl)

			var cons_lbl := Label.new()
			cons_lbl.text = "-%.1f" % cons_pm
			cons_lbl.custom_minimum_size = Vector2(60, 0)
			cons_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			cons_lbl.add_theme_color_override("font_color", Color(0.96, 0.52, 0.44) if cons_pm > 0.05 else Color(0.55, 0.62, 0.68))
			cons_lbl.add_theme_font_size_override("font_size", 12)
			row.add_child(cons_lbl)

			var pin_btn := Button.new()
			pin_btn.text = "★" if pinned else "☆"
			pin_btn.tooltip_text = "Désépingler de la barre supérieure" if pinned else "Épingler dans la barre supérieure"
			pin_btn.custom_minimum_size = Vector2(34, 24)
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


func _render_wiki() -> void:
	if _wiki_panel == null or _wiki_content_vbox == null or _registry == null:
		return
	if _current_wiki_entry.is_empty():
		_wiki_panel.visible = false
		return
	_wiki_panel.visible = true
	_wiki_back_btn.disabled = _wiki_history.is_empty()
	for c in _wiki_content_vbox.get_children():
		c.queue_free()

	if _current_wiki_entry["kind"] == &"item":
		_wiki_kind_lbl.text = "CODEX • RESSOURCE"
		_render_item_wiki(_current_wiki_entry["id"] as StringName)
	else:
		_wiki_kind_lbl.text = "CODEX • BÂTIMENT"
		_render_building_wiki(_current_wiki_entry["id"] as StringName)


func _render_item_wiki(item_id: StringName) -> void:
	var item := _registry.get_item(item_id)
	if item == null:
		return

	# Header: Icon + Name + Category + Live Stock
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	_wiki_content_vbox.add_child(top)

	var ic := TextureRect.new()
	ic.texture = _icon_fn.call(item, 44) if _icon_fn.is_valid() else AssetLibrary.get_resource_icon(item_id)
	ic.custom_minimum_size = Vector2(44, 44)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	top.add_child(ic)

	var head_vb := VBoxContainer.new()
	head_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(head_vb)

	var title := Label.new()
	title.text = item.display_name
	title.add_theme_font_override("font", KemetTheme.get_title_font())
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT)
	head_vb.add_child(title)

	var cat_lbl := Label.new()
	cat_lbl.text = "Catégorie : %s" % str(CATEGORY_LABELS.get(item.category, String(item.category)))
	cat_lbl.add_theme_font_size_override("font_size", 11)
	cat_lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	head_vb.add_child(cat_lbl)

	if _simulation != null:
		var summary: Dictionary = _simulation.stats.get_item_summary(_simulation, item_id) if _simulation.stats != null else {}
		var stat_lbl := Label.new()
		stat_lbl.text = "En stock : %d  |  Transit : %d  |  +%.1f/m  |  -%.1f/m" % [
			int(summary.get("stock", _simulation.get_global_stock(item_id))),
			int(summary.get("in_transit", 0)),
			float(summary.get("produced_per_min", 0.0)),
			float(summary.get("consumed_per_min", 0.0)),
		]
		stat_lbl.add_theme_font_size_override("font_size", 11)
		stat_lbl.add_theme_color_override("font_color", KemetTheme.TURQUOISE)
		_wiki_content_vbox.add_child(stat_lbl)

		# Anno 1800-style theoretical chain balance (Production vs Industrial + Citizen Demand / min)
		var bal := CitizenNeedsSystem.get_item_balance_summary(_simulation, item_id)
		var prod_pm := float(bal["prod_per_min"])
		var ind_pm := float(bal["ind_demand_per_min"])
		var cit_pm := float(bal["citizen_demand_per_min"])
		var net_pm := float(bal["net_per_min"])
		if prod_pm > 0.0 or ind_pm > 0.0 or cit_pm > 0.0:
			var bal_panel := PanelContainer.new()
			var bal_border := Color(0.28, 0.82, 0.54, 0.80) if net_pm >= -0.05 else Color(0.92, 0.44, 0.32, 0.85)
			bal_panel.add_theme_stylebox_override("panel", KemetTheme.make_box(Color(0.055, 0.135, 0.215, 0.94), bal_border, 7, 1, 9, 6, 0))
			var bv := VBoxContainer.new()
			bv.add_theme_constant_override("separation", 2)
			bal_panel.add_child(bv)
			var b_hdr := Label.new()
			b_hdr.text = "Équilibre théorique des chaînes (façon Anno)"
			b_hdr.add_theme_font_size_override("font_size", 11)
			b_hdr.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
			bv.add_child(b_hdr)
			var b_det := Label.new()
			var cit_part := ("  •  Citoyens : -%.1f/m" % cit_pm) if cit_pm > 0.0 else ""
			b_det.text = "Production (%d bât.) : +%.1f/m  •  Ateliers (%d bât.) : -%.1f/m%s" % [
				int(bal["prod_buildings"]), prod_pm, int(bal["cons_buildings"]), ind_pm, cit_part
			]
			b_det.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b_det.add_theme_font_size_override("font_size", 10)
			b_det.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS)
			bv.add_child(b_det)
			var b_net := Label.new()
			var sign_s := "+" if net_pm >= 0.0 else ""
			b_net.text = "Bilan net théorique : %s%.1f / min" % [sign_s, net_pm]
			b_net.add_theme_font_size_override("font_size", 11)
			b_net.add_theme_color_override("font_color", Color(0.42, 0.92, 0.62) if net_pm >= -0.05 else Color(0.98, 0.52, 0.40))
			bv.add_child(b_net)
			_wiki_content_vbox.add_child(bal_panel)

	# --- SECTION 1: HOW TO OBTAIN ---
	_add_wiki_section_header("Comment l'obtenir")
	var found_source := false

	if NATURAL_SOURCES_FR.has(item_id):
		found_source = true
		_add_wiki_note("⛏ " + str(NATURAL_SOURCES_FR[item_id]))

	for bid in _registry.get_all_building_ids():
		var bd := _registry.get_building(bid)
		if bd == null:
			continue
		var recipes := _registry.get_recipes_for_building(bid)
		if recipes.is_empty():
			if bd.output_items.has(item_id):
				found_source = true
				_add_recipe_card(bd, bd.input_items, bd.output_items, bd.craft_time, "")
		else:
			for r in recipes:
				if r.output_items.has(item_id):
					found_source = true
					_add_recipe_card(bd, r.input_items, r.output_items, r.craft_time, r.display_name)

	# External trade imports
	if _simulation != null and _simulation.trade != null:
		for oid in _simulation.trade.TRADE_OFFERS:
			var off: Dictionary = _simulation.trade.TRADE_OFFERS[oid]
			if off.get("import_item", &"") == item_id:
				found_source = true
				_add_wiki_note("🐪 Commerce extérieur (%s) : %d %s → %d %s" % [
					str(off["partner_fr"]),
					int(off["export_qty"]),
					_registry.get_item_display_name(off["export_item"]),
					_simulation.kingdom_focus.trade_quantity(int(off["import_qty"])),
					item.display_name,
				])

	if not found_source:
		_add_wiki_note("Aucune source directe trouvée.")

	# --- SECTION 2: USED IN RECIPES / WORKSHOPS ---
	_add_wiki_section_header("Utilisée dans les ateliers & recettes")
	var found_use := false
	for bid in _registry.get_all_building_ids():
		var bd := _registry.get_building(bid)
		if bd == null:
			continue
		var recipes := _registry.get_recipes_for_building(bid)
		if recipes.is_empty():
			if bd.input_items.has(item_id):
				found_use = true
				_add_recipe_card(bd, bd.input_items, bd.output_items, bd.craft_time, "")
		else:
			for r in recipes:
				if r.input_items.has(item_id):
					found_use = true
					_add_recipe_card(bd, r.input_items, r.output_items, r.craft_time, r.display_name)
	if not found_use:
		_add_wiki_note("Non consommée directement par un atelier.")

	# --- SECTION 3: USED IN CONSTRUCTION / UPGRADES ---
	var build_uses: Array[BuildingData] = []
	for bid in _registry.get_all_building_ids():
		var bd := _registry.get_building(bid)
		if bd != null and (bd.build_cost.has(item_id) or bd.upgrade_cost.has(item_id)):
			build_uses.append(bd)
	if not build_uses.is_empty():
		_add_wiki_section_header("Construction & améliorations (%d)" % build_uses.size())
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 5)
		flow.add_theme_constant_override("v_separation", 4)
		_wiki_content_vbox.add_child(flow)
		for bd in build_uses:
			var qty := int(bd.build_cost.get(item_id, bd.upgrade_cost.get(item_id, 0)))
			_add_building_chip(flow, bd, "×%d" % qty)

	# --- SECTION 4: USED IN RESEARCH ---
	var tech_uses: Array[TechData] = []
	for tid in _registry.get_all_tech_ids():
		var td := _registry.get_tech(tid)
		if td != null and td.cost.has(item_id):
			tech_uses.append(td)
	if not tech_uses.is_empty():
		_add_wiki_section_header("Recherches technologiques (%d)" % tech_uses.size())
		var shown_t := 0
		for td in tech_uses:
			if shown_t >= 8:
				_add_wiki_note("… et %d autres technologies." % (tech_uses.size() - shown_t))
				break
			shown_t += 1
			var done := _simulation != null and _simulation.is_tech_unlocked(td.id)
			_add_wiki_note("%s [Ère %d] %s — %d %s" % ["✔" if done else "•", td.era, td.display_name, int(td.cost[item_id]), item.display_name])

	# --- SECTION 5: USED IN MONUMENTS ---
	var mon_uses: Array[BuildingData] = []
	for bid in _registry.get_all_building_ids():
		var bd := _registry.get_building(bid)
		if bd != null and bd.category == BuildingData.Category.MONUMENT and bd.accepted_items.has(item_id):
			mon_uses.append(bd)
	if not mon_uses.is_empty():
		_add_wiki_section_header("Monuments (%d)" % mon_uses.size())
		var mflow := HFlowContainer.new()
		mflow.add_theme_constant_override("h_separation", 5)
		mflow.add_theme_constant_override("v_separation", 4)
		_wiki_content_vbox.add_child(mflow)
		for bd in mon_uses:
			_add_building_chip(mflow, bd, "")


func _render_building_wiki(building_id: StringName) -> void:
	var bd := _registry.get_building(building_id)
	if bd == null:
		return

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	_wiki_content_vbox.add_child(top)

	var sp := TextureRect.new()
	sp.texture = AssetLibrary.get_building_sprite(bd.visual_style)
	sp.custom_minimum_size = Vector2(56, 56)
	sp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sp.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	top.add_child(sp)

	var head_vb := VBoxContainer.new()
	head_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(head_vb)

	var title := Label.new()
	title.text = bd.display_name
	title.add_theme_font_override("font", KemetTheme.get_title_font())
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT)
	head_vb.add_child(title)

	var meta := Label.new()
	meta.text = "%s • %d×%d • %s" % [bd.get_category_label_fr(), bd.footprint.x, bd.footprint.y, _placement_mode_fr(bd)]
	meta.add_theme_font_size_override("font_size", 11)
	meta.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	head_vb.add_child(meta)

	if not bd.tooltip.is_empty():
		_add_wiki_note(bd.tooltip)

	# Prerequisite tech
	if bd.required_tech_id != &"":
		var t_name := _registry.get_tech_display_name(bd.required_tech_id)
		var unlocked := _simulation != null and _simulation.is_tech_unlocked(bd.required_tech_id)
		_add_wiki_note("%s Technologie requise : %s" % ["✔ Débloqué —" if unlocked else "🔒 Verrouillé —", t_name])
	else:
		var availability := "✔ Disponible dès le début de partie."
		for step in SimulationEngine.OPENING_STEPS:
			if step[2] == building_id:
				availability = "Objectif de production • %d × %s" % [step[1], _registry.get_item_display_name(step[0])]
		_add_wiki_note(availability)
	if building_id in [&"clay_extractor", &"brick_workshop"]:
		_add_wiki_note("Premier exemplaire gratuit. Le coût indiqué concerne les suivants.")

	# Build cost
	if not bd.build_cost.is_empty():
		_add_wiki_section_header("Coût de construction")
		var cflow := HFlowContainer.new()
		cflow.add_theme_constant_override("h_separation", 5)
		cflow.add_theme_constant_override("v_separation", 4)
		_wiki_content_vbox.add_child(cflow)
		for k in bd.build_cost:
			_add_item_chip(cflow, StringName(k), int(bd.build_cost[k]))

	# Upgrade target
	if bd.upgrade_to_id != &"":
		var upg := _registry.get_building(bd.upgrade_to_id)
		if upg != null:
			_add_wiki_section_header("Amélioration possible")
			var uflow := HFlowContainer.new()
			uflow.add_theme_constant_override("h_separation", 5)
			uflow.add_theme_constant_override("v_separation", 4)
			_wiki_content_vbox.add_child(uflow)
			_add_building_chip(uflow, upg, "⬆")
			for k in bd.upgrade_cost:
				_add_item_chip(uflow, StringName(k), int(bd.upgrade_cost[k]))

	# Recipes / Production
	var recipes := _registry.get_recipes_for_building(building_id)
	if not recipes.is_empty() or not bd.output_items.is_empty() or not bd.input_items.is_empty():
		_add_wiki_section_header("Production & Recettes")
		if recipes.is_empty():
			_add_recipe_card(bd, bd.input_items, bd.output_items, bd.craft_time, "")
		else:
			for r in recipes:
				_add_recipe_card(bd, r.input_items, r.output_items, r.craft_time, r.display_name)

	# Special stats (Housing, Research, Defense, Monuments)
	if bd.housing_capacity > 0:
		_add_wiki_note("👷 Main-d'œuvre fournie : +%d ouvriers" % bd.housing_capacity)
	if bd.research_rate_per_min > 0.0:
		_add_wiki_note("📜 Cadence de recherche : %.0f packs/min" % bd.research_rate_per_min)
	if bd.defense_radius > 0.0:
		_add_wiki_note("🛡 Rayon défensif : %.0f cases • Puissance : %.1f" % [bd.defense_radius, bd.defense_power])
	if bd.category == BuildingData.Category.MONUMENT and not bd.tier_requirements.is_empty():
		_add_wiki_section_header("Étapes monumentales (%d)" % bd.tier_requirements.size())
		for i in range(bd.tier_requirements.size()):
			var stage_name := bd.tier_names[i] if i < bd.tier_names.size() else "Palier %d" % (i + 1)
			_add_wiki_note("Palier %d — %s :" % [i + 1, stage_name])
			var sflow := HFlowContainer.new()
			sflow.add_theme_constant_override("h_separation", 5)
			sflow.add_theme_constant_override("v_separation", 4)
			_wiki_content_vbox.add_child(sflow)
			var reqs: Dictionary = bd.tier_requirements[i]
			for k in reqs:
				_add_item_chip(sflow, StringName(k), int(reqs[k]))


func _add_wiki_section_header(text: String) -> void:
	var lbl := Label.new()
	lbl.text = text.to_upper()
	lbl.add_theme_font_override("font", KemetTheme.get_title_font())
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	_wiki_content_vbox.add_child(lbl)


func _add_wiki_note(text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS)
	_wiki_content_vbox.add_child(lbl)


func _add_recipe_card(bd: BuildingData, inputs: Dictionary, outputs: Dictionary, craft_time: float, recipe_name: String) -> void:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", KemetTheme.make_box(KemetTheme.LAPIS_DEEP.lightened(0.06), KemetTheme.GOLD_DIM.darkened(0.25), 6, 1, 8, 6, 0))
	_wiki_content_vbox.add_child(box)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	box.add_child(vb)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 6)
	vb.add_child(hdr)
	_add_building_chip(hdr, bd, "")
	if not recipe_name.is_empty():
		var rn := Label.new()
		rn.text = recipe_name
		rn.add_theme_font_size_override("font_size", 10)
		rn.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS_MUTED)
		hdr.add_child(rn)
	if craft_time > 0.0:
		var out_sum := 0
		for ok in outputs:
			out_sum += int(outputs[ok])
		var per_min := float(out_sum) * (60.0 / craft_time) if out_sum > 0 else (60.0 / craft_time)
		var ct := Label.new()
		ct.text = "%.1fs · %.1f/min" % [craft_time, per_min]
		ct.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		ct.add_theme_font_size_override("font_size", 10)
		ct.add_theme_color_override("font_color", KemetTheme.TURQUOISE)
		hdr.add_child(ct)

	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 4)
	flow.add_theme_constant_override("v_separation", 4)
	vb.add_child(flow)

	if inputs.is_empty():
		var ext_l := Label.new()
		ext_l.text = "Extraction"
		ext_l.add_theme_font_size_override("font_size", 11)
		ext_l.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS_MUTED)
		flow.add_child(ext_l)
	else:
		for k in inputs:
			_add_item_chip(flow, StringName(k), int(inputs[k]))

	if not outputs.is_empty():
		var arr := Label.new()
		arr.text = " → "
		arr.add_theme_font_size_override("font_size", 12)
		arr.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
		flow.add_child(arr)
		for k in outputs:
			_add_item_chip(flow, StringName(k), int(outputs[k]))


func _add_item_chip(parent: Control, item_id: StringName, qty: int) -> void:
	var item := _registry.get_item(item_id)
	var btn := Button.new()
	btn.text = "%d %s" % [qty, item.display_name if item != null else String(item_id)]
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_size_override("font_size", 11)
	if item != null:
		btn.icon = _icon_fn.call(item, 16) if _icon_fn.is_valid() else AssetLibrary.get_resource_icon(item_id)
	var cap_id := item_id
	btn.pressed.connect(func() -> void:
		open_item_wiki(cap_id)
	)
	parent.add_child(btn)


func _add_building_chip(parent: Control, bd: BuildingData, suffix: String) -> void:
	var unlocked := _simulation == null or _simulation.is_building_unlocked(bd.id)
	var btn := Button.new()
	var prefix := "" if unlocked else "🔒 "
	btn.text = "%s%s%s" % [prefix, bd.display_name, (" " + suffix) if not suffix.is_empty() else ""]
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_size_override("font_size", 11)
	btn.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT if unlocked else KemetTheme.TEXT_ON_LAPIS_MUTED)
	var cap_bid := bd.id
	btn.pressed.connect(func() -> void:
		open_building_wiki(cap_bid)
	)
	parent.add_child(btn)


func _placement_mode_fr(bd: BuildingData) -> String:
	match bd.placement_mode:
		BuildingData.PlacementMode.NEAR_OR_ON_DEPOSIT:
			return "Près d'un gisement (%s)" % _registry.get_item_display_name(bd.required_deposit_id)
		BuildingData.PlacementMode.ADJACENT_TO_WATER:
			return "Au bord du Nil"
		BuildingData.PlacementMode.NEAR_WATER:
			return "Près du Nil"
		BuildingData.PlacementMode.ADJACENT_TO_FOG:
			return "En bordure de brouillard"
	return "Terrain libre"

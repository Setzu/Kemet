class_name InspectorLogisticsSection
extends VBoxContainer

## Modular Inspector section with clean progressive disclosure (Anno / Timberborn style):
## - Alternative Recipe Selector (shown only when >1 recipe exists)
## - Readable Building Telemetry
## - Collapsible Warehouse Filters & Thresholds (hidden by default for clarity)
## - Clean Auto / Custom Distribution switcher:
##   * Auto (default): 1-line summary, zero dropdown clutter!
##   * Custom: clearly labeled "Envoyer vers" / "Recevoir de" with removable chips + collapsible dedicated route creator.

signal config_changed(message_fr: String)

const LogisticsCfgScript := preload("res://scripts/core/systems/logistics_config.gd")
const LogisticsRtScript := preload("res://scripts/core/systems/logistics_route.gd")

var _simulation: SimulationEngine = null
var _registry: DataRegistry = null
var _building_id: int = -1

# Recipe selector
var _recipe_box: VBoxContainer
var _recipe_opt: OptionButton

# Telemetry
var _telemetry_lbl: Label

# Warehouse section
var _wh_box: VBoxContainer
var _wh_mode_btns: Dictionary = {}
var _wh_adv_toggle_btn: Button
var _wh_adv_box: VBoxContainer
var _wh_preset_opt: OptionButton
var _wh_item_opt: OptionButton
var _wh_allow_chk: CheckBox
var _wh_min_spin: SpinBox
var _wh_max_spin: SpinBox
var _wh_res_spin: SpinBox

# Distribution & Routes section
var _dist_box: VBoxContainer
var _dist_auto_btn: Button
var _dist_custom_btn: Button
var _dist_auto_hint: Label
var _custom_box: VBoxContainer
var _pref_dest_opt: OptionButton
var _pref_dest_chips: VBoxContainer
var _pref_sup_section: VBoxContainer
var _pref_sup_opt: OptionButton
var _pref_sup_chips: VBoxContainer
var _route_toggle_btn: Button
var _route_creator_box: VBoxContainer
var _route_dest_opt: OptionButton
var _route_item_opt: OptionButton
var _route_target_spin: SpinBox
var _route_dep_opt: OptionButton
var _routes_vbox: VBoxContainer
var _syncing: bool = false


func _init() -> void:
	add_theme_constant_override("separation", 5)
	_build_ui()


func _build_ui() -> void:
	# 1. Recipe selector
	_recipe_box = VBoxContainer.new()
	_recipe_box.visible = false
	_recipe_box.add_theme_constant_override("separation", 4)
	add_child(_recipe_box)

	_recipe_box.add_child(_make_hdr("RECETTE ACTIVE"))

	_recipe_opt = OptionButton.new()
	_recipe_opt.focus_mode = Control.FOCUS_NONE
	_recipe_opt.item_selected.connect(_on_recipe_selected)
	_recipe_box.add_child(_recipe_opt)

	# 2. Readable Telemetry line
	_telemetry_lbl = Label.new()
	_telemetry_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_telemetry_lbl.add_theme_font_size_override("font_size", 11)
	_telemetry_lbl.add_theme_color_override("font_color", Color(0.76, 0.86, 0.92))
	add_child(_telemetry_lbl)

	# 3. Warehouse configuration (clean mode bar + collapsible advanced filters)
	_wh_box = VBoxContainer.new()
	_wh_box.visible = false
	_wh_box.add_theme_constant_override("separation", 5)
	add_child(_wh_box)

	_wh_box.add_child(KemetTheme.make_ornament_divider(KemetTheme.GOLD_DIM))
	_wh_box.add_child(_make_hdr("GESTION DE L'ENTREPÔT"))

	var mode_hb := HBoxContainer.new()
	mode_hb.add_theme_constant_override("separation", 4)
	_wh_box.add_child(mode_hb)
	for pair in [
		[LogisticsCfgScript.WarehouseMode.BIDIRECTIONAL, "Entrée & Sortie"],
		[LogisticsCfgScript.WarehouseMode.IMPORT_ONLY, "Réception"],
		[LogisticsCfgScript.WarehouseMode.EXPORT_ONLY, "Expédition"],
	]:
		var btn := Button.new()
		btn.text = str(pair[1])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 10)
		var m_val := int(pair[0])
		btn.pressed.connect(func() -> void:
			if _simulation != null and _simulation.set_warehouse_mode(_building_id, m_val):
				config_changed.emit("Mode entrepôt : %s" % LogisticsCfgScript.get_warehouse_mode_label_fr(m_val))
		)
		mode_hb.add_child(btn)
		_wh_mode_btns[m_val] = btn

	_wh_adv_toggle_btn = Button.new()
	_wh_adv_toggle_btn.text = "▸ Filtres & seuils par ressource"
	_wh_adv_toggle_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_wh_adv_toggle_btn.focus_mode = Control.FOCUS_NONE
	_wh_adv_toggle_btn.add_theme_font_size_override("font_size", 11)
	_wh_adv_toggle_btn.pressed.connect(func() -> void:
		_wh_adv_box.visible = not _wh_adv_box.visible
		_wh_adv_toggle_btn.text = ("▾ " if _wh_adv_box.visible else "▸ ") + "Filtres & seuils par ressource"
	)
	_wh_box.add_child(_wh_adv_toggle_btn)

	_wh_adv_box = VBoxContainer.new()
	_wh_adv_box.visible = false
	_wh_adv_box.add_theme_constant_override("separation", 5)
	_wh_box.add_child(_wh_adv_box)

	var preset_hb := HBoxContainer.new()
	preset_hb.add_theme_constant_override("separation", 4)
	_wh_adv_box.add_child(preset_hb)
	_wh_preset_opt = OptionButton.new()
	_wh_preset_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wh_preset_opt.focus_mode = Control.FOCUS_NONE
	for pid in [&"balanced", &"construction_depot", &"raw_materials", &"import_hub", &"export_hub"]:
		_wh_preset_opt.add_item(LogisticsCfgScript.get_preset_label_fr(pid))
		_wh_preset_opt.set_item_metadata(_wh_preset_opt.item_count - 1, pid)
	preset_hb.add_child(_wh_preset_opt)

	var apply_preset_btn := Button.new()
	apply_preset_btn.text = "Appliquer"
	apply_preset_btn.focus_mode = Control.FOCUS_NONE
	apply_preset_btn.add_theme_font_size_override("font_size", 10)
	apply_preset_btn.pressed.connect(func() -> void:
		if _simulation == null or _wh_preset_opt.selected < 0:
			return
		var pid: StringName = _wh_preset_opt.get_item_metadata(_wh_preset_opt.selected)
		if _simulation.apply_warehouse_preset(_building_id, pid):
			config_changed.emit("Préréglage appliqué : %s" % LogisticsCfgScript.get_preset_label_fr(pid))
	)
	preset_hb.add_child(apply_preset_btn)

	_wh_item_opt = OptionButton.new()
	_wh_item_opt.focus_mode = Control.FOCUS_NONE
	_wh_item_opt.item_selected.connect(func(_idx: int) -> void:
		_sync_wh_item_fields()
	)
	_wh_adv_box.add_child(_wh_item_opt)

	_wh_allow_chk = CheckBox.new()
	_wh_allow_chk.text = "Autoriser cette ressource"
	_wh_allow_chk.focus_mode = Control.FOCUS_NONE
	_wh_allow_chk.add_theme_font_size_override("font_size", 11)
	_wh_adv_box.add_child(_wh_allow_chk)

	var limits_grid := GridContainer.new()
	limits_grid.columns = 2
	limits_grid.add_theme_constant_override("h_separation", 6)
	limits_grid.add_theme_constant_override("v_separation", 3)
	_wh_adv_box.add_child(limits_grid)

	_wh_min_spin = _add_spin_row(limits_grid, "Stock min souhaité :", 0, 500)
	_wh_max_spin = _add_spin_row(limits_grid, "Stock max autorisé :", 0, 500)
	_wh_res_spin = _add_spin_row(limits_grid, "Réserve (non exportée) :", 0, 500)

	var apply_item_btn := Button.new()
	apply_item_btn.text = "Enregistrer ce filtre"
	apply_item_btn.focus_mode = Control.FOCUS_NONE
	apply_item_btn.add_theme_font_size_override("font_size", 11)
	apply_item_btn.pressed.connect(_on_apply_wh_item_rule)
	_wh_adv_box.add_child(apply_item_btn)

	# 4. Distribution & Routes (Progressive Disclosure!)
	_dist_box = VBoxContainer.new()
	_dist_box.visible = false
	_dist_box.add_theme_constant_override("separation", 5)
	add_child(_dist_box)

	_dist_box.add_child(KemetTheme.make_ornament_divider(KemetTheme.GOLD_DIM))
	_dist_box.add_child(_make_hdr("LOGISTIQUE"))

	var dist_hb := HBoxContainer.new()
	dist_hb.add_theme_constant_override("separation", 6)
	_dist_box.add_child(dist_hb)

	_dist_auto_btn = Button.new()
	_dist_auto_btn.text = "Automatique"
	_dist_auto_btn.tooltip_text = "Les porteurs livrent automatiquement à l'atelier ou l'entrepôt le plus proche."
	_dist_auto_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dist_auto_btn.focus_mode = Control.FOCUS_NONE
	_dist_auto_btn.add_theme_font_size_override("font_size", 11)
	_dist_auto_btn.pressed.connect(func() -> void:
		if _simulation != null and _simulation.set_building_distribution_mode(_building_id, LogisticsCfgScript.DistributionMode.AUTO):
			config_changed.emit("Logistique : Automatique")
	)
	dist_hb.add_child(_dist_auto_btn)

	_dist_custom_btn = Button.new()
	_dist_custom_btn.text = "Ciblé (avancé)"
	_dist_custom_btn.tooltip_text = "Choisissez manuellement quels bâtiments approvisionner ou recevoir."
	_dist_custom_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dist_custom_btn.focus_mode = Control.FOCUS_NONE
	_dist_custom_btn.add_theme_font_size_override("font_size", 11)
	_dist_custom_btn.pressed.connect(func() -> void:
		if _simulation != null and _simulation.set_building_distribution_mode(_building_id, LogisticsCfgScript.DistributionMode.CUSTOM):
			config_changed.emit("Logistique : Ciblée")
	)
	dist_hb.add_child(_dist_custom_btn)

	_dist_auto_hint = Label.new()
	_dist_auto_hint.text = "✓ Livraison automatique vers l'atelier ou l'entrepôt le plus proche."
	_dist_auto_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dist_auto_hint.add_theme_font_size_override("font_size", 11)
	_dist_auto_hint.add_theme_color_override("font_color", Color(0.74, 0.88, 0.78))
	_dist_box.add_child(_dist_auto_hint)

	# Custom-only sub-panel (hidden in Auto mode so the inspector stays crystal clear!)
	_custom_box = VBoxContainer.new()
	_custom_box.visible = false
	_custom_box.add_theme_constant_override("separation", 6)
	_dist_box.add_child(_custom_box)

	# 4a. Send only to...
	_custom_box.add_child(_make_sub_lbl("Envoyer la production vers :"))
	var pref_d_hb := HBoxContainer.new()
	pref_d_hb.add_theme_constant_override("separation", 4)
	_custom_box.add_child(pref_d_hb)
	_pref_dest_opt = OptionButton.new()
	_pref_dest_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pref_dest_opt.focus_mode = Control.FOCUS_NONE
	pref_d_hb.add_child(_pref_dest_opt)
	var add_pd_btn := Button.new()
	add_pd_btn.text = "+ Ajouter"
	add_pd_btn.tooltip_text = "Restreindre la livraison à ce bâtiment"
	add_pd_btn.focus_mode = Control.FOCUS_NONE
	add_pd_btn.add_theme_font_size_override("font_size", 10)
	add_pd_btn.pressed.connect(func() -> void:
		if _simulation == null or not _simulation.buildings.has(_building_id) or _pref_dest_opt.selected < 0:
			return
		var did := int(_pref_dest_opt.get_item_metadata(_pref_dest_opt.selected))
		var b: BuildingInstance = _simulation.buildings[_building_id]
		if did > 0 and not b.logistics.preferred_destinations.has(did):
			b.logistics.preferred_destinations.append(did)
			_refresh_preferred_chips(b)
			config_changed.emit("Destination ajoutée (#%d)" % did)
	)
	pref_d_hb.add_child(add_pd_btn)

	_pref_dest_chips = VBoxContainer.new()
	_pref_dest_chips.add_theme_constant_override("separation", 2)
	_custom_box.add_child(_pref_dest_chips)

	# 4b. Receive only from... (hidden on extractors with no inputs!)
	_pref_sup_section = VBoxContainer.new()
	_pref_sup_section.add_theme_constant_override("separation", 4)
	_custom_box.add_child(_pref_sup_section)

	_pref_sup_section.add_child(_make_sub_lbl("Recevoir les ingrédients depuis :"))
	var pref_s_hb := HBoxContainer.new()
	pref_s_hb.add_theme_constant_override("separation", 4)
	_pref_sup_section.add_child(pref_s_hb)
	_pref_sup_opt = OptionButton.new()
	_pref_sup_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pref_sup_opt.focus_mode = Control.FOCUS_NONE
	pref_s_hb.add_child(_pref_sup_opt)
	var add_ps_btn := Button.new()
	add_ps_btn.text = "+ Ajouter"
	add_ps_btn.tooltip_text = "N'accepter que les livraisons venant de ce fournisseur"
	add_ps_btn.focus_mode = Control.FOCUS_NONE
	add_ps_btn.add_theme_font_size_override("font_size", 10)
	add_ps_btn.pressed.connect(func() -> void:
		if _simulation == null or not _simulation.buildings.has(_building_id) or _pref_sup_opt.selected < 0:
			return
		var sid := int(_pref_sup_opt.get_item_metadata(_pref_sup_opt.selected))
		var b: BuildingInstance = _simulation.buildings[_building_id]
		if sid > 0 and not b.logistics.preferred_suppliers.has(sid):
			b.logistics.preferred_suppliers.append(sid)
			_refresh_preferred_chips(b)
			config_changed.emit("Fournisseur ajouté (#%d)" % sid)
	)
	pref_s_hb.add_child(add_ps_btn)

	_pref_sup_chips = VBoxContainer.new()
	_pref_sup_chips.add_theme_constant_override("separation", 2)
	_pref_sup_section.add_child(_pref_sup_chips)

	# 4c. Collapsible Dedicated Route Creator
	_route_toggle_btn = Button.new()
	_route_toggle_btn.text = "▸ Créer une route dédiée (optionnel)"
	_route_toggle_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_route_toggle_btn.focus_mode = Control.FOCUS_NONE
	_route_toggle_btn.add_theme_font_size_override("font_size", 10)
	_route_toggle_btn.pressed.connect(func() -> void:
		_route_creator_box.visible = not _route_creator_box.visible
		_route_toggle_btn.text = ("▾ " if _route_creator_box.visible else "▸ ") + "Créer une route dédiée (optionnel)"
	)
	_custom_box.add_child(_route_toggle_btn)

	_route_creator_box = VBoxContainer.new()
	_route_creator_box.visible = false
	_route_creator_box.add_theme_constant_override("separation", 4)
	_custom_box.add_child(_route_creator_box)

	_route_creator_box.add_child(_make_sub_lbl("Destination de la route :"))
	_route_dest_opt = OptionButton.new()
	_route_dest_opt.focus_mode = Control.FOCUS_NONE
	_route_creator_box.add_child(_route_dest_opt)

	var r_row2 := HBoxContainer.new()
	r_row2.add_theme_constant_override("separation", 4)
	_route_creator_box.add_child(r_row2)

	_route_item_opt = OptionButton.new()
	_route_item_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_route_item_opt.focus_mode = Control.FOCUS_NONE
	r_row2.add_child(_route_item_opt)

	_route_target_spin = SpinBox.new()
	_route_target_spin.min_value = 0
	_route_target_spin.max_value = 500
	_route_target_spin.prefix = "Max:"
	_route_target_spin.tooltip_text = "Quantité cible à maintenir à destination (0 = illimité)"
	_route_target_spin.custom_minimum_size = Vector2(88, 0)
	r_row2.add_child(_route_target_spin)

	var r_row3 := HBoxContainer.new()
	r_row3.add_theme_constant_override("separation", 4)
	_route_creator_box.add_child(r_row3)

	_route_dep_opt = OptionButton.new()
	_route_dep_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_route_dep_opt.focus_mode = Control.FOCUS_NONE
	_route_dep_opt.add_item("Départ immédiat")
	_route_dep_opt.add_item("Attendre charge pleine")
	_route_dep_opt.add_item("Surplus au-dessus réserve")
	r_row3.add_child(_route_dep_opt)

	var add_route_btn := Button.new()
	add_route_btn.text = "+ Créer"
	add_route_btn.focus_mode = Control.FOCUS_NONE
	add_route_btn.add_theme_font_size_override("font_size", 10)
	add_route_btn.pressed.connect(_on_create_route_pressed)
	r_row3.add_child(add_route_btn)

	_routes_vbox = VBoxContainer.new()
	_routes_vbox.add_theme_constant_override("separation", 3)
	_dist_box.add_child(_routes_vbox)


func _make_hdr(txt: String) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_override("font", KemetTheme.get_title_font())
	l.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	l.add_theme_font_size_override("font_size", 10)
	return l


func _make_sub_lbl(txt: String) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", 10)
	l.add_theme_color_override("font_color", Color(0.86, 0.82, 0.72))
	return l


func _add_spin_row(grid: GridContainer, label_txt: String, min_v: float, max_v: float) -> SpinBox:
	var l := Label.new()
	l.text = label_txt
	l.add_theme_font_size_override("font_size", 10)
	l.add_theme_color_override("font_color", KemetTheme.IVORY_LIGHT)
	grid.add_child(l)
	var sp := SpinBox.new()
	sp.min_value = min_v
	sp.max_value = max_v
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(sp)
	return sp


func sync_building(sim: SimulationEngine, reg: DataRegistry, b: BuildingInstance) -> void:
	_simulation = sim
	_registry = reg
	if b == null or sim == null or reg == null:
		visible = false
		_building_id = -1
		return
	visible = true
	var switched := (_building_id != b.id)
	_building_id = b.id
	_syncing = true

	# 1. Recipes
	var recs := reg.get_recipes_for_building(b.data.id)
	_recipe_box.visible = (not b.is_under_construction) and recs.size() > 1
	if _recipe_box.visible and switched:
		_recipe_opt.clear()
		var sel_i := 0
		for i in range(recs.size()):
			var rec: Resource = recs[i]
			var unlocked := sim.is_tech_unlocked(rec.required_tech_id)
			_recipe_opt.add_item(rec.display_name + ("" if unlocked else " [Verrouillé]"))
			_recipe_opt.set_item_metadata(i, rec.id)
			_recipe_opt.set_item_disabled(i, not unlocked)
			if b.active_recipe != null and b.active_recipe.id == rec.id:
				sel_i = i
		_recipe_opt.select(sel_i)

	# 2. Readable Telemetry
	if not b.is_under_construction and (b.data.category == BuildingData.Category.EXTRACTION or b.data.category == BuildingData.Category.PRODUCTION):
		var st := sim.get_building_statistics(b.id)
		_telemetry_lbl.visible = true
		_telemetry_lbl.text = "Rendement : %d %% • Attente entrée : %d %% • Sortie pleine : %d %%" % [
			int(round(float(st.get("activity_ratio", 0.0)) * 100.0)),
			int(round(float(st.get("starved_ratio", 0.0)) * 100.0)),
			int(round(float(st.get("blocked_ratio", 0.0)) * 100.0)),
		]
	else:
		_telemetry_lbl.visible = false

	# 3. Warehouse section
	var is_wh := (b.data.category == BuildingData.Category.STORAGE and not b.is_under_construction)
	_wh_box.visible = is_wh
	if is_wh:
		for m_val in _wh_mode_btns:
			(_wh_mode_btns[m_val] as Button).theme_type_variation = &"GoldAction" if (b.logistics.warehouse_mode == m_val) else &""
		if switched or _wh_item_opt.item_count == 0:
			_wh_item_opt.clear()
			for iid in reg.get_all_item_ids():
				var it := reg.get_item(iid)
				if it != null:
					_wh_item_opt.add_item(reg.get_item_display_name(iid))
					_wh_item_opt.set_item_metadata(_wh_item_opt.item_count - 1, iid)
		if switched or _wh_max_spin.max_value != b.get_effective_storage_capacity():
			_sync_wh_item_fields()

	# 4. Distribution & Routes (hidden for Anno shared warehouses — unified kingdom pool!)
	var can_route := (not b.is_under_construction) and (not b.is_shared_warehouse()) and (b.data.worker_capacity > 0 or is_wh)
	_dist_box.visible = can_route
	if can_route:
		var is_auto := b.logistics.distribution_mode == LogisticsCfgScript.DistributionMode.AUTO
		_dist_auto_btn.theme_type_variation = &"GoldAction" if is_auto else &""
		_dist_custom_btn.theme_type_variation = &"GoldAction" if not is_auto else &""
		_dist_auto_hint.visible = is_auto
		_custom_box.visible = not is_auto
		_pref_sup_section.visible = not b.get_active_inputs().is_empty()
		if switched:
			_populate_route_dropdowns(b)
		if not is_auto:
			_refresh_preferred_chips(b)
		_refresh_building_routes_list()

	_syncing = false


func _refresh_preferred_chips(b: BuildingInstance) -> void:
	for c in _pref_dest_chips.get_children():
		c.queue_free()
	for did in b.logistics.preferred_destinations:
		var ob: BuildingInstance = _simulation.buildings.get(int(did), null)
		var nm := ("%s #%d" % [ob.data.short_label, ob.id]) if ob != null else "#%d" % int(did)
		_add_chip(_pref_dest_chips, "→ %s" % nm, func() -> void:
			b.logistics.preferred_destinations.erase(did)
			_refresh_preferred_chips(b)
			config_changed.emit("Destination retirée")
		)
	for c in _pref_sup_chips.get_children():
		c.queue_free()
	for sid in b.logistics.preferred_suppliers:
		var ob: BuildingInstance = _simulation.buildings.get(int(sid), null)
		var nm := ("%s #%d" % [ob.data.short_label, ob.id]) if ob != null else "#%d" % int(sid)
		_add_chip(_pref_sup_chips, "← %s" % nm, func() -> void:
			b.logistics.preferred_suppliers.erase(sid)
			_refresh_preferred_chips(b)
			config_changed.emit("Fournisseur retiré")
		)


func _add_chip(parent: VBoxContainer, txt: String, on_remove: Callable) -> void:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	parent.add_child(hb)
	var lbl := Label.new()
	lbl.text = txt
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	hb.add_child(lbl)
	var del := Button.new()
	del.text = "✕"
	del.focus_mode = Control.FOCUS_NONE
	del.custom_minimum_size = Vector2(22, 20)
	del.pressed.connect(on_remove)
	hb.add_child(del)


func _sync_wh_item_fields() -> void:
	if _simulation == null or not _simulation.buildings.has(_building_id) or _wh_item_opt.selected < 0:
		return
	var b: BuildingInstance = _simulation.buildings[_building_id]
	var iid: StringName = _wh_item_opt.get_item_metadata(_wh_item_opt.selected)
	for spin in [_wh_min_spin, _wh_max_spin, _wh_res_spin]:
		spin.max_value = b.get_effective_storage_capacity()
	_wh_allow_chk.button_pressed = b.logistics.is_item_allowed_in_warehouse(iid)
	_wh_min_spin.value = float(int(b.logistics.min_desired.get(iid, 0)))
	_wh_max_spin.value = float(b.logistics.get_warehouse_max_for_item(iid, b.get_effective_storage_capacity()))
	_wh_res_spin.value = float(int(b.logistics.min_reserve.get(iid, 0)))


func _on_apply_wh_item_rule() -> void:
	if _simulation == null or not _simulation.buildings.has(_building_id) or _wh_item_opt.selected < 0:
		return
	var b: BuildingInstance = _simulation.buildings[_building_id]
	var iid: StringName = _wh_item_opt.get_item_metadata(_wh_item_opt.selected)
	if _wh_allow_chk.button_pressed:
		b.logistics.forbidden_items.erase(iid)
		if not b.logistics.allowed_items.is_empty() and not b.logistics.allowed_items.has(iid):
			b.logistics.allowed_items.append(iid)
	else:
		if not b.logistics.forbidden_items.has(iid):
			b.logistics.forbidden_items.append(iid)
		b.logistics.allowed_items.erase(iid)
	b.logistics.min_desired[iid] = int(_wh_min_spin.value)
	if int(_wh_max_spin.value) == b.get_effective_storage_capacity():
		b.logistics.max_allowed.erase(iid)
	else:
		b.logistics.max_allowed[iid] = int(_wh_max_spin.value)
	b.logistics.min_reserve[iid] = int(_wh_res_spin.value)
	_simulation.sim_index.mark_consumers_changed()
	config_changed.emit("Filtre enregistré pour %s" % _registry.get_item_display_name(iid))


func _populate_route_dropdowns(b: BuildingInstance) -> void:
	for opt in [_pref_dest_opt, _pref_sup_opt, _route_dest_opt]:
		opt.clear()
	for other_id in _simulation.buildings:
		if int(other_id) == b.id:
			continue
		var ob: BuildingInstance = _simulation.buildings[other_id]
		if ob.is_under_construction:
			continue
		var label := "%s #%d" % [ob.data.display_name, ob.id]
		for opt in [_pref_dest_opt, _pref_sup_opt, _route_dest_opt]:
			opt.add_item(label)
			opt.set_item_metadata(opt.item_count - 1, ob.id)

	_route_item_opt.clear()
	_route_item_opt.add_item("Toutes ressources")
	_route_item_opt.set_item_metadata(0, &"")
	for iid in _registry.get_all_item_ids():
		var it := _registry.get_item(iid)
		if it != null:
			_route_item_opt.add_item(_registry.get_item_display_name(iid))
			_route_item_opt.set_item_metadata(_route_item_opt.item_count - 1, iid)


func _on_recipe_selected(idx: int) -> void:
	if _syncing or _simulation == null or idx < 0:
		return
	var rid: StringName = _recipe_opt.get_item_metadata(idx)
	if _simulation.set_building_recipe(_building_id, rid):
		config_changed.emit("Recette changée !")


func _on_create_route_pressed() -> void:
	if _simulation == null or _route_dest_opt.selected < 0:
		return
	var dst_id := int(_route_dest_opt.get_item_metadata(_route_dest_opt.selected))
	var items_arr: Array[StringName] = []
	if _route_item_opt.selected > 0:
		var iid: StringName = _route_item_opt.get_item_metadata(_route_item_opt.selected)
		if iid != &"":
			items_arr.append(iid)
	var res := _simulation.create_logistics_route(
		_building_id,
		dst_id,
		items_arr,
		int(_route_target_spin.value),
		BuildingInstance.Priority.NORMAL,
		LogisticsRtScript.TransportMode.AUTO,
		maxi(0, _route_dep_opt.selected)
	)
	if bool(res["ok"]):
		config_changed.emit("Route dédiée créée !")
		_refresh_building_routes_list()
	else:
		config_changed.emit(str(res["reason_fr"]))


func _refresh_building_routes_list() -> void:
	for c in _routes_vbox.get_children():
		c.queue_free()
	var routes := _simulation.get_routes_for_building(_building_id)
	for r in routes:
		var orig_b: BuildingInstance = _simulation.buildings.get(r.origin_id, null)
		var dst_b: BuildingInstance = _simulation.buildings.get(r.destination_id, null)
		if orig_b == null or dst_b == null:
			continue
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 4)
		_routes_vbox.add_child(hb)

		var lbl := Label.new()
		lbl.text = "%s → %s%s" % [
			orig_b.data.short_label,
			dst_b.data.short_label,
			(" (max %d)" % r.target_quantity) if r.target_quantity > 0 else "",
		]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 10)
		lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
		hb.add_child(lbl)

		var del := Button.new()
		del.text = "✕"
		del.focus_mode = Control.FOCUS_NONE
		del.custom_minimum_size = Vector2(22, 20)
		var captured_id: int = r.id
		del.pressed.connect(func() -> void:
			_simulation.remove_logistics_route(captured_id)
			_refresh_building_routes_list()
			config_changed.emit("Route supprimée")
		)
		hb.add_child(del)

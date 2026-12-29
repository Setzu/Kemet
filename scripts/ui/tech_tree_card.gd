class_name TechTreeCard
extends PanelContainer

## Compact Civilization VI-inspired illustrated technology card for Kemet's
## vertical "Maison de Vie" tech tree.
## Shows only essential info: illustration, name, state, cost, and progress bar.
## Detailed descriptions and unlocks live in the right-hand details sidebar.

signal card_selected(tech_id: StringName)
signal card_activated(tech_id: StringName)
signal card_hovered(tech_id: StringName)
signal card_unhovered(tech_id: StringName)

enum VisualState {
	LOCKED,
	INSUFFICIENT,
	AVAILABLE,
	READY,
	ACTIVE,
	UNLOCKED,
}

enum HighlightMode {
	NORMAL,
	SELECTED,
	PREREQ,
	DEPENDENT,
	DIMMED,
}

const CARD_SIZE := Vector2(226.0, 90.0)

var tech_id: StringName = &""
var visual_state: int = VisualState.LOCKED
var highlight_mode: int = HighlightMode.NORMAL

var _is_hovered: bool = false
var _icon_frame: PanelContainer
var _icon_rect: TextureRect
var _icon_badge: Label
var _title_lbl: Label
var _state_pill: PanelContainer
var _state_lbl: Label
var _cost_flow: HFlowContainer
var _progress_bar: ProgressBar
var _pulse_time: float = 0.0

static var _styles_ready: bool = false
static var _style_locked: StyleBoxFlat
static var _style_insufficient: StyleBoxFlat
static var _style_available: StyleBoxFlat
static var _style_ready: StyleBoxFlat
static var _style_active: StyleBoxFlat
static var _style_unlocked: StyleBoxFlat
static var _style_selected_ring: StyleBoxFlat
static var _style_prereq_ring: StyleBoxFlat
static var _style_dependent_ring: StyleBoxFlat
static var _style_icon_frame_normal: StyleBoxFlat
static var _style_icon_frame_gold: StyleBoxFlat
static var _style_icon_frame_emerald: StyleBoxFlat
static var _style_icon_frame_locked: StyleBoxFlat


static func _ensure_styles() -> void:
	if _styles_ready:
		return
	_styles_ready = true
	_style_locked = KemetTheme.make_box(Color(0.055, 0.118, 0.180, 0.92), Color(0.24, 0.34, 0.44, 0.65), 8, 1, 7, 5, 2, Vector2(0, 1))
	_style_insufficient = KemetTheme.make_box(Color(0.075, 0.190, 0.295, 0.96), KemetTheme.GOLD_DIM, 8, 1, 7, 5, 3, Vector2(0, 1))
	_style_available = KemetTheme.make_box(Color(0.095, 0.245, 0.375, 0.98), KemetTheme.GOLD_BASE, 8, 1, 7, 5, 3, Vector2(0, 2))
	_style_ready = KemetTheme.make_box(Color(0.120, 0.285, 0.415, 0.98), KemetTheme.GOLD_BRIGHT, 8, 1, 7, 5, 4, Vector2(0, 2))
	_style_active = KemetTheme.make_box(Color(0.082, 0.275, 0.365, 0.99), KemetTheme.TURQUOISE, 8, 2, 7, 5, 5, Vector2(0, 2))
	_style_unlocked = KemetTheme.make_box(Color(0.068, 0.235, 0.245, 0.97), Color(0.36, 0.84, 0.58, 0.92), 8, 1, 7, 5, 3, Vector2(0, 1))
	_style_selected_ring = KemetTheme.make_box(Color(0.135, 0.310, 0.445, 0.99), KemetTheme.GOLD_BRIGHT, 8, 2, 7, 5, 6, Vector2(0, 2))
	_style_prereq_ring = KemetTheme.make_box(Color(0.090, 0.265, 0.360, 0.98), KemetTheme.TURQUOISE, 8, 2, 7, 5, 4, Vector2(0, 2))
	_style_dependent_ring = KemetTheme.make_box(Color(0.140, 0.240, 0.340, 0.98), Color(0.98, 0.78, 0.30, 0.95), 8, 2, 7, 5, 4, Vector2(0, 2))

	_style_icon_frame_normal = KemetTheme.make_box(Color(0.04, 0.09, 0.15, 1.0), KemetTheme.GOLD_DIM, 6, 1, 2, 2, 1, Vector2(0, 1))
	_style_icon_frame_gold = KemetTheme.make_box(Color(0.06, 0.13, 0.20, 1.0), KemetTheme.GOLD_BRIGHT, 6, 1, 2, 2, 2, Vector2(0, 1))
	_style_icon_frame_emerald = KemetTheme.make_box(Color(0.05, 0.16, 0.15, 1.0), Color(0.36, 0.84, 0.58, 0.95), 6, 1, 2, 2, 2, Vector2(0, 1))
	_style_icon_frame_locked = KemetTheme.make_box(Color(0.04, 0.08, 0.13, 0.95), Color(0.24, 0.33, 0.42, 0.65), 6, 1, 2, 2, 0)


func _init(p_tech_id: StringName = &"") -> void:
	tech_id = p_tech_id
	_ensure_styles()
	custom_minimum_size = CARD_SIZE
	size = CARD_SIZE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)


func _build_ui() -> void:
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 4)
	outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(outer)

	var top_h := HBoxContainer.new()
	top_h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top_h.add_theme_constant_override("separation", 7)
	top_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(top_h)

	# Compact framed illustration (46x46)
	_icon_frame = PanelContainer.new()
	_icon_frame.custom_minimum_size = Vector2(46, 46)
	_icon_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_icon_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon_frame.add_theme_stylebox_override("panel", _style_icon_frame_normal)
	top_h.add_child(_icon_frame)

	var icon_stack := Control.new()
	icon_stack.custom_minimum_size = Vector2(40, 40)
	icon_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon_frame.add_child(icon_stack)

	_icon_rect = TextureRect.new()
	_icon_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_stack.add_child(_icon_rect)

	_icon_badge = Label.new()
	_icon_badge.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_icon_badge.offset_left = -18
	_icon_badge.offset_top = -18
	_icon_badge.offset_right = -1
	_icon_badge.offset_bottom = 0
	_icon_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_icon_badge.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_icon_badge.add_theme_font_size_override("font_size", 11)
	_icon_badge.add_theme_color_override("font_outline_color", Color(0.03, 0.08, 0.14, 0.95))
	_icon_badge.add_theme_constant_override("outline_size", 3)
	_icon_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_stack.add_child(_icon_badge)

	# Right compact info stack: Name + State pill + Cost pills
	var info_v := VBoxContainer.new()
	info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_v.add_theme_constant_override("separation", 3)
	info_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_h.add_child(info_v)

	var header_h := HBoxContainer.new()
	header_h.add_theme_constant_override("separation", 4)
	header_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_v.add_child(header_h)

	_title_lbl = Label.new()
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_lbl.max_lines_visible = 2
	_title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title_lbl.add_theme_font_override("font", KemetTheme.get_title_font())
	_title_lbl.add_theme_font_size_override("font_size", 11)
	_title_lbl.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS)
	_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_h.add_child(_title_lbl)

	_state_pill = PanelContainer.new()
	_state_pill.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_state_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_h.add_child(_state_pill)

	_state_lbl = Label.new()
	_state_lbl.add_theme_font_size_override("font_size", 8)
	_state_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_state_pill.add_child(_state_lbl)

	_cost_flow = HFlowContainer.new()
	_cost_flow.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_cost_flow.add_theme_constant_override("h_separation", 5)
	_cost_flow.add_theme_constant_override("v_separation", 1)
	_cost_flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_v.add_child(_cost_flow)

	# Bottom sleek progress bar
	_progress_bar = ProgressBar.new()
	_progress_bar.show_percentage = false
	_progress_bar.custom_minimum_size = Vector2(0, 5)
	_progress_bar.max_value = 100.0
	_progress_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.03, 0.08, 0.14, 0.92)
	bg.set_corner_radius_all(2)
	_progress_bar.add_theme_stylebox_override("background", bg)
	outer.add_child(_progress_bar)


func update_from_simulation(sim: SimulationEngine, registry: DataRegistry, item_icon_fn: Callable) -> void:
	var tech := registry.get_tech(tech_id)
	if tech == null:
		return

	_title_lbl.text = tech.display_name
	var tex := AssetLibrary.get_tech_icon(tech_id)
	if tex != null:
		_icon_rect.texture = tex
	else:
		var fallback: Texture2D = null
		if not tech.unlocks_buildings.is_empty():
			fallback = AssetLibrary.get_building_sprite(tech.unlocks_buildings[0])
		elif not tech.unlocks_monuments.is_empty():
			fallback = AssetLibrary.get_building_sprite(tech.unlocks_monuments[0])
		if fallback == null:
			fallback = AssetLibrary.get_resource_icon(DataRegistry.ITEM_PAPYRUS_SCROLL)
		_icon_rect.texture = fallback

	var unlocked := sim.is_tech_unlocked(tech_id)
	var prereqs_ok := sim.are_tech_prerequisites_met(tech_id)
	var is_auto := (sim.active_research_id == tech_id)
	var check := sim.can_contribute_to_tech(tech_id)
	var ratio := sim.get_tech_progress_ratio(tech_id)

	if unlocked:
		visual_state = VisualState.UNLOCKED
	elif is_auto:
		visual_state = VisualState.ACTIVE
	elif not prereqs_ok:
		visual_state = VisualState.LOCKED
	elif bool(check["can_finish"]):
		visual_state = VisualState.READY
	elif bool(check["ok"]):
		visual_state = VisualState.AVAILABLE
	else:
		visual_state = VisualState.INSUFFICIENT

	# Cost pills (up to 3 compact pills on card; full breakdown in details panel)
	for child in _cost_flow.get_children():
		child.queue_free()

	if unlocked:
		var done_l := Label.new()
		done_l.text = "✦ Maîtrisé"
		done_l.add_theme_font_size_override("font_size", 10)
		done_l.add_theme_color_override("font_color", Color(0.46, 0.92, 0.64))
		done_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cost_flow.add_child(done_l)
	else:
		var shown := 0
		var total_keys := tech.cost.size()
		for key in tech.cost:
			if shown >= 3:
				var more_l := Label.new()
				more_l.text = "+%d" % (total_keys - shown)
				more_l.add_theme_font_size_override("font_size", 9)
				more_l.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS_MUTED)
				more_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
				_cost_flow.add_child(more_l)
				break
			var item_id := StringName(key)
			var req_qty := int(tech.cost[key])
			var paid_qty := sim.get_tech_contributed(tech_id, item_id)
			var have_qty := sim.get_global_stock(item_id)
			var item_data := registry.get_item(item_id)

			var pill := HBoxContainer.new()
			pill.add_theme_constant_override("separation", 2)
			pill.mouse_filter = Control.MOUSE_FILTER_IGNORE

			var ic := TextureRect.new()
			ic.custom_minimum_size = Vector2(12, 12)
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if item_icon_fn.is_valid():
				ic.texture = item_icon_fn.call(item_data, 12)
			else:
				ic.texture = AssetLibrary.get_resource_icon(item_id)
			pill.add_child(ic)

			var rl := Label.new()
			rl.text = "%d/%d" % [paid_qty, req_qty] if paid_qty > 0 else "%d" % req_qty
			rl.add_theme_font_size_override("font_size", 9)
			rl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if paid_qty >= req_qty:
				rl.add_theme_color_override("font_color", Color(0.44, 0.90, 0.60))
			elif prereqs_ok and (paid_qty + have_qty >= req_qty):
				rl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
			elif prereqs_ok and have_qty > 0:
				rl.add_theme_color_override("font_color", Color(0.95, 0.84, 0.56))
			elif prereqs_ok:
				rl.add_theme_color_override("font_color", Color(0.92, 0.54, 0.46))
			else:
				rl.add_theme_color_override("font_color", Color(0.62, 0.68, 0.76))
			pill.add_child(rl)
			_cost_flow.add_child(pill)
			shown += 1

	# Progress bar styling
	var fill := StyleBoxFlat.new()
	if unlocked:
		fill.bg_color = Color(0.32, 0.84, 0.56)
	elif is_auto:
		fill.bg_color = KemetTheme.TURQUOISE
	elif ratio > 0.0:
		fill.bg_color = KemetTheme.GOLD_BRIGHT
	else:
		fill.bg_color = KemetTheme.GOLD_DIM
	fill.set_corner_radius_all(2)
	_progress_bar.add_theme_stylebox_override("fill", fill)
	_progress_bar.value = 100.0 if unlocked else ratio * 100.0

	set_process(visual_state == VisualState.ACTIVE)
	_apply_visual_styles()


static func build_unlocks_summary(tech: TechData, registry: DataRegistry) -> String:
	var parts: PackedStringArray = []
	for bid in tech.unlocks_buildings:
		var b := registry.get_building(bid)
		if b != null:
			parts.append(b.display_name)
	for bid in tech.unlocks_upgrades:
		parts.append("Amélioration : " + registry.get_building_display_name(bid))
	for rid in tech.unlocks_recipes:
		parts.append(registry.get_recipe(rid).display_name)
	for r_id in tech.unlocks_roads:
		if r_id == WorldGrid.ROAD_PAVED:
			parts.append("Route pavée")
		elif r_id == WorldGrid.ROAD_ROYAL:
			parts.append("Route royale")
	for mid in tech.unlocks_monuments:
		var m := registry.get_building(mid)
		if m != null:
			parts.append(m.display_name)
	if tech.unlocks_carts:
		parts.append("Traîneaux (×6)")
	if tech.unlocks_tier2_upgrades:
		parts.append("Ateliers Niv. 2")
	if tech.global_worker_speed_bonus > 0.0:
		parts.append("+%d %% vitesse routes" % int(round(tech.global_worker_speed_bonus * 100.0)))
	if tech.workshop_storage_multiplier_bonus > 0.0:
		parts.append("+%d %% stockage ateliers" % int(round(tech.workshop_storage_multiplier_bonus * 100.0)))
	if tech.extractor_speed_bonus > 0.0:
		parts.append("+%d %% extracteurs" % int(round(tech.extractor_speed_bonus * 100.0)))
	if tech.processor_speed_bonus > 0.0:
		parts.append("+%d %% ateliers" % int(round(tech.processor_speed_bonus * 100.0)))
	if tech.ration_bonus_upgrade > 0.0:
		parts.append("Buff Pain & Bière +75 %")
	if parts.is_empty():
		return tech.description
	return " • ".join(parts)


func set_highlight_mode(mode: int) -> void:
	if highlight_mode == mode:
		return
	highlight_mode = mode
	_apply_visual_styles()


func _apply_visual_styles() -> void:
	if highlight_mode == HighlightMode.SELECTED:
		add_theme_stylebox_override("panel", _style_selected_ring)
	elif highlight_mode == HighlightMode.PREREQ:
		add_theme_stylebox_override("panel", _style_prereq_ring)
	elif highlight_mode == HighlightMode.DEPENDENT:
		add_theme_stylebox_override("panel", _style_dependent_ring)
	else:
		match visual_state:
			VisualState.UNLOCKED:
				add_theme_stylebox_override("panel", _style_unlocked)
			VisualState.ACTIVE:
				add_theme_stylebox_override("panel", _style_active)
			VisualState.READY:
				add_theme_stylebox_override("panel", _style_ready)
			VisualState.AVAILABLE:
				add_theme_stylebox_override("panel", _style_available)
			VisualState.INSUFFICIENT:
				add_theme_stylebox_override("panel", _style_insufficient)
			_:
				add_theme_stylebox_override("panel", _style_locked)

	match visual_state:
		VisualState.UNLOCKED:
			_icon_frame.add_theme_stylebox_override("panel", _style_icon_frame_emerald)
			_icon_rect.modulate = Color(1.0, 1.0, 1.0, 1.0)
			_icon_badge.text = "✓"
			_icon_badge.add_theme_color_override("font_color", Color(0.42, 0.95, 0.62))
			_set_pill("OK", Color(0.11, 0.36, 0.24, 0.95), Color(0.40, 0.90, 0.62))
			_title_lbl.add_theme_color_override("font_color", Color(0.90, 1.0, 0.92))
		VisualState.ACTIVE:
			_icon_frame.add_theme_stylebox_override("panel", _style_icon_frame_gold)
			_icon_rect.modulate = Color(1.0, 1.0, 1.0, 1.0)
			_icon_badge.text = "✦"
			_icon_badge.add_theme_color_override("font_color", KemetTheme.TURQUOISE)
			_set_pill("Auto", Color(0.06, 0.36, 0.44, 0.95), Color(0.75, 0.98, 1.0))
			_title_lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
		VisualState.READY:
			_icon_frame.add_theme_stylebox_override("panel", _style_icon_frame_gold)
			_icon_rect.modulate = Color(1.04, 1.02, 0.98, 1.0)
			_icon_badge.text = "★"
			_icon_badge.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
			_set_pill("Prêt", Color(0.54, 0.38, 0.10, 0.96), Color(1.0, 0.96, 0.78))
			_title_lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
		VisualState.AVAILABLE:
			_icon_frame.add_theme_stylebox_override("panel", _style_icon_frame_gold)
			_icon_rect.modulate = Color(1.0, 1.0, 1.0, 1.0)
			_icon_badge.text = ""
			_set_pill("Dispo", Color(0.14, 0.32, 0.46, 0.95), KemetTheme.GOLD_BRIGHT)
			_title_lbl.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS)
		VisualState.INSUFFICIENT:
			_icon_frame.add_theme_stylebox_override("panel", _style_icon_frame_normal)
			_icon_rect.modulate = Color(0.88, 0.88, 0.90, 0.95)
			_icon_badge.text = ""
			_set_pill("Coût", Color(0.38, 0.17, 0.14, 0.92), Color(0.98, 0.76, 0.68))
			_title_lbl.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS)
		_:
			_icon_frame.add_theme_stylebox_override("panel", _style_icon_frame_locked)
			_icon_rect.modulate = Color(0.48, 0.54, 0.62, 0.72)
			_icon_badge.text = "⊘"
			_icon_badge.add_theme_color_override("font_color", Color(0.75, 0.80, 0.88))
			_set_pill("Bloqué", Color(0.10, 0.15, 0.21, 0.92), Color(0.62, 0.68, 0.76))
			_title_lbl.add_theme_color_override("font_color", Color(0.68, 0.74, 0.82))

	if highlight_mode == HighlightMode.DIMMED:
		modulate = Color(0.76, 0.81, 0.87, 0.64)
	else:
		modulate = Color(1.0, 1.0, 1.0, 1.0)


func _set_pill(text_fr: String, bg_col: Color, txt_col: Color) -> void:
	_state_lbl.text = text_fr
	_state_lbl.add_theme_color_override("font_color", txt_col)
	_state_pill.add_theme_stylebox_override("panel", KemetTheme.make_box(bg_col, txt_col * Color(1, 1, 1, 0.5), 5, 1, 5, 1, 0))


func _process(delta: float) -> void:
	if visual_state != VisualState.ACTIVE:
		set_process(false)
		return
	_pulse_time += delta * 3.0
	var s := 0.95 + 0.05 * sin(_pulse_time)
	_progress_bar.modulate = Color(s, 1.0, 1.0, 1.0)


func _on_mouse_entered() -> void:
	# No visual hover highlight: highlighting activates strictly on click selection.
	_is_hovered = true


func _on_mouse_exited() -> void:
	_is_hovered = false


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			UiAudio.play(&"click")
			card_selected.emit(tech_id)
			if mb.double_click:
				card_activated.emit(tech_id)
			accept_event()

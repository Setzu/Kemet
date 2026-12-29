class_name TechTreePanel
extends PanelContainer

## Full-screen Civilization VI-inspired vertical Tech Tree ("Maison de Vie").
## Uses a bounded-width hierarchical DAG layout (3-4 columns adaptive to viewport),
## branch-affinity + barycenter ordering, non-crossing corridor-based orthogonal
## edge routing, true zoom/pan/fit-width navigation, and a collapsible detail sidebar.

signal close_requested()
signal research_requested(tech_id: StringName)
signal active_research_toggled(tech_id: StringName)

const ERA_FULL_TITLES: Dictionary = {
	1: "Ère I • Argile et Limon",
	2: "Ère II • Cuivre",
	3: "Ère III • Bronze",
	4: "Ère IV • Âge d'Or",
}

const ERA_SHORT_LABELS: Dictionary = {
	1: "Ère I",
	2: "Ère II",
	3: "Ère III",
	4: "Ère IV",
}

# Branch affinity normalized in [0.0, 1.0] so related branches cluster vertically!
const BRANCH_AFFINITY: Dictionary = {
	&"agriculture": 0.05,
	&"construction": 0.22,
	&"craft": 0.36,
	&"metallurgy": 0.50,
	&"logistics": 0.65,
	&"navigation": 0.78,
	&"exploration": 0.88,
	&"administration": 0.96,
	&"general": 0.50,
}

const SIDE_GUTTER_X: float = 36.0
const ERA_BANNER_HEIGHT: float = 36.0
const ERA_TOP_GAP: float = 20.0
const ERA_AFTER_BANNER_GAP: float = 14.0
const ROW_GAP_Y: float = 34.0
const COL_GAP_X: float = 24.0
const BOTTOM_PADDING: float = 36.0

const ICON_WARNING := preload("res://assets/icons/ui/alert_warning.png")

var _simulation: SimulationEngine = null
var _registry: DataRegistry = null
var _item_icon_fn: Callable = Callable()

var _progress_summary_lbl: Label
var _no_house_banner: PanelContainer
var _queue_bar_panel: PanelContainer
var _queue_metrics_lbl: Label
var _queue_labs_lbl: Label
var _queue_rate_lbl: Label
var _queue_rate_bar: ProgressBar
var _queue_alert_pill: PanelContainer
var _queue_alert_lbl: Label
var _queue_count_lbl: Label
var _queue_pause_btn: Button
var _queue_scroll: ScrollContainer
var _queue_scroll_left_btn: Button
var _queue_scroll_right_btn: Button
var _queue_items_hbox: HBoxContainer
var _era_jump_buttons: Dictionary = {} # int -> Button
var _recenter_btn: Button
var _toggle_detail_btn: Button
var _scroll: ScrollContainer
var _zoom_holder: Control # Outer wrapper so ScrollContainer centers the canvas horizontally
var _canvas: Control
var _lines_layer: _TechTreeLinesLayer
var _cards: Dictionary = {} # StringName -> TechTreeCard

# Collapsible right-hand detail inspector
var _detail_panel: PanelContainer
var _detail_collapsed: bool = false
var _detail_icon_rect: TextureRect
var _detail_title_lbl: Label
var _detail_era_lbl: Label
var _detail_desc_lbl: Label
var _detail_prereqs_vbox: VBoxContainer
var _detail_unlocks_vbox: VBoxContainer
var _detail_costs_vbox: VBoxContainer
var _detail_progress_bar: ProgressBar
var _detail_progress_lbl: Label
var _detail_auto_btn: Button
var _detail_queue_btn: Button
var _detail_action_btn: Button
var _detail_status_hint: Label

# Layout cache (rebuilt on bind / column count change)
var _layout_built: bool = false
var _layout_cols: int = 4
var _card_rects: Dictionary = {} # StringName -> Rect2 (unscaled canvas coordinates)
var _era_banner_rects: Dictionary = {} # int -> Rect2
var _edges: Array[Dictionary] = [] # { from, to, points: PackedVector2Array }
var _canvas_size: Vector2 = Vector2(960.0, 1200.0)

var _selected_tech_id: StringName = &""
var _hovered_tech_id: StringName = &""
var _saved_scroll_y: int = -1
var _is_dragging_scroll: bool = false
var _drag_start_pos: Vector2 = Vector2.ZERO
var _drag_start_scroll: Vector2i = Vector2i.ZERO
var _scroll_tween: Tween = null


func _init() -> void:
	theme_type_variation = &"LapisModal"
	_build_shell()
	resized.connect(_on_panel_resized)


func bind(sim: SimulationEngine, registry: DataRegistry, item_icon_fn: Callable) -> void:
	_simulation = sim
	_registry = registry
	_item_icon_fn = item_icon_fn
	_layout_built = false
	_rebuild_layout()
	refresh()


func on_opened() -> void:
	if _simulation == null or _registry == null:
		return
	var desired_cols := _compute_target_columns()
	if not _layout_built or desired_cols != _layout_cols:
		_rebuild_layout()
	refresh()

	if _selected_tech_id == &"" or not _cards.has(_selected_tech_id):
		_selected_tech_id = _pick_focus_tech_id()
		_refresh_details_panel()
		_update_highlights()

	call_deferred("_apply_open_view")


func on_closed() -> void:
	if _scroll != null:
		_saved_scroll_y = _scroll.scroll_vertical
	_is_dragging_scroll = false
	_hovered_tech_id = &""


func _on_panel_resized() -> void:
	if _detail_panel != null and not _detail_collapsed:
		var target_dw := 268.0 if size.x < 1400.0 else 296.0
		_detail_panel.custom_minimum_size.x = target_dw
	if not visible or _registry == null:
		return
	var desired_cols := _compute_target_columns()
	if desired_cols != _layout_cols:
		_rebuild_layout()
		refresh()
	_update_canvas_bounds()


func _compute_target_columns() -> int:
	var avail_w := _get_tree_viewport_width()
	var card_w := TechTreeCard.CARD_SIZE.x
	var need_4 := 4.0 * card_w + 3.0 * COL_GAP_X + SIDE_GUTTER_X * 2.0
	if avail_w >= need_4 - 36.0:
		return 4
	return 3


func _get_tree_viewport_width() -> float:
	var panel_w := size.x if size.x > 200.0 else 1180.0
	var detail_w := 0.0 if _detail_collapsed else (268.0 if panel_w < 1400.0 else 296.0)
	var est_w := maxf(480.0, panel_w - detail_w - 48.0)
	if _scroll != null and _scroll.size.x > 120.0:
		return minf(_scroll.size.x, est_w + 16.0) if not _detail_collapsed else maxf(_scroll.size.x, est_w - 16.0)
	return est_w


func _apply_open_view() -> void:
	if _scroll == null:
		return
	_update_canvas_bounds()
	if _saved_scroll_y >= 0:
		_scroll.scroll_vertical = _saved_scroll_y
	else:
		# Show an overview of the player's current era instead of zooming into one card
		var current_era := _pick_current_era()
		scroll_to_era(current_era, false)


func _pick_current_era() -> int:
	if _simulation == null or _registry == null:
		return 1
	if _simulation.active_research_id != &"":
		var t := _registry.get_tech(_simulation.active_research_id)
		if t != null:
			return t.era
	for era in [1, 2, 3, 4]:
		for tid in _registry.get_tech_ids_for_era(era):
			if not _skip_peaceful_suggestion(tid) and not _simulation.is_tech_unlocked(tid):
				return era
	return 4


func _skip_peaceful_suggestion(tid: StringName) -> bool:
	return tid == &"village_guard" and _simulation.prosperity.peaceful_mode


func _pick_focus_tech_id() -> StringName:
	if _simulation == null or _registry == null:
		return &""
	if _simulation.active_research_id != &"" and _cards.has(_simulation.active_research_id):
		return _simulation.active_research_id
	for tid in _registry.get_all_tech_ids():
		if not _skip_peaceful_suggestion(tid) and not _simulation.is_tech_unlocked(tid) and _simulation.are_tech_prerequisites_met(tid):
			return tid
	var all_ids := _registry.get_all_tech_ids()
	return all_ids[0] if not all_ids.is_empty() else &""


func _update_canvas_bounds() -> void:
	if _canvas != null:
		_canvas.scale = Vector2.ONE
	if _zoom_holder != null:
		var min_w := maxf(_canvas_size.x, _get_tree_viewport_width() - 16.0)
		_zoom_holder.custom_minimum_size = Vector2(min_w, _canvas_size.y)
		# Center canvas horizontally inside scroll viewport when narrower than viewport.
		if _canvas != null:
			_canvas.position.x = maxf(0.0, (min_w - _canvas_size.x) * 0.5)


func set_detail_collapsed(collapsed: bool) -> void:
	_detail_collapsed = collapsed
	if _detail_panel != null:
		_detail_panel.visible = not collapsed
	if _toggle_detail_btn != null:
		_toggle_detail_btn.text = "◀ Détails" if collapsed else "Détails ▶"
	call_deferred("_on_panel_resized")


func scroll_to_era(era: int, animate: bool = true) -> void:
	if not _era_banner_rects.has(era) or _scroll == null:
		return
	var target_y := int(maxf(0.0, (_era_banner_rects[era] as Rect2).position.y - 10.0))
	_scroll_to_y(target_y, animate)


func scroll_to_tech(tid: StringName, animate: bool = true) -> void:
	if not _card_rects.has(tid) or _scroll == null:
		return
	var r: Rect2 = _card_rects[tid]
	var view_h := maxf(240.0, _scroll.size.y)
	var target_y := int(maxf(0.0, r.get_center().y - view_h * 0.40))
	_scroll_to_y(target_y, animate)


func _scroll_to_y(target_y: int, animate: bool) -> void:
	if _scroll == null:
		return
	var max_y := maxi(0, int(_canvas_size.y - _scroll.size.y))
	var clamped := clampi(target_y, 0, max_y)
	if _scroll_tween != null and _scroll_tween.is_valid():
		_scroll_tween.kill()
	if animate and is_inside_tree():
		_scroll_tween = create_tween()
		_scroll_tween.tween_property(_scroll, "scroll_vertical", clamped, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		_scroll.scroll_vertical = clamped
	_saved_scroll_y = clamped


func get_layout_metrics() -> Dictionary:
	return {
		"columns": _layout_cols,
		"canvas_size": _canvas_size,
		"zoom": 1.0,
		"card_count": _cards.size(),
		"edge_count": _edges.size(),
		"card_rects": _card_rects,
		"edges": _edges,
		"era_banners": _era_banner_rects,
	}


func _build_shell() -> void:
	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 8)
	add_child(root_v)

	# --- Top Header Bar ---
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	root_v.add_child(hdr)

	var title_v := VBoxContainer.new()
	title_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_v.add_theme_constant_override("separation", 1)
	hdr.add_child(title_v)

	var title_lbl := Label.new()
	title_lbl.text = "Maison de Vie — Arbre des Savoirs"
	title_lbl.clip_text = true
	title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_lbl.add_theme_font_override("font", KemetTheme.get_title_font())
	title_lbl.add_theme_font_size_override("font_size", 16)
	title_lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	title_v.add_child(title_lbl)

	_progress_summary_lbl = Label.new()
	_progress_summary_lbl.text = "0 technologies maîtrisées"
	_progress_summary_lbl.clip_text = true
	_progress_summary_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_progress_summary_lbl.add_theme_font_size_override("font_size", 11)
	_progress_summary_lbl.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS_MUTED)
	title_v.add_child(_progress_summary_lbl)

	# Era quick-jump buttons
	var jump_box := HBoxContainer.new()
	jump_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	jump_box.add_theme_constant_override("separation", 4)
	hdr.add_child(jump_box)

	for era_idx in range(1, 5):
		var btn := Button.new()
		btn.text = str(ERA_SHORT_LABELS.get(era_idx, "Ère %d" % era_idx))
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(58, 26)
		btn.add_theme_font_size_override("font_size", 10)
		btn.tooltip_text = "Aller à : %s" % str(ERA_FULL_TITLES.get(era_idx, ""))
		var cap_era := era_idx
		btn.pressed.connect(func() -> void:
			scroll_to_era(cap_era, true)
		)
		jump_box.add_child(btn)
		_era_jump_buttons[era_idx] = btn

	_recenter_btn = Button.new()
	_recenter_btn.text = "⌖"
	_recenter_btn.focus_mode = Control.FOCUS_NONE
	_recenter_btn.custom_minimum_size = Vector2(28, 26)
	_recenter_btn.tooltip_text = "Centrer sur la recherche en cours"
	_recenter_btn.pressed.connect(func() -> void:
		var fid := _pick_focus_tech_id()
		if fid != &"":
			_select_tech(fid)
			scroll_to_tech(fid, true)
	)
	hdr.add_child(_recenter_btn)

	_toggle_detail_btn = Button.new()
	_toggle_detail_btn.text = "Détails ▶"
	_toggle_detail_btn.focus_mode = Control.FOCUS_NONE
	_toggle_detail_btn.custom_minimum_size = Vector2(74, 26)
	_toggle_detail_btn.add_theme_font_size_override("font_size", 10)
	_toggle_detail_btn.tooltip_text = "Replier / déplier le panneau de détails"
	_toggle_detail_btn.pressed.connect(func() -> void:
		set_detail_collapsed(not _detail_collapsed)
	)
	hdr.add_child(_toggle_detail_btn)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.custom_minimum_size = Vector2(28, 28)
	close_btn.pressed.connect(func() -> void:
		close_requested.emit()
	)
	hdr.add_child(close_btn)

	# Decorative gold divider
	var div := ColorRect.new()
	div.custom_minimum_size = Vector2(0, 1)
	div.color = Color(KemetTheme.GOLD_BASE.r, KemetTheme.GOLD_BASE.g, KemetTheme.GOLD_BASE.b, 0.55)
	root_v.add_child(div)

	# Explicit alert banner when player has not yet built an operational Maison de Vie
	_no_house_banner = PanelContainer.new()
	_no_house_banner.visible = false
	_no_house_banner.add_theme_stylebox_override("panel", KemetTheme.make_box(Color(0.24, 0.15, 0.05, 0.96), KemetTheme.GOLD_BRIGHT, 8, 1, 12, 6, 0))
	var nh_row := HBoxContainer.new()
	nh_row.add_theme_constant_override("separation", 8)
	_no_house_banner.add_child(nh_row)
	var nh_ic := TextureRect.new()
	nh_ic.texture = ICON_WARNING
	nh_ic.custom_minimum_size = Vector2(18, 18)
	nh_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	nh_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	nh_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nh_row.add_child(nh_ic)
	var nh_lbl := Label.new()
	nh_lbl.text = "Aucune Maison de Vie opérationnelle — construisez-en une depuis l'onglet « Savoirs » du catalogue pour acheminer et valider vos recherches."
	nh_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nh_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nh_lbl.add_theme_font_size_override("font_size", 11)
	nh_lbl.add_theme_color_override("font_color", Color(1.0, 0.93, 0.72))
	nh_row.add_child(nh_lbl)
	root_v.add_child(_no_house_banner)

	# Research Queue & Science Cadence Command Dock (2-tier Lapis & Gold layout)
	_queue_bar_panel = PanelContainer.new()
	_queue_bar_panel.add_theme_stylebox_override("panel", KemetTheme.make_box(Color(0.036, 0.095, 0.162, 0.98), KemetTheme.GOLD_DIM, 10, 1, 10, 7, 0))
	root_v.add_child(_queue_bar_panel)
	var q_vbox := VBoxContainer.new()
	q_vbox.add_theme_constant_override("separation", 6)
	_queue_bar_panel.add_child(q_vbox)

	# Tier 1: Controls, Science Telemetry KPIs & Bottleneck Alert
	var q_top := HBoxContainer.new()
	q_top.add_theme_constant_override("separation", 8)
	q_vbox.add_child(q_top)

	_queue_pause_btn = Button.new()
	_queue_pause_btn.text = "Pause"
	_queue_pause_btn.focus_mode = Control.FOCUS_NONE
	_queue_pause_btn.custom_minimum_size = Vector2(92, 26)
	_queue_pause_btn.add_theme_font_size_override("font_size", 11)
	_queue_pause_btn.tooltip_text = "Suspendre / reprendre la recherche sans perdre la progression"
	_queue_pause_btn.pressed.connect(func() -> void:
		if _simulation != null:
			_simulation.set_research_paused(not _simulation.research_paused)
			refresh()
	)
	q_top.add_child(_queue_pause_btn)

	# KPI Pill 1: Maisons de Vie
	var labs_pill := PanelContainer.new()
	labs_pill.add_theme_stylebox_override("panel", KemetTheme.make_box(Color(0.06, 0.145, 0.23, 0.92), Color(KemetTheme.GOLD_DIM, 0.55), 6, 1, 8, 3, 0))
	var labs_h := HBoxContainer.new()
	labs_h.add_theme_constant_override("separation", 6)
	labs_pill.add_child(labs_h)
	var hol_tex := AssetLibrary.get_building_sprite(&"house_of_life")
	if hol_tex != null:
		var hol_ic := TextureRect.new()
		hol_ic.texture = hol_tex
		hol_ic.custom_minimum_size = Vector2(18, 18)
		hol_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		hol_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hol_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		labs_h.add_child(hol_ic)
	_queue_labs_lbl = Label.new()
	_queue_labs_lbl.text = "Maisons de Vie : 0/0"
	_queue_labs_lbl.add_theme_font_size_override("font_size", 11)
	_queue_labs_lbl.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS)
	labs_h.add_child(_queue_labs_lbl)
	q_top.add_child(labs_pill)

	# KPI Pill 2: Cadence (packs/min) + slim utilization gauge
	var rate_pill := PanelContainer.new()
	rate_pill.add_theme_stylebox_override("panel", KemetTheme.make_box(Color(0.06, 0.145, 0.23, 0.92), Color(KemetTheme.GOLD_DIM, 0.55), 6, 1, 8, 3, 0))
	var rate_h := HBoxContainer.new()
	rate_h.add_theme_constant_override("separation", 7)
	rate_pill.add_child(rate_h)
	_queue_rate_lbl = Label.new()
	_queue_rate_lbl.text = "0.0 / 0 packs/min"
	_queue_rate_lbl.add_theme_font_size_override("font_size", 11)
	_queue_rate_lbl.add_theme_color_override("font_color", KemetTheme.TURQUOISE)
	rate_h.add_child(_queue_rate_lbl)
	_queue_rate_bar = ProgressBar.new()
	_queue_rate_bar.min_value = 0.0
	_queue_rate_bar.max_value = 100.0
	_queue_rate_bar.value = 0.0
	_queue_rate_bar.show_percentage = false
	_queue_rate_bar.custom_minimum_size = Vector2(54, 6)
	_queue_rate_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var rb_bg := StyleBoxFlat.new()
	rb_bg.bg_color = Color(0.025, 0.065, 0.11, 0.95)
	rb_bg.set_corner_radius_all(3)
	var rb_fill := StyleBoxFlat.new()
	rb_fill.bg_color = KemetTheme.TURQUOISE
	rb_fill.set_corner_radius_all(3)
	_queue_rate_bar.add_theme_stylebox_override("background", rb_bg)
	_queue_rate_bar.add_theme_stylebox_override("fill", rb_fill)
	rate_h.add_child(_queue_rate_bar)
	q_top.add_child(rate_pill)

	# Bottleneck / Pause Status Pill (hidden when science flows smoothly)
	_queue_alert_pill = PanelContainer.new()
	_queue_alert_pill.visible = false
	_queue_alert_pill.add_theme_stylebox_override("panel", KemetTheme.make_box(Color(0.24, 0.13, 0.05, 0.95), Color(0.92, 0.62, 0.28, 0.85), 6, 1, 8, 3, 0))
	var alert_h := HBoxContainer.new()
	alert_h.add_theme_constant_override("separation", 6)
	_queue_alert_pill.add_child(alert_h)
	var alert_ic := TextureRect.new()
	alert_ic.texture = ICON_WARNING
	alert_ic.custom_minimum_size = Vector2(15, 15)
	alert_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	alert_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	alert_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	alert_h.add_child(alert_ic)
	_queue_alert_lbl = Label.new()
	_queue_alert_lbl.text = ""
	_queue_alert_lbl.add_theme_font_size_override("font_size", 11)
	_queue_alert_lbl.add_theme_color_override("font_color", Color(1.0, 0.84, 0.56))
	alert_h.add_child(_queue_alert_lbl)
	q_top.add_child(_queue_alert_pill)

	var q_spacer := Control.new()
	q_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	q_top.add_child(q_spacer)

	_queue_count_lbl = Label.new()
	_queue_count_lbl.text = "File vide"
	_queue_count_lbl.add_theme_font_size_override("font_size", 11)
	_queue_count_lbl.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS_MUTED)
	q_top.add_child(_queue_count_lbl)

	# Hairline gold separator between telemetry & pipeline track
	var q_div := ColorRect.new()
	q_div.custom_minimum_size = Vector2(0, 1)
	q_div.color = Color(KemetTheme.GOLD_BASE.r, KemetTheme.GOLD_BASE.g, KemetTheme.GOLD_BASE.b, 0.24)
	q_vbox.add_child(q_div)

	# Tier 2: Visual Research Pipeline Track (no ugly scrollbar — sleek ‹ › steppers + wheel scroll)
	var q_track_h := HBoxContainer.new()
	q_track_h.add_theme_constant_override("separation", 6)
	q_vbox.add_child(q_track_h)

	_queue_scroll_left_btn = Button.new()
	_queue_scroll_left_btn.text = "‹"
	_queue_scroll_left_btn.focus_mode = Control.FOCUS_NONE
	_queue_scroll_left_btn.custom_minimum_size = Vector2(22, 44)
	_queue_scroll_left_btn.add_theme_font_size_override("font_size", 15)
	_queue_scroll_left_btn.tooltip_text = "Faire défiler la file vers la gauche"
	_queue_scroll_left_btn.pressed.connect(func() -> void: _scroll_queue_by(-230))
	q_track_h.add_child(_queue_scroll_left_btn)

	_queue_scroll = ScrollContainer.new()
	_queue_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_queue_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_queue_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_queue_scroll.custom_minimum_size = Vector2(180, 46)
	_queue_scroll.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed:
			var mb := ev as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				_scroll_queue_by(-140)
				_queue_scroll.accept_event()
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_scroll_queue_by(140)
				_queue_scroll.accept_event()
	)
	q_track_h.add_child(_queue_scroll)

	_queue_items_hbox = HBoxContainer.new()
	_queue_items_hbox.add_theme_constant_override("separation", 6)
	_queue_items_hbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_queue_scroll.add_child(_queue_items_hbox)

	_queue_scroll_right_btn = Button.new()
	_queue_scroll_right_btn.text = "›"
	_queue_scroll_right_btn.focus_mode = Control.FOCUS_NONE
	_queue_scroll_right_btn.custom_minimum_size = Vector2(22, 44)
	_queue_scroll_right_btn.add_theme_font_size_override("font_size", 15)
	_queue_scroll_right_btn.tooltip_text = "Faire défiler la file vers la droite"
	_queue_scroll_right_btn.pressed.connect(func() -> void: _scroll_queue_by(230))
	q_track_h.add_child(_queue_scroll_right_btn)

	# --- Main Content: Scrollable Vertical Tree (Left) + Collapsible Detail Sidebar (Right) ---
	var body_h := HBoxContainer.new()
	body_h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_h.add_theme_constant_override("separation", 10)
	root_v.add_child(body_h)

	var tree_frame := PanelContainer.new()
	tree_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tree_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tree_frame.add_theme_stylebox_override("panel", KemetTheme.make_box(Color(0.032, 0.086, 0.142, 0.98), KemetTheme.GOLD_DIM, 10, 1, 2, 2, 0))
	body_h.add_child(tree_frame)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.follow_focus = false
	tree_frame.add_child(_scroll)

	_zoom_holder = Control.new()
	_zoom_holder.custom_minimum_size = _canvas_size
	_zoom_holder.mouse_filter = Control.MOUSE_FILTER_PASS
	_scroll.add_child(_zoom_holder)

	_canvas = Control.new()
	_canvas.custom_minimum_size = _canvas_size
	_canvas.size = _canvas_size
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.gui_input.connect(_on_canvas_gui_input)
	_zoom_holder.add_child(_canvas)

	_lines_layer = _TechTreeLinesLayer.new()
	_lines_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lines_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_lines_layer)

	# Right Details Sidebar (compact 268-296px, collapsible!)
	_detail_panel = PanelContainer.new()
	_detail_panel.custom_minimum_size = Vector2(276, 0)
	_detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_panel.add_theme_stylebox_override("panel", KemetTheme.hud_box("panel", 12, 10))
	body_h.add_child(_detail_panel)

	var d_outer := VBoxContainer.new()
	d_outer.add_theme_constant_override("separation", 7)
	_detail_panel.add_child(d_outer)

	var d_scroll := ScrollContainer.new()
	d_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	d_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	d_outer.add_child(d_scroll)

	var d_body := VBoxContainer.new()
	d_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	d_body.add_theme_constant_override("separation", 8)
	d_scroll.add_child(d_body)

	var art_center := CenterContainer.new()
	d_body.add_child(art_center)

	var art_frame := PanelContainer.new()
	art_frame.custom_minimum_size = Vector2(96, 96)
	art_frame.add_theme_stylebox_override("panel", KemetTheme.make_box(Color(0.04, 0.09, 0.15, 1.0), KemetTheme.GOLD_BRIGHT, 10, 2, 3, 3, 6, Vector2(0, 2)))
	art_center.add_child(art_frame)

	_detail_icon_rect = TextureRect.new()
	_detail_icon_rect.custom_minimum_size = Vector2(88, 88)
	_detail_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_detail_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art_frame.add_child(_detail_icon_rect)

	_detail_title_lbl = Label.new()
	_detail_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_title_lbl.add_theme_font_override("font", KemetTheme.get_title_font())
	_detail_title_lbl.add_theme_font_size_override("font_size", 15)
	_detail_title_lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	d_body.add_child(_detail_title_lbl)

	_detail_era_lbl = Label.new()
	_detail_era_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail_era_lbl.add_theme_font_size_override("font_size", 11)
	_detail_era_lbl.add_theme_color_override("font_color", KemetTheme.TURQUOISE)
	d_body.add_child(_detail_era_lbl)

	_detail_desc_lbl = Label.new()
	_detail_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_desc_lbl.add_theme_font_size_override("font_size", 11)
	_detail_desc_lbl.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS)
	d_body.add_child(_detail_desc_lbl)

	d_body.add_child(_make_small_divider("PRÉREQUIS"))
	_detail_prereqs_vbox = VBoxContainer.new()
	_detail_prereqs_vbox.add_theme_constant_override("separation", 4)
	d_body.add_child(_detail_prereqs_vbox)

	d_body.add_child(_make_small_divider("DÉBLOQUE"))
	_detail_unlocks_vbox = VBoxContainer.new()
	_detail_unlocks_vbox.add_theme_constant_override("separation", 4)
	d_body.add_child(_detail_unlocks_vbox)

	d_body.add_child(_make_small_divider("RESSOURCES REQUISES"))
	_detail_costs_vbox = VBoxContainer.new()
	_detail_costs_vbox.add_theme_constant_override("separation", 4)
	d_body.add_child(_detail_costs_vbox)

	_detail_progress_bar = ProgressBar.new()
	_detail_progress_bar.show_percentage = false
	_detail_progress_bar.custom_minimum_size = Vector2(0, 9)
	_detail_progress_bar.max_value = 100.0
	var pbg := StyleBoxFlat.new()
	pbg.bg_color = Color(0.03, 0.08, 0.14, 0.95)
	pbg.set_corner_radius_all(4)
	_detail_progress_bar.add_theme_stylebox_override("background", pbg)
	d_body.add_child(_detail_progress_bar)

	_detail_progress_lbl = Label.new()
	_detail_progress_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_detail_progress_lbl.add_theme_font_size_override("font_size", 10)
	_detail_progress_lbl.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS_MUTED)
	d_body.add_child(_detail_progress_lbl)

	var foot_div := ColorRect.new()
	foot_div.custom_minimum_size = Vector2(0, 1)
	foot_div.color = Color(KemetTheme.GOLD_BASE.r, KemetTheme.GOLD_BASE.g, KemetTheme.GOLD_BASE.b, 0.45)
	d_outer.add_child(foot_div)

	_detail_status_hint = Label.new()
	_detail_status_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_status_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail_status_hint.add_theme_font_size_override("font_size", 11)
	_detail_status_hint.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS_MUTED)
	d_outer.add_child(_detail_status_hint)

	_detail_action_btn = Button.new()
	_detail_action_btn.text = "Rechercher"
	_detail_action_btn.focus_mode = Control.FOCUS_NONE
	_detail_action_btn.custom_minimum_size = Vector2(0, 34)
	_detail_action_btn.pressed.connect(func() -> void:
		if _selected_tech_id != &"":
			research_requested.emit(_selected_tech_id)
	)
	d_outer.add_child(_detail_action_btn)

	_detail_auto_btn = Button.new()
	_detail_auto_btn.text = "✦ Activer la recherche auto"
	_detail_auto_btn.focus_mode = Control.FOCUS_NONE
	_detail_auto_btn.custom_minimum_size = Vector2(0, 30)
	_detail_auto_btn.tooltip_text = "Verse automatiquement les ressources disponibles dans cette technologie."
	_detail_auto_btn.pressed.connect(func() -> void:
		if _selected_tech_id == &"" or _simulation == null:
			return
		var is_auto := (_simulation.active_research_id == _selected_tech_id)
		active_research_toggled.emit(&"" if is_auto else _selected_tech_id)
	)
	d_outer.add_child(_detail_auto_btn)

	_detail_queue_btn = Button.new()
	_detail_queue_btn.text = "+ File d'attente (avec prérequis)"
	_detail_queue_btn.focus_mode = Control.FOCUS_NONE
	_detail_queue_btn.custom_minimum_size = Vector2(0, 30)
	_detail_queue_btn.add_theme_font_size_override("font_size", 11)
	_detail_queue_btn.pressed.connect(func() -> void:
		if _selected_tech_id != &"" and _simulation != null:
			_simulation.queue_research(_selected_tech_id, true)
			refresh()
	)
	d_outer.add_child(_detail_queue_btn)


func _make_small_divider(label_fr: String) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	var lbl := Label.new()
	lbl.text = label_fr
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BASE)
	h.add_child(lbl)
	var line := ColorRect.new()
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.custom_minimum_size = Vector2(0, 1)
	line.color = Color(KemetTheme.GOLD_DIM.r, KemetTheme.GOLD_DIM.g, KemetTheme.GOLD_DIM.b, 0.5)
	h.add_child(line)
	return h


# ==============================================================================
# BOUNDED-WIDTH HIERARCHICAL DAG LAYOUT (3-4 COLUMNS, ZERO HORIZONTAL OVERFLOW)
# ==============================================================================

func _rebuild_layout() -> void:
	if _registry == null:
		return

	for c in _cards.values():
		(c as Control).queue_free()
	_cards.clear()
	_card_rects.clear()
	_era_banner_rects.clear()
	_edges.clear()

	_layout_cols = _compute_target_columns()
	var card_w := TechTreeCard.CARD_SIZE.x
	var card_h := TechTreeCard.CARD_SIZE.y
	var content_w := float(_layout_cols) * card_w + float(_layout_cols - 1) * COL_GAP_X
	var canvas_w := content_w + SIDE_GUTTER_X * 2.0

	# Precompute fixed column X positions and obstacle-free vertical routing corridors!
	var col_x: Array[float] = []
	for ci in range(_layout_cols):
		col_x.append(SIDE_GUTTER_X + float(ci) * (card_w + COL_GAP_X))

	var vert_corridors: Array[float] = [SIDE_GUTTER_X * 0.5]
	for ci in range(_layout_cols - 1):
		vert_corridors.append(col_x[ci] + card_w + COL_GAP_X * 0.5)
	vert_corridors.append(canvas_w - SIDE_GUTTER_X * 0.5)

	# 1. Group techs by Era and build children adjacency map
	var eras_map: Dictionary = {} # int -> Array[TechData]
	var tech_by_id: Dictionary = {} # StringName -> TechData
	var children_map: Dictionary = {} # StringName -> Array[StringName]
	for tid in _registry.get_all_tech_ids():
		var t := _registry.get_tech(tid)
		if t == null:
			continue
		tech_by_id[tid] = t
		if not eras_map.has(t.era):
			eras_map[t.era] = []
		(eras_map[t.era] as Array).append(t)
		for pid in t.prerequisites:
			if not children_map.has(pid):
				children_map[pid] = [tid]
			else:
				(children_map[pid] as Array).append(tid)

	var sorted_eras: Array[int] = []
	for e in eras_map.keys():
		sorted_eras.append(int(e))
	sorted_eras.sort()

	# 2. Place each Era top-to-bottom with bounded-width Sugiyama layering!
	var cursor_y := 14.0
	var placed_center_x: Dictionary = {} # StringName -> float
	var node_row_index: Dictionary = {} # StringName -> int
	var row_top_y: Array[float] = []
	var row_bottom_y: Array[float] = []
	var global_row := 0

	for era in sorted_eras:
		if cursor_y > 16.0:
			cursor_y += ERA_TOP_GAP
		_era_banner_rects[era] = Rect2(
			Vector2(SIDE_GUTTER_X, cursor_y),
			Vector2(content_w, ERA_BANNER_HEIGHT)
		)
		cursor_y += ERA_BANNER_HEIGHT + ERA_AFTER_BANNER_GAP

		var techs: Array = eras_map[era]
		# Exact topological depth within this era (respecting all real prerequisites!)
		var depth_map: Dictionary = {}
		for t in techs:
			depth_map[t.id] = 0
		for _iter in range(techs.size()):
			var changed := false
			for t in techs:
				var d := int(depth_map[t.id])
				for pid in t.prerequisites:
					if depth_map.has(pid):
						var cand := int(depth_map[pid]) + 1
						if cand > d:
							d = cand
							changed = true
				depth_map[t.id] = d
			if not changed:
				break

		var max_d := 0
		for dv in depth_map.values():
			max_d = maxi(max_d, int(dv))

		var topo_layers: Array = []
		for _r in range(max_d + 1):
			topo_layers.append([])
		for t in techs:
			(topo_layers[int(depth_map[t.id])] as Array).append(t)

		# Wrap any layer wider than _layout_cols into balanced sub-rows
		# (prioritizing nodes with intra-era children into the lower sub-row closest to their children!)
		var visual_rows: Array = []
		for l_idx in range(topo_layers.size()):
			var layer_nodes: Array = topo_layers[l_idx]
			if layer_nodes.is_empty():
				continue
			if layer_nodes.size() <= _layout_cols:
				visual_rows.append(layer_nodes)
			else:
				# Partition into nodes without intra-era children (upper sub-rows) and nodes with intra-era children (bottom sub-row)
				var leaves: Array = []
				var parents: Array = []
				for t in layer_nodes:
					var has_intra_child := false
					for cid in children_map.get(t.id, []):
						if depth_map.has(cid):
							has_intra_child = true
							break
					if has_intra_child:
						parents.append(t)
					else:
						leaves.append(t)

				var ordered_all: Array = []
				ordered_all.append_array(leaves)
				ordered_all.append_array(parents)

				var n := ordered_all.size()
				var num_sub := int(ceil(float(n) / float(_layout_cols)))
				var base_sz := n / num_sub
				var extra := n % num_sub
				var offset := 0
				for s in range(num_sub):
					var take := base_sz + (1 if s < extra else 0)
					var sub: Array = []
					for k in range(take):
						sub.append(ordered_all[offset + k])
					offset += take
					visual_rows.append(sub)

		# Place each visual row onto the strict _layout_cols column grid using barycenter + branch affinity!
		for r_idx in range(visual_rows.size()):
			var row_techs: Array = visual_rows[r_idx]
			var ideal_x_map: Dictionary = {}
			for t in row_techs:
				ideal_x_map[t.id] = _compute_ideal_x(t, placed_center_x, col_x, card_w)

			row_techs.sort_custom(func(a: TechData, b: TechData) -> bool:
				var xa := float(ideal_x_map[a.id])
				var xb := float(ideal_x_map[b.id])
				if absf(xa - xb) > 1.0:
					return xa < xb
				return a.order_index < b.order_index
			)

			# Assign each tech in this row to a distinct grid column [0 .. _layout_cols-1] closest to its ideal_x
			var assigned_cols := _assign_row_columns(row_techs, ideal_x_map, col_x, card_w)

			row_top_y.append(cursor_y)
			row_bottom_y.append(cursor_y + card_h)

			for i in range(row_techs.size()):
				var t: TechData = row_techs[i]
				var ci: int = assigned_cols[i]
				var pos := Vector2(col_x[ci], cursor_y)
				var rect := Rect2(pos, Vector2(card_w, card_h))
				_card_rects[t.id] = rect
				placed_center_x[t.id] = rect.get_center().x
				node_row_index[t.id] = global_row

				var card := TechTreeCard.new(t.id)
				card.position = pos
				card.card_selected.connect(_on_card_selected)
				card.card_activated.connect(_on_card_activated)
				card.card_hovered.connect(_on_card_hovered)
				card.card_unhovered.connect(_on_card_unhovered)
				_canvas.add_child(card)
				_cards[t.id] = card

			cursor_y += card_h
			if r_idx < visual_rows.size() - 1:
				cursor_y += ROW_GAP_Y
			global_row += 1

	_canvas_size = Vector2(canvas_w, cursor_y + BOTTOM_PADDING)
	_canvas.custom_minimum_size = _canvas_size
	_canvas.size = _canvas_size
	_lines_layer.custom_minimum_size = _canvas_size

	# 3. Route all edges strictly along obstacle-free horizontal & vertical corridors!
	_route_all_edges_corridors(tech_by_id, node_row_index, row_top_y, row_bottom_y, vert_corridors)
	_lines_layer.set_geometry(_era_banner_rects, _edges, _card_rects, children_map)
	_layout_built = true
	_update_canvas_bounds()


func _compute_ideal_x(tech: TechData, placed_x: Dictionary, col_x: Array[float], card_w: float) -> float:
	var sum := 0.0
	var cnt := 0
	for pid in tech.prerequisites:
		if placed_x.has(pid):
			sum += float(placed_x[pid])
			cnt += 1
	var min_cx := col_x[0] + card_w * 0.5
	var max_cx := col_x[col_x.size() - 1] + card_w * 0.5
	var aff := float(BRANCH_AFFINITY.get(tech.branch, 0.5))
	var branch_x := lerpf(min_cx, max_cx, aff)
	if cnt > 0:
		# 80% prerequisite barycenter (short edges!) + 20% branch affinity (visual grouping)
		return (sum / float(cnt)) * 0.80 + branch_x * 0.20
	return branch_x


func _assign_row_columns(row_techs: Array, ideal_x_map: Dictionary, col_x: Array[float], card_w: float) -> Array[int]:
	var n := row_techs.size()
	var m := col_x.size()
	var assigned: Array[int] = []
	if n >= m:
		for i in range(n):
			assigned.append(mini(i, m - 1))
		return assigned

	# Place each sorted tech in its closest available column while preserving left-to-right order!
	var prev_col := -1
	for i in range(n):
		var t: TechData = row_techs[i]
		var ix := float(ideal_x_map[t.id])
		var min_c := prev_col + 1
		var max_c := m - (n - i)
		var best_c := min_c
		var best_d := INF
		for c in range(min_c, max_c + 1):
			var cx := col_x[c] + card_w * 0.5
			var d := absf(cx - ix)
			if d < best_d:
				best_d = d
				best_c = c
		assigned.append(best_c)
		prev_col = best_c
	return assigned


func _route_all_edges_corridors(
	tech_by_id: Dictionary,
	node_row_index: Dictionary,
	row_top_y: Array[float],
	row_bottom_y: Array[float],
	vert_corridors: Array[float]
) -> void:
	_edges.clear()
	var incoming_list: Dictionary = {}
	var outgoing_list: Dictionary = {}
	for tid in tech_by_id:
		var t: TechData = tech_by_id[tid]
		var plist: Array[StringName] = []
		for pid in t.prerequisites:
			if _card_rects.has(pid):
				plist.append(pid)
				if not outgoing_list.has(pid):
					outgoing_list[pid] = [tid]
				else:
					(outgoing_list[pid] as Array).append(tid)
		plist.sort_custom(func(a: StringName, b: StringName) -> bool:
			return (_card_rects[a] as Rect2).get_center().x < (_card_rects[b] as Rect2).get_center().x
		)
		incoming_list[tid] = plist

	for pid in outgoing_list:
		(outgoing_list[pid] as Array).sort_custom(func(a: StringName, b: StringName) -> bool:
			return (_card_rects[a] as Rect2).get_center().x < (_card_rects[b] as Rect2).get_center().x
		)

	var corridor_usage: Dictionary = {} # int corridor_idx -> int count (for slight lane stagger)
	var row_gap_usage: Dictionary = {} # int row_idx -> int count

	for tid in tech_by_id:
		if not _card_rects.has(tid):
			continue
		var dst_rect: Rect2 = _card_rects[tid]
		var dst_row := int(node_row_index.get(tid, 0))
		var plist: Array = incoming_list.get(tid, [])
		var n_in := plist.size()

		for p_i in range(n_in):
			var pid: StringName = plist[p_i]
			var src_rect: Rect2 = _card_rects[pid]
			var src_row := int(node_row_index.get(pid, 0))

			var olist: Array = outgoing_list.get(pid, [])
			var o_idx := olist.find(tid)
			var src_off_x := 0.0
			if olist.size() > 1 and o_idx >= 0:
				src_off_x = (float(o_idx) - float(olist.size() - 1) * 0.5) * 18.0
			var dst_off_x := 0.0
			if n_in > 1:
				dst_off_x = (float(p_i) - float(n_in - 1) * 0.5) * 20.0

			var src_pt := Vector2(src_rect.get_center().x + src_off_x, src_rect.end.y)
			var dst_pt := Vector2(dst_rect.get_center().x + dst_off_x, dst_rect.position.y)

			var pts := PackedVector2Array()
			var row_span := dst_row - src_row

			if row_span == 1:
				# Adjacent row: guaranteed clean orthogonal elbow inside the horizontal gap between src_row and dst_row!
				var gap_top := row_bottom_y[src_row]
				var gap_bot := row_top_y[dst_row]
				var u := int(row_gap_usage.get(src_row, 0))
				row_gap_usage[src_row] = u + 1
				var stagger := float((u % 5) - 2) * 3.0
				var mid_y := clampf((gap_top + gap_bot) * 0.5 + stagger, gap_top + 6.0, gap_bot - 6.0)
				if absf(src_pt.x - dst_pt.x) < 2.0:
					pts.append(src_pt)
					pts.append(dst_pt)
				else:
					pts.append(src_pt)
					pts.append(Vector2(src_pt.x, mid_y))
					pts.append(Vector2(dst_pt.x, mid_y))
					pts.append(dst_pt)
			else:
				# Multi-row or cross-era edge: route down the NEAREST inter-column vertical corridor (ZERO card crossings!)
				var avg_x := (src_pt.x + dst_pt.x) * 0.5
				var best_ci := 0
				var best_d := INF
				for ci in range(vert_corridors.size()):
					var d := absf(vert_corridors[ci] - avg_x)
					if d < best_d:
						best_d = d
						best_ci = ci
				var cu := int(corridor_usage.get(best_ci, 0))
				corridor_usage[best_ci] = cu + 1
				var lane_shift := float((cu % 5) - 2) * 3.2
				var vx := vert_corridors[best_ci] + lane_shift

				var exit_y := src_rect.end.y + 10.0 + float(cu % 3) * 3.0
				var enter_y := dst_rect.position.y - 10.0 - float(p_i % 3) * 3.0
				pts.append(src_pt)
				pts.append(Vector2(src_pt.x, exit_y))
				pts.append(Vector2(vx, exit_y))
				pts.append(Vector2(vx, enter_y))
				pts.append(Vector2(dst_pt.x, enter_y))
				pts.append(dst_pt)

			_edges.append({
				"from": pid,
				"to": tid,
				"points": pts,
			})


# ==============================================================================
# REFRESH & STATE SYNCHRONIZATION
# ==============================================================================

func refresh() -> void:
	if _simulation == null or _registry == null:
		return
	if not _layout_built:
		_rebuild_layout()

	var total_techs := _registry.get_all_tech_ids().size()
	var unlocked_total := _simulation.get_unlocked_tech_count()
	_progress_summary_lbl.text = "%d / %d maîtrisées • Ctrl+Molette : zoom • Glisser : déplacer" % [unlocked_total, total_techs]
	if _no_house_banner != null:
		_no_house_banner.visible = not _simulation.has_research_building()
		var goal := _simulation.next_opening_goal()
		var notice := _no_house_banner.get_child(0) as Label
		if notice != null:
			notice.text = "Construisez une Maison de Vie dans l’onglet Savoirs pour lancer la recherche." if goal.is_empty() else "Avant la recherche • %s (%s) — %s" % [goal.title_fr, goal.progress_text, goal.hint_fr]
	_refresh_queue_bar()

	for era_idx in _era_jump_buttons:
		var btn: Button = _era_jump_buttons[era_idx]
		var era_ids := _registry.get_tech_ids_for_era(era_idx)
		var era_done := _simulation.get_era_unlocked_count(era_idx)
		btn.text = "%s (%d/%d)" % [str(ERA_SHORT_LABELS.get(era_idx, "Ère %d" % era_idx)), era_done, era_ids.size()]

	for tid in _cards:
		var card: TechTreeCard = _cards[tid]
		card.update_from_simulation(_simulation, _registry, _item_icon_fn)

	_lines_layer.update_states(_simulation, _registry, _hovered_tech_id, _selected_tech_id)
	_update_highlights()
	_refresh_details_panel()


func _update_highlights() -> void:
	# Highlight strictly on clicked selection: only the selected tech and the prerequisite path leading to it.
	var focus_id := _selected_tech_id
	var prereq_set: Dictionary = {}
	if focus_id != &"" and _registry != null:
		_collect_prereq_ancestors(focus_id, prereq_set)

	for tid in _cards:
		var card: TechTreeCard = _cards[tid]
		if tid == _selected_tech_id:
			card.set_highlight_mode(TechTreeCard.HighlightMode.SELECTED)
		elif prereq_set.has(tid):
			card.set_highlight_mode(TechTreeCard.HighlightMode.PREREQ)
		elif _selected_tech_id != &"":
			card.set_highlight_mode(TechTreeCard.HighlightMode.DIMMED)
		else:
			card.set_highlight_mode(TechTreeCard.HighlightMode.NORMAL)


func _collect_prereq_ancestors(tid: StringName, out_set: Dictionary) -> void:
	var t := _registry.get_tech(tid)
	if t == null:
		return
	for pid in t.prerequisites:
		if not out_set.has(pid):
			out_set[pid] = true
			_collect_prereq_ancestors(pid, out_set)


func _collect_dependents(tid: StringName, out_set: Dictionary) -> void:
	for other_id in _registry.get_all_tech_ids():
		var ot := _registry.get_tech(other_id)
		if ot != null and ot.prerequisites.has(tid) and not out_set.has(other_id):
			out_set[other_id] = true
			_collect_dependents(other_id, out_set)


func _refresh_details_panel() -> void:
	if _simulation == null or _registry == null:
		return
	if _selected_tech_id == &"":
		_selected_tech_id = _pick_focus_tech_id()
	var tech := _registry.get_tech(_selected_tech_id)
	if tech == null:
		return

	var tex := AssetLibrary.get_tech_icon(tech.id)
	if tex == null:
		if not tech.unlocks_buildings.is_empty():
			tex = AssetLibrary.get_building_sprite(tech.unlocks_buildings[0])
		elif not tech.unlocks_monuments.is_empty():
			tex = AssetLibrary.get_building_sprite(tech.unlocks_monuments[0])
		if tex == null:
			tex = AssetLibrary.get_resource_icon(DataRegistry.ITEM_PAPYRUS_SCROLL)
	_detail_icon_rect.texture = tex
	_detail_title_lbl.text = tech.display_name
	_detail_era_lbl.text = str(ERA_FULL_TITLES.get(tech.era, "Ère %d" % tech.era))
	_detail_desc_lbl.text = tech.description
	if _skip_peaceful_suggestion(tech.id):
		_detail_desc_lbl.text = "Mode paisible · Aucun raid. Cette recherche est facultative et ne bloque aucune filière civile."

	for c in _detail_prereqs_vbox.get_children():
		c.queue_free()
	if tech.prerequisites.is_empty():
		var none_l := Label.new()
		none_l.text = "Aucun — technologie fondatrice"
		none_l.add_theme_font_size_override("font_size", 11)
		none_l.add_theme_color_override("font_color", Color(0.55, 0.88, 0.65))
		_detail_prereqs_vbox.add_child(none_l)
	else:
		for pid in tech.prerequisites:
			var done := _simulation.is_tech_unlocked(pid)
			var btn := Button.new()
			btn.text = "%s %s" % ["✓" if done else "⊘", _registry.get_tech_display_name(pid)]
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.focus_mode = Control.FOCUS_NONE
			btn.custom_minimum_size = Vector2(0, 24)
			btn.add_theme_font_size_override("font_size", 11)
			btn.add_theme_color_override("font_color", Color(0.46, 0.92, 0.62) if done else Color(0.95, 0.72, 0.45))
			var cap_pid := pid
			btn.pressed.connect(func() -> void:
				_select_tech(cap_pid)
				scroll_to_tech(cap_pid, true)
			)
			_detail_prereqs_vbox.add_child(btn)

	for c in _detail_unlocks_vbox.get_children():
		c.queue_free()
	for bid in tech.unlocks_buildings:
		var b := _registry.get_building(bid)
		if b != null:
			_add_unlock_row(AssetLibrary.get_building_sprite(bid), "Bâtiment : %s" % b.display_name)
	if tech.targeted_speed_bonus > 0:
		for target in tech.production_targets:
			_add_unlock_row(AssetLibrary.get_building_sprite(target), "%s (+%d %%)" % [_registry.get_building_display_name(target), roundi(tech.targeted_speed_bonus * 100)])
	if tech.id == &"logistics":
		_add_unlock_row(null, "Spécialisation du royaume dans Empire (G)")
	for bid in tech.unlocks_upgrades:
		_add_unlock_row(AssetLibrary.get_building_sprite(bid), "Amélioration : " + _registry.get_building_display_name(bid))
	for rid in tech.unlocks_recipes:
		var recipe := _registry.get_recipe(rid)
		var workshop := _registry.get_building(recipe.building_id)
		var requirement := workshop.display_name
		if workshop.required_tech_id != tech.id and not _simulation.is_tech_unlocked(workshop.required_tech_id):
			requirement += " · " + _registry.get_tech_display_name(workshop.required_tech_id)
		_add_unlock_row(null, "Recette : %s (%s)" % [recipe.display_name, requirement])
	for r_id in tech.unlocks_roads:
		if r_id == WorldGrid.ROAD_PAVED:
			_add_unlock_row(AssetLibrary.get_tile_texture(&"road_paved"), "Infrastructure : Route pavée (×1,75)")
		elif r_id == WorldGrid.ROAD_ROYAL:
			_add_unlock_row(AssetLibrary.get_tile_texture(&"road_royal"), "Infrastructure : Route royale (×2,3)")
	for mid in tech.unlocks_monuments:
		var m := _registry.get_building(mid)
		if m != null:
			_add_unlock_row(AssetLibrary.get_building_sprite(mid), "Monument : %s" % m.display_name)
	for dep_id in tech.reveals_deposit_hints:
		var item_d := _registry.get_item(dep_id)
		var it_tex: Texture2D = _item_icon_fn.call(item_d, 18) if _item_icon_fn.is_valid() else AssetLibrary.get_resource_icon(dep_id)
		_add_unlock_row(it_tex, "Boussole : repère les gisements (%s)" % _registry.get_item_display_name(dep_id))
	if tech.unlocks_carts:
		_add_unlock_row(null, "Transport : Traîneaux en bois (6 unités / trajet)")
	if tech.unlocks_tier2_upgrades:
		_add_unlock_row(null, "Évolution : Ateliers Niv. 2 (×1,8 cadence)")
	if tech.global_worker_speed_bonus > 0.0:
		_add_unlock_row(null, "Bonus : +%d %% vitesse sur toutes les routes" % int(round(tech.global_worker_speed_bonus * 100.0)))
	if tech.warehouse_capacity > 0:
		_add_unlock_row(null, "Stock partagé du royaume • %d unités par ressource" % tech.warehouse_capacity)
	if tech.workshop_storage_multiplier_bonus > 0.0:
		_add_unlock_row(null, "Bonus : +%d %% capacité tampon des ateliers" % int(round(tech.workshop_storage_multiplier_bonus * 100.0)))
	if tech.extractor_speed_bonus > 0.0:
		_add_unlock_row(null, "Bonus : +%d %% cadence des extracteurs" % int(round(tech.extractor_speed_bonus * 100.0)))
	if tech.unlocks_remote_planning:
		_add_unlock_row(null, "Planification : fondations à distance dans tous les secteurs découverts")
	if tech.processor_speed_bonus > 0.0:
		_add_unlock_row(null, "Bonus : +%d %% cadence des ateliers" % int(round(tech.processor_speed_bonus * 100.0)))
	if tech.load_time_reduction > 0.0:
		_add_unlock_row(null, "Bonus : -%d %% temps de chargement" % int(round(tech.load_time_reduction * 100.0)))
	if tech.ration_bonus_upgrade > 0.0:
		_add_unlock_row(null, "Bonus : Buff Pain & Bière porté à +75 %")

	for c in _detail_costs_vbox.get_children():
		c.queue_free()
	var unlocked := _simulation.is_tech_unlocked(tech.id)
	var breakdown := _simulation.get_tech_supply_breakdown(tech.id)
	var scaled_cost := _simulation.get_scaled_tech_cost(tech.id)
	for key in scaled_cost:
		var item_id := StringName(key)
		var req_qty := int(scaled_cost[key])
		var info: Dictionary = breakdown.get(item_id, {})
		var paid_qty := int(info.get("delivered", _simulation.get_tech_contributed(tech.id, item_id)))
		var resv_qty := int(info.get("reserved", 0))
		var pocket_qty := int(info.get("player_pocket", 0))
		var item_data := _registry.get_item(item_id)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var ic := TextureRect.new()
		ic.custom_minimum_size = Vector2(18, 18)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		if _item_icon_fn.is_valid():
			ic.texture = _item_icon_fn.call(item_data, 18)
		else:
			ic.texture = AssetLibrary.get_resource_icon(item_id)
		row.add_child(ic)

		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = "%d / %d %s" % [paid_qty, req_qty, _registry.get_item_display_name_for_qty(item_id, req_qty)]
		lbl.add_theme_font_size_override("font_size", 11)
		var met := unlocked or paid_qty >= req_qty
		lbl.add_theme_color_override("font_color", Color(0.45, 0.90, 0.58) if met else KemetTheme.TEXT_ON_LAPIS)
		row.add_child(lbl)

		if not met:
			var st_lbl := Label.new()
			var parts: PackedStringArray = []
			if resv_qty > 0:
				parts.append("↗%d" % resv_qty)
			if pocket_qty > 0:
				parts.append("Sac:%d" % pocket_qty)
			var stock_qty := _simulation.get_global_stock(item_id)
			if parts.is_empty():
				parts.append("Stock:%d" % stock_qty)
			st_lbl.text = " ".join(parts)
			st_lbl.tooltip_text = "Livrées : %d | Réservées/En transit : %d | Sac : %d | Stock global : %d" % [paid_qty, resv_qty, pocket_qty, stock_qty]
			st_lbl.add_theme_font_size_override("font_size", 10)
			st_lbl.add_theme_color_override("font_color", KemetTheme.TURQUOISE if resv_qty > 0 else (KemetTheme.GOLD_BRIGHT if stock_qty > 0 else Color(0.86, 0.52, 0.46)))
			row.add_child(st_lbl)
		_detail_costs_vbox.add_child(row)
		if not met and DataRegistry.SCIENCE_PRODUCERS.has(item_id):
			_add_supply_hint(DataRegistry.SCIENCE_PRODUCERS[item_id])

	if not unlocked and not _simulation.has_research_building():
		var hint_hol := Label.new()
		hint_hol.text = "Construisez une Maison de Vie reliée à une route pour livrer automatiquement les recherches." if _simulation.is_building_unlocked(&"house_of_life") else "Produisez quatre tablettes pour débloquer la Maison de Vie."
		hint_hol.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint_hol.add_theme_font_size_override("font_size", 10)
		hint_hol.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
		_detail_costs_vbox.add_child(hint_hol)

	var ratio := _simulation.get_tech_progress_ratio(tech.id)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.32, 0.84, 0.56) if unlocked else (KemetTheme.TURQUOISE if _simulation.active_research_id == tech.id else KemetTheme.GOLD_BRIGHT)
	fill.set_corner_radius_all(4)
	_detail_progress_bar.add_theme_stylebox_override("fill", fill)
	_detail_progress_bar.value = 100.0 if unlocked else ratio * 100.0
	_detail_progress_lbl.text = "Maîtrisée (100 %)" if unlocked else "Progression : %d %%" % int(round(ratio * 100.0))

	var prereqs_ok := _simulation.are_tech_prerequisites_met(tech.id)
	var is_auto := (_simulation.active_research_id == tech.id)
	var check := _simulation.can_contribute_to_tech(tech.id)

	if unlocked:
		_detail_status_hint.text = "✦ Cette connaissance illumine déjà votre royaume."
		_detail_status_hint.add_theme_color_override("font_color", Color(0.46, 0.92, 0.62))
		_detail_action_btn.text = "✓ Débloqué"
		_detail_action_btn.disabled = true
		_detail_action_btn.theme_type_variation = &""
		_detail_auto_btn.visible = false
		if _detail_queue_btn != null:
			_detail_queue_btn.visible = false
	elif not prereqs_ok:
		_detail_status_hint.text = str(check["reason_fr"])
		_detail_status_hint.add_theme_color_override("font_color", Color(0.95, 0.66, 0.44))
		_detail_action_btn.text = "⊘ Verrouillé"
		_detail_action_btn.disabled = true
		_detail_action_btn.theme_type_variation = &""
		_detail_auto_btn.visible = false
		if _detail_queue_btn != null:
			_detail_queue_btn.visible = true
			var in_q := _simulation.research_queue.has(tech.id)
			_detail_queue_btn.text = "✓ Déjà en file d'attente" if in_q else "+ File d'attente (avec prérequis)"
			_detail_queue_btn.disabled = in_q
	else:
		_detail_auto_btn.visible = true
		if _detail_queue_btn != null:
			_detail_queue_btn.visible = not is_auto
			var in_q2 := _simulation.research_queue.has(tech.id)
			_detail_queue_btn.text = "✓ En file d'attente" if in_q2 else "+ Ajouter à la file d'attente"
			_detail_queue_btn.disabled = in_q2
		_detail_auto_btn.text = "✦ Recherche auto active (Désactiver)" if is_auto else "✦ Activer la recherche auto"
		_detail_auto_btn.theme_type_variation = &"GoldAction" if is_auto else &""
		var near_hol := bool(check.get("near_research", false))
		if bool(check["can_finish"]):
			_detail_status_hint.text = "Toutes les ressources sont prêtes dans votre sac !"
			_detail_status_hint.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
			_detail_action_btn.text = "Déposer et terminer"
			_detail_action_btn.tooltip_text = "Dépose les ressources de votre sac dans la Maison de Vie proche."
			_detail_action_btn.disabled = false
			_detail_action_btn.theme_type_variation = &"GoldAction"
		elif bool(check["ok"]):
			_detail_status_hint.text = "Contribution manuelle disponible près de la Maison de Vie."
			_detail_status_hint.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS_MUTED)
			_detail_action_btn.text = "Déposer les ressources du sac"
			_detail_action_btn.tooltip_text = "Dépose les ressources compatibles de votre sac dans la Maison de Vie proche."
			_detail_action_btn.disabled = false
			_detail_action_btn.theme_type_variation = &""
		elif not near_hol:
			_detail_status_hint.text = str(check["reason_fr"])
			_detail_status_hint.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
			_detail_action_btn.text = "Approchez-vous d'une Maison de Vie"
			_detail_action_btn.tooltip_text = "Approchez votre personnage d'une Maison de Vie opérationnelle pour contribuer manuellement (les ouvriers l'approvisionnent automatiquement)."
			_detail_action_btn.disabled = true
			_detail_action_btn.theme_type_variation = &""
		else:
			_detail_status_hint.text = str(check["reason_fr"])
			_detail_status_hint.add_theme_color_override("font_color", Color(0.95, 0.62, 0.52))
			_detail_action_btn.text = "Aucune ressource dans votre sac"
			_detail_action_btn.tooltip_text = "Prenez des ressources compatibles dans votre sac (E) près d'un entrepôt ou atelier."
			_detail_action_btn.disabled = true
			_detail_action_btn.theme_type_variation = &""


func _scroll_queue_by(delta_x: int) -> void:
	if _queue_scroll == null:
		return
	var target := maxi(0, _queue_scroll.scroll_horizontal + delta_x)
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_CUBIC)
	tw.set_ease(Tween.EASE_OUT)
	tw.tween_property(_queue_scroll, "scroll_horizontal", target, 0.18)


func _resolve_tech_icon(tech: TechData) -> Texture2D:
	var tex := AssetLibrary.get_tech_icon(tech.id)
	if tex == null:
		if not tech.unlocks_buildings.is_empty():
			tex = AssetLibrary.get_building_sprite(tech.unlocks_buildings[0])
		elif not tech.unlocks_monuments.is_empty():
			tex = AssetLibrary.get_building_sprite(tech.unlocks_monuments[0])
		else:
			tex = AssetLibrary.get_resource_icon(DataRegistry.ITEM_PAPYRUS_SCROLL)
	return tex


func _refresh_queue_bar() -> void:
	if _simulation == null or _registry == null or _queue_items_hbox == null:
		return
	var m := _simulation.get_research_metrics()
	var is_paused := bool(m["paused"])
	if _queue_pause_btn != null:
		_queue_pause_btn.text = "Reprendre" if is_paused else "Pause"
		if is_paused:
			_queue_pause_btn.add_theme_stylebox_override("normal", KemetTheme.make_box(Color(0.32, 0.21, 0.06, 0.96), KemetTheme.GOLD_BRIGHT, 6, 1, 8, 3, 0))
			_queue_pause_btn.add_theme_color_override("font_color", Color(1.0, 0.94, 0.76))
		else:
			_queue_pause_btn.remove_theme_stylebox_override("normal")
			_queue_pause_btn.remove_theme_color_override("font_color")

	var labs_w := int(m["labs_working"])
	var labs_t := int(m["labs_total"])
	if _queue_labs_lbl != null:
		_queue_labs_lbl.text = "Maisons de Vie : %d/%d" % [labs_w, labs_t]
		_queue_labs_lbl.add_theme_color_override("font_color", KemetTheme.TURQUOISE if labs_w > 0 else KemetTheme.TEXT_ON_LAPIS)

	var actual_pm := float(m["actual_per_min"])
	var cap_pm := float(m["capacity_per_min"])
	if _queue_rate_lbl != null:
		_queue_rate_lbl.text = "%.1f / %.0f packs/min" % [actual_pm, cap_pm]
		_queue_rate_lbl.add_theme_color_override("font_color", KemetTheme.TURQUOISE if actual_pm > 0.05 else KemetTheme.GOLD_BRIGHT)
	if _queue_rate_bar != null:
		var ratio := clampf(actual_pm / maxf(1.0, cap_pm), 0.0, 1.0)
		_queue_rate_bar.value = ratio * 100.0

	var bn := str(m.get("bottleneck_fr", ""))
	if _queue_alert_pill != null and _queue_alert_lbl != null:
		if is_paused:
			_queue_alert_lbl.text = "Recherche en pause"
			_queue_alert_pill.visible = true
		elif not bn.is_empty():
			_queue_alert_lbl.text = bn
			_queue_alert_pill.visible = true
		else:
			_queue_alert_pill.visible = false

	for ch in _queue_items_hbox.get_children():
		ch.queue_free()

	var act_id: StringName = m["active_id"]
	var q: Array = m["queue"]
	if _queue_count_lbl != null:
		if act_id == &"" and q.is_empty():
			_queue_count_lbl.text = "File vide"
		elif q.is_empty():
			_queue_count_lbl.text = "1 en cours"
		else:
			_queue_count_lbl.text = "1 en cours • %d en attente" % q.size()

	if act_id != &"":
		_add_queue_chip(act_id, true, -1, 0)
	for i in range(q.size()):
		if act_id != &"" or i > 0:
			var arrow := Label.new()
			arrow.text = "›"
			arrow.add_theme_font_size_override("font_size", 16)
			arrow.add_theme_color_override("font_color", Color(KemetTheme.GOLD_DIM.r, KemetTheme.GOLD_DIM.g, KemetTheme.GOLD_DIM.b, 0.85))
			arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_queue_items_hbox.add_child(arrow)
		_add_queue_chip(StringName(q[i]), false, i, q.size())
	if act_id == &"" and q.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "Aucune recherche active — sélectionnez une technologie dans l'arbre pour lancer ou planifier la file."
		empty_lbl.add_theme_font_size_override("font_size", 11)
		empty_lbl.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS_MUTED)
		_queue_items_hbox.add_child(empty_lbl)

	var total_cards := (1 if act_id != &"" else 0) + q.size()
	var show_steppers := total_cards >= 3
	if _queue_scroll_left_btn != null:
		_queue_scroll_left_btn.visible = show_steppers
	if _queue_scroll_right_btn != null:
		_queue_scroll_right_btn.visible = show_steppers


func _add_queue_chip(tid: StringName, is_active: bool, q_idx: int, q_len: int) -> void:
	var t := _registry.get_tech(tid)
	if t == null:
		return
	var chip := PanelContainer.new()
	chip.custom_minimum_size = Vector2(246, 44) if is_active else Vector2(212, 44)
	if is_active:
		chip.add_theme_stylebox_override("panel", KemetTheme.make_box(Color(0.072, 0.215, 0.315, 0.98), KemetTheme.TURQUOISE, 8, 2, 7, 5, 0))
	else:
		chip.add_theme_stylebox_override("panel", KemetTheme.make_box(Color(0.058, 0.140, 0.228, 0.95), Color(KemetTheme.GOLD_DIM, 0.78), 8, 1, 7, 5, 0))

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 7)
	chip.add_child(h)

	# Order number medallion for queued items
	if not is_active:
		var num_badge := PanelContainer.new()
		num_badge.custom_minimum_size = Vector2(20, 20)
		num_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		num_badge.add_theme_stylebox_override("panel", KemetTheme.make_box(Color(0.14, 0.19, 0.25, 0.95), KemetTheme.GOLD_DIM, 10, 1, 0, 0, 0))
		var num_lbl := Label.new()
		num_lbl.text = str(q_idx + 1)
		num_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		num_lbl.add_theme_font_size_override("font_size", 10)
		num_lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
		num_badge.add_child(num_lbl)
		h.add_child(num_badge)

	# Painted tech icon medallion (clickable to focus tech)
	var icon_frame := PanelContainer.new()
	icon_frame.custom_minimum_size = Vector2(32, 32)
	icon_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var ic_border := KemetTheme.TURQUOISE if is_active else KemetTheme.GOLD_DIM
	icon_frame.add_theme_stylebox_override("panel", KemetTheme.make_box(Color(0.03, 0.08, 0.14, 0.96), Color(ic_border, 0.75), 6, 1, 2, 2, 0))
	var ic_tex := _resolve_tech_icon(t)
	if ic_tex != null:
		var ic := TextureRect.new()
		ic.texture = ic_tex
		ic.custom_minimum_size = Vector2(26, 26)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_frame.add_child(ic)
	h.add_child(icon_frame)

	# Center info column (clickable title + progress bar or era subtitle)
	var mid_v := VBoxContainer.new()
	mid_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mid_v.add_theme_constant_override("separation", 3)
	h.add_child(mid_v)

	var top_line := HBoxContainer.new()
	top_line.add_theme_constant_override("separation", 4)
	mid_v.add_child(top_line)

	var name_btn := Button.new()
	name_btn.text = t.display_name
	name_btn.flat = true
	name_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	name_btn.clip_text = true
	name_btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_btn.focus_mode = Control.FOCUS_NONE
	name_btn.custom_minimum_size = Vector2(72, 18)
	name_btn.add_theme_font_size_override("font_size", 11)
	name_btn.add_theme_color_override("font_color", Color(0.98, 0.95, 0.87) if is_active else KemetTheme.TEXT_ON_LAPIS)
	name_btn.add_theme_color_override("font_hover_color", KemetTheme.GOLD_BRIGHT)
	name_btn.tooltip_text = "Centrer sur « %s »" % t.display_name
	name_btn.pressed.connect(func() -> void:
		_select_tech(tid)
		scroll_to_tech(tid, true)
	)
	top_line.add_child(name_btn)

	var ratio := _simulation.get_tech_progress_ratio(tid)
	if is_active:
		var pct_lbl := Label.new()
		pct_lbl.text = "%d%%" % int(round(ratio * 100.0))
		pct_lbl.add_theme_font_size_override("font_size", 11)
		pct_lbl.add_theme_color_override("font_color", KemetTheme.TURQUOISE)
		top_line.add_child(pct_lbl)

		var p_bar := ProgressBar.new()
		p_bar.min_value = 0.0
		p_bar.max_value = 100.0
		p_bar.value = ratio * 100.0
		p_bar.show_percentage = false
		p_bar.custom_minimum_size = Vector2(0, 5)
		var pb_bg := StyleBoxFlat.new()
		pb_bg.bg_color = Color(0.025, 0.075, 0.13, 0.96)
		pb_bg.set_corner_radius_all(3)
		var pb_fill := StyleBoxFlat.new()
		pb_fill.bg_color = KemetTheme.TURQUOISE
		pb_fill.set_corner_radius_all(3)
		p_bar.add_theme_stylebox_override("background", pb_bg)
		p_bar.add_theme_stylebox_override("fill", pb_fill)
		mid_v.add_child(p_bar)
	else:
		var sub_lbl := Label.new()
		var era_short := str(ERA_SHORT_LABELS.get(t.era, "Ère %d" % t.era))
		sub_lbl.text = ("%s • %d%%" % [era_short, int(round(ratio * 100.0))]) if ratio > 0.005 else ("%s • En attente" % era_short)
		sub_lbl.add_theme_font_size_override("font_size", 9)
		sub_lbl.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS_MUTED)
		mid_v.add_child(sub_lbl)

	# Compact right-side micro-actions (reorder + remove)
	var actions_h := HBoxContainer.new()
	actions_h.add_theme_constant_override("separation", 1)
	actions_h.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(actions_h)

	if not is_active and q_idx > 0:
		var up_b := Button.new()
		up_b.text = "‹"
		up_b.flat = true
		up_b.focus_mode = Control.FOCUS_NONE
		up_b.custom_minimum_size = Vector2(18, 22)
		up_b.add_theme_font_size_override("font_size", 13)
		up_b.add_theme_color_override("font_color", KemetTheme.GOLD_DIM)
		up_b.add_theme_color_override("font_hover_color", KemetTheme.GOLD_BRIGHT)
		up_b.tooltip_text = "Avancer dans la file"
		up_b.pressed.connect(func() -> void:
			_simulation.move_research_in_queue(tid, -1)
			refresh()
		)
		actions_h.add_child(up_b)
	if not is_active and q_idx < q_len - 1:
		var dn_b := Button.new()
		dn_b.text = "›"
		dn_b.flat = true
		dn_b.focus_mode = Control.FOCUS_NONE
		dn_b.custom_minimum_size = Vector2(18, 22)
		dn_b.add_theme_font_size_override("font_size", 13)
		dn_b.add_theme_color_override("font_color", KemetTheme.GOLD_DIM)
		dn_b.add_theme_color_override("font_hover_color", KemetTheme.GOLD_BRIGHT)
		dn_b.tooltip_text = "Reculer dans la file"
		dn_b.pressed.connect(func() -> void:
			_simulation.move_research_in_queue(tid, 1)
			refresh()
		)
		actions_h.add_child(dn_b)

	var rm_b := Button.new()
	rm_b.text = "✕"
	rm_b.flat = true
	rm_b.focus_mode = Control.FOCUS_NONE
	rm_b.custom_minimum_size = Vector2(18, 22)
	rm_b.add_theme_font_size_override("font_size", 10)
	rm_b.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS_MUTED)
	rm_b.add_theme_color_override("font_hover_color", Color(0.98, 0.48, 0.44))
	rm_b.tooltip_text = "Retirer de la file"
	rm_b.pressed.connect(func() -> void:
		_simulation.remove_from_research_queue(tid)
		refresh()
	)
	actions_h.add_child(rm_b)
	_queue_items_hbox.add_child(chip)


func _add_unlock_row(icon_tex: Texture2D, text_fr: String) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	if icon_tex != null:
		var tr := TextureRect.new()
		tr.texture = icon_tex
		tr.custom_minimum_size = Vector2(18, 18)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		h.add_child(tr)
	var lbl := Label.new()
	lbl.text = ("✦ " + text_fr) if icon_tex == null else text_fr
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color(0.86, 0.92, 0.97))
	h.add_child(lbl)
	_detail_unlocks_vbox.add_child(h)


# --- INTERACTION HANDLERS ---

func _add_supply_hint(bid: StringName) -> void:
	var producer := _registry.get_building(bid)
	var gate := producer.required_tech_id
	var hint := Label.new()
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 10)
	hint.text = "%s · %s" % [producer.display_name, _simulation.format_cost_fr(producer.input_items)]
	hint.tooltip_text = "Recette de base. Construction · " + _simulation.format_cost_fr(producer.build_cost)
	hint.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS)
	_detail_costs_vbox.add_child(hint)
	if not _simulation.is_tech_unlocked(gate):
		var link := Button.new()
		link.text = "Voir " + _registry.get_tech_display_name(gate)
		link.add_theme_font_size_override("font_size", 10)
		link.pressed.connect(func() -> void:
			_select_tech(gate)
			scroll_to_tech(gate, true)
		)
		_detail_costs_vbox.add_child(link)


func _select_tech(tid: StringName) -> void:
	_selected_tech_id = tid
	_update_highlights()
	_refresh_details_panel()
	_lines_layer.update_states(_simulation, _registry, _hovered_tech_id, _selected_tech_id)


func _on_card_selected(tid: StringName) -> void:
	_select_tech(tid)


func _on_card_activated(tid: StringName) -> void:
	_select_tech(tid)
	if _simulation != null and bool(_simulation.can_contribute_to_tech(tid)["ok"]):
		research_requested.emit(tid)


func _on_card_hovered(_tid: StringName) -> void:
	# Hover highlight intentionally disabled: highlights activate only on click.
	pass


func _on_card_unhovered(_tid: StringName) -> void:
	pass


func _on_canvas_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_is_dragging_scroll = true
				_drag_start_pos = get_global_mouse_position()
				_drag_start_scroll = Vector2i(_scroll.scroll_horizontal, _scroll.scroll_vertical)
				_canvas.mouse_default_cursor_shape = Control.CURSOR_DRAG
			else:
				_is_dragging_scroll = false
				_canvas.mouse_default_cursor_shape = Control.CURSOR_ARROW
	elif event is InputEventMouseMotion and _is_dragging_scroll:
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_is_dragging_scroll = false
			_canvas.mouse_default_cursor_shape = Control.CURSOR_ARROW
			return
		var delta := get_global_mouse_position() - _drag_start_pos
		_scroll.scroll_horizontal = maxi(0, _drag_start_scroll.x - int(round(delta.x)))
		_scroll.scroll_vertical = maxi(0, _drag_start_scroll.y - int(round(delta.y)))
		_saved_scroll_y = _scroll.scroll_vertical


# --- INTERNAL CUSTOM-DRAWN LAYER FOR ERA BANNERS & NON-CROSSING ORTHOGONAL EDGES ---

class _TechTreeLinesLayer extends Control:
	var _era_banners: Dictionary = {} # int -> Rect2
	var _edges: Array[Dictionary] = []
	var _card_rects: Dictionary = {} # StringName -> Rect2
	var _children_map: Dictionary = {} # StringName -> Array[StringName]
	var _sim: SimulationEngine = null
	var _reg: DataRegistry = null
	var _hovered_id: StringName = &""
	var _selected_id: StringName = &""

	func set_geometry(era_banners: Dictionary, edges: Array[Dictionary], card_rects: Dictionary, children_map: Dictionary = {}) -> void:
		_era_banners = era_banners
		_edges = edges
		_card_rects = card_rects
		_children_map = children_map
		queue_redraw()

	func update_states(sim: SimulationEngine, reg: DataRegistry, hovered_id: StringName, selected_id: StringName) -> void:
		_sim = sim
		_reg = reg
		_hovered_id = hovered_id
		_selected_id = selected_id
		queue_redraw()

	func _draw() -> void:
		var sz := size
		var grid_col := Color(0.14, 0.28, 0.42, 0.12)
		var step := 48.0
		var x := step
		while x < sz.x:
			draw_line(Vector2(x, 0.0), Vector2(x, sz.y), grid_col, 1.0)
			x += step
		var y := step
		while y < sz.y:
			draw_line(Vector2(0.0, y), Vector2(sz.x, y), grid_col, 1.0)
			y += step

		var focus_id := _selected_id
		var ancestor_nodes: Dictionary = {}
		if focus_id != &"" and _reg != null:
			ancestor_nodes[focus_id] = true
			_mark_ancestors(focus_id, ancestor_nodes)

		# Pass 0: Dimmed / unrelated edges; Pass 1: Highlighted prerequisite path leading to selected tech!
		for pass_idx in range(2):
			for edge in _edges:
				var from_id: StringName = edge["from"]
				var to_id: StringName = edge["to"]
				var is_prereq_edge := (focus_id != &"" and ancestor_nodes.has(from_id) and ancestor_nodes.has(to_id))
				var is_dep_edge := false
				var is_hl := is_prereq_edge
				if (pass_idx == 0 and is_hl) or (pass_idx == 1 and not is_hl):
					continue
				var pts: PackedVector2Array = edge["points"]
				if pts.size() < 2:
					continue

				var from_done := _sim != null and _sim.is_tech_unlocked(from_id)
				var to_done := _sim != null and _sim.is_tech_unlocked(to_id)
				var to_avail := _sim != null and _sim.are_tech_prerequisites_met(to_id)

				var col: Color
				var width := 1.1
				if is_prereq_edge:
					col = KemetTheme.TURQUOISE if not to_done else Color(0.42, 0.92, 0.64)
					width = 1.8
				elif is_dep_edge:
					col = KemetTheme.GOLD_BRIGHT
					width = 1.7
				elif from_done and to_done:
					col = Color(0.42, 0.88, 0.60, 0.78)
					width = 1.3
				elif from_done and to_avail:
					col = Color(KemetTheme.GOLD_BRIGHT.r, KemetTheme.GOLD_BRIGHT.g, KemetTheme.GOLD_BRIGHT.b, 0.82)
					width = 1.2
				elif from_done:
					col = Color(KemetTheme.GOLD_BASE.r, KemetTheme.GOLD_BASE.g, KemetTheme.GOLD_BASE.b, 0.62)
					width = 1.1
				else:
					col = Color(0.32, 0.45, 0.58, 0.36)
					width = 1.0

				# Attenuate unrelated connections when a tech is clicked/selected
				if focus_id != &"" and not is_hl:
					col.a *= 0.22

				if is_hl:
					var glow_col := Color(col.r, col.g, col.b, col.a * 0.12)
					draw_polyline(pts, glow_col, width + 1.6, true)

				draw_polyline(pts, col, width, true)
				draw_circle(pts[0], 1.8 if is_hl else 1.4, col)
				var tip := pts[pts.size() - 1]
				var arrow := PackedVector2Array([
					tip,
					tip + Vector2(-2.8, -4.6),
					tip + Vector2(2.8, -4.6),
				])
				draw_colored_polygon(arrow, col)

		# Era Horizontal Banners
		var title_font := KemetTheme.get_title_font()
		var body_font := KemetTheme.get_body_font()
		for era_idx in _era_banners:
			var r: Rect2 = _era_banners[era_idx]
			var era_ids := _reg.get_tech_ids_for_era(int(era_idx)) if _reg != null else []
			var era_done := _sim.get_era_unlocked_count(int(era_idx)) if _sim != null else 0
			var all_done := (era_ids.size() > 0 and era_done >= era_ids.size())

			var bg_col := Color(0.06, 0.21, 0.22, 0.94) if all_done else Color(0.065, 0.165, 0.265, 0.96)
			var border_col := Color(0.36, 0.84, 0.58, 0.90) if all_done else KemetTheme.GOLD_BASE
			draw_rect(r, bg_col, true)
			draw_rect(r, border_col, false, 1.5)

			var cy := r.get_center().y
			_draw_diamond(Vector2(r.position.x + 14.0, cy), 4.0, border_col)
			_draw_diamond(Vector2(r.end.x - 14.0, cy), 4.0, border_col)

			var era_title := str(TechTreePanel.ERA_FULL_TITLES.get(int(era_idx), "Ère %d" % int(era_idx)))
			draw_string(title_font, Vector2(r.position.x + 28.0, cy + 5.0), era_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, KemetTheme.GOLD_BRIGHT if not all_done else Color(0.55, 0.95, 0.70))

			var prog_txt := "%d / %d maîtrisées" % [era_done, era_ids.size()]
			var prog_col := Color(0.46, 0.92, 0.64) if all_done else KemetTheme.TEXT_ON_LAPIS_MUTED
			draw_string(body_font, Vector2(r.end.x - 165.0, cy + 4.0), prog_txt, HORIZONTAL_ALIGNMENT_RIGHT, 138.0, 11, prog_col)

	func _draw_diamond(center: Vector2, rad: float, col: Color) -> void:
		var pts := PackedVector2Array([
			center + Vector2(0.0, -rad),
			center + Vector2(rad, 0.0),
			center + Vector2(0.0, rad),
			center + Vector2(-rad, 0.0),
		])
		draw_colored_polygon(pts, col)

	func _mark_ancestors(tid: StringName, out_set: Dictionary) -> void:
		var t := _reg.get_tech(tid)
		if t == null:
			return
		for pid in t.prerequisites:
			if not out_set.has(pid):
				out_set[pid] = true
				_mark_ancestors(pid, out_set)

	func _mark_dependents(tid: StringName, out_set: Dictionary) -> void:
		for cid in _children_map.get(tid, []):
			if not out_set.has(cid):
				out_set[cid] = true
				_mark_dependents(cid, out_set)

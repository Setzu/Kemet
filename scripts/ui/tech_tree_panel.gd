class_name TechTreePanel
extends PanelContainer

## Full-screen Civilization VI-inspired vertical Tech Tree ("Maison de Vie").
## Dynamically computes DAG layout, era banners, non-overlapping orthogonal
## dependency lines, drag/wheel vertical scrolling, and a rich detail sidebar.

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

const CANVAS_MIN_WIDTH: float = 820.0
const SIDE_GUTTER_X: float = 72.0
const ERA_BANNER_HEIGHT: float = 54.0
const ERA_TOP_GAP: float = 28.0
const ERA_AFTER_BANNER_GAP: float = 22.0
const ROW_GAP_Y: float = 56.0
const COL_GAP_X: float = 42.0
const BOTTOM_PADDING: float = 48.0

var _simulation: SimulationEngine = null
var _registry: DataRegistry = null
var _item_icon_fn: Callable = Callable()

var _progress_summary_lbl: Label
var _era_jump_buttons: Dictionary = {} # int -> Button
var _recenter_btn: Button
var _scroll: ScrollContainer
var _canvas: Control
var _lines_layer: _TechTreeLinesLayer
var _cards: Dictionary = {} # StringName -> TechTreeCard

# Right-hand detail inspector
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
var _detail_action_btn: Button
var _detail_status_hint: Label

# Layout cache (rebuilt only when registry/techs change, never per-frame)
var _layout_built: bool = false
var _card_rects: Dictionary = {} # StringName -> Rect2
var _era_banner_rects: Dictionary = {} # int -> Rect2
var _edges: Array[Dictionary] = [] # { from, to, points: PackedVector2Array }
var _canvas_size: Vector2 = Vector2(860.0, 1600.0)

var _selected_tech_id: StringName = &""
var _hovered_tech_id: StringName = &""
var _saved_scroll_y: int = -1
var _is_dragging_scroll: bool = false
var _drag_start_y: float = 0.0
var _drag_start_scroll: int = 0
var _scroll_tween: Tween = null


func _init() -> void:
	theme_type_variation = &"LapisModal"
	_build_shell()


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
	if not _layout_built:
		_rebuild_layout()
	refresh()

	# Pick default selection if none yet
	if _selected_tech_id == &"" or not _cards.has(_selected_tech_id):
		_selected_tech_id = _pick_focus_tech_id()
		_refresh_details_panel()
		_update_highlights()

	# Restore last scroll position or center on active research on first open
	call_deferred("_apply_open_scroll")


func on_closed() -> void:
	if _scroll != null:
		_saved_scroll_y = _scroll.scroll_vertical
	_is_dragging_scroll = false
	_hovered_tech_id = &""


func _apply_open_scroll() -> void:
	if _scroll == null:
		return
	if _saved_scroll_y >= 0:
		_scroll.scroll_vertical = _saved_scroll_y
	else:
		var focus_id := _pick_focus_tech_id()
		if focus_id != &"":
			scroll_to_tech(focus_id, false)


func _pick_focus_tech_id() -> StringName:
	if _simulation == null or _registry == null:
		return &""
	if _simulation.active_research_id != &"" and _cards.has(_simulation.active_research_id):
		return _simulation.active_research_id
	for tid in _registry.get_all_tech_ids():
		if not _simulation.is_tech_unlocked(tid) and _simulation.are_tech_prerequisites_met(tid):
			return tid
	var all_ids := _registry.get_all_tech_ids()
	return all_ids[0] if not all_ids.is_empty() else &""


func scroll_to_era(era: int, animate: bool = true) -> void:
	if not _era_banner_rects.has(era) or _scroll == null:
		return
	var target_y := int(maxf(0.0, (_era_banner_rects[era] as Rect2).position.y - 14.0))
	_scroll_to_y(target_y, animate)


func scroll_to_tech(tid: StringName, animate: bool = true) -> void:
	if not _card_rects.has(tid) or _scroll == null:
		return
	var r: Rect2 = _card_rects[tid]
	var view_h := maxf(240.0, _scroll.size.y)
	var target_y := int(maxf(0.0, r.get_center().y - view_h * 0.42))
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
		_scroll_tween.tween_property(_scroll, "scroll_vertical", clamped, 0.30).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		_scroll.scroll_vertical = clamped
	_saved_scroll_y = clamped


func _build_shell() -> void:
	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 10)
	add_child(root_v)

	# --- Top Header Bar ---
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	root_v.add_child(hdr)

	var title_v := VBoxContainer.new()
	title_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_v.add_theme_constant_override("separation", 1)
	hdr.add_child(title_v)

	var title_lbl := Label.new()
	title_lbl.text = "Maison de Vie — Arbre des Savoirs"
	title_lbl.add_theme_font_override("font", KemetTheme.get_title_font())
	title_lbl.add_theme_font_size_override("font_size", 19)
	title_lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	title_v.add_child(title_lbl)

	_progress_summary_lbl = Label.new()
	_progress_summary_lbl.text = "0 / 16 technologies maîtrisées"
	_progress_summary_lbl.add_theme_font_size_override("font_size", 11)
	_progress_summary_lbl.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS_MUTED)
	title_v.add_child(_progress_summary_lbl)

	# Era quick-jump shortcuts (scroll smoothly to era banner, NOT tabs!)
	var jump_box := HBoxContainer.new()
	jump_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	jump_box.add_theme_constant_override("separation", 5)
	hdr.add_child(jump_box)

	for era_idx in range(1, 5):
		var btn := Button.new()
		btn.text = str(ERA_SHORT_LABELS.get(era_idx, "Ère %d" % era_idx))
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(68, 28)
		btn.add_theme_font_size_override("font_size", 11)
		btn.tooltip_text = "Aller à : %s" % str(ERA_FULL_TITLES.get(era_idx, ""))
		var cap_era := era_idx
		btn.pressed.connect(func() -> void:
			scroll_to_era(cap_era, true)
		)
		jump_box.add_child(btn)
		_era_jump_buttons[era_idx] = btn

	_recenter_btn = Button.new()
	_recenter_btn.text = "⌖ Recherche"
	_recenter_btn.focus_mode = Control.FOCUS_NONE
	_recenter_btn.custom_minimum_size = Vector2(106, 28)
	_recenter_btn.add_theme_font_size_override("font_size", 11)
	_recenter_btn.tooltip_text = "Recentrer l'arbre sur la recherche en cours (ou prochaine disponible)"
	_recenter_btn.pressed.connect(func() -> void:
		var fid := _pick_focus_tech_id()
		if fid != &"":
			_select_tech(fid)
			scroll_to_tech(fid, true)
	)
	hdr.add_child(_recenter_btn)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.custom_minimum_size = Vector2(32, 32)
	close_btn.pressed.connect(func() -> void:
		close_requested.emit()
	)
	hdr.add_child(close_btn)

	# Decorative gold divider
	var div := ColorRect.new()
	div.custom_minimum_size = Vector2(0, 1)
	div.color = Color(KemetTheme.GOLD_BASE.r, KemetTheme.GOLD_BASE.g, KemetTheme.GOLD_BASE.b, 0.55)
	root_v.add_child(div)

	# --- Main Content: Scrollable Vertical Tree (Left) + Detail Inspector (Right) ---
	var body_h := HBoxContainer.new()
	body_h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_h.add_theme_constant_override("separation", 12)
	root_v.add_child(body_h)

	# Tree viewport frame
	var tree_frame := PanelContainer.new()
	tree_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tree_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tree_frame.add_theme_stylebox_override("panel", KemetTheme.make_box(Color(0.032, 0.086, 0.142, 0.98), KemetTheme.GOLD_DIM, 12, 1, 2, 2, 0))
	body_h.add_child(tree_frame)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.follow_focus = false
	tree_frame.add_child(_scroll)

	_canvas = Control.new()
	_canvas.custom_minimum_size = _canvas_size
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.gui_input.connect(_on_canvas_gui_input)
	_scroll.add_child(_canvas)

	_lines_layer = _TechTreeLinesLayer.new()
	_lines_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lines_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_lines_layer)

	# Right Details Sidebar (316px fixed)
	var detail_panel := PanelContainer.new()
	detail_panel.custom_minimum_size = Vector2(316, 0)
	detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_panel.add_theme_stylebox_override("panel", KemetTheme.make_box(KemetTheme.LAPIS_DEEP, KemetTheme.GOLD_BASE, 12, 2, 14, 12, 8, Vector2(0, 3)))
	body_h.add_child(detail_panel)

	var d_outer := VBoxContainer.new()
	d_outer.add_theme_constant_override("separation", 8)
	detail_panel.add_child(d_outer)

	var d_scroll := ScrollContainer.new()
	d_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	d_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	d_outer.add_child(d_scroll)

	var d_body := VBoxContainer.new()
	d_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	d_body.add_theme_constant_override("separation", 9)
	d_scroll.add_child(d_body)

	# Large framed tech art in detail sidebar
	var art_center := CenterContainer.new()
	d_body.add_child(art_center)

	var art_frame := PanelContainer.new()
	art_frame.custom_minimum_size = Vector2(118, 118)
	art_frame.add_theme_stylebox_override("panel", KemetTheme.make_box(Color(0.04, 0.09, 0.15, 1.0), KemetTheme.GOLD_BRIGHT, 12, 2, 4, 4, 8, Vector2(0, 3)))
	art_center.add_child(art_frame)

	_detail_icon_rect = TextureRect.new()
	_detail_icon_rect.custom_minimum_size = Vector2(108, 108)
	_detail_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_detail_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art_frame.add_child(_detail_icon_rect)

	_detail_title_lbl = Label.new()
	_detail_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_title_lbl.add_theme_font_override("font", KemetTheme.get_title_font())
	_detail_title_lbl.add_theme_font_size_override("font_size", 17)
	_detail_title_lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
	d_body.add_child(_detail_title_lbl)

	_detail_era_lbl = Label.new()
	_detail_era_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail_era_lbl.add_theme_font_size_override("font_size", 11)
	_detail_era_lbl.add_theme_color_override("font_color", KemetTheme.TURQUOISE)
	d_body.add_child(_detail_era_lbl)

	_detail_desc_lbl = Label.new()
	_detail_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_desc_lbl.add_theme_font_size_override("font_size", 12)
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
	_detail_progress_bar.custom_minimum_size = Vector2(0, 10)
	_detail_progress_bar.max_value = 100.0
	var pbg := StyleBoxFlat.new()
	pbg.bg_color = Color(0.03, 0.08, 0.14, 0.95)
	pbg.set_corner_radius_all(5)
	_detail_progress_bar.add_theme_stylebox_override("background", pbg)
	d_body.add_child(_detail_progress_bar)

	_detail_progress_lbl = Label.new()
	_detail_progress_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_detail_progress_lbl.add_theme_font_size_override("font_size", 11)
	_detail_progress_lbl.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS_MUTED)
	d_body.add_child(_detail_progress_lbl)

	# Pinned footer action buttons in detail sidebar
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
	_detail_action_btn.custom_minimum_size = Vector2(0, 36)
	_detail_action_btn.pressed.connect(func() -> void:
		if _selected_tech_id != &"":
			research_requested.emit(_selected_tech_id)
	)
	d_outer.add_child(_detail_action_btn)

	_detail_auto_btn = Button.new()
	_detail_auto_btn.text = "✦ Activer la recherche auto"
	_detail_auto_btn.focus_mode = Control.FOCUS_NONE
	_detail_auto_btn.custom_minimum_size = Vector2(0, 32)
	_detail_auto_btn.tooltip_text = "Verse automatiquement les ressources disponibles dans cette technologie."
	_detail_auto_btn.pressed.connect(func() -> void:
		if _selected_tech_id == &"" or _simulation == null:
			return
		var is_auto := (_simulation.active_research_id == _selected_tech_id)
		active_research_toggled.emit(&"" if is_auto else _selected_tech_id)
	)
	d_outer.add_child(_detail_auto_btn)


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


# --- DYNAMIC DAG LAYOUT & ORTHOGONAL NON-OVERLAPPING EDGE ROUTING ---

func _rebuild_layout() -> void:
	if _registry == null:
		return

	for c in _cards.values():
		(c as Control).queue_free()
	_cards.clear()
	_card_rects.clear()
	_era_banner_rects.clear()
	_edges.clear()

	# 1. Group techs by era (supports arbitrary eras & future techs automatically).
	var eras_map: Dictionary = {} # int -> Array[TechData]
	var tech_by_id: Dictionary = {} # StringName -> TechData
	for tid in _registry.get_all_tech_ids():
		var t := _registry.get_tech(tid)
		if t == null:
			continue
		tech_by_id[tid] = t
		if not eras_map.has(t.era):
			eras_map[t.era] = []
		(eras_map[t.era] as Array).append(t)

	var sorted_eras: Array[int] = []
	for e in eras_map.keys():
		sorted_eras.append(int(e))
	sorted_eras.sort()

	# 2. Compute intra-era topological depth (row) and max columns per row.
	var era_rows: Dictionary = {} # int -> Array[Array[TechData]]
	var max_cols_global := 2
	for era in sorted_eras:
		var techs: Array = eras_map[era]
		var depth_map: Dictionary = {}
		for t in techs:
			depth_map[t.id] = 0
		# Relax intra-era dependencies to compute exact topological depth.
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
		for d_val in depth_map.values():
			max_d = maxi(max_d, int(d_val))

		var rows: Array = []
		for _r in range(max_d + 1):
			rows.append([])
		for t in techs:
			(rows[int(depth_map[t.id])] as Array).append(t)
		for row_arr in rows:
			max_cols_global = maxi(max_cols_global, (row_arr as Array).size())
		era_rows[era] = rows

	# 3. Compute canvas width wide enough for all branches + clean outer routing gutters.
	var card_w := TechTreeCard.CARD_SIZE.x
	var card_h := TechTreeCard.CARD_SIZE.y
	var content_w := float(max_cols_global) * card_w + float(maxi(0, max_cols_global - 1)) * COL_GAP_X
	var canvas_w := maxf(CANVAS_MIN_WIDTH, content_w + SIDE_GUTTER_X * 2.0)

	# 4. Place Era banners & Cards top-to-bottom with barycenter X ordering to minimize crossings!
	var cursor_y := 18.0
	var placed_center_x: Dictionary = {} # StringName -> float
	var node_row_index: Dictionary = {} # StringName -> int (global monotonic row index)
	var global_row_counter := 0

	for era in sorted_eras:
		if cursor_y > 20.0:
			cursor_y += ERA_TOP_GAP
		_era_banner_rects[era] = Rect2(Vector2(SIDE_GUTTER_X - 4.0, cursor_y), Vector2(canvas_w - (SIDE_GUTTER_X - 4.0) * 2.0, ERA_BANNER_HEIGHT))
		cursor_y += ERA_BANNER_HEIGHT + ERA_AFTER_BANNER_GAP

		var rows: Array = era_rows[era]
		for r_idx in range(rows.size()):
			var row_techs: Array = rows[r_idx]
			# Sort by barycenter X of already-placed prerequisites (tie-break by order_index)
			row_techs.sort_custom(func(a: TechData, b: TechData) -> bool:
				var xa := _barycenter_x(a, placed_center_x, canvas_w * 0.5)
				var xb := _barycenter_x(b, placed_center_x, canvas_w * 0.5)
				if absf(xa - xb) > 1.0:
					return xa < xb
				return a.order_index < b.order_index
			)

			var count := row_techs.size()
			var row_total_w := float(count) * card_w + float(maxi(0, count - 1)) * COL_GAP_X
			var start_x := (canvas_w - row_total_w) * 0.5

			for c_idx in range(count):
				var t: TechData = row_techs[c_idx]
				var pos := Vector2(start_x + float(c_idx) * (card_w + COL_GAP_X), cursor_y)
				var rect := Rect2(pos, Vector2(card_w, card_h))
				_card_rects[t.id] = rect
				placed_center_x[t.id] = rect.get_center().x
				node_row_index[t.id] = global_row_counter

				var card := TechTreeCard.new(t.id)
				card.position = pos
				card.card_selected.connect(_on_card_selected)
				card.card_activated.connect(_on_card_activated)
				card.card_hovered.connect(_on_card_hovered)
				card.card_unhovered.connect(_on_card_unhovered)
				_canvas.add_child(card)
				_cards[t.id] = card

			cursor_y += card_h
			if r_idx < rows.size() - 1:
				cursor_y += ROW_GAP_Y
			global_row_counter += 1

	_canvas_size = Vector2(canvas_w, cursor_y + BOTTOM_PADDING)
	_canvas.custom_minimum_size = _canvas_size
	_lines_layer.custom_minimum_size = _canvas_size

	# 5. Route all dependency connections cleanly WITHOUT cutting through any card!
	_route_all_edges(tech_by_id, node_row_index, canvas_w)
	_lines_layer.set_geometry(_era_banner_rects, _edges, _card_rects)
	_layout_built = true


func _barycenter_x(tech: TechData, placed_x: Dictionary, fallback_x: float) -> float:
	var sum := 0.0
	var cnt := 0
	for pid in tech.prerequisites:
		if placed_x.has(pid):
			sum += float(placed_x[pid])
			cnt += 1
	return (sum / float(cnt)) if cnt > 0 else fallback_x


func _route_all_edges(tech_by_id: Dictionary, node_row_index: Dictionary, canvas_w: float) -> void:
	_edges.clear()
	var left_lane := 0
	var right_lane := 0

	# Collect incoming counts per target so multi-prereq arrows spread slightly across the top edge.
	var incoming_list: Dictionary = {} # to_id -> Array[StringName]
	for tid in tech_by_id:
		var t: TechData = tech_by_id[tid]
		var plist: Array[StringName] = []
		for pid in t.prerequisites:
			if _card_rects.has(pid):
				plist.append(pid)
		plist.sort_custom(func(a: StringName, b: StringName) -> bool:
			return (_card_rects[a] as Rect2).get_center().x < (_card_rects[b] as Rect2).get_center().x
		)
		incoming_list[tid] = plist

	for tid in tech_by_id:
		var t: TechData = tech_by_id[tid]
		if not _card_rects.has(tid):
			continue
		var dst_rect: Rect2 = _card_rects[tid]
		var plist: Array = incoming_list.get(tid, [])
		var n_in := plist.size()

		for p_i in range(n_in):
			var pid: StringName = plist[p_i]
			var src_rect: Rect2 = _card_rects[pid]
			var src_pt := Vector2(src_rect.get_center().x, src_rect.end.y)
			var dst_offset_x := 0.0
			if n_in > 1:
				dst_offset_x = (float(p_i) - float(n_in - 1) * 0.5) * 34.0
			var dst_pt := Vector2(dst_rect.get_center().x + dst_offset_x, dst_rect.position.y)

			var row_span := int(node_row_index.get(tid, 0)) - int(node_row_index.get(pid, 0))
			var pts := PackedVector2Array()

			if row_span <= 1 and not _segment_hits_any_card(src_pt, dst_pt, pid, tid):
				# Clean Civilization VI orthogonal step between adjacent rows!
				var mid_y := (src_pt.y + dst_pt.y) * 0.5
				if absf(src_pt.x - dst_pt.x) < 2.0:
					pts.append(src_pt)
					pts.append(dst_pt)
				else:
					pts.append(src_pt)
					pts.append(Vector2(src_pt.x, mid_y))
					pts.append(Vector2(dst_pt.x, mid_y))
					pts.append(dst_pt)
			else:
				# Long-range / cross-era connection: route cleanly via left or right outer margin channel!
				var avg_x := (src_pt.x + dst_pt.x) * 0.5
				var use_left := avg_x < canvas_w * 0.5
				var gutter_x: float
				if use_left:
					gutter_x = 18.0 + float(left_lane % 4) * 11.0
					left_lane += 1
				else:
					gutter_x = canvas_w - 18.0 - float(right_lane % 4) * 11.0
					right_lane += 1
				var exit_y := src_pt.y + 18.0
				var enter_y := dst_pt.y - 18.0
				pts.append(src_pt)
				pts.append(Vector2(src_pt.x, exit_y))
				pts.append(Vector2(gutter_x, exit_y))
				pts.append(Vector2(gutter_x, enter_y))
				pts.append(Vector2(dst_pt.x, enter_y))
				pts.append(dst_pt)

			_edges.append({
				"from": pid,
				"to": tid,
				"points": pts,
			})


func _segment_hits_any_card(src_pt: Vector2, dst_pt: Vector2, ignore_a: StringName, ignore_b: StringName) -> bool:
	var mid_y := (src_pt.y + dst_pt.y) * 0.5
	var min_x := minf(src_pt.x, dst_pt.x)
	var max_x := maxf(src_pt.x, dst_pt.x)
	var h_rect := Rect2(Vector2(min_x, mid_y - 4.0), Vector2(maxf(4.0, max_x - min_x), 8.0))
	for cid in _card_rects:
		if cid == ignore_a or cid == ignore_b:
			continue
		var r: Rect2 = (_card_rects[cid] as Rect2).grow(6.0)
		if r.intersects(h_rect):
			return true
	return false


# --- REFRESH & STATE SYNCHRONIZATION ---

func refresh() -> void:
	if _simulation == null or _registry == null:
		return
	if not _layout_built:
		_rebuild_layout()

	var total_techs := _registry.get_all_tech_ids().size()
	var unlocked_total := _simulation.get_unlocked_tech_count()
	_progress_summary_lbl.text = "%d / %d technologies maîtrisées  •  Molette ou cliquer-glisser pour parcourir" % [unlocked_total, total_techs]

	# Update era quick-jump button badges
	for era_idx in _era_jump_buttons:
		var btn: Button = _era_jump_buttons[era_idx]
		var era_ids := _registry.get_tech_ids_for_era(era_idx)
		var era_done := _simulation.get_era_unlocked_count(era_idx)
		btn.text = "%s (%d/%d)" % [str(ERA_SHORT_LABELS.get(era_idx, "Ère %d" % era_idx)), era_done, era_ids.size()]

	# Update every card
	for tid in _cards:
		var card: TechTreeCard = _cards[tid]
		card.update_from_simulation(_simulation, _registry, _item_icon_fn)

	# Update era banner stats & connection states
	_lines_layer.update_states(_simulation, _registry, _hovered_tech_id, _selected_tech_id)
	_update_highlights()
	_refresh_details_panel()


func _update_highlights() -> void:
	var focus_id := _hovered_tech_id if _hovered_tech_id != &"" else _selected_tech_id
	var prereq_set: Dictionary = {}
	if focus_id != &"" and _registry != null:
		_collect_prereq_ancestors(focus_id, prereq_set)

	for tid in _cards:
		var card: TechTreeCard = _cards[tid]
		if tid == _selected_tech_id:
			card.set_highlight_mode(TechTreeCard.HighlightMode.SELECTED)
		elif prereq_set.has(tid):
			card.set_highlight_mode(TechTreeCard.HighlightMode.PREREQ)
		elif _hovered_tech_id != &"" and tid != _hovered_tech_id:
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
		tex = AssetLibrary.get_resource_icon(DataRegistry.ITEM_PAPYRUS_SCROLL)
	_detail_icon_rect.texture = tex
	_detail_title_lbl.text = tech.display_name
	_detail_era_lbl.text = str(ERA_FULL_TITLES.get(tech.era, "Ère %d" % tech.era))
	_detail_desc_lbl.text = tech.description

	# Prerequisites list (clickable chips!)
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
			btn.custom_minimum_size = Vector2(0, 26)
			btn.add_theme_font_size_override("font_size", 11)
			btn.add_theme_color_override("font_color", Color(0.46, 0.92, 0.62) if done else Color(0.95, 0.72, 0.45))
			var cap_pid := pid
			btn.pressed.connect(func() -> void:
				_select_tech(cap_pid)
				scroll_to_tech(cap_pid, true)
			)
			_detail_prereqs_vbox.add_child(btn)

	# Unlocks list with real icons/sprites
	for c in _detail_unlocks_vbox.get_children():
		c.queue_free()
	for bid in tech.unlocks_buildings:
		var b := _registry.get_building(bid)
		if b != null:
			_add_unlock_row(AssetLibrary.get_building_sprite(bid), "Bâtiment : %s" % b.display_name)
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
		var it_tex: Texture2D = _item_icon_fn.call(item_d, 18) if _item_icon_fn.is_valid() else null
		_add_unlock_row(it_tex, "Boussole : repère les gisements (%s)" % _registry.get_item_display_name(dep_id))
	if tech.unlocks_carts:
		_add_unlock_row(null, "Transport : Charrettes (4 unités / trajet)")
	if tech.unlocks_tier2_upgrades:
		_add_unlock_row(null, "Évolution : Ateliers Niv. 2 (×1,8 cadence)")
	if tech.global_worker_speed_bonus > 0.0:
		_add_unlock_row(null, "Bonus : +%d %% vitesse sur toutes les routes" % int(round(tech.global_worker_speed_bonus * 100.0)))
	if tech.workshop_storage_multiplier_bonus > 0.0:
		_add_unlock_row(null, "Bonus : +%d %% capacité tampon des ateliers" % int(round(tech.workshop_storage_multiplier_bonus * 100.0)))
	if tech.extractor_speed_bonus > 0.0:
		_add_unlock_row(null, "Bonus : +%d %% cadence des extracteurs" % int(round(tech.extractor_speed_bonus * 100.0)))
	if tech.processor_speed_bonus > 0.0:
		_add_unlock_row(null, "Bonus : +%d %% cadence des ateliers" % int(round(tech.processor_speed_bonus * 100.0)))
	if tech.load_time_reduction > 0.0:
		_add_unlock_row(null, "Bonus : -%d %% temps de chargement" % int(round(tech.load_time_reduction * 100.0)))
	if tech.ration_bonus_upgrade > 0.0:
		_add_unlock_row(null, "Bonus : Buff Pain & Bière porté à +75 %")

	# Costs & Stock breakdown
	for c in _detail_costs_vbox.get_children():
		c.queue_free()
	var unlocked := _simulation.is_tech_unlocked(tech.id)
	for key in tech.cost:
		var item_id := StringName(key)
		var req_qty := int(tech.cost[key])
		var paid_qty := _simulation.get_tech_contributed(tech.id, item_id)
		var stock_qty := _simulation.get_global_stock(item_id)
		var item_data := _registry.get_item(item_id)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var ic := TextureRect.new()
		ic.custom_minimum_size = Vector2(18, 18)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		if _item_icon_fn.is_valid():
			ic.texture = _item_icon_fn.call(item_data, 18)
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
			st_lbl.text = "(%d dispo)" % stock_qty
			st_lbl.add_theme_font_size_override("font_size", 10)
			st_lbl.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT if stock_qty > 0 else Color(0.86, 0.52, 0.46))
			row.add_child(st_lbl)
		_detail_costs_vbox.add_child(row)

	var ratio := _simulation.get_tech_progress_ratio(tech.id)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.32, 0.84, 0.56) if unlocked else (KemetTheme.TURQUOISE if _simulation.active_research_id == tech.id else KemetTheme.GOLD_BRIGHT)
	fill.set_corner_radius_all(5)
	_detail_progress_bar.add_theme_stylebox_override("fill", fill)
	_detail_progress_bar.value = 100.0 if unlocked else ratio * 100.0
	_detail_progress_lbl.text = "Maîtrisée (100 %)" if unlocked else "Progression : %d %%" % int(round(ratio * 100.0))

	# Action buttons state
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
	elif not prereqs_ok:
		_detail_status_hint.text = str(check["reason_fr"])
		_detail_status_hint.add_theme_color_override("font_color", Color(0.95, 0.66, 0.44))
		_detail_action_btn.text = "⊘ Verrouillé"
		_detail_action_btn.disabled = true
		_detail_action_btn.theme_type_variation = &""
		_detail_auto_btn.visible = false
	else:
		_detail_auto_btn.visible = true
		_detail_auto_btn.text = "✦ Recherche auto active (Désactiver)" if is_auto else "✦ Activer la recherche auto"
		_detail_auto_btn.theme_type_variation = &"GoldAction" if is_auto else &""
		if bool(check["can_finish"]):
			_detail_status_hint.text = "Toutes les ressources sont prêtes !"
			_detail_status_hint.add_theme_color_override("font_color", KemetTheme.GOLD_BRIGHT)
			_detail_action_btn.text = "Rechercher maintenant"
			_detail_action_btn.disabled = false
			_detail_action_btn.theme_type_variation = &"GoldAction"
		elif bool(check["ok"]):
			_detail_status_hint.text = "Versement progressif disponible."
			_detail_status_hint.add_theme_color_override("font_color", KemetTheme.TEXT_ON_LAPIS_MUTED)
			_detail_action_btn.text = "Verser les ressources disponibles"
			_detail_action_btn.disabled = false
			_detail_action_btn.theme_type_variation = &""
		else:
			_detail_status_hint.text = str(check["reason_fr"])
			_detail_status_hint.add_theme_color_override("font_color", Color(0.95, 0.62, 0.52))
			_detail_action_btn.text = "Ressources insuffisantes"
			_detail_action_btn.disabled = true
			_detail_action_btn.theme_type_variation = &""


func _add_unlock_row(icon_tex: Texture2D, text_fr: String) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	if icon_tex != null:
		var tr := TextureRect.new()
		tr.texture = icon_tex
		tr.custom_minimum_size = Vector2(20, 20)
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


func _on_card_hovered(tid: StringName) -> void:
	_hovered_tech_id = tid
	_update_highlights()
	_lines_layer.update_states(_simulation, _registry, _hovered_tech_id, _selected_tech_id)


func _on_card_unhovered(tid: StringName) -> void:
	if _hovered_tech_id == tid:
		_hovered_tech_id = &""
		_update_highlights()
		_lines_layer.update_states(_simulation, _registry, _hovered_tech_id, _selected_tech_id)


func _on_canvas_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_is_dragging_scroll = true
				_drag_start_y = get_global_mouse_position().y
				_drag_start_scroll = _scroll.scroll_vertical
				_canvas.mouse_default_cursor_shape = Control.CURSOR_DRAG
			else:
				_is_dragging_scroll = false
				_canvas.mouse_default_cursor_shape = Control.CURSOR_ARROW
	elif event is InputEventMouseMotion and _is_dragging_scroll:
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_is_dragging_scroll = false
			_canvas.mouse_default_cursor_shape = Control.CURSOR_ARROW
			return
		var dy := get_global_mouse_position().y - _drag_start_y
		_scroll.scroll_vertical = maxi(0, _drag_start_scroll - int(round(dy)))
		_saved_scroll_y = _scroll.scroll_vertical


# --- INTERNAL CUSTOM-DRAWN LAYER FOR ERA BANNERS & DEPENDENCY CONNECTIONS ---

class _TechTreeLinesLayer extends Control:
	var _era_banners: Dictionary = {} # int -> Rect2
	var _edges: Array[Dictionary] = []
	var _card_rects: Dictionary = {} # StringName -> Rect2
	var _sim: SimulationEngine = null
	var _reg: DataRegistry = null
	var _hovered_id: StringName = &""
	var _selected_id: StringName = &""

	func set_geometry(era_banners: Dictionary, edges: Array[Dictionary], card_rects: Dictionary) -> void:
		_era_banners = era_banners
		_edges = edges
		_card_rects = card_rects
		queue_redraw()

	func update_states(sim: SimulationEngine, reg: DataRegistry, hovered_id: StringName, selected_id: StringName) -> void:
		_sim = sim
		_reg = reg
		_hovered_id = hovered_id
		_selected_id = selected_id
		queue_redraw()

	func _draw() -> void:
		var sz := size
		# Subtle background architectural grid
		var grid_col := Color(0.14, 0.28, 0.42, 0.14)
		var step := 48.0
		var x := step
		while x < sz.x:
			draw_line(Vector2(x, 0.0), Vector2(x, sz.y), grid_col, 1.0)
			x += step
		var y := step
		while y < sz.y:
			draw_line(Vector2(0.0, y), Vector2(sz.x, y), grid_col, 1.0)
			y += step

		# Compute highlighted ancestor edge set for hover or selection
		var focus_id := _hovered_id if _hovered_id != &"" else _selected_id
		var highlighted_nodes: Dictionary = {}
		if focus_id != &"" and _reg != null:
			highlighted_nodes[focus_id] = true
			_mark_ancestors(focus_id, highlighted_nodes)

		# 1. Draw non-highlighted edges first, then highlighted edges on top!
		for pass_idx in range(2):
			for edge in _edges:
				var from_id: StringName = edge["from"]
				var to_id: StringName = edge["to"]
				var is_hl := (focus_id != &"" and highlighted_nodes.has(from_id) and highlighted_nodes.has(to_id))
				if (pass_idx == 0 and is_hl) or (pass_idx == 1 and not is_hl):
					continue
				var pts: PackedVector2Array = edge["points"]
				if pts.size() < 2:
					continue

				var from_done := _sim != null and _sim.is_tech_unlocked(from_id)
				var to_done := _sim != null and _sim.is_tech_unlocked(to_id)
				var to_avail := _sim != null and _sim.are_tech_prerequisites_met(to_id)

				var col: Color
				var width := 2.4
				if is_hl:
					col = KemetTheme.TURQUOISE if not to_done else KemetTheme.GOLD_BRIGHT
					width = 3.6
				elif from_done and to_done:
					col = Color(0.42, 0.88, 0.60, 0.92)
					width = 3.0
				elif from_done and to_avail:
					col = KemetTheme.GOLD_BRIGHT
					width = 2.8
				elif from_done:
					col = Color(KemetTheme.GOLD_BASE.r, KemetTheme.GOLD_BASE.g, KemetTheme.GOLD_BASE.b, 0.82)
					width = 2.4
				else:
					col = Color(0.32, 0.45, 0.58, 0.52)
					width = 2.0

				if focus_id != &"" and not is_hl:
					col.a *= 0.42

				# Soft outer glow pass for highlighted or unlocked lines
				if is_hl or (from_done and to_done):
					var glow_col := Color(col.r, col.g, col.b, col.a * 0.28)
					draw_polyline(pts, glow_col, width + 5.0, true)

				draw_polyline(pts, col, width, true)

				# Start port dot & End arrowhead
				draw_circle(pts[0], 3.5 if is_hl else 2.8, col)
				var tip := pts[pts.size() - 1]
				var arrow := PackedVector2Array([
					tip,
					tip + Vector2(-5.5, -8.5),
					tip + Vector2(5.5, -8.5),
				])
				draw_colored_polygon(arrow, col)

		# 2. Draw Era Horizontal Banners on top of grid (clear of cards)
		var title_font := KemetTheme.get_title_font()
		var body_font := KemetTheme.get_body_font()
		for era_idx in _era_banners:
			var r: Rect2 = _era_banners[era_idx]
			var era_ids := _reg.get_tech_ids_for_era(int(era_idx)) if _reg != null else []
			var era_done := _sim.get_era_unlocked_count(int(era_idx)) if _sim != null else 0
			var all_done := (era_ids.size() > 0 and era_done >= era_ids.size())

			var bg_col := Color(0.06, 0.21, 0.22, 0.92) if all_done else Color(0.065, 0.165, 0.265, 0.94)
			var border_col := Color(0.36, 0.84, 0.58, 0.90) if all_done else KemetTheme.GOLD_BASE
			draw_rect(r, bg_col, true)
			draw_rect(r, border_col, false, 1.5)
			# Ornamental top & bottom gold accent lines
			draw_line(Vector2(r.position.x + 12.0, r.position.y + 4.0), Vector2(r.end.x - 12.0, r.position.y + 4.0), Color(border_col.r, border_col.g, border_col.b, 0.35), 1.0)
			draw_line(Vector2(r.position.x + 12.0, r.end.y - 4.0), Vector2(r.end.x - 12.0, r.end.y - 4.0), Color(border_col.r, border_col.g, border_col.b, 0.35), 1.0)

			# Left & right diamond jewels
			var cy := r.get_center().y
			_draw_diamond(Vector2(r.position.x + 18.0, cy), 5.0, border_col)
			_draw_diamond(Vector2(r.end.x - 18.0, cy), 5.0, border_col)

			var era_title := str(TechTreePanel.ERA_FULL_TITLES.get(int(era_idx), "Ère %d" % int(era_idx)))
			draw_string(title_font, Vector2(r.position.x + 34.0, cy + 6.0), era_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, KemetTheme.GOLD_BRIGHT if not all_done else Color(0.55, 0.95, 0.70))

			var prog_txt := "%d / %d maîtrisées" % [era_done, era_ids.size()]
			var prog_col := Color(0.46, 0.92, 0.64) if all_done else KemetTheme.TEXT_ON_LAPIS_MUTED
			draw_string(body_font, Vector2(r.end.x - 180.0, cy + 5.0), prog_txt, HORIZONTAL_ALIGNMENT_RIGHT, 146.0, 12, prog_col)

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

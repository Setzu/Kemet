class_name Main
extends Node2D

const MAIN_MENU_SCENE_PATH: String = "res://scenes/ui/main_menu.tscn"

var simulation: SimulationEngine

@onready var world_renderer: WorldRenderer = $WorldRenderer
@onready var player: PlayerController = $Player
var _ambience := preload("res://scripts/view/ambient_audio.gd").new()
var _sounds := preload("res://scripts/view/world_audio.gd").new()
var _music := preload("res://scripts/view/world_music.gd").new()

@onready var camera_controller: CameraController = $Player/CameraController
@onready var hud: HudController = $HudController
@onready var minimap: Minimap = $HudController/Minimap

var sim_speed_scale: float = 1.0
var _last_nonzero_speed: float = 1.0
var has_unsaved_changes: bool = false

var _pause_menu_open: bool = false
var _victory_screen_open: bool = false
var _economy_refresh_timer: float = 0.0
var _hud_economy_dirty: bool = false
var _hud_economy_timer: float = 0.0
var _alerts_refresh_timer: float = 0.0
var _alert_cycle_indices: Dictionary = {} # int -> int
var _pending_reveal_names: Array[String] = []
var _pending_reveal_deps: Array[StringName] = []
var _reveal_toast_queued: bool = false
var _active_tool: StringName = HudController.TOOL_SELECT
var _selected_building_id: int = -1
var _selected_worker_id: int = -1
var _relocating_building_id: int = -1
var _is_left_dragging: bool = false
var _is_right_dragging: bool = false
var _right_down_in_select: bool = false
var _right_dragged_pan: bool = false
var _right_press_screen_pos: Vector2 = Vector2.ZERO
var _right_last_screen_pos: Vector2 = Vector2.ZERO
var _last_drag_cell: Vector2i = Vector2i(-1, -1)
var _copied_building_template: Dictionary = {}
var _active_blueprint: Dictionary = {}
var _bp_drag_start_cell: Vector2i = Vector2i(-1, -1)
var _last_placed_building_id: int = -1
var _last_placed_time: float = -999.0


func _ready() -> void:
	add_child(_ambience)
	add_child(_music)
	simulation = SimulationEngine.new()
	simulation.monument_progress_changed.connect(_on_monument_progress_changed)
	simulation.monument_tier_reached.connect(_on_monument_tier_reached)
	simulation.monument_upgraded.connect(_on_monument_upgraded)
	simulation.victory_achieved.connect(_on_victory_achieved)
	simulation.sector_discovered.connect(_on_sector_discovered)
	simulation.building_placed.connect(_on_building_mutated)
	simulation.building_constructed.connect(_on_building_constructed)
	simulation.building_upgraded.connect(_on_building_upgraded)
	simulation.building_removed.connect(_on_building_removed)
	simulation.road_changed.connect(_on_road_mutated)
	simulation.economy_changed.connect(_on_economy_changed)
	simulation.kingdom_focus_changed.connect(func() -> void:
		has_unsaved_changes = true
	)
	simulation.tech_unlocked.connect(_on_tech_unlocked)
	simulation.threat_alert.connect(_on_threat_alert)
	simulation.edict_offered.connect(_on_edict_offered)
	simulation.achievement_unlocked.connect(_on_achievement_unlocked)
	simulation.map_changed.connect(_on_map_changed)

	world_renderer.bind_simulation(simulation)
	player.bind_simulation(simulation)
	simulation.bind_player(player)
	player.pocket_inventory_changed.connect(_on_player_inventory_changed)
	player.feedback_fr.connect(_on_player_feedback)
	camera_controller.middle_clicked.connect(_on_middle_clicked_pipette)
	minimap.bind(simulation, camera_controller)
	minimap.camera_focus_requested.connect(_on_minimap_focus_requested)
	hud.register_minimap(minimap)

	hud.tool_selected.connect(_on_tool_selected)
	hud.inspector_closed.connect(_on_inspector_closed)
	hud.speed_selected.connect(func(speed: float) -> void:
		if speed == 0.0:
			toggle_pause()
		else:
			set_simulation_speed(speed)
	)
	hud.camera_recenter_requested.connect(_on_camera_recenter_requested)
	hud.research_requested.connect(_on_research_requested)
	hud.active_research_toggled.connect(_on_active_research_toggled)
	hud.monument_upgrade_requested.connect(_on_monument_upgrade_requested)
	hud.monument_focus_requested.connect(focus_on_monument)
	hud.alert_focus_requested.connect(focus_next_alert_building)
	hud.diagnostic_focus_requested.connect(_on_diagnostic_focus_requested)
	hud.overlay_selected.connect(_on_overlay_selected)
	hud.building_upgrade_requested.connect(_on_building_upgrade_requested)
	hud.building_upgrade_cancel_requested.connect(_on_building_upgrade_cancel_requested)
	hud.building_cart_toggled.connect(_on_building_cart_toggled)
	hud.building_pause_toggled.connect(_on_building_pause_toggled)
	hud.building_priority_changed.connect(_on_building_priority_changed)
	hud.building_duplicate_requested.connect(_on_building_duplicate_requested)
	hud.building_relocate_requested.connect(_on_building_relocate_requested)
	hud.building_delete_requested.connect(_on_building_delete_requested)
	hud.building_delete_confirmed.connect(_on_building_delete_confirmed)
	hud.victory_continue_requested.connect(_on_victory_continue_requested)
	hud.pause_menu_requested.connect(open_pause_menu)
	hud.pause_resume_requested.connect(close_pause_menu)
	hud.nile_crossing_requested.connect(_on_nile_crossing_requested)
	hud.transfer_withdraw_requested.connect(_on_transfer_withdraw_requested)
	hud.transfer_deposit_requested.connect(_on_transfer_deposit_requested)
	hud.transfer_deposit_all_requested.connect(_on_transfer_deposit_all_requested)
	hud.save_requested.connect(_on_save_requested)
	hud.load_requested.connect(_on_load_requested)
	hud.new_game_requested.connect(_on_new_game_requested)
	hud.main_menu_requested.connect(_on_main_menu_requested)
	hud.quit_requested.connect(_on_quit_requested)

	var sm := get_node_or_null("/root/SettingsManager")
	var start_seed := int(sm.pending_world_seed) if (sm != null and "pending_world_seed" in sm) else 0
	var start_profile: StringName = sm.pending_map_profile if (sm != null and "pending_map_profile" in sm) else &"classic"
	if sm != null and "pending_world_seed" in sm:
		sm.pending_world_seed = 0
	if sm != null and "pending_map_profile" in sm:
		sm.pending_map_profile = &"classic"
	simulation.setup_starting_map(start_seed, start_profile)
	if sm != null and "pending_game_mode" in sm and typeof(sm.pending_game_mode) == TYPE_DICTIONARY and not (sm.pending_game_mode as Dictionary).is_empty():
		simulation.apply_game_mode(sm.pending_game_mode as Dictionary)
		sm.pending_game_mode = {}
	if sm != null and "pending_tutorial_mode" in sm and bool(sm.pending_tutorial_mode):
		sm.pending_tutorial_mode = false
		simulation.tutorial.reset(true)
	hud.configure_from_simulation(simulation)

	# Handle "Continuer / Charger" handoff cleanly from MainMenu via SettingsManager.
	if sm != null and bool(sm.pending_load_save):
		sm.pending_load_save = false
		var load_res := SaveManager.load_simulation(simulation)
		UiAudio.play(&"load" if load_res["ok"] else &"denied")
		if load_res["ok"]:
			_sync_highest_announced_era()
			hud.sync_known_unlocked_tools()
			hud.refresh_economy_and_locks()
			hud.show_toast("Partie chargée !", 2.4)
		else:
			hud.show_toast(str(load_res["message_fr"]), 2.8)
	else:
		hud.show_toast("Monde généré (Graine : %d)" % simulation.world_seed, 3.0)

	has_unsaved_changes = false

	player.spawn_near(_get_starting_player_spawn_position())
	simulation.reveal_around_world_pos(player.global_position)
	hud.update_player_inventory(player.pocket_inventory, player.pocket_capacity)
	var focus_world := _get_initial_camera_focus()
	camera_controller.configure_bounds(simulation.grid.get_world_pixel_rect(), focus_world, 0.86)
	_sync_hud_monument()
	_set_tool(HudController.TOOL_SELECT)
	add_child(_sounds)
	_sounds.bind(simulation, player, camera_controller)


var _last_player_reveal_cell: Vector2i = Vector2i(-999, -999)


func _get_starting_player_spawn_position() -> Vector2:
	return simulation.get_starting_spawn_world_pos()


func _get_initial_camera_focus() -> Vector2:
	return player.global_position


func _process(delta: float) -> void:
	player.set_controls_enabled(
		sim_speed_scale > 0.0
		and not _pause_menu_open
		and not _victory_screen_open
		and not hud.is_pause_menu_open()
		and not hud.is_research_open()
		and not hud.is_resources_open()
		and not hud.is_economy_open()
		and not hud.is_help_open()
		and not hud.is_delete_confirm_open()
	)
	var effective_scale := 0.0 if (_pause_menu_open or _victory_screen_open) else sim_speed_scale
	_ambience.update_world(delta, simulation, camera_controller, effective_scale == 0.0)
	_sounds.update_world(delta, effective_scale == 0.0)
	_music.advance(delta, effective_scale == 0.0)
	var sim_dt := delta * effective_scale
	if sim_dt > 0.0:
		simulation.tick(sim_dt)
	if _is_left_dragging and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_is_left_dragging = false
		_last_drag_cell = Vector2i(-1, -1)
	var sm_in := get_node_or_null("/root/SettingsManager")
	var interact_held: bool = bool(sm_in.is_action_key_pressed(&"interact")) if sm_in != null else Input.is_key_pressed(KEY_E)
	if (
		interact_held
		and player.controls_enabled
		and not hud.is_pointer_over_ui(get_viewport().get_mouse_position())
	):
		var gather_target := _get_mouse_grid_cell()
		if not player.try_continue_gathering_at_cell(gather_target):
			var nearest_g := _find_nearest_interactable_cell()
			if nearest_g != PlayerController.INVALID_CELL:
				player.try_continue_gathering_at_cell(nearest_g)
	_update_hover_preview()
	_sync_inspector()
	if simulation.tutorial != null and simulation.tutorial.active:
		if not simulation.tutorial.player_moved_enough and player.global_position.distance_to(_get_starting_player_spawn_position()) >= 140.0:
			simulation.tutorial.player_moved_enough = true
		if simulation.tutorial.evaluate(simulation):
			UiAudio.play(&"confirm")
		hud.refresh_tutorial_card(simulation)
	if _hud_economy_dirty:
		_hud_economy_timer += delta
		if _hud_economy_timer >= 0.16:
			_hud_economy_dirty = false
			_hud_economy_timer = 0.0
			hud.refresh_economy_and_locks()
	if hud.is_economy_open():
		_economy_refresh_timer += delta
		if _economy_refresh_timer >= 0.45:
			_economy_refresh_timer = 0.0
			hud.refresh_economy_panel()
	_alerts_refresh_timer += delta
	if _alerts_refresh_timer >= 0.35:
		_alerts_refresh_timer = 0.0
		hud.refresh_alerts()
	if hud.is_transfer_popup_open():
		var tb_id := hud.get_transfer_building_id()
		if not simulation.buildings.has(tb_id) or not player.can_interact_with_cell(simulation.buildings[tb_id].origin):
			hud.close_building_transfer_popup()
	world_renderer.player_world_pos = player.global_position
	# Update the minimap before discovery invalidates terrain around the player.
	minimap.set_player_world_pos(player.global_position)
	var p_cell := simulation.grid.world_to_cell(player.global_position)
	if p_cell != _last_player_reveal_cell:
		_last_player_reveal_cell = p_cell
		simulation.reveal_around_world_pos(player.global_position)
	world_renderer.update_visuals(sim_dt)


func open_pause_menu() -> void:
	if _pause_menu_open:
		return
	_pause_menu_open = true
	UiAudio.play(&"pause")
	_is_left_dragging = false
	_is_right_dragging = false
	hud.open_pause_menu(has_unsaved_changes)


func close_pause_menu() -> void:
	if not _pause_menu_open:
		return
	_pause_menu_open = false
	UiAudio.play(&"resume")
	hud.close_pause_menu()


func set_simulation_speed(scale_val: float) -> void:
	var previous := sim_speed_scale
	sim_speed_scale = clampf(roundf(scale_val), 0.0, 3.0)
	if previous != sim_speed_scale:
		UiAudio.play(&"pause" if sim_speed_scale == 0.0 else (&"resume" if previous == 0.0 else &"speed"))
	if sim_speed_scale > 0.0:
		_last_nonzero_speed = sim_speed_scale
	hud.set_speed_indicator(sim_speed_scale)


func toggle_pause() -> void:
	if sim_speed_scale > 0.0:
		set_simulation_speed(0.0)
	else:
		set_simulation_speed(_last_nonzero_speed)


func apply_pipette_at_cell(cell: Vector2i) -> bool:
	if not simulation.grid.is_in_bounds(cell):
		return false

	var b_id := simulation.grid.get_building_id_at(cell)
	if b_id != -1 and simulation.buildings.has(b_id):
		var b: BuildingInstance = simulation.buildings[b_id]
		if b.data.category == BuildingData.Category.MONUMENT:
			select_building(b_id)
			return true
		var pipette_id := _resolve_buildable_pipette_id(b.data)
		var pipette_data := simulation.registry.get_building(pipette_id)
		if pipette_data == null or not simulation.is_building_unlocked(pipette_id):
			var req_tech := pipette_data.required_tech_id if pipette_data != null else b.data.required_tech_id
			hud.show_toast("Verrouillé — Recherche requise : %s" % simulation.registry.get_tech_display_name(req_tech), 2.5)
			return false
		_copied_building_template = simulation.export_building_template(b)
		_set_tool(pipette_id, true)
		hud.show_toast("Pipette + configuration copiée : %s" % pipette_data.display_name, 2.0)
		return true

	if simulation.grid.has_road(cell):
		var rtype := simulation.grid.get_road_type(cell)
		if rtype == WorldGrid.ROAD_ROYAL:
			if not simulation.is_road_unlocked(WorldGrid.ROAD_ROYAL):
				hud.show_toast("Verrouillé — Recherche requise : Routes royales", 2.5)
				return false
			_set_tool(HudController.TOOL_ROYAL_ROAD)
			hud.show_toast("Pipette : Route royale", 1.8)
			return true
		if rtype == WorldGrid.ROAD_PAVED:
			if not simulation.is_road_unlocked(WorldGrid.ROAD_PAVED):
				hud.show_toast("Verrouillé — Recherche requise : Maçonnerie", 2.5)
				return false
			_set_tool(HudController.TOOL_PAVED_ROAD)
			hud.show_toast("Pipette : Route pavée", 1.8)
			return true
		_set_tool(HudController.TOOL_ROAD)
		hud.show_toast("Pipette : Route en terre", 1.8)
		return true

	return false


func _resolve_buildable_pipette_id(b_data: BuildingData) -> StringName:
	if b_data.buildable_directly:
		return b_data.id
	for cand_id in simulation.registry.get_all_building_ids():
		var cand := simulation.registry.get_building(cand_id)
		if cand != null and cand.buildable_directly and cand.upgrade_to_id == b_data.id:
			return cand.id
	return b_data.id


func capture_blueprint_in_rect(sel_rect: Rect2i) -> Dictionary:
	var buildings_out: Array[Dictionary] = []
	var roads_out: Array[Dictionary] = []
	var seen_ids: Dictionary = {}
	var min_x := 999999
	var min_y := 999999
	var max_x := -999999
	var max_y := -999999

	for y in range(sel_rect.position.y, sel_rect.end.y):
		for x in range(sel_rect.position.x, sel_rect.end.x):
			var c := Vector2i(x, y)
			if not simulation.grid.is_in_bounds(c):
				continue
			if simulation.grid.has_road(c):
				roads_out.append({
					"cell": c,
					"road_type": simulation.grid.get_road_type(c),
				})
				min_x = mini(min_x, c.x)
				min_y = mini(min_y, c.y)
				max_x = maxi(max_x, c.x)
				max_y = maxi(max_y, c.y)
			var b_id := simulation.grid.get_building_id_at(c)
			if b_id != -1 and not seen_ids.has(b_id) and simulation.buildings.has(b_id):
				seen_ids[b_id] = true
				var b: BuildingInstance = simulation.buildings[b_id]
				if b.data.category == BuildingData.Category.MONUMENT or b.data.max_count == 1:
					continue
				var build_id := _resolve_buildable_pipette_id(b.data)
				if not simulation.is_building_unlocked(build_id):
					continue
				buildings_out.append({
					"origin": b.origin,
					"building_id": build_id,
					"template": simulation.export_building_template(b),
					"footprint": b.data.footprint,
				})
				min_x = mini(min_x, b.origin.x)
				min_y = mini(min_y, b.origin.y)
				max_x = maxi(max_x, b.origin.x + b.data.footprint.x - 1)
				max_y = maxi(max_y, b.origin.y + b.data.footprint.y - 1)

	if buildings_out.is_empty() and roads_out.is_empty():
		return {"buildings": [], "roads": [], "size": Vector2i.ZERO}

	var anchor := Vector2i(min_x, min_y)
	var rel_blds: Array[Dictionary] = []
	for b_e in buildings_out:
		rel_blds.append({
			"offset": (b_e["origin"] as Vector2i) - anchor,
			"building_id": b_e["building_id"],
			"template": b_e["template"],
		})
	var rel_roads: Array[Dictionary] = []
	for r_e in roads_out:
		rel_roads.append({
			"offset": (r_e["cell"] as Vector2i) - anchor,
			"road_type": r_e["road_type"],
		})
	return {
		"buildings": rel_blds,
		"roads": rel_roads,
		"size": Vector2i(max_x - min_x + 1, max_y - min_y + 1),
	}


func stamp_blueprint_at(anchor_cell: Vector2i) -> Dictionary:
	var placed_roads := 0
	var placed_buildings := 0
	if _active_blueprint.is_empty():
		return {"buildings": 0, "roads": 0}

	for r_entry in _active_blueprint.get("roads", []):
		var rc: Vector2i = anchor_cell + (r_entry["offset"] as Vector2i)
		var rtype: StringName = r_entry["road_type"]
		if not simulation.is_road_unlocked(rtype):
			continue
		if simulation.place_road(rc, rtype):
			placed_roads += 1

	var remote_ok := simulation.is_remote_planning_unlocked()
	for b_entry in _active_blueprint.get("buildings", []):
		var bid: StringName = b_entry["building_id"]
		var target_c: Vector2i = anchor_cell + (b_entry["offset"] as Vector2i)
		var bd := simulation.registry.get_building(bid)
		if bd == null or not simulation.is_building_unlocked(bid):
			continue
		if player != null and player.is_building_placement_overlapping_player(target_c, bd):
			continue
		if not remote_ok and player != null and not player.is_building_placement_in_reach(target_c, bd):
			continue
		var placed := simulation.place_building(bid, target_c, true)
		if placed != null:
			placed_buildings += 1
			var tpl: Dictionary = b_entry.get("template", {})
			if not tpl.is_empty():
				simulation.apply_building_template(placed, tpl)

	return {"buildings": placed_buildings, "roads": placed_roads}


func handle_escape_key() -> void:
	if _victory_screen_open:
		_on_victory_continue_requested()
		return
	if _pause_menu_open:
		hud.handle_pause_menu_escape()
		return
	if hud.is_delete_confirm_open():
		hud.hide_delete_confirmation()
		return
	if hud.is_transfer_popup_open():
		hud.close_building_transfer_popup()
		return
	if hud.is_help_open():
		hud.set_help_open(false)
		return
	if hud.is_research_open():
		hud.set_research_open(false)
		return
	if hud.is_resources_open():
		hud.set_resources_open(false)
		return
	if hud.is_economy_open():
		hud.set_economy_open(false)
		return
	if _active_tool != HudController.TOOL_SELECT:
		_set_tool(HudController.TOOL_SELECT)
		return
	if _selected_worker_id != -1:
		select_worker(-1)
		return
	if _selected_building_id != -1:
		select_building(-1)
		return
	open_pause_menu()


func _on_diagnostic_focus_requested(building_id: int, world_pos: Vector2) -> void:
	if _pause_menu_open or _victory_screen_open or hud.is_delete_confirm_open():
		return
	UiAudio.play(&"focus")
	camera_controller.smooth_focus_on(world_pos)
	if building_id != -1 and simulation.buildings.has(building_id):
		_set_tool(HudController.TOOL_SELECT)
		select_building(building_id)


func _on_overlay_selected(overlay_mode: int) -> void:
	if world_renderer != null:
		world_renderer.set_info_overlay(overlay_mode)
		UiAudio.play(&"toggle")


func focus_on_monument() -> void:
	if _pause_menu_open or _victory_screen_open or hud.is_delete_confirm_open():
		return
	var mon := simulation.get_monument_building()
	if mon != null:
		camera_controller.smooth_focus_on(mon.get_world_center())
		UiAudio.play(&"focus")
		select_building(mon.id)
	else:
		camera_controller.smooth_focus_on(simulation.get_starting_spawn_world_pos())
		UiAudio.play(&"focus")


func focus_next_alert_building(status_flag: int) -> bool:
	if _pause_menu_open or _victory_screen_open or hud.is_delete_confirm_open():
		return false
	var matching_ids: Array[int] = []
	for b_id in simulation.buildings:
		var b: BuildingInstance = simulation.buildings[b_id]
		if b.status_flag == status_flag and not b.is_paused and not b.is_under_construction:
			matching_ids.append(b.id)
	if matching_ids.is_empty():
		return false
	matching_ids.sort()
	var idx := int(_alert_cycle_indices.get(status_flag, 0)) % matching_ids.size()
	var target_id := matching_ids[idx]
	_alert_cycle_indices[status_flag] = (idx + 1) % matching_ids.size()
	var b: BuildingInstance = simulation.buildings[target_id]
	_set_tool(HudController.TOOL_SELECT)
	select_building(target_id)
	camera_controller.smooth_focus_on(b.get_world_center())
	UiAudio.play(&"focus")
	return true


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.keycode == KEY_ESCAPE:
			handle_escape_key()
			return
		if _pause_menu_open or _victory_screen_open or hud.is_delete_confirm_open():
			return
		if ke.keycode == KEY_SPACE and not ke.get_modifiers_mask():
			toggle_pause()
			return
		if ke.keycode == KEY_Z and ke.ctrl_pressed:
			_try_quick_undo_last_placement()
			return
		if ke.keycode == KEY_C and ke.ctrl_pressed:
			_set_tool(HudController.TOOL_BLUEPRINT_COPY)
			hud.show_toast("Glissez pour copier une zone (bâtiments + routes).", 2.4)
			return
		if ke.keycode == KEY_V and ke.ctrl_pressed:
			if _active_blueprint.is_empty():
				hud.show_toast("Aucun plan copié — utilisez Ctrl+C pour copier une zone.", 2.2)
				UiAudio.play(&"denied")
			else:
				_set_tool(HudController.TOOL_BLUEPRINT_PASTE)
				hud.show_toast("Plan prêt — Clic gauche pour poser.", 2.0)
			return
		if ke.keycode == KEY_F and ke.ctrl_pressed:
			hud.toggle_dock_search()
			return
		var sm := get_node_or_null("/root/SettingsManager")
		if (sm.matches_action_key(&"help", ke.keycode) if sm != null else ke.keycode == KEY_F1):
			hud.set_help_open(not hud.is_help_open())
			return
		if (sm.matches_action_key(&"research", ke.keycode) if sm != null else ke.keycode == KEY_R):
			hud.set_research_open(not hud.is_research_open())
			return
		if (sm.matches_action_key(&"interact", ke.keycode) if sm != null else ke.keycode == KEY_E):
			_try_player_interaction()
			return
		if (sm.matches_action_key(&"economy", ke.keycode) if sm != null else ke.keycode == KEY_G):
			hud.set_economy_open(not hud.is_economy_open())
			return
		if (sm.matches_action_key(&"inventory", ke.keycode) if sm != null else ke.keycode == KEY_I):
			hud.set_resources_open(not hud.is_resources_open())
			return
		if (sm.matches_action_key(&"focus_monument", ke.keycode) if sm != null else (ke.keycode == KEY_H or ke.keycode == KEY_HOME)):
			focus_on_monument()
			return
		if (sm.matches_action_key(&"pipette", ke.keycode) if sm != null else ke.keycode == KEY_P):
			apply_pipette_at_cell(_get_mouse_grid_cell())
			return
		if ke.keycode == KEY_TAB:
			hud.cycle_dock_category()
			return
		if (sm.matches_action_key(&"minimap", ke.keycode) if sm != null else ke.keycode == KEY_N):
			minimap.toggle_collapsed()
			return
		if (sm.matches_action_key(&"relocate", ke.keycode) if sm != null else ke.keycode == KEY_M):
			if _selected_building_id != -1:
				_on_building_relocate_requested(_selected_building_id)
				return
			var monument_data := simulation.registry.get_monument_data(simulation.active_monument_id)
			if monument_data != null and simulation.get_monument_building() == null:
				_set_tool(monument_data.id)
			return
		if (sm.matches_action_key(&"demolish", ke.keycode) if sm != null else (ke.keycode == KEY_0 or ke.keycode == KEY_X or ke.keycode == KEY_DELETE)):
			_set_tool(HudController.TOOL_ERASE)
			return
		var number_key := ke.physical_keycode if ke.physical_keycode != KEY_NONE else ke.keycode
		var idx := number_key - KEY_1
		if idx >= 0 and idx < 3 and not ke.get_modifiers_mask():
			set_simulation_speed(float(idx + 1))
			return
		if idx >= 0 and idx < 9 and idx < hud.ordered_tool_ids.size():
			var candidate_tool := hud.ordered_tool_ids[idx]
			if _is_tool_unlocked(candidate_tool):
				_set_tool(candidate_tool)
			else:
				UiAudio.play(&"denied")
			return

	if _pause_menu_open or _victory_screen_open or hud.is_delete_confirm_open():
		return

	if event is InputEventMouseButton:
		var mb_wheel := event as InputEventMouseButton
		if mb_wheel.button_index == MOUSE_BUTTON_WHEEL_UP or mb_wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if hud.is_pointer_over_ui(mb_wheel.position) or hud.is_research_open() or hud.is_help_open():
				return

	if camera_controller.handle_unhandled_input(event):
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		var cell := _get_mouse_grid_cell()
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if mb.alt_pressed:
					apply_pipette_at_cell(cell)
					return
				_is_left_dragging = true
				_last_drag_cell = cell
				if _active_tool == HudController.TOOL_BLUEPRINT_COPY:
					_bp_drag_start_cell = cell
					world_renderer.blueprint_select_rect = Rect2i(cell, Vector2i.ONE)
				else:
					_apply_primary_tool_at(cell)
			else:
				if _active_tool == HudController.TOOL_BLUEPRINT_COPY and _bp_drag_start_cell != Vector2i(-1, -1):
					var min_c := Vector2i(mini(_bp_drag_start_cell.x, cell.x), mini(_bp_drag_start_cell.y, cell.y))
					var max_c := Vector2i(maxi(_bp_drag_start_cell.x, cell.x), maxi(_bp_drag_start_cell.y, cell.y))
					var sel_rect := Rect2i(min_c, max_c - min_c + Vector2i.ONE)
					_bp_drag_start_cell = Vector2i(-1, -1)
					world_renderer.blueprint_select_rect = Rect2i()
					var bp := capture_blueprint_in_rect(sel_rect)
					if bp["buildings"].is_empty() and bp["roads"].is_empty():
						hud.show_toast("Aucun bâtiment ou route copiable dans cette zone.", 2.0)
						UiAudio.play(&"denied")
					else:
						_active_blueprint = bp
						_set_tool(HudController.TOOL_BLUEPRINT_PASTE)
						UiAudio.play(&"confirm")
						hud.show_toast("Plan copié : %d bât., %d route(s) — Clic gauche pour poser" % [bp["buildings"].size(), bp["roads"].size()], 2.6)
				_is_left_dragging = false
				_last_drag_cell = Vector2i(-1, -1)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				if _active_tool != HudController.TOOL_SELECT:
					# Right-click always cancels any active tool (build, road, clear, erase) cleanly.
					_set_tool(HudController.TOOL_SELECT)
					return
				_right_down_in_select = true
				_right_dragged_pan = false
				_right_press_screen_pos = mb.position
				_right_last_screen_pos = mb.position
			else:
				if _right_down_in_select:
					var was_short_click := not _right_dragged_pan
					_right_down_in_select = false
					_right_dragged_pan = false
					if was_short_click and (_selected_building_id != -1 or _selected_worker_id != -1):
						select_building(-1)
						select_worker(-1)
				_is_right_dragging = false
				_last_drag_cell = Vector2i(-1, -1)

	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		var cell := _get_mouse_grid_cell()
		# A button release can be swallowed by a HUD panel (toolbar, minimap); never keep painting afterwards.
		if _is_left_dragging and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_is_left_dragging = false
		if _is_right_dragging and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			_is_right_dragging = false
		if _right_down_in_select and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			_right_down_in_select = false
			_right_dragged_pan = false

		if _right_down_in_select:
			if camera_controller.is_parent_moving():
				_right_dragged_pan = false
				_right_last_screen_pos = mm.position
				return
			if not _right_dragged_pan and mm.position.distance_to(_right_press_screen_pos) > 8.0:
				_right_dragged_pan = true
			if _right_dragged_pan:
				var delta_screen := mm.position - _right_last_screen_pos
				_right_last_screen_pos = mm.position
				camera_controller.pan_by_screen_delta(delta_screen)
			return

		if _is_left_dragging and cell != _last_drag_cell:
			if _active_tool == HudController.TOOL_BLUEPRINT_COPY and _bp_drag_start_cell != Vector2i(-1, -1):
				var min_c := Vector2i(mini(_bp_drag_start_cell.x, cell.x), mini(_bp_drag_start_cell.y, cell.y))
				var max_c := Vector2i(maxi(_bp_drag_start_cell.x, cell.x), maxi(_bp_drag_start_cell.y, cell.y))
				world_renderer.blueprint_select_rect = Rect2i(min_c, max_c - min_c + Vector2i.ONE)
			elif _active_tool == HudController.TOOL_ROAD:
				_paint_line_cells(_last_drag_cell, cell, WorldGrid.ROAD_DIRT)
			elif _active_tool == HudController.TOOL_PAVED_ROAD:
				_paint_line_cells(_last_drag_cell, cell, WorldGrid.ROAD_PAVED)
			elif _active_tool == HudController.TOOL_ROYAL_ROAD:
				_paint_line_cells(_last_drag_cell, cell, WorldGrid.ROAD_ROYAL)
			elif _active_tool == HudController.TOOL_CLEAR:
				_paint_line_cells(_last_drag_cell, cell, &"clear")
			elif _active_tool == HudController.TOOL_ERASE:
				_paint_line_cells(_last_drag_cell, cell, &"")
			elif Input.is_key_pressed(KEY_SHIFT) and _is_serial_buildable_tool(_active_tool):
				_try_serial_place_building_at(cell)
			_last_drag_cell = cell
		elif _is_right_dragging and cell != _last_drag_cell:
			_paint_line_cells(_last_drag_cell, cell, &"")
			_last_drag_cell = cell


func _is_tool_unlocked(tool_id: StringName) -> bool:
	if tool_id == HudController.TOOL_SELECT or tool_id == HudController.TOOL_ROAD or tool_id == HudController.TOOL_CLEAR or tool_id == HudController.TOOL_ERASE:
		return true
	if tool_id == HudController.TOOL_PAVED_ROAD:
		return simulation.is_road_unlocked(WorldGrid.ROAD_PAVED)
	if tool_id == HudController.TOOL_ROYAL_ROAD:
		return simulation.is_road_unlocked(WorldGrid.ROAD_ROYAL)
	return simulation.is_building_unlocked(tool_id)


func _on_middle_clicked_pipette(_screen_pos: Vector2) -> void:
	if _pause_menu_open or _victory_screen_open or hud.is_delete_confirm_open():
		return
	apply_pipette_at_cell(_get_mouse_grid_cell())


func _on_minimap_focus_requested(world_pos: Vector2) -> void:
	if _pause_menu_open or _victory_screen_open or hud.is_delete_confirm_open():
		return
	if camera_controller.is_parent_moving():
		return
	camera_controller.center_on(world_pos)
	if not minimap.is_drag_focus():
		UiAudio.play(&"focus")


func _on_camera_recenter_requested() -> void:
	if _pause_menu_open or _victory_screen_open or hud.is_delete_confirm_open():
		return
	minimap.follow_player()
	camera_controller.center_on(player.global_position)


func _on_nile_crossing_requested(port_id: int) -> void:
	if _pause_menu_open or _victory_screen_open or hud.is_delete_confirm_open():
		return
	var res := simulation.cross_nile_from_port(port_id)
	if not bool(res.get("ok", false)):
		UiAudio.play(&"denied")
		hud.show_toast(str(res.get("reason_fr", "Traversée impossible.")), 2.5)
		return
	var dest_pos: Vector2 = res["world_pos"]
	player.global_position = dest_pos
	camera_controller.center_on(dest_pos)
	UiAudio.play(&"focus")
	hud.show_toast("Traversée du Nil : bienvenue sur la %s !" % str(res.get("bank_name_fr", "rive opposée")), 3.0)
	UiAudio.play(&"focus")


func select_building(building_id: int) -> void:
	if building_id != -1 and not simulation.buildings.has(building_id):
		building_id = -1
	if building_id != _selected_building_id:
		UiAudio.play(&"click" if building_id != -1 else &"close")
	if building_id != -1:
		_selected_worker_id = -1
		world_renderer.selected_worker_id = -1
	_selected_building_id = building_id
	world_renderer.selected_building_id = building_id
	_sync_inspector()


func select_worker(worker_id: int) -> void:
	if worker_id != -1 and not simulation.workers.has(worker_id):
		worker_id = -1
	if worker_id != _selected_worker_id:
		UiAudio.play(&"click" if worker_id != -1 else &"close")
	_selected_worker_id = worker_id
	world_renderer.selected_worker_id = worker_id
	if worker_id != -1:
		_selected_building_id = -1
		world_renderer.selected_building_id = -1
		_sync_inspector()
		var w: WorkerAgent = simulation.workers[worker_id]
		var dst_b: BuildingInstance = simulation.buildings.get(w.home_building_id if w.state == WorkerAgent.State.RETURNING else w.target_building_id, null)
		var dst_name := dst_b.data.display_name if (dst_b != null and dst_b.data != null) else "Destination"
		if w.is_builder():
			hud.show_toast("Bâtisseur → Chantier : %s" % dst_name, 2.8)
		elif w.state == WorkerAgent.State.RETURNING:
			hud.show_toast("Porteur (retour) → %s" % dst_name, 2.6)
		else:
			var item_lbl := simulation.registry.get_item_display_name(w.carried_resource_id) if w.carried_resource_id != &"" else "Cargaison"
			hud.show_toast("Porteur : %s ×%d → %s" % [item_lbl, maxi(1, w.carried_amount), dst_name], 2.8)


func _find_worker_at_world_pos(world_pos: Vector2, max_dist_px: float = 22.0) -> int:
	var best_id := -1
	var best_d2 := max_dist_px * max_dist_px
	for w_id in simulation.workers:
		var w: WorkerAgent = simulation.workers[w_id]
		var d2 := w.world_pos.distance_squared_to(world_pos)
		if d2 <= best_d2:
			best_d2 = d2
			best_id = int(w_id)
	return best_id


func _on_tool_selected(tool_id: StringName) -> void:
	_active_tool = tool_id
	if tool_id != HudController.TOOL_RELOCATE:
		_relocating_building_id = -1
	if tool_id != HudController.TOOL_SELECT:
		select_building(-1)
	_update_hover_preview()


func _on_building_relocate_requested(building_id: int) -> void:
	if not simulation.buildings.has(building_id):
		return
	var check := simulation.can_relocate_building_start(building_id)
	if not bool(check["ok"]):
		hud.show_toast(str(check["reason_fr"]), 2.2)
		UiAudio.play(&"denied")
		return
	var b: BuildingInstance = simulation.buildings[building_id]
	_relocating_building_id = building_id
	_active_tool = HudController.TOOL_RELOCATE
	hud.set_active_tool(HudController.TOOL_SELECT)
	select_building(-1)
	hud.show_toast("Choisissez le nouvel emplacement pour « %s » (Clic droit / Échap pour annuler)." % b.data.display_name, 2.8)
	UiAudio.play(&"click")
	_update_hover_preview()


func _on_inspector_closed() -> void:
	UiAudio.play(&"close")
	_selected_building_id = -1
	world_renderer.selected_building_id = -1


func _on_research_requested(tech_id: StringName) -> void:
	var res := simulation.contribute_to_tech(tech_id)
	UiAudio.play(&"confirm" if int(res["contributed"]) > 0 else &"denied")
	if int(res["contributed"]) > 0 and not bool(res["unlocked"]):
		_sounds.play("research_start")
		has_unsaved_changes = true
		hud.show_toast("Ressources versées dans la recherche !", 2.0)
	hud.refresh_research_panel()


func _on_active_research_toggled(tech_id: StringName) -> void:
	simulation.set_active_research(tech_id)
	_sounds.play("research_pause" if simulation.active_research_id == &"" else "research_start")
	UiAudio.play(&"toggle")
	hud.refresh_research_panel()


func _on_threat_alert(title_fr: String, _world_pos: Vector2) -> void:
	if not title_fr.is_empty():
		UiAudio.play(&"notif_bell")
		hud.show_toast("⚔ " + title_fr, 3.8)


func _on_edict_offered(edict: Dictionary) -> void:
	UiAudio.play(&"notif_bell")
	hud.show_pharaoh_edict(edict)


func _on_achievement_unlocked(_aid: StringName, title_fr: String, desc_fr: String) -> void:
	hud.show_toast("★ Haut Fait accompli : %s — %s" % [title_fr, desc_fr], 5.5)
	hud.refresh_economy_and_locks()


const ERA_BANNER_TITLES := {
	2: "Une ère nouvelle : l'Âge du Cuivre",
	3: "Une ère nouvelle : l'Âge du Bronze",
	4: "Une ère nouvelle : l'Âge d'Or",
}
const ERA_BANNER_SUBTITLES := {
	2: "Le cuivre s'éveille dans vos fourneaux — de nouveaux horizons s'ouvrent à votre empire !",
	3: "Le bronze forge la puissance de Kemet — bâtisseurs et artisans entrent dans la légende !",
	4: "L'or et la gloire illuminent la vallée du Nil — votre règne atteint son apogée !",
}

var _highest_announced_era: int = 1


func _sync_highest_announced_era() -> void:
	_highest_announced_era = 1
	if simulation == null or simulation.registry == null:
		return
	for tid in simulation.unlocked_techs:
		if not bool(simulation.unlocked_techs[tid]):
			continue
		var td := simulation.registry.get_tech(StringName(tid))
		if td != null and td.era > _highest_announced_era:
			_highest_announced_era = td.era


func _on_tech_unlocked(tech_id: StringName, tech_name_fr: String) -> void:
	has_unsaved_changes = true
	var tech := simulation.registry.get_tech(tech_id)
	var extra := ""
	if tech != null and not tech.reveals_deposit_hints.is_empty():
		extra = " (Indices de prospection sur le brouillard)"
	if tech_id == &"logistics":
		extra = " Choisissez une spécialisation dans Empire (G)."
	hud.signal_research_complete()
	hud.show_toast("Recherche débloquée : %s !%s" % [tech_name_fr, extra], 3.8)
	if tech != null and tech.era > _highest_announced_era:
		_highest_announced_era = tech.era
		var banner_title := str(ERA_BANNER_TITLES.get(tech.era, "Une ère nouvelle : Ère %d" % tech.era))
		var banner_sub := str(ERA_BANNER_SUBTITLES.get(tech.era, "%s inaugure un nouveau chapitre de votre empire !" % tech_name_fr))
		UiAudio.play(&"monument_fanfare")
		hud.show_royal_monument_banner(banner_title, banner_sub, 5.2)
	hud.refresh_economy_and_locks()


func _on_sector_discovered(_sector: Vector2i, sector_name_fr: String, found_deposits: Array[StringName]) -> void:
	has_unsaved_changes = true
	if not _pending_reveal_names.has(sector_name_fr):
		_pending_reveal_names.append(sector_name_fr)
	for dep_id in found_deposits:
		if not _pending_reveal_deps.has(dep_id):
			_pending_reveal_deps.append(dep_id)
	if not _reveal_toast_queued:
		_reveal_toast_queued = true
		call_deferred("_flush_sector_reveal_toast")


func _flush_sector_reveal_toast() -> void:
	_reveal_toast_queued = false
	if _pending_reveal_names.is_empty():
		return
	var sec_list := ", ".join(_pending_reveal_names)
	var prefix := "Nouveau secteur découvert" if _pending_reveal_names.size() == 1 else ("%d nouveaux secteurs découverts" % _pending_reveal_names.size())
	if _pending_reveal_deps.is_empty():
		hud.show_toast("%s : %s !" % [prefix, sec_list], 4.6)
	else:
		var names: PackedStringArray = []
		for dep_id in _pending_reveal_deps:
			names.append(simulation.registry.get_item_display_name(dep_id))
		hud.show_toast("%s : %s (%s) !" % [prefix, sec_list, ", ".join(names)], 5.2)
	_pending_reveal_names.clear()
	_pending_reveal_deps.clear()


func _on_monument_upgrade_requested() -> void:
	var mon := simulation.get_monument_building()
	if mon == null:
		var target_id := simulation.active_monument_id
		var bd := simulation.registry.get_building(target_id)
		_set_tool(target_id)
		if bd != null:
			hud.show_toast("Choisissez l'emplacement pour fonder : %s" % bd.display_name, 4.5)
		return
	if simulation.can_upgrade_monument():
		var next_id := mon.data.upgrade_to_id
		var next_bd := simulation.registry.get_building(next_id)
		_set_tool(next_id)
		if next_bd != null:
			hud.show_toast("Choisissez l'emplacement de : %s (votre monument précédent reste en place !)" % next_bd.display_name, 5.0)


func _on_monument_upgraded(new_building: BuildingInstance) -> void:
	has_unsaved_changes = true
	UiAudio.play(&"monument_fanfare")
	hud.show_royal_monument_banner(
		"Chantier Royal : %s" % new_building.data.display_name,
		"Que s'élève le nouveau monument de votre empire !"
	)
	_sync_hud_monument()


func _on_building_upgrade_requested(building_id: int) -> void:
	if simulation.upgrade_building(building_id):
		UiAudio.play(&"confirm")
		has_unsaved_changes = true
		hud.show_toast("Amélioration planifiée — approvisionnement des matériaux lancé !", 2.4)
		_sync_inspector()


func _on_building_upgrade_cancel_requested(building_id: int) -> void:
	if simulation.cancel_building_upgrade(building_id):
		_sounds.play("build_cancel")
		has_unsaved_changes = true
		hud.show_toast("Amélioration annulée — matériaux livrés restitués au sol (E).", 2.4)
		_sync_inspector()


func _on_building_upgraded(building: BuildingInstance) -> void:
	player.ensure_not_overlapping_building()
	has_unsaved_changes = true
	hud.show_toast("Amélioré : %s !" % building.data.display_name, 2.8)
	_sync_inspector()


func _on_building_constructed(building: BuildingInstance) -> void:
	player.ensure_not_overlapping_building()
	has_unsaved_changes = true
	hud.refresh_economy_and_locks()
	_sync_inspector()
	if building.data.category == BuildingData.Category.HOUSING and building.road_connected:
		hud.show_toast("%s construite (+%d ouvriers) !" % [building.data.display_name, building.data.housing_capacity], 2.4)


func _on_building_cart_toggled(building_id: int, enabled: bool) -> void:
	if simulation.set_building_use_carts(building_id, enabled):
		UiAudio.play(&"toggle")
		has_unsaved_changes = true
		hud.show_toast("Traîneaux en bois activés !" if enabled else "Retour aux porteurs à pied.", 2.2)
		_sync_inspector()


func _on_building_pause_toggled(building_id: int, paused: bool) -> void:
	if simulation.set_building_paused(building_id, paused):
		UiAudio.play(&"pause" if paused else &"resume")
		has_unsaved_changes = true
		var b: BuildingInstance = simulation.buildings[building_id]
		hud.show_toast("%s mis en pause." % b.data.display_name if paused else "%s repris." % b.data.display_name, 2.2)
		hud.refresh_alerts()
		_sync_inspector()


func _on_building_priority_changed(building_id: int, priority: int) -> void:
	if simulation.set_building_priority(building_id, priority):
		UiAudio.play(&"toggle")
		has_unsaved_changes = true
		var b: BuildingInstance = simulation.buildings[building_id]
		hud.show_toast("Priorité de %s : %s" % [b.data.display_name, BuildingInstance.get_priority_label_fr(priority)], 2.2)
		_sync_inspector()


func _on_building_duplicate_requested(building_id: int) -> void:
	if not simulation.buildings.has(building_id):
		return
	var b: BuildingInstance = simulation.buildings[building_id]
	var pipette_id := _resolve_buildable_pipette_id(b.data)
	if simulation.is_building_unlocked(pipette_id):
		_copied_building_template = simulation.export_building_template(b)
		_set_tool(pipette_id, true)
		hud.show_toast("Duplication + config : %s" % simulation.registry.get_building(pipette_id).display_name, 2.0)


func _on_building_delete_requested(building_id: int) -> void:
	_open_delete_confirmation(building_id)


func _on_building_delete_confirmed(building_id: int) -> void:
	hud.hide_delete_confirmation()
	if not simulation.buildings.has(building_id):
		return
	var b: BuildingInstance = simulation.buildings[building_id]
	var name_fr := b.data.display_name
	var recovery := simulation.get_building_dismantle_recovery(b)
	if simulation.remove_building(building_id, true):
		_sounds.play("build_cancel" if b.is_under_construction else "remove_building")
		UiAudio.play(&"confirm")
		if not recovery.is_empty():
			hud.show_toast("%s démantelé — matériaux récupérables au sol (E) : %s" % [name_fr, simulation.format_cost_fr(recovery)], 3.0)
		else:
			hud.show_toast("%s supprimé." % name_fr, 2.0)


func _open_delete_confirmation(building_id: int) -> void:
	if not simulation.buildings.has(building_id):
		return
	_is_left_dragging = false
	_is_right_dragging = false
	_right_down_in_select = false
	_right_dragged_pan = false
	var b: BuildingInstance = simulation.buildings[building_id]
	# No confirmation modal needed for unstarted foundations (0% construction progress).
	if b.is_under_construction and b.construction_progress <= 0.0:
		_on_building_delete_confirmed(building_id)
		return
	var detail_fr := ""
	var recovery := simulation.get_building_dismantle_recovery(b)
	if b.data.category == BuildingData.Category.MONUMENT:
		detail_fr = "L'avancement actuel du monument sera conservé."
	elif b.is_under_construction:
		if not recovery.is_empty():
			detail_fr = "Annulation de chantier — matériaux livrés restitués au sol (E) : %s." % simulation.format_cost_fr(recovery)
		else:
			detail_fr = "Annulation de fondation — aucun matériau encore livré."
	elif not recovery.is_empty():
		var pct := int(round(simulation.balance.finished_building_recovery_ratio * 100.0))
		detail_fr = "Démantèlement (%d %% + stocks internes) récupérables au sol (E) : %s." % [pct, simulation.format_cost_fr(recovery)]
	else:
		detail_fr = "Aucun matériau récupérable."
	hud.show_delete_confirmation(b, detail_fr)


func _request_erase_at_cell(cell: Vector2i, allow_building_confirm: bool = true) -> void:
	if not simulation.grid.is_in_bounds(cell):
		return
	if simulation.grid.has_road(cell):
		simulation.erase_at_cell(cell)
		return
	if allow_building_confirm:
		var b_id := simulation.grid.get_building_id_at(cell)
		if b_id != -1 and simulation.buildings.has(b_id):
			_open_delete_confirmation(b_id)


func _on_victory_achieved(summary: Dictionary) -> void:
	_victory_screen_open = true
	_is_left_dragging = false
	_is_right_dragging = false
	hud.show_victory_screen(summary)


func _on_victory_continue_requested() -> void:
	_victory_screen_open = false
	hud.hide_victory_screen()
	hud.show_toast("Mode libre actif — votre empire perdure !", 3.2)


func _on_save_requested() -> void:
	var res := SaveManager.save_simulation(simulation)
	UiAudio.play(&"save" if res["ok"] else &"denied")
	if res["ok"]:
		has_unsaved_changes = false
	hud.show_pause_feedback(str(res["message_fr"]), bool(res["ok"]))
	hud.show_toast(str(res["message_fr"]), 2.6)


func _on_load_requested() -> void:
	var res := SaveManager.load_simulation(simulation)
	UiAudio.play(&"load" if res["ok"] else &"denied")
	if res["ok"]:
		player.reset_for_world_change(_get_starting_player_spawn_position())
		has_unsaved_changes = false
		select_building(-1)
		_sync_highest_announced_era()
		hud.sync_known_unlocked_tools()
		hud.refresh_economy_and_locks()
		camera_controller.configure_bounds(simulation.grid.get_world_pixel_rect(), _get_initial_camera_focus(), 0.86)
		minimap.refresh_all()
		_sync_hud_monument()
		close_pause_menu()
		hud.show_toast(str(res["message_fr"]), 2.6)
	else:
		hud.show_pause_feedback(str(res["message_fr"]), false)


func _on_new_game_requested() -> void:
	UiAudio.play(&"load")
	select_building(-1)
	hud.set_research_open(false)
	hud.hide_victory_screen()
	_victory_screen_open = false
	close_pause_menu()
	set_simulation_speed(1.0)
	simulation.setup_starting_map()
	player.reset_for_world_change(_get_starting_player_spawn_position())
	has_unsaved_changes = false
	_sync_highest_announced_era()
	hud.sync_known_unlocked_tools()
	hud.refresh_economy_and_locks()
	camera_controller.configure_bounds(simulation.grid.get_world_pixel_rect(), _get_initial_camera_focus(), 0.86)
	minimap.refresh_all()
	_sync_hud_monument()
	_set_tool(HudController.TOOL_SELECT)
	hud.show_toast("Nouvelle partie lancée !", 2.4)


func _on_main_menu_requested() -> void:
	close_pause_menu()
	get_tree().change_scene_to_file(MAIN_MENU_SCENE_PATH)


func _on_quit_requested() -> void:
	get_tree().quit()


func _on_building_mutated(_building: BuildingInstance) -> void:
	player.ensure_not_overlapping_building()
	has_unsaved_changes = true


func _on_road_mutated(_cell: Vector2i, _placed: bool) -> void:
	has_unsaved_changes = true


func _on_building_removed(building_id: int, _world_center: Vector2) -> void:
	has_unsaved_changes = true
	if _selected_building_id == building_id:
		select_building(-1)


func _on_economy_changed() -> void:
	# Coalesce rapid economy_changed bursts (especially at x3 speed) to avoid rebuilding HUD pills multiple times per frame.
	_hud_economy_dirty = true


func _set_tool(tool_id: StringName, keep_copied_template: bool = false) -> void:
	if tool_id != _active_tool and is_node_ready():
		UiAudio.play(&"click")
	_active_tool = tool_id
	if tool_id != HudController.TOOL_RELOCATE:
		_relocating_building_id = -1
	if tool_id != HudController.TOOL_BLUEPRINT_COPY:
		_bp_drag_start_cell = Vector2i(-1, -1)
		world_renderer.blueprint_select_rect = Rect2i()
	world_renderer.blueprint_paste_data = _active_blueprint if tool_id == HudController.TOOL_BLUEPRINT_PASTE else {}
	if not keep_copied_template:
		_copied_building_template.clear()
	hud.set_active_tool(tool_id)
	if tool_id != HudController.TOOL_SELECT:
		select_building(-1)
	_update_hover_preview()


func _try_quick_undo_last_placement() -> void:
	if _last_placed_building_id == -1 or not simulation.buildings.has(_last_placed_building_id):
		return
	if simulation.sim_time - _last_placed_time > 15.0:
		return
	var b: BuildingInstance = simulation.buildings[_last_placed_building_id]
	if b.is_under_construction and b.construction_progress <= 0.01:
		var name_fr := b.data.display_name
		if simulation.remove_building(b.id, true):
			_sounds.play("build_cancel")
			_last_placed_building_id = -1
			hud.show_toast("Annulation rapide : %s retiré." % name_fr, 2.0)


func _on_monument_progress_changed(_snapshot: Dictionary) -> void:
	_sync_hud_monument()


func _on_monument_tier_reached(tier: int, tier_name_fr: String, world_center: Vector2) -> void:
	has_unsaved_changes = true
	UiAudio.play(&"monument_fanfare")
	var bonus_txt := ""
	var mon_cell := simulation.grid.world_to_cell(world_center)
	var mon_id := simulation.grid.get_building_id_at(mon_cell)
	if mon_id != -1 and simulation.buildings.has(mon_id):
		var mon: BuildingInstance = simulation.buildings[mon_id]
		if mon.is_monument_complete():
			var bdef: Dictionary = SimulationEngine.MONUMENT_BONUSES.get(mon.data.id, {})
			var lbl := str(bdef.get("label", ""))
			if not lbl.is_empty():
				bonus_txt = "Bonus permanent : %s" % lbl
	var sub := bonus_txt if not bonus_txt.is_empty() else "Gloire à votre royaume !"
	var sm := get_node_or_null("/root/SettingsManager")
	# Scripted SceneTree runners (tests and HUD captures) must never autosave into the live slot.
	if get_tree().get_script() == null and sm != null and bool(sm.autosave_enabled):
		var save_res := SaveManager.save_simulation(simulation)
		if save_res["ok"]:
			has_unsaved_changes = false
			sub += " • Sauvegarde auto"
	hud.show_royal_monument_banner("Palier %d — %s" % [tier, tier_name_fr], sub)


func _on_map_changed() -> void:
	_sync_hud_monument()
	hud.refresh_economy_and_locks()


func _sync_hud_monument() -> void:
	var snap := simulation.get_monument_snapshot()
	hud.update_monument_progress(snap, simulation.registry)


func _sync_inspector() -> void:
	if _selected_building_id == -1:
		hud.update_inspection_panel({}, simulation.registry)
		return
	var snap := simulation.get_building_inspection_snapshot(_selected_building_id)
	if snap.is_empty():
		select_building(-1)
		return
	hud.update_inspection_panel(snap, simulation.registry)


func _get_mouse_grid_cell() -> Vector2i:
	var world_pos := get_global_mouse_position()
	return simulation.grid.world_to_cell(world_pos)


func _apply_primary_tool_at(cell: Vector2i) -> void:
	if hud.is_research_open() or hud.is_help_open() or _pause_menu_open or _victory_screen_open:
		return
	if _active_tool == &"" or _active_tool == HudController.TOOL_SELECT:
		var world_click := get_global_mouse_position()
		var w_id := _find_worker_at_world_pos(world_click)
		if w_id != -1:
			select_worker(w_id)
			return
		if _selected_worker_id != -1:
			select_worker(-1)
		var b_id := simulation.grid.get_building_id_at(cell)
		select_building(b_id)
		return
	if _active_tool == HudController.TOOL_ROAD:
		simulation.place_road(cell, WorldGrid.ROAD_DIRT)
		return
	if _active_tool == HudController.TOOL_PAVED_ROAD:
		simulation.place_road(cell, WorldGrid.ROAD_PAVED)
		return
	if _active_tool == HudController.TOOL_ROYAL_ROAD:
		simulation.place_road(cell, WorldGrid.ROAD_ROYAL)
		return
	if _active_tool == HudController.TOOL_BLUEPRINT_PASTE:
		var res := stamp_blueprint_at(cell)
		var b_cnt := int(res["buildings"])
		var r_cnt := int(res["roads"])
		if b_cnt > 0 or r_cnt > 0:
			has_unsaved_changes = true
			_sounds.play("build_place")
			UiAudio.play(&"confirm")
			hud.show_toast("Plan posé : %d bât., %d route(s)" % [b_cnt, r_cnt], 2.2)
		else:
			UiAudio.play(&"denied")
			hud.show_toast("Impossible de poser le plan ici (terrain, portée ou technologie).", 2.2)
		return
	if _active_tool == HudController.TOOL_ERASE:
		_request_erase_at_cell(cell, true)
		return
	if _active_tool == HudController.TOOL_RELOCATE:
		if _relocating_building_id == -1 or not simulation.buildings.has(_relocating_building_id):
			_set_tool(HudController.TOOL_SELECT)
			return
		var rb: BuildingInstance = simulation.buildings[_relocating_building_id]
		if player.is_building_placement_overlapping_player(cell, rb.data):
			hud.show_toast("Joueur dans la zone.", 1.8)
			UiAudio.play(&"denied")
			return
		var moved_id := _relocating_building_id
		var moved_name := rb.data.display_name
		var rcheck := simulation.can_relocate_building(moved_id, cell)
		if not bool(rcheck["ok"]):
			hud.show_toast(str(rcheck["reason_fr"]), 2.0)
			UiAudio.play(&"denied")
			return
		if simulation.relocate_building(moved_id, cell):
			has_unsaved_changes = true
			_sounds.play("build_place")
			UiAudio.play(&"confirm")
			_relocating_building_id = -1
			_set_tool(HudController.TOOL_SELECT)
			select_building(moved_id)
			hud.show_toast("« %s » déplacé !" % moved_name, 2.0)
		return

	var building_data := simulation.registry.get_building(_active_tool)
	if building_data != null and player.is_building_placement_overlapping_player(cell, building_data):
		hud.show_toast("Joueur dans la zone.", 1.8)
		UiAudio.play(&"denied")
		return
	if building_data != null and not simulation.is_remote_planning_unlocked() and not player.is_building_placement_in_reach(cell, building_data):
		hud.show_toast("Hors de portée — recherchez « Planification des chantiers » pour construire à distance.", 2.2)
		UiAudio.play(&"denied")
		return
	var placed := simulation.place_building(_active_tool, cell, true)
	if placed == null:
		UiAudio.play(&"denied")
	if placed != null:
		_last_placed_building_id = placed.id
		_last_placed_time = simulation.sim_time
		if not _copied_building_template.is_empty():
			simulation.apply_building_template(placed, _copied_building_template)
		if placed.data.max_count == 1:
			_set_tool(HudController.TOOL_SELECT)


func _is_serial_buildable_tool(tool_id: StringName) -> bool:
	if tool_id == &"" or tool_id in [
		HudController.TOOL_SELECT, HudController.TOOL_ROAD, HudController.TOOL_PAVED_ROAD,
		HudController.TOOL_ROYAL_ROAD, HudController.TOOL_CLEAR, HudController.TOOL_ERASE,
		HudController.TOOL_RELOCATE, HudController.TOOL_BLUEPRINT_COPY, HudController.TOOL_BLUEPRINT_PASTE,
	]:
		return false
	var b_data := simulation.registry.get_building(tool_id)
	return b_data != null and b_data.max_count != 1


func _try_serial_place_building_at(cell: Vector2i) -> void:
	var b_data := simulation.registry.get_building(_active_tool)
	if b_data == null or b_data.max_count == 1:
		return
	if player.is_building_placement_overlapping_player(cell, b_data):
		return
	if not simulation.is_remote_planning_unlocked() and not player.is_building_placement_in_reach(cell, b_data):
		return
	var check := simulation.can_place_building(_active_tool, cell)
	if not bool(check.get("ok", false)):
		return
	var placed := simulation.place_building(_active_tool, cell, true)
	if placed != null:
		_last_placed_building_id = placed.id
		_last_placed_time = simulation.sim_time
		if not _copied_building_template.is_empty():
			simulation.apply_building_template(placed, _copied_building_template)


func _paint_line_cells(from_cell: Vector2i, to_cell: Vector2i, road_type: StringName) -> void:
	var current := from_cell
	var max_steps := absi(to_cell.x - from_cell.x) + absi(to_cell.y - from_cell.y)
	for _i in range(max_steps + 1):
		if road_type == &"":
			# Drag-erase removes roads smoothly without silently deleting buildings.
			if simulation.grid.has_road(current):
				simulation.erase_at_cell(current)
		elif road_type == &"clear":
			if simulation.clear_decor_at(current):
				has_unsaved_changes = true
		else:
			simulation.place_road(current, road_type)
		if current == to_cell:
			break
		var dx := to_cell.x - current.x
		var dy := to_cell.y - current.y
		if absi(dx) >= absi(dy):
			current.x += signi(dx)
		else:
			current.y += signi(dy)


func _update_hover_preview() -> void:
	var mouse_pos := get_viewport().get_mouse_position()
	if _pause_menu_open or _victory_screen_open or hud.is_pointer_over_ui(mouse_pos):
		world_renderer.preview_cell = Vector2i(-1, -1)
		world_renderer.preview_valid = false
		world_renderer.preview_reason_fr = ""
		world_renderer.preview_cost_fr = ""
		world_renderer.interaction_highlight_rect = Rect2()
		world_renderer.interaction_highlight_progress = 0.0
		return

	var cell := _get_mouse_grid_cell()
	_update_player_interaction_highlight(cell)
	world_renderer.preview_tool = _active_tool
	world_renderer.preview_cell = cell
	world_renderer.preview_cost_fr = ""

	if _active_tool == &"" or _active_tool == HudController.TOOL_SELECT or not simulation.grid.is_in_bounds(cell):
		world_renderer.preview_valid = false
		world_renderer.preview_reason_fr = ""
		return

	if _active_tool == HudController.TOOL_CLEAR:
		var clr_check := simulation.can_clear_decor(cell)
		world_renderer.preview_valid = bool(clr_check["ok"])
		world_renderer.preview_reason_fr = str(clr_check["reason_fr"])
		if bool(clr_check["ok"]):
			world_renderer.preview_cost_fr = "Défricher : %s" % WorldGrid.get_decor_display_name_fr(clr_check["kind"])
		return

	if _active_tool == HudController.TOOL_BLUEPRINT_PASTE:
		var res := stamp_blueprint_at(cell)
		var b_cnt := int(res["buildings"])
		var r_cnt := int(res["roads"])
		if b_cnt > 0 or r_cnt > 0:
			has_unsaved_changes = true
			_sounds.play("build_place")
			UiAudio.play(&"confirm")
			hud.show_toast("Plan posé : %d bât., %d route(s)" % [b_cnt, r_cnt], 2.2)
		else:
			UiAudio.play(&"denied")
			hud.show_toast("Impossible de poser le plan ici (terrain, portée ou technologie).", 2.2)
		return
	if _active_tool == HudController.TOOL_ERASE:
		world_renderer.preview_valid = true
		world_renderer.preview_reason_fr = ""
		var b_id := simulation.grid.get_building_id_at(cell)
		if b_id != -1 and simulation.buildings.has(b_id):
			var b: BuildingInstance = simulation.buildings[b_id]
			var refund_d: Dictionary = b.construction_paid if b.is_under_construction else b.construction_cost
			if not refund_d.is_empty():
				world_renderer.preview_cost_fr = "Remboursement : +%s" % simulation.format_cost_fr(refund_d)
		elif simulation.grid.has_road(cell):
			var r_cost := simulation.registry.get_road_build_cost(simulation.grid.get_road_type(cell))
			if not r_cost.is_empty():
				world_renderer.preview_cost_fr = "Remboursement : +%s" % simulation.format_cost_fr(r_cost)
		return

	if _active_tool == HudController.TOOL_RELOCATE:
		if _relocating_building_id == -1 or not simulation.buildings.has(_relocating_building_id):
			world_renderer.preview_tool = &""
			return
		var rb: BuildingInstance = simulation.buildings[_relocating_building_id]
		world_renderer.preview_tool = rb.data.id
		if player.is_building_placement_overlapping_player(cell, rb.data):
			world_renderer.preview_valid = false
			world_renderer.preview_reason_fr = "Joueur dans la zone"
			return
		var rel_chk := simulation.can_relocate_building(_relocating_building_id, cell)
		world_renderer.preview_valid = bool(rel_chk["ok"])
		world_renderer.preview_reason_fr = str(rel_chk["reason_fr"])
		if bool(rel_chk["ok"]):
			world_renderer.preview_cost_fr = "Déplacement gratuit"
		return

	if _active_tool == HudController.TOOL_ROAD:
		var check := simulation.can_place_road(cell, WorldGrid.ROAD_DIRT)
		world_renderer.preview_valid = check["ok"]
		world_renderer.preview_reason_fr = check["reason_fr"]
		if check["ok"]:
			world_renderer.preview_cost_fr = "Gratuit"
		return

	if _active_tool == HudController.TOOL_PAVED_ROAD:
		var p_check := simulation.can_place_road(cell, WorldGrid.ROAD_PAVED)
		world_renderer.preview_valid = p_check["ok"]
		world_renderer.preview_reason_fr = p_check["reason_fr"]
		if p_check["ok"]:
			var p_cost: Dictionary = p_check.get("effective_cost", simulation.registry.get_road_build_cost(WorldGrid.ROAD_PAVED))
			world_renderer.preview_cost_fr = "Coût : %s" % simulation.format_cost_fr(p_cost)
		return

	if _active_tool == HudController.TOOL_ROYAL_ROAD:
		var r_check := simulation.can_place_road(cell, WorldGrid.ROAD_ROYAL)
		world_renderer.preview_valid = r_check["ok"]
		world_renderer.preview_reason_fr = r_check["reason_fr"]
		if r_check["ok"]:
			var r_cost: Dictionary = r_check.get("effective_cost", simulation.registry.get_road_build_cost(WorldGrid.ROAD_ROYAL))
			world_renderer.preview_cost_fr = "Coût : %s" % simulation.format_cost_fr(r_cost)
		return

	var b_check := simulation.can_place_building(_active_tool, cell)
	var building_data := simulation.registry.get_building(_active_tool)
	if building_data != null and player.is_building_placement_overlapping_player(cell, building_data):
		world_renderer.preview_valid = false
		world_renderer.preview_reason_fr = "Joueur dans la zone"
		return
	if building_data != null and not simulation.is_remote_planning_unlocked() and not player.is_building_placement_in_reach(cell, building_data):
		world_renderer.preview_valid = false
		world_renderer.preview_reason_fr = "Hors de portée du personnage (Planification requise)"
		return
	world_renderer.preview_valid = b_check["ok"]
	world_renderer.preview_reason_fr = b_check["reason_fr"]
	if b_check["ok"]:
		var b_data := simulation.registry.get_building(_active_tool)
		if b_data != null:
			if bool(b_check.get("cant_afford", false)):
				var miss_d: Dictionary = b_check.get("missing_cost", {})
				world_renderer.preview_cost_fr = "Fondations — Manque : %s" % simulation.format_cost_fr(miss_d)
			else:
				world_renderer.preview_cost_fr = "Coût : %s" % simulation.format_cost_fr(simulation.building_cost(b_data.id))


func _update_player_interaction_highlight(cell: Vector2i) -> void:
	world_renderer.interaction_highlight_rect = Rect2()
	world_renderer.interaction_highlight_progress = 0.0
	if _active_tool != HudController.TOOL_SELECT or hud.is_pointer_over_ui(get_viewport().get_mouse_position()):
		return
	if player.can_interact_with_cell(cell):
		world_renderer.interaction_highlight_rect = player.get_interaction_rect(cell)
		if player.gather_cell == cell:
			world_renderer.interaction_highlight_progress = player.gather_progress


func _try_player_interaction() -> bool:
	if hud.is_transfer_popup_open():
		hud.close_building_transfer_popup()
		return true
	if not player.controls_enabled or hud.is_research_open() or hud.is_help_open() or hud.is_delete_confirm_open():
		return false
	var mouse_cell := _get_mouse_grid_cell()
	var target_cell := PlayerController.INVALID_CELL
	if player.can_interact_with_cell(mouse_cell):
		target_cell = mouse_cell
	else:
		target_cell = _find_nearest_interactable_cell()
	if target_cell == PlayerController.INVALID_CELL:
		return false

	# If interacting with an operational building, open the selective Transfer Popup when appropriate!
	var has_salvage := not simulation.get_salvage_pile_at_cell(target_cell).is_empty()
	var has_poi := simulation.exploration_pois != null and not simulation.exploration_pois.get_poi_at_cell(target_cell).is_empty()
	var has_gather := simulation.grid.get_gatherable_item(target_cell) != &""
	if not has_salvage and not has_poi and not has_gather:
		var b_id := simulation.grid.get_building_id_at(target_cell)
		if b_id != -1 and simulation.buildings.has(b_id):
			var b: BuildingInstance = simulation.buildings[b_id]
			if not b.is_under_construction:
				var withdrawable := player.get_withdrawable_items_from_building(b)
				if b.data.category == BuildingData.Category.STORAGE:
					hud.open_building_transfer_popup(b.id, player.pocket_inventory, player.pocket_capacity)
					return true
				elif not withdrawable.is_empty():
					# For workshops/extractors: deposit matching inputs immediately if carrying any; else open picker!
					if player.deposit_all_matching_to_building(b.id) > 0:
						return true
					hud.open_building_transfer_popup(b.id, player.pocket_inventory, player.pocket_capacity)
					return true

	return player.interact_with_cell(target_cell)


func _on_transfer_withdraw_requested(building_id: int, item_id: StringName, qty: int) -> void:
	if player.withdraw_item_from_building(building_id, item_id, qty) > 0:
		UiAudio.play(&"click")
	hud.refresh_building_transfer_popup(player.pocket_inventory, player.pocket_capacity)


func _on_transfer_deposit_requested(building_id: int, item_id: StringName, qty: int) -> void:
	if player.deposit_item_to_building(building_id, item_id, qty) > 0:
		UiAudio.play(&"click")
	hud.refresh_building_transfer_popup(player.pocket_inventory, player.pocket_capacity)


func _on_transfer_deposit_all_requested(building_id: int) -> void:
	if player.deposit_all_matching_to_building(building_id) > 0:
		UiAudio.play(&"click")
	hud.refresh_building_transfer_popup(player.pocket_inventory, player.pocket_capacity)


func _find_nearest_interactable_cell() -> Vector2i:
	var center_cell := simulation.grid.world_to_cell(player.global_position)
	var cell_radius := int(ceil(player.interaction_radius / float(WorldGrid.TILE_SIZE))) + 1
	var closest_cell := PlayerController.INVALID_CELL
	var closest_distance := INF
	for y in range(center_cell.y - cell_radius, center_cell.y + cell_radius + 1):
		for x in range(center_cell.x - cell_radius, center_cell.x + cell_radius + 1):
			var cell := Vector2i(x, y)
			if not player.can_interact_with_cell(cell):
				continue
			var rect := player.get_interaction_rect(cell)
			var distance := player.get_closest_point_on_rect(rect, player.global_position).distance_squared_to(player.global_position)
			if distance < closest_distance:
				closest_distance = distance
				closest_cell = cell
	return closest_cell


func _on_player_inventory_changed(inventory: Dictionary, capacity: int) -> void:
	has_unsaved_changes = true
	hud.update_player_inventory(inventory, capacity)
	hud.refresh_economy_and_locks()


func _on_player_feedback(message_fr: String) -> void:
	hud.show_toast(message_fr, 2.0)

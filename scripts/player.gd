class_name PlayerController
extends CharacterBody2D

signal pocket_inventory_changed(inventory: Dictionary, capacity: int)
signal feedback_fr(message_fr: String)
signal gathered(item: StringName)
signal gathering_cancelled

const INVALID_CELL := Vector2i(-1, -1)
const PLAYER_RADIUS: float = 10.0
const BUILDING_COLLISION_INSET: float = 13.0 # 13+13 = 26px gap between adjacent buildings (> 20px player diameter)
const MONUMENT_COLLISION_INSET: float = 13.0
const WALL_COLLISION_INSET: float = 0.0 # Solid continuous barrier between adjacent wall segments
const DECOR_COLLISION_INSET: float = 16.0
const CORNER_SLIDE_MAX_PX: float = 22.0
const PASSABLE_DECOR_KINDS: Array[StringName] = [&"scrub", &"bones", &"ruins"]
const PLAYER_WALK_SHEET_PATH: String = "res://assets/sprites/player/player_walk_sheet.png"
const PLAYER_MINE_SHEET_PATH: String = "res://assets/sprites/player/player_mine_sheet.png"
const ANIMATION_DIRECTIONS: Array[String] = [
	"down", "left", "right", "up", "down_left", "up_left", "up_right", "down_right"
]
const FACING_SECTORS := [
	"right", "down_right", "down", "down_left", "left", "up_left", "up", "up_right"
]
const ANIMATION_FPS: float = 9.0
const MINE_ANIMATION_FPS: float = 10.0
const ANIMATION_FRAME_SIZE := Vector2i(128, 128)
const DEPOSIT_COLLISION_INSET: float = 8.0
const POI_COLLISION_HALF_EXTENT: float = 36.0
const BANDIT_CAMP_COLLISION_HALF_EXTENT: float = 51.0

@export var movement_speed: float = 210.0
@export_range(1.0, 2.0, 0.05) var sprint_multiplier: float = 1.6
@export_range(1.0, 2.0, 0.05) var sprint_animation_multiplier: float = 1.2
@export var interaction_radius: float = 96.0
@export var build_radius: float = 320.0
@export var pocket_capacity: int = 30
@export var gather_duration: float = 0.6

var simulation: SimulationEngine = null
var pocket_inventory: Dictionary = {} # StringName -> int
var controls_enabled: bool = true
var gather_cell: Vector2i = INVALID_CELL
var gather_progress: float = 0.0

var _gather_elapsed: float = 0.0
var _interaction_cooldown: float = 0.0
var _facing_direction: String = "down"


func _ready() -> void:
	_setup_player_animations()
	_update_player_animation(false)


func bind_simulation(p_simulation: SimulationEngine) -> void:
	simulation = p_simulation


func spawn_near(preferred_world_position: Vector2) -> void:
	if simulation == null:
		global_position = preferred_world_position
		return

	var grid := simulation.grid
	var base_cell := grid.world_to_cell(preferred_world_position)
	for ring in range(9):
		var best_position := Vector2.ZERO
		var best_distance := INF
		for y in range(base_cell.y - ring, base_cell.y + ring + 1):
			for x in range(base_cell.x - ring, base_cell.x + ring + 1):
				if absi(x - base_cell.x) + absi(y - base_cell.y) != ring:
					continue
				var cell := Vector2i(x, y)
				if not grid.is_in_bounds(cell):
					continue
				var candidate := grid.cell_to_world_center(cell)
				if _is_position_blocked(candidate):
					continue
				var distance := candidate.distance_squared_to(preferred_world_position)
				if distance < best_distance:
					best_distance = distance
					best_position = candidate
		if best_distance < INF:
			global_position = best_position
			ensure_not_overlapping_building()
			return

	global_position = preferred_world_position
	ensure_not_overlapping_building()


func ensure_not_overlapping_building() -> bool:
	if simulation == null or not _is_overlapping_building(global_position):
		return false

	var bounds := simulation.grid.playable_bounds
	var nearest_position := Vector2.ZERO
	var nearest_distance := INF
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var candidate := simulation.grid.cell_to_world_center(Vector2i(x, y))
			if _is_position_blocked(candidate):
				continue
			var distance := candidate.distance_squared_to(global_position)
			if distance < nearest_distance:
				nearest_position = candidate
				nearest_distance = distance

	if nearest_distance == INF:
		push_error("Player overlaps a building and no walkable tile is available.")
		return false

	global_position = nearest_position
	velocity = Vector2.ZERO
	_cancel_gathering()
	return true


func _get_building_collision_rect(building: BuildingInstance) -> Rect2:
	var r := building.get_world_rect()
	var inset := BUILDING_COLLISION_INSET
	if building.data.id == DataRegistry.BUILDING_FORTIFIED_WALL or building.data.id == DataRegistry.BUILDING_FLOOD_DIKE:
		inset = WALL_COLLISION_INSET
	elif building.data.category == BuildingData.Category.MONUMENT:
		inset = MONUMENT_COLLISION_INSET
	var max_inset := minf(r.size.x, r.size.y) * 0.35
	return r.grow(-minf(inset, max_inset))


func _is_overlapping_building(world_position: Vector2) -> bool:
	if simulation == null:
		return false
	var radius := _get_player_collision_radius()
	for building_value in simulation.buildings.values():
		var building: BuildingInstance = building_value
		if building.is_under_construction:
			continue
		if _does_circle_overlap_rect(world_position, radius, _get_building_collision_rect(building)):
			return true
	return false


func reset_for_world_change(preferred_world_position: Vector2) -> void:
	pocket_inventory.clear()
	gather_cell = INVALID_CELL
	gather_progress = 0.0
	_gather_elapsed = 0.0
	_interaction_cooldown = 0.0
	pocket_inventory_changed.emit(pocket_inventory.duplicate(), pocket_capacity)
	spawn_near(preferred_world_position)


func set_controls_enabled(enabled: bool) -> void:
	controls_enabled = enabled
	if not enabled:
		velocity = Vector2.ZERO


func _physics_process(delta: float) -> void:
	if simulation == null or not controls_enabled:
		velocity = Vector2.ZERO
		_update_player_animation(false)
		return

	var direction := _get_move_direction()
	if direction != Vector2.ZERO:
		_update_facing_direction(direction)
	var is_sprinting := direction != Vector2.ZERO and Input.is_key_pressed(KEY_SHIFT)
	var speed_multiplier := sprint_multiplier if is_sprinting else 1.0
	velocity = direction * movement_speed * speed_multiplier
	var motion := velocity * delta
	var previous_position := global_position
	_move_axis(Vector2(motion.x, 0.0))
	_move_axis(Vector2(0.0, motion.y))
	_update_player_animation(not global_position.is_equal_approx(previous_position), is_sprinting)


func _setup_player_animations() -> void:
	var sprite := get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
	if sprite == null:
		push_error("Player scene is missing its AnimatedSprite2D node.")
		return
	var walk_sheet: Texture2D = load(PLAYER_WALK_SHEET_PATH) as Texture2D if ResourceLoader.exists(PLAYER_WALK_SHEET_PATH) else null
	var mine_sheet: Texture2D = load(PLAYER_MINE_SHEET_PATH) as Texture2D if ResourceLoader.exists(PLAYER_MINE_SHEET_PATH) else null
	if walk_sheet == null:
		return

	var frames := SpriteFrames.new()
	frames.clear_all()
	for row in range(ANIMATION_DIRECTIONS.size()):
		var direction := ANIMATION_DIRECTIONS[row]
		var idle_animation := StringName("idle_" + direction)
		frames.add_animation(idle_animation)
		frames.set_animation_speed(idle_animation, ANIMATION_FPS)
		frames.set_animation_loop(idle_animation, false)
		frames.add_frame(idle_animation, _get_sheet_frame(0, row, walk_sheet))

		var walk_animation := StringName("walk_" + direction)
		frames.add_animation(walk_animation)
		frames.set_animation_speed(walk_animation, ANIMATION_FPS)
		frames.set_animation_loop(walk_animation, true)
		for column in range(4):
			frames.add_frame(walk_animation, _get_sheet_frame(column, row, walk_sheet))

		if mine_sheet != null:
			var mine_animation := StringName("mine_" + direction)
			frames.add_animation(mine_animation)
			frames.set_animation_speed(mine_animation, MINE_ANIMATION_FPS)
			frames.set_animation_loop(mine_animation, true)
			for column in range(4):
				frames.add_frame(mine_animation, _get_sheet_frame(column, row, mine_sheet))

	sprite.sprite_frames = frames


func _get_sheet_frame(column: int, row: int, sheet: Texture2D) -> AtlasTexture:
	var frame := AtlasTexture.new()
	frame.atlas = sheet
	frame.region = Rect2(
		Vector2(column * ANIMATION_FRAME_SIZE.x, row * ANIMATION_FRAME_SIZE.y),
		Vector2(ANIMATION_FRAME_SIZE)
	)
	return frame


func _update_facing_direction(direction: Vector2) -> void:
	if direction.is_zero_approx():
		return
	var sector := roundi(direction.angle() / (TAU / FACING_SECTORS.size()))
	_facing_direction = FACING_SECTORS[posmod(sector, FACING_SECTORS.size())]


func _update_player_animation(is_moving: bool, is_sprinting: bool = false) -> void:
	var sprite := get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
	if sprite == null or sprite.sprite_frames == null:
		return

	if not is_moving and gather_cell != INVALID_CELL:
		if simulation != null:
			var to_target := simulation.grid.cell_to_world_center(gather_cell) - global_position
			if to_target.length_squared() > 0.01:
				_update_facing_direction(to_target)
		sprite.speed_scale = 1.0
		var mine_anim := StringName("mine_" + _facing_direction)
		if sprite.animation != mine_anim or not sprite.is_playing():
			sprite.play(mine_anim)
		return

	sprite.speed_scale = sprint_animation_multiplier if is_moving and is_sprinting else 1.0
	var animation_name := StringName(("walk_" if is_moving else "idle_") + _facing_direction)
	if is_moving:
		if sprite.animation != animation_name or not sprite.is_playing():
			var keep_stride := sprite.is_playing() and String(sprite.animation).begins_with("walk_")
			var step := sprite.frame
			var progress := sprite.frame_progress
			sprite.play(animation_name)
			if keep_stride:
				sprite.set_frame_and_progress(step, progress)
		return

	if sprite.animation != animation_name or sprite.is_playing():
		sprite.stop()
		sprite.animation = animation_name
		sprite.frame = 0


func _process(delta: float) -> void:
	if not controls_enabled:
		return

	_interaction_cooldown = maxf(0.0, _interaction_cooldown - delta)
	if gather_cell == INVALID_CELL:
		return
	if not is_cell_in_interaction_range(gather_cell):
		_cancel_gathering()
		return

	_gather_elapsed += delta
	gather_progress = clampf(_gather_elapsed / maxf(gather_duration, 0.01), 0.0, 1.0)
	queue_redraw()
	if gather_progress >= 1.0:
		_finish_gathering()


func _get_move_direction() -> Vector2:
	var direction := Vector2.ZERO
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null:
		if sm.is_action_key_pressed(&"move_up"):
			direction.y -= 1.0
		if sm.is_action_key_pressed(&"move_down"):
			direction.y += 1.0
		if sm.is_action_key_pressed(&"move_left"):
			direction.x -= 1.0
		if sm.is_action_key_pressed(&"move_right"):
			direction.x += 1.0
	else:
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_Z) or Input.is_key_pressed(KEY_UP):
			direction.y -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			direction.y += 1.0
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_Q) or Input.is_key_pressed(KEY_LEFT):
			direction.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			direction.x += 1.0
	return direction.normalized() if direction.length_squared() > 0.0 else Vector2.ZERO


func _move_axis(axis_motion: Vector2) -> void:
	if axis_motion.is_zero_approx():
		return
	var step_count := maxi(1, int(ceil(axis_motion.length() / 4.0)))
	var step := axis_motion / float(step_count)
	var perp := Vector2(0.0, 1.0) if absf(axis_motion.x) > 0.0 else Vector2(1.0, 0.0)
	for _i in range(step_count):
		var candidate := global_position + step
		if not _is_position_blocked(candidate):
			global_position = candidate
			continue
		# Smooth Corner Sliding: if slightly off-center from an alley/gap, nudge perpendicular toward the opening!
		var slide_dir := _find_corner_slide_direction(candidate, perp)
		if slide_dir != 0.0:
			var slide_cand := global_position + perp * (slide_dir * step.length())
			if not _is_position_blocked(slide_cand):
				global_position = slide_cand
				continue
		break


func _find_corner_slide_direction(blocked_candidate: Vector2, perp: Vector2) -> float:
	var probes: Array[float] = [6.0, 12.0, 18.0, CORNER_SLIDE_MAX_PX]
	for dist in probes:
		var pos_free := not _is_position_blocked(blocked_candidate + perp * dist)
		var neg_free := not _is_position_blocked(blocked_candidate - perp * dist)
		if pos_free and not neg_free:
			return 1.0
		if neg_free and not pos_free:
			return -1.0
	return 0.0


func _is_position_blocked(world_position: Vector2) -> bool:
	if simulation == null:
		return false
	var player_radius := _get_player_collision_radius()
	var bounds := simulation.grid.get_world_pixel_rect()
	if world_position.x - player_radius < bounds.position.x or world_position.x + player_radius > bounds.end.x:
		return true
	if world_position.y - player_radius < bounds.position.y or world_position.y + player_radius > bounds.end.y:
		return true

	var tile_size := float(WorldGrid.TILE_SIZE)
	var center_cell := simulation.grid.world_to_cell(world_position)
	var checked_buildings: Dictionary = {}
	for y in range(center_cell.y - 1, center_cell.y + 2):
		for x in range(center_cell.x - 1, center_cell.x + 2):
			var cell := Vector2i(x, y)
			if not simulation.grid.is_in_bounds(cell):
				continue
			if simulation.grid.is_water(cell) or simulation.grid.is_rock(cell):
				var water_rect := Rect2(simulation.grid.cell_to_world_origin(cell), Vector2.ONE * tile_size)
				if _does_circle_overlap_rect(world_position, player_radius, water_rect):
					return true
				continue
			if simulation.grid.has_building(cell):
				var bid := simulation.grid.get_building_id_at(cell)
				if not checked_buildings.has(bid):
					checked_buildings[bid] = true
					var b: BuildingInstance = simulation.buildings.get(bid, null)
					if b != null and not b.is_under_construction:
						if _does_circle_overlap_rect(world_position, player_radius, _get_building_collision_rect(b)):
							return true
				continue
			if simulation.grid.get_deposit(cell) != &"":
				var dep_rect := Rect2(simulation.grid.cell_to_world_origin(cell), Vector2.ONE * tile_size).grow(-DEPOSIT_COLLISION_INSET)
				if _does_circle_overlap_rect(world_position, player_radius, dep_rect):
					return true
				continue
			if simulation.grid.is_blocking_decor(cell):
				var kind := simulation.grid.get_decor_kind(cell)
				if not PASSABLE_DECOR_KINDS.has(kind):
					var decor_rect := Rect2(simulation.grid.cell_to_world_origin(cell), Vector2.ONE * tile_size).grow(-DECOR_COLLISION_INSET)
					if _does_circle_overlap_rect(world_position, player_radius, decor_rect):
						return true
	if simulation.exploration_pois != null:
		for pid in simulation.exploration_pois.pois:
			var poi: Dictionary = simulation.exploration_pois.pois[pid]
			var wp: Vector2 = poi["world_pos"]
			if absf(world_position.x - wp.x) > POI_COLLISION_HALF_EXTENT + player_radius + 4.0:
				continue
			if absf(world_position.y - wp.y) > POI_COLLISION_HALF_EXTENT + player_radius + 4.0:
				continue
			var poi_rect := Rect2(wp - Vector2.ONE * POI_COLLISION_HALF_EXTENT, Vector2.ONE * (POI_COLLISION_HALF_EXTENT * 2.0))
			if _does_circle_overlap_rect(world_position, player_radius, poi_rect):
				return true
	if simulation.threats != null:
		for cid in simulation.threats.bandit_camps:
			var camp: Dictionary = simulation.threats.bandit_camps[cid]
			if bool(camp.get("neutralized", false)):
				continue
			var wp: Vector2 = camp["world_pos"]
			if absf(world_position.x - wp.x) > BANDIT_CAMP_COLLISION_HALF_EXTENT + player_radius + 4.0:
				continue
			if absf(world_position.y - wp.y) > BANDIT_CAMP_COLLISION_HALF_EXTENT + player_radius + 4.0:
				continue
			var camp_rect := Rect2(wp - Vector2.ONE * BANDIT_CAMP_COLLISION_HALF_EXTENT, Vector2.ONE * (BANDIT_CAMP_COLLISION_HALF_EXTENT * 2.0))
			if _does_circle_overlap_rect(world_position, player_radius, camp_rect):
				return true
	return false


func _get_player_collision_radius() -> float:
	var collision_shape := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if collision_shape == null or not collision_shape.shape is CircleShape2D:
		return PLAYER_RADIUS
	var circle_shape := collision_shape.shape as CircleShape2D
	var shape_scale := collision_shape.global_scale
	return circle_shape.radius * maxf(absf(shape_scale.x), absf(shape_scale.y))


func _does_circle_overlap_rect(circle_center: Vector2, radius: float, rect: Rect2) -> bool:
	return get_closest_point_on_rect(rect, circle_center).distance_squared_to(circle_center) <= radius * radius


func is_gatherable_cell(_cell: Vector2i) -> bool:
	# Horizon Anno: raw deposits and Nile water are harvested by extraction buildings, never by hand.
	return false


func is_interactable_cell(cell: Vector2i) -> bool:
	if simulation == null or not simulation.grid.is_in_bounds(cell):
		return false
	if not simulation.get_salvage_pile_at_cell(cell).is_empty():
		return true
	if simulation.exploration_pois != null and not simulation.exploration_pois.get_poi_at_cell(cell).is_empty():
		return true
	return is_gatherable_cell(cell) or simulation.grid.get_building_id_at(cell) != -1


func is_cell_in_interaction_range(cell: Vector2i) -> bool:
	if not is_interactable_cell(cell):
		return false
	var target_rect := get_interaction_rect(cell)
	return get_closest_point_on_rect(target_rect, global_position).distance_to(global_position) <= interaction_radius


func get_interaction_rect(cell: Vector2i) -> Rect2:
	var building_id := simulation.grid.get_building_id_at(cell)
	if building_id != -1 and simulation.buildings.has(building_id):
		var building: BuildingInstance = simulation.buildings[building_id]
		return building.get_world_rect()
	var tile_size := float(WorldGrid.TILE_SIZE)
	return Rect2(simulation.grid.cell_to_world_origin(cell), Vector2.ONE * tile_size)


func get_closest_point_on_rect(rect: Rect2, point: Vector2) -> Vector2:
	return Vector2(
		clampf(point.x, rect.position.x, rect.end.x),
		clampf(point.y, rect.position.y, rect.end.y)
	)


func _get_building_footprint_rect(origin: Vector2i, data: BuildingData) -> Rect2:
	var tile_size := float(WorldGrid.TILE_SIZE)
	return Rect2(Vector2(origin) * tile_size, Vector2(data.footprint) * tile_size)


func is_building_placement_overlapping_player(origin: Vector2i, data: BuildingData) -> bool:
	if simulation == null or data == null:
		return false
	return _does_circle_overlap_rect(global_position, _get_player_collision_radius(), _get_building_footprint_rect(origin, data))


func is_building_placement_in_reach(origin: Vector2i, data: BuildingData) -> bool:
	if simulation == null or data == null:
		return false
	var rect := _get_building_footprint_rect(origin, data)
	return get_closest_point_on_rect(rect, global_position).distance_to(global_position) <= build_radius


func can_interact_with_cell(cell: Vector2i) -> bool:
	return is_interactable_cell(cell) and is_cell_in_interaction_range(cell)


func add_item(item_id: StringName, amount: int) -> int:
	if simulation == null or amount <= 0 or simulation.registry.get_item(item_id) == null:
		return 0
	var added := mini(amount, maxi(0, pocket_capacity - get_total_count()))
	if added > 0:
		pocket_inventory[item_id] = int(pocket_inventory.get(item_id, 0)) + added
	return added


func notify_pocket_changed() -> void:
	pocket_inventory_changed.emit(pocket_inventory.duplicate(), pocket_capacity)


func get_item_count(item_id: StringName) -> int:
	return int(pocket_inventory.get(item_id, 0))


func remove_item(item_id: StringName, amount: int) -> int:
	if amount <= 0:
		return 0
	var removed := mini(amount, int(pocket_inventory.get(item_id, 0)))
	if removed <= 0:
		return 0
	var remaining := int(pocket_inventory.get(item_id, 0)) - removed
	if remaining <= 0:
		pocket_inventory.erase(item_id)
	else:
		pocket_inventory[item_id] = remaining
	return removed


func consume_item_and_notify(item_id: StringName, amount: int) -> int:
	var removed := remove_item(item_id, amount)
	if removed > 0:
		pocket_inventory_changed.emit(pocket_inventory.duplicate(), pocket_capacity)
	return removed


func get_total_count() -> int:
	var total := 0
	for amount in pocket_inventory.values():
		total += int(amount)
	return total


func can_add(item_id: StringName, amount: int) -> bool:
	if simulation == null or amount <= 0 or simulation.registry.get_item(item_id) == null:
		return false
	return get_total_count() + amount <= pocket_capacity


func try_continue_gathering_at_cell(_cell: Vector2i) -> bool:
	return false


func interact_with_cell(cell: Vector2i) -> bool:
	if not controls_enabled or _interaction_cooldown > 0.0 or not can_interact_with_cell(cell):
		return false

	# 1. Pick up physical salvage pile if present on this tile!
	var salvage := simulation.get_salvage_pile_at_cell(cell)
	if not salvage.is_empty():
		return _pickup_salvage_pile(salvage)

	# 1b. Excavate discovered Exploration POI if present on this tile!
	if simulation.exploration_pois != null:
		var poi := simulation.exploration_pois.get_poi_at_cell(cell)
		if not poi.is_empty():
			var res := simulation.exploration_pois.excavate_poi(simulation, int(poi["id"]), self)
			if not bool(res.get("ok", false)):
				UiAudio.play(&"denied")
			_interaction_cooldown = 0.25
			feedback_fr.emit(str(res.get("message_fr", "")))
			return true

	# 2. Interact with an operational building (transfer popup / manual delivery).
	var building_id := simulation.grid.get_building_id_at(cell)
	if building_id == -1 or not simulation.buildings.has(building_id):
		return false
	return _interact_with_building(simulation.buildings[building_id])


func _pickup_salvage_pile(pile: Dictionary) -> bool:
	var free_space := maxi(0, pocket_capacity - get_total_count())
	if free_space <= 0:
		feedback_fr.emit("Inventaire plein.")
		return true
	var pile_id := int(pile.get("id", -1))
	var items: Dictionary = pile.get("items", {})
	var picked: PackedStringArray = []
	var total_taken := 0
	for key in items.keys().duplicate():
		if free_space <= 0:
			break
		var iid := StringName(key)
		var avail := int(items.get(iid, 0))
		var want := mini(avail, free_space)
		if want <= 0:
			continue
		var taken := simulation.take_from_salvage_pile(pile_id, iid, want)
		if taken > 0:
			var added := add_item(iid, taken)
			if added > 0:
				free_space -= added
				total_taken += added
				picked.append("+%d %s" % [added, simulation.registry.get_item_display_name_for_qty(iid, added)])
	if total_taken <= 0:
		return false
	pocket_inventory_changed.emit(pocket_inventory.duplicate(), pocket_capacity)
	_interaction_cooldown = 0.2
	feedback_fr.emit("Récupéré : " + " · ".join(picked) + ".")
	return true


func get_withdrawable_items_from_building(building: BuildingInstance) -> Dictionary:
	var out: Dictionary = {}
	if building == null or building.is_under_construction:
		return out
	if building.data.category == BuildingData.Category.STORAGE:
		for iid in building.get_stored_item_ids():
			var qty := building.get_stored_count(iid)
			if qty > 0:
				out[iid] = qty
	else:
		for k in building.output_storage:
			var iid := StringName(k)
			var qty := building.get_output_count(iid)
			if qty > 0:
				out[iid] = qty
	return out


func withdraw_item_from_building(building_id: int, item_id: StringName, requested_qty: int) -> int:
	if simulation == null or requested_qty <= 0 or item_id == &"" or not simulation.buildings.has(building_id):
		return 0
	var free_space := maxi(0, pocket_capacity - get_total_count())
	if free_space <= 0:
		feedback_fr.emit("Inventaire plein.")
		return 0
	var to_take := mini(requested_qty, free_space)
	var taken := simulation.take_manual_item_from_building(building_id, item_id, to_take)
	if taken <= 0:
		return 0
	var added := add_item(item_id, taken)
	if added > 0:
		pocket_inventory_changed.emit(pocket_inventory.duplicate(), pocket_capacity)
		_interaction_cooldown = 0.15
		feedback_fr.emit("+%d %s." % [added, simulation.registry.get_item_display_name_for_qty(item_id, added)])
	return added


func deposit_item_to_building(building_id: int, item_id: StringName, requested_qty: int) -> int:
	if simulation == null or requested_qty <= 0 or item_id == &"" or not simulation.buildings.has(building_id):
		return 0
	var have := int(pocket_inventory.get(item_id, 0))
	var to_give := mini(requested_qty, have)
	if to_give <= 0:
		return 0
	var accepted := simulation.transfer_manual_item_to_building(building_id, item_id, to_give)
	if accepted <= 0:
		return 0
	var removed := remove_item(item_id, accepted)
	if removed > 0:
		pocket_inventory_changed.emit(pocket_inventory.duplicate(), pocket_capacity)
		_interaction_cooldown = 0.15
		feedback_fr.emit("Déposé : %d %s." % [removed, simulation.registry.get_item_display_name_for_qty(item_id, removed)])
	return removed


func deposit_all_matching_to_building(building_id: int) -> int:
	if simulation == null or not simulation.buildings.has(building_id):
		return 0
	var deposited := 0
	var deposited_items: PackedStringArray = []
	for key in pocket_inventory.keys().duplicate():
		var item_id := StringName(key)
		var amount := int(pocket_inventory.get(item_id, 0))
		if amount <= 0:
			continue
		var accepted := simulation.transfer_manual_item_to_building(building_id, item_id, amount)
		if accepted <= 0:
			continue
		var removed := remove_item(item_id, accepted)
		if removed <= 0:
			continue
		deposited += removed
		deposited_items.append("+%d %s" % [removed, simulation.registry.get_item_display_name_for_qty(item_id, removed)])
	if deposited > 0:
		pocket_inventory_changed.emit(pocket_inventory.duplicate(), pocket_capacity)
		_interaction_cooldown = 0.2
		feedback_fr.emit(" · ".join(deposited_items) + ".")
	return deposited


func _interact_with_building(building: BuildingInstance) -> bool:
	var deposited := 0
	var deposited_items: PackedStringArray = []
	for key in pocket_inventory.keys().duplicate():
		var item_id := StringName(key)
		var amount := int(pocket_inventory.get(item_id, 0))
		if amount <= 0:
			continue
		var accepted := simulation.transfer_manual_item_to_building(building.id, item_id, amount)
		if accepted <= 0:
			continue
		var removed := remove_item(item_id, accepted)
		if removed <= 0:
			continue
		deposited += removed
		deposited_items.append("+%d %s" % [removed, simulation.registry.get_item_display_name_for_qty(item_id, removed)])
	if deposited > 0:
		pocket_inventory_changed.emit(pocket_inventory.duplicate(), pocket_capacity)
		_interaction_cooldown = 0.2
		feedback_fr.emit(" · ".join(deposited_items) + ".")
		return true

	var picked_up := 0
	var free_space := maxi(0, pocket_capacity - get_total_count())
	if free_space <= 0:
		feedback_fr.emit("Inventaire plein.")
		return true

	var picked_up_items: PackedStringArray = []
	for item_id in building.data.get_output_item_ids():
		if free_space <= 0:
			break
		var amount := mini(building.get_output_count(item_id), free_space)
		if amount <= 0 or not can_add(item_id, amount):
			continue
		var taken := simulation.take_manual_item_from_building(building.id, item_id, amount)
		if taken > 0:
			var added := add_item(item_id, taken)
			if added <= 0:
				continue
			picked_up += added
			free_space -= added
			picked_up_items.append("+%d %s" % [added, simulation.registry.get_item_display_name_for_qty(item_id, added)])

	if building.data.category == BuildingData.Category.STORAGE and free_space > 0:
		for item_id in building.get_stored_item_ids():
			if free_space <= 0:
				break
			var amount := mini(building.get_stored_count(item_id), free_space)
			if amount <= 0 or not can_add(item_id, amount):
				continue
			var taken := simulation.take_manual_item_from_building(building.id, item_id, amount)
			if taken > 0:
				var added := add_item(item_id, taken)
				if added <= 0:
					continue
				picked_up += added
				free_space -= added
				picked_up_items.append("+%d %s" % [added, simulation.registry.get_item_display_name_for_qty(item_id, added)])

	if picked_up <= 0:
		if building.data.id == DataRegistry.BUILDING_RIVER_PORT and not building.is_under_construction:
			var cross := simulation.cross_nile_from_port(building.id)
			if bool(cross.get("ok", false)):
				global_position = cross["world_pos"]
				_interaction_cooldown = 0.45
				feedback_fr.emit("Traversée du Nil vers la %s !" % str(cross.get("bank_name_fr", "rive opposée")))
				return true
		return false
	pocket_inventory_changed.emit(pocket_inventory.duplicate(), pocket_capacity)
	_interaction_cooldown = 0.2
	feedback_fr.emit(" · ".join(picked_up_items) + ".")
	return true


func _finish_gathering() -> void:
	var target_item_id := simulation.grid.get_gatherable_item(gather_cell)
	if target_item_id != &"" and not can_add(target_item_id, 1):
		_cancel_gathering()
		feedback_fr.emit("Inventaire plein.")
		return
	var item_id := simulation.gather_deposit_tile(gather_cell)
	gather_cell = INVALID_CELL
	gather_progress = 0.0
	_gather_elapsed = 0.0
	queue_redraw()
	if item_id == &"":
		feedback_fr.emit("Ce gisement est épuisé.")
		return
	var added := add_item(item_id, 1)
	if added <= 0:
		feedback_fr.emit("Inventaire plein.")
		return
	gathered.emit(item_id)
	pocket_inventory_changed.emit(pocket_inventory.duplicate(), pocket_capacity)
	_interaction_cooldown = 0.2
	var item_name := simulation.registry.get_item_display_name_for_qty(item_id, 1)
	feedback_fr.emit("Récolte : %s." % item_name)


func _cancel_gathering() -> void:
	if gather_progress > 0.0:
		gathering_cancelled.emit()
	gather_cell = INVALID_CELL
	gather_progress = 0.0
	_gather_elapsed = 0.0
	queue_redraw()


func _draw() -> void:
	draw_arc(Vector2(0.0, 8.0), 11.0, 0.0, TAU, 24, Color(0.83, 0.68, 0.39, 0.8), 1.5)
	if gather_cell == INVALID_CELL:
		return
	var bar_rect := Rect2(-16.0, -31.0, 32.0, 5.0)
	draw_rect(bar_rect, Color(0.18, 0.12, 0.08, 0.9))
	draw_rect(Rect2(bar_rect.position, Vector2(bar_rect.size.x * gather_progress, bar_rect.size.y)), Color(0.93, 0.70, 0.28))

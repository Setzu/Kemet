class_name SimulationEngine
extends RefCounted

signal map_changed()
signal building_placed(building: BuildingInstance)
signal building_constructed(building: BuildingInstance)
signal building_upgraded(building: BuildingInstance)
signal building_relocated(building: BuildingInstance, old_center: Vector2)
signal building_removed(building_id: int, world_center: Vector2)
signal road_changed(cell: Vector2i, placed: bool)
signal monument_progress_changed(snapshot: Dictionary)
signal monument_tier_reached(tier: int, tier_name_fr: String, world_center: Vector2)
signal monument_upgraded(new_building: BuildingInstance)
signal victory_achieved(summary: Dictionary)
signal sector_discovered(sector: Vector2i, sector_name_fr: String, found_deposits: Array[StringName])
signal decor_cleared(cell: Vector2i, kind: StringName, world_pos: Vector2)
signal deposit_tile_depleted(cell: Vector2i, item_id: StringName, world_pos: Vector2)
signal resource_delivered(item_id: StringName, world_pos: Vector2, target_category: int)
signal economy_changed()
signal kingdom_focus_changed()
signal tech_unlocked(tech_id: StringName, tech_name_fr: String)
signal threat_alert(title_fr: String, world_pos: Vector2)
signal bandit_raid_alert(title_fr: String, world_pos: Vector2)
signal poi_discovered(poi_id: int, world_pos: Vector2)
signal poi_excavated(poi_id: int, world_pos: Vector2)
signal nile_crossed(world_pos: Vector2, dest_bank: int)
signal boat_launched(world_pos: Vector2)
signal research_started(tech_id: StringName)
signal research_pause_changed(paused: bool)
signal edict_offered(edict: Dictionary)
signal achievement_unlocked(aid: StringName, title_fr: String, desc_fr: String)

const SimulationIndexScript := preload("res://scripts/core/systems/simulation_index.gd")
const LogisticsConfigScript := preload("res://scripts/core/systems/logistics_config.gd")
const LogisticsRouteScript := preload("res://scripts/core/systems/logistics_route.gd")
const StatisticsTrackerScript := preload("res://scripts/core/systems/statistics_tracker.gd")
const DiagnosticsAnalyzerScript := preload("res://scripts/core/systems/diagnostics_analyzer.gd")
const TerrainPathfinderScript := preload("res://scripts/core/systems/terrain_pathfinder.gd")
const ProsperitySystemScript := preload("res://scripts/core/systems/prosperity_system.gd")
const ThreatDefenseSystemScript := preload("res://scripts/core/systems/threat_defense_system.gd")
const ExplorationPoiSystemScript := preload("res://scripts/core/systems/exploration_poi_system.gd")
const RoyalCommissionSystemScript := preload("res://scripts/core/systems/royal_commission_system.gd")
const EnvironmentSystemScript := preload("res://scripts/core/systems/environment_system.gd")
const RiverLogisticsSystemScript := preload("res://scripts/core/systems/river_logistics_system.gd")
const KingdomFocus := preload("res://scripts/core/systems/kingdom_focus.gd")
const TradeSystemScript := preload("res://scripts/core/systems/trade_system.gd")
const RegionalDistrictSystemScript := preload("res://scripts/core/systems/regional_district_system.gd")
const GameModeConfigScript := preload("res://scripts/data/game_mode_config.gd")
const NotificationManagerScript := preload("res://scripts/core/systems/notification_manager.gd")
const IndustrialMilestoneSystemScript := preload("res://scripts/core/systems/industrial_milestone_system.gd")
const CitizenNeedsSystemScript := preload("res://scripts/core/systems/citizen_needs_system.gd")
const PharaohEdictSystemScript := preload("res://scripts/core/systems/pharaoh_edict_system.gd")
const AchievementSystemScript := preload("res://scripts/core/systems/achievement_system.gd")
const TutorialSystemScript := preload("res://scripts/core/systems/tutorial_system.gd")

const LANE_OFFSET_PX: float = 7.5
const SIM_TICK_DT: float = 0.05 # 20 Hz centralized fixed simulation tick
const DEFAULT_BOUNDS := Rect2i(0, 0, 70, 42)
const MAX_BUILDERS_PER_SITE: int = 2
const LOCAL_BUILD_RADIUS := 8 * WorldGrid.TILE_SIZE
const MIN_STARTER_BRICKS_RESERVE: int = 25
const STATUS_UPDATE_INTERVAL_TICKS: int = 5
enum DeliveryTier { SITE, PRODUCTION, COMMISSION, SERVICE, BUFFER, STORAGE }

var registry: DataRegistry
var balance: GameBalance
var world_gen_config: WorldGenConfig = WorldGenConfig.new()
var world_gen: WorldGenerator = null
var world_seed: int = 0
var sector_manager: SectorManager
var grid: WorldGrid
var road_network: RoadNetwork
var sim_index: SimulationIndexScript = SimulationIndexScript.new()
var stats: StatisticsTrackerScript = StatisticsTrackerScript.new()
var prosperity: ProsperitySystemScript = ProsperitySystemScript.new()
var threats: ThreatDefenseSystemScript = ThreatDefenseSystemScript.new()
var exploration_pois: ExplorationPoiSystemScript = ExplorationPoiSystemScript.new()
var commissions: RoyalCommissionSystemScript = RoyalCommissionSystemScript.new()
var environment: EnvironmentSystemScript = EnvironmentSystemScript.new()
var river_logistics: RiverLogisticsSystemScript = RiverLogisticsSystemScript.new()
var kingdom_focus := KingdomFocus.new()
var trade: TradeSystemScript = TradeSystemScript.new()
var regions: RegionalDistrictSystemScript = RegionalDistrictSystemScript.new()
var game_mode: GameModeConfigScript = GameModeConfigScript.new()
var notifications: NotificationManagerScript = NotificationManagerScript.new()
var milestones: IndustrialMilestoneSystemScript = IndustrialMilestoneSystemScript.new()
var citizen_needs: CitizenNeedsSystemScript = CitizenNeedsSystemScript.new()
var edicts: PharaohEdictSystemScript = PharaohEdictSystemScript.new()
var achievements: AchievementSystemScript = AchievementSystemScript.new()
var tutorial: TutorialSystemScript = TutorialSystemScript.new()
var buildings: Dictionary = {} # int -> BuildingInstance
var workers: Dictionary = {} # int -> WorkerAgent
var logistics_routes: Dictionary = {} # int -> LogisticsRoute
var _routes_by_origin: Dictionary = {} # int origin_id -> Array[int]
var _next_route_id: int = 1
var salvage_piles: Dictionary = {} # int pile_id -> { id, cell: Vector2i, world_pos: Vector2, items: Dictionary }
var _next_salvage_id: int = 1

# Global construction, tech progress & kingdom economy state.
var global_stock: Dictionary = {} # StringName -> int
var shared_warehouse_pool: Dictionary = {} # East Bank (starting homeland) Anno-style unified warehouse pool
var west_warehouse_pool: Dictionary = {} # West Bank (across the Nile) Anno-style unified warehouse pool
var shared_warehouse_capacity: int = 100 # Per-bank pool cap per item (scaled by tech & monuments)
var lifetime_produced: Dictionary = {} # StringName -> int
var legacy_monument_access: Array[StringName] = []
var unlocked_techs: Dictionary = {} # StringName -> bool
var tech_progress: Dictionary = {} # StringName -> Dictionary { StringName -> int }
var active_research_id: StringName = &""
var research_queue: Array[StringName] = []
var research_paused: bool = false
var ration_buff_timer: float = 0.0
var active_monument_id: StringName = DataRegistry.BUILDING_MASTABA
var victory_achieved_flag: bool = false
var sustainable_deposits: bool = true # Anno 1800 mode: mineral/resource deposits are durable (never vanish)

var persisted_monument_delivered: Dictionary = {} # StringName -> int
var persisted_monument_tier: int = 0
var sim_time: float = 0.0
const DAY_SECONDS := 240.0


func calendar_days() -> float:
	# The saved simulation clock starts at sunrise on day one.
	return sim_time / DAY_SECONDS + 0.25


func solar_altitude() -> float:
	return sin((fposmod(calendar_days(), 1.0) - 0.25) * TAU)


func night_strength() -> float:
	var hour := fposmod(calendar_days(), 1.0) * 24.0
	if hour >= 12.0:
		return smoothstep(22.0, 24.0, hour)
	return 1.0 - smoothstep(-0.38, 0.14, solar_altitude())


func clock_text() -> String:
	var minutes := floori(calendar_days() * 1440.0)
	return "Jour %d · %02d:%02d" % [1 + floori(minutes / 1440.0), floori(minutes / 60.0) % 24, minutes % 60]


var tick_count: int = 0

var _next_building_id: int = 1
var _next_worker_id: int = 1
var _network_dirty: bool = true
var _status_dirty: bool = true
# Next sending building within each player priority, independent of destination ranking.
var _sender_cursor := [0, 0, 0]
var _dispatch_backoff: Dictionary = {} # int building_id -> int next_tick
var _tick_accumulator: float = 0.0
var _player_controller: Object = null


func bind_player(p_player: Object) -> void:
	_player_controller = p_player


func _init(p_registry: DataRegistry = null) -> void:
	registry = p_registry if p_registry != null else DataRegistry.load_default()
	balance = registry.balance if registry.balance != null else GameBalance.new()
	sector_manager = SectorManager.new()
	grid = WorldGrid.new(sector_manager.get_map_bounds())
	grid.sector_manager = sector_manager
	road_network = RoadNetwork.new(grid)


func apply_game_mode(cfg_dict: Dictionary) -> void:
	if cfg_dict.is_empty():
		return
	game_mode.from_dict(cfg_dict)
	game_mode.apply_to_simulation(self, sim_time <= 0.1)
	prosperity.recompute(self, true)
	economy_changed.emit()


func setup_starting_map(seed_override: int = 0, map_profile: StringName = &"classic") -> void:
	buildings.clear()
	workers.clear()
	logistics_routes.clear()
	_routes_by_origin.clear()
	_next_route_id = 1
	salvage_piles.clear()
	_next_salvage_id = 1
	legacy_monument_access.clear()
	unlocked_techs.clear()
	tech_progress.clear()
	lifetime_produced.clear()
	active_research_id = &""
	research_queue.clear()
	research_paused = false
	victory_achieved_flag = false
	_next_building_id = 1
	_next_worker_id = 1
	sim_index.invalidate_all()
	stats.reset()
	prosperity.reset()
	threats.reset()
	exploration_pois.reset()
	commissions.reset()
	environment.reset()
	river_logistics.reset()
	_sender_cursor.fill(0)
	kingdom_focus.from_dict({})
	trade.reset()
	regions.reset()
	notifications.reset()
	milestones.reset()
	citizen_needs.reset()
	edicts.reset()
	achievements.reset(true)
	tutorial.reset(false)
	_status_dirty = true
	persisted_monument_delivered.clear()
	persisted_monument_tier = 0
	active_monument_id = DataRegistry.BUILDING_MASTABA
	ration_buff_timer = 0.0
	sim_time = 0.0
	tick_count = 0
	_tick_accumulator = 0.0

	# Abstract global_stock starts empty; starting supplies live physically in the starter royal warehouse!
	global_stock.clear()
	shared_warehouse_pool.clear()
	west_warehouse_pool.clear()
	shared_warehouse_capacity = 100
	_reset_monument_bonuses()

	if world_gen_config == null:
		world_gen_config = WorldGenConfig.new()
	world_gen_config.apply_map_profile(map_profile)
	world_gen = WorldGenerator.new(seed_override, world_gen_config)
	world_seed = world_gen.world_seed

	sector_manager = SectorManager.new(world_gen_config.chunk_size, world_gen_config.world_chunks)
	var map_bounds := world_gen_config.get_map_bounds()
	grid = WorldGrid.new(map_bounds)
	grid.sector_manager = sector_manager
	road_network.bind_grid(grid)

	# Lazily generate ONLY chunks around the starting area for instant startup!
	world_gen.ensure_chunks_in_radius(world_gen.spawn_cell, world_gen_config.starting_reveal_radius + 10.0, grid)

	# Permanently reveal the initial starting circle around spawn.
	sector_manager.starting_sectors = [sector_manager.cell_to_sector(world_gen.spawn_cell)]
	sector_manager.reveal_circle(world_gen.spawn_cell, world_gen_config.starting_reveal_radius)

	# Pre-placed physical Starter Warehouse holding the starting bricks.
	# Monuments (Mastaba -> Step Pyramid -> Great Pyramid) are freely placed by the player!
	_place_starting_depot()

	_mark_network_dirty()
	_refresh_road_network()
	prosperity.recompute(self, true)
	if threats.bandit_camps.is_empty():
		threats.generate_procedural_camps(self)
	if exploration_pois.pois.is_empty():
		exploration_pois.generate_procedural_pois(self)
	commissions.ensure_available_offers(self)
	commissions.sync_royal_depots(self)
	_emit_monument_snapshot()
	economy_changed.emit()
	map_changed.emit()


func _place_starting_depot() -> void:
	var wh_data := registry.get_building(DataRegistry.BUILDING_WAREHOUSE)
	if wh_data == null:
		return
	var base := world_gen.mastaba_origin
	var offsets: Array[Vector2i] = [
		Vector2i(1, 5), Vector2i(1, -4), Vector2i(5, 4), Vector2i(-5, 4),
		Vector2i(0, 5), Vector2i(0, -4), Vector2i(-3, 4), Vector2i(4, 4),
		Vector2i(1, 6), Vector2i(-4, 5), Vector2i(5, 1), Vector2i(-3, 1),
	]
	var chosen := Vector2i(-1, -1)
	for off in offsets:
		var cand := base + off
		var ok := true
		for c in wh_data.get_occupied_cells(cand):
			if not grid.is_in_bounds(c) or grid.is_water(c) or grid.has_building(c) or grid.get_deposit(c) != &"":
				ok = false
				break
		if ok:
			chosen = cand
			break
	if chosen == Vector2i(-1, -1):
		return
	for c in wh_data.get_occupied_cells(chosen):
		if grid.has_decor(c):
			grid.remove_decor(c)
	var wh := place_building(DataRegistry.BUILDING_WAREHOUSE, chosen, false, false, true)
	if wh != null:
		for k in balance.starting_global_stock:
			var iid := StringName(k)
			var qty := int(balance.starting_global_stock[k])
			if qty > 0:
				wh.add_input(iid, qty)
		# Protect a 30-brick construction reserve so the Mastaba never drains starter bricks into a softlock!
		wh.logistics.min_reserve[DataRegistry.ITEM_BRICK] = 30


func reveal_around_world_pos(world_pos: Vector2, radius_tiles: float = -1.0) -> int:
	if grid == null or sector_manager == null:
		return 0
	var rad := radius_tiles if radius_tiles > 0.0 else (world_gen_config.player_reveal_radius if world_gen_config != null else 6.5)
	var center_cell := grid.world_to_cell(world_pos)
	var chunks_added := 0
	if world_gen != null:
		chunks_added = world_gen.ensure_chunks_in_radius(center_cell, rad + 10.0, grid)
	var newly_revealed := sector_manager.reveal_circle(center_cell, rad)
	if newly_revealed > 0 or chunks_added > 0:
		exploration_pois.sync_discovery(self)
		threats.sync_camp_discovery(self)
		map_changed.emit()
	return newly_revealed


func get_starting_spawn_world_pos() -> Vector2:
	if world_gen != null and grid != null:
		return grid.cell_to_world_center(world_gen.spawn_cell)
	var monument := get_monument_building()
	if monument != null:
		return monument.get_world_center() + Vector2(0.0, float(WorldGrid.TILE_SIZE) * 2.5)
	return grid.get_world_pixel_rect().get_center()

func _paint_deposit_cells(cells: Array, item_id: StringName) -> void:
	var tile_reserve := balance.get_deposit_tile_reserve(item_id)
	for c in cells:
		var cell: Vector2i = c
		if grid.is_in_bounds(cell) and not grid.is_water(cell):
			grid.set_deposit(cell, item_id, tile_reserve, tile_reserve)


func _nile_bank_x_for_row(y: int) -> int:
	if (y >= 17 and y <= 24) or (y >= 3 and y <= 7) or (y >= 33 and y <= 37):
		return 6
	return 5


func gather_deposit_tile(cell: Vector2i) -> StringName:
	if not grid.is_in_bounds(cell):
		return &""
	var item_id := grid.get_gatherable_item(cell)
	if item_id == &"" or item_id == DataRegistry.ITEM_WATER:
		return item_id
	if sustainable_deposits:
		return item_id
	var result := grid.consume_deposit_at(cell, 1)
	if int(result.get("consumed", 0)) <= 0:
		return &""
	if bool(result.get("depleted", false)):
		sim_index.invalidate_deposit_cache()
		_status_dirty = true
		deposit_tile_depleted.emit(cell, item_id, grid.cell_to_world_center(cell))
	map_changed.emit()
	return item_id


func transfer_manual_item_to_building(building_id: int, item_id: StringName, requested: int) -> int:
	if requested <= 0 or item_id == &"" or not buildings.has(building_id):
		return 0
	var building: BuildingInstance = buildings[building_id]
	if not building.accepts_delivery_item(item_id):
		return 0
	var accepted := mini(requested, building.get_free_input_space(item_id, get_workshop_storage_multiplier()))
	if accepted <= 0:
		return 0

	if building.is_under_construction:
		accepted = building.deliver_construction_material(item_id, accepted)
		if accepted > 0 and building.is_construction_funded():
			sim_index.mark_consumers_changed()
			_status_dirty = true
	elif building.needs_upgrade_item(item_id):
		var upg_acc := building.deliver_upgrade_material(item_id, accepted)
		var rem_after_upg := accepted - upg_acc
		if upg_acc > 0 and building.is_upgrade_funded():
			sim_index.mark_consumers_changed()
			_status_dirty = true
		if rem_after_upg > 0 and building.data.category != BuildingData.Category.MONUMENT and building.data.category != BuildingData.Category.EXPLORATION and building.data.category != BuildingData.Category.RESEARCH:
			if building.data.category == BuildingData.Category.STORAGE or building.get_active_inputs().has(item_id):
				building.add_input(item_id, rem_after_upg)
			else:
				accepted = upg_acc
		else:
			accepted = upg_acc
	elif building.data.category == BuildingData.Category.RESEARCH:
		# Manual E deposit into House of Life stores science packs in the lab for consumption!
		building.add_input(item_id, accepted)
	elif building.data.category == BuildingData.Category.MONUMENT:
		accepted = _deliver_to_monument(building, item_id, accepted)
	elif building.data.category == BuildingData.Category.EXPLORATION:
		accepted = _deliver_to_obelisk(building, item_id, accepted)
	else:
		building.add_input(item_id, accepted)

	if accepted <= 0:
		return 0
	building.delivery_flash_timer = 0.25
	var item_data := registry.get_item(item_id)
	if item_data != null and item_data.buff_duration_sec > 0.0:
		ration_buff_timer = maxf(ration_buff_timer, item_data.buff_duration_sec)
	resource_delivered.emit(item_id, building.get_world_center(), building.data.category)
	economy_changed.emit()
	return accepted


func take_manual_item_from_building(building_id: int, item_id: StringName, requested: int) -> int:
	if requested <= 0 or item_id == &"" or not buildings.has(building_id):
		return 0
	var building: BuildingInstance = buildings[building_id]
	if building.is_under_construction:
		return 0

	var taken := 0
	if building.data.category == BuildingData.Category.STORAGE:
		taken = mini(requested, building.get_stored_count(item_id))
		if taken > 0 and not building.take_stored(item_id, taken):
			return 0
	elif building.get_output_count(item_id) > 0:
		taken = mini(requested, building.get_output_count(item_id))
		if taken > 0 and not building.take_output(item_id, taken):
			return 0

	if taken > 0:
		economy_changed.emit()
	return taken


# --- GLOBAL STOCK & ECONOMY ---

const MONUMENT_BONUSES := {
	&"mastaba": {
		"worker_speed": 0.05,
		"label": "+5 % vitesse des ouvriers",
	},
	&"grand_obelisk": {
		"worker_speed": 0.08,
		"label": "+8 % vitesse des ouvriers",
	},
	&"step_pyramid": {
		"warehouse_cap": 25,
		"satisfaction": 0.05,
		"label": "+25 capacité/entrepôt • +5 % satisfaction",
	},
	&"solar_temple": {
		"research_speed": 0.15,
		"satisfaction": 0.05,
		"label": "+15 % vitesse de recherche • +5 % satisfaction",
	},
	&"royal_palace": {
		"bonus_population": 16,
		"satisfaction": 0.05,
		"label": "+16 ouvriers impériaux • +5 % satisfaction",
	},
	&"great_pyramid": {
		"worker_speed": 0.10,
		"research_speed": 0.10,
		"label": "+10 % vitesse ouvriers & recherche",
	},
}

var _monument_bonuses: Dictionary = {
	"worker_speed": 0.0,
	"research_speed": 0.0,
	"satisfaction": 0.0,
	"warehouse_cap": 0,
	"bonus_population": 0,
	"completed_ids": [],
}


func _reset_monument_bonuses() -> void:
	_monument_bonuses = {
		"worker_speed": 0.0,
		"research_speed": 0.0,
		"satisfaction": 0.0,
		"warehouse_cap": 0,
		"bonus_population": 0,
		"completed_ids": [],
	}


func _refresh_monument_bonuses() -> void:
	var ws := 0.0
	var rs := 0.0
	var sat := 0.0
	var wh_cap := 0
	var pop := 0
	var seen: Dictionary = {}
	var completed: Array[StringName] = []
	for b_id in buildings:
		var b: BuildingInstance = buildings[b_id]
		if b == null or b.data == null or b.data.category != BuildingData.Category.MONUMENT:
			continue
		if not b.is_monument_complete():
			continue
		var mid := b.data.id
		if seen.has(mid):
			continue
		seen[mid] = true
		completed.append(mid)
		var def: Dictionary = MONUMENT_BONUSES.get(mid, {})
		ws += float(def.get("worker_speed", 0.0))
		rs += float(def.get("research_speed", 0.0))
		sat += float(def.get("satisfaction", 0.0))
		wh_cap += int(def.get("warehouse_cap", 0))
		pop += int(def.get("bonus_population", 0))
	_monument_bonuses = {
		"worker_speed": ws,
		"research_speed": rs,
		"satisfaction": sat,
		"warehouse_cap": wh_cap,
		"bonus_population": pop,
		"completed_ids": completed,
	}


func get_monument_bonuses_summary() -> Dictionary:
	return _monument_bonuses


func get_monument_satisfaction_bonus() -> float:
	return float(_monument_bonuses.get("satisfaction", 0.0))


func get_base_population() -> int:
	return maxi(0, balance.starting_base_population) + int(_monument_bonuses.get("bonus_population", 0))


func get_housing_population() -> int:
	sim_index.ensure_population(buildings)
	return sim_index.housing_population + citizen_needs.total_bonus_population + sim_index.active_homes * get_urban_housing_bonus()


func get_urban_housing_bonus() -> int:
	return 2 if is_tech_unlocked(&"urban_planning") else 0


func get_total_population() -> int:
	return get_base_population() + get_housing_population()


func get_active_worker_count() -> int:
	return workers.size()


static func get_building_workforce_required(b: BuildingInstance) -> int:
	if b == null or b.data == null or b.is_under_construction or b.is_paused or not b.road_connected:
		return 0
	var cat := b.data.category
	if cat == BuildingData.Category.EXTRACTION or cat == BuildingData.Category.PRODUCTION or cat == BuildingData.Category.RESEARCH:
		if b.data.building_tier >= 2 or b.data.footprint.x >= 3 or cat == BuildingData.Category.RESEARCH:
			return 2
		return 1
	return 0


func get_assigned_workforce() -> int:
	sim_index.ensure_population(buildings)
	return sim_index.assigned_workforce


func get_workforce_efficiency() -> float:
	var assigned := get_assigned_workforce()
	if assigned <= 0:
		return 1.0
	var total := get_total_population()
	if total >= assigned:
		return 1.0
	return clampf(float(total) / float(assigned), 0.35, 1.0)


func get_hauler_population_cap() -> int:
	var total := get_total_population()
	var assigned := get_assigned_workforce()
	# Always preserve at least min(total, 4) Royal Camp haulers/builders so the player can NEVER softlock!
	return mini(total, maxi(mini(total, 4), total - assigned))


func get_available_worker_count() -> int:
	return maxi(0, get_hauler_population_cap() - get_active_worker_count())


func is_construction_site_awaiting_worker(b: BuildingInstance) -> bool:
	if b == null or not b.is_under_construction or not b.road_connected:
		return false
	if get_available_worker_count() > 0:
		return false
	for w_id in workers:
		var w: WorkerAgent = workers[w_id]
		if w.target_building_id == b.id:
			return false
	return true


func get_total_worker_demand() -> int:
	sim_index.ensure_population(buildings)
	return sim_index.total_worker_demand


func get_population_snapshot() -> Dictionary:
	var base_pop := get_base_population()
	var housing_pop := get_housing_population()
	var total_pop := base_pop + housing_pop
	var assigned := get_assigned_workforce()
	var hauler_cap := mini(total_pop, maxi(mini(total_pop, 4), total_pop - assigned))
	var eff := 1.0 if (assigned <= 0 or total_pop >= assigned) else clampf(float(total_pop) / float(assigned), 0.35, 1.0)
	var active := get_active_worker_count()
	return {
		"active": active,
		"total": total_pop,
		"assigned": assigned,
		"hauler_cap": hauler_cap,
		"workforce_efficiency": eff,
		"shortage": maxi(0, assigned - total_pop),
		"available": maxi(0, hauler_cap - active),
		"base": base_pop,
		"housing": housing_pop,
		"citizen_bonus": citizen_needs.total_bonus_population,
		"citizen_satisfaction": citizen_needs.overall_satisfaction,
		"citizen_productivity_bonus": citizen_needs.productivity_bonus,
		"citizen_productivity_penalty": citizen_needs.productivity_penalty,
		"citizen_mood": citizen_needs.mood_state,
		"demand": get_total_worker_demand(),
	}


func get_warehouse_stock(item_id: StringName) -> int:
	sim_index.ensure_stock(buildings)
	return int(sim_index.warehouse_stock_by_item.get(item_id, 0))


func get_producer_output_stock(item_id: StringName) -> int:
	sim_index.ensure_stock(buildings)
	return int(sim_index.output_stock_by_item.get(item_id, 0))


func get_player_pocket_stock(item_id: StringName) -> int:
	if _player_controller == null or not is_instance_valid(_player_controller):
		return 0
	if _player_controller.has_method("get_item_count"):
		return int(_player_controller.call("get_item_count", item_id))
	return 0


func get_salvage_stock(item_id: StringName) -> int:
	var total := 0
	for pid in salvage_piles:
		var pile: Dictionary = salvage_piles[pid]
		var items: Dictionary = pile.get("items", {})
		total += int(items.get(item_id, 0))
	return total


func get_salvage_pile_at_cell(cell: Vector2i) -> Dictionary:
	for pid in salvage_piles:
		var pile: Dictionary = salvage_piles[pid]
		if pile.get("cell", Vector2i(-1, -1)) == cell:
			return pile
	return {}


func spawn_salvage_pile(cell: Vector2i, items: Dictionary) -> int:
	var clean_items: Dictionary = {}
	for k in items:
		var qty := int(items[k])
		if qty > 0:
			clean_items[StringName(k)] = qty
	if clean_items.is_empty():
		return -1
	# Merge into existing pile on same cell if present
	for pid in salvage_piles:
		var existing: Dictionary = salvage_piles[pid]
		if existing.get("cell", Vector2i(-1, -1)) == cell:
			var ex_items: Dictionary = existing["items"]
			for k in clean_items:
				ex_items[k] = int(ex_items.get(k, 0)) + int(clean_items[k])
			economy_changed.emit()
			map_changed.emit()
			return int(pid)
	var pid_new := _next_salvage_id
	_next_salvage_id += 1
	salvage_piles[pid_new] = {
		"id": pid_new,
		"cell": cell,
		"world_pos": grid.cell_to_world_center(cell),
		"items": clean_items,
	}
	economy_changed.emit()
	map_changed.emit()
	return pid_new


func take_from_salvage_pile(pile_id: int, item_id: StringName, requested: int) -> int:
	if requested <= 0 or not salvage_piles.has(pile_id):
		return 0
	var pile: Dictionary = salvage_piles[pile_id]
	var items: Dictionary = pile.get("items", {})
	var avail := int(items.get(item_id, 0))
	var take := mini(requested, avail)
	if take <= 0:
		return 0
	var rem := avail - take
	if rem <= 0:
		items.erase(item_id)
	else:
		items[item_id] = rem
	if items.is_empty():
		salvage_piles.erase(pile_id)
	economy_changed.emit()
	map_changed.emit()
	return take


func get_global_stock(item_id: StringName) -> int:
	return (
		int(global_stock.get(item_id, 0))
		+ get_warehouse_stock(item_id)
		+ get_producer_output_stock(item_id)
		+ get_salvage_stock(item_id)
		+ get_player_pocket_stock(item_id)
	)


func get_physical_stock_breakdown(item_id: StringName) -> Dictionary:
	var stored := get_warehouse_stock(item_id) + get_producer_output_stock(item_id)
	var pocket := get_player_pocket_stock(item_id)
	var reserved := 0
	var delivered_sites := 0
	for b_id in buildings:
		var b: BuildingInstance = buildings[b_id]
		reserved += b.get_reserved_count(item_id)
		if b.is_under_construction:
			delivered_sites += b.get_construction_delivered(item_id)
	var in_transit := 0
	for w_id in workers:
		var w: WorkerAgent = workers[w_id]
		if not w.is_builder() and w.is_carrying_to_target() and w.carried_resource_id == item_id:
			in_transit += maxi(1, w.carried_amount)
	var exportable := 0
	var counted_shared_exp := false
	for b_id in buildings:
		var b: BuildingInstance = buildings[b_id]
		if not b.is_under_construction:
			if b.is_shared_warehouse():
				if counted_shared_exp:
					continue
				counted_shared_exp = true
			exportable += b.get_exportable_count(item_id)
	return {
		"total": int(global_stock.get(item_id, 0)) + stored + pocket,
		"stored": stored,
		"available": exportable + pocket,
		"reserved": reserved,
		"in_transit": in_transit,
		"delivered_sites": delivered_sites,
		"player_pocket": pocket,
	}


func _get_components_near_cell(anchor_cell: Vector2i) -> Array[int]:
	var comps: Array[int] = []
	var check_cells: Array[Vector2i] = [anchor_cell]
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		check_cells.append(anchor_cell + d)
	for c in check_cells:
		if grid.has_road(c):
			var cid := road_network.get_cell_component(c)
			if cid >= 0 and not comps.has(cid):
				comps.append(cid)
	return comps


func _is_player_within_reach_of_cell(anchor_cell: Vector2i) -> bool:
	if _player_controller == null or not is_instance_valid(_player_controller):
		return false
	var p_pos: Vector2 = _player_controller.global_position
	var c_pos := grid.cell_to_world_center(anchor_cell)
	var reach := float(_player_controller.build_radius) if "build_radius" in _player_controller else 320.0
	return p_pos.distance_to(c_pos) <= reach + float(WorldGrid.TILE_SIZE)


func get_network_accessible_stock(item_id: StringName, anchor_cell: Vector2i, include_player_if_in_reach: bool = true) -> int:
	if _network_dirty:
		_refresh_road_network()
	var total := int(global_stock.get(item_id, 0))
	if include_player_if_in_reach and _is_player_within_reach_of_cell(anchor_cell):
		total += get_player_pocket_stock(item_id)
	var comps := _get_components_near_cell(anchor_cell)
	var b_at := grid.get_building_id_at(anchor_cell)
	if b_at != -1 and buildings.has(b_at):
		for cid in road_network.get_building_components(buildings[b_at]):
			if not comps.has(cid):
				comps.append(cid)
	if comps.is_empty():
		return total
	var counted_shared_net := false
	for b_id in buildings:
		var b: BuildingInstance = buildings[b_id]
		if b.is_under_construction or not b.road_connected:
			continue
		var b_comps := road_network.get_building_components(b)
		var shared := false
		for cid in b_comps:
			if comps.has(cid):
				shared = true
				break
		if not shared:
			continue
		if b.data.category == BuildingData.Category.STORAGE:
			if b.is_shared_warehouse():
				if counted_shared_net:
					continue
				counted_shared_net = true
			# Respect warehouse protected reserves and IMPORT_ONLY mode!
			total += b.get_exportable_count(item_id)
		else:
			total += b.get_output_count(item_id)
	return total


func can_afford_local(cost: Dictionary, anchor_cell: Vector2i) -> bool:
	for key in cost:
		var item_id := StringName(key)
		var qty := int(cost[key])
		if get_network_accessible_stock(item_id, anchor_cell, true) < qty:
			return false
	return true


func consume_local_physical_stock(item_id: StringName, amount: int, anchor_cell: Vector2i, allow_player: bool = true) -> int:
	if amount <= 0:
		return 0
	var rem := amount
	# 1. Legacy abstract stock if any (0 in new games)
	var cur_legacy := int(global_stock.get(item_id, 0))
	var take_legacy := mini(rem, cur_legacy)
	if take_legacy > 0:
		global_stock[item_id] = cur_legacy - take_legacy
		rem -= take_legacy
	# 2. Player pocket if physically within reach
	if rem > 0 and allow_player and _is_player_within_reach_of_cell(anchor_cell):
		if _player_controller.has_method("consume_item_and_notify"):
			var take_p := int(_player_controller.call("consume_item_and_notify", item_id, rem))
			rem -= take_p
	# 3. Connected road network warehouses & producers (nearest first)
	if rem > 0:
		var comps := _get_components_near_cell(anchor_cell)
		var b_at := grid.get_building_id_at(anchor_cell)
		if b_at != -1 and buildings.has(b_at):
			for cid in road_network.get_building_components(buildings[b_at]):
				if not comps.has(cid):
					comps.append(cid)
		if not comps.is_empty():
			var anchor_pos := grid.cell_to_world_center(anchor_cell)
			var cands: Array[BuildingInstance] = []
			for b_id in buildings:
				var b: BuildingInstance = buildings[b_id]
				if b.is_under_construction or not b.road_connected:
					continue
				var shared := false
				for cid in road_network.get_building_components(b):
					if comps.has(cid):
						shared = true
						break
				if shared:
					cands.append(b)
			cands.sort_custom(func(a: BuildingInstance, b_i: BuildingInstance) -> bool:
				return a.get_world_center().distance_squared_to(anchor_pos) < b_i.get_world_center().distance_squared_to(anchor_pos)
			)
			for b in cands:
				if rem <= 0:
					break
				if b.data.category == BuildingData.Category.STORAGE:
					# Never violate protected warehouse reserves or IMPORT_ONLY mode!
					var take_wh := mini(rem, b.get_exportable_count(item_id))
					if take_wh > 0 and b.take_stored(item_id, take_wh):
						rem -= take_wh
				else:
					var take_out := mini(rem, b.get_output_count(item_id))
					if take_out > 0 and b.take_output(item_id, take_out):
						rem -= take_out
	var consumed := amount - rem
	if consumed > 0:
		economy_changed.emit()
	return consumed


func spend_cost_local(cost: Dictionary, anchor_cell: Vector2i) -> bool:
	if not can_afford_local(cost, anchor_cell):
		return false
	if cost.is_empty():
		return true
	for key in cost:
		consume_local_physical_stock(StringName(key), int(cost[key]), anchor_cell, true)
	return true


func add_global_stock(item_id: StringName, amount: int) -> void:
	if amount == 0:
		return
	if amount < 0:
		consume_global_stock(item_id, -amount)
		return
	global_stock[item_id] = int(global_stock.get(item_id, 0)) + amount
	economy_changed.emit()


func consume_global_stock(item_id: StringName, amount: int) -> int:
	if amount <= 0:
		return 0
	var rem := amount

	# 1. Abstract Royal Treasury (starting stock, refunds, auto-archived items).
	var cur_treasury := int(global_stock.get(item_id, 0))
	var take_treasury := mini(rem, cur_treasury)
	if take_treasury > 0:
		global_stock[item_id] = cur_treasury - take_treasury
		rem -= take_treasury

	# 2. Warehouses (STORAGE buildings).
	if rem > 0:
		for b_id in buildings:
			var b: BuildingInstance = buildings[b_id]
			if b.data.category != BuildingData.Category.STORAGE or b.is_under_construction:
				continue
			var avail_wh := b.get_stored_count(item_id)
			var take_wh := mini(rem, avail_wh)
			if take_wh > 0 and b.take_stored(item_id, take_wh):
				rem -= take_wh
				if rem <= 0:
					break

	# 3. Workshop / Extractor output buffers (so full producers are immediately usable & unclogged).
	if rem > 0:
		for b_id in buildings:
			var b: BuildingInstance = buildings[b_id]
			if b.data.category == BuildingData.Category.STORAGE or b.is_under_construction:
				continue
			var avail_out := b.get_output_count(item_id)
			var take_out := mini(rem, avail_out)
			if take_out > 0 and b.take_output(item_id, take_out):
				rem -= take_out
				if rem <= 0:
					break

	# 4. Player pocket inventory.
	if rem > 0 and _player_controller != null and is_instance_valid(_player_controller):
		if _player_controller.has_method("consume_item_and_notify"):
			var take_pocket := int(_player_controller.call("consume_item_and_notify", item_id, rem))
			rem -= take_pocket

	var consumed := amount - rem
	if consumed > 0:
		economy_changed.emit()
	return consumed


func can_afford(cost: Dictionary) -> bool:
	for key in cost:
		var item_id := StringName(key)
		var qty := int(cost[key])
		if get_global_stock(item_id) < qty:
			return false
	return true


func spend_cost(cost: Dictionary) -> bool:
	if not can_afford(cost):
		return false
	if cost.is_empty():
		return true
	for key in cost:
		var item_id := StringName(key)
		var qty := int(cost[key])
		consume_global_stock(item_id, qty)
	return true


func refund_cost(cost: Dictionary) -> void:
	if cost.is_empty():
		return
	for key in cost:
		var item_id := StringName(key)
		var qty := int(cost[key])
		global_stock[item_id] = int(global_stock.get(item_id, 0)) + qty
	economy_changed.emit()


func format_cost_fr(cost: Dictionary) -> String:
	if cost.is_empty():
		return "Gratuit"
	var parts: PackedStringArray = []
	for key in cost:
		var item_id := StringName(key)
		var qty := int(cost[key])
		parts.append("%d %s" % [qty, registry.get_item_display_name_for_qty(item_id, qty)])
	return ", ".join(parts)


func get_global_economy_snapshot() -> Dictionary:
	var stats: Dictionary = {} # StringName -> { actual_per_min, nominal_per_min, producer_count, stock }
	for item_id in registry.get_all_item_ids():
		stats[item_id] = {
			"actual_per_min": 0.0,
			"nominal_per_min": 0.0,
			"producer_count": 0,
			"stock": get_global_stock(item_id),
		}

	for b_id in buildings:
		var b: BuildingInstance = buildings[b_id]
		if b.data.output_items.is_empty() or b.data.craft_time <= 0.0:
			continue
		var actual := b.get_throughput_per_minute(sim_time)
		var speed_mult := get_building_production_speed_multiplier(b)
		for key in b.data.output_items:
			var item_id := StringName(key)
			if not stats.has(item_id):
				continue
			var entry: Dictionary = stats[item_id]
			entry["actual_per_min"] = float(entry["actual_per_min"]) + actual
			entry["nominal_per_min"] = float(entry["nominal_per_min"]) + b.data.get_nominal_output_per_min(item_id, speed_mult)
			entry["producer_count"] = int(entry["producer_count"]) + 1

	return stats


# --- TECH TREE & DATA-DRIVEN TECH BONUSES ---

func is_tech_unlocked(tech_id: StringName) -> bool:
	if tech_id == &"":
		return true
	return bool(unlocked_techs.get(tech_id, false))


func get_unlocked_tech_count() -> int:
	var count := 0
	for tid in unlocked_techs:
		if unlocked_techs[tid] and registry.get_tech(StringName(tid)) != null:
			count += 1
	return count


func get_era_unlocked_count(era: int) -> int:
	var count := 0
	for tid in registry.get_tech_ids_for_era(era):
		if is_tech_unlocked(tid):
			count += 1
	return count


# Production milestones use the saved cumulative counters, never current inventory.
const OPENING_STEPS := [
	[&"brick", 20, &"scribe_workshop", "Scribe", "Reliez argile, eau et atelier par des routes. Le premier extracteur et le premier atelier sont gratuits."],
	[&"papyrus_scroll", 6, &"tablet_workshop", "Tablettes", "Livrez deux roseaux et une eau par rouleau au scribe."],
	[&"science_tablet", 4, &"house_of_life", "Maison de Vie", "Livrez un rouleau et une argile par tablette. Prévoyez une seconde pompe si nécessaire."],
]


func next_opening_goal() -> Dictionary:
	for step in OPENING_STEPS:
		if not is_building_unlocked(step[2]):
			return {"title_fr": step[3], "progress_text": "%d/%d %s" % [int(lifetime_produced.get(step[0], 0)), step[1], registry.get_item_display_name(step[0])], "hint_fr": step[4], "done_count": OPENING_STEPS.find(step), "total_count": OPENING_STEPS.size()}
	return {}


func has_brick_route(site: BuildingInstance) -> bool:
	for source: BuildingInstance in buildings.values():
		if source.is_under_construction or source.is_paused or source.id == site.id:
			continue
		if source.data.output_items.has(&"brick") or (source.data.category == BuildingData.Category.STORAGE and source.get_exportable_count(&"brick") > 0):
			if road_network.are_buildings_reachable(source, site):
				return true
	return false


func building_cost(id: StringName) -> Dictionary:
	var bd := registry.get_building(id)
	if bd == null:
		return {}
	if id in [&"clay_extractor", &"brick_workshop"] and get_building_count(id) == 0:
		return {}
	return bd.build_cost


func get_monument_prerequisite_id(monument_id: StringName) -> StringName:
	if monument_id == DataRegistry.BUILDING_STEP_PYRAMID:
		return DataRegistry.BUILDING_MASTABA
	if monument_id == DataRegistry.BUILDING_GREAT_PYRAMID:
		return DataRegistry.BUILDING_STEP_PYRAMID
	return &""


func is_monument_completed(monument_id: StringName) -> bool:
	for b_id in buildings:
		var b: BuildingInstance = buildings[b_id]
		if b.data.id == monument_id and b.is_monument_complete():
			return true
	return false


func is_building_unlocked(building_id: StringName) -> bool:
	var b_data := registry.get_building(building_id)
	if b_data == null:
		return false
	for step in OPENING_STEPS:
		if step[2] == building_id:
			return int(lifetime_produced.get(step[0], 0)) >= int(step[1]) or get_unlocked_tech_count() > 0 or get_building_count(building_id) > 0
	var pre_mon := get_monument_prerequisite_id(building_id)
	if pre_mon != &"" and not is_monument_completed(pre_mon):
		return false
	return building_id in legacy_monument_access or is_tech_unlocked(b_data.required_tech_id)


func is_road_unlocked(road_type: StringName) -> bool:
	var req := registry.get_required_tech_for_road(road_type)
	return is_tech_unlocked(req)


func are_tech_prerequisites_met(tech_id: StringName) -> bool:
	var tech := registry.get_tech(tech_id)
	if tech == null:
		return false
	for pre_id in tech.prerequisites:
		if not is_tech_unlocked(pre_id):
			return false
	return true


func get_scaled_tech_cost(tech_id: StringName) -> Dictionary:
	var tech := registry.get_tech(tech_id)
	if tech == null:
		return {}
	var mult := clampf(game_mode.research_cost_multiplier, 0.5, 2.0) if game_mode != null else 1.0
	var out: Dictionary = {}
	for key in tech.cost:
		var item_id := StringName(key)
		var base_q := int(tech.cost[key])
		if base_q <= 0:
			continue
		out[item_id] = maxi(1, int(round(float(base_q) * mult)))
	return out


func get_tech_contributed(tech_id: StringName, item_id: StringName) -> int:
	if is_tech_unlocked(tech_id):
		var sc := get_scaled_tech_cost(tech_id)
		return int(sc.get(item_id, 0))
	var prog: Dictionary = tech_progress.get(tech_id, {})
	return int(prog.get(item_id, 0))


func get_tech_remaining_cost(tech_id: StringName) -> Dictionary:
	var sc := get_scaled_tech_cost(tech_id)
	if sc.is_empty() or is_tech_unlocked(tech_id):
		return {}
	var rem: Dictionary = {}
	for key in sc:
		var item_id := StringName(key)
		var req := int(sc[key])
		var paid := get_tech_contributed(tech_id, item_id)
		if paid < req:
			rem[item_id] = req - paid
	return rem


func get_tech_progress_ratio(tech_id: StringName) -> float:
	if is_tech_unlocked(tech_id):
		return 1.0
	var sc := get_scaled_tech_cost(tech_id)
	if sc.is_empty():
		return 0.0
	var paid_total := 0
	var req_total := 0
	for key in sc:
		var item_id := StringName(key)
		var req := int(sc[key])
		req_total += req
		paid_total += mini(req, get_tech_contributed(tech_id, item_id))
	return clampf(float(paid_total) / float(maxi(req_total, 1)), 0.0, 1.0)


func _get_available_for_tech(item_id: StringName) -> int:
	# Explicit manual contributions come physically from the player's pocket (never teleported across the map).
	return get_player_pocket_stock(item_id)


func has_research_building() -> bool:
	for b_id in buildings:
		var b: BuildingInstance = buildings[b_id]
		if not b.is_under_construction and not b.is_paused and b.data.category == BuildingData.Category.RESEARCH:
			return true
	return false


func get_tech_supply_breakdown(tech_id: StringName) -> Dictionary:
	var tech := registry.get_tech(tech_id)
	if tech == null:
		return {}
	var out: Dictionary = {}
	var unlocked := is_tech_unlocked(tech_id)
	var is_active := (active_research_id == tech_id)
	var sc := get_scaled_tech_cost(tech_id)
	for key in sc:
		var iid := StringName(key)
		var req := int(sc[key])
		var deliv := req if unlocked else get_tech_contributed(tech_id, iid)
		var resv := 0
		var in_tr := 0
		if is_active and not unlocked:
			for b_id in buildings:
				var b: BuildingInstance = buildings[b_id]
				if not b.is_under_construction and b.data.category == BuildingData.Category.RESEARCH:
					resv += b.get_reserved_count(iid)
			for w_id in workers:
				var w: WorkerAgent = workers[w_id]
				if not w.is_builder() and w.is_carrying_to_target() and w.carried_resource_id == iid:
					var tb: BuildingInstance = buildings.get(w.target_building_id, null)
					if tb != null and tb.data.category == BuildingData.Category.RESEARCH:
						in_tr += maxi(1, w.carried_amount)
		var missing := maxi(0, req - deliv - resv)
		out[iid] = {
			"required": req,
			"delivered": deliv,
			"reserved": resv,
			"in_transit": in_tr,
			"missing": missing,
			"player_pocket": get_player_pocket_stock(iid),
		}
	return out


func _sync_research_buildings() -> void:
	var rem := get_tech_remaining_cost(active_research_id) if active_research_id != &"" else {}
	var changed := false
	for b_id in buildings:
		var b: BuildingInstance = buildings[b_id]
		if b.data.category == BuildingData.Category.RESEARCH:
			if b.research_requirements != rem:
				b.research_requirements = rem.duplicate()
				changed = true
	if changed:
		sim_index.mark_consumers_changed()
		_status_dirty = true


func _deliver_to_research_building(res_b: BuildingInstance, item_id: StringName, qty: int = 1, source_b: BuildingInstance = null) -> int:
	if qty <= 0 or active_research_id == &"" or is_tech_unlocked(active_research_id):
		if source_b != null:
			_refund_surplus_delivery(item_id, qty, source_b)
		return 0
	var rem := get_tech_remaining_cost(active_research_id)
	var need := int(rem.get(item_id, 0))
	if need <= 0:
		if source_b != null:
			_refund_surplus_delivery(item_id, qty, source_b)
		return 0
	var lab_cap := mini(maxi(1, res_b.data.max_input_storage), need)
	var free_in := maxi(0, lab_cap - res_b.get_input_count(item_id))
	var accepted := mini(qty, free_in)
	var surplus := qty - accepted
	if accepted > 0:
		res_b.add_input(item_id, accepted)
		economy_changed.emit()
	if surplus > 0 and source_b != null:
		_refund_surplus_delivery(item_id, surplus, source_b)
	return accepted


func _credit_research_progress(res_b: BuildingInstance, item_id: StringName, qty: int) -> void:
	if qty <= 0 or active_research_id == &"" or is_tech_unlocked(active_research_id):
		return
	var sc := get_scaled_tech_cost(active_research_id)
	if sc.is_empty() or not sc.has(item_id):
		return
	if not tech_progress.has(active_research_id):
		tech_progress[active_research_id] = {}
	var prog: Dictionary = tech_progress[active_research_id]
	var req := int(sc[item_id])
	var paid := int(prog.get(item_id, 0))
	var add_q := mini(qty, maxi(0, req - paid))
	if add_q <= 0:
		return
	prog[item_id] = paid + add_q
	stats.record_consumed(item_id, add_q)
	if res_b != null:
		res_b.record_throughput_event(sim_time, add_q)
	if get_tech_remaining_cost(active_research_id).is_empty():
		_complete_active_research()
	else:
		_sync_research_buildings()
	economy_changed.emit()


func _complete_active_research() -> void:
	var completed_id := active_research_id
	if completed_id == &"":
		return
	var tech := registry.get_tech(completed_id)
	unlocked_techs[completed_id] = true
	sim_index.mark_tech_changed()
	if tech != null and tech.warehouse_capacity > 0:
		_sync_shared_warehouses()
		_dispatch_backoff.clear()
	tech_progress.erase(completed_id)
	research_queue.erase(completed_id)
	active_research_id = &""
	for b_id in buildings:
		var rb: BuildingInstance = buildings[b_id]
		if rb.data.category == BuildingData.Category.RESEARCH:
			_cancel_in_transit_deliveries_to(rb)
	_advance_research_queue()
	_sync_research_buildings()
	if tech != null:
		tech_unlocked.emit(completed_id, tech.display_name)
	_emit_monument_snapshot()
	map_changed.emit()


func _step_research_building(b: BuildingInstance, step_dt: float) -> void:
	b.time_tracked_sec += step_dt
	if active_research_id == &"" or research_paused or is_tech_unlocked(active_research_id):
		b.is_working = false
		b.work_progress = 0.0
		return
	var rem := get_tech_remaining_cost(active_research_id)
	if rem.is_empty():
		_complete_active_research()
		return
	var chosen_item: StringName = &""
	for k in rem:
		var iid := StringName(k)
		if b.get_input_count(iid) > 0:
			chosen_item = iid
			break
	if chosen_item == &"":
		b.is_working = false
		b.work_progress = 0.0
		b.time_starved_sec += step_dt
		return
	var rate_pm := maxf(1.0, b.data.research_rate_per_min if b.data.research_rate_per_min > 0.0 else 12.0)
	var cycle_time := 60.0 / rate_pm
	var speed_mult := (1.0 + get_effective_ration_speed_bonus()) if is_ration_buff_active() else 1.0
	speed_mult *= (1.0 + float(_monument_bonuses.get("research_speed", 0.0)))
	b.is_working = true
	b.time_working_sec += step_dt
	b.work_timer += step_dt * speed_mult
	b.work_progress = clampf(b.work_timer / cycle_time, 0.0, 1.0)
	if b.work_timer >= cycle_time:
		b.work_timer -= cycle_time
		if b.take_stored(chosen_item, 1):
			_credit_research_progress(b, chosen_item, 1)
		b.work_progress = clampf(b.work_timer / cycle_time, 0.0, 1.0)


func queue_research(tech_id: StringName, auto_add_prereqs: bool = true) -> Array[StringName]:
	var added: Array[StringName] = []
	if tech_id == &"" or registry.get_tech(tech_id) == null or is_tech_unlocked(tech_id):
		return added
	var chain: Array[StringName] = []
	if auto_add_prereqs:
		_collect_prereqs_topo(tech_id, chain, {})
	else:
		if not are_tech_prerequisites_met(tech_id):
			return added
		chain.append(tech_id)
	for tid in chain:
		if is_tech_unlocked(tid):
			continue
		if tid == active_research_id or research_queue.has(tid):
			continue
		research_queue.append(tid)
		added.append(tid)
	if active_research_id == &"":
		_advance_research_queue()
	_sync_research_buildings()
	economy_changed.emit()
	return added


func _collect_prereqs_topo(tid: StringName, out: Array[StringName], visited: Dictionary) -> void:
	if visited.has(tid) or is_tech_unlocked(tid):
		return
	visited[tid] = true
	var t := registry.get_tech(tid)
	if t == null:
		return
	for pre_id in t.prerequisites:
		_collect_prereqs_topo(pre_id, out, visited)
	out.append(tid)


func remove_from_research_queue(tech_id: StringName) -> bool:
	var changed := false
	if active_research_id == tech_id:
		active_research_id = &""
		changed = true
	if research_queue.has(tech_id):
		research_queue.erase(tech_id)
		changed = true
	if not changed:
		return false
	var cleaned: Array[StringName] = []
	for tid in research_queue:
		var t := registry.get_tech(tid)
		if t == null or is_tech_unlocked(tid):
			continue
		var ok := true
		for pre in t.prerequisites:
			if not is_tech_unlocked(pre) and pre != active_research_id and not cleaned.has(pre):
				ok = false
				break
		if ok:
			cleaned.append(tid)
	research_queue = cleaned
	if active_research_id == &"":
		_advance_research_queue()
	_sync_research_buildings()
	economy_changed.emit()
	return true


func move_research_in_queue(tech_id: StringName, delta: int) -> bool:
	var idx := research_queue.find(tech_id)
	if idx == -1:
		return false
	var target_idx := clampi(idx + delta, 0, research_queue.size() - 1)
	if target_idx == idx:
		return false
	var tmp := research_queue.duplicate()
	tmp.remove_at(idx)
	tmp.insert(target_idx, tech_id)
	for i in range(tmp.size()):
		var t := registry.get_tech(tmp[i])
		if t == null:
			continue
		for pre in t.prerequisites:
			if not is_tech_unlocked(pre) and pre != active_research_id:
				var pre_pos := tmp.find(pre)
				if pre_pos == -1 or pre_pos > i:
					return false
	research_queue = tmp
	economy_changed.emit()
	return true


func set_research_paused(paused: bool) -> void:
	if research_paused == paused:
		return
	research_paused = paused
	_status_dirty = true
	research_pause_changed.emit(paused)
	economy_changed.emit()


func _advance_research_queue() -> void:
	for i in range(research_queue.size()):
		var cand := research_queue[i]
		if not is_tech_unlocked(cand) and are_tech_prerequisites_met(cand):
			active_research_id = cand
			research_queue.remove_at(i)
			return


func get_research_metrics() -> Dictionary:
	var labs_total := 0
	var labs_working := 0
	var cap_pm := 0.0
	var actual_pm := 0.0
	for b_id in buildings:
		var b: BuildingInstance = buildings[b_id]
		if b.is_under_construction or b.data.category != BuildingData.Category.RESEARCH:
			continue
		labs_total += 1
		if not b.is_paused and not (b.is_upgrading and b.is_upgrade_funded()):
			cap_pm += maxf(1.0, b.data.research_rate_per_min if b.data.research_rate_per_min > 0.0 else 12.0)
		if b.is_working:
			labs_working += 1
		actual_pm += b.get_throughput_per_minute(sim_time)
	var bottleneck_fr := ""
	if labs_total == 0:
		bottleneck_fr = "Aucune Maison de Vie construite"
	elif research_paused:
		bottleneck_fr = "Recherche en pause"
	elif active_research_id == &"":
		bottleneck_fr = "Aucune recherche en cours"
	elif labs_working == 0:
		var rem := get_tech_remaining_cost(active_research_id)
		var missing_names: PackedStringArray = []
		for k in rem:
			missing_names.append(registry.get_item_display_name(StringName(k)))
		bottleneck_fr = "Manque de packs : %s" % ", ".join(missing_names)
	return {
		"active_id": active_research_id,
		"paused": research_paused,
		"queue": research_queue.duplicate(),
		"labs_total": labs_total,
		"labs_working": labs_working,
		"capacity_per_min": cap_pm,
		"actual_per_min": actual_pm,
		"bottleneck_fr": bottleneck_fr,
	}


func is_player_near_research_building() -> bool:
	if _player_controller == null or not is_instance_valid(_player_controller):
		return false
	var p_pos: Vector2 = _player_controller.global_position
	var reach := (float(_player_controller.interaction_radius) if "interaction_radius" in _player_controller else 96.0) + 16.0
	for b_id in buildings:
		var b: BuildingInstance = buildings[b_id]
		if b.is_under_construction or b.is_paused or b.data.category != BuildingData.Category.RESEARCH:
			continue
		var rect := b.get_world_rect()
		var closest := Vector2(clampf(p_pos.x, rect.position.x, rect.end.x), clampf(p_pos.y, rect.position.y, rect.end.y))
		if closest.distance_to(p_pos) <= reach:
			return true
	return false


func can_contribute_to_tech(tech_id: StringName) -> Dictionary:
	var tech := registry.get_tech(tech_id)
	if tech == null:
		return {"ok": false, "can_finish": false, "near_research": false, "reason_fr": "Technologie inconnue"}
	if is_tech_unlocked(tech_id):
		return {"ok": false, "can_finish": false, "near_research": true, "reason_fr": "Déjà débloquée"}
	if not are_tech_prerequisites_met(tech_id):
		for pre_id in tech.prerequisites:
			if not is_tech_unlocked(pre_id):
				return {"ok": false, "can_finish": false, "near_research": false, "reason_fr": "Prérequis : %s" % registry.get_tech_display_name(pre_id)}

	var near_hol := is_player_near_research_building()
	if not near_hol:
		return {
			"ok": false,
			"can_finish": false,
			"near_research": false,
			"reason_fr": "Approchez-vous d'une Maison de Vie opérationnelle pour contribuer manuellement.",
		}

	var rem := get_tech_remaining_cost(tech_id)
	var can_finish := true
	var has_any := false
	for key in rem:
		var item_id := StringName(key)
		var need := int(rem[key])
		var avail := _get_available_for_tech(item_id)
		if avail < need:
			can_finish = false
		if avail > 0:
			has_any = true
	if not has_any and not rem.is_empty():
		return {"ok": false, "can_finish": false, "near_research": true, "reason_fr": "Aucune ressource requise dans votre sac"}
	return {"ok": true, "can_finish": can_finish, "near_research": true, "reason_fr": ""}


func can_research_tech(tech_id: StringName) -> Dictionary:
	return can_contribute_to_tech(tech_id)


func contribute_to_tech(tech_id: StringName) -> Dictionary:
	var check := can_contribute_to_tech(tech_id)
	if not check["ok"]:
		return {"contributed": 0, "unlocked": false}

	var tech := registry.get_tech(tech_id)
	var sc := get_scaled_tech_cost(tech_id)
	if not tech_progress.has(tech_id):
		tech_progress[tech_id] = {}
	var prog: Dictionary = tech_progress[tech_id]
	var total_added := 0

	for key in sc:
		var item_id := StringName(key)
		var req := int(sc[key])
		var paid := int(prog.get(item_id, 0))
		var need := maxi(0, req - paid)
		if need <= 0:
			continue
		var avail := _get_available_for_tech(item_id)
		var take := mini(need, avail)
		if take > 0 and _player_controller != null and is_instance_valid(_player_controller) and _player_controller.has_method("consume_item_and_notify"):
			var actual_taken := int(_player_controller.call("consume_item_and_notify", item_id, take))
			prog[item_id] = paid + actual_taken
			total_added += actual_taken

	var rem_after := get_tech_remaining_cost(tech_id)
	var unlocked_now := rem_after.is_empty()
	if unlocked_now:
		if active_research_id == tech_id:
			_complete_active_research()
		else:
			unlocked_techs[tech_id] = true
			sim_index.mark_tech_changed()
			if tech != null and tech.warehouse_capacity > 0:
				_sync_shared_warehouses()
				_dispatch_backoff.clear()
			tech_progress.erase(tech_id)
			research_queue.erase(tech_id)
			tech_unlocked.emit(tech_id, tech.display_name)
			_emit_monument_snapshot()
			map_changed.emit()
	elif total_added > 0:
		_sync_research_buildings()

	if total_added > 0 or unlocked_now:
		economy_changed.emit()

	return {"contributed": total_added, "unlocked": unlocked_now}


func research_tech(tech_id: StringName) -> bool:
	var res := contribute_to_tech(tech_id)
	return bool(res["unlocked"])


func set_active_research(tech_id: StringName) -> void:
	var prev_active := active_research_id
	if tech_id == &"" or is_tech_unlocked(tech_id) or not are_tech_prerequisites_met(tech_id):
		active_research_id = &""
	else:
		active_research_id = tech_id
	_sync_research_buildings()
	if active_research_id != &"" and active_research_id != prev_active:
		research_started.emit(active_research_id)
	economy_changed.emit()


func get_affordable_tech_count() -> int:
	var count := 0
	for tid in registry.get_all_tech_ids():
		var check := can_contribute_to_tech(tid)
		if bool(check["can_finish"]):
			count += 1
	return count


func get_tech_speed_bonus() -> float:
	sim_index.ensure_tech_bonuses(unlocked_techs, registry)
	return sim_index.tech_speed_bonus


func get_workshop_storage_multiplier() -> float:
	sim_index.ensure_tech_bonuses(unlocked_techs, registry)
	return sim_index.workshop_storage_mult


func get_extractor_speed_multiplier() -> float:
	sim_index.ensure_tech_bonuses(unlocked_techs, registry)
	return sim_index.extractor_speed_mult


func choose_kingdom_focus(id: StringName) -> bool:
	if not is_tech_unlocked(&"logistics") or not kingdom_focus.choose(id, sim_time):
		return false
	_status_dirty = true
	kingdom_focus_changed.emit()
	economy_changed.emit()
	return true


func get_construction_multiplier() -> float:
	return kingdom_focus.construction() * (1.5 if is_tech_unlocked(&"automated_construction") else 1.0)


func get_processor_speed_multiplier() -> float:
	sim_index.ensure_tech_bonuses(unlocked_techs, registry)
	return sim_index.processor_speed_mult


func has_rich_fishing_grounds(b: BuildingInstance) -> bool:
	if b == null or b.data == null or b.data.id != &"fishery" or grid == null:
		return false
	return not grid.get_deposit_cells_in_radius(b.occupied_cells, &"fish", WorldGrid.EXTRACTION_RADIUS_TILES).is_empty()


func has_fertile_soil_bonus(b: BuildingInstance) -> bool:
	if b == null or b.data == null or grid == null:
		return false
	if b.data.id not in [&"wheat_field", &"barley_field", &"flax_field", &"date_grove"]:
		return false
	for c in b.occupied_cells:
		if grid.is_fertile(c):
			return true
	return false


func get_building_production_speed_multiplier(b: BuildingInstance) -> float:
	if b == null or b.data == null:
		return 1.0
	var wf_eff := get_workforce_efficiency()
	var sat_mult := 1.0 + citizen_needs.productivity_bonus + (edicts.active_speed_bonus if edicts != null else 0.0)
	sim_index.ensure_tech_bonuses(unlocked_techs, registry)
	var specialization := 1.0 + float(sim_index.production_bonus_by_id.get(b.data.id, 0.0))
	specialization *= kingdom_focus.production(b.data.id)
	var fertile_bonus := 1.25 if has_fertile_soil_bonus(b) else 1.0
	if b.data.category == BuildingData.Category.EXTRACTION:
		var fish_bonus := 1.5 if has_rich_fishing_grounds(b) else 1.0
		return specialization * sim_index.extractor_speed_mult * environment.get_building_environment_multiplier(self, b) * wf_eff * sat_mult * fish_bonus * fertile_bonus
	if b.data.category == BuildingData.Category.PRODUCTION:
		return specialization * sim_index.processor_speed_mult * environment.get_building_environment_multiplier(self, b) * wf_eff * sat_mult * fertile_bonus
	return 1.0


func get_load_time_multiplier() -> float:
	sim_index.ensure_tech_bonuses(unlocked_techs, registry)
	return sim_index.load_time_mult / kingdom_focus.travel()


func get_effective_ration_speed_bonus() -> float:
	sim_index.ensure_tech_bonuses(unlocked_techs, registry)
	return balance.ration_speed_bonus + sim_index.ration_bonus_upgrade


func are_carts_unlocked() -> bool:
	sim_index.ensure_tech_bonuses(unlocked_techs, registry)
	return sim_index.carts_unlocked


func are_tier2_upgrades_unlocked() -> bool:
	sim_index.ensure_tech_bonuses(unlocked_techs, registry)
	return sim_index.tier2_unlocked


func is_remote_planning_unlocked() -> bool:
	# Horizon Anno: players can freely place buildings anywhere in discovered territory from minute 0!
	return true


func is_ration_buff_active() -> bool:
	return ration_buff_timer > 0.0


func get_worker_speed_multiplier_at(cell: Vector2i) -> float:
	var rt := grid.get_road_type(cell)
	var road_mult := balance.dirt_road_speed_multiplier
	if rt == WorldGrid.ROAD_ROYAL:
		road_mult = balance.royal_road_speed_multiplier
	elif rt == WorldGrid.ROAD_PAVED:
		road_mult = balance.paved_road_speed_multiplier
	var tech_mult := 1.0 + get_tech_speed_bonus()
	var ration_mult := (1.0 + get_effective_ration_speed_bonus()) if is_ration_buff_active() else 1.0
	var sat_mult := 1.0 + citizen_needs.productivity_bonus + (edicts.active_speed_bonus if edicts != null else 0.0)
	var mon_mult := 1.0 + float(_monument_bonuses.get("worker_speed", 0.0))
	return kingdom_focus.travel() * road_mult * tech_mult * ration_mult * sat_mult * mon_mult * environment.get_worker_speed_multiplier(self, cell)


# --- IN-PLACE WORKSHOP UPGRADE & CART TOGGLE ---

func can_upgrade_building(building_id: int) -> Dictionary:
	if not buildings.has(building_id):
		return {"ok": false, "has_upgrade": false, "unlocked": false, "is_upgrading": false, "cant_afford": false, "reason_fr": "Bâtiment introuvable", "target_data": null, "cost": {}}
	var b: BuildingInstance = buildings[building_id]
	if b.is_under_construction or b.data.category == BuildingData.Category.MONUMENT or b.data.upgrade_to_id == &"":
		return {"ok": false, "has_upgrade": false, "unlocked": false, "is_upgrading": false, "cant_afford": false, "reason_fr": "", "target_data": null, "cost": {}}
	var target_data := registry.get_building(b.data.upgrade_to_id)
	if target_data == null:
		return {"ok": false, "has_upgrade": false, "unlocked": false, "is_upgrading": false, "cant_afford": false, "reason_fr": "", "target_data": null, "cost": {}}

	if b.is_upgrading:
		return {
			"ok": false,
			"has_upgrade": true,
			"unlocked": true,
			"is_upgrading": true,
			"cant_afford": false,
			"reason_fr": "Amélioration déjà en cours",
			"target_data": target_data,
			"cost": b.upgrade_cost,
		}

	var tech_ok := is_tech_unlocked(b.data.upgrade_required_tech_id)
	if not tech_ok:
		var tech_name := registry.get_tech_display_name(b.data.upgrade_required_tech_id)
		return {
			"ok": false,
			"has_upgrade": true,
			"unlocked": false,
			"is_upgrading": false,
			"cant_afford": false,
			"reason_fr": "Recherche requise : %s" % tech_name,
			"target_data": target_data,
			"cost": b.data.upgrade_cost,
		}

	return {
		"ok": true,
		"has_upgrade": true,
		"unlocked": true,
		"is_upgrading": false,
		"cant_afford": false,
		"reason_fr": "",
		"target_data": target_data,
		"cost": b.data.upgrade_cost,
	}


func upgrade_building(building_id: int) -> bool:
	var check := can_upgrade_building(building_id)
	if not bool(check["ok"]):
		return false
	var b: BuildingInstance = buildings[building_id]
	var target_data: BuildingData = check["target_data"]
	var cost: Dictionary = check["cost"]
	# Physical upgrade: creates a logistics demand; workers deliver materials while building keeps producing,
	# then builders suspend production and perform the upgrade!
	b.is_upgrading = true
	b.upgrade_started_at = sim_time
	b.upgrade_target_id = target_data.id
	b.upgrade_cost = cost.duplicate()
	b.upgrade_paid = {}
	b.upgrade_progress = 0.0
	b.upgrade_time = maxf(2.0, target_data.build_time)
	sim_index.mark_buildings_changed()
	_dispatch_backoff.clear()
	_status_dirty = true
	economy_changed.emit()
	map_changed.emit()
	return true


func cancel_building_upgrade(building_id: int) -> bool:
	if not buildings.has(building_id):
		return false
	var b: BuildingInstance = buildings[building_id]
	if not b.is_upgrading:
		return false
	var recovered: Dictionary = b.upgrade_paid.duplicate()
	# Recall any builders working on this upgrade and cancel incoming deliveries for upgrade items
	_recall_builders_for_site(b.id)
	_cancel_in_transit_deliveries_to(b)
	b.is_upgrading = false
	b.upgrade_target_id = &""
	b.upgrade_cost.clear()
	b.upgrade_paid.clear()
	b.upgrade_progress = 0.0
	if not recovered.is_empty():
		spawn_salvage_pile(b.origin, recovered)
	sim_index.mark_buildings_changed()
	_status_dirty = true
	economy_changed.emit()
	map_changed.emit()
	return true


func get_building_upgrade_supply_breakdown(b: BuildingInstance) -> Dictionary:
	var out: Dictionary = {}
	if b == null or not b.is_upgrading:
		return out
	for key in b.upgrade_cost:
		var iid := StringName(key)
		var req := int(b.upgrade_cost[key])
		var deliv := b.get_upgrade_delivered(iid)
		var resv := b.get_reserved_count(iid)
		var in_tr := 0
		for w_id in workers:
			var w: WorkerAgent = workers[w_id]
			if not w.is_builder() and w.is_carrying_to_target() and w.target_building_id == b.id and w.carried_resource_id == iid:
				in_tr += maxi(1, w.carried_amount)
		var miss := maxi(0, req - deliv - resv)
		out[iid] = {
			"required": req,
			"delivered": deliv,
			"reserved": resv,
			"in_transit": in_tr,
			"missing": miss,
		}
	return out


func set_building_use_carts(building_id: int, enabled: bool) -> bool:
	if not buildings.has(building_id):
		return false
	if enabled and not are_carts_unlocked():
		return false
	var b: BuildingInstance = buildings[building_id]
	if b.data.worker_capacity <= 0:
		return false
	b.use_carts = enabled
	map_changed.emit()
	return true


func set_building_paused(building_id: int, paused: bool) -> bool:
	if not buildings.has(building_id):
		return false
	var b: BuildingInstance = buildings[building_id]
	if b.data.category == BuildingData.Category.MONUMENT and b.is_monument_complete():
		return false
	if b.data.category == BuildingData.Category.EXPLORATION and b.survey_completed:
		return false
	if b.is_paused == paused:
		return false
	b.is_paused = paused
	sim_index.mark_buildings_changed()
	_status_dirty = true
	if paused:
		_cancel_in_transit_deliveries_to(b)
		_cancel_loading_workers_from(b)
		_recall_builders_for_site(b.id)
	_update_building_statuses()
	map_changed.emit()
	return true


func _cancel_loading_workers_from(home_b: BuildingInstance) -> void:
	if home_b == null:
		return
	var storage_mult := get_workshop_storage_multiplier()
	var to_erase: Array[int] = []
	for w_id in workers:
		var w: WorkerAgent = workers[w_id]
		if not w.is_builder() and w.home_building_id == home_b.id and w.state == WorkerAgent.State.LOADING:
			var qty := maxi(1, w.carried_amount)
			var target_b: BuildingInstance = buildings.get(w.target_building_id, null)
			if target_b != null:
				target_b.release_reservation(w.carried_resource_id, qty)
			_refund_worker_cargo(home_b, w.carried_resource_id, qty, storage_mult)
			to_erase.append(w_id)
	for w_id in to_erase:
		workers.erase(w_id)
	if not to_erase.is_empty():
		sim_index.mark_workers_dirty()


func set_building_priority(building_id: int, new_priority: int) -> bool:
	if not buildings.has(building_id):
		return false
	var clamped := clampi(new_priority, BuildingInstance.Priority.LOW, BuildingInstance.Priority.HIGH)
	var b: BuildingInstance = buildings[building_id]
	if b.priority == clamped:
		return false
	b.priority = clamped
	sim_index.mark_priority_changed()
	map_changed.emit()
	return true


# --- PHASE 2: CONFIGURABLE WAREHOUSES, BUILDINGS & LOGISTICS ROUTES ---

func set_warehouse_mode(building_id: int, mode: int) -> bool:
	if not buildings.has(building_id):
		return false
	var b: BuildingInstance = buildings[building_id]
	if b.data.category != BuildingData.Category.STORAGE:
		return false
	b.logistics.warehouse_mode = clampi(mode, LogisticsConfigScript.WarehouseMode.BIDIRECTIONAL, LogisticsConfigScript.WarehouseMode.EXPORT_ONLY)
	sim_index.mark_consumers_changed()
	_dispatch_backoff.erase(building_id)
	map_changed.emit()
	return true


func apply_warehouse_preset(building_id: int, preset_id: StringName) -> bool:
	if not buildings.has(building_id):
		return false
	var b: BuildingInstance = buildings[building_id]
	if b.data.category != BuildingData.Category.STORAGE:
		return false
	b.logistics.apply_warehouse_preset(preset_id)
	sim_index.mark_consumers_changed()
	_dispatch_backoff.erase(building_id)
	map_changed.emit()
	return true


func set_building_distribution_mode(building_id: int, mode: int) -> bool:
	if not buildings.has(building_id):
		return false
	var b: BuildingInstance = buildings[building_id]
	b.logistics.distribution_mode = clampi(mode, LogisticsConfigScript.DistributionMode.AUTO, LogisticsConfigScript.DistributionMode.CUSTOM)
	_dispatch_backoff.erase(building_id)
	map_changed.emit()
	return true


func set_building_recipe(building_id: int, recipe_id: StringName) -> bool:
	if not buildings.has(building_id):
		return false
	var b: BuildingInstance = buildings[building_id]
	if recipe_id == &"":
		b.active_recipe = null
	else:
		var rec := registry.get_recipe(recipe_id)
		if rec == null or rec.building_id != b.data.id:
			return false
		if rec.required_tech_id != &"" and not is_tech_unlocked(rec.required_tech_id):
			return false
		b.active_recipe = rec
	b.is_working = false
	b.work_timer = 0.0
	b.work_progress = 0.0
	sim_index.mark_consumers_changed()
	_dispatch_backoff.erase(building_id)
	_status_dirty = true
	map_changed.emit()
	return true


func create_logistics_route(
	origin_id: int,
	destination_id: int,
	items: Array[StringName] = [],
	target_quantity: int = 0,
	priority: int = BuildingInstance.Priority.NORMAL,
	transport_mode: int = LogisticsRouteScript.TransportMode.AUTO,
	departure_condition: int = LogisticsRouteScript.DepartureCondition.IMMEDIATE
) -> Dictionary:
	if origin_id == destination_id:
		return {"ok": false, "reason_fr": "L'origine et la destination doivent être différentes.", "route": null}
	if not buildings.has(origin_id) or not buildings.has(destination_id):
		return {"ok": false, "reason_fr": "Bâtiment d'origine ou de destination introuvable.", "route": null}

	# Anti-circular transfer guard: reject direct reverse route carrying overlapping items!
	for r_id in logistics_routes:
		var existing: LogisticsRouteScript = logistics_routes[r_id]
		if existing.enabled and existing.origin_id == destination_id and existing.destination_id == origin_id:
			if _route_items_overlap(existing.items, items):
				return {"ok": false, "reason_fr": "Transfert circulaire interdit entre ces deux bâtiments.", "route": null}

	var r := LogisticsRouteScript.new(
		_next_route_id,
		origin_id,
		destination_id,
		items,
		target_quantity,
		priority,
		transport_mode,
		departure_condition
	)
	_next_route_id += 1
	logistics_routes[r.id] = r
	_index_route(r)
	_dispatch_backoff.erase(origin_id)
	map_changed.emit()
	return {"ok": true, "reason_fr": "", "route": r}


func remove_logistics_route(route_id: int) -> bool:
	if not logistics_routes.has(route_id):
		return false
	var r: LogisticsRouteScript = logistics_routes[route_id]
	logistics_routes.erase(route_id)
	if _routes_by_origin.has(r.origin_id):
		var arr: Array = _routes_by_origin[r.origin_id]
		arr.erase(route_id)
		if arr.is_empty():
			_routes_by_origin.erase(r.origin_id)
	map_changed.emit()
	return true


func get_routes_for_building(building_id: int) -> Array:
	var out: Array = []
	for r_id in logistics_routes:
		var r: LogisticsRouteScript = logistics_routes[r_id]
		if r.origin_id == building_id or r.destination_id == building_id:
			out.append(r)
	return out


func _index_route(r: LogisticsRouteScript) -> void:
	if not _routes_by_origin.has(r.origin_id):
		_routes_by_origin[r.origin_id] = [r.id]
	else:
		var arr: Array = _routes_by_origin[r.origin_id]
		if not arr.has(r.id):
			arr.append(r.id)


func _prune_routes_for_building(building_id: int) -> void:
	var to_remove: Array[int] = []
	for r_id in logistics_routes:
		var r: LogisticsRouteScript = logistics_routes[r_id]
		if r.origin_id == building_id or r.destination_id == building_id:
			to_remove.append(int(r_id))
	for r_id in to_remove:
		remove_logistics_route(r_id)
	for b_id in buildings:
		var b: BuildingInstance = buildings[b_id]
		b.logistics.prune_building_reference(building_id)


static func _route_items_overlap(a: Array[StringName], b: Array[StringName]) -> bool:
	if a.is_empty() or b.is_empty():
		return true
	for item_id in a:
		if b.has(item_id):
			return true
	return false


# --- MONUMENT QUERIES, UPGRADE & VICTORY ---

func get_building_count(building_id: StringName) -> int:
	sim_index.ensure_population(buildings)
	return int(sim_index.building_counts_by_type.get(building_id, 0))


func get_monument_building() -> BuildingInstance:
	var best_fallback: BuildingInstance = null
	var best_rank: int = -1
	for b_id in buildings:
		var b: BuildingInstance = buildings[b_id]
		if b.data.category == BuildingData.Category.MONUMENT:
			if b.data.id == active_monument_id:
				return b
			var rank := -1
			if b.data.id == DataRegistry.BUILDING_MASTABA:
				rank = 0
			elif b.data.id == DataRegistry.BUILDING_STEP_PYRAMID:
				rank = 1
			elif b.data.id == DataRegistry.BUILDING_GREAT_PYRAMID:
				rank = 2
			if rank > best_rank:
				best_rank = rank
				best_fallback = b
	return best_fallback


func can_upgrade_monument() -> bool:
	var monument := get_monument_building()
	if monument == null or not monument.is_monument_complete():
		return false
	if monument.data.upgrade_to_id == &"":
		return false
	if get_building_count(monument.data.upgrade_to_id) > 0:
		return false
	if not is_tech_unlocked(monument.data.upgrade_required_tech_id):
		return false
	return registry.get_building(monument.data.upgrade_to_id) != null


func upgrade_monument() -> BuildingInstance:
	if not can_upgrade_monument():
		return null
	var old_monument := get_monument_building()
	var next_id := old_monument.data.upgrade_to_id
	var next_data := registry.get_building(next_id)
	if next_data == null:
		return null

	# Keep the completed monument permanently standing on the map!
	# Find the nearest valid open pad around it for programmatic/test placement.
	var chosen := Vector2i(-1, -1)
	var base := old_monument.origin
	for ring in range(3, 28):
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if absi(dx) != ring and absi(dy) != ring:
					continue
				var cand := base + Vector2i(dx, dy)
				var chk := grid.can_place_building(next_data, cand, 0, "")
				if bool(chk["ok"]):
					chosen = cand
					break
			if chosen != Vector2i(-1, -1):
				break
		if chosen != Vector2i(-1, -1):
			break
	if chosen == Vector2i(-1, -1) and sector_manager != null and world_gen != null:
		world_gen.ensure_chunks_in_radius(base, 24.0, grid)
		sector_manager.reveal_circle(base, 22.0)
		for ring in range(3, 24):
			for dy in range(-ring, ring + 1):
				for dx in range(-ring, ring + 1):
					if absi(dx) != ring and absi(dy) != ring:
						continue
					var cand := base + Vector2i(dx, dy)
					var chk := grid.can_place_building(next_data, cand, 0, "")
					if bool(chk["ok"]):
						chosen = cand
						break
				if chosen != Vector2i(-1, -1):
					break
			if chosen != Vector2i(-1, -1):
				break
	if chosen == Vector2i(-1, -1):
		return null

	persisted_monument_delivered.clear()
	persisted_monument_tier = 0
	active_monument_id = next_id

	var new_monument := place_building(next_id, chosen, true, false)
	if new_monument != null:
		new_monument.tier_up_timer = 1.6
		_emit_monument_snapshot()
	return new_monument


func get_victory_summary() -> Dictionary:
	var monument := get_monument_building()
	var b_data := monument.data if monument != null else registry.get_monument_data(active_monument_id)
	return {
		"playtime_sec": sim_time,
		"unlocked_tech_count": get_unlocked_tech_count(),
		"total_tech_count": registry.get_all_tech_ids().size(),
		"lifetime_produced": lifetime_produced.duplicate(),
		"building_count": buildings.size(),
		"population": get_total_population(),
		"prosperity": int(round(prosperity.prosperity_score)) if prosperity != null else 0,
		"game_mode_fr": game_mode.get_display_name_fr() if game_mode != null else "Mode Standard",
		"raids_repelled": threats.total_raids_repelled if threats != null else 0,
		"expeditions_completed": river_logistics.total_expeditions_completed if river_logistics != null else 0,
		"cargo_shipped": river_logistics.total_cargo_shipped if river_logistics != null else 0,
		"achievements_unlocked": achievements.get_unlocked_count() if achievements != null else 0,
		"achievements_total": achievements.get_total_count() if achievements != null else 10,
		"monument_name_fr": b_data.display_name if b_data != null else "Grande Pyramide",
	}


func get_monument_snapshot() -> Dictionary:
	var monument := get_monument_building()
	var b_data := monument.data if monument != null else registry.get_monument_data(active_monument_id)
	var delivered: Dictionary = monument.delivered_items.duplicate() if monument != null else persisted_monument_delivered.duplicate()
	var tier := monument.tier if monument != null else persisted_monument_tier
	var max_tier := b_data.tier_requirements.size() if b_data != null else 3
	var current_reqs: Dictionary = {}
	if b_data != null and not b_data.tier_requirements.is_empty():
		current_reqs = b_data.tier_requirements[mini(tier, b_data.tier_requirements.size() - 1)].duplicate()
	var tier_name := ""
	if b_data != null and not b_data.tier_names.is_empty():
		tier_name = b_data.tier_names[clampi(tier, 0, b_data.tier_names.size() - 1)]

	var is_complete := tier >= max_tier and max_tier > 0
	var ratio := 1.0
	if not is_complete:
		var achieved := 0
		var needed := 0
		for key in current_reqs:
			var item_id := StringName(key)
			var req_qty := int(current_reqs[key])
			needed += req_qty
			achieved += mini(int(delivered.get(item_id, 0)), req_qty)
		ratio = clampf(float(achieved) / float(maxi(needed, 1)), 0.0, 1.0)

	var total_del := 0
	for key in delivered:
		total_del += int(delivered[key])

	var next_monument_name := ""
	var next_monument_tech_name := ""
	if b_data != null and b_data.upgrade_to_id != &"":
		var next_data := registry.get_building(b_data.upgrade_to_id)
		if next_data != null:
			next_monument_name = next_data.display_name
		if b_data.upgrade_required_tech_id != &"":
			next_monument_tech_name = registry.get_tech_display_name(b_data.upgrade_required_tech_id)

	return {
		"monument_id": b_data.id if b_data != null else active_monument_id,
		"monument_name_fr": b_data.display_name if b_data != null else "Chantier du Mastaba",
		"delivered_items": delivered,
		"current_requirements": current_reqs,
		"tier": tier,
		"max_tier": max_tier,
		"tier_name_fr": tier_name,
		"is_placed": monument != null,
		"is_complete": is_complete,
		"is_victory_monument": b_data.is_victory_monument if b_data != null else false,
		"victory_achieved": victory_achieved_flag,
		"can_upgrade": can_upgrade_monument(),
		"next_monument_name_fr": next_monument_name,
		"next_monument_tech_name_fr": next_monument_tech_name,
		"progress_ratio": ratio,
		"total_delivered": total_del,
	}


func get_building_inspection_snapshot(building_id: int) -> Dictionary:
	if not buildings.has(building_id):
		return {}
	var b: BuildingInstance = buildings[building_id]
	var target_sec := b.survey_target_sector
	var survey_names: Array[String] = []
	if sector_manager != null:
		var targets := b.survey_target_sectors
		if targets.is_empty() and target_sec != Vector2i(-1, -1):
			targets = [target_sec]
		for sc in targets:
			if sc != Vector2i(-1, -1):
				survey_names.append(sector_manager.get_sector_name_fr(sc))
	var survey_name := ", ".join(survey_names) if not survey_names.is_empty() else (sector_manager.get_sector_name_fr(target_sec) if (sector_manager != null and target_sec != Vector2i(-1, -1)) else "")
	var survey_ring := sector_manager.get_sector_ring(target_sec) if (sector_manager != null and target_sec != Vector2i(-1, -1)) else 0
	var deposit_totals: Dictionary = {"remaining": -1, "max_total": -1, "tile_count": 0}
	if b.data.placement_mode == BuildingData.PlacementMode.NEAR_OR_ON_DEPOSIT and b.data.required_deposit_id != &"":
		deposit_totals = grid.get_connected_deposit_totals(b.occupied_cells, b.data.required_deposit_id)
	var is_done_monument := (b.data.category == BuildingData.Category.MONUMENT and b.is_monument_complete())
	var is_done_obelisk := (b.data.category == BuildingData.Category.EXPLORATION and b.survey_completed)
	var incoming_cnt := 0 if (is_done_monument or is_done_obelisk) else _count_workers_heading_to(building_id)
	var rate_per_min := 0.0 if (is_done_monument or is_done_obelisk) else b.get_throughput_per_minute(sim_time)
	return {
		"id": b.id,
		"building": b,
		"active_workers": _count_workers_for_home(building_id),
		"worker_capacity": b.data.worker_capacity,
		"incoming_workers": incoming_cnt,
		"throughput_per_min": rate_per_min,
		"storage_multiplier": get_workshop_storage_multiplier(),
		"production_speed_multiplier": get_building_production_speed_multiplier(b),
		"load_time_multiplier": get_load_time_multiplier(),
		"ration_buff_active": is_ration_buff_active(),
		"ration_buff_remaining": ration_buff_timer,
		"effective_ration_bonus": get_effective_ration_speed_bonus(),
		"tech_speed_bonus": get_tech_speed_bonus(),
		"carts_unlocked": are_carts_unlocked(),
		"use_carts": b.use_carts,
		"is_paused": b.is_paused,
		"priority": b.priority,
		"cart_capacity": balance.cart_carry_capacity,
		"upgrade_check": can_upgrade_building(building_id),
		"survey_target_name_fr": survey_name,
		"survey_target_names_fr": survey_names,
		"survey_ring": survey_ring,
		"survey_progress_ratio": b.get_survey_progress_ratio(),
		"survey_completed": b.survey_completed,
		"deposit_remaining": int(deposit_totals["remaining"]),
		"deposit_max": int(deposit_totals["max_total"]),
		"deposit_tiles": int(deposit_totals["tile_count"]),
		"housing_provided": b.data.housing_capacity + get_urban_housing_bonus() if b.data.housing_capacity > 0 and (b.data.category == BuildingData.Category.HOUSING and b.road_connected and not b.is_paused and not b.is_under_construction) else 0,
		"population_snapshot": get_population_snapshot(),
		"is_under_construction": b.is_under_construction,
		"construction_progress": b.construction_progress,
		"construction_funded": b.is_construction_funded(),
		"construction_cost": b.construction_cost.duplicate(),
		"construction_paid": b.construction_paid.duplicate(),
		"construction_funding_ratio": b.get_construction_funding_ratio(),
		"is_upgrading": b.is_upgrading,
		"upgrade_target_name_fr": registry.get_building(b.upgrade_target_id).display_name if (b.is_upgrading and registry.get_building(b.upgrade_target_id) != null) else "",
		"upgrade_funded": b.is_upgrade_funded(),
		"upgrade_progress": b.upgrade_progress,
		"upgrade_funding_ratio": b.get_upgrade_funding_ratio(),
		"upgrade_supply": get_building_upgrade_supply_breakdown(b),
		"assigned_builders": _count_builders_for_site(b.id),
		"max_builders": MAX_BUILDERS_PER_SITE,
	}


# --- EXPLORATION COMPASS HINTS (DATA-DRIVEN FROM UNLOCKED TECHS) ---

func get_active_compass_hints() -> Array[Dictionary]:
	var hints: Array[Dictionary] = []
	if sector_manager == null:
		return hints

	var hinted_items: Array[StringName] = []
	for tid in unlocked_techs:
		if not unlocked_techs[tid]:
			continue
		var tech := registry.get_tech(StringName(tid))
		if tech == null:
			continue
		for dep_id in tech.reveals_deposit_hints:
			if not hinted_items.has(dep_id):
				hinted_items.append(dep_id)

	if hinted_items.is_empty():
		return hints

	var discovered := sector_manager.get_discovered_sectors()
	var hidden := sector_manager.get_undiscovered_sectors()
	if discovered.is_empty() or hidden.is_empty():
		return hints

	for item_id in hinted_items:
		# Find all hidden sectors containing this deposit.
		var best_hidden := Vector2i(-1, -1)
		var best_from := Vector2i(-1, -1)
		var best_dist_sq := 999999
		for h_sec in hidden:
			var deps := sector_manager.get_sector_deposits(grid, h_sec)
			if not deps.has(item_id):
				continue
			for d_sec in discovered:
				var dx := h_sec.x - d_sec.x
				var dy := h_sec.y - d_sec.y
				var dsq := dx * dx + dy * dy
				if dsq < best_dist_sq:
					best_dist_sq = dsq
					best_hidden = h_sec
					best_from = d_sec

		if best_hidden == Vector2i(-1, -1):
			continue

		var from_rect := sector_manager.get_sector_world_rect(best_from)
		var target_rect := sector_manager.get_sector_world_rect(best_hidden)
		var dir_vec := (target_rect.get_center() - from_rect.get_center()).normalized()
		# Place compass marker cleanly just inside the fog edge facing the discovered sector!
		var step_sec := Vector2i(
			best_from.x + signi(best_hidden.x - best_from.x),
			best_from.y + signi(best_hidden.y - best_from.y)
		)
		if not sector_manager.is_valid_sector(step_sec) or sector_manager.is_sector_discovered(step_sec):
			# Step cardinally toward target.
			var cand_x := Vector2i(best_from.x + signi(best_hidden.x - best_from.x), best_from.y)
			var cand_y := Vector2i(best_from.x, best_from.y + signi(best_hidden.y - best_from.y))
			if sector_manager.is_valid_sector(cand_x) and not sector_manager.is_sector_discovered(cand_x):
				step_sec = cand_x
			elif sector_manager.is_valid_sector(cand_y) and not sector_manager.is_sector_discovered(cand_y):
				step_sec = cand_y
			else:
				step_sec = best_hidden

		var edge_rect := sector_manager.get_sector_world_rect(step_sec)
		var border_pt := from_rect.get_center().lerp(edge_rect.get_center(), 0.62)
		border_pt.x = clampf(border_pt.x, edge_rect.position.x + 76.0, edge_rect.end.x - 76.0)
		border_pt.y = clampf(border_pt.y, edge_rect.position.y + 76.0, edge_rect.end.y - 76.0)

		var dir_fr := _format_compass_dir_fr(best_hidden - best_from)
		var short_ore := _short_ore_label_fr(item_id)
		hints.append({
			"item_id": item_id,
			"target_sector": best_hidden,
			"edge_sector": step_sec,
			"border_world_pos": border_pt,
			"direction": dir_vec,
			"direction_fr": dir_fr,
			"label_fr": "%s détecté (%s)" % [short_ore, dir_fr],
		})

	return hints


func _format_compass_dir_fr(delta: Vector2i) -> String:
	var ns := "Nord" if delta.y < 0 else ("Sud" if delta.y > 0 else "")
	var ew := "Est" if delta.x > 0 else ("Ouest" if delta.x < 0 else "")
	if not ns.is_empty() and not ew.is_empty():
		return "%s-%s" % [ns, ew]
	if not ns.is_empty():
		return ns
	if not ew.is_empty():
		return ew
	return "Proche"


func _short_ore_label_fr(item_id: StringName) -> String:
	match item_id:
		DataRegistry.ITEM_COPPER_ORE:
			return "Cuivre"
		DataRegistry.ITEM_TIN_ORE:
			return "Étain"
		DataRegistry.ITEM_GOLD_ORE:
			return "Or"
	return registry.get_item_display_name(item_id)


# --- PLACEMENT & ERASURE WITH BUILD COSTS & 100% REFUNDS ---

func can_place_road(cell: Vector2i, road_type: StringName = WorldGrid.ROAD_DIRT) -> Dictionary:
	if not is_road_unlocked(road_type):
		var req_tech := registry.get_required_tech_for_road(road_type)
		return {"ok": false, "reason_fr": "Recherche requise : %s" % registry.get_tech_display_name(req_tech), "is_upgrade": false, "cant_afford": false}

	var grid_check := grid.can_place_road(cell, road_type)
	if not grid_check["ok"]:
		grid_check["cant_afford"] = false
		return grid_check

	var existing_road: StringName = grid_check.get("existing_road", &"")
	var cost := registry.get_road_upgrade_cost(existing_road, road_type)
	if not cost.is_empty() and not can_afford_local(cost, cell):
		return {"ok": false, "reason_fr": "Matériaux non accessibles localement : %s" % format_cost_fr(cost), "is_upgrade": grid_check["is_upgrade"], "cant_afford": true}

	grid_check["cant_afford"] = false
	grid_check["effective_cost"] = cost
	return grid_check


func place_road(cell: Vector2i, road_type: StringName = WorldGrid.ROAD_DIRT, charge_cost: bool = true) -> bool:
	var check := can_place_road(cell, road_type) if charge_cost else grid.can_place_road(cell, road_type)
	if not check["ok"]:
		return false
	if charge_cost:
		var existing_road: StringName = check.get("existing_road", &"")
		var cost := registry.get_road_upgrade_cost(existing_road, road_type)
		if not cost.is_empty() and not spend_cost_local(cost, cell):
			return false
	grid.set_road(cell, road_type)
	_mark_network_dirty()
	road_changed.emit(cell, true)
	map_changed.emit()
	return true


func can_place_building(building_id: StringName, origin: Vector2i, check_economy: bool = true) -> Dictionary:
	var b_data := registry.get_building(building_id)
	if b_data == null:
		return {"ok": false, "reason_fr": "Bâtiment inconnu", "cant_afford": false}
	if check_economy and not is_building_unlocked(building_id):
		for step in OPENING_STEPS:
			if step[2] == building_id:
				return {"ok": false, "reason_fr": "Produisez %d × %s" % [step[1], registry.get_item_display_name(step[0])], "cant_afford": false}
		var pre_mon := get_monument_prerequisite_id(building_id)
		if pre_mon != &"" and not is_monument_completed(pre_mon):
			var pre_data := registry.get_building(pre_mon)
			var pre_name := pre_data.display_name if pre_data != null else String(pre_mon)
			return {"ok": false, "reason_fr": "Achevez d'abord : %s" % pre_name, "cant_afford": false}
		return {"ok": false, "reason_fr": "Recherche requise : %s" % registry.get_tech_display_name(b_data.required_tech_id), "cant_afford": false}

	var dep_name := ""
	if b_data.required_deposit_id != &"":
		dep_name = registry.get_item_display_name(b_data.required_deposit_id)
	var existing_cnt := get_building_count(building_id) if b_data.max_count > 0 else 0
	var grid_check := grid.can_place_building(b_data, origin, existing_cnt, dep_name)
	if not grid_check["ok"]:
		grid_check["cant_afford"] = false
		return grid_check

	# Prevent player buildings from overlapping (or crowding within 1 tile of) active Bandit Camps or POIs.
	var b_rect := Rect2i(origin, b_data.footprint)
	if threats != null:
		for cid in threats.bandit_camps:
			var camp: Dictionary = threats.bandit_camps[cid]
			if bool(camp.get("neutralized", false)):
				continue
			var c_orig: Vector2i = camp["cell"]
			var camp_excl := Rect2i(c_orig - Vector2i(1, 1), ThreatDefenseSystemScript.CAMP_FOOTPRINT + Vector2i(2, 2))
			if b_rect.intersects(camp_excl):
				return {"ok": false, "reason_fr": "Trop proche d'un camp de bandits", "cant_afford": false}
	if exploration_pois != null:
		for pid in exploration_pois.pois:
			var p: Dictionary = exploration_pois.pois[pid]
			var p_cell: Vector2i = p["cell"]
			var poi_excl := Rect2i(p_cell - Vector2i(1, 1), Vector2i(3, 3))
			if b_rect.intersects(poi_excl):
				return {"ok": false, "reason_fr": "Trop proche d'un lieu d'exploration", "cant_afford": false}

	if check_economy and not can_afford(building_cost(building_id)):
		# Foundations can always be laid even without full materials; construction finishes once funded!
		if b_data.requires_worker_construction():
			grid_check["cant_afford"] = true
			grid_check["missing_cost"] = _compute_missing_cost(building_cost(building_id))
			return grid_check
		return {"ok": false, "reason_fr": "Coût insuffisant : %s" % format_cost_fr(building_cost(building_id)), "cant_afford": true}

	grid_check["cant_afford"] = false
	grid_check["missing_cost"] = {}
	return grid_check


func _compute_missing_cost(cost: Dictionary) -> Dictionary:
	var missing: Dictionary = {}
	for key in cost:
		var item_id := StringName(key)
		var req := int(cost[key])
		var have := get_global_stock(item_id)
		if have < req:
			missing[item_id] = req - have
	return missing


func place_building(building_id: StringName, origin: Vector2i, animate_pop: bool = true, charge_cost: bool = true, instant_build: bool = false) -> BuildingInstance:
	var check := can_place_building(building_id, origin, charge_cost)
	if not check["ok"]:
		return null

	var b_data := registry.get_building(building_id)
	var use_construction := (not instant_build) and b_data.requires_worker_construction()
	# Authorized exception: instant_build=true is only used by world initialization & automated tests.
	if not use_construction and charge_cost and not spend_cost(building_cost(building_id)):
		return null

	var b := BuildingInstance.new(_next_building_id, b_data, origin, sim_time)
	_next_building_id += 1
	if not animate_pop:
		b.pop_anim_timer = 0.0

	if use_construction:
		b.is_under_construction = true
		b.construction_progress = 0.0
		b.construction_time = maxf(1.5, b_data.build_time)
		b.construction_cost = building_cost(building_id).duplicate()
		b.construction_paid = {}
		if not charge_cost or building_cost(building_id).is_empty():
			b.construction_paid = building_cost(building_id).duplicate()
	else:
		b.is_under_construction = false
		b.construction_progress = 1.0
		b.construction_cost = building_cost(building_id).duplicate()
		b.construction_paid = building_cost(building_id).duplicate()
		if b.data.id == DataRegistry.BUILDING_RIVER_PORT:
			reveal_opposite_bank_from_port(b)

	var is_main_monument := (
		b_data.id == DataRegistry.BUILDING_MASTABA
		or b_data.id == DataRegistry.BUILDING_STEP_PYRAMID
		or b_data.id == DataRegistry.BUILDING_GREAT_PYRAMID
	)
	if is_main_monument:
		if b_data.id == active_monument_id and (persisted_monument_tier > 0 or not persisted_monument_delivered.is_empty()):
			b.delivered_items = persisted_monument_delivered.duplicate()
			b.tier = persisted_monument_tier
		else:
			persisted_monument_delivered.clear()
			persisted_monument_tier = 0
		active_monument_id = b_data.id
	elif b_data.category == BuildingData.Category.EXPLORATION:
		var targets := sector_manager.find_obelisk_target_sectors(
			b.occupied_cells,
			balance.obelisk_cardinal_reveal_radius,
			balance.obelisk_diagonal_reveal_radius
		)
		var target_sec: Vector2i = targets[0] if not targets.is_empty() else (check.get("target_sector", Vector2i(-1, -1)) as Vector2i)
		if target_sec != Vector2i(-1, -1) and not targets.has(target_sec):
			targets.insert(0, target_sec)
		b.survey_target_sectors = targets
		b.survey_target_sector = target_sec
		if not targets.is_empty():
			var ring := sector_manager.get_sector_ring(target_sec)
			b.survey_requirements = balance.get_obelisk_survey_cost(ring)
			b.survey_completed = false
		else:
			b.survey_requirements = {}
			b.survey_completed = true

	buildings[b.id] = b
	grid.occupy_building(b.id, b.occupied_cells)
	if b.is_shared_warehouse() and not b.is_under_construction:
		_sync_shared_warehouses()
	if b_data.category == BuildingData.Category.RESEARCH and not b.is_under_construction:
		_sync_research_buildings()
	if b_data.id == DataRegistry.BUILDING_ROYAL_DEPOT and not b.is_under_construction:
		commissions.sync_royal_depots(self)
	sim_index.mark_buildings_changed()
	sim_index.extractor_has_deposit.erase(b.id)
	_status_dirty = true
	_mark_network_dirty()

	building_placed.emit(b)
	if is_main_monument and b_data.id != DataRegistry.BUILDING_MASTABA:
		b.tier_up_timer = 1.6
		monument_upgraded.emit(b)
	if b_data.category == BuildingData.Category.MONUMENT:
		_emit_monument_snapshot()
	map_changed.emit()
	return b


func can_clear_decor(cell: Vector2i) -> Dictionary:
	if not grid.is_in_bounds(cell):
		return {"ok": false, "reason_fr": "Hors de la zone de jeu", "kind": &""}
	if sector_manager != null and not sector_manager.is_cell_discovered(cell):
		return {"ok": false, "reason_fr": "Secteur voilé", "kind": &""}
	if not grid.has_decor(cell):
		return {"ok": false, "reason_fr": "Aucun obstacle à défricher", "kind": &""}
	return {"ok": true, "reason_fr": "", "kind": grid.get_decor_kind(cell)}


func clear_decor_at(cell: Vector2i) -> bool:
	var check := can_clear_decor(cell)
	if not bool(check["ok"]):
		return false
	var removed := grid.remove_decor(cell)
	if removed.is_empty():
		return false
	var kind := StringName(removed.get("kind", &""))
	decor_cleared.emit(cell, kind, grid.cell_to_world_center(cell))
	map_changed.emit()
	return true


func get_bank_for_cell(cell: Vector2i) -> int:
	if world_gen == null:
		return 0
	return world_gen.get_bank_for_cell(cell)


static func get_bank_name_fr(bank: int) -> String:
	return "Rive Ouest" if bank == 1 else "Rive Est"


func get_warehouse_pool_for_bank(bank: int) -> Dictionary:
	return west_warehouse_pool if bank == 1 else shared_warehouse_pool


func get_shared_warehouse_count() -> int:
	var cnt := 0
	for b_id in buildings:
		var b: BuildingInstance = buildings[b_id]
		if b.is_shared_warehouse() and not b.is_under_construction:
			cnt += 1
	return cnt


func get_shared_warehouse_count_on_bank(bank: int) -> int:
	var cnt := 0
	for b_id in buildings:
		var b: BuildingInstance = buildings[b_id]
		if b.is_shared_warehouse() and not b.is_under_construction and get_bank_for_cell(b.origin) == bank:
			cnt += 1
	return cnt


func reveal_opposite_bank_from_port(port_building: BuildingInstance) -> void:
	if port_building == null or world_gen == null or grid == null or sector_manager == null:
		return
	var landing := world_gen.find_opposite_bank_landing_cell(grid, port_building.origin)
	world_gen.ensure_chunks_in_radius(landing, 16.0, grid)
	sector_manager.reveal_circle(landing, 14.0)
	map_changed.emit()


func cross_nile_from_port(port_id: int) -> Dictionary:
	if not buildings.has(port_id) or world_gen == null or grid == null:
		return {"ok": false, "reason_fr": "Port fluvial introuvable."}
	var port: BuildingInstance = buildings[port_id]
	if port.data.id != DataRegistry.BUILDING_RIVER_PORT or port.is_under_construction:
		return {"ok": false, "reason_fr": "Port fluvial opérationnel requis pour traverser le Nil."}
	var from_bank := get_bank_for_cell(port.origin)
	var dest_bank := 1 - from_bank

	# Prefer landing cleanly beside an operational River Port on the opposite bank if one exists!
	var best_port: BuildingInstance = null
	var best_dist := INF
	for b_id in buildings:
		var b: BuildingInstance = buildings[b_id]
		if b.data.id == DataRegistry.BUILDING_RIVER_PORT and not b.is_under_construction and get_bank_for_cell(b.origin) == dest_bank:
			var d := b.get_world_center().distance_to(port.get_world_center())
			if d < best_dist:
				best_dist = d
				best_port = b

	var landing_cell := world_gen.find_opposite_bank_landing_cell(grid, port.origin)
	if best_port != null:
		var adj_found := false
		for c in best_port.occupied_cells:
			for dir in WorldGrid.CARDINAL_DIRS:
				var nb := c + dir
				if grid.is_in_bounds(nb) and not grid.is_water(nb) and not grid.is_rock(nb) and not grid.has_building(nb) and not grid.is_blocking_decor(nb):
					landing_cell = nb
					adj_found = true
					break
			if adj_found:
				break

	world_gen.ensure_chunks_in_radius(landing_cell, 16.0, grid)
	if sector_manager != null:
		sector_manager.reveal_circle(landing_cell, 12.0)
	var land_pos := grid.cell_to_world_center(landing_cell)
	nile_crossed.emit(land_pos, dest_bank)
	map_changed.emit()
	return {
		"ok": true,
		"world_pos": land_pos,
		"cell": landing_cell,
		"bank": dest_bank,
		"bank_name_fr": get_bank_name_fr(dest_bank),
	}


func _get_shared_min_reserve(item_id: StringName) -> int:
	var best := 0
	for b_id in buildings:
		var b: BuildingInstance = buildings[b_id]
		if b.is_shared_warehouse() and not b.is_under_construction:
			var r := int(b.logistics.min_reserve.get(item_id, 0))
			if r > best:
				best = r
	return best


## Each warehouse provides access to the same research-based capacity.
func _sync_shared_warehouses() -> void:
	_refresh_monument_bonuses()
	shared_warehouse_capacity = 100
	for tid in unlocked_techs:
		if unlocked_techs[tid]:
			var tech := registry.get_tech(tid)
			if tech != null:
				shared_warehouse_capacity = maxi(shared_warehouse_capacity, tech.warehouse_capacity)
	shared_warehouse_capacity += int(_monument_bonuses.get("warehouse_cap", 0))
	var east_whs: Array[BuildingInstance] = []
	var west_whs: Array[BuildingInstance] = []
	var east_resv: Array[Dictionary] = []
	var west_resv: Array[Dictionary] = []
	for b_id in buildings:
		var b: BuildingInstance = buildings[b_id]
		if b.is_shared_warehouse() and not b.is_under_construction:
			if get_bank_for_cell(b.origin) == 1:
				west_whs.append(b)
				west_resv.append(b.incoming_reserved)
			else:
				east_whs.append(b)
				east_resv.append(b.incoming_reserved)
	var reserve_cb := Callable(self, "_get_shared_min_reserve")
	for pair in [[east_whs, shared_warehouse_pool, east_resv], [west_whs, west_warehouse_pool, west_resv]]:
		var wh_list: Array[BuildingInstance] = pair[0]
		var pool: Dictionary = pair[1]
		var resv_list: Array[Dictionary] = pair[2]
		for wh in wh_list:
			if not is_same(wh.input_storage, pool):
				for k in wh.input_storage:
					var iid := StringName(k)
					var q := int(wh.input_storage[k])
					if q > 0:
						pool[iid] = int(pool.get(iid, 0)) + q
				wh.input_storage = pool
			wh.shared_storage_cap = shared_warehouse_capacity
			wh.shared_reserve_lookup = reserve_cb
			wh.shared_incoming = resv_list
	BuildingInstance.storage_mutation_version += 1
	sim_index.mark_buildings_changed()


func get_building_dismantle_recovery(b: BuildingInstance) -> Dictionary:
	var out: Dictionary = {}
	if b == null:
		return out
	if b.is_under_construction:
		var ratio_f := clampf(balance.foundation_cancel_recovery_ratio, 0.0, 1.0)
		for k in b.construction_paid:
			var iid := StringName(k)
			var qty := int(floor(float(int(b.construction_paid[k])) * ratio_f))
			if qty > 0:
				out[iid] = int(out.get(iid, 0)) + qty
	else:
		var ratio_b := clampf(balance.finished_building_recovery_ratio, 0.0, 1.0)
		for k in b.construction_cost:
			var iid := StringName(k)
			var qty := int(floor(float(int(b.construction_cost[k])) * ratio_b))
			if qty > 0:
				out[iid] = int(out.get(iid, 0)) + qty
		# Shared Anno-style warehouses keep their bank's pool alive in the remaining warehouses on that bank!
		# Only dump the bank's pool if this is the LAST operational warehouse on that bank.
		var include_input_storage := true
		if b.is_shared_warehouse() and get_shared_warehouse_count_on_bank(get_bank_for_cell(b.origin)) > 1:
			include_input_storage = false
		if include_input_storage:
			for k in b.input_storage:
				var iid := StringName(k)
				var qty := int(b.input_storage[k])
				if qty > 0:
					out[iid] = int(out.get(iid, 0)) + qty
		for k in b.output_storage:
			var iid := StringName(k)
			var qty := int(b.output_storage[k])
			if qty > 0:
				out[iid] = int(out.get(iid, 0)) + qty
		if b.is_upgrading:
			for k in b.upgrade_paid:
				var iid := StringName(k)
				var qty := int(b.upgrade_paid[k])
				if qty > 0:
					out[iid] = int(out.get(iid, 0)) + qty
	return out


func erase_at_cell(cell: Vector2i, refund: bool = true) -> bool:
	if not grid.is_in_bounds(cell):
		return false

	if grid.has_road(cell):
		var prev_type := grid.get_road_type(cell)
		grid.clear_road(cell)
		if refund:
			var r_cost := registry.get_road_build_cost(prev_type)
			var ratio_r := clampf(balance.road_dismantle_recovery_ratio, 0.0, 1.0)
			var recovered_r: Dictionary = {}
			for k in r_cost:
				var q := int(floor(float(int(r_cost[k])) * ratio_r))
				if q > 0:
					recovered_r[StringName(k)] = q
			if not recovered_r.is_empty():
				spawn_salvage_pile(cell, recovered_r)
		_mark_network_dirty()
		road_changed.emit(cell, false)
		map_changed.emit()
		return true

	var b_id := grid.get_building_id_at(cell)
	if b_id != -1:
		return remove_building(b_id, refund)

	return false


func can_relocate_building_start(building_id: int) -> Dictionary:
	if not buildings.has(building_id):
		return {"ok": false, "reason_fr": "Bâtiment introuvable."}
	var b: BuildingInstance = buildings[building_id]
	if b.data.category == BuildingData.Category.MONUMENT:
		return {"ok": false, "reason_fr": "Les monuments principaux ne peuvent pas être déplacés."}
	if b.is_under_construction:
		return {"ok": false, "reason_fr": "Impossible de déplacer un chantier en cours de construction."}
	if b.is_upgrading:
		return {"ok": false, "reason_fr": "Impossible de déplacer un bâtiment en cours d'amélioration."}
	return {"ok": true, "reason_fr": ""}


func can_relocate_building(building_id: int, new_origin: Vector2i) -> Dictionary:
	var start_check := can_relocate_building_start(building_id)
	if not bool(start_check["ok"]):
		return start_check
	var b: BuildingInstance = buildings[building_id]
	if new_origin == b.origin:
		return {"ok": false, "reason_fr": "Déjà à cet emplacement."}
	# Temporarily vacate current cells so nudging a building by 1 tile works seamlessly!
	grid.release_building(b.occupied_cells)
	var existing_count := 0
	var dep_name := registry.get_item_display_name(b.data.required_deposit_id) if b.data.required_deposit_id != &"" else ""
	var grid_check := grid.can_place_building(b.data, new_origin, existing_count, dep_name)
	grid.occupy_building(b.id, b.occupied_cells)
	if not bool(grid_check["ok"]):
		return grid_check
	return {"ok": true, "reason_fr": ""}


func relocate_building(building_id: int, new_origin: Vector2i) -> bool:
	var check := can_relocate_building(building_id, new_origin)
	if not bool(check["ok"]):
		return false
	var b: BuildingInstance = buildings[building_id]
	var old_center := b.get_world_center()
	var storage_mult := get_workshop_storage_multiplier()

	# Safely recall workers in transit to/from this building with ZERO resource loss or duplication.
	var to_remove: Array[int] = []
	for w_id in workers:
		var w: WorkerAgent = workers[w_id]
		if w.is_builder():
			if w.target_building_id == building_id or w.home_building_id == building_id:
				to_remove.append(w_id)
			continue
		var carried_qty := maxi(1, w.carried_amount)
		if w.home_building_id == building_id:
			if w.is_carrying_to_target():
				if buildings.has(w.target_building_id):
					var target_b: BuildingInstance = buildings[w.target_building_id]
					target_b.release_reservation(w.carried_resource_id, carried_qty)
				_refund_worker_cargo(b, w.carried_resource_id, carried_qty, storage_mult)
			to_remove.append(w_id)
		elif w.target_building_id == building_id:
			if w.is_carrying_to_target():
				b.release_reservation(w.carried_resource_id, carried_qty)
				if buildings.has(w.home_building_id):
					var home_b: BuildingInstance = buildings[w.home_building_id]
					_refund_worker_cargo(home_b, w.carried_resource_id, carried_qty, storage_mult)
			to_remove.append(w_id)
	for w_id in to_remove:
		workers.erase(w_id)

	grid.release_building(b.occupied_cells)
	b.origin = new_origin
	b.occupied_cells = b.data.get_occupied_cells(new_origin)
	grid.occupy_building(b.id, b.occupied_cells)
	b.pop_anim_timer = 0.28

	sim_index.mark_buildings_changed()
	sim_index.mark_consumers_changed()
	sim_index.mark_workers_dirty()
	sim_index.extractor_has_deposit.erase(b.id)
	_dispatch_backoff.erase(b.id)
	_status_dirty = true
	_mark_network_dirty()
	_refresh_road_network()

	building_relocated.emit(b, old_center)
	economy_changed.emit()
	map_changed.emit()
	return true


func remove_building(building_id: int, refund: bool = true) -> bool:
	if not buildings.has(building_id):
		return false

	var b: BuildingInstance = buildings[building_id]
	river_logistics.on_building_removed(self, building_id)
	trade.on_building_removed(building_id)
	var center := b.get_world_center()
	var was_monument := (b.data.category == BuildingData.Category.MONUMENT and b.data.id == active_monument_id)
	if was_monument:
		persisted_monument_delivered = b.delivered_items.duplicate()
		persisted_monument_tier = b.tier

	var salvage_items: Dictionary = {}
	if refund:
		salvage_items = get_building_dismantle_recovery(b)

	var storage_mult := get_workshop_storage_multiplier()
	var to_remove: Array[int] = []
	for w_id in workers:
		var w: WorkerAgent = workers[w_id]
		if w.is_builder():
			if w.target_building_id == building_id or w.home_building_id == building_id:
				to_remove.append(w_id)
			continue
		var carried_qty := maxi(1, w.carried_amount)
		if w.home_building_id == building_id:
			if w.is_carrying_to_target() and buildings.has(w.target_building_id):
				var target_b: BuildingInstance = buildings[w.target_building_id]
				target_b.release_reservation(w.carried_resource_id, carried_qty)
			to_remove.append(w_id)
		elif w.target_building_id == building_id:
			if w.is_carrying_to_target():
				if buildings.has(w.home_building_id):
					var home_b: BuildingInstance = buildings[w.home_building_id]
					_refund_worker_cargo(home_b, w.carried_resource_id, carried_qty, storage_mult)
				to_remove.append(w_id)
	for w_id in to_remove:
		workers.erase(w_id)

	grid.release_building(b.occupied_cells)
	buildings.erase(building_id)
	if b.is_shared_warehouse() and not b.is_under_construction:
		var b_bank := get_bank_for_cell(b.origin)
		if get_shared_warehouse_count_on_bank(b_bank) <= 0:
			get_warehouse_pool_for_bank(b_bank).clear()
		_sync_shared_warehouses()
	if not salvage_items.is_empty():
		spawn_salvage_pile(b.origin, salvage_items)
	_prune_routes_for_building(building_id)
	sim_index.mark_buildings_changed()
	sim_index.mark_workers_dirty()
	sim_index.extractor_has_deposit.erase(building_id)
	_status_dirty = true
	_mark_network_dirty()

	building_removed.emit(building_id, center)
	if was_monument:
		_sync_shared_warehouses()
		_emit_monument_snapshot()
	map_changed.emit()
	return true


# --- CENTRALIZED FIXED-TICK SIMULATION ---

func tick(delta: float) -> void:
	var remaining := clampf(delta, 0.0, 0.5)
	if remaining <= 0.0:
		return

	while remaining > 0.00001:
		var sub := minf(remaining, SIM_TICK_DT)
		remaining -= sub
		sim_time += sub

		if _network_dirty:
			_refresh_road_network()

		_tick_visual_timers(sub)

		_tick_accumulator += sub
		while _tick_accumulator >= SIM_TICK_DT - 0.00001:
			_tick_accumulator = maxf(0.0, _tick_accumulator - SIM_TICK_DT)
			_run_simulation_tick(SIM_TICK_DT)

		_tick_workers(sub)


func _mark_network_dirty() -> void:
	_network_dirty = true
	_dispatch_backoff.clear()
	road_network.invalidate()


func _refresh_road_network() -> void:
	_network_dirty = false
	for b_id in buildings:
		var b: BuildingInstance = buildings[b_id]
		b.road_connected = road_network.is_building_connected(b)
	sim_index.mark_consumers_changed()
	sim_index.mark_economy_dirty()
	_status_dirty = true
	_validate_active_workers()


func _run_simulation_tick(step_dt: float) -> void:
	tick_count += 1
	if _network_dirty:
		_refresh_road_network()

	_step_ration_buff(step_dt)

	sim_index.mark_workers_dirty()
	sim_index.ensure_worker_counts(workers)
	var ordered_ids := sim_index.ensure_priority_order(buildings)

	# Phase 1: Dispatch builders to physically funded construction & upgrade sites in strict priority order.
	var sites := sim_index.active_construction_ids
	if not sites.is_empty():
		for b_id in sites:
			var b: BuildingInstance = buildings.get(b_id, null)
			if b == null or b.is_paused:
				continue
			if b.is_under_construction and b.is_construction_funded():
				_try_dispatch_builders(b)
			elif b.is_upgrading and b.is_upgrade_funded():
				_try_dispatch_builders(b)

	_grow_saplings(step_dt)

	# Keep a free hauler for deliveries before sending surplus to storage.
	var senders := [[], [], []]
	for b_id in ordered_ids:
		var b: BuildingInstance = buildings[b_id]
		if b.is_paused or b.is_under_construction:
			continue
		# Suspend production/research ONLY while builders are performing an already-funded upgrade!
		if not (b.is_upgrading and b.is_upgrade_funded()):
			if b.data.category == BuildingData.Category.RESEARCH:
				_step_research_building(b, step_dt)
			elif b.data.id == &"tree_nursery":
				_step_nursery(b, step_dt)
			else:
				_step_building_production(b, step_dt)
		if b.data.worker_capacity > 0 and b.road_connected:
			senders[b.priority].append(b)
	_dispatch_fairly(senders)

	stats.tick(step_dt, self)
	prosperity.tick(step_dt, self)
	exploration_pois.tick(step_dt)
	threats.tick(step_dt, self)
	for al in threats.pop_alerts():
		var msg := str(al.get("title_fr", ""))
		var wp: Vector2 = al.get("world_pos", Vector2.ZERO)
		notifications.push(&"threat", msg, NotificationManagerScript.Severity.CRITICAL, wp, sim_time)
		threat_alert.emit(msg, wp)
		bandit_raid_alert.emit(msg, wp)
	commissions.tick(self, step_dt)
	for cal in commissions.pop_alerts():
		var cmsg := str(cal.get("message_fr", ""))
		var cwp: Vector2 = cal.get("world_pos", Vector2.ZERO)
		notifications.push(StringName(str(cal.get("kind", "commission"))), cmsg, NotificationManagerScript.Severity.INFO, cwp, sim_time)
		threat_alert.emit(cmsg, cwp)
	environment.tick(self, step_dt)
	for eal in environment.pop_alerts():
		var emsg := str(eal.get("message_fr", ""))
		var ewp: Vector2 = eal.get("world_pos", Vector2.ZERO)
		var sev := NotificationManagerScript.Severity.WARNING if str(eal.get("kind", "")) == "event_forecast" else NotificationManagerScript.Severity.INFO
		notifications.push(StringName(str(eal.get("kind", "env"))), emsg, sev, ewp, sim_time)
		threat_alert.emit(emsg, ewp)
	river_logistics.tick(self, step_dt)
	trade.tick(self, step_dt)
	citizen_needs.tick(self, step_dt)
	edicts.tick(self, step_dt)
	achievements.tick(self, step_dt)
	milestones.tick(self, step_dt)
	for mal in milestones.pop_alerts():
		var mmsg := str(mal.get("message_fr", ""))
		notifications.push(&"milestone", mmsg, NotificationManagerScript.Severity.INFO, Vector2.ZERO, sim_time)
		threat_alert.emit(mmsg, Vector2.ZERO)

	if _status_dirty or (tick_count % STATUS_UPDATE_INTERVAL_TICKS) == 0:
		_status_dirty = false
		_update_building_statuses()
		_check_workforce_shortage_alert()


var _last_workforce_shortage_alert_time: float = -999.0


func _check_workforce_shortage_alert() -> void:
	if notifications == null or sim_time < 5.0:
		return
	var snap := get_population_snapshot()
	var shortage := int(snap.get("shortage", 0))
	if shortage > 0:
		if (sim_time - _last_workforce_shortage_alert_time) >= 45.0:
			_last_workforce_shortage_alert_time = sim_time
			var eff_pct := int(round(float(snap.get("workforce_efficiency", 1.0)) * 100.0))
			notifications.push(
				&"workforce_shortage",
				"Pénurie de main-d'œuvre (-%d ouvriers) : ateliers à %d %% ! Bâtissez des habitations." % [shortage, eff_pct],
				NotificationManagerScript.Severity.WARNING,
				get_starting_spawn_world_pos(),
				sim_time
			)
	else:
		notifications.resolve_group(&"workforce_shortage")
		_last_workforce_shortage_alert_time = minf(_last_workforce_shortage_alert_time, sim_time - 40.0)


func get_industrial_diagnostics(max_issues: int = 32) -> Array[Dictionary]:
	return DiagnosticsAnalyzerScript.analyze(self, max_issues)


func get_building_statistics(building_id: int) -> Dictionary:
	if not buildings.has(building_id):
		return {}
	return StatisticsTrackerScript.get_building_stats(buildings[building_id], self)


func _step_ration_buff(step_dt: float) -> void:
	var was_active := ration_buff_timer > 0.0
	if ration_buff_timer > 0.0:
		ration_buff_timer = maxf(0.0, ration_buff_timer - step_dt)

	if ration_buff_timer <= 0.25:
		var anchor_b := get_monument_building()
		var anchor_cell := anchor_b.origin if anchor_b != null else (world_gen.spawn_cell if world_gen != null else Vector2i.ZERO)
		for item_id in registry.get_all_item_ids():
			var item_data := registry.get_item(item_id)
			if item_data != null and item_data.buff_duration_sec > 0.0 and get_network_accessible_stock(item_id, anchor_cell, false) >= 1:
				if consume_local_physical_stock(item_id, 1, anchor_cell, false) >= 1:
					ration_buff_timer += item_data.buff_duration_sec
					economy_changed.emit()
					break

	var is_active := ration_buff_timer > 0.0
	if was_active != is_active:
		economy_changed.emit()


func _tick_visual_timers(delta: float) -> void:
	for b_id in buildings:
		var b: BuildingInstance = buildings[b_id]
		if b.pop_anim_timer > 0.0:
			b.pop_anim_timer = maxf(0.0, b.pop_anim_timer - delta)
		if b.tier_up_timer > 0.0:
			b.tier_up_timer = maxf(0.0, b.tier_up_timer - delta)
		if b.delivery_flash_timer > 0.0:
			b.delivery_flash_timer = maxf(0.0, b.delivery_flash_timer - delta)
		if b.is_working and not b.is_paused:
			var speed_mult := 6.5 if not b.data.input_items.is_empty() else 5.0
			b.work_anim_phase += delta * speed_mult


const NURSERY_RADIUS := 8
const MAX_CAMP_TREES := 3


func nursery_target(nursery: BuildingInstance) -> Vector2i:
	var best := Vector2i(-1, -1)
	var lowest := MAX_CAMP_TREES
	for camp: BuildingInstance in buildings.values():
		if camp.data.id != &"timber_camp" or camp.is_under_construction:
			continue
		if nursery.origin.distance_squared_to(camp.origin) > NURSERY_RADIUS * NURSERY_RADIUS:
			continue
		var count := 0
		var candidate := Vector2i(-1, -1)
		for tile in camp.occupied_cells:
			for dir in WorldGrid.CARDINAL_DIRS:
				var cell := tile + dir
				if grid.saplings.has(cell) or grid.get_deposit(cell) == &"raw_wood":
					count += 1
				elif candidate.x < 0 and not grid.has_road(cell) and grid.can_place_road(cell)["ok"] and get_salvage_pile_at_cell(cell).is_empty():
					candidate = cell
		if count < lowest and candidate.x >= 0:
			lowest = count
			best = candidate
			if lowest == 0:
				break
	return best


func _step_nursery(b: BuildingInstance, dt: float) -> void:
	b.time_tracked_sec += dt
	if b.work_timer > 0.0:
		b.time_working_sec += dt
		b.work_timer = maxf(0.0, b.work_timer - dt * get_building_production_speed_multiplier(b))
		b.work_progress = 1.0 - b.work_timer / b.data.craft_time
		if b.work_timer > 0.0:
			return
	b.is_working = false
	b.work_progress = 0.0
	if not b.has_all_required_inputs():
		return
	var target := nursery_target(b)
	if target.x < 0 or not b.consume_required_inputs():
		return
	stats.record_consumed(DataRegistry.ITEM_WATER, b.data.input_items[DataRegistry.ITEM_WATER])
	grid.saplings[target] = WorldGrid.TREE_GROWTH_SECONDS
	b.is_working = true
	b.work_timer = b.data.craft_time
	map_changed.emit()
	economy_changed.emit()


func _grow_saplings(dt: float) -> void:
	if grid.saplings.is_empty():
		return
	for cell in grid.saplings.keys():
		grid.saplings[cell] -= dt
		if grid.saplings[cell] > 0.0001:
			continue
		grid.saplings.erase(cell)
		var amount := world_gen_config.base_capacity_wood
		grid.set_deposit(cell, &"raw_wood", amount, amount)
		sim_index.invalidate_deposit_cache()
		_status_dirty = true
		map_changed.emit()


func _step_building_production(b: BuildingInstance, step_dt: float) -> void:
	if b.is_paused:
		return
	if b.data.category == BuildingData.Category.MONUMENT or b.data.category == BuildingData.Category.STORAGE or b.data.category == BuildingData.Category.EXPLORATION or b.data.category == BuildingData.Category.HOUSING or b.data.category == BuildingData.Category.RESEARCH or b.data.category == BuildingData.Category.DEFENSE:
		return
	var active_outputs := b.get_active_outputs()
	var active_inputs := b.get_active_inputs()
	var active_craft_time := b.get_active_craft_time()
	if active_outputs.is_empty() or active_craft_time <= 0.0:
		return

	b.time_tracked_sec += step_dt
	var eff_dt := step_dt * get_building_production_speed_multiplier(b)

	if active_inputs.is_empty():
		if not _has_extractable_deposit(b):
			b.is_working = false
			b.work_timer = 0.0
			b.work_progress = 0.0
			return
		if not _can_building_store_outputs(b):
			b.is_working = false
			b.work_progress = 0.0
			b.time_blocked_sec += step_dt
			return

		b.is_working = true
		b.time_working_sec += step_dt
		b.work_timer += eff_dt
		b.work_progress = clampf(b.work_timer / active_craft_time, 0.0, 1.0)
		if b.work_timer >= active_craft_time:
			b.work_timer -= active_craft_time
			_complete_production_outputs(b)
			b.work_progress = clampf(b.work_timer / active_craft_time, 0.0, 1.0)
		return

	if b.is_working:
		if b.work_timer < active_craft_time:
			b.work_timer = minf(active_craft_time, b.work_timer + eff_dt)
			b.work_progress = clampf(b.work_timer / active_craft_time, 0.0, 1.0)
			b.time_working_sec += step_dt
		elif not _can_building_store_outputs(b):
			b.time_blocked_sec += step_dt
		if b.work_timer >= active_craft_time and _can_building_store_outputs(b):
			_complete_production_outputs(b)
			b.is_working = false
			b.work_timer = 0.0
			b.work_progress = 0.0

	if not b.is_working:
		if b.has_all_required_inputs() and _can_building_store_outputs(b):
			for key in active_inputs:
				stats.record_consumed(StringName(key), int(active_inputs[key]))
			b.consume_required_inputs()
			b.is_working = true
			b.work_timer = 0.0
			b.work_progress = 0.0
		elif not b.has_all_required_inputs():
			b.time_starved_sec += step_dt
		elif not _can_building_store_outputs(b):
			b.time_blocked_sec += step_dt


func _can_building_store_outputs(b: BuildingInstance) -> bool:
	var cap := b.get_effective_max_output_storage(get_workshop_storage_multiplier())
	for key in b.get_active_outputs():
		var item_id := StringName(key)
		if b.is_coproduct_item(item_id):
			continue # Coproducts never deadlock main production!
		var qty := int(b.get_active_outputs()[key])
		var item_data := registry.get_item(item_id)
		if item_data != null and item_data.auto_archive_when_no_consumer and not _has_any_reachable_consumer_for_item(b, item_id):
			continue
		if b.get_output_count(item_id) + qty > cap:
			return false
	return true


func _complete_production_outputs(b: BuildingInstance) -> void:
	var storage_mult := get_workshop_storage_multiplier()
	var produced_total := 0
	var stock_changed := false
	var outs := b.get_active_outputs()
	for key in outs:
		var item_id := StringName(key)
		var qty := int(outs[key])
		var item_data := registry.get_item(item_id)
		produced_total += qty
		lifetime_produced[item_id] = int(lifetime_produced.get(item_id, 0)) + qty
		stats.record_produced(item_id, qty)

		var auto_archive := item_data != null and item_data.auto_archive_when_no_consumer and not _has_any_reachable_consumer_for_item(b, item_id)
		if auto_archive:
			if item_data != null and item_data.contributes_to_global_stock:
				add_global_stock(item_id, qty)
		else:
			b.add_output(item_id, qty, storage_mult)
			stock_changed = true

	if stock_changed:
		economy_changed.emit()

	if produced_total > 0:
		b.record_throughput_event(sim_time, produced_total)
		_consume_deposit_for_extractor(b, produced_total)


func _has_extractable_deposit(b: BuildingInstance) -> bool:
	if b.data.placement_mode != BuildingData.PlacementMode.NEAR_OR_ON_DEPOSIT or b.data.required_deposit_id == &"":
		return true
	if sim_index.extractor_has_deposit.has(b.id):
		return bool(sim_index.extractor_has_deposit[b.id])
	var has_dep := not grid.get_connected_deposit_cells(b.occupied_cells, b.data.required_deposit_id).is_empty()
	sim_index.extractor_has_deposit[b.id] = has_dep
	return has_dep


func _consume_deposit_for_extractor(b: BuildingInstance, qty: int) -> void:
	if sustainable_deposits:
		return
	if qty <= 0 or b.data.placement_mode != BuildingData.PlacementMode.NEAR_OR_ON_DEPOSIT or b.data.required_deposit_id == &"":
		return
	var dep_id := b.data.required_deposit_id
	var remaining_to_take := qty
	var any_depleted := false
	var b_center := b.get_world_center()

	while remaining_to_take > 0:
		var connected := grid.get_connected_deposit_cells(b.occupied_cells, dep_id)
		if connected.is_empty():
			break

		# Drain already-shrinking tiles first (lowest remaining > 0); otherwise drain outermost tile so patch shrinks inward!
		var chosen := connected[0]
		var chosen_partial := grid.get_deposit_amount(chosen) < grid.get_deposit_max_amount(chosen)
		var chosen_amt := grid.get_deposit_amount(chosen)
		var chosen_dist_sq := b_center.distance_squared_to(grid.cell_to_world_center(chosen))

		for i in range(1, connected.size()):
			var cand := connected[i]
			var cand_amt := grid.get_deposit_amount(cand)
			var cand_partial := cand_amt < grid.get_deposit_max_amount(cand)
			var cand_dist_sq := b_center.distance_squared_to(grid.cell_to_world_center(cand))
			var better := false
			if cand_partial != chosen_partial:
				better = cand_partial
			elif cand_partial:
				better = cand_amt < chosen_amt or (cand_amt == chosen_amt and cand_dist_sq > chosen_dist_sq)
			else:
				better = cand_dist_sq > chosen_dist_sq
			if better:
				chosen = cand
				chosen_partial = cand_partial
				chosen_amt = cand_amt
				chosen_dist_sq = cand_dist_sq

		var res := grid.consume_deposit_at(chosen, remaining_to_take)
		var consumed := int(res["consumed"])
		if consumed <= 0:
			break
		remaining_to_take -= consumed
		if bool(res["depleted"]):
			any_depleted = true
			deposit_tile_depleted.emit(chosen, dep_id, grid.cell_to_world_center(chosen))

	if any_depleted:
		sim_index.invalidate_deposit_cache()
		_status_dirty = true
		map_changed.emit()


func _get_load_duration(is_cart: bool) -> float:
	var base := balance.cart_load_duration if is_cart else balance.worker_load_duration
	return base * get_load_time_multiplier()


func _get_unload_duration(is_cart: bool) -> float:
	var base := balance.cart_unload_duration if is_cart else balance.worker_unload_duration
	return base * get_load_time_multiplier()


func _compute_dispatch_amount(home_b: BuildingInstance, target_b: BuildingInstance, item_id: StringName, is_cart: bool, max_override: int = -1) -> int:
	var carry_cap := balance.cart_carry_capacity if is_cart else get_effective_worker_carry_capacity()
	var avail := home_b.get_exportable_count(item_id)
	var free_space := target_b.get_free_input_space(item_id, get_workshop_storage_multiplier())
	var amt := mini(carry_cap, mini(avail, free_space))
	if max_override > 0:
		amt = mini(amt, max_override)
	return amt


func _dispatch_fairly(senders: Array) -> void:
	# Production must finish before dispatch. When only one hauler returns, start
	# after the last sender instead of repeatedly serving the oldest extractor.
	if get_available_worker_count() == 0:
		return
	var storage: Array[BuildingInstance] = []
	for priority in [BuildingInstance.Priority.HIGH, BuildingInstance.Priority.NORMAL, BuildingInstance.Priority.LOW]:
		var group: Array = senders[priority]
		var first := int(_sender_cursor[priority])
		for offset in range(group.size()):
			var idx := (first + offset) % group.size()
			var before := workers.size()
			_try_dispatch_workers(group[idx], storage)
			if workers.size() > before:
				_sender_cursor[priority] = idx + 1
				if get_available_worker_count() == 0:
					return
	for source in storage:
		if get_available_worker_count() == 0:
			break
		_try_dispatch_workers(source)


func _is_default_storage_job(home_b: BuildingInstance, job: Dictionary) -> bool:
	if not job.has("rank") or home_b.priority != BuildingInstance.Priority.NORMAL:
		return false
	return job.rank[1] == DeliveryTier.STORAGE and job.rank[0] == -BuildingInstance.Priority.NORMAL and home_b.logistics.distribution_mode == LogisticsConfigScript.DistributionMode.AUTO


func get_effective_worker_carry_capacity() -> int:
	var base_cap := maxi(1, balance.worker_carry_capacity)
	if is_tech_unlocked(&"animal_transport"):
		base_cap += 1
	return base_cap


func _try_dispatch_workers(home_b: BuildingInstance, deferred_storage: Variant = null) -> void:
	if int(_dispatch_backoff.get(home_b.id, 0)) > tick_count:
		return
	var is_storage := home_b.data.category == BuildingData.Category.STORAGE
	if is_storage:
		if home_b.input_storage.is_empty() or home_b.logistics.warehouse_mode == LogisticsConfigScript.WarehouseMode.IMPORT_ONLY:
			return
	elif not home_b.has_any_output_ready():
		return

	var active_count := _count_workers_for_home(home_b.id)
	var hauler_cap := get_hauler_population_cap()
	if active_count >= home_b.data.worker_capacity or get_active_worker_count() >= hauler_cap:
		return

	var default_cart := home_b.use_carts and are_carts_unlocked()
	var dispatched_any := false

	while active_count < home_b.data.worker_capacity and get_active_worker_count() < hauler_cap:
		var cursor := home_b.dispatch_cursor
		var match_result := _pick_next_dispatch_job(home_b)
		if deferred_storage != null and _is_default_storage_job(home_b, match_result):
			home_b.dispatch_cursor = cursor
			deferred_storage.append(home_b)
			break
		if match_result.is_empty():
			if not dispatched_any:
				_dispatch_backoff[home_b.id] = tick_count + 4
			break

		var item_id: StringName = match_result["item_id"]
		var target_b: BuildingInstance = match_result["target"]
		var road_path: Array[Vector2i] = match_result["path"]
		var is_cart := default_cart
		if match_result.has("use_cart"):
			is_cart = bool(match_result["use_cart"])
		var t_type := WorkerAgent.TransportType.CART if is_cart else WorkerAgent.TransportType.WORKER
		var carry_cap := balance.cart_carry_capacity if is_cart else get_effective_worker_carry_capacity()
		var max_cap_override := int(match_result.get("max_amount", -1))

		var amount := _compute_dispatch_amount(home_b, target_b, item_id, is_cart, max_cap_override)
		if amount < 1:
			break

		var took := false
		if is_storage:
			took = home_b.take_stored(item_id, amount)
			if took:
				home_b.record_throughput_event(sim_time, amount)
		else:
			took = home_b.take_output(item_id, amount)
		if not took:
			break
		economy_changed.emit()

		target_b.reserve_input(item_id, amount)
		var worker := WorkerAgent.new(
			_next_worker_id,
			home_b.id,
			target_b.id,
			item_id,
			balance.worker_base_speed,
			t_type,
			carry_cap,
			amount
		)
		_next_worker_id += 1
		var waypoints := road_network.build_lane_waypoints(home_b, target_b, road_path, LANE_OFFSET_PX)
		worker.set_route(road_path, waypoints, true)
		worker.start_loading(_get_load_duration(is_cart))
		workers[worker.id] = worker
		stats.record_transported(item_id, amount)
		for rc in road_path:
			stats.record_road_traversal(rc, 0.5)
		sim_index.workers_by_home[home_b.id] = int(sim_index.workers_by_home.get(home_b.id, 0)) + 1
		sim_index.workers_heading_to[target_b.id] = int(sim_index.workers_heading_to.get(target_b.id, 0)) + 1
		sim_index._cached_worker_count = workers.size()
		active_count += 1
		dispatched_any = true


func _pick_route_dispatch_job(home_b: BuildingInstance) -> Dictionary:
	if not _routes_by_origin.has(home_b.id):
		return {}
	var route_ids: Array = _routes_by_origin[home_b.id]
	var storage_mult := get_workshop_storage_multiplier()
	var best_match: Dictionary = {}
	var best_prio := -1

	for r_id in route_ids:
		var r: LogisticsRouteScript = logistics_routes.get(r_id, null)
		if r == null or not r.enabled or r.priority < best_prio:
			continue
		var target_b: BuildingInstance = buildings.get(r.destination_id, null)
		if target_b == null or not target_b.road_connected or target_b.is_paused:
			continue
		if target_b.is_under_construction and target_b.is_construction_funded():
			continue
		if not road_network.are_buildings_reachable(home_b, target_b):
			continue

		var candidate_items: Array[StringName] = []
		if not r.items.is_empty():
			candidate_items = r.items
		elif home_b.data.category == BuildingData.Category.STORAGE:
			candidate_items = home_b.get_stored_item_ids()
		else:
			candidate_items = home_b.data.get_output_item_ids()

		var use_cart := (home_b.use_carts and are_carts_unlocked())
		if r.transport_mode == LogisticsRouteScript.TransportMode.WORKER:
			use_cart = false
		elif r.transport_mode == LogisticsRouteScript.TransportMode.CART:
			use_cart = are_carts_unlocked()
		var carry_cap := balance.cart_carry_capacity if use_cart else get_effective_worker_carry_capacity()

		for item_id in candidate_items:
			var avail := home_b.get_exportable_count(item_id)
			if avail < 1:
				continue
			var free_space := target_b.get_free_input_space(item_id, storage_mult)
			if free_space < 1:
				continue
			var max_amt := free_space
			if r.target_quantity > 0:
				var current_at_dest := 0
				if target_b.data.category == BuildingData.Category.MONUMENT or target_b.data.category == BuildingData.Category.EXPLORATION:
					current_at_dest = target_b.get_delivered_count(item_id) + target_b.get_reserved_count(item_id)
				else:
					current_at_dest = target_b.get_input_count(item_id) + target_b.get_reserved_count(item_id)
				var rem_target := r.target_quantity - current_at_dest
				if rem_target <= 0:
					continue
				max_amt = mini(max_amt, rem_target)
			if r.departure_condition == LogisticsRouteScript.DepartureCondition.FULL_LOAD:
				var needed_load := mini(carry_cap, max_amt)
				if avail < needed_load:
					continue
			var path := road_network.find_path(home_b, target_b)
			if path.is_empty():
				continue
			best_prio = r.priority
			best_match = {
				"item_id": item_id,
				"target": target_b,
				"path": path,
				"use_cart": use_cart,
				"max_amount": max_amt,
			}
			break

	return best_match


func _pick_next_dispatch_job(home_b: BuildingInstance, commit_cursor := true) -> Dictionary:
	# 1. Dedicated configured logistics routes always take priority.
	var route_match := _pick_route_dispatch_job(home_b)
	if not route_match.is_empty():
		return route_match

	# 2. If building is in CUSTOM mode with no preferred destinations, only routes apply.
	if home_b.logistics.distribution_mode == LogisticsConfigScript.DistributionMode.CUSTOM and home_b.logistics.preferred_destinations.is_empty():
		return {}

	var candidate_items: Array[StringName] = []
	if home_b.data.category == BuildingData.Category.STORAGE:
		if home_b.logistics.warehouse_mode == LogisticsConfigScript.WarehouseMode.IMPORT_ONLY:
			return {}
		candidate_items = home_b.get_stored_item_ids()
	else:
		candidate_items = home_b.get_active_output_ids()

	var item_count := candidate_items.size()
	if item_count == 0:
		return {}

	var start_idx := home_b.dispatch_cursor % item_count
	var best_match: Dictionary = {}
	var best_idx := -1
	for offset in range(item_count):
		var idx := (start_idx + offset) % item_count
		var item_id := candidate_items[idx]
		if home_b.get_exportable_count(item_id) < 1:
			continue
		var job := _find_best_delivery_target(home_b, item_id)
		if job.is_empty():
			continue
		# Compare needs across all items in the warehouse, preserving rotation on ties.
		if best_match.is_empty() or job.rank < best_match.rank:
			best_match = job
			best_match["item_id"] = item_id
			best_idx = idx
	if commit_cursor and best_idx >= 0:
		home_b.dispatch_cursor = (best_idx + 1) % item_count
	return best_match


func _tick_workers(delta: float) -> void:
	var completed_workers: Array[int] = []
	for w_id in workers:
		var w: WorkerAgent = workers[w_id]
		if w.is_builder():
			if _tick_builder_worker(w, delta):
				completed_workers.append(w_id)
			continue
		var current_cell := grid.world_to_cell(w.world_pos)
		var speed_mult := get_worker_speed_multiplier_at(current_cell)
		var phase_done := w.advance(delta, speed_mult)
		if not phase_done:
			continue

		match w.state:
			WorkerAgent.State.LOADING:
				w.state = WorkerAgent.State.TO_TARGET
			WorkerAgent.State.TO_TARGET:
				w.start_unloading(_get_unload_duration(w.is_cart()))
			WorkerAgent.State.UNLOADING:
				_handle_worker_delivery(w)
			WorkerAgent.State.RETURNING:
				if not _try_worker_immediate_redispatch(w):
					completed_workers.append(w_id)

	for w_id in completed_workers:
		workers.erase(w_id)
	if not completed_workers.is_empty():
		sim_index.mark_workers_dirty()


func _count_builders_for_site(site_id: int) -> int:
	return sim_index.get_builders_for_site(workers, site_id)


func _find_builder_origin(site: BuildingInstance) -> BuildingInstance:
	var site_c := site.get_world_center()
	var best_house: BuildingInstance = null
	var best_house_d := INF
	var best_hub: BuildingInstance = null
	var best_hub_d := INF
	for b_id in buildings:
		var cand: BuildingInstance = buildings[b_id]
		if cand.id == site.id or cand.is_under_construction or cand.is_paused:
			continue
		var d := site_c.distance_squared_to(cand.get_world_center())
		# Anno 1800 feel: builders walk directly out of the nearest residential House first!
		if cand.data.category == BuildingData.Category.HOUSING and cand.data.housing_capacity > 0:
			if d < best_house_d:
				best_house_d = d
				best_house = cand
		elif cand.data.category == BuildingData.Category.MONUMENT or cand.data.category == BuildingData.Category.STORAGE:
			if d < best_hub_d:
				best_hub_d = d
				best_hub = cand
	if best_house != null:
		return best_house
	if best_hub != null:
		return best_hub
	# Fallback to any built building so builders never stall even if Monument is being relocated!
	for b_id in buildings:
		var cand: BuildingInstance = buildings[b_id]
		if cand.id != site.id and not cand.is_under_construction:
			return cand
	return null


func _try_dispatch_builders(site: BuildingInstance) -> void:
	var ready_construct := site.is_under_construction and site.is_construction_funded()
	var ready_upgrade := site.is_upgrading and site.is_upgrade_funded()
	if not ready_construct and not ready_upgrade:
		return
	var assigned := _count_builders_for_site(site.id)
	var hauler_cap := get_hauler_population_cap()
	while assigned < MAX_BUILDERS_PER_SITE and get_active_worker_count() < hauler_cap:
		var origin_b := _find_builder_origin(site)
		var origin_id := origin_b.id if origin_b != null else -1
		var origin_pos := origin_b.get_world_center() if origin_b != null else Vector2(22.0 * WorldGrid.TILE_SIZE, 20.0 * WorldGrid.TILE_SIZE)

		var builder := WorkerAgent.new(
			_next_worker_id,
			origin_id,
			site.id,
			&"",
			balance.worker_base_speed,
			WorkerAgent.TransportType.BUILDER,
			1,
			0
		)
		_next_worker_id += 1
		builder.state = WorkerAgent.State.TO_TARGET

		var road_path: Array[Vector2i] = []
		if origin_b != null and origin_b.road_connected and site.road_connected:
			road_path = road_network.find_path(origin_b, site)

		if not road_path.is_empty():
			var waypoints := road_network.build_lane_waypoints(origin_b, site, road_path, LANE_OFFSET_PX)
			builder.set_route(road_path, waypoints, true)
		else:
			# Topology-respecting off-road A* path: builders NEVER walk across the Nile, buildings, or decor!
			var offroad_wps := TerrainPathfinderScript.find_builder_path(grid, origin_b, site)
			if offroad_wps.is_empty():
				break
			builder.set_route([] as Array[Vector2i], offroad_wps, true)

		workers[builder.id] = builder
		sim_index.builders_by_site[site.id] = int(sim_index.builders_by_site.get(site.id, 0)) + 1
		if origin_id >= 0:
			sim_index.workers_by_home[origin_id] = int(sim_index.workers_by_home.get(origin_id, 0)) + 1
		sim_index._cached_worker_count = workers.size()
		assigned += 1


func _tick_builder_worker(w: WorkerAgent, delta: float) -> bool:
	var target_b: BuildingInstance = buildings.get(w.target_building_id, null)
	if w.state == WorkerAgent.State.BUILDING:
		if target_b == null or target_b.is_paused:
			_send_builder_home(w)
			return false
		var work_rate := (1.0 + get_effective_ration_speed_bonus()) if is_ration_buff_active() else 1.0
		if target_b.is_under_construction and target_b.is_construction_funded():
			w.advance(delta, 1.0)
			target_b.construction_progress = minf(1.0, target_b.construction_progress + (delta * work_rate * get_construction_multiplier()) / maxf(0.5, target_b.construction_time))
			if target_b.construction_progress >= 1.0:
				_complete_building_construction(target_b)
			return false
		if target_b.is_upgrading and target_b.is_upgrade_funded():
			w.advance(delta, 1.0)
			target_b.upgrade_progress = minf(1.0, target_b.upgrade_progress + (delta * work_rate) / maxf(0.5, target_b.upgrade_time))
			if target_b.upgrade_progress >= 1.0:
				_complete_building_upgrade(target_b)
			return false
		_send_builder_home(w)
		return false

	var current_cell := grid.world_to_cell(w.world_pos)
	var speed_mult := get_worker_speed_multiplier_at(current_cell)
	var phase_done := w.advance(delta, speed_mult)
	if not phase_done:
		return false

	if w.state == WorkerAgent.State.TO_TARGET:
		var can_work := target_b != null and not target_b.is_paused and (
			(target_b.is_under_construction and target_b.is_construction_funded())
			or (target_b.is_upgrading and target_b.is_upgrade_funded())
		)
		if can_work:
			w.state = WorkerAgent.State.BUILDING
			var to_center := target_b.get_world_center() - w.world_pos
			if to_center.length_squared() > 0.01:
				w.facing = to_center.normalized()
			return false
		_send_builder_home(w)
		return false

	# State.RETURNING completed -> return to idle population pool.
	return true


func _complete_building_upgrade(b: BuildingInstance) -> void:
	if not b.is_upgrading:
		return
	var target_data := registry.get_building(b.upgrade_target_id)
	b.is_upgrading = false
	b.upgrade_target_id = &""
	b.upgrade_cost.clear()
	b.upgrade_paid.clear()
	b.upgrade_progress = 0.0
	_recall_builders_for_site(b.id, true)
	if target_data != null:
		b.upgrade_in_place(target_data)
	sim_index.mark_buildings_changed()
	sim_index.mark_workers_dirty()
	_status_dirty = true
	building_upgraded.emit(b)
	economy_changed.emit()
	map_changed.emit()


func _complete_building_construction(site: BuildingInstance) -> void:
	if not site.is_under_construction:
		return
	site.is_under_construction = false
	site.construction_progress = 1.0
	site.pop_anim_timer = 0.34
	site.tier_up_timer = 0.75
	_recall_builders_for_site(site.id, true)
	if site.data.id == DataRegistry.BUILDING_RIVER_PORT:
		reveal_opposite_bank_from_port(site)
	if site.is_shared_warehouse():
		_sync_shared_warehouses()
	if site.data.category == BuildingData.Category.RESEARCH:
		_sync_research_buildings()
	if site.data.id == DataRegistry.BUILDING_ROYAL_DEPOT:
		commissions.sync_royal_depots(self)
	sim_index.mark_buildings_changed()
	sim_index.mark_workers_dirty()
	_status_dirty = true
	_mark_network_dirty()
	_update_building_statuses()
	building_constructed.emit(site)
	map_changed.emit()


func _continue_nearby_build(w: WorkerAgent) -> bool:
	var best: BuildingInstance = null
	var best_path: Array[Vector2] = []
	var best_distance := INF
	for site: BuildingInstance in buildings.values():
		if site.id == w.target_building_id or site.is_paused:
			continue
		if not ((site.is_under_construction and site.is_construction_funded()) or (site.is_upgrading and site.is_upgrade_funded())):
			continue
		if best != null and site.priority < best.priority:
			continue
		if w.world_pos.distance_to(site.get_world_center()) > LOCAL_BUILD_RADIUS or _count_builders_for_site(site.id) >= MAX_BUILDERS_PER_SITE:
			continue
		# Route from the worker's actual position, stopping outside the foundation.
		var path := TerrainPathfinderScript.find_return_path(grid, w.world_pos, site)
		if path.is_empty():
			continue
		path.pop_back()
		var distance := 0.0
		for i in range(1, path.size()):
			distance += path[i-1].distance_to(path[i])
		if distance > LOCAL_BUILD_RADIUS:
			continue
		if best == null or site.priority > best.priority or distance < best_distance:
			best = site
			best_distance = distance
			best_path = path
	if best == null:
		return false
	w.target_building_id = best.id
	w.state = WorkerAgent.State.TO_TARGET
	w.set_route([] as Array[Vector2i], best_path, false)
	sim_index.mark_workers_dirty()
	return true


func _recall_builders_for_site(site_id: int, completed := false) -> void:
	for w_id in workers:
		var w: WorkerAgent = workers[w_id]
		if w.is_builder() and w.target_building_id == site_id and w.state != WorkerAgent.State.RETURNING:
			if completed and w.state == WorkerAgent.State.BUILDING and _continue_nearby_build(w):
				continue
			_send_builder_home(w)


func _send_builder_home(w: WorkerAgent) -> void:
	w.state = WorkerAgent.State.RETURNING
	var home_b: BuildingInstance = buildings.get(w.home_building_id, null)
	if home_b == null:
		home_b = get_monument_building()
	if home_b != null:
		var ret_wps := TerrainPathfinderScript.find_return_path(grid, w.world_pos, home_b)
		if not ret_wps.is_empty():
			w.set_route([] as Array[Vector2i], ret_wps, false)
			w.waypoint_index = 1
			return
	w.waypoints.clear()
	w.waypoint_index = 0


func _handle_worker_delivery(w: WorkerAgent) -> void:
	var target_b: BuildingInstance = buildings.get(w.target_building_id, null)
	var home_b: BuildingInstance = buildings.get(w.home_building_id, null)
	var qty := maxi(1, w.carried_amount)

	if target_b != null:
		target_b.release_reservation(w.carried_resource_id, qty)
		var delivered_item := registry.get_item(w.carried_resource_id)
		if target_b.is_paused:
			_refund_surplus_delivery(w.carried_resource_id, qty, home_b)
		elif target_b.is_under_construction:
			target_b.delivery_flash_timer = 0.25
			var accepted_c := target_b.deliver_construction_material(w.carried_resource_id, qty)
			var surplus_c := qty - accepted_c
			if accepted_c > 0:
				resource_delivered.emit(w.carried_resource_id, w.world_pos, target_b.data.category)
				if target_b.is_construction_funded():
					sim_index.mark_consumers_changed()
					_status_dirty = true
				economy_changed.emit()
			if surplus_c > 0:
				_refund_surplus_delivery(w.carried_resource_id, surplus_c, home_b)
		elif target_b.needs_upgrade_item(w.carried_resource_id):
			target_b.delivery_flash_timer = 0.25
			var accepted_u := target_b.deliver_upgrade_material(w.carried_resource_id, qty)
			var rem_u := qty - accepted_u
			if accepted_u > 0:
				resource_delivered.emit(w.carried_resource_id, w.world_pos, target_b.data.category)
				if target_b.is_upgrade_funded():
					sim_index.mark_consumers_changed()
					_status_dirty = true
				economy_changed.emit()
			if rem_u > 0:
				if target_b.data.category == BuildingData.Category.STORAGE or target_b.get_active_inputs().has(w.carried_resource_id):
					target_b.add_input(w.carried_resource_id, rem_u)
				else:
					_refund_surplus_delivery(w.carried_resource_id, rem_u, home_b)
		elif target_b.data.category == BuildingData.Category.RESEARCH:
			target_b.delivery_flash_timer = 0.25
			var accepted_r := _deliver_to_research_building(target_b, w.carried_resource_id, qty, home_b)
			if accepted_r > 0:
				resource_delivered.emit(w.carried_resource_id, w.world_pos, target_b.data.category)
		elif target_b.data.category == BuildingData.Category.MONUMENT:
			if target_b.is_monument_complete():
				_refund_surplus_delivery(w.carried_resource_id, qty, home_b)
			else:
				target_b.delivery_flash_timer = 0.25
				if delivered_item != null and delivered_item.buff_duration_sec > 0.0:
					ration_buff_timer = maxf(ration_buff_timer, delivered_item.buff_duration_sec)
					economy_changed.emit()
				var accepted := _deliver_to_monument(target_b, w.carried_resource_id, qty, home_b)
				if accepted > 0:
					resource_delivered.emit(w.carried_resource_id, w.world_pos, target_b.data.category)
		elif target_b.data.category == BuildingData.Category.EXPLORATION:
			if target_b.survey_completed:
				_refund_surplus_delivery(w.carried_resource_id, qty, home_b)
			else:
				target_b.delivery_flash_timer = 0.25
				var accepted_ob := _deliver_to_obelisk(target_b, w.carried_resource_id, qty, home_b)
				if accepted_ob > 0:
					resource_delivered.emit(w.carried_resource_id, w.world_pos, target_b.data.category)
		else:
			target_b.delivery_flash_timer = 0.25
			if delivered_item != null and delivered_item.buff_duration_sec > 0.0:
				ration_buff_timer = maxf(ration_buff_timer, delivered_item.buff_duration_sec)
				economy_changed.emit()
			target_b.add_input(w.carried_resource_id, qty)
			if target_b.data.category == BuildingData.Category.STORAGE:
				economy_changed.emit()
			resource_delivered.emit(w.carried_resource_id, w.world_pos, target_b.data.category)

	w.carried_resource_id = &""
	w.carried_amount = 0
	w.state = WorkerAgent.State.RETURNING

	if home_b != null and target_b != null:
		var return_path := road_network.find_path(target_b, home_b)
		if not return_path.is_empty():
			var return_waypoints := road_network.build_lane_waypoints(target_b, home_b, return_path, LANE_OFFSET_PX)
			w.set_route(return_path, return_waypoints, true)
			return

	w.waypoints.clear()
	w.waypoint_index = 0


func _try_worker_immediate_redispatch(w: WorkerAgent) -> bool:
	var home_b: BuildingInstance = buildings.get(w.home_building_id, null)
	if home_b == null or home_b.is_paused or not home_b.road_connected:
		return false
	# At saturation, even same-priority sites must get a turn. Return to the
	# common pool so builders and priority groups can bid on the next tick.
	if get_available_worker_count() == 0:
		return false
	var match_result := _pick_next_dispatch_job(home_b)
	if match_result.is_empty():
		return false

	var item_id: StringName = match_result["item_id"]
	var target_b: BuildingInstance = match_result["target"]
	var road_path: Array[Vector2i] = match_result["path"]

	var is_cart := bool(match_result.get("use_cart", home_b.use_carts and are_carts_unlocked()))
	var amount := _compute_dispatch_amount(home_b, target_b, item_id, is_cart, int(match_result.get("max_amount", -1)))
	if amount < 1:
		return false

	var took := false
	if home_b.data.category == BuildingData.Category.STORAGE:
		took = home_b.take_stored(item_id, amount)
		if took:
			home_b.record_throughput_event(sim_time, amount)
	else:
		took = home_b.take_output(item_id, amount)
	if not took:
		return false
	economy_changed.emit()

	target_b.reserve_input(item_id, amount)
	w.target_building_id = target_b.id
	w.carried_resource_id = item_id
	w.transport_type = WorkerAgent.TransportType.CART if is_cart else WorkerAgent.TransportType.WORKER
	w.carry_capacity = balance.cart_carry_capacity if is_cart else get_effective_worker_carry_capacity()
	w.carried_amount = amount
	w.speed = balance.worker_base_speed
	var waypoints := road_network.build_lane_waypoints(home_b, target_b, road_path, LANE_OFFSET_PX)
	w.set_route(road_path, waypoints, true)
	w.start_loading(_get_load_duration(is_cart))
	return true


func _deliver_to_obelisk(obelisk: BuildingInstance, item_id: StringName, qty: int = 1, source_b: BuildingInstance = null) -> int:
	if qty <= 0:
		return 0
	if obelisk.survey_completed or not obelisk.survey_requirements.has(item_id):
		_refund_surplus_delivery(item_id, qty, source_b)
		return 0
	var req_qty := int(obelisk.survey_requirements[item_id])
	var cur_qty := obelisk.get_delivered_count(item_id)
	var accepted := mini(qty, maxi(0, req_qty - cur_qty))
	var surplus := qty - accepted
	if accepted > 0:
		obelisk.delivered_items[item_id] = cur_qty + accepted
		obelisk.record_throughput_event(sim_time, accepted)
		if obelisk.is_survey_satisfied():
			_complete_obelisk_survey(obelisk)
	if surplus > 0:
		_refund_surplus_delivery(item_id, surplus, source_b)
	return accepted


func _complete_obelisk_survey(obelisk: BuildingInstance) -> void:
	obelisk.survey_completed = true
	sim_index.mark_consumers_changed()
	_status_dirty = true
	obelisk.throughput_events.clear()
	obelisk.tier_up_timer = 1.8
	obelisk.pop_anim_timer = 0.34
	_cancel_in_transit_deliveries_to(obelisk)

	var ob_center := obelisk.get_world_center()
	var ob_cell := grid.world_to_cell(ob_center)
	var rad := world_gen_config.obelisk_reveal_radius if world_gen_config != null else 24.0
	var newly := reveal_around_world_pos(ob_center, rad)
	var sc := sector_manager.cell_to_sector(ob_cell)
	var found_deps := sector_manager.get_deposits_in_radius(grid, ob_cell, rad)
	if newly > 0 or not found_deps.is_empty():
		sector_discovered.emit(sc, "Reconnaissance d'Obélisque", found_deps)
	map_changed.emit()


func _deliver_to_monument(monument: BuildingInstance, item_id: StringName, qty: int = 1, source_b: BuildingInstance = null) -> int:
	if qty <= 0:
		return 0
	if monument.is_monument_complete():
		_refund_surplus_delivery(item_id, qty, source_b)
		return 0

	var reqs := monument.get_current_tier_requirements()
	if not reqs.has(item_id):
		_refund_surplus_delivery(item_id, qty, source_b)
		return 0

	var req_qty := int(reqs[item_id])
	var cur_qty := monument.get_delivered_count(item_id)
	var accepted := mini(qty, maxi(0, req_qty - cur_qty))
	var surplus := qty - accepted

	if accepted > 0:
		monument.delivered_items[item_id] = cur_qty + accepted
		monument.record_throughput_event(sim_time, accepted)
		var is_main_mon := monument.data.id == active_monument_id
		if is_main_mon:
			persisted_monument_delivered = monument.delivered_items.duplicate()

		while monument.is_current_tier_satisfied():
			monument.tier += 1
			if is_main_mon:
				persisted_monument_tier = monument.tier
			monument.tier_up_timer = 1.6
			monument.pop_anim_timer = 0.32
			sim_index.mark_consumers_changed()
			monument_tier_reached.emit(monument.tier, monument.get_tier_name(), monument.get_world_center())

		if monument.is_monument_complete():
			monument.clamp_delivered_to_requirements()
			if is_main_mon:
				persisted_monument_delivered = monument.delivered_items.duplicate()
			monument.throughput_events.clear()
			sim_index.mark_consumers_changed()
			_cancel_in_transit_deliveries_to(monument)
			_sync_shared_warehouses()
			if monument.data.is_victory_monument and not victory_achieved_flag:
				victory_achieved_flag = true
				if achievements != null:
					achievements.evaluate(self)
				victory_achieved.emit(get_victory_summary())

		_emit_monument_snapshot()

	if surplus > 0:
		_refund_surplus_delivery(item_id, surplus, source_b)

	return accepted


func _cancel_in_transit_deliveries_to(target_b: BuildingInstance) -> void:
	if target_b == null:
		return
	for w_id in workers:
		var w: WorkerAgent = workers[w_id]
		if w.target_building_id != target_b.id or not w.is_carrying_to_target():
			continue
		var carried_qty := maxi(1, w.carried_amount)
		var item_id := w.carried_resource_id
		target_b.release_reservation(item_id, carried_qty)

		var home_b: BuildingInstance = buildings.get(w.home_building_id, null)
		_refund_surplus_delivery(item_id, carried_qty, home_b)

		w.carried_resource_id = &""
		w.carried_amount = 0
		w.state = WorkerAgent.State.RETURNING
		if home_b != null:
			var back_path := road_network.find_path(target_b, home_b)
			if not back_path.is_empty():
				var back_waypoints := road_network.build_lane_waypoints(target_b, home_b, back_path, LANE_OFFSET_PX)
				w.set_route(back_path, back_waypoints, false)
				w.waypoint_index = _find_nearest_waypoint_index(w.world_pos, back_waypoints)
			else:
				w.waypoints.clear()
				w.waypoint_index = 0
		else:
			w.waypoints.clear()
			w.waypoint_index = 0
	target_b.incoming_reserved.clear()


func _refund_worker_cargo(home: BuildingInstance, item_id: StringName, amount: int, storage_mult: float) -> void:
	if home.is_shared_warehouse():
		# Legacy saves may already exceed the kingdom limit. Preserve that stock and salvage overflow.
		_refund_surplus_delivery(item_id, amount, home)
	else:
		home.refund_dispatched_item(item_id, amount, storage_mult)


func _refund_surplus_delivery(item_id: StringName, amount: int, source_b: BuildingInstance = null) -> void:
	if item_id == &"" or amount <= 0:
		return
	var remaining := amount
	var storage_mult := get_workshop_storage_multiplier()

	# 1. Return to originating warehouse first if it has space.
	if source_b != null and source_b.data.category == BuildingData.Category.STORAGE:
		var free_home := maxi(0, source_b.get_effective_storage_capacity() - source_b.get_input_count(item_id))
		var put_home := mini(remaining, free_home)
		if put_home > 0:
			source_b.add_input(item_id, put_home)
			remaining -= put_home

	# 2. Otherwise redirect to any warehouse with available capacity.
	if remaining > 0:
		for b_id in buildings:
			var cand: BuildingInstance = buildings[b_id]
			if cand.data.category != BuildingData.Category.STORAGE:
				continue
			var free_wh := maxi(0, cand.get_effective_storage_capacity() - cand.get_input_count(item_id))
			var put_wh := mini(remaining, free_wh)
			if put_wh > 0:
				cand.add_input(item_id, put_wh)
				remaining -= put_wh
				if remaining <= 0:
					break

	# 3. Otherwise refund to originating workshop output buffer or global stock so nothing is lost.
	if remaining > 0 and source_b != null and source_b.data.category != BuildingData.Category.STORAGE:
		var cap := source_b.get_effective_max_output_storage(storage_mult)
		var free_out := maxi(0, cap - source_b.get_output_count(item_id))
		var put_out := mini(remaining, free_out)
		if put_out > 0:
			source_b.add_output(item_id, put_out, storage_mult)
			remaining -= put_out

	if remaining > 0:
		var drop_cell := source_b.origin if source_b != null else (world_gen.spawn_cell if world_gen != null else Vector2i.ZERO)
		spawn_salvage_pile(drop_cell, {item_id: remaining})


# --- BLUEPRINT-READY BUILDING CONFIGURATION TEMPLATES ---

func export_building_template(b: BuildingInstance) -> Dictionary:
	if b == null:
		return {}
	return {
		"building_id": String(b.data.id),
		"priority": b.priority,
		"use_carts": b.use_carts,
		"active_recipe_id": String(b.active_recipe.id) if b.active_recipe != null else "",
		"logistics": b.logistics.to_dict(),
	}


func apply_building_template(b: BuildingInstance, tpl: Dictionary) -> bool:
	if b == null or tpl.is_empty():
		return false
	if StringName(str(tpl.get("building_id", ""))) != b.data.id:
		return false
	set_building_priority(b.id, int(tpl.get("priority", BuildingInstance.Priority.NORMAL)))
	if bool(tpl.get("use_carts", false)) and are_carts_unlocked():
		set_building_use_carts(b.id, true)
	var rec_id := StringName(str(tpl.get("active_recipe_id", "")))
	if rec_id != &"":
		set_building_recipe(b.id, rec_id)
	var log_dict: Variant = tpl.get("logistics", null)
	if typeof(log_dict) == TYPE_DICTIONARY:
		b.logistics.from_dict(log_dict as Dictionary)
		sim_index.mark_consumers_changed()
		_dispatch_backoff.erase(b.id)
	return true


func _emit_monument_snapshot() -> void:
	monument_progress_changed.emit(get_monument_snapshot())


func _validate_active_workers() -> void:
	var storage_mult := get_workshop_storage_multiplier()
	var to_remove: Array[int] = []
	for w_id in workers:
		var w: WorkerAgent = workers[w_id]
		if w.is_builder():
			if w.state != WorkerAgent.State.RETURNING and not buildings.has(w.target_building_id):
				_send_builder_home(w)
			continue
		var carried_qty := maxi(1, w.carried_amount)
		var home_b: BuildingInstance = buildings.get(w.home_building_id, null)
		var target_b: BuildingInstance = buildings.get(w.target_building_id, null)
		if home_b == null:
			if w.is_carrying_to_target() and target_b != null:
				target_b.release_reservation(w.carried_resource_id, carried_qty)
			to_remove.append(w_id)
			continue

		if w.is_carrying_to_target() and target_b == null:
			_refund_worker_cargo(home_b, w.carried_resource_id, carried_qty, storage_mult)
			to_remove.append(w_id)
			continue

		if road_network.is_path_intact(w.road_cells):
			continue

		if w.is_carrying_to_target() and target_b != null:
			var new_path := road_network.find_path(home_b, target_b)
			if not new_path.is_empty():
				var new_waypoints := road_network.build_lane_waypoints(home_b, target_b, new_path, LANE_OFFSET_PX)
				w.set_route(new_path, new_waypoints, false)
				w.waypoint_index = _find_nearest_waypoint_index(w.world_pos, new_waypoints)
			else:
				target_b.release_reservation(w.carried_resource_id, carried_qty)
				_refund_worker_cargo(home_b, w.carried_resource_id, carried_qty, storage_mult)
				to_remove.append(w_id)
		else:
			if target_b != null:
				var back_path := road_network.find_path(target_b, home_b)
				if not back_path.is_empty():
					var back_waypoints := road_network.build_lane_waypoints(target_b, home_b, back_path, LANE_OFFSET_PX)
					w.set_route(back_path, back_waypoints, false)
					w.waypoint_index = _find_nearest_waypoint_index(w.world_pos, back_waypoints)
				else:
					to_remove.append(w_id)
			else:
				to_remove.append(w_id)

	for w_id in to_remove:
		workers.erase(w_id)


func _update_building_statuses() -> void:
	var storage_mult := get_workshop_storage_multiplier()
	for b_id in buildings:
		var b: BuildingInstance = buildings[b_id]
		b.missing_input_items.clear()

		if b.is_paused:
			b.has_reachable_target = false
			b.status_flag = BuildingInstance.StatusFlag.PAUSED
			continue

		if b.is_under_construction:
			b.has_reachable_target = false
			b.status_flag = BuildingInstance.StatusFlag.UNDER_CONSTRUCTION if b.is_construction_funded() else BuildingInstance.StatusFlag.AWAITING_MATERIALS
			continue

		if b.data.category == BuildingData.Category.EXPLORATION:
			b.has_reachable_target = true
			if b.survey_completed:
				b.status_flag = BuildingInstance.StatusFlag.NONE
			else:
				b.status_flag = BuildingInstance.StatusFlag.NO_ROAD if not b.road_connected else BuildingInstance.StatusFlag.NONE
			continue

		if b.data.placement_mode == BuildingData.PlacementMode.NEAR_OR_ON_DEPOSIT and not _has_extractable_deposit(b):
			b.has_reachable_target = _has_any_reachable_consumer(b) if b.road_connected else false
			b.status_flag = BuildingInstance.StatusFlag.DEPLETED
			continue

		if not b.road_connected:
			b.has_reachable_target = false
			b.status_flag = BuildingInstance.StatusFlag.NO_ROAD
			continue

		if b.data.category == BuildingData.Category.RESEARCH:
			b.has_reachable_target = true
			if active_research_id != &"" and not research_paused and not b.is_working:
				b.status_flag = BuildingInstance.StatusFlag.MISSING_INPUTS
				for k in get_tech_remaining_cost(active_research_id):
					var iid := StringName(k)
					if b.get_input_count(iid) <= 0:
						b.missing_input_items.append(iid)
			else:
				b.status_flag = BuildingInstance.StatusFlag.NONE
			continue
		if b.data.category == BuildingData.Category.MONUMENT or b.data.category == BuildingData.Category.STORAGE or b.data.category == BuildingData.Category.HOUSING or b.data.category == BuildingData.Category.DEFENSE:
			b.has_reachable_target = true
			b.status_flag = BuildingInstance.StatusFlag.NONE
			continue

		b.has_reachable_target = _has_any_reachable_consumer(b)
		var outputs_auto_archive := _all_outputs_auto_archive(b)

		if b.is_any_output_full(storage_mult) and not outputs_auto_archive:
			b.status_flag = BuildingInstance.StatusFlag.OUTPUT_FULL if (b.has_reachable_target or not b.data.input_items.is_empty()) else BuildingInstance.StatusFlag.NO_ROUTE_TARGET
		elif not b.data.input_items.is_empty() and not b.is_working:
			var missing := b.compute_missing_inputs()
			if not missing.is_empty():
				b.missing_input_items = missing
				b.status_flag = BuildingInstance.StatusFlag.MISSING_INPUTS
			elif not b.has_reachable_target and b.has_any_output_ready() and not outputs_auto_archive:
				b.status_flag = BuildingInstance.StatusFlag.NO_ROUTE_TARGET
			else:
				b.status_flag = BuildingInstance.StatusFlag.NONE
		elif not b.has_reachable_target and not outputs_auto_archive and (b.data.input_items.is_empty() or b.has_any_output_ready()):
			b.status_flag = BuildingInstance.StatusFlag.NO_ROUTE_TARGET
		else:
			b.status_flag = BuildingInstance.StatusFlag.NONE


func _all_outputs_auto_archive(b: BuildingInstance) -> bool:
	var out_ids := b.data.get_output_item_ids()
	if out_ids.is_empty():
		return false
	for item_id in out_ids:
		var item_data := registry.get_item(item_id)
		if item_data == null or not item_data.auto_archive_when_no_consumer:
			return false
	return true


func _count_workers_for_home(home_id: int) -> int:
	return sim_index.get_workers_for_home(workers, home_id)


func _count_workers_heading_to(target_id: int) -> int:
	return sim_index.get_workers_heading_to(workers, target_id)


func _has_any_reachable_consumer(source_b: BuildingInstance) -> bool:
	for item_id in source_b.data.get_output_item_ids():
		if _has_any_reachable_consumer_for_item(source_b, item_id):
			return true
	return false


func _has_any_reachable_consumer_for_item(source_b: BuildingInstance, item_id: StringName) -> bool:
	if not source_b.road_connected:
		return false
	var source_is_storage := source_b.data.category == BuildingData.Category.STORAGE
	var consumers := sim_index.get_reachable_consumers_for_item(buildings, road_network, source_b, item_id)
	for b_id in consumers:
		if b_id == source_b.id:
			continue
		var candidate: BuildingInstance = buildings.get(b_id, null)
		if candidate != null and candidate.accepts_delivery_item(item_id):
			return true
	if not source_is_storage:
		for b_id in sim_index.get_reachable_storages(buildings, road_network, source_b):
			if b_id == source_b.id:
				continue
			var candidate: BuildingInstance = buildings.get(b_id, null)
			if candidate != null and candidate.accepts_delivery_item(item_id):
				return true
	return false


# Smaller rank wins. Never mix road cost and priority into a single score:
# no distance or stock level should let a newer foundation jump the queue.
func _delivery_rank(dest: BuildingInstance, item: StringName) -> Array:
	var priority := dest.priority
	var held := dest.get_input_count(item) + dest.get_reserved_count(item)
	if dest.is_under_construction:
		return [-priority, DeliveryTier.SITE, dest.created_at_time, dest.id]
	if dest.data.id == DataRegistry.BUILDING_ROYAL_DEPOT and not commissions.active_commissions.is_empty():
		return [-priority, DeliveryTier.COMMISSION, 0.0, 0]
	if dest.needs_upgrade_item(item) and dest.get_upgrade_delivered(item) + dest.get_reserved_count(item) < int(dest.upgrade_cost[item]):
		return [-priority, DeliveryTier.SITE, dest.upgrade_started_at, dest.id]
	var tier := DeliveryTier.SERVICE
	match dest.data.category:
		BuildingData.Category.STORAGE:
			# Only actual storage is a fallback. Contract depots have real demand;
			# their built-in receive_priority must not override a player's settings.
			if dest.data.id not in [DataRegistry.BUILDING_ROYAL_DEPOT, DataRegistry.BUILDING_TRADING_POST]:
				tier = DeliveryTier.STORAGE
				if priority == BuildingInstance.Priority.NORMAL:
					priority = dest.logistics.receive_priority
					if dest.logistics.is_warehouse_below_desired(item,held):
						priority = BuildingInstance.Priority.HIGH
		BuildingData.Category.RESEARCH:
			tier = DeliveryTier.PRODUCTION
		BuildingData.Category.PRODUCTION, BuildingData.Category.EXTRACTION:
			# Supply a missing recipe before refilling another workshop's buffer.
			var needed := int(dest.get_active_inputs().get(item,0))
			tier = DeliveryTier.PRODUCTION if held < needed else DeliveryTier.BUFFER
	return [-priority, tier, 0.0, 0]


func _has_closer_warehouse(source: BuildingInstance, dest: BuildingInstance, item: StringName, cost: int) -> bool:
	# Reserve automatic deliveries for the closest shared access point,
	# even while its porters are returning. Dedicated routes bypass this choice.
	if source.logistics.distribution_mode != LogisticsConfigScript.DistributionMode.AUTO:
		return false
	var restricted := dest.logistics.distribution_mode == LogisticsConfigScript.DistributionMode.CUSTOM and not dest.logistics.preferred_suppliers.is_empty()
	for id in sim_index.get_reachable_storages(buildings, road_network, dest):
		var other: BuildingInstance = buildings.get(id)
		if other == null or other == source or not other.is_shared_warehouse():
			continue
		if other.is_paused or other.is_under_construction or not other.road_connected or other.data.worker_capacity <= 0:
			continue
		if other.priority < source.priority or other.logistics.distribution_mode != LogisticsConfigScript.DistributionMode.AUTO:
			continue
		if restricted and not dest.logistics.preferred_suppliers.has(id):
			continue
		if road_network.get_path_cost(other, dest) < cost and other.get_exportable_count(item) > 0:
			return true
	return false


# When the workshop and depot use different roads, a shared warehouse can
# relay the missing batch. Respect its reserve, incoming cargo and player filters.
func _needs_order_relay(source: BuildingInstance, wh: BuildingInstance, item: StringName) -> bool:
	if wh.is_under_construction or wh.logistics.warehouse_mode == LogisticsConfigScript.WarehouseMode.IMPORT_ONLY:
		return false
	if wh.get_exportable_count(item) + wh.get_reserved_count(item) > 0:
		return false
	for id in sim_index.get_reachable_storages(buildings, road_network, wh):
		var depot: BuildingInstance = buildings.get(id)
		if depot == null or depot.data.id != DataRegistry.BUILDING_ROYAL_DEPOT or depot.is_paused or depot.is_under_construction:
			continue
		if wh.logistics.distribution_mode == LogisticsConfigScript.DistributionMode.CUSTOM and not wh.logistics.preferred_destinations.has(id):
			continue
		if depot.get_free_input_space(item) < 1 or road_network.are_buildings_reachable(source, depot):
			continue
		if depot.logistics.distribution_mode == LogisticsConfigScript.DistributionMode.CUSTOM and not depot.logistics.preferred_suppliers.is_empty() and not depot.logistics.preferred_suppliers.has(wh.id):
			continue
		return true
	return false


func _find_best_delivery_target(source_b: BuildingInstance, item_id: StringName) -> Dictionary:
	var source_is_storage := source_b.data.category == BuildingData.Category.STORAGE
	var storage_mult := get_workshop_storage_multiplier()
	var custom := source_b.logistics.distribution_mode == LogisticsConfigScript.DistributionMode.CUSTOM
	var destinations := source_b.logistics.preferred_destinations
	var consumers := sim_index.get_reachable_consumers_for_item(buildings, road_network, source_b, item_id)
	var stores := sim_index.get_reachable_storages(buildings, road_network, source_b)
	var best: Dictionary = {}
	for ids: Array in [consumers, stores]:
		for id in ids:
			if id == source_b.id or (custom and not destinations.has(id)):
				continue
			var dest: BuildingInstance = buildings.get(id)
			if dest == null or dest.is_paused:
				continue
			# Anno 1800 shared warehouses share one unified pool — never shuffle goods between them!
			if source_b.is_shared_warehouse() and dest.is_shared_warehouse() and not dest.is_under_construction:
				continue
			var suppliers := dest.logistics.preferred_suppliers
			if dest.logistics.distribution_mode == LogisticsConfigScript.DistributionMode.CUSTOM and not suppliers.is_empty() and not suppliers.has(source_b.id):
				continue
			if dest.get_free_input_space(item_id, storage_mult) < 1:
				continue
			var rank := _delivery_rank(dest,item_id)
			if not source_is_storage and not custom and not commissions.active_commissions.is_empty() and dest.is_shared_warehouse() and rank[1] == DeliveryTier.STORAGE:
				if _needs_order_relay(source_b, dest, item_id):
					rank[1] = DeliveryTier.COMMISSION
			# No automatic warehouse-to-warehouse ping-pong. A warehouse foundation
			# is still a site, and dedicated player routes are handled separately.
			if source_is_storage and rank[1] == DeliveryTier.STORAGE:
				continue
			if not best.is_empty() and rank > best.base:
				continue
			var path := road_network.find_path(source_b,dest)
			if path.is_empty():
				continue
			var cost := road_network.get_path_cost(source_b,dest)
			if source_b.is_shared_warehouse() and _has_closer_warehouse(source_b, dest, item_id, cost):
				continue
			var full_rank := rank + [cost]
			if best.is_empty() or full_rank < best.rank or (full_rank == best.rank and id < best.target.id):
				best = {"target":dest, "path":path, "rank":full_rank, "base":rank}
	return best


func _find_nearest_waypoint_index(pos: Vector2, waypoints: Array[Vector2]) -> int:
	if waypoints.is_empty():
		return 0
	var best_idx := 0
	var best_dist := INF
	for i in range(waypoints.size()):
		var d := pos.distance_squared_to(waypoints[i])
		if d < best_dist:
			best_dist = d
			best_idx = i
	return mini(best_idx + 1, waypoints.size() - 1)


func notify_state_reloaded() -> void:
	sim_index.invalidate_all()
	stats.reset()
	prosperity.recompute(self, false)
	_status_dirty = true
	_mark_network_dirty()
	_refresh_road_network()
	prosperity.recompute(self, true)
	if threats.bandit_camps.is_empty():
		threats.generate_procedural_camps(self)
	if exploration_pois.pois.is_empty():
		exploration_pois.generate_procedural_pois(self)
	commissions.ensure_available_offers(self)
	commissions.sync_royal_depots(self)
	_emit_monument_snapshot()
	economy_changed.emit()
	map_changed.emit()

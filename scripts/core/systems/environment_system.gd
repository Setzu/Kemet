class_name EnvironmentSystem
extends RefCounted

## Phase 6 — Dynamic Environment: Predictable Nile Flood Cycles, Irrigation, Sandstorms & Beneficial Events.
## - Never causes arbitrary catastrophic destruction without warning or mitigation.
## - Nile flood cycle (RISING -> FLOOD -> RECEDING -> DRY) drives agricultural rhythm & engineering.
## - Dikes (flood_dike) protect roads/sites from flood & sandstorm penalties; Canals (irrigation_canal) boost dry-season fertility.

enum Season {
	RISING = 0,
	FLOOD = 1,
	RECEDING = 2,
	DRY = 3,
}

enum EventKind {
	NONE = 0,
	SANDSTORM = 1,
	BUMPER_HARVEST = 2,
	FAVORABLE_WINDS = 3,
	MERCHANT_CARAVAN = 4,
}

const SEASON_NAMES_FR: Dictionary = {
	Season.RISING: "Akhet • Montée des eaux",
	Season.FLOOD: "Akhet • Crue du Nil",
	Season.RECEDING: "Peret • Décrue fertile",
	Season.DRY: "Shemou • Saison sèche",
}

const EVENT_NAMES_FR: Dictionary = {
	EventKind.NONE: "Temps clément",
	EventKind.SANDSTORM: "Tempête de sable",
	EventKind.BUMPER_HARVEST: "Récolte exceptionnelle",
	EventKind.FAVORABLE_WINDS: "Vents favorables du Nil",
	EventKind.MERCHANT_CARAVAN: "Caravane de passage",
}

const AGRI_BUILDING_IDS: Array[StringName] = [
	&"wheat_field",
	&"barley_field",
	&"flax_field",
	&"date_grove",
	&"reed_harvester",
]

const DIKE_PROTECTION_RADIUS: float = 7.0
const CANAL_IRRIGATION_RADIUS: float = 8.0

var season_duration_sec: float = 90.0
var event_interval_sec: float = 150.0
var events_enabled: bool = true
var flood_severity: float = 1.0 # 0.5 (mild) .. 1.5 (harsh)

var current_season: int = Season.RISING
var season_timer: float = 0.0
var year_count: int = 1

var active_event: int = EventKind.NONE
var event_timer: float = 0.0
var upcoming_event: int = EventKind.NONE
var forecast_timer: float = 0.0
var _next_event_countdown: float = 120.0
var _pending_alerts: Array[Dictionary] = []


func reset() -> void:
	current_season = Season.RISING
	season_timer = 0.0
	year_count = 1
	active_event = EventKind.NONE
	event_timer = 0.0
	upcoming_event = EventKind.NONE
	forecast_timer = 0.0
	_next_event_countdown = 120.0
	_pending_alerts.clear()


func pop_alerts() -> Array[Dictionary]:
	if _pending_alerts.is_empty():
		return [] as Array[Dictionary]
	var out := _pending_alerts.duplicate()
	_pending_alerts.clear()
	return out


func tick(sim: SimulationEngine, dt: float) -> void:
	if sim == null or dt <= 0.0:
		return

	# 1. Advance predictable Nile Flood Cycle
	season_timer += dt
	if season_timer >= season_duration_sec:
		season_timer -= season_duration_sec
		current_season = (current_season + 1) % 4
		if current_season == Season.RISING:
			year_count += 1
		_pending_alerts.append({
			"kind": &"season_change",
			"message_fr": "Saison du Nil (An %d) : %s." % [year_count, get_season_name_fr()],
			"world_pos": Vector2.ZERO,
		})
		sim.economy_changed.emit()

	# 2. Dynamic Events with 30s advance forecast
	if not events_enabled:
		active_event = EventKind.NONE
		upcoming_event = EventKind.NONE
		return

	if active_event != EventKind.NONE:
		event_timer -= dt
		if event_timer <= 0.0:
			active_event = EventKind.NONE
			event_timer = 0.0
			_next_event_countdown = event_interval_sec
			sim.economy_changed.emit()
	elif upcoming_event != EventKind.NONE:
		forecast_timer -= dt
		if forecast_timer <= 0.0:
			_start_event(sim, upcoming_event)
			upcoming_event = EventKind.NONE
			forecast_timer = 0.0
	else:
		_next_event_countdown -= dt
		if _next_event_countdown <= 0.0:
			_schedule_forecast(sim)


func _schedule_forecast(sim: SimulationEngine) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(sim.world_seed) ^ (year_count * 131) ^ int(sim.tick_count)
	var choices: Array[int] = [
		EventKind.SANDSTORM,
		EventKind.BUMPER_HARVEST,
		EventKind.FAVORABLE_WINDS,
		EventKind.MERCHANT_CARAVAN,
	]
	upcoming_event = choices[rng.randi_range(0, choices.size() - 1)]
	forecast_timer = 30.0
	_pending_alerts.append({
		"kind": &"event_forecast",
		"message_fr": "Prévision météo (dans 30s) : %s." % str(EVENT_NAMES_FR.get(upcoming_event, "")),
		"world_pos": Vector2.ZERO,
	})


func _start_event(sim: SimulationEngine, kind: int) -> void:
	active_event = kind
	match kind:
		EventKind.SANDSTORM:
			event_timer = 45.0
		EventKind.BUMPER_HARVEST:
			event_timer = 60.0
		EventKind.FAVORABLE_WINDS:
			event_timer = 60.0
		EventKind.MERCHANT_CARAVAN:
			event_timer = 60.0
			sim.prosperity.trade_prosperity_bonus += 5.0
			if sim.commissions != null:
				sim.commissions.ensure_available_offers(sim)
		_:
			event_timer = 30.0
	_pending_alerts.append({
		"kind": &"event_started",
		"message_fr": "Événement en cours : %s." % str(EVENT_NAMES_FR.get(kind, "")),
		"world_pos": Vector2.ZERO,
	})
	sim.economy_changed.emit()


func is_cell_protected_by_dike(sim: SimulationEngine, cell: Vector2i) -> bool:
	if sim == null:
		return false
	var r_sq := DIKE_PROTECTION_RADIUS * DIKE_PROTECTION_RADIUS
	for b_id in sim.buildings:
		var b: BuildingInstance = sim.buildings[b_id]
		if b.data.id == DataRegistry.BUILDING_FLOOD_DIKE and not b.is_under_construction and not b.is_paused:
			if Vector2(b.origin - cell).length_squared() <= r_sq:
				return true
	return false


func is_cell_irrigated_by_canal(sim: SimulationEngine, cell: Vector2i) -> bool:
	if sim == null:
		return false
	var r_sq := CANAL_IRRIGATION_RADIUS * CANAL_IRRIGATION_RADIUS
	for b_id in sim.buildings:
		var b: BuildingInstance = sim.buildings[b_id]
		if b.data.id == DataRegistry.BUILDING_IRRIGATION_CANAL and not b.is_under_construction and not b.is_paused:
			if Vector2(b.origin - cell).length_squared() <= r_sq:
				return true
	return false


func get_building_environment_multiplier(sim: SimulationEngine, b: BuildingInstance) -> float:
	if sim == null or b == null or b.data == null:
		return 1.0
	var mult := 1.0
	var is_agri := AGRI_BUILDING_IDS.has(b.data.id)
	if is_agri:
		match current_season:
			Season.RISING:
				mult *= 1.15
			Season.FLOOD:
				mult *= 1.0 + 0.45 * clampf(flood_severity, 0.5, 1.0)
			Season.RECEDING:
				mult *= 1.55
			Season.DRY:
				mult *= 0.85
		if is_cell_irrigated_by_canal(sim, b.origin):
			mult *= 1.30
		if active_event == EventKind.BUMPER_HARVEST:
			mult *= 1.35
	if active_event == EventKind.SANDSTORM and b.data.category == BuildingData.Category.EXTRACTION:
		if not is_cell_protected_by_dike(sim, b.origin):
			mult *= 0.88
	return mult


func get_worker_speed_multiplier(sim: SimulationEngine, cell: Vector2i) -> float:
	if sim == null:
		return 1.0
	var mult := 1.0
	if active_event == EventKind.FAVORABLE_WINDS:
		mult *= 1.22
	elif active_event == EventKind.SANDSTORM:
		mult *= 0.92 if is_cell_protected_by_dike(sim, cell) else 0.75
	if current_season == Season.FLOOD:
		if not is_cell_protected_by_dike(sim, cell) and sim.grid != null and _is_near_water(sim.grid, cell, 2):
			var penalty := clampf(0.25 * flood_severity, 0.10, 0.40)
			mult *= (1.0 - penalty)
	return mult


func _is_near_water(grid: WorldGrid, cell: Vector2i, radius: int) -> bool:
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			if grid.is_water(cell + Vector2i(dx, dy)):
				return true
	return false


func get_river_boat_speed_multiplier() -> float:
	var mult := 1.0
	if current_season == Season.FLOOD:
		mult *= 1.15
	elif current_season == Season.DRY:
		mult *= 0.90
	if active_event == EventKind.FAVORABLE_WINDS:
		mult *= 1.25
	elif active_event == EventKind.SANDSTORM:
		mult *= 0.80
	return mult


func get_season_name_fr() -> String:
	return str(SEASON_NAMES_FR.get(current_season, "Akhet"))


func get_event_name_fr() -> String:
	return str(EVENT_NAMES_FR.get(active_event, "Temps clément"))


func get_forecast_text_fr() -> String:
	if active_event != EventKind.NONE:
		return "%s (%ds restantes)" % [get_event_name_fr(), int(ceili(event_timer))]
	if upcoming_event != EventKind.NONE:
		return "Prévision : %s dans %ds" % [str(EVENT_NAMES_FR.get(upcoming_event, "")), int(ceili(forecast_timer))]
	var next_s := (current_season + 1) % 4
	var rem := maxi(1, int(ceili(season_duration_sec - season_timer)))
	return "Prochaine saison : %s (%ds)" % [str(SEASON_NAMES_FR.get(next_s, "")), rem]


func to_dict() -> Dictionary:
	return {
		"current_season": current_season,
		"season_timer": season_timer,
		"year_count": year_count,
		"active_event": active_event,
		"event_timer": event_timer,
		"upcoming_event": upcoming_event,
		"forecast_timer": forecast_timer,
		"next_event_countdown": _next_event_countdown,
		"events_enabled": events_enabled,
		"flood_severity": flood_severity,
	}


func from_dict(d: Dictionary) -> void:
	reset()
	current_season = clampi(int(d.get("current_season", Season.RISING)), 0, 3)
	season_timer = maxf(0.0, float(d.get("season_timer", 0.0)))
	year_count = maxi(1, int(d.get("year_count", 1)))
	active_event = clampi(int(d.get("active_event", EventKind.NONE)), 0, 4)
	event_timer = maxf(0.0, float(d.get("event_timer", 0.0)))
	upcoming_event = clampi(int(d.get("upcoming_event", EventKind.NONE)), 0, 4)
	forecast_timer = maxf(0.0, float(d.get("forecast_timer", 0.0)))
	_next_event_countdown = maxf(0.0, float(d.get("next_event_countdown", 120.0)))
	events_enabled = bool(d.get("events_enabled", true))
	flood_severity = clampf(float(d.get("flood_severity", 1.0)), 0.5, 1.5)

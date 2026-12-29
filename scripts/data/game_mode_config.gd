class_name GameModeConfig
extends RefCounted

## Phase 11 — Game Modes & New-Game Customization (Peaceful / Standard / Hard / Custom).
## Ensures Peaceful Mode offers the complete industrial, research, exploration, trade, river & monument loop
## with zero hostile threats, while Standard and Hard scale threats, floods, resources & research costs.

const PRESET_PEACEFUL: StringName = &"peaceful"
const PRESET_STANDARD: StringName = &"standard"
const PRESET_HARD: StringName = &"hard"
const PRESET_CUSTOM: StringName = &"custom"

var preset_id: StringName = PRESET_STANDARD
var peaceful_mode: bool = false
var threat_frequency: float = 1.0 # 0.0..2.0
var events_enabled: bool = true
var flood_severity: float = 1.0 # 0.5..1.5
var resource_abundance: float = 1.0 # 0.5..2.0
var research_cost_multiplier: float = 1.0 # 0.5..2.0
var starting_bricks_override: int = 85
var demolition_refund_ratio: float = 0.70 # 0.50..1.00
var citizen_consumption_multiplier: float = 1.0 # 0.70..1.50
var citizen_max_penalty: float = 0.15 # 0.00..0.25
var threat_prosperity_threshold: float = 280.0
var first_raid_grace_sec: float = 300.0


func apply_preset(preset: StringName) -> void:
	preset_id = preset
	match preset:
		PRESET_PEACEFUL:
			peaceful_mode = true
			threat_frequency = 0.0
			events_enabled = true
			flood_severity = 0.75
			resource_abundance = 1.25
			research_cost_multiplier = 0.85
			starting_bricks_override = 120
			demolition_refund_ratio = 1.0
			citizen_consumption_multiplier = 0.85
			citizen_max_penalty = 0.0
			threat_prosperity_threshold = 280.0
			first_raid_grace_sec = 300.0
		PRESET_HARD:
			peaceful_mode = false
			threat_frequency = 1.5
			events_enabled = true
			flood_severity = 1.35
			resource_abundance = 0.75
			research_cost_multiplier = 1.25
			starting_bricks_override = 60
			demolition_refund_ratio = 0.50
			citizen_consumption_multiplier = 1.20
			citizen_max_penalty = 0.25
			threat_prosperity_threshold = 180.0
			first_raid_grace_sec = 180.0
		_:
			preset_id = PRESET_STANDARD
			peaceful_mode = false
			threat_frequency = 1.0
			events_enabled = true
			flood_severity = 1.0
			resource_abundance = 1.0
			research_cost_multiplier = 1.0
			starting_bricks_override = 85
			demolition_refund_ratio = 0.70
			citizen_consumption_multiplier = 1.0
			citizen_max_penalty = 0.15
			threat_prosperity_threshold = 280.0
			first_raid_grace_sec = 300.0


func apply_to_simulation(sim: SimulationEngine, apply_starting_stock: bool = false) -> void:
	if sim == null:
		return
	if sim.prosperity != null:
		sim.prosperity.peaceful_mode = peaceful_mode
		sim.prosperity.threat_prosperity_threshold = maxf(60.0, threat_prosperity_threshold)
	if sim.environment != null:
		sim.environment.events_enabled = events_enabled
		sim.environment.flood_severity = clampf(flood_severity, 0.5, 1.5)
	if sim.citizen_needs != null:
		sim.citizen_needs.consumption_rate_multiplier = clampf(citizen_consumption_multiplier, 0.5, 2.0)
		sim.citizen_needs.max_penalty_override = clampf(citizen_max_penalty, 0.0, 0.25)
	if sim.threats != null:
		sim.threats.first_raid_grace_duration = maxf(30.0, first_raid_grace_sec)
	if sim.balance != null:
		# Clone balance per-simulation before scaling so shared defaults are never mutated
		var base_bal: GameBalance = sim.registry.balance if (sim.registry != null and sim.registry.balance != null) else GameBalance.new()
		var b_copy: GameBalance = base_bal.duplicate()
		var tf := clampf(threat_frequency, 0.0, 2.0)
		if peaceful_mode or tf <= 0.01:
			b_copy.bandit_camp_count = 0
		else:
			b_copy.bandit_camp_count = maxi(2, int(round(float(base_bal.bandit_camp_count) * tf)))
			b_copy.bandit_raid_base_interval_sec = maxf(30.0, base_bal.bandit_raid_base_interval_sec / tf)
		var ab := clampf(resource_abundance, 0.5, 2.0)
		var scaled_reserves: Dictionary = {}
		for k in base_bal.deposit_tile_reserves:
			scaled_reserves[k] = maxi(40, int(round(float(base_bal.deposit_tile_reserves[k]) * ab)))
		b_copy.deposit_tile_reserves = scaled_reserves
		var ref_r := clampf(demolition_refund_ratio, 0.50, 1.0)
		b_copy.finished_building_recovery_ratio = ref_r
		b_copy.road_dismantle_recovery_ratio = clampf(ref_r + 0.05, 0.50, 1.0)
		var start_stock: Dictionary = base_bal.starting_global_stock.duplicate()
		start_stock[DataRegistry.ITEM_BRICK] = maxi(50, starting_bricks_override)
		b_copy.starting_global_stock = start_stock
		sim.balance = b_copy
		if apply_starting_stock and sim.shared_warehouse_pool.has(DataRegistry.ITEM_BRICK):
			sim.shared_warehouse_pool[DataRegistry.ITEM_BRICK] = maxi(50, starting_bricks_override)


func get_display_name_fr() -> String:
	match preset_id:
		PRESET_PEACEFUL:
			return "Mode Paisible"
		PRESET_HARD:
			return "Mode Difficile"
		PRESET_CUSTOM:
			return "Mode Personnalisé"
	return "Mode Standard"


func to_dict() -> Dictionary:
	return {
		"preset_id": String(preset_id),
		"peaceful_mode": peaceful_mode,
		"threat_frequency": threat_frequency,
		"events_enabled": events_enabled,
		"flood_severity": flood_severity,
		"resource_abundance": resource_abundance,
		"research_cost_multiplier": research_cost_multiplier,
		"starting_bricks_override": starting_bricks_override,
		"demolition_refund_ratio": demolition_refund_ratio,
		"citizen_consumption_multiplier": citizen_consumption_multiplier,
		"citizen_max_penalty": citizen_max_penalty,
		"threat_prosperity_threshold": threat_prosperity_threshold,
		"first_raid_grace_sec": first_raid_grace_sec,
	}


func from_dict(d: Dictionary) -> void:
	var pid := StringName(str(d.get("preset_id", "standard")))
	apply_preset(pid)
	peaceful_mode = bool(d.get("peaceful_mode", peaceful_mode))
	threat_frequency = clampf(float(d.get("threat_frequency", threat_frequency)), 0.0, 2.0)
	events_enabled = bool(d.get("events_enabled", events_enabled))
	flood_severity = clampf(float(d.get("flood_severity", flood_severity)), 0.5, 1.5)
	resource_abundance = clampf(float(d.get("resource_abundance", resource_abundance)), 0.5, 2.0)
	research_cost_multiplier = clampf(float(d.get("research_cost_multiplier", research_cost_multiplier)), 0.5, 2.0)
	starting_bricks_override = maxi(50, int(d.get("starting_bricks_override", starting_bricks_override)))
	demolition_refund_ratio = clampf(float(d.get("demolition_refund_ratio", demolition_refund_ratio)), 0.50, 1.0)
	citizen_consumption_multiplier = clampf(float(d.get("citizen_consumption_multiplier", citizen_consumption_multiplier)), 0.5, 2.0)
	citizen_max_penalty = clampf(float(d.get("citizen_max_penalty", citizen_max_penalty)), 0.0, 0.25)
	threat_prosperity_threshold = maxf(60.0, float(d.get("threat_prosperity_threshold", threat_prosperity_threshold)))
	first_raid_grace_sec = maxf(30.0, float(d.get("first_raid_grace_sec", first_raid_grace_sec)))

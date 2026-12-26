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


func apply_preset(preset: StringName) -> void:
	preset_id = preset
	match preset:
		PRESET_PEACEFUL:
			peaceful_mode = true
			threat_frequency = 0.0
			events_enabled = true
			flood_severity = 0.75
			resource_abundance = 1.25
			research_cost_multiplier = 1.0
		PRESET_HARD:
			peaceful_mode = false
			threat_frequency = 1.5
			events_enabled = true
			flood_severity = 1.35
			resource_abundance = 0.80
			research_cost_multiplier = 1.25
		_:
			preset_id = PRESET_STANDARD
			peaceful_mode = false
			threat_frequency = 1.0
			events_enabled = true
			flood_severity = 1.0
			resource_abundance = 1.0
			research_cost_multiplier = 1.0


func apply_to_simulation(sim: SimulationEngine) -> void:
	if sim == null:
		return
	if sim.prosperity != null:
		sim.prosperity.peaceful_mode = peaceful_mode
	if sim.environment != null:
		sim.environment.events_enabled = events_enabled
		sim.environment.flood_severity = clampf(flood_severity, 0.5, 1.5)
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
		sim.balance = b_copy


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
	}


func from_dict(d: Dictionary) -> void:
	preset_id = StringName(str(d.get("preset_id", "standard")))
	peaceful_mode = bool(d.get("peaceful_mode", false))
	threat_frequency = clampf(float(d.get("threat_frequency", 1.0)), 0.0, 2.0)
	events_enabled = bool(d.get("events_enabled", true))
	flood_severity = clampf(float(d.get("flood_severity", 1.0)), 0.5, 1.5)
	resource_abundance = clampf(float(d.get("resource_abundance", 1.0)), 0.5, 2.0)
	research_cost_multiplier = clampf(float(d.get("research_cost_multiplier", 1.0)), 0.5, 2.0)

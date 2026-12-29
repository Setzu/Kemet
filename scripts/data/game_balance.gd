class_name GameBalance
extends Resource

@export var worker_base_speed: float = 72.0
@export var dirt_road_speed_multiplier: float = 1.0
@export var paved_road_speed_multiplier: float = 1.75
@export var royal_road_speed_multiplier: float = 2.30

@export var worker_carry_capacity: int = 2
@export var cart_carry_capacity: int = 6
@export var worker_load_duration: float = 0.50
@export var worker_unload_duration: float = 0.50
@export var cart_load_duration: float = 0.85
@export var cart_unload_duration: float = 0.85

@export var ration_speed_bonus: float = 0.50

# Configurable demolition & salvage recovery ratios (physical, never creates extra resources).
@export var foundation_cancel_recovery_ratio: float = 1.0
@export var finished_building_recovery_ratio: float = 0.70
@export var road_dismantle_recovery_ratio: float = 0.75

# Phase 3 — Configurable Bandits & Automated Defense parameters.
@export var bandit_camp_count: int = 5
@export var bandit_min_distance_from_spawn: float = 26.0
@export var bandit_raid_base_interval_sec: float = 135.0
@export var bandit_raider_speed: float = 56.0
@export var bandit_max_steal_qty: int = 3
@export var defense_wear_per_skirmish: int = 1
@export var expedition_equipment_cost: int = 3

# Base workforce provided by the royal camp around the Monument before building houses.
@export var starting_base_population: int = 10

@export var paved_road_cost: Dictionary = {
	&"cut_stone": 2,
}
@export var royal_road_cost: Dictionary = {
	&"cut_stone": 2,
	&"copper_ingot": 1,
}

@export var starting_global_stock: Dictionary = {
	&"brick": 85,
	&"cut_stone": 0,
	&"papyrus_scroll": 0,
	&"ration": 0,
	&"copper_ingot": 0,
	&"bronze_ingot": 0,
	&"gold_bar": 0,
}

# Progressive delivery costs for Survey Obelisk activation by sector ring distance (1..4).
@export var obelisk_survey_costs: Array[Dictionary] = [
	{&"brick": 20, &"papyrus_scroll": 8},
	{&"brick": 35, &"papyrus_scroll": 16, &"ration": 8},
	{&"brick": 50, &"papyrus_scroll": 25, &"cut_stone": 25, &"ration": 15},
	{&"brick": 60, &"papyrus_scroll": 35, &"cut_stone": 40, &"ration": 25},
]

# Obelisk discovery reach (in grid tiles from obelisk center to veiled sector edges).
@export var obelisk_cardinal_reveal_radius: float = 9.8
@export var obelisk_diagonal_reveal_radius: float = 3.5

# Finite reserves per deposit tile (water & fertile Nile wheat remain infinite/renewable).
@export var deposit_tile_reserves: Dictionary = {
	&"clay": 220,
	&"papyrus_reed": 220,
	&"limestone": 280,
	&"copper_ore": 220,
	&"tin_ore": 200,
	&"gold_ore": 180,
}


func get_deposit_tile_reserve(item_id: StringName) -> int:
	if deposit_tile_reserves.has(item_id):
		return maxi(1, int(deposit_tile_reserves[item_id]))
	return 200


func get_obelisk_survey_cost(ring_distance: int) -> Dictionary:
	if obelisk_survey_costs.is_empty():
		return {&"brick": 20, &"papyrus_scroll": 8}
	var idx := clampi(ring_distance - 1, 0, obelisk_survey_costs.size() - 1)
	var raw: Dictionary = obelisk_survey_costs[idx]
	var out: Dictionary = {}
	for k in raw:
		out[StringName(k)] = int(raw[k])
	return out

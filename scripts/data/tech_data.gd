class_name TechData
extends Resource

@export var id: StringName = &""
@export var era: int = 1
@export var branch: StringName = &"general"
@export var display_name: String = ""
@export var description: String = ""
@export var cost: Dictionary = {} # StringName -> int
@export var prerequisites: Array[StringName] = []
@export var unlocks_buildings: Array[StringName] = []
@export var unlocks_roads: Array[StringName] = []
@export var unlocks_monuments: Array[StringName] = []
@export var reveals_deposit_hints: Array[StringName] = []

# Data-driven global bonuses applied dynamically by SimulationEngine.
@export var global_worker_speed_bonus: float = 0.0
@export var warehouse_capacity: int = 0
@export var workshop_storage_multiplier_bonus: float = 0.0
@export var extractor_speed_bonus: float = 0.0
@export var processor_speed_bonus: float = 0.0
@export var load_time_reduction: float = 0.0
@export var ration_bonus_upgrade: float = 0.0
@export var unlocks_carts: bool = false
@export var unlocks_tier2_upgrades: bool = false
@export var unlocks_remote_planning: bool = false
@export var order_index: int = 0

var unlocks_upgrades: Array[StringName] = []
var unlocks_recipes: Array[StringName] = []
var production_targets: Array[StringName] = []
var targeted_speed_bonus := 0.0


func has_direct_reward() -> bool:
	# These effects are applied by the construction, population and river systems.
	if id in [&"automated_construction", &"urban_planning", &"river_ports", &"advanced_navigation"]:
		return true
	return (
		not unlocks_buildings.is_empty() or not unlocks_monuments.is_empty()
		or not unlocks_upgrades.is_empty() or not unlocks_recipes.is_empty()
		or not unlocks_roads.is_empty() or not reveals_deposit_hints.is_empty()
		or (targeted_speed_bonus > 0 and not production_targets.is_empty())
		or global_worker_speed_bonus > 0 or warehouse_capacity > 0
		or workshop_storage_multiplier_bonus > 0 or extractor_speed_bonus > 0
		or processor_speed_bonus > 0 or load_time_reduction > 0 or ration_bonus_upgrade > 0
		or unlocks_carts or unlocks_tier2_upgrades or unlocks_remote_planning
	)

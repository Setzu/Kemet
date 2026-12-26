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
@export var workshop_storage_multiplier_bonus: float = 0.0
@export var extractor_speed_bonus: float = 0.0
@export var processor_speed_bonus: float = 0.0
@export var load_time_reduction: float = 0.0
@export var ration_bonus_upgrade: float = 0.0
@export var unlocks_carts: bool = false
@export var unlocks_tier2_upgrades: bool = false
@export var unlocks_remote_planning: bool = false
@export var order_index: int = 0

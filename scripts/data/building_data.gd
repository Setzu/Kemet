class_name BuildingData
extends Resource

enum Category {
	EXTRACTION,
	PRODUCTION,
	MONUMENT,
	STORAGE,
	EXPLORATION,
	HOUSING,
	RESEARCH,
	DEFENSE,
}

enum PlacementMode {
	OPEN_SAND,
	NEAR_OR_ON_DEPOSIT,
	ADJACENT_TO_WATER,
	NEAR_WATER,
	ADJACENT_TO_FOG,
}

@export var id: StringName = &""
@export var display_name: String = ""
@export var short_label: String = ""
@export var tooltip: String = ""
@export var category: Category = Category.EXTRACTION
@export var placement_mode: PlacementMode = PlacementMode.OPEN_SAND
@export var required_deposit_id: StringName = &""
@export var water_proximity_range: int = 3
@export var footprint: Vector2i = Vector2i(2, 2)
@export var sprite_texture: Texture2D
@export var max_count: int = 0
@export var buildable_directly: bool = true
@export var building_tier: int = 1

@export var build_cost: Dictionary = {} # StringName -> int
@export var required_tech_id: StringName = &""

@export var input_items: Dictionary = {} # StringName -> int
@export var output_items: Dictionary = {} # StringName -> int
@export var craft_time: float = 3.0
@export var build_time: float = 4.0
@export var max_input_storage: int = 12
@export var max_output_storage: int = 12
@export var worker_capacity: int = 2
@export var housing_capacity: int = 0
@export var service_radius: int = 0 # Anno-style road-network influence radius in road tiles (0 = non-service)
@export var research_rate_per_min: float = 0.0 # Research packs consumed per minute by RESEARCH labs (0 = non-lab)
@export var defense_radius: float = 0.0 # Protection radius in grid tiles for DEFENSE buildings
@export var defense_power: float = 0.0 # Base automated guard power for DEFENSE buildings
@export var surveillance_radius: float = 0.0 # Early-warning reveal radius for Watchtowers

# Generic in-place upgrade (works for Tier-2 workshops and Monument chaining!).
@export var upgrade_to_id: StringName = &""
@export var upgrade_cost: Dictionary = {} # StringName -> int
@export var upgrade_required_tech_id: StringName = &""

# Monument progression fields.
@export var accepted_items: Dictionary = {} # StringName -> int
@export var tier_requirements: Array[Dictionary] = [] # Array of { StringName -> int }
@export var tier_names: PackedStringArray = PackedStringArray()
@export var is_victory_monument: bool = false
@export var visual_style: StringName = &""


func get_occupied_cells(origin: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y in range(footprint.y):
		for x in range(footprint.x):
			cells.append(origin + Vector2i(x, y))
	return cells


func accepts_input_item(item_id: StringName) -> bool:
	if category == Category.STORAGE:
		return item_id != &""
	if category == Category.MONUMENT:
		return accepted_items.has(item_id)
	return input_items.has(item_id)


func get_output_item_ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for key in output_items.keys():
		result.append(StringName(key))
	return result


func get_input_item_ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for key in input_items.keys():
		result.append(StringName(key))
	return result


func get_category_label_fr() -> String:
	match category:
		Category.EXTRACTION:
			return "Extraction"
		Category.PRODUCTION:
			return "Production"
		Category.STORAGE:
			return "Logistique / Stockage"
		Category.MONUMENT:
			return "Monument"
		Category.EXPLORATION:
			return "Exploration"
		Category.HOUSING:
			return "Habitation"
		Category.RESEARCH:
			return "Recherche"
		Category.DEFENSE:
			return "Défense"
	return ""


func requires_worker_construction() -> bool:
	return category != Category.MONUMENT and build_time > 0.0


func get_nominal_output_per_min(item_id: StringName, speed_mult: float = 1.0) -> float:
	if craft_time <= 0.0 or not output_items.has(item_id):
		return 0.0
	return (60.0 / craft_time) * speed_mult * float(int(output_items[item_id]))

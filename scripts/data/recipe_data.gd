class_name RecipeData
extends Resource

## Data-driven crafting recipe supporting alternative recipes and coproducts.
## Allows a single workshop building to switch between geographic/economic recipes.

@export var id: StringName = &""
@export var display_name: String = ""
@export var building_id: StringName = &""
@export var required_tech_id: StringName = &""
@export var input_items: Dictionary = {} # StringName -> int
@export var output_items: Dictionary = {} # StringName -> int (primary + coproducts)
@export var coproduct_items: Array[StringName] = [] # Coproducts that auto-vent/archive if full to prevent deadlock
@export var craft_time: float = 6.0


func get_input_item_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for k in input_items:
		out.append(StringName(k))
	return out


func get_output_item_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for k in output_items:
		out.append(StringName(k))
	return out

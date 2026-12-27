class_name WorldGenConfig
extends Resource

## Centralized procedural world generation configuration for Kemet.
## Adjust these parameters to tune world scale, biome richness, resource progression, and exploration radii.

@export_group("World Scale & Chunks")
@export var chunk_size: int = 16
@export var world_chunks: Vector2i = Vector2i(10, 7) # 160 x 112 tiles (17,920 tiles, -50% area)

@export_group("Exploration & Fog of War")
@export var starting_reveal_radius: float = 14.5
@export var player_reveal_radius: float = 6.5
@export var obelisk_reveal_radius: float = 24.0

@export_group("Nile River & Oases")
@export var nile_base_x: float = 13.5
@export var nile_meander_amp: float = 6.0
@export var nile_half_width_min: float = 3.0
@export var nile_half_width_max: float = 4.8
@export var secondary_branch_count: int = 2
@export var oasis_count: int = 4

@export_group("Resource Progression Distances (Tiles from Spawn)")
@export var copper_min_dist: float = 22.0
@export var tin_min_dist: float = 42.0
@export var gold_min_dist: float = 64.0
@export var richness_distance_scale: float = 0.025

@export_group("Base Deposit Tile Capacities")
@export var base_capacity_wood: int = 70
@export var base_capacity_clay: int = 140
@export var base_capacity_limestone: int = 150
@export var base_capacity_reed: int = 120
@export var base_capacity_copper: int = 170
@export var base_capacity_tin: int = 190
@export var base_capacity_gold: int = 230

@export_group("Macro Vein Counts")
@export var extra_clay_veins: int = 10
@export var extra_reed_veins: int = 10
@export var limestone_veins: int = 14
@export var copper_veins: int = 11
@export var tin_veins: int = 8
@export var gold_veins: int = 6

@export_group("Starter Area Guarantees")
@export var starter_clearing_radius: float = 7.5
@export var starter_max_water_dist: float = 18.0
@export var starter_max_resource_dist: float = 26.0


func get_map_size() -> Vector2i:
	return Vector2i(world_chunks.x * chunk_size, world_chunks.y * chunk_size)


func get_map_bounds() -> Rect2i:
	var sz := get_map_size()
	return Rect2i(0, 0, sz.x, sz.y)


func get_base_capacity(item_id: StringName) -> int:
	match item_id:
		DataRegistry.ITEM_CLAY:
			return base_capacity_clay
		&"raw_wood":
			return base_capacity_wood
		DataRegistry.ITEM_LIMESTONE:
			return base_capacity_limestone
		DataRegistry.ITEM_PAPYRUS_REED:
			return base_capacity_reed
		DataRegistry.ITEM_COPPER_ORE:
			return base_capacity_copper
		DataRegistry.ITEM_TIN_ORE:
			return base_capacity_tin
		DataRegistry.ITEM_GOLD_ORE:
			return base_capacity_gold
	return 240

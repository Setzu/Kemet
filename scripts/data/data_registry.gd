class_name DataRegistry
extends RefCounted

const IndustrialExpansionScript := preload("res://scripts/data/industrial_expansion.gd")
const TechExpansionScript := preload("res://scripts/data/tech_expansion.gd")

const ITEM_CLAY: StringName = &"clay"
const ITEM_WATER: StringName = &"water"
const ITEM_BRICK: StringName = &"brick"
const ITEM_LIMESTONE: StringName = &"limestone"
const ITEM_CUT_STONE: StringName = &"cut_stone"
const ITEM_PAPYRUS_REED: StringName = &"papyrus_reed"
const ITEM_PAPYRUS_SCROLL: StringName = &"papyrus_scroll"
const ITEM_WHEAT: StringName = &"wheat"
const ITEM_RATION: StringName = &"ration"
const ITEM_COPPER_ORE: StringName = &"copper_ore"
const ITEM_COPPER_INGOT: StringName = &"copper_ingot"
const ITEM_TIN_ORE: StringName = &"tin_ore"
const ITEM_BRONZE_INGOT: StringName = &"bronze_ingot"
const ITEM_GOLD_ORE: StringName = &"gold_ore"
const ITEM_GOLD_BAR: StringName = &"gold_bar"
const ITEM_SCIENCE_TABLET: StringName = &"science_tablet"
const ITEM_SCIENCE_MANUSCRIPT: StringName = &"science_manuscript"
const ITEM_SCIENCE_INSTRUMENT: StringName = &"science_instrument"
const ITEM_TECH_TREATISE: StringName = &"tech_treatise"
const ITEM_WOOD_SHIELD: StringName = &"wood_shield"
const ITEM_COPPER_WEAPON: StringName = &"copper_weapon"
const ITEM_BRONZE_WEAPON: StringName = &"bronze_weapon"
const ITEM_BOW_ARROWS: StringName = &"bow_arrows"

const BUILDING_CLAY_EXTRACTOR: StringName = &"clay_extractor"
const BUILDING_WATER_PUMP: StringName = &"water_pump"
const BUILDING_REED_HARVESTER: StringName = &"reed_harvester"
const BUILDING_LIMESTONE_QUARRY: StringName = &"limestone_quarry"
const BUILDING_WHEAT_FIELD: StringName = &"wheat_field"
const BUILDING_COPPER_MINE: StringName = &"copper_mine"
const BUILDING_TIN_MINE: StringName = &"tin_mine"
const BUILDING_GOLD_MINE: StringName = &"gold_mine"

const BUILDING_BRICK_WORKSHOP: StringName = &"brick_workshop"
const BUILDING_BRICK_WORKSHOP_T2: StringName = &"brick_workshop_t2"
const BUILDING_STONE_MASON: StringName = &"stone_mason"
const BUILDING_STONE_MASON_T2: StringName = &"stone_mason_t2"
const BUILDING_SCRIBE_WORKSHOP: StringName = &"scribe_workshop"
const BUILDING_SCRIBE_WORKSHOP_T2: StringName = &"scribe_workshop_t2"
const BUILDING_BAKERY: StringName = &"bakery"
const BUILDING_BAKERY_T2: StringName = &"bakery_t2"
const BUILDING_COPPER_SMELTER: StringName = &"copper_smelter"
const BUILDING_BRONZE_FOUNDRY: StringName = &"bronze_foundry"
const BUILDING_GOLD_REFINERY: StringName = &"gold_refinery"

const BUILDING_WAREHOUSE: StringName = &"warehouse"
const BUILDING_ROYAL_DEPOT: StringName = &"royal_depot"
const BUILDING_FLOOD_DIKE: StringName = &"flood_dike"
const BUILDING_IRRIGATION_CANAL: StringName = &"irrigation_canal"
const BUILDING_RIVER_PORT: StringName = &"river_port"
const BUILDING_SHIPYARD: StringName = &"shipyard"
const BUILDING_TRADING_POST: StringName = &"trading_post"
const BUILDING_HOUSE_OF_LIFE: StringName = &"house_of_life"
const BUILDING_GRAND_HOUSE_OF_LIFE: StringName = &"grand_house_of_life"
const BUILDING_TABLET_WORKSHOP: StringName = &"tablet_workshop"
const BUILDING_SCRIPTORIUM: StringName = &"scriptorium"
const BUILDING_INSTRUMENT_WORKSHOP: StringName = &"instrument_workshop"
const BUILDING_ARMORY: StringName = &"armory"
const BUILDING_GUARD_POST: StringName = &"guard_post"
const BUILDING_WATCHTOWER: StringName = &"watchtower"
const BUILDING_BARRACKS: StringName = &"barracks"
const BUILDING_FORTIFIED_WALL: StringName = &"fortified_wall"
const BUILDING_WORKER_HUT: StringName = &"worker_hut"
const BUILDING_ARTISAN_HOUSE: StringName = &"artisan_house"
const BUILDING_NOBLE_VILLA: StringName = &"noble_villa"
const BUILDING_CITY_WELL: StringName = &"city_well"
const BUILDING_BAZAAR: StringName = &"bazaar"
const BUILDING_SHRINE_MAAT: StringName = &"shrine_maat"
const BUILDING_ROYAL_GARDEN: StringName = &"royal_garden"
const BUILDING_SPHINX_STATUE: StringName = &"sphinx_statue"
const BUILDING_ROYAL_BASIN: StringName = &"royal_basin"
const BUILDING_MASTABA: StringName = &"mastaba"
const BUILDING_STEP_PYRAMID: StringName = &"step_pyramid"
const BUILDING_GREAT_PYRAMID: StringName = &"great_pyramid"
const BUILDING_SOLAR_TEMPLE: StringName = &"solar_temple"
const BUILDING_ROYAL_PALACE: StringName = &"royal_palace"
const BUILDING_GRAND_OBELISK: StringName = &"grand_obelisk"

const TECH_MASONRY: StringName = &"masonry"
const TECH_SITE_PLANNING: StringName = &"site_planning"
const TECH_LOGISTICS: StringName = &"logistics"
const TECH_FAST_ROADS: StringName = &"fast_roads"
const TECH_CONSERVATION: StringName = &"conservation"
const TECH_STEWARDSHIP: StringName = &"stewardship"
const TECH_COPPER_PROSPECTING: StringName = &"copper_prospecting"
const TECH_COPPER_TOOLS: StringName = &"copper_tools"
const TECH_GRAND_MONUMENTS_1: StringName = &"grand_monuments_1"
const TECH_BRONZE_ALLOY: StringName = &"bronze_alloy"
const TECH_CARTS: StringName = &"carts"
const TECH_ADVANCED_WORKSHOPS: StringName = &"advanced_workshops"
const TECH_ROYAL_ROADS: StringName = &"royal_roads"
const TECH_GOLDSMITHING: StringName = &"goldsmithing"
const TECH_IMPERIAL_ADMIN: StringName = &"imperial_admin"
const TECH_PHARAOH_FEASTS: StringName = &"pharaoh_feasts"
const TECH_GREAT_PYRAMID: StringName = &"great_pyramid_tech"

# Legacy tech ID alias preserved for backwards-compatible save migration.
const LEGACY_TECH_GRAND_MONUMENTS: StringName = &"grand_monuments"

const ERA_TITLES: Dictionary = {
	1: "Ère I • Argile & Limon",
	2: "Ère II • Intendance & Métallurgie",
	3: "Ère III • Bronze & Transports",
	4: "Ère IV • Âge d'Or & Prestige",
}

const ERA_SHORT_TITLES: Dictionary = {
	1: "Ère I • Argile",
	2: "Ère II • Cuivre",
	3: "Ère III • Bronze",
	4: "Ère IV • Âge d'Or",
}

const DEFAULT_ITEM_PATHS: Array[String] = [
	"res://data/items/clay.tres",
	"res://data/items/water.tres",
	"res://data/items/brick.tres",
	"res://data/items/limestone.tres",
	"res://data/items/cut_stone.tres",
	"res://data/items/papyrus_reed.tres",
	"res://data/items/papyrus_scroll.tres",
	"res://data/items/wheat.tres",
	"res://data/items/ration.tres",
	"res://data/items/copper_ore.tres",
	"res://data/items/copper_ingot.tres",
	"res://data/items/tin_ore.tres",
	"res://data/items/bronze_ingot.tres",
	"res://data/items/gold_ore.tres",
	"res://data/items/gold_bar.tres",
]

const DEFAULT_BUILDING_PATHS: Array[String] = [
	"res://data/buildings/clay_extractor.tres",
	"res://data/buildings/water_pump.tres",
	"res://data/buildings/reed_harvester.tres",
	"res://data/buildings/limestone_quarry.tres",
	"res://data/buildings/wheat_field.tres",
	"res://data/buildings/copper_mine.tres",
	"res://data/buildings/tin_mine.tres",
	"res://data/buildings/gold_mine.tres",
	"res://data/buildings/brick_workshop.tres",
	"res://data/buildings/brick_workshop_t2.tres",
	"res://data/buildings/stone_mason.tres",
	"res://data/buildings/stone_mason_t2.tres",
	"res://data/buildings/scribe_workshop.tres",
	"res://data/buildings/scribe_workshop_t2.tres",
	"res://data/buildings/bakery.tres",
	"res://data/buildings/bakery_t2.tres",
	"res://data/buildings/copper_smelter.tres",
	"res://data/buildings/bronze_foundry.tres",
	"res://data/buildings/gold_refinery.tres",
	"res://data/buildings/warehouse.tres",
	"res://data/buildings/worker_hut.tres",
	"res://data/buildings/artisan_house.tres",
	"res://data/buildings/noble_villa.tres",
	"res://data/buildings/mastaba.tres",
	"res://data/buildings/step_pyramid.tres",
	"res://data/buildings/great_pyramid.tres",
]

const DEFAULT_TECH_PATHS: Array[String] = [
	"res://data/techs/masonry.tres",
	"res://data/techs/logistics.tres",
	"res://data/techs/fast_roads.tres",
	"res://data/techs/conservation.tres",
	"res://data/techs/stewardship.tres",
	"res://data/techs/copper_prospecting.tres",
	"res://data/techs/copper_tools.tres",
	"res://data/techs/grand_monuments_1.tres",
	"res://data/techs/bronze_alloy.tres",
	"res://data/techs/carts.tres",
	"res://data/techs/advanced_workshops.tres",
	"res://data/techs/royal_roads.tres",
	"res://data/techs/goldsmithing.tres",
	"res://data/techs/imperial_admin.tres",
	"res://data/techs/pharaoh_feasts.tres",
	"res://data/techs/great_pyramid_tech.tres",
]

const DEFAULT_BALANCE_PATH: String = "res://data/balance.tres"

var balance: GameBalance = null
var items: Dictionary = {} # StringName -> ItemData
var item_order: Array[StringName] = []
var buildings: Dictionary = {} # StringName -> BuildingData
var building_order: Array[StringName] = []
var techs: Dictionary = {} # StringName -> TechData
var tech_order: Array[StringName] = []
var recipes: Dictionary = {} # StringName -> RecipeData
var recipes_by_building: Dictionary = {} # StringName -> Array[Resource]


static func load_default() -> DataRegistry:
	var registry := DataRegistry.new()
	var bal_res: GameBalance = load(DEFAULT_BALANCE_PATH)
	registry.balance = bal_res if bal_res != null else GameBalance.new()
	for path in DEFAULT_ITEM_PATHS:
		var item_res: ItemData = load(path)
		if item_res != null:
			registry.register_item(item_res)
	for path in DEFAULT_BUILDING_PATHS:
		var b_res: BuildingData = load(path)
		if b_res != null:
			registry.register_building(b_res)
	for path in DEFAULT_TECH_PATHS:
		var t_res: TechData = load(path)
		if t_res != null:
			registry.register_tech(t_res.duplicate(true))
	IndustrialExpansionScript.register_all(registry)
	TechExpansionScript.register_all(registry)
	return registry


func register_item(data: ItemData) -> void:
	items[data.id] = data
	if not item_order.has(data.id):
		item_order.append(data.id)


func register_building(data: BuildingData) -> void:
	buildings[data.id] = data
	if not building_order.has(data.id):
		building_order.append(data.id)


func register_tech(data: TechData) -> void:
	techs[data.id] = data
	if not tech_order.has(data.id):
		tech_order.append(data.id)


func register_recipe(recipe: Resource) -> void:
	var rid: StringName = recipe.id
	recipes[rid] = recipe
	var bid: StringName = recipe.building_id
	if not recipes_by_building.has(bid):
		recipes_by_building[bid] = [recipe]
	else:
		var arr: Array = recipes_by_building[bid]
		if not arr.has(recipe):
			arr.append(recipe)


func get_recipe(id: StringName) -> Resource:
	return recipes.get(id, null)


func get_recipes_for_building(building_id: StringName) -> Array:
	return recipes_by_building.get(building_id, [])


func get_item(id: StringName) -> ItemData:
	return items.get(id, null)


func get_item_display_name(id: StringName) -> String:
	var item := get_item(id)
	var fr := item.display_name if item != null else String(id)
	return Locale.item_name(id, fr)


func get_item_display_name_for_qty(id: StringName, qty: int) -> String:
	var item := get_item(id)
	if item == null:
		return String(id)
	if Locale.is_en():
		return Locale.item_name(id, item.display_name)
	return item.get_name_for_quantity(qty)


func get_building_display_name(id: StringName) -> String:
	var b := get_building(id)
	var fr := b.display_name if b != null else String(id)
	return Locale.building_name(id, fr)


func get_all_item_ids() -> Array[StringName]:
	return item_order.duplicate()


func get_global_stock_item_ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for item_id in item_order:
		var item: ItemData = items[item_id]
		if item.contributes_to_global_stock:
			result.append(item_id)
	return result


func get_building(id: StringName) -> BuildingData:
	return buildings.get(id, null)


func get_all_building_ids() -> Array[StringName]:
	return building_order.duplicate()


func get_buildable_building_ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for b_id in building_order:
		var b_data: BuildingData = buildings[b_id]
		if b_data.buildable_directly and b_data.category != BuildingData.Category.MONUMENT:
			result.append(b_id)
	return result


const SCIENCE_PRODUCERS := {
	&"science_tablet": &"tablet_workshop",
	&"science_manuscript": &"scriptorium",
	&"science_instrument": &"instrument_workshop",
	&"tech_treatise": &"academy",
}


func get_tech(id: StringName) -> TechData:
	return techs.get(id, null)


func get_all_tech_ids() -> Array[StringName]:
	return tech_order.duplicate()


func get_tech_ids_for_era(era: int) -> Array[StringName]:
	var result: Array[StringName] = []
	for tid in tech_order:
		var t: TechData = techs[tid]
		if t.era == era:
			result.append(tid)
	return result


func get_tech_display_name(id: StringName) -> String:
	var t := get_tech(id)
	return t.display_name if t != null else String(id)


func get_required_tech_for_road(road_type: StringName) -> StringName:
	for tid in tech_order:
		var t: TechData = techs[tid]
		if t.unlocks_roads.has(road_type):
			return t.id
	return &""


func get_road_build_cost(road_type: StringName) -> Dictionary:
	if road_type == WorldGrid.ROAD_PAVED:
		if balance != null and not balance.paved_road_cost.is_empty():
			return balance.paved_road_cost.duplicate()
		return {ITEM_CUT_STONE: 2}
	if road_type == WorldGrid.ROAD_ROYAL:
		if balance != null and not balance.royal_road_cost.is_empty():
			return balance.royal_road_cost.duplicate()
		return {ITEM_CUT_STONE: 2, ITEM_COPPER_INGOT: 1}
	return {}


func get_road_upgrade_cost(existing_road_type: StringName, target_road_type: StringName) -> Dictionary:
	var full_target: Dictionary = get_road_build_cost(target_road_type)
	if existing_road_type == &"" or existing_road_type == WorldGrid.ROAD_DIRT:
		return full_target
	var existing_cost: Dictionary = get_road_build_cost(existing_road_type)
	var delta: Dictionary = {}
	for item_id in full_target:
		var diff: int = int(full_target[item_id]) - int(existing_cost.get(item_id, 0))
		if diff > 0:
			delta[item_id] = diff
	return delta


func get_monument_data(monument_id: StringName = BUILDING_MASTABA) -> BuildingData:
	if buildings.has(monument_id):
		return buildings[monument_id]
	for b_id in building_order:
		var b_data: BuildingData = buildings[b_id]
		if b_data.category == BuildingData.Category.MONUMENT:
			return b_data
	return null

class_name TutorialSystem
extends RefCounted

## Interactive hands-on Tutorial Mode ("Mode Didacticiel").
## Guides new players step-by-step through Kemet's core loop in a calm, safe session:
## movement -> extraction -> production & roads -> housing -> food/morale -> research -> warehouse.

const STEPS: Array[Dictionary] = [
	{
		"id": &"move_and_camera",
		"title_fr": "1. Explorer la vallée du Nil",
		"title_en": "1. Explore the Nile Valley",
		"desc_fr": "Déplacez votre Vizir avec ZQSD / WASD (ou les flèches) et utilisez la molette pour zoomer autour du chantier du Mastaba.",
		"desc_en": "Move your Vizier with WASD / ZQSD (or arrow keys) and use the mouse wheel to zoom around the Mastaba site.",
		"hint_fr": "Déplacez-vous de quelques pas pour valider cette étape.",
		"hint_en": "Walk a few steps to complete this step.",
	},
	{
		"id": &"build_clay",
		"title_fr": "2. Extraire votre première ressource",
		"title_en": "2. Extract Your First Resource",
		"desc_fr": "Sélectionnez la Cabane d'extraction dans la barre du bas et posez-la près d'un gisement d'argile (bordure ocre près du Nil).",
		"desc_en": "Select the Clay Pit from the bottom build dock and place it near a clay deposit along the Nile.",
		"hint_fr": "Construisez 1 Cabane d'extraction.",
		"hint_en": "Build 1 Clay Pit.",
	},
	{
		"id": &"build_brick_and_road",
		"title_fr": "3. Produire des Briques & Relier la route",
		"title_en": "3. Produce Bricks & Connect Roads",
		"desc_fr": "Posez un Atelier de briques, puis tracez un Chemin de terre reliant votre Cabane d'extraction, votre Atelier et le Mastaba.",
		"desc_en": "Place a Brickyard, then lay a Dirt Road connecting your Clay Pit, Brickyard, and the Mastaba.",
		"hint_fr": "Reliez 1 Atelier de briques au réseau routier.",
		"hint_en": "Connect 1 Brickyard to the road network.",
	},
	{
		"id": &"build_housing",
		"title_fr": "4. Loger vos ouvriers",
		"title_en": "4. House Your Workers",
		"desc_fr": "Chaque atelier mobilise des ouvriers. Bâtissez une Maison d'ouvriers (+6 ouvriers) reliée à la route pour éviter toute pénurie.",
		"desc_en": "Every workshop requires workers. Build a road-connected Workers' Hut (+6 workers) to avoid workforce shortages.",
		"hint_fr": "Construisez 1 Maison d'ouvriers reliée à la route.",
		"hint_en": "Build 1 road-connected Workers' Hut.",
	},
	{
		"id": &"feed_citizens",
		"title_fr": "5. Approvisionner la cité",
		"title_en": "5. Supply Your Citizens",
		"desc_fr": "Des citoyens nourris travaillent plus vite ! Posez une Station d'eau au bord du Nil (ou un Champ de blé / une Palmeraie).",
		"desc_en": "Well-fed citizens work faster! Place a Water Station by the Nile (or a Wheat Field / Date Palm Grove).",
		"hint_fr": "Construisez 1 bâtiment d'eau ou de nourriture.",
		"hint_en": "Build 1 water or food building.",
	},
	{
		"id": &"start_research",
		"title_fr": "6. Ouvrir l'Arbre des savoirs",
		"title_en": "6. Start Your First Research",
		"desc_fr": "Bâtissez une Maison de Vie reliée à la route, puis appuyez sur R (ou le bouton Recherche) pour lancer votre première technologie.",
		"desc_en": "Build a road-connected House of Life, then press R (or click Research) to start your first technology.",
		"hint_fr": "Lancez ou terminez 1 technologie.",
		"hint_en": "Start or complete 1 technology.",
	},
	{
		"id": &"build_warehouse",
		"title_fr": "7. Centraliser dans un Entrepôt",
		"title_en": "7. Centralize with a Warehouse",
		"desc_fr": "Un Entrepôt relié à la route stocke vos surplus et redistribue automatiquement vos ressources sur toute la rive. Posez-en un !",
		"desc_en": "A road-connected Warehouse stores surpluses and distributes goods across the riverbank. Place one now!",
		"hint_fr": "Construisez 1 Entrepôt relié à la route.",
		"hint_en": "Build 1 road-connected Warehouse.",
	},
]

var active: bool = false
var completed: bool = false
var current_step_index: int = 0
var player_moved_enough: bool = false


func reset(enable_tutorial: bool = false) -> void:
	active = enable_tutorial
	completed = false
	current_step_index = 0
	player_moved_enough = false


func get_current_step() -> Dictionary:
	if not active or completed or current_step_index < 0 or current_step_index >= STEPS.size():
		return {}
	return STEPS[current_step_index]


func get_step_count() -> int:
	return STEPS.size()


func skip_current_step() -> void:
	if not active or completed:
		return
	current_step_index += 1
	if current_step_index >= STEPS.size():
		completed = true


func dismiss() -> void:
	active = false
	completed = false


func evaluate(sim: SimulationEngine) -> bool:
	if not active or completed or sim == null:
		return false
	if current_step_index < 0 or current_step_index >= STEPS.size():
		completed = true
		return false
	var sid: StringName = STEPS[current_step_index]["id"]
	if _is_step_done(sim, sid):
		current_step_index += 1
		if current_step_index >= STEPS.size():
			completed = true
		return true
	return false


func _is_step_done(sim: SimulationEngine, sid: StringName) -> bool:
	match sid:
		&"move_and_camera":
			return player_moved_enough
		&"build_clay":
			return _has_building(sim, DataRegistry.BUILDING_CLAY_EXTRACTOR, false)
		&"build_brick_and_road":
			return _has_building(sim, DataRegistry.BUILDING_BRICK_WORKSHOP, true)
		&"build_housing":
			return _has_building(sim, DataRegistry.BUILDING_WORKER_HUT, true) or _has_building(sim, DataRegistry.BUILDING_ARTISAN_HOUSE, true)
		&"feed_citizens":
			return (
				_has_building(sim, DataRegistry.BUILDING_WATER_PUMP, false)
				or _has_building(sim, DataRegistry.BUILDING_WHEAT_FIELD, false)
				or _has_building(sim, &"date_grove", false)
				or _has_building(sim, &"fishery", false)
				or _has_building(sim, DataRegistry.BUILDING_BAKERY, false)
			)
		&"start_research":
			return sim.active_research_id != &"" or sim.get_unlocked_tech_count() > 0
		&"build_warehouse":
			return _has_building(sim, DataRegistry.BUILDING_WAREHOUSE, true)
	return false


static func _has_building(sim: SimulationEngine, bid: StringName, require_road: bool) -> bool:
	for k in sim.buildings:
		var b: BuildingInstance = sim.buildings[k]
		if b.data != null and b.data.id == bid:
			if not require_road or b.road_connected:
				return true
	return false


func to_dict() -> Dictionary:
	return {
		"active": active,
		"completed": completed,
		"current_step_index": current_step_index,
		"player_moved_enough": player_moved_enough,
	}


func from_dict(d: Dictionary) -> void:
	active = bool(d.get("active", false))
	completed = bool(d.get("completed", false))
	current_step_index = clampi(int(d.get("current_step_index", 0)), 0, STEPS.size())
	player_moved_enough = bool(d.get("player_moved_enough", false))

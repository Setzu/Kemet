class_name IndustrialMilestoneSystem
extends RefCounted

## Phase 1 (Pacing & Natural Learning) — Optional Intermediate Industrial Milestones.
## Guides players naturally through the first 30 minutes without modal spam or forced chores.
## Each milestone accepts multiple valid industrial solutions and grants a modest prosperity reward.

const MILESTONE_DEFS: Array[Dictionary] = [
	{
		"id": &"first_bricks",
		"chapter": 1,
		"title_fr": "Chap. I · Automatiser les premières briques",
		"hint_fr": "Reliez une Cabane d'argile, une Pompe à eau et un Atelier de briques par une route en terre (objectif : 15 briques produites).",
		"prosperity_reward": 8.0,
	},
	{
		"id": &"workforce_growth",
		"chapter": 1,
		"title_fr": "Chap. I · Étendre la main-d'œuvre",
		"hint_fr": "Construisez une Maison d'ouvriers pour atteindre au moins 16 ouvriers disponibles.",
		"prosperity_reward": 10.0,
	},
	{
		"id": &"science_chain",
		"chapter": 1,
		"title_fr": "Chap. I · Lancer la chaîne scientifique",
		"hint_fr": "Produisez au moins 5 Tablettes de savoir et construisez une Maison de Vie (onglet Savoirs).",
		"prosperity_reward": 12.0,
	},
	{
		"id": &"first_research",
		"chapter": 1,
		"title_fr": "Chap. I · Première percée technologique",
		"hint_fr": "Débloquez votre première technologie dans l'arbre des savoirs (Maçonnerie, Logistique ou Tressage).",
		"prosperity_reward": 15.0,
	},
	{
		"id": &"first_commission",
		"chapter": 1,
		"title_fr": "Chap. I · Honorer une commande royale",
		"hint_fr": "Construisez un Comptoir royal et acceptez une commande dans l'onglet Commandes & Commerce.",
		"prosperity_reward": 18.0,
	},
	{
		"id": &"mastaba_foundations",
		"chapter": 1,
		"title_fr": "Chap. I · Fonder le Mastaba royal",
		"hint_fr": "Reliez le Mastaba à un atelier de briques ou à un entrepôt approvisionné.",
		"prosperity_reward": 25.0,
	},
	{
		"id": &"citizen_prosperity",
		"chapter": 2,
		"title_fr": "Chap. II · Épanouir la cité",
		"hint_fr": "Approvisionnez vos entrepôts (Dattes, Poisson ou Pain) et érigez un Puits urbain ou un Bazar du Nil pour atteindre 45 % de moral.",
		"prosperity_reward": 25.0,
	},
	{
		"id": &"copper_age",
		"chapter": 2,
		"title_fr": "Chap. II · L'Âge du Cuivre",
		"hint_fr": "Explorez la Rive Est pour extraire du minerai de cuivre et fondez 10 lingots de cuivre.",
		"prosperity_reward": 30.0,
	},
	{
		"id": &"nile_crossing",
		"chapter": 3,
		"title_fr": "Chap. III · La Traversée du Nil",
		"hint_fr": "Construisez un Port fluvial, traversez le Nil (touche E ou bouton du port) et fondez un premier bâtiment sur la Rive Ouest.",
		"prosperity_reward": 35.0,
	},
	{
		"id": &"bronze_age",
		"chapter": 4,
		"title_fr": "Chap. IV · L'Étain & le Bronze",
		"hint_fr": "Exploitez l'étain de la Rive Ouest, rapatriez-le par bateau et forgez 10 lingots de bronze.",
		"prosperity_reward": 40.0,
	},
	{
		"id": &"step_pyramid_rise",
		"chapter": 4,
		"title_fr": "Chap. IV · La Pyramide à degrés",
		"hint_fr": "Achevez le Mastaba puis fondez la Pyramide à degrés sur le plateau désertique.",
		"prosperity_reward": 50.0,
	},
	{
		"id": &"golden_age",
		"chapter": 5,
		"title_fr": "Chap. V · L'Or de la Rive Ouest",
		"hint_fr": "Prospectez les gisements d'or sur la Rive Ouest et raffinez 5 lingots d'or.",
		"prosperity_reward": 60.0,
	},
	{
		"id": &"great_pyramid_legacy",
		"chapter": 5,
		"title_fr": "Chap. V · La Grande Pyramide",
		"hint_fr": "Érigez et achevez la Grande Pyramide pour inscrire votre règne dans l'éternité.",
		"prosperity_reward": 100.0,
	},
]

var completed: Dictionary = {} # StringName -> bool
var _eval_accum: float = 0.0
var _pending_alerts: Array[Dictionary] = []


func reset() -> void:
	completed.clear()
	_eval_accum = 0.0
	_pending_alerts.clear()


func pop_alerts() -> Array[Dictionary]:
	if _pending_alerts.is_empty():
		return [] as Array[Dictionary]
	var out := _pending_alerts.duplicate()
	_pending_alerts.clear()
	return out


func tick(sim: SimulationEngine, dt: float) -> void:
	if sim == null or dt <= 0.0:
		return
	_eval_accum += dt
	if _eval_accum < 2.0:
		return
	_eval_accum = 0.0

	var any_new := false
	for m in MILESTONE_DEFS:
		var mid: StringName = m["id"]
		if bool(completed.get(mid, false)):
			continue
		if _is_milestone_met(sim, mid):
			completed[mid] = true
			any_new = true
			var rew := float(m.get("prosperity_reward", 10.0))
			sim.prosperity.trade_prosperity_bonus += rew
			_pending_alerts.append({
				"kind": &"milestone",
				"message_fr": "Jalon industriel atteint : %s (+%.0f prospérité)." % [str(m["title_fr"]), rew],
				"world_pos": Vector2.ZERO,
			})
	if any_new:
		sim.economy_changed.emit()


func get_next_milestone(sim: SimulationEngine) -> Dictionary:
	for m in MILESTONE_DEFS:
		var mid: StringName = m["id"]
		if not bool(completed.get(mid, false)):
			var prog := get_milestone_progress(sim, mid)
			return {
				"id": mid,
				"title_fr": str(m["title_fr"]),
				"hint_fr": str(m["hint_fr"]),
				"progress_text": prog,
				"done_count": completed.size(),
				"total_count": MILESTONE_DEFS.size(),
			}
	return {}


func get_milestone_progress(sim: SimulationEngine, mid: StringName) -> String:
	if sim == null:
		return ""
	match mid:
		&"first_bricks":
			return "%d / 15 briques" % mini(15, int(sim.lifetime_produced.get(DataRegistry.ITEM_BRICK, 0)))
		&"workforce_growth":
			return "%d / 16 ouvriers" % mini(16, sim.get_total_population())
		&"science_chain":
			return "%d / 5 tablettes" % mini(5, int(sim.lifetime_produced.get(DataRegistry.ITEM_SCIENCE_TABLET, 0)))
		&"first_research":
			return "%d / 1 technologie" % mini(1, sim.unlocked_techs.size())
		&"first_commission":
			return "%d / 1 commande" % mini(1, sim.commissions.total_completed if sim.commissions != null else 0)
		&"mastaba_foundations":
			var mon := sim.get_monument_building()
			var del := mon.get_delivered_count(DataRegistry.ITEM_BRICK) if mon != null else 0
			var required := int(sim.registry.get_building(&"mastaba").tier_requirements[0][&"brick"])
			return "%d / %d briques" % [mini(required, del), required]
		&"citizen_prosperity":
			var sat_pct := int(round(sim.citizen_needs.overall_satisfaction * 100.0)) if sim.citizen_needs != null else 0
			return "Moral %d %% / 45 %%" % mini(100, sat_pct)
		&"copper_age":
			return "%d / 10 lingots de cuivre" % mini(10, int(sim.lifetime_produced.get(DataRegistry.ITEM_COPPER_INGOT, 0)))
		&"nile_crossing":
			var west_b := _count_west_bank_buildings(sim)
			return "%d / 1 avant-poste Rive Ouest" % mini(1, west_b)
		&"bronze_age":
			return "%d / 10 lingots de bronze" % mini(10, int(sim.lifetime_produced.get(DataRegistry.ITEM_BRONZE_INGOT, 0)))
		&"step_pyramid_rise":
			var has_sp := sim.get_building_count(DataRegistry.BUILDING_STEP_PYRAMID) > 0 or sim.get_building_count(DataRegistry.BUILDING_GREAT_PYRAMID) > 0
			return "1 / 1 Pyramide à degrés" if has_sp else "0 / 1 Pyramide à degrés"
		&"golden_age":
			return "%d / 5 lingots d'or" % mini(5, int(sim.lifetime_produced.get(DataRegistry.ITEM_GOLD_BAR, 0)))
		&"great_pyramid_legacy":
			return "Achevée !" if sim.victory_achieved_flag else "En cours"
	return ""


static func _count_west_bank_buildings(sim: SimulationEngine) -> int:
	if sim == null:
		return 0
	var cnt := 0
	for bid in sim.buildings:
		var b: BuildingInstance = sim.buildings[bid]
		if not b.is_under_construction and sim.get_bank_for_cell(b.origin) == 1:
			cnt += 1
	return cnt


func _is_milestone_met(sim: SimulationEngine, mid: StringName) -> bool:
	match mid:
		&"first_bricks":
			return int(sim.lifetime_produced.get(DataRegistry.ITEM_BRICK, 0)) >= 15
		&"workforce_growth":
			return sim.get_total_population() >= 16
		&"science_chain":
			if int(sim.lifetime_produced.get(DataRegistry.ITEM_SCIENCE_TABLET, 0)) < 5:
				return false
			for bid in sim.buildings:
				var b: BuildingInstance = sim.buildings[bid]
				if b.data.category == BuildingData.Category.RESEARCH and not b.is_under_construction:
					return true
			return false
		&"first_research":
			return sim.unlocked_techs.size() >= 1
		&"first_commission":
			return sim.commissions != null and sim.commissions.total_completed >= 1
		&"mastaba_foundations":
			var mon := sim.get_monument_building()
			return (mon != null and mon.tier >= 1) or sim.persisted_monument_tier >= 1
		&"citizen_prosperity":
			var has_srv := (
				sim.get_building_count(DataRegistry.BUILDING_CITY_WELL) > 0
				or sim.get_building_count(DataRegistry.BUILDING_BAZAAR) > 0
				or sim.get_building_count(DataRegistry.BUILDING_SHRINE_MAAT) > 0
			)
			return has_srv and sim.citizen_needs != null and sim.citizen_needs.overall_satisfaction >= 0.45
		&"copper_age":
			return int(sim.lifetime_produced.get(DataRegistry.ITEM_COPPER_INGOT, 0)) >= 10
		&"nile_crossing":
			return _count_west_bank_buildings(sim) >= 1
		&"bronze_age":
			return int(sim.lifetime_produced.get(DataRegistry.ITEM_BRONZE_INGOT, 0)) >= 10
		&"step_pyramid_rise":
			return sim.get_building_count(DataRegistry.BUILDING_STEP_PYRAMID) > 0 or sim.get_building_count(DataRegistry.BUILDING_GREAT_PYRAMID) > 0
		&"golden_age":
			return int(sim.lifetime_produced.get(DataRegistry.ITEM_GOLD_BAR, 0)) >= 5
		&"great_pyramid_legacy":
			return sim.victory_achieved_flag
	return false


func to_dict() -> Dictionary:
	var arr: Array = []
	for k in completed:
		if bool(completed[k]):
			arr.append(String(k))
	return {"completed": arr}


func from_dict(d: Dictionary) -> void:
	reset()
	for s in d.get("completed", []):
		completed[StringName(str(s))] = true

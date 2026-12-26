class_name IndustrialMilestoneSystem
extends RefCounted

## Phase 1 (Pacing & Natural Learning) — Optional Intermediate Industrial Milestones.
## Guides players naturally through the first 30 minutes without modal spam or forced chores.
## Each milestone accepts multiple valid industrial solutions and grants a modest prosperity reward.

const MILESTONE_DEFS: Array[Dictionary] = [
	{
		"id": &"first_bricks",
		"title_fr": "Automatiser les premières briques",
		"hint_fr": "Reliez une Cabane d'argile, une Pompe à eau et un Atelier de briques par une route en terre (objectif : 15 briques produites).",
		"prosperity_reward": 8.0,
	},
	{
		"id": &"workforce_growth",
		"title_fr": "Étendre la main-d'œuvre",
		"hint_fr": "Construisez une Hutte d'ouvriers pour atteindre au moins 16 ouvriers disponibles.",
		"prosperity_reward": 10.0,
	},
	{
		"id": &"science_chain",
		"title_fr": "Lancer la chaîne scientifique",
		"hint_fr": "Produisez au moins 5 Tablettes de savoir et construisez une Maison de Vie (onglet Savoirs).",
		"prosperity_reward": 12.0,
	},
	{
		"id": &"first_research",
		"title_fr": "Première percée technologique",
		"hint_fr": "Débloquez votre première technologie dans l'arbre des savoirs (Maçonnerie, Logistique ou Tressage).",
		"prosperity_reward": 15.0,
	},
	{
		"id": &"first_commission",
		"title_fr": "Honorer une commande royale",
		"hint_fr": "Construisez un Comptoir royal et acceptez une commande dans l'onglet Commandes & Commerce.",
		"prosperity_reward": 18.0,
	},
	{
		"id": &"mastaba_foundations",
		"title_fr": "Achever les fondations du Mastaba",
		"hint_fr": "Livrez 60 briques au Mastaba pour franchir son premier palier monumental.",
		"prosperity_reward": 25.0,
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
			return "%d / 60 briques" % mini(60, del)
	return ""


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
			return mon != null and mon.tier >= 1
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

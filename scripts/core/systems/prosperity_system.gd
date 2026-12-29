class_name ProsperitySystem
extends RefCounted

## Phase 2 — Kingdom Prosperity & Attractiveness System.
## Computes a smooth, non-exploitable prosperity index from real industrial development
## (population, buildings & tiers, production volume, precious stocks, monuments, territory, trade)
## and derives Kingdom Stage + external Threat/Attractiveness level (analogous to Factorio's pollution).

enum Stage {
	SMALL_VILLAGE = 0,
	PROSPEROUS_COLONY = 1,
	INDUSTRIAL_CENTER = 2,
	GREAT_CITY = 3,
	IMPERIAL_CAPITAL = 4,
}

const STAGE_THRESHOLDS: Array[float] = [0.0, 100.0, 300.0, 700.0, 1500.0]

const STAGE_NAMES_FR: Dictionary = {
	Stage.SMALL_VILLAGE: "Petit village",
	Stage.PROSPEROUS_COLONY: "Colonie prospère",
	Stage.INDUSTRIAL_CENTER: "Centre industriel",
	Stage.GREAT_CITY: "Grande cité",
	Stage.IMPERIAL_CAPITAL: "Capitale impériale",
}

const STAGE_THREAT_DESC_FR: Dictionary = {
	Stage.SMALL_VILLAGE: "Environnement paisible — aucune convoitise extérieure.",
	Stage.PROSPEROUS_COLONY: "Premiers éclaireurs isolés repérés aux confins du désert.",
	Stage.INDUSTRIAL_CENTER: "Risques accrus sur les routes commerciales éloignées.",
	Stage.GREAT_CITY: "Groupes de pillards organisés attirés par vos convois.",
	Stage.IMPERIAL_CAPITAL: "Convoitise majeure — défense structurée indispensable.",
}

const UPDATE_INTERVAL_SEC: float = 1.0
const SMOOTHING_ALPHA: float = 0.12

var prosperity_score: float = 0.0
var raw_target_score: float = 0.0
var threat_level: float = 0.0 # 0.0 .. 100.0
var peaceful_mode: bool = false
var threat_prosperity_threshold: float = 280.0
var trade_prosperity_bonus: float = 0.0 # Hook for Phase 8 external trade

var factors: Dictionary = {
	"population": 0.0,
	"infrastructure": 0.0,
	"production": 0.0,
	"precious_wealth": 0.0,
	"monuments": 0.0,
	"territory": 0.0,
	"trade": 0.0,
}

var _update_accum: float = 0.0


func reset() -> void:
	prosperity_score = 0.0
	raw_target_score = 0.0
	threat_level = 0.0
	trade_prosperity_bonus = 0.0
	_update_accum = 0.0
	for k in factors:
		factors[k] = 0.0


func tick(step_dt: float, sim: SimulationEngine) -> void:
	_update_accum += step_dt
	if _update_accum < UPDATE_INTERVAL_SEC:
		return
	_update_accum = 0.0
	recompute(sim, false)


func recompute(sim: SimulationEngine, instant: bool = false) -> void:
	if sim == null:
		return

	# 1. Population factor
	var pop := float(sim.get_total_population())
	var f_pop := pop * 2.5

	# 2. Infrastructure factor (completed buildings weighted by tier)
	var f_infra := 0.0
	for b_id in sim.buildings:
		var b: BuildingInstance = sim.buildings[b_id]
		if b.is_under_construction:
			continue
		if b.data.category == BuildingData.Category.MONUMENT:
			f_infra += 15.0
		elif b.data.id == DataRegistry.BUILDING_ROYAL_GARDEN:
			f_infra += 6.0
		elif b.data.id == DataRegistry.BUILDING_SPHINX_STATUE:
			f_infra += 10.0
		elif b.data.id == DataRegistry.BUILDING_ROYAL_BASIN:
			f_infra += 12.0
		elif b.data.category == BuildingData.Category.RESEARCH:
			f_infra += 14.0 if b.data.building_tier <= 1 else 26.0
		elif b.data.building_tier >= 2:
			f_infra += 10.0
		else:
			f_infra += 4.0

	# 3. Smoothed industrial production volume (items/min across active producers)
	var total_prod_pm := 0.0
	for b_id in sim.buildings:
		var b: BuildingInstance = sim.buildings[b_id]
		if not b.is_under_construction and not b.data.output_items.is_empty():
			total_prod_pm += b.get_throughput_per_minute(sim.sim_time)
	var f_prod := minf(600.0, total_prod_pm * 1.2)

	# 4. Precious goods wealth (soft-capped to prevent spike exploits)
	var precious_pts := (
		float(sim.get_global_stock(DataRegistry.ITEM_COPPER_INGOT)) * 0.4
		+ float(sim.get_global_stock(DataRegistry.ITEM_BRONZE_INGOT)) * 0.9
		+ float(sim.get_global_stock(DataRegistry.ITEM_GOLD_BAR)) * 2.5
		+ float(sim.get_global_stock(&"precious_goods")) * 4.0
		+ float(sim.get_global_stock(DataRegistry.ITEM_TECH_TREATISE)) * 2.0
	)
	var f_wealth := minf(350.0, precious_pts)

	# 5. Monumental achievements
	var mon_tiers := sim.persisted_monument_tier
	var mon_b := sim.get_monument_building()
	if mon_b != null:
		mon_tiers = maxi(mon_tiers, mon_b.tier)
	var f_monuments := float(mon_tiers) * 90.0 + (180.0 if sim.victory_achieved_flag else 0.0)

	# 6. Explored & exploited territory
	var exp_ratio := sim.sector_manager.get_explored_ratio() if sim.sector_manager != null else 0.0
	var f_territory := exp_ratio * 280.0

	# 7. External trade activity (Phase 8 hook)
	var f_trade := maxf(0.0, trade_prosperity_bonus)

	factors["population"] = f_pop
	factors["infrastructure"] = f_infra
	factors["production"] = f_prod
	factors["precious_wealth"] = f_wealth
	factors["monuments"] = f_monuments
	factors["territory"] = f_territory
	factors["trade"] = f_trade

	raw_target_score = f_pop + f_infra + f_prod + f_wealth + f_monuments + f_territory + f_trade
	if instant or prosperity_score <= 0.001:
		prosperity_score = raw_target_score
	else:
		prosperity_score = lerpf(prosperity_score, raw_target_score, SMOOTHING_ALPHA)

	if peaceful_mode:
		threat_level = 0.0
	else:
		# Peaceful below threat_prosperity_threshold (150 Standard / 110 Hard); scales smoothly to 100% around +1500!
		if prosperity_score < threat_prosperity_threshold:
			threat_level = 0.0
		else:
			threat_level = clampf(((prosperity_score - threat_prosperity_threshold) / 1500.0) * 100.0, 0.0, 100.0)


func get_stage() -> int:
	var st := Stage.SMALL_VILLAGE
	for i in range(STAGE_THRESHOLDS.size()):
		if prosperity_score >= STAGE_THRESHOLDS[i]:
			st = i
	return st


func get_stage_name_fr() -> String:
	return str(STAGE_NAMES_FR.get(get_stage(), "Petit village"))


func get_threat_description_fr() -> String:
	if peaceful_mode:
		return "Mode paisible actif — aucune menace hostile."
	return str(STAGE_THREAT_DESC_FR.get(get_stage(), ""))


func get_next_stage_threshold() -> float:
	var st := get_stage()
	if st + 1 < STAGE_THRESHOLDS.size():
		return STAGE_THRESHOLDS[st + 1]
	return STAGE_THRESHOLDS[STAGE_THRESHOLDS.size() - 1]


func get_snapshot() -> Dictionary:
	var st := get_stage()
	return {
		"score": prosperity_score,
		"raw_target": raw_target_score,
		"stage": st,
		"stage_name_fr": get_stage_name_fr(),
		"next_threshold": get_next_stage_threshold(),
		"threat_level": threat_level,
		"threat_desc_fr": get_threat_description_fr(),
		"peaceful_mode": peaceful_mode,
		"factors": factors.duplicate(),
	}


func to_dict() -> Dictionary:
	return {
		"prosperity_score": prosperity_score,
		"peaceful_mode": peaceful_mode,
		"trade_prosperity_bonus": trade_prosperity_bonus,
	}


func from_dict(d: Dictionary) -> void:
	prosperity_score = float(d.get("prosperity_score", 0.0))
	peaceful_mode = bool(d.get("peaceful_mode", false))
	trade_prosperity_bonus = float(d.get("trade_prosperity_bonus", 0.0))

class_name AchievementSystem
extends RefCounted

## Prestigious, hard-earned Pharaonic Achievements ("Hauts Faits").
## Every achievement requires a genuine strategic accomplishment (speedrun, Hard mode,
## dual-bank empire, 90% morale metropolis, full fleet, bandit eradication, etc.).
## Persisted both per-save and globally in user://kemet_achievements.json.

const GLOBAL_SAVE_PATH: String = "user://kemet_achievements.json"

const ACHIEVEMENT_DEFS: Array[Dictionary] = [
	{
		"id": &"architecte_eclair",
		"title_fr": "Architecte Éclair",
		"desc_fr": "Achever la Grande Pyramide en moins de 120 minutes de jeu.",
	},
	{
		"id": &"pharaon_implacable",
		"title_fr": "Règne d'Airain",
		"desc_fr": "Achever la Grande Pyramide en Mode Difficile.",
	},
	{
		"id": &"seigneur_deux_rives",
		"title_fr": "Seigneur des Deux Rives",
		"desc_fr": "Bâtir au moins 12 édifices opérationnels sur la Rive Ouest et transporter 500 cargaisons par bateaux.",
	},
	{
		"id": &"cite_radieuse",
		"title_fr": "Cité Radieuse de Maât",
		"desc_fr": "Atteindre au moins 180 citoyens avec un moral global ≥ 90 % sans aucune pénurie essentielle.",
	},
	{
		"id": &"cour_des_nobles",
		"title_fr": "Cour des Nobles",
		"desc_fr": "Maintenir au moins 5 Demeures de Nobles actives et reliées au réseau.",
	},
	{
		"id": &"amiral_du_nil",
		"title_fr": "Amiral du Nil",
		"desc_fr": "Accomplir 6 expéditions maritimes étrangères et opérer simultanément 4 navires sur le Nil.",
	},
	{
		"id": &"bouclier_de_kemet",
		"title_fr": "Bouclier de Kemet",
		"desc_fr": "Repousser 10 raids de pillards et neutraliser tous les camps de bandits de la carte (hors Mode Paisible).",
	},
	{
		"id": &"grand_savant",
		"title_fr": "Grand Scribe d'Alexandrie",
		"desc_fr": "Débloquer au moins 30 technologies dans l'arbre des savoirs.",
	},
	{
		"id": &"merveilles_eternelles",
		"title_fr": "Maître de la Nécropole",
		"desc_fr": "Achever la Grande Pyramide ainsi qu'au moins une Merveille régionale (Obélisque, Temple de Rê ou Palais royal).",
	},
	{
		"id": &"age_d_or_absolu",
		"title_fr": "Apogée de Kemet",
		"desc_fr": "Atteindre 2 000 points de Prospérité et 25 000 ressources produites au total.",
	},
]

var unlocked: Dictionary = {} # StringName -> float (sim_time when unlocked, or 1.0 if loaded globally)
var _eval_accum: float = 0.0
var _global_loaded: bool = false


func reset(load_global: bool = true) -> void:
	unlocked.clear()
	_eval_accum = 0.0
	if load_global:
		_load_global()


func tick(sim: SimulationEngine, dt: float) -> void:
	if sim == null or dt <= 0.0:
		return
	_eval_accum += dt
	if _eval_accum < 2.5:
		return
	_eval_accum = 0.0
	evaluate(sim)


func evaluate(sim: SimulationEngine) -> Array[Dictionary]:
	var newly_unlocked: Array[Dictionary] = []
	if sim == null:
		return newly_unlocked
	for def in ACHIEVEMENT_DEFS:
		var aid: StringName = def["id"]
		if unlocked.has(aid):
			continue
		if _check_condition(sim, aid):
			unlocked[aid] = maxf(1.0, sim.sim_time)
			newly_unlocked.append(def)
			sim.achievement_unlocked.emit(aid, str(def["title_fr"]), str(def["desc_fr"]))
			if sim.notifications != null:
				sim.notifications.push(
					StringName("ach_" + String(aid)),
					"Haut Fait débloqué : %s !" % str(def["title_fr"]),
					NotificationManager.Severity.INFO,
					Vector2.ZERO,
					sim.sim_time
				)
	if not newly_unlocked.is_empty():
		_save_global()
		sim.economy_changed.emit()
	return newly_unlocked


func get_unlocked_count() -> int:
	return unlocked.size()


func get_total_count() -> int:
	return ACHIEVEMENT_DEFS.size()


func is_unlocked(aid: StringName) -> bool:
	return unlocked.has(aid)


func get_progress_text(sim: SimulationEngine, aid: StringName) -> String:
	if is_unlocked(aid):
		return Locale.t("Accompli")
	if sim == null:
		return ""
	match aid:
		&"architecte_eclair":
			var mins := int(floor(sim.sim_time / 60.0))
			return ("%d / 120 min elapsed" if Locale.is_en() else "%d / 120 min écoulées") % mins
		&"pharaon_implacable":
			return "Mode Difficile requis" if (sim.game_mode == null or sim.game_mode.preset_id != GameModeConfig.PRESET_HARD) else "Grande Pyramide en cours"
		&"seigneur_deux_rives":
			var wb := _count_west_buildings(sim)
			var shipped := sim.river_logistics.total_cargo_shipped if sim.river_logistics != null else 0
			return "%d/12 édifices Ouest • %d/500 fret fluvial" % [mini(12, wb), mini(500, shipped)]
		&"cite_radieuse":
			var pop := sim.get_total_population()
			var sat := int(round(sim.citizen_needs.overall_satisfaction * 100.0)) if sim.citizen_needs != null else 0
			return "%d/180 cit. • %d %%/90 %% moral" % [mini(180, pop), sat]
		&"cour_des_nobles":
			var nv := sim.citizen_needs.noble_villa_count if sim.citizen_needs != null else 0
			return "%d / 5 Demeures de Nobles" % mini(5, nv)
		&"amiral_du_nil":
			var ex := sim.river_logistics.total_expeditions_completed if sim.river_logistics != null else 0
			var bt := sim.river_logistics.boats.size() if sim.river_logistics != null else 0
			return "%d/6 expéditions • %d/4 navires" % [mini(6, ex), mini(4, bt)]
		&"bouclier_de_kemet":
			if sim.prosperity != null and sim.prosperity.peaceful_mode:
				return "Indisponible en Mode Paisible"
			var rep := sim.threats.total_raids_repelled if sim.threats != null else 0
			var rem := _count_active_camps(sim)
			return "%d/10 raids repoussés • %d camp(s) restant(s)" % [mini(10, rep), rem]
		&"grand_savant":
			return "%d / 30 technologies" % mini(30, sim.get_unlocked_tech_count())
		&"merveilles_eternelles":
			var has_reg := _has_completed_regional_wonder(sim)
			return "Pyramide : %s • Merveille rég. : %s" % ["Oui" if sim.victory_achieved_flag else "Non", "Oui" if has_reg else "Non"]
		&"age_d_or_absolu":
			var p := int(round(sim.prosperity.prosperity_score)) if sim.prosperity != null else 0
			var tot := _total_lifetime_produced(sim)
			return "%d/2000 Prosp. • %d/25000 prod." % [mini(2000, p), mini(25000, tot)]
	return ""


func _check_condition(sim: SimulationEngine, aid: StringName) -> bool:
	match aid:
		&"architecte_eclair":
			return sim.victory_achieved_flag and sim.sim_time <= 7200.0
		&"pharaon_implacable":
			return sim.victory_achieved_flag and sim.game_mode != null and sim.game_mode.preset_id == GameModeConfig.PRESET_HARD
		&"seigneur_deux_rives":
			return _count_west_buildings(sim) >= 12 and sim.river_logistics != null and sim.river_logistics.total_cargo_shipped >= 500
		&"cite_radieuse":
			return sim.get_total_population() >= 180 and sim.citizen_needs != null and sim.citizen_needs.overall_satisfaction >= 0.90 and sim.citizen_needs.productivity_penalty <= 0.001
		&"cour_des_nobles":
			return sim.citizen_needs != null and sim.citizen_needs.noble_villa_count >= 5
		&"amiral_du_nil":
			return sim.river_logistics != null and sim.river_logistics.total_expeditions_completed >= 6 and sim.river_logistics.boats.size() >= 4
		&"bouclier_de_kemet":
			if sim.prosperity != null and sim.prosperity.peaceful_mode:
				return false
			if sim.threats == null or sim.threats.bandit_camps.is_empty():
				return false
			return sim.threats.total_raids_repelled >= 10 and _count_active_camps(sim) == 0
		&"grand_savant":
			return sim.get_unlocked_tech_count() >= 30
		&"merveilles_eternelles":
			return sim.victory_achieved_flag and _has_completed_regional_wonder(sim)
		&"age_d_or_absolu":
			return sim.prosperity != null and sim.prosperity.prosperity_score >= 2000.0 and _total_lifetime_produced(sim) >= 25000
	return false


static func _count_west_buildings(sim: SimulationEngine) -> int:
	var cnt := 0
	for bid in sim.buildings:
		var b: BuildingInstance = sim.buildings[bid]
		if not b.is_under_construction and sim.get_bank_for_cell(b.origin) == 1:
			cnt += 1
	return cnt


static func _count_active_camps(sim: SimulationEngine) -> int:
	if sim.threats == null:
		return 0
	var cnt := 0
	for cid in sim.threats.bandit_camps:
		if not bool(sim.threats.bandit_camps[cid].get("neutralized", false)):
			cnt += 1
	return cnt


static func _has_completed_regional_wonder(sim: SimulationEngine) -> bool:
	for bid in sim.buildings:
		var b: BuildingInstance = sim.buildings[bid]
		if b.data.id in [&"grand_obelisk", &"solar_temple", &"royal_palace"] and not b.is_under_construction and b.is_monument_complete():
			return true
	return false


static func _total_lifetime_produced(sim: SimulationEngine) -> int:
	var tot := 0
	for v in sim.lifetime_produced.values():
		tot += int(v)
	return tot


func _load_global() -> void:
	if _global_loaded or DisplayServer.get_name() == "headless":
		return
	_global_loaded = true
	if not FileAccess.file_exists(GLOBAL_SAVE_PATH):
		return
	var f := FileAccess.open(GLOBAL_SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) == TYPE_DICTIONARY:
		var u: Dictionary = (parsed as Dictionary).get("unlocked", {})
		for k in u:
			unlocked[StringName(str(k))] = float(u[k])


func _save_global() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var f := FileAccess.open(GLOBAL_SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(to_dict()))


func to_dict() -> Dictionary:
	var u_d: Dictionary = {}
	for k in unlocked:
		u_d[String(k)] = snappedf(float(unlocked[k]), 0.1)
	return {"unlocked": u_d}


func from_dict(d: Dictionary) -> void:
	reset(true)
	var u_d: Dictionary = d.get("unlocked", {})
	for k in u_d:
		unlocked[StringName(str(k))] = float(u_d[k])

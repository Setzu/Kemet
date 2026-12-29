class_name PharaohEdictSystem
extends RefCounted

## Periodic Royal Edicts & Decisions (Anno-style 2-choice narrative dilemmas).
## Non-intrusive, tied to environment.events_enabled, persisted in SaveManager.

const EDICT_INTERVAL_SEC: float = 360.0
const FIRST_EDICT_MIN_SIM_TIME: float = 240.0

const EDICT_DEFS: Array[Dictionary] = [
	{
		"id": &"nubian_caravan",
		"title_fr": "Caravane nubienne en détresse",
		"body_fr": "Une caravane marchande venue du sud demande l'hospitalité de vos greniers après une tempête.",
		"opt_a_label": "Accueillir (+25 Prospérité, +12 % vitesse 2 min)",
		"opt_a_prosperity": 25.0,
		"opt_a_speed_bonus": 0.12,
		"opt_a_speed_dur": 120.0,
		"opt_a_items": {},
		"opt_b_label": "Taxer le passage (+16 Bois, +10 Calcaire)",
		"opt_b_prosperity": 0.0,
		"opt_b_speed_bonus": 0.0,
		"opt_b_speed_dur": 0.0,
		"opt_b_items": {&"raw_wood": 16, &"limestone": 10},
	},
	{
		"id": &"maat_offering",
		"title_fr": "Offrande aux prêtres de Maât",
		"body_fr": "Les prêtres proposent de bénir vos chantiers ou de partager leurs tablettes d'archives.",
		"opt_a_label": "Bénédiction royale (+30 Prospérité, +10 % vitesse 2 min)",
		"opt_a_prosperity": 30.0,
		"opt_a_speed_bonus": 0.10,
		"opt_a_speed_dur": 120.0,
		"opt_a_items": {},
		"opt_b_label": "Ouvrir les archives (+12 Tablettes de savoir)",
		"opt_b_prosperity": 5.0,
		"opt_b_speed_bonus": 0.0,
		"opt_b_speed_dur": 0.0,
		"opt_b_items": {&"science_tablet": 12},
	},
	{
		"id": &"nile_festival",
		"title_fr": "Fête de la Crue du Nil",
		"body_fr": "Les eaux fertilisent la vallée. Vos sujets attendent votre décret pour célébrer la saison.",
		"opt_a_label": "Proclamer la fête (+35 Prospérité, +15 % vitesse 2 min)",
		"opt_a_prosperity": 35.0,
		"opt_a_speed_bonus": 0.15,
		"opt_a_speed_dur": 120.0,
		"opt_a_items": {},
		"opt_b_label": "Récolte impériale (+20 Blé, +15 Dattes)",
		"opt_b_prosperity": 5.0,
		"opt_b_speed_bonus": 0.0,
		"opt_b_speed_dur": 0.0,
		"opt_b_items": {&"wheat": 20, &"dates": 15},
	},
	{
		"id": &"thebes_architects",
		"title_fr": "Maîtres-bâtisseurs de Thèbes",
		"body_fr": "Une guilde de tailleurs de pierre itinérants propose ses services à la couronne.",
		"opt_a_label": "Livrer sur les chantiers (+18 Blocs taillés, +20 Briques)",
		"opt_a_prosperity": 5.0,
		"opt_a_speed_bonus": 0.0,
		"opt_a_speed_dur": 0.0,
		"opt_a_items": {&"cut_stone": 18, &"brick": 20},
		"opt_b_label": "Échange savant (+20 Prospérité, +10 Rouleaux)",
		"opt_b_prosperity": 20.0,
		"opt_b_speed_bonus": 0.0,
		"opt_b_speed_dur": 0.0,
		"opt_b_items": {&"papyrus_scroll": 10},
	},
	{
		"id": &"phoenician_traders",
		"title_fr": "Marchands phéniciens sur le Nil",
		"body_fr": "Des navires chargés de bois de cèdre et de minerais accostent près de vos rives.",
		"opt_a_label": "Acquérir du cèdre (+18 Planches, +8 Cordages)",
		"opt_a_prosperity": 5.0,
		"opt_a_speed_bonus": 0.0,
		"opt_a_speed_dur": 0.0,
		"opt_a_items": {&"planks": 18, &"rope": 8},
		"opt_b_label": "Négocier des métaux (+12 Minerai cuivre, +15 Prospérité)",
		"opt_b_prosperity": 15.0,
		"opt_b_speed_bonus": 0.0,
		"opt_b_speed_dur": 0.0,
		"opt_b_items": {&"copper_ore": 12},
	},
]

var pending_edict: Dictionary = {}
var cooldown_timer: float = EDICT_INTERVAL_SEC
var active_buff_timer: float = 0.0
var active_speed_bonus: float = 0.0
var total_resolved: int = 0
var _next_idx: int = 0


func reset() -> void:
	pending_edict = {}
	cooldown_timer = EDICT_INTERVAL_SEC
	active_buff_timer = 0.0
	active_speed_bonus = 0.0
	total_resolved = 0
	_next_idx = 0


func tick(sim: SimulationEngine, dt: float) -> void:
	if sim == null or dt <= 0.0:
		return
	if active_buff_timer > 0.0:
		active_buff_timer = maxf(0.0, active_buff_timer - dt)
		if active_buff_timer <= 0.0:
			active_speed_bonus = 0.0
	if sim.environment != null and not sim.environment.events_enabled:
		return
	if not pending_edict.is_empty():
		return
	if sim.sim_time < FIRST_EDICT_MIN_SIM_TIME:
		return
	cooldown_timer -= dt
	if cooldown_timer <= 0.0:
		cooldown_timer = EDICT_INTERVAL_SEC
		offer_next_edict(sim)


func offer_next_edict(sim: SimulationEngine) -> Dictionary:
	if EDICT_DEFS.is_empty():
		return {}
	var def: Dictionary = EDICT_DEFS[_next_idx % EDICT_DEFS.size()].duplicate(true)
	_next_idx += 1
	pending_edict = def
	if sim != null:
		sim.edict_offered.emit(pending_edict)
	return pending_edict


func resolve_edict(sim: SimulationEngine, choose_a: bool) -> Dictionary:
	if pending_edict.is_empty() or sim == null:
		return {"ok": false, "message_fr": "Aucun édit en attente."}
	var def := pending_edict
	pending_edict = {}
	var prefix := "opt_a_" if choose_a else "opt_b_"
	var prosp := float(def.get(prefix + "prosperity", 0.0))
	var spd := float(def.get(prefix + "speed_bonus", 0.0))
	var dur := float(def.get(prefix + "speed_dur", 0.0))
	var items: Dictionary = def.get(prefix + "items", {})

	if prosp > 0.0 and sim.prosperity != null:
		sim.prosperity.trade_prosperity_bonus += prosp
	if spd > 0.0 and dur > 0.0:
		active_speed_bonus = maxf(active_speed_bonus, spd)
		active_buff_timer = maxf(active_buff_timer, dur)
	if not items.is_empty():
		for k in items:
			var iid := StringName(k)
			var qty := int(items[k])
			if qty > 0:
				sim.shared_warehouse_pool[iid] = int(sim.shared_warehouse_pool.get(iid, 0)) + qty
		BuildingInstance.storage_mutation_version += 1

	total_resolved += 1
	var label := str(def.get(prefix + "label", "Décret appliqué"))
	sim.economy_changed.emit()
	return {"ok": true, "message_fr": "Édit royal : %s" % label}


func to_dict() -> Dictionary:
	return {
		"cooldown_timer": snappedf(cooldown_timer, 0.1),
		"active_buff_timer": snappedf(active_buff_timer, 0.1),
		"active_speed_bonus": snappedf(active_speed_bonus, 0.001),
		"total_resolved": total_resolved,
		"next_idx": _next_idx,
		"pending_id": String(pending_edict.get("id", "")),
	}


func from_dict(d: Dictionary) -> void:
	reset()
	cooldown_timer = maxf(10.0, float(d.get("cooldown_timer", EDICT_INTERVAL_SEC)))
	active_buff_timer = maxf(0.0, float(d.get("active_buff_timer", 0.0)))
	active_speed_bonus = clampf(float(d.get("active_speed_bonus", 0.0)), 0.0, 0.5)
	total_resolved = int(d.get("total_resolved", 0))
	_next_idx = int(d.get("next_idx", 0))
	var pid := StringName(str(d.get("pending_id", "")))
	if pid != &"":
		for def in EDICT_DEFS:
			if def["id"] == pid:
				pending_edict = def.duplicate(true)
				break

class_name TradeSystem
extends RefCounted

## Phase 8 — External Trade & Automated Trade Contracts.
## - Exchanges physical surplus goods at Trading Posts or River Ports for complementary imports.
## - Respects min_export_reserve and max_import_cap thresholds so players can automate safely.
## - Rate-limited by caravan/voyage cycles so trade complements (never bypasses) local industry.

const TRADE_OFFERS: Dictionary = {
	&"nubia_wood": {
		"era": 1,
		"partner_fr": "Nubie",
		"export_item": &"brick",
		"export_qty": 15,
		"import_item": &"raw_wood",
		"import_qty": 8,
		"cycle_sec": 45.0,
	},
	&"oasis_dates": {
		"era": 1,
		"partner_fr": "Oasis de l'Ouest",
		"export_item": &"papyrus_scroll",
		"export_qty": 10,
		"import_item": &"dates",
		"import_qty": 12,
		"cycle_sec": 45.0,
	},
	&"sinai_copper": {
		"era": 2,
		"partner_fr": "Sinaï",
		"export_item": &"linen_cloth",
		"export_qty": 8,
		"import_item": &"copper_ore",
		"import_qty": 14,
		"cycle_sec": 50.0,
	},
	&"byblos_planks": {
		"era": 2,
		"partner_fr": "Byblos",
		"export_item": &"cut_stone",
		"export_qty": 16,
		"import_item": &"planks",
		"import_qty": 12,
		"cycle_sec": 50.0,
	},
	&"punt_tin": {
		"era": 3,
		"partner_fr": "Pays de Pount",
		"export_item": &"copper_tools",
		"export_qty": 6,
		"import_item": &"tin_ore",
		"import_qty": 12,
		"cycle_sec": 55.0,
		"maritime_only": true,
	},
	&"kush_gold": {
		"era": 4,
		"partner_fr": "Royaume de Koush",
		"export_item": &"bronze_weapon",
		"export_qty": 6,
		"import_item": &"gold_ore",
		"import_qty": 10,
		"cycle_sec": 60.0,
		"maritime_only": true,
	},
}

var contracts: Dictionary = {} # int contract_id -> Dictionary
var total_exchanges: int = 0
var _next_id: int = 1


func reset() -> void:
	contracts.clear()
	total_exchanges = 0
	_next_id = 1


static func is_offer_available_for_building(offer_id: StringName, building_id: StringName) -> bool:
	if not TRADE_OFFERS.has(offer_id):
		return false
	var offer: Dictionary = TRADE_OFFERS[offer_id]
	if bool(offer.get("maritime_only", false)) and building_id != DataRegistry.BUILDING_RIVER_PORT:
		return false
	return true


func create_contract(
	sim: SimulationEngine,
	post_id: int,
	offer_id: StringName,
	min_export_reserve: int = 0,
	max_import_cap: int = 120
) -> int:
	if sim == null or not TRADE_OFFERS.has(offer_id):
		return -1
	var post: BuildingInstance = sim.buildings.get(post_id, null)
	if post == null:
		return -1
	if post.data.id != DataRegistry.BUILDING_TRADING_POST and post.data.id != DataRegistry.BUILDING_RIVER_PORT:
		return -1
	if not is_offer_available_for_building(offer_id, post.data.id):
		return -1
	var offer: Dictionary = TRADE_OFFERS[offer_id]
	var cid := _next_id
	_next_id += 1
	contracts[cid] = {
		"id": cid,
		"post_id": post_id,
		"offer_id": offer_id,
		"min_export_reserve": maxi(0, min_export_reserve),
		"max_import_cap": maxi(1, max_import_cap),
		"cycle_sec": float(offer["cycle_sec"]),
		"timer": 0.0,
		"paused": false,
	}
	sim.economy_changed.emit()
	return cid


func remove_contract(sim: SimulationEngine, contract_id: int) -> void:
	contracts.erase(contract_id)
	if sim != null:
		sim.economy_changed.emit()


func on_building_removed(building_id: int) -> void:
	var to_del: Array[int] = []
	for cid in contracts:
		if int(contracts[cid]["post_id"]) == building_id:
			to_del.append(int(cid))
	for cid in to_del:
		contracts.erase(cid)


func tick(sim: SimulationEngine, dt: float) -> void:
	if sim == null or dt <= 0.0 or contracts.is_empty():
		return
	var speed_mult := 1.25 if (sim.environment != null and sim.environment.active_event == sim.environment.EventKind.MERCHANT_CARAVAN) else 1.0
	for cid in contracts:
		var c: Dictionary = contracts[cid]
		if bool(c.get("paused", false)):
			continue
		var post: BuildingInstance = sim.buildings.get(int(c["post_id"]), null)
		if post == null or post.is_under_construction or post.is_paused:
			continue
		var offer: Dictionary = TRADE_OFFERS.get(c["offer_id"], {})
		if offer.is_empty():
			continue
		var exp_item: StringName = offer["export_item"]
		var exp_qty := int(offer["export_qty"])
		var imp_item: StringName = offer["import_item"]
		var imp_qty := int(offer["import_qty"])
		var min_res := int(c.get("min_export_reserve", 0))
		var max_cap := int(c.get("max_import_cap", 120))

		# Check physical stock thresholds before advancing trade cycle
		var avail_exp := post.get_input_count(exp_item) - min_res
		var cur_imp := post.get_input_count(imp_item)
		var free_imp := mini(max_cap - cur_imp, post.data.max_input_storage - cur_imp)
		if avail_exp < exp_qty or free_imp < imp_qty:
			continue

		c["timer"] = float(c["timer"]) + dt * speed_mult
		if float(c["timer"]) >= float(c["cycle_sec"]):
			c["timer"] = 0.0
			if post.take_stored(exp_item, exp_qty):
				post.add_input(imp_item, mini(free_imp, sim.kingdom_focus.trade_quantity(imp_qty)))
				post.delivery_flash_timer = 0.30
				total_exchanges += 1
				sim.prosperity.trade_prosperity_bonus += 2.5
				sim.economy_changed.emit()


func to_dict() -> Dictionary:
	var arr: Array = []
	for cid in contracts:
		var c: Dictionary = contracts[cid]
		arr.append({
			"id": int(c["id"]),
			"post_id": int(c["post_id"]),
			"offer_id": String(c["offer_id"]),
			"min_export_reserve": int(c.get("min_export_reserve", 0)),
			"max_import_cap": int(c.get("max_import_cap", 120)),
			"cycle_sec": float(c.get("cycle_sec", 45.0)),
			"timer": float(c.get("timer", 0.0)),
			"paused": bool(c.get("paused", false)),
		})
	return {
		"contracts": arr,
		"total_exchanges": total_exchanges,
		"next_id": _next_id,
	}


func from_dict(d: Dictionary) -> void:
	reset()
	total_exchanges = int(d.get("total_exchanges", 0))
	var max_id := 0
	for entry in d.get("contracts", []):
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var cd: Dictionary = entry
		var cid := int(cd.get("id", 0))
		var oid := StringName(str(cd.get("offer_id", "nubia_wood")))
		if not TRADE_OFFERS.has(oid):
			continue
		contracts[cid] = {
			"id": cid,
			"post_id": int(cd.get("post_id", -1)),
			"offer_id": oid,
			"min_export_reserve": maxi(0, int(cd.get("min_export_reserve", 0))),
			"max_import_cap": maxi(1, int(cd.get("max_import_cap", 120))),
			"cycle_sec": maxf(5.0, float(cd.get("cycle_sec", 45.0))),
			"timer": maxf(0.0, float(cd.get("timer", 0.0))),
			"paused": bool(cd.get("paused", false)),
		}
		max_id = maxi(max_id, cid)
	_next_id = maxi(int(d.get("next_id", 1)), max_id + 1)

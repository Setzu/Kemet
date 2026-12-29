extends RefCounted

## One voluntary kingdom-wide choice. Time uses the simulation clock, including pauses.
const TERM := 180.0
const BALANCED := &"balanced"
const FOOD := [&"wheat_field", &"barley_field", &"date_grove", &"fishery", &"grain_mill", &"bakery", &"bakery_t2"]
const MINES := [&"limestone_quarry", &"copper_mine", &"tin_mine", &"gold_mine"]
const MATERIALS := [
	&"brick_workshop", &"brick_workshop_t2", &"brick_kiln", &"stone_mason", &"stone_mason_t2",
	&"mortar_mixer", &"stone_polisher", &"sawmill", &"charcoal_burner", &"copper_smelter",
	&"bronze_foundry", &"gold_refinery", &"toolmaker", &"jeweler",
]
const OPTIONS := {
	&"economy": {
		"title": "Économie", "icon": &"trading_post",
		"gain": "+25 % sur les imports des contrats et les biens reçus des commandes, arrondis à l’unité. Plafonds respectés.",
		"loss": "−10 % de cadence pour les matériaux et la métallurgie.",
	},
	&"agriculture": {
		"title": "Agriculture", "icon": &"wheat_field",
		"gain": "+30 % de cadence pour les cultures vivrières, la pêche, les moulins et les boulangeries.",
		"loss": "−20 % de cadence dans les mines et carrières de calcaire.",
	},
	&"industry": {
		"title": "Industrie", "icon": &"bronze_foundry",
		"gain": "+25 % de cadence pour les matériaux et la métallurgie. Construction 20 % plus rapide.",
		"loss": "−18 % de cadence pour la production alimentaire.",
	},
	&"logistics": {
		"title": "Logistique", "icon": &"river_port",
		"gain": "+25 % de vitesse pour porteurs, traîneaux et bateaux du Nil. Manutention terrestre 20 % plus courte.",
		"loss": "−18 % de vitesse de construction.",
	},
}

var active: StringName = BALANCED
var until := 0.0


func remaining(now: float) -> int:
	return ceili(maxf(0.0, until - now))


func choose(id: StringName, now: float) -> bool:
	if id == active or remaining(now) > 0 or (id != BALANCED and not OPTIONS.has(id)):
		return false
	active = id
	until = now + TERM if id != BALANCED else 0.0
	return true


func production(id: StringName) -> float:
	match active:
		&"economy":
			if id in MATERIALS:
				return 0.90
		&"agriculture":
			if id in FOOD:
				return 1.30
			if id in MINES:
				return 0.80
		&"industry":
			if id in MATERIALS:
				return 1.25
			if id in FOOD:
				return 0.82
	return 1.0


func construction() -> float:
	match active:
		&"industry": return 1.2
		&"logistics": return 0.82
	return 1.0


func travel() -> float:
	return 1.25 if active == &"logistics" else 1.0


func trade_quantity(base: int) -> int:
	return roundi(base * 1.25) if active == &"economy" else base


func rewards(base: Dictionary) -> Dictionary:
	var result := {}
	for item in base:
		result[item] = trade_quantity(int(base[item]))
	return result


func to_dict() -> Dictionary:
	return {"active": String(active), "until": until}


func from_dict(data: Dictionary) -> void:
	var id := StringName(str(data.get("active", "")))
	active = id if OPTIONS.has(id) else BALANCED
	until = float(data.get("until", 0.0)) if active != BALANCED else 0.0

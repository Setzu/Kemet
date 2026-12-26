class_name RegionalDistrictSystem
extends RefCounted

## Phase 9 — Territorial Expansion & Regional Industrial Specialization.
## - Automatically identifies active industrial centers per Sector & Logistics Network component.
## - Classifies regional specialization (Monumental Capital, Mining/Metallurgy, Agricultural, Scientific, Port, Military, Industrial).
## - Computes local stats, local diagnostics count, and camera jump centroids for large empires.
## - Supports optional custom region names without imposing artificial build constraints.

var custom_names: Dictionary = {} # String "sx,sy" -> String


func reset() -> void:
	custom_names.clear()


func set_region_name(sector: Vector2i, name_fr: String) -> void:
	var key := "%d,%d" % [sector.x, sector.y]
	var clean := name_fr.strip_edges()
	if clean.is_empty():
		custom_names.erase(key)
	else:
		custom_names[key] = clean


func get_region_name(sim: SimulationEngine, sector: Vector2i) -> String:
	var key := "%d,%d" % [sector.x, sector.y]
	if custom_names.has(key):
		return str(custom_names[key])
	if sim != null and sim.sector_manager != null and sim.sector_manager.has_method("get_sector_name_fr"):
		return str(sim.sector_manager.call("get_sector_name_fr", sector))
	return "Secteur (%d, %d)" % [sector.x, sector.y]


func analyze_regions(sim: SimulationEngine) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if sim == null or sim.sector_manager == null:
		return out

	var buckets: Dictionary = {} # Vector2i sector -> Dictionary
	for b_id in sim.buildings:
		var b: BuildingInstance = sim.buildings[b_id]
		var sec := sim.sector_manager.cell_to_sector(b.origin)
		if not buckets.has(sec):
			buckets[sec] = {
				"sector": sec,
				"building_count": 0,
				"issues_count": 0,
				"throughput_per_min": 0.0,
				"sum_pos": Vector2.ZERO,
				"networks": {},
				"cat_counts": {},
				"has_monument": false,
				"has_port_or_trade": false,
			}
		var bk: Dictionary = buckets[sec]
		bk["building_count"] = int(bk["building_count"]) + 1
		bk["sum_pos"] = (bk["sum_pos"] as Vector2) + b.get_world_center()
		bk["throughput_per_min"] = float(bk["throughput_per_min"]) + b.get_throughput_per_minute(sim.sim_time)
		if b.status_flag != BuildingInstance.StatusFlag.NONE:
			bk["issues_count"] = int(bk["issues_count"]) + 1
		var cats: Dictionary = bk["cat_counts"]
		var cat := int(b.data.category)
		cats[cat] = int(cats.get(cat, 0)) + 1
		if b.data.category == BuildingData.Category.MONUMENT:
			bk["has_monument"] = true
		if b.data.id == DataRegistry.BUILDING_RIVER_PORT or b.data.id == DataRegistry.BUILDING_TRADING_POST or b.data.id == DataRegistry.BUILDING_SHIPYARD:
			bk["has_port_or_trade"] = true
		if sim.road_network != null and b.road_connected:
			for comp in sim.road_network.get_building_components(b):
				if comp >= 0:
					(bk["networks"] as Dictionary)[comp] = true

	for sec in buckets:
		var bk: Dictionary = buckets[sec]
		var cnt := maxi(1, int(bk["building_count"]))
		var center: Vector2 = (bk["sum_pos"] as Vector2) / float(cnt)
		var spec := _classify_specialization(bk)
		out.append({
			"sector": sec,
			"name_fr": get_region_name(sim, sec),
			"specialization_fr": spec,
			"building_count": cnt,
			"issues_count": int(bk["issues_count"]),
			"throughput_per_min": float(bk["throughput_per_min"]),
			"network_count": (bk["networks"] as Dictionary).size(),
			"network_ids": (bk["networks"] as Dictionary).keys(),
			"center_world": center,
		})

	out.sort_custom(func(a: Dictionary, b_d: Dictionary) -> bool:
		return int(a["building_count"]) > int(b_d["building_count"])
	)
	return out


func _classify_specialization(bk: Dictionary) -> String:
	if bool(bk["has_monument"]):
		return "Capitale monumentale"
	var cats: Dictionary = bk["cat_counts"]
	var res_c := int(cats.get(BuildingData.Category.RESEARCH, 0))
	var def_c := int(cats.get(BuildingData.Category.DEFENSE, 0))
	var ext_c := int(cats.get(BuildingData.Category.EXTRACTION, 0))
	var prod_c := int(cats.get(BuildingData.Category.PRODUCTION, 0))
	if bool(bk["has_port_or_trade"]):
		return "Centre portuaire & commercial"
	if res_c >= 2 or (res_c >= 1 and res_c >= prod_c):
		return "Centre scientifique"
	if def_c >= 2 and def_c >= prod_c:
		return "Garnison frontalière"
	if ext_c > prod_c and ext_c >= 2:
		return "Avant-poste d'extraction"
	if prod_c >= 2:
		return "Complexe industriel"
	return "Avant-poste colonial"


func to_dict() -> Dictionary:
	return {
		"custom_names": custom_names.duplicate(),
	}


func from_dict(d: Dictionary) -> void:
	reset()
	var cn: Variant = d.get("custom_names", {})
	if typeof(cn) == TYPE_DICTIONARY:
		for k in (cn as Dictionary):
			custom_names[str(k)] = str(cn[k])

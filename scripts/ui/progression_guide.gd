extends RefCounted

# Read-only guide. The same saved production counters drive the catalogue and the HUD.
const MAKERS := {
	&"brick": &"brick_workshop", &"papyrus_scroll": &"scribe_workshop",
	&"science_tablet": &"tablet_workshop", &"water": &"water_pump",
	&"clay": &"clay_extractor", &"papyrus_reed": &"reed_harvester"
}
const RECIPES := {
	&"brick": "1 argile + 1 eau → 1 brique",
	&"papyrus_scroll": "2 roseaux + 1 eau → 1 rouleau",
	&"science_tablet": "1 rouleau + 1 argile → 1 tablette"
}


static func snapshot(sim: SimulationEngine) -> Dictionary:
	for step in SimulationEngine.OPENING_STEPS:
		if sim.is_building_unlocked(step[2]): continue
		var item: StringName = step[0]
		var total := int(step[1])
		var done := int(sim.lifetime_produced.get(item,0))
		var goal := _diagnose(sim,item)
		goal.merge({
			"title": "Déblocage • " + str(step[3]), "illustration": step[2],
			"progress": "%d / %d %s" % [done,total,sim.registry.get_item_display_name_for_qty(item,total).to_lower()],
			"ratio": float(done)/total, "recipe": RECIPES[item],
			"hint": "Production cumulée, même après utilisation. Les stocks de départ ne comptent pas.\n"+str(step[4])
		})
		return goal
	if sim.get_unlocked_tech_count() == 0:
		return _research(sim)
	var m := sim.milestones.get_next_milestone(sim)
	if m.is_empty(): return {}
	var goal := {"title": m.title_fr, "progress": m.progress_text, "hint": m.hint_fr, "detail": m.hint_fr}
	match m.id:
		&"workforce_growth":
			goal.detail = "Construisez une maison d’ouvriers et reliez-la à une route pour atteindre 16 ouvriers."
			goal.build = &"worker_hut"
			goal.action = "Placer une maison"
		&"first_commission":
			var depot := _best(sim,&"royal_depot")
			if not sim.is_building_unlocked(&"royal_depot"):
				goal.detail = "Recherchez Logistique pour débloquer le Comptoir royal."
				goal.action = "Ouvrir les savoirs"
				goal.research = true
			elif depot == null or depot.is_paused or depot.is_under_construction or not depot.road_connected:
				goal.merge(_site(sim,depot,&"royal_depot"),true)
			else:
				var demand := sim.commissions.get_total_remaining_demands()
				if demand.is_empty():
					var first := sim.commissions.FIRST_ORDER
					goal.detail = "Acceptez « %s » · %s à livrer sans délai." % [first.title_fr, sim.format_cost_fr(first.req)]
				else:
					goal.detail = "À livrer au Comptoir royal • " + sim.format_cost_fr(demand)
				goal.action = "Commandes et commerce"
				goal.trade = true
		&"mastaba_foundations":
			var mastaba := sim.get_monument_building()
			if mastaba != null:
				if mastaba.is_paused or not mastaba.road_connected:
					goal.merge(_site(sim,mastaba,mastaba.data.id),true)
				else:
					goal.merge(_supply(sim,mastaba,&"brick"),true)
			else:
				var materials: Dictionary = sim.registry.get_building(&"mastaba").tier_requirements[0]
				goal.detail = "Fondez le Mastaba près de votre réseau. Fondations · " + sim.format_cost_fr(materials)
				goal.build = DataRegistry.BUILDING_MASTABA
				goal.action = "Fonder le Mastaba"
		&"citizen_prosperity":
			if sim.get_building_count(DataRegistry.BUILDING_CITY_WELL) == 0 and sim.is_building_unlocked(DataRegistry.BUILDING_CITY_WELL):
				goal.build = DataRegistry.BUILDING_CITY_WELL
				goal.action = "Placer un Puits urbain"
			elif not sim.is_building_unlocked(DataRegistry.BUILDING_CITY_WELL):
				goal.action = "Ouvrir les savoirs"
				goal.research = true
		&"copper_age":
			if not sim.is_building_unlocked(DataRegistry.BUILDING_COPPER_MINE):
				goal.detail = "Recherchez Prospection du cuivre pour débloquer les mines et fonderies."
				goal.action = "Ouvrir les savoirs"
				goal.research = true
			elif sim.get_building_count(DataRegistry.BUILDING_COPPER_MINE) == 0:
				goal.build = DataRegistry.BUILDING_COPPER_MINE
				goal.action = "Placer une Mine de cuivre"
		&"nile_crossing":
			if not sim.is_building_unlocked(DataRegistry.BUILDING_RIVER_PORT):
				goal.detail = "Recherchez Navigation primitive pour débloquer le Port fluvial."
				goal.action = "Ouvrir les savoirs"
				goal.research = true
			elif sim.get_building_count(DataRegistry.BUILDING_RIVER_PORT) == 0:
				goal.build = DataRegistry.BUILDING_RIVER_PORT
				goal.action = "Placer un Port fluvial"
			else:
				var port := _best(sim, DataRegistry.BUILDING_RIVER_PORT)
				if port != null:
					goal.merge(_focus(port, "Cliquez sur votre Port fluvial et traversez le Nil vers la Rive Ouest !", false), true)
		&"bronze_age":
			if not sim.is_building_unlocked(DataRegistry.BUILDING_TIN_MINE):
				goal.action = "Ouvrir les savoirs"
				goal.research = true
		&"step_pyramid_rise":
			if sim.is_building_unlocked(DataRegistry.BUILDING_STEP_PYRAMID):
				goal.build = DataRegistry.BUILDING_STEP_PYRAMID
				goal.action = "Fonder la Pyramide à degrés"
			else:
				goal.action = "Ouvrir les savoirs"
				goal.research = true
		&"golden_age":
			if not sim.is_building_unlocked(DataRegistry.BUILDING_GOLD_MINE):
				goal.action = "Ouvrir les savoirs"
				goal.research = true
		&"great_pyramid_legacy":
			if sim.is_building_unlocked(DataRegistry.BUILDING_GREAT_PYRAMID) and sim.get_building_count(DataRegistry.BUILDING_GREAT_PYRAMID) == 0:
				goal.build = DataRegistry.BUILDING_GREAT_PYRAMID
				goal.action = "Fonder la Grande Pyramide"
	return goal


static func _research(sim: SimulationEngine) -> Dictionary:
	var lab := _best(sim,&"house_of_life")
	var goal := {"title": "Première recherche", "progress": "Maison de Vie", "hint": "Les ouvriers livrent les tablettes à la Maison de Vie par la route."}
	if lab == null or lab.is_under_construction or lab.is_paused or not lab.road_connected:
		goal.merge(_site(sim,lab,&"house_of_life"))
		return goal
	var tid := sim.active_research_id
	if tid == &"":
		goal.detail = "Choisissez Maçonnerie pour tailler la pierre ou Logistique pour bâtir des entrepôts."
		goal.action = "Choisir une recherche  [R]"
		goal.research = true
		return goal
	var tech := sim.registry.get_tech(tid)
	var needed := int(sim.get_scaled_tech_cost(tid).get(&"science_tablet",0))
	goal.progress = "%s • %d / %d tablettes" % [tech.display_name,sim.get_tech_contributed(tid,&"science_tablet"),needed]
	goal.ratio = sim.get_tech_progress_ratio(tid)
	if sim.research_paused:
		goal.detail = "Recherche en pause. Reprenez-la dans les savoirs."
		goal.warn = true
		goal.research = true
		goal.action = "Ouvrir les savoirs"
	elif lab.get_input_count(&"science_tablet") + lab.get_reserved_count(&"science_tablet") > 0:
		goal.merge(_focus(lab,"Les tablettes arrivent ou sont en cours d’étude.",false))
	else:
		goal.merge(_supply(sim,lab,&"science_tablet"))
	return goal


static func _best(sim: SimulationEngine, id: StringName) -> BuildingInstance:
	var best: BuildingInstance
	var best_score := -1
	for b: BuildingInstance in sim.buildings.values():
		if b.data.id != id and not (id == &"house_of_life" and b.data.category == BuildingData.Category.RESEARCH): continue
		var score := 0 if b.is_paused else (1 if b.is_under_construction else (2 if not b.road_connected else (4 if b.is_working else 3)))
		if score > best_score:
			best = b
			best_score = score
	return best


static func _focus(b: BuildingInstance, detail: String, warn := true) -> Dictionary:
	return {"detail": detail, "warn": warn, "focus": b.id, "action": "Voir • " + b.data.display_name}


static func _site(sim: SimulationEngine, b: BuildingInstance, id: StringName) -> Dictionary:
	if b == null:
		var name := sim.registry.get_building(id).display_name
		var cost := sim.building_cost(id)
		var price := "Gratuit" if cost.is_empty() else sim.format_cost_fr(cost)
		return {"detail": "À construire • %s (%s). Prévoyez un accès routier." % [name,price], "build": id, "action": "Placer • " + name}
	if b.is_paused: return _focus(b,"Bâtiment en pause. Relancez son activité.")
	if b.is_under_construction:
		var remaining := b.get_remaining_construction_cost()
		if remaining.is_empty(): return _focus(b,"Matériaux réunis. Construction à %d %%." % roundi(b.construction_progress*100),false)
		if remaining.has(&"brick") and not sim.has_brick_route(b):
			return _focus(b,"Reliez le chantier à un atelier de briques ou à un entrepôt approvisionné.")
		return _focus(b,"Chantier en attente de %s." % sim.format_cost_fr(remaining),false)
	return _focus(b,"Aucune route adjacente. Tracez une route en terre jusqu’au réseau.")


static func _diagnose(sim: SimulationEngine, item: StringName) -> Dictionary:
	var id: StringName = MAKERS[item]
	var b := _best(sim,id)
	if b == null:
		for input in sim.registry.get_building(id).input_items:
			if MAKERS.has(input) and _best(sim,MAKERS[input]) == null:
				return _site(sim,null,MAKERS[input])
	if b == null or b.is_paused or b.is_under_construction or not b.road_connected:
		return _site(sim,b,id)
	if b.status_flag == BuildingInstance.StatusFlag.OUTPUT_FULL:
		return _focus(b,"Sortie pleine. Libérez le stock ou reliez un entrepôt avec de la place.")
	if b.is_working: return _focus(b,"Production en cours. Les ressources déjà utilisées comptent aussi.",false)
	var inbound := false
	for input in b.get_active_inputs():
		if b.get_input_count(input) >= int(b.get_active_inputs()[input]): continue
		if b.get_reserved_count(input) > 0:
			inbound = true
			continue
		return _supply(sim,b,input)
	if inbound: return _focus(b,"Livraison en route vers l’atelier.",false)
	if b.status_flag == BuildingInstance.StatusFlag.NO_ROUTE_TARGET:
		return _focus(b,"Aucune destination accessible. Reliez un entrepôt ou un consommateur.")
	return _focus(b,"Les ingrédients sont réunis. L’atelier peut démarrer.",false)


static func _supply(sim: SimulationEngine, dest: BuildingInstance, item: StringName) -> Dictionary:
	var name := sim.registry.get_item_display_name(item)
	var available := 0
	var connected := false
	var isolated: BuildingInstance
	var source: BuildingInstance
	for src: BuildingInstance in sim.buildings.values():
		if src == dest or src.is_under_construction or src.is_paused: continue
		if not src.get_active_outputs().has(item) and not (src.data.category == BuildingData.Category.STORAGE and src.get_exportable_count(item)>0): continue
		if not sim.road_network.are_buildings_reachable(src,dest):
			if src.get_exportable_count(item) > 0:
				isolated = src
			continue
		connected = true
		available += src.get_exportable_count(item)
		if source == null or src.is_working: source = src
	if available > 0:
		if dest.get_reserved_count(item) > 0:
			return _focus(dest,"Livraison en route • " + name,false)
		var tip := "Essayez la priorité Haute." if dest.priority < BuildingInstance.Priority.HIGH else "Vérifiez les ouvriers et les filtres de livraison."
		return _focus(dest,"%s en attente • %d disponibles sur le réseau. %s" % [name,available,tip])
	if isolated != null and dest.get_reserved_count(item) == 0:
		return _focus(dest, "%s • stock isolé. Tracez une route continue entre les deux bâtiments, si nécessaire autour de l’entrepôt (%s → %s)." % [name, isolated.data.display_name, dest.data.display_name])
	if not connected:
		var maker := _best(sim,MAKERS[item])
		if maker == null or maker.is_paused or maker.is_under_construction or not maker.road_connected:
			return _site(sim,maker,MAKERS[item])
		return _focus(dest,"%s • reliez %s et %s par une route continue." % [name,maker.data.display_name,dest.data.display_name])
	if source.status_flag == BuildingInstance.StatusFlag.DEPLETED:
		return _focus(source,"Gisement épuisé. Cherchez une nouvelle source de %s." % name.to_lower())
	if item in RECIPES and not source.is_working:
		return _diagnose(sim,item)
	return _focus(source,"En attente • %s. Le fournisseur relié n’a aucune unité disponible." % name,false)

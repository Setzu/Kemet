class_name DiagnosticsAnalyzer
extends RefCounted

## Automatically diagnoses industrial bottlenecks across the empire and returns
## actionable issues with building IDs & world coordinates for one-click focus.

enum IssueCode {
	MISSING_ROAD,
	NO_DESTINATION,
	MISSING_RAW_MATERIALS,
	INSUFFICIENT_TRANSPORT,
	STORAGE_SATURATED,
	WORKER_SHORTAGE,
	EXCESSIVE_DISTANCE,
	UNBALANCED_PRODUCTION,
	CITIZEN_NEEDS_UNMET,
}

const EXCESSIVE_DIRT_ROUTE_TILES: int = 28


static func analyze(sim: SimulationEngine, max_issues: int = 32) -> Array[Dictionary]:
	var issues: Array[Dictionary] = []
	if sim == null:
		return issues

	# 1. Global workforce shortage check (Anno-style assigned deficit + waiting construction sites)
	var pop := sim.get_population_snapshot()
	var shortage := int(pop.get("shortage", 0))
	if shortage > 0:
		var eff_pct := int(round(float(pop.get("workforce_efficiency", 1.0)) * 100.0))
		issues.append({
			"code": IssueCode.WORKER_SHORTAGE,
			"severity": 3,
			"building_id": -1,
			"world_pos": sim.get_starting_spawn_world_pos(),
			"title_fr": "Pénurie de main-d'œuvre (-%d ouvriers — ateliers à %d %%)" % [shortage, eff_pct],
			"detail_fr": "Construisez des Huttes d'ouvriers ou des Maisons d'artisans reliées à la route.",
		})
	elif int(pop["demand"]) > int(pop["total"]):
		issues.append({
			"code": IssueCode.WORKER_SHORTAGE,
			"severity": 2,
			"building_id": -1,
			"world_pos": sim.get_starting_spawn_world_pos(),
			"title_fr": "Manque d'ouvriers (%d / %d demandés)" % [int(pop["total"]), int(pop["demand"])],
			"detail_fr": "Construisez des Huttes d'ouvriers ou des Maisons d'artisans reliées à la route.",
		})

	if int(pop.get("available", 1)) == 0:
		var waiting_sites := 0
		var first_site_id := -1
		var first_site_pos := sim.get_starting_spawn_world_pos()
		for b_id in sim.buildings:
			var cb: BuildingInstance = sim.buildings[b_id]
			if sim.is_construction_site_awaiting_worker(cb):
				waiting_sites += 1
				if first_site_id == -1:
					first_site_id = cb.id
					first_site_pos = cb.get_world_center()
		if waiting_sites > 0:
			issues.append({
				"code": IssueCode.WORKER_SHORTAGE,
				"severity": 2,
				"building_id": first_site_id,
				"world_pos": first_site_pos,
				"title_fr": "%d chantier(s) en attente d'ouvrier disponible" % waiting_sites,
				"detail_fr": "Tous vos porteurs et bâtisseurs sont occupés : ajoutez des habitations ou mettez un atelier en pause.",
			})
		var full_count := 0
		var first_full_id := -1
		var first_full_pos := sim.get_starting_spawn_world_pos()
		for b_id in sim.buildings:
			var fb: BuildingInstance = sim.buildings[b_id]
			if not fb.is_under_construction and not fb.is_paused and fb.status_flag == BuildingInstance.StatusFlag.OUTPUT_FULL:
				full_count += 1
				if first_full_id == -1:
					first_full_id = fb.id
					first_full_pos = fb.get_world_center()
		if full_count >= 2:
			issues.append({
				"code": IssueCode.INSUFFICIENT_TRANSPORT,
				"severity": 2,
				"building_id": first_full_id,
				"world_pos": first_full_pos,
				"title_fr": "Porteurs saturés (%d/%d occupés) — %d ateliers pleins" % [int(pop["active"]), int(pop["hauler_cap"]), full_count],
				"detail_fr": "Vos porteurs ne suffisent plus à vider les ateliers vers l'Entrepôt : bâtissez des habitations ou activez les traîneaux.",
			})

	# 1b. Active research without a connected Maison de Vie
	if sim.active_research_id != &"" and not sim.has_research_building():
		issues.append({
			"code": IssueCode.NO_DESTINATION,
			"severity": 3,
			"building_id": -1,
			"world_pos": sim.get_starting_spawn_world_pos(),
			"title_fr": "Recherche active sans Maison de Vie",
			"detail_fr": "Construisez une Maison de Vie reliée à la route pour y acheminer les matériaux de recherche.",
		})

	# 1c. Critically unmet essential citizen needs
	if sim.citizen_needs != null:
		for ess in sim.citizen_needs.get_active_unmet_essential_summary():
			var focus_id := -1
			var focus_pos := sim.get_starting_spawn_world_pos()
			var target_bid: StringName = ess["building_id"]
			for b_id in sim.buildings:
				var hb: BuildingInstance = sim.buildings[b_id]
				if not hb.is_under_construction and not hb.is_paused and hb.road_connected and hb.data.id == target_bid:
					focus_id = hb.id
					focus_pos = hb.get_world_center()
					break
			issues.append({
				"code": IssueCode.CITIZEN_NEEDS_UNMET,
				"severity": 2,
				"building_id": focus_id,
				"world_pos": focus_pos,
				"title_fr": str(ess["title_fr"]),
				"detail_fr": str(ess["detail_fr"]),
			})

	# 2. Per-building & construction-site diagnostics
	var storage_mult := sim.get_workshop_storage_multiplier()
	for b_id in sim.buildings:
		if issues.size() >= max_issues:
			break
		var b: BuildingInstance = sim.buildings[b_id]
		if b.is_paused:
			continue
		if b.is_under_construction:
			if not b.is_construction_funded():
				if not b.road_connected:
					issues.append({
						"code": IssueCode.MISSING_ROAD,
						"severity": 3,
						"building_id": b.id,
						"world_pos": b.get_world_center(),
						"title_fr": "Chantier %s sans route d'approvisionnement" % b.data.display_name,
						"detail_fr": "Reliez ce chantier à une route ou livrez les matériaux manuellement avec E.",
					})
				else:
					var has_in_transit := false
					for k in b.construction_cost:
						if b.get_reserved_count(StringName(k)) > 0:
							has_in_transit = true
							break
					if not has_in_transit:
						issues.append({
							"code": IssueCode.MISSING_RAW_MATERIALS,
							"severity": 2,
							"building_id": b.id,
							"world_pos": b.get_world_center(),
							"title_fr": "Chantier %s en attente de matériaux" % b.data.display_name,
							"detail_fr": "Aucun fournisseur accessible n'a encore expédié les matériaux requis.",
						})
			elif sim.sim_index.get_builders_for_site(sim.workers, b.id) == 0:
				issues.append({
					"code": IssueCode.WORKER_SHORTAGE,
					"severity": 2,
					"building_id": b.id,
					"world_pos": b.get_world_center(),
					"title_fr": "Chantier %s en attente de bâtisseurs" % b.data.display_name,
					"detail_fr": "Les matériaux sont livrés ; un bâtisseur disponible ou un chemin terrestre est requis.",
				})
			continue

		if b.status_flag == BuildingInstance.StatusFlag.NO_ROAD:
			issues.append({
				"code": IssueCode.MISSING_ROAD,
				"severity": 3,
				"building_id": b.id,
				"world_pos": b.get_world_center(),
				"title_fr": "%s non relié à la route" % b.data.display_name,
				"detail_fr": "Tracez une route adjacente à ce bâtiment pour l'intégrer au réseau.",
			})
		elif b.status_flag == BuildingInstance.StatusFlag.NO_ROUTE_TARGET:
			issues.append({
				"code": IssueCode.NO_DESTINATION,
				"severity": 2,
				"building_id": b.id,
				"world_pos": b.get_world_center(),
				"title_fr": "%s sans destination disponible" % b.data.display_name,
				"detail_fr": "Reliez un atelier consommateur, un entrepôt ou un chantier.",
			})
		elif b.status_flag == BuildingInstance.StatusFlag.MISSING_INPUTS:
			var names: PackedStringArray = []
			for iid in b.missing_input_items:
				names.append(sim.registry.get_item_display_name(iid))
			issues.append({
				"code": IssueCode.MISSING_RAW_MATERIALS,
				"severity": 2,
				"building_id": b.id,
				"world_pos": b.get_world_center(),
				"title_fr": "%s en manque de matières premières" % b.data.display_name,
				"detail_fr": "Ressources manquantes : %s." % ", ".join(names),
			})
		elif b.status_flag == BuildingInstance.StatusFlag.OUTPUT_FULL:
			issues.append({
				"code": IssueCode.INSUFFICIENT_TRANSPORT,
				"severity": 2,
				"building_id": b.id,
				"world_pos": b.get_world_center(),
				"title_fr": "%s bloqué (sortie saturée)" % b.data.display_name,
				"detail_fr": "Activez les traîneaux en bois, améliorez les routes ou ajoutez un entrepôt proche.",
			})

		# Warehouse saturation check (>= 95% full on any stored item)
		if b.data.category == BuildingData.Category.STORAGE:
			for key in b.input_storage:
				var iid := StringName(key)
				var qty := int(b.input_storage[key])
				var cap := b.logistics.get_warehouse_max_for_item(iid, b.get_effective_storage_capacity())
				if cap > 0 and float(qty) >= float(cap) * 0.95:
					issues.append({
						"code": IssueCode.STORAGE_SATURATED,
						"severity": 1,
						"building_id": b.id,
						"world_pos": b.get_world_center(),
						"title_fr": "Entrepôt saturé (%s)" % sim.registry.get_item_display_name(iid),
						"detail_fr": "Stock %d/%d — ajoutez des consommateurs ou un nouvel entrepôt." % [qty, cap],
					})
					break

	# 3. Excessive transport distance check on active workers
	var flagged_long_homes: Dictionary = {}
	for w_id in sim.workers:
		if issues.size() >= max_issues:
			break
		var w: WorkerAgent = sim.workers[w_id]
		if w.is_builder() or w.road_cells.size() < EXCESSIVE_DIRT_ROUTE_TILES:
			continue
		if flagged_long_homes.has(w.home_building_id):
			continue
		var home_b: BuildingInstance = sim.buildings.get(w.home_building_id, null)
		if home_b != null:
			flagged_long_homes[w.home_building_id] = true
			issues.append({
				"code": IssueCode.EXCESSIVE_DISTANCE,
				"severity": 1,
				"building_id": home_b.id,
				"world_pos": home_b.get_world_center(),
				"title_fr": "Trajet excessif depuis %s (%d tuiles)" % [home_b.data.display_name, w.road_cells.size()],
				"detail_fr": "Pavez la route, utilisez des traîneaux en bois ou placez un entrepôt relais.",
			})

	# 4. Unbalanced production check (consumption > production)
	if sim.stats != null:
		for iid in sim.registry.get_all_item_ids():
			if issues.size() >= max_issues:
				break
			var s := sim.stats.get_item_summary(sim, iid)
			var cons_pm := float(s["consumed_per_min"])
			var prod_pm := float(s["produced_per_min"])
			if cons_pm > 1.0 and cons_pm > prod_pm * 1.25:
				issues.append({
					"code": IssueCode.UNBALANCED_PRODUCTION,
					"severity": 2,
					"building_id": -1,
					"world_pos": sim.get_starting_spawn_world_pos(),
					"title_fr": "Production déséquilibrée : %s" % sim.registry.get_item_display_name(iid),
					"detail_fr": "Production %.1f/min < Consommation %.1f/min." % [prod_pm, cons_pm],
				})

	issues.sort_custom(func(a: Dictionary, b_d: Dictionary) -> bool:
		return int(a["severity"]) > int(b_d["severity"])
	)
	return issues

extends SceneTree

# Relative time for a fixed, serial workload. Each weight is a share of baseline
# time, not a price. Stocks, starvation, concurrent production and travel queues
# are deliberately excluded from this model. See sim_pacing_benchmark for play.
# Order: imports, food, mines, materials, construction, transport.
const WORKLOADS := {
	"mixed": [15, 20, 15, 20, 10, 20],
	"trade": [55, 10, 5, 10, 5, 15],
	"food": [5, 55, 10, 10, 5, 15],
	"sites": [5, 10, 10, 40, 20, 15],
	"freight": [5, 10, 10, 10, 10, 55],
}

func _initialize() -> void:
	var sim := SimulationEngine.new()
	sim.setup_starting_map(1337)
	var chain: Array[StringName] = []
	sim._collect_prereqs_topo(&"great_pyramid_tech", chain, {})
	for ids in [chain, sim.registry.get_all_tech_ids()]:
		var costs := {}
		var era_totals := [0, 0, 0, 0]
		for tid in ids:
			var t := sim.registry.get_tech(tid)
			for item in t.cost:
				costs[item] = int(costs.get(item, 0)) + int(t.cost[item])
				era_totals[t.era - 1] += int(t.cost[item])
		print(ids.size(), " research projects: ", costs, " by era ", era_totals, " total ", era_totals.reduce(func(a,b): return a+b))
	sim.unlocked_techs[&"logistics"] = true
	for id in sim.kingdom_focus.OPTIONS:
		sim.choose_kingdom_focus(id)
		var focus := sim.kingdom_focus
		var imports := 0.0
		for offer in sim.trade.TRADE_OFFERS.values():
			imports += float(focus.trade_quantity(offer.import_qty)) / offer.import_qty
		imports /= sim.trade.TRADE_OFFERS.size()
		var factors := [imports, focus.production(&"wheat_field"), focus.production(&"copper_mine"), focus.production(&"brick_workshop"), focus.construction(), focus.travel()]
		var scores := {}
		for key in WORKLOADS:
			var time := 0.0
			for i in range(factors.size()):
				time += float(WORKLOADS[key][i]) / float(factors[i])
			scores[key] = snappedf(100.0 - time, 0.1)
		print(id, " time saved % ", scores)
		sim.sim_time += focus.TERM
	quit()

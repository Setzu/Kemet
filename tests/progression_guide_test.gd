extends SceneTree

const Guide := preload("res://scripts/ui/progression_guide.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var sim := SimulationEngine.new()
	sim.setup_starting_map(1337)
	var hud := HudController.new()
	root.add_child(hud)
	hud.configure_from_simulation(sim)
	var failed := not test_routes()
	for step in SimulationEngine.OPENING_STEPS:
		var g := Guide.snapshot(sim)
		print(g)
		if g.title != "Déblocage • " + str(step[3]) or g.ratio != 0.0: failed = true
		sim.lifetime_produced[step[0]] = step[1]
	if Guide.snapshot(sim).get("build") != &"house_of_life": failed = true
	if "--save" in OS.get_cmdline_user_args():
		var result := SaveManager.load_simulation(sim)
		if not result.ok:
			push_error("Sauvegarde inaccessible")
			quit(1)
			return
		sim.tick(0.05)
		hud.configure_from_simulation(sim)
		print(Guide.snapshot(sim))
	await process_frame
	await process_frame
	await process_frame
	print(hud._ind_milestone_panel.get_global_rect())
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().get_region(Rect2i(0,0,550,450)).save_png("res://.guide.png")
	var focused := []
	hud.diagnostic_focus_requested.connect(func(id: int, _pos: Vector2): focused.append(id))
	hud._refresh_guide()
	var target := Guide.snapshot(sim)
	hud._on_guide_action()
	if target.has("focus") and focused != [target.focus]: failed = true
	if target.has("build") and hud.active_tool != target.build: failed = true
	hud._ind_milestone_collapsed = true
	hud._refresh_guide()
	if hud._guide_body.visible: failed = true
	hud.queue_free()
	await create_timer(0.65).timeout
	await process_frame
	quit(1 if failed else 0)


func test_routes() -> bool:
	var sim := SimulationEngine.new()
	sim.setup_starting_map(1337)
	var base := sim.get_monument_building().origin + Vector2i(7,-4)
	for x in 10:
		for y in 4:
			var c := base+Vector2i(x,y)
			sim.sector_manager.set_cell_discovered(c,true)
			sim.grid.set_terrain(c,WorldGrid.TERRAIN_SAND)
			sim.grid.set_deposit(c,&"")
			sim.grid.remove_decor(c)
	sim.grid.set_terrain(base+Vector2i(9,0),WorldGrid.TERRAIN_WATER)
	var workshop := sim.place_building(&"brick_workshop",base,false,false,true)
	var pump := sim.place_building(&"water_pump",base+Vector2i(7,0),false,false,true)
	if workshop == null or pump == null: return false
	workshop.add_input(&"clay",3)
	pump.add_output(&"water",8)
	for x in 9: sim.place_road(base+Vector2i(x,2))
	sim._refresh_road_network()
	var ok := true
	for expected in ["8 disponibles","route continue","pause"]:
		var goal := Guide.snapshot(sim)
		print(goal.detail)
		if not goal.detail.contains(expected) or goal.get("focus") != workshop.id: ok = false
		if expected == "8 disponibles":
			sim.erase_at_cell(base+Vector2i(4,2),false)
			sim._refresh_road_network()
		else:
			sim.set_building_paused(workshop.id,true)
	return ok

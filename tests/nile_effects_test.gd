extends SceneTree

const Renderer := preload("res://scripts/view/world_renderer.gd")
const Env := preload("res://scripts/core/systems/environment_system.gd")

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var sim := SimulationEngine.new()
	sim.setup_starting_map(1337)
	var view := Renderer.new()
	root.add_child(view)
	view.bind_simulation(sim)
	var camera := Camera2D.new()
	root.add_child(camera)
	var m := sim.get_monument_building()
	var nearest := Vector2i.ZERO
	var dist := INF
	for x in range(-15,16):
		for y in range(-15,16):
			var cell := m.origin + Vector2i(x,y)
			if sim.grid.is_water(cell) and Vector2(x,y).length() < dist:
				dist = Vector2(x,y).length()
				nearest = cell
	var river := sim.grid.cell_to_world_center(nearest)
	camera.zoom = Vector2.ONE * 0.68
	camera.position = m.get_world_center().lerp(river,0.65)
	for y in range(-7,6):
		var cell := m.origin + Vector2i(-1,y)
		if sim.grid.has_decor(cell): sim.grid.remove_decor(cell)
		sim.place_road(cell)
	var field: BuildingInstance
	for y in range(-6,7):
		for x in range(-3,4):
			field = sim.place_building(&"barley_field",nearest+Vector2i(x,y),false,false,true)
			if field != null: break
		if field != null: break
	for id in [&"house_of_life",&"worker_hut"]:
		for y in range(-6,4):
			var cell := m.origin + Vector2i(-1-sim.registry.get_building(id).footprint.x,y)
			if sim.place_building(id,cell,false,false,true) != null: break
	sim.tick(0.1)
	camera.make_current()
	view.player_world_pos = camera.position
	var capture := "--capture" in OS.get_cmdline_user_args()
	var env := sim.environment
	var failed := field == null
	if failed: push_error("Field placement failed")
	for i in 8:
		camera.position = m.get_world_center() + Vector2(0,110) if i == 7 else m.get_world_center().lerp(river,0.65)
		env.current_season = i % 4
		env.active_event = maxi(0,i-3)
		view.update_visuals(8.0)
		if i == 5:
			sim.tech_unlocked.emit(&"masonry","Maçonnerie")
			if view._nile.pulses.is_empty(): push_error("Science pulse missing")
			if view._nile.pulses.is_empty(): failed = true
			view.update_visuals(0.55)
		if i == 7:
			sim.monument_tier_reached.emit(1,"Mastaba",sim.get_monument_building().get_world_center())
			view.update_visuals(0.55)
		await process_frame
		await process_frame
		var clock_before := view._nile.clock
		var drift_before := view._nile.drift
		view.update_visuals(0.0)
		if view._nile.clock != clock_before or view._nile.drift != drift_before: failed = true
		if view._nile.events[env.active_event] < 0.99 or view._nile.seasons[env.current_season] < 0.99: failed = true
		if capture:
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			if img.save_png("res://.nile_%d.png" % i) != OK: failed = true
		print(env.get_season_name_fr()," / ",env.get_event_name_fr())
	view.update_visuals(3.0)
	if not view._nile.pulses.is_empty(): failed = true
	view.queue_free()
	camera.queue_free()
	await process_frame
	quit(1 if failed else 0)



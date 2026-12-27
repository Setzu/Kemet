extends SceneTree
func _initialize():
	run.call_deferred()
func run():
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.set_simulation_speed(0.0)
	var sim = game.simulation
	var pos = game.player.global_position + Vector2(-380, 0)
	game.camera_controller.configure_bounds(sim.grid.get_world_pixel_rect(),pos,1.3)
	game.camera_controller.reset_smoothing()
	for i in range(8): await RenderingServer.frame_post_draw
	print(pos, game.camera_controller.get_screen_center_position())
	var center = sim.grid.world_to_cell(pos)
	for x in range(-4,5):
		for y in range(-3,4):
			sim.grid.set_terrain(center+Vector2i(x,y),WorldGrid.TERRAIN_WATER)
	sim.map_changed.emit()
	game.world_renderer._terrain.queue_redraw()
	for i in range(6):
		var p = pos + Vector2((i%3-1)*96, (i/3)*100-50)
		sim.river_logistics.boats[i] = {"id":i,"kind":[&"skiff",&"cargo_boat",&"barge"][i%3],"world_pos":p,"facing":Vector2.UP if i<3 else Vector2.DOWN,"state":1,"route_id":-1,"cargo":{}}
	game.world_renderer.queue_redraw()
	for i in range(6): await RenderingServer.frame_post_draw
	var pic = root.get_texture().get_image()
	pic.get_region(Rect2i(pic.get_size()/2 - Vector2i(250,160), Vector2i(500,320))).save_png("res://.godot/river_preview.png")
	game.queue_free()
	await create_timer(0.3).timeout
	quit()

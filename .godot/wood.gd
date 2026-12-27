extends SceneTree
func _initialize():
	run.call_deferred()
func run():
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.set_simulation_speed(0.0)
	var sim = game.simulation
	var pos
	for v in sim.world_gen.get_macro_veins():
		if v.item_id==&"raw_wood":
			pos=v.center*64
			break
	game.camera_controller.configure_bounds(sim.grid.get_world_pixel_rect(),pos,1.3)
	game.camera_controller.reset_smoothing()
	for i in range(10): await RenderingServer.frame_post_draw
	var img=root.get_texture().get_image()
	img.save_png("res://.godot/grove.png")
	img.resize(800,450)
	img.save_png("res://.godot/small_grove.png")
	game.queue_free()
	await create_timer(.2).timeout
	quit()

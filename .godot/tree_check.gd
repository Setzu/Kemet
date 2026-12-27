extends SceneTree
func _initialize():
	run.call_deferred()
func run():
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.set_simulation_speed(0.0)
	var sim = game.simulation
	var base = sim.world_gen.spawn_cell + Vector2i(6,0)
	for x in range(-1,10):
		for y in range(-2,4):
			var c=base+Vector2i(x,y)
			sim.sector_manager.set_cell_discovered(c,true)
			sim.grid.set_terrain(c,WorldGrid.TERRAIN_SAND)
			sim.grid.set_deposit(c,&"")
			sim.grid.remove_decor(c)
	sim.grid.set_deposit(base+Vector2i(2,0),&"raw_wood",1,1)
	var camp=sim.place_building(&"timber_camp",base,false,false,true)
	var nursery=sim.place_building(&"tree_nursery",base+Vector2i(4,0),false,false,true)
	nursery.add_input(&"water",12)
	for i in 145: sim.tick(0.5)
	print(sim.grid.saplings)
	game._selected_building_id=nursery.id
	game._sync_inspector()
	var pos=sim.grid.cell_to_world_center(base+Vector2i(4,1))
	game.camera_controller.configure_bounds(sim.grid.get_world_pixel_rect(),pos,1.3)
	game.camera_controller.reset_smoothing()
	for i in range(10): await RenderingServer.frame_post_draw
	var img=root.get_texture().get_image()
	img.save_png("res://.godot/nursery.png")
	img.resize(800,450)
	img.save_png("res://.godot/small_nursery.png")
	game.queue_free()
	await create_timer(.2).timeout
	quit()

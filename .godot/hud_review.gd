extends SceneTree
func _initialize():
	run.call_deferred()
func run():
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.set_simulation_speed(0)
	var s = game.simulation
	var hud = game.hud
	var b = BuildingInstance.new(9800,s.registry.get_building(&"brick_workshop"),Vector2i(12,12))
	s.buildings[b.id]=b
	b.input_storage={&"clay":5,&"water":7}
	b.output_storage={&"brick":4}
	s.unlocked_techs[&"advanced_workshops"]=true
	game._selected_building_id=b.id
	game._sync_inspector()
	await create_timer(4.0).timeout
	for mode in ["inspect","hud","research","economy","resources"]:
		if mode=="hud": game._selected_building_id=-1; game._sync_inspector()
		if mode in ["research","economy","resources"]: hud.call("set_"+mode+"_open",true)
		await create_timer(.38).timeout
		await RenderingServer.frame_post_draw
		var img=root.get_texture().get_image()
		img.save_png("res://.godot/hud_"+mode+".png")
		img.resize(800,450)
		img.save_png("res://.godot/small_"+mode+".png")
		if mode in ["research","economy","resources"]: hud.call("set_"+mode+"_open",false)
	game.queue_free()
	await create_timer(.3).timeout
	quit()

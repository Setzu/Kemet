extends SceneTree
func _initialize():
	run.call_deferred()

func run():
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.set_simulation_speed(0.0)
	var sim = game.simulation
	var pos = game.camera_controller.get_screen_center_position()
	var t = sim.threats
	var home = pos - Vector2(90, 0)
	t.bandit_camps[999] = {"id":999,"cell":sim.grid.world_to_cell(home),"world_pos":home,"discovered":true,"neutralized":false,"stolen_goods":{}}
	for i in range(4):
		var id = t.spawn_test_raid(999,pos + Vector2(200, 0),-1)
		t.bandit_raiders[id]["world_pos"] = pos + Vector2(-30 + 48*i,0)
		if i >= 2: t.bandit_raiders[id]["state"] = "retreating"
	game.world_renderer.queue_redraw()
	await process_frame
	await process_frame
	print("Raid test: ",t.bandit_raiders.size()," units, atlas ",game.world_renderer.RAIDER_WALK.get_size())
	game.queue_free()
	await create_timer(0.3).timeout
	quit()


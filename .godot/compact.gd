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
	hud._notif_bell_btn.pressed.emit()
	await create_timer(.4).timeout
	for count in [0,1,2,12,1,0]:
		s.notifications.active.clear()
		for i in count:
			s.notifications.active.append({"id":i,"message_fr":"Saison du Nil - An 9 - Saison seche."})
		hud._refresh_notifications_dropdown()
		hud._active_research_btn.text="Ma�onnerie 12%"
		hud._active_research_btn.show()
		await create_timer(.25).timeout
		print(count," ",hud._notif_panel.size," ",hud._notif_list_vbox.get_combined_minimum_size())
		var img=root.get_texture().get_image()
		img.save_png("res://.godot/compact%d.png"%count)
		img.resize(800,450)
		img.save_png("res://.godot/small_compact%d.png"%count)
	game.queue_free()
	await create_timer(.3).timeout
	quit()

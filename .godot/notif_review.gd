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
	hud._notif_bell_btn.pressed.emit()
	for mode in ["inspect","expanded","collapsed","restored"]:
		if mode=="expanded":
			game._selected_building_id=-1
			game._sync_inspector()
		if mode in ["collapsed","restored"]: hud._monument_collapse_btn.pressed.emit()
		await create_timer(.45).timeout
		var n=hud._notif_panel.get_rect()
		var m=hud._monument_card.get_rect()
		print(mode," ",m," ",n," ",hud._inspector_panel.get_rect())
		assert(n.position.y>=m.end.y+7 and (not hud._inspector_panel.visible or not n.intersects(hud._inspector_panel.get_rect())))
		root.get_texture().get_image().save_png("res://.godot/notif_"+mode+".png")
	game.queue_free()
	await create_timer(.3).timeout
	quit()

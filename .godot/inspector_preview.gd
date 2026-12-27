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
	var scroll = hud._insp_prod_section.get_parent()
	while not scroll is ScrollContainer: scroll=scroll.get_parent()
	for mode in ["recipe","upgrade","supply","warehouse"]:
		if mode=="supply": s.upgrade_building(b.id)
		if mode=="warehouse":
			b = BuildingInstance.new(9801,s.registry.get_building(&"warehouse"),Vector2i(16,12))
			s.buildings[b.id]=b
			game._selected_building_id=b.id
			for item in s.registry.get_all_item_ids(): b.input_storage[item]=15
		game._sync_inspector()
		for j in range(5): await RenderingServer.frame_post_draw
		var field = hud._insp_prod_section if mode=="recipe" else (hud._insp_stocks_label if mode=="warehouse" else hud._insp_upgrade_btn)
		scroll.scroll_vertical = int(scroll.scroll_vertical + field.global_position.y-scroll.global_position.y-6)
		for j in range(3): await RenderingServer.frame_post_draw
		var rect = Rect2i(hud._inspector_panel.get_global_rect())
		print(mode,rect," ",hud._insp_upgrade_cost_label.size)
		root.get_texture().get_image().get_region(rect).save_png("res://.godot/inspect_"+mode+".png")
	game.queue_free()
	await create_timer(0.3).timeout
	quit()

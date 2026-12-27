extends SceneTree
func _initialize():
	run.call_deferred()
func run():
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	var hud = game.hud
	hud.set_dock_category(&"defense")
	for i in range(5): await RenderingServer.frame_post_draw
	for id in [&"guard_post",&"armory"]:
		var anchor = hud._tool_buttons[id]
		hud._show_tool_tooltip(id,anchor)
		for j in range(4): await RenderingServer.frame_post_draw
		print(id, hud._tooltip_panel.get_global_rect(), " tabs ",hud._dock_cat_hbox.global_position.y," text ",hud._tooltip_label.text)
		root.get_texture().get_image().get_region(Rect2i(250,300,780,420)).save_png("res://.godot/tip_"+id+".png")
	game.queue_free()
	await create_timer(0.3).timeout
	quit()

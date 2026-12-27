extends SceneTree
func _initialize():
	run.call_deferred()
func run():
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	var hud = game.hud
	hud.set_dock_category(&"defense")
	for j in range(5): await process_frame
	var anchor = hud._tool_buttons[&"guard_post"]
	var largest = Vector2.ZERO
	for id in hud._tool_meta:
		hud._show_tool_tooltip(id,anchor)
		for j in range(3): await process_frame
		var r = hud._tooltip_panel.get_global_rect()
		largest = largest.max(r.size)
		if r.end.y > hud._dock_cat_hbox.global_position.y or r.size.x>310 or hud._tooltip_label.get_visible_line_count()<hud._tooltip_label.get_line_count():
			print("Check ", id," ",r)
	print("Cards ",hud._tool_meta.size()," max ",largest)
	game.queue_free()
	await create_timer(0.3).timeout
	quit()

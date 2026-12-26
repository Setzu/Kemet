extends SceneTree
func _initialize():
	capture.call_deferred()
func capture():
	var menu = load("res://scenes/ui/main_menu.tscn").instantiate()
	root.add_child(menu)
	for width in [1280,1680]:
		root.size = Vector2i(width,720)
		for n in range(6):
			await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/menu_%d.png" % width)
	menu.queue_free()
	await create_timer(0.3).timeout
	quit()

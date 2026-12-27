extends SceneTree
func _initialize():
	run.call_deferred()
func run():
	var menu = load("res://scenes/ui/main_menu.tscn").instantiate()
	root.add_child(menu)
	root.size = Vector2i(1672,941)
	for i in range(2):
		await create_timer(1.05).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/breeze_%d.png" % i)
	menu.queue_free()
	await create_timer(0.3).timeout
	quit()

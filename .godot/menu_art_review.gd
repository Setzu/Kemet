extends SceneTree
func _initialize():
	run.call_deferred()
func snap(id):
	await create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	var pic = root.get_texture().get_image()
	pic.save_png("res://.godot/royal_"+id+".png")
	pic.get_region(Rect2i(340,0,600,720)).save_png("res://.godot/crop_"+id+".png")
func run():
	var menu = load("res://scenes/ui/main_menu.tscn").instantiate()
	root.add_child(menu)
	await snap("home")
	menu._new_game_btn.pressed.emit()
	await snap("setup")
	menu._toggle_setup(false)
	menu.open_options()
	await snap("options")
	menu.queue_free()
	await process_frame
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.open_pause_menu()
	await snap("pause")
	var pause = game.hud._pause_menu
	pause._show_confirm("Quitter Kemet ?\nDes modifications n'ont pas été sauvegardées.",func():pass)
	await snap("confirm")
	game.queue_free()
	await create_timer(0.3).timeout
	quit()

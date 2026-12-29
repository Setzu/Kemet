extends SceneTree
func _initialize():
	run.call_deferred()
func run():
	root.get_node("SettingsManager").autosave_enabled = false
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main.set_simulation_speed(0)
	var hud = main.hud
	var guide = hud._ind_milestone_panel.find_child("GuideToggle",true,false)
	var mon = hud._monument_collapse_btn
	var mm = main.minimap
	mm.set_collapsed(false,false)
	var folder = "C:/Users/David/.codex/visualizations/2026/12/29/01a2bf2e-7b89-7721-a008-50e6b5fdae5f/frames_p5"
	DirAccess.make_dir_recursive_absolute(folder)
	hud._milestone_timer = 0.1
	for f in range(-15,210):
		match f:
			12:
				guide.pressed.emit()
				mon.pressed.emit()
			33:
				hud.update_player_inventory({&"brick":18},30)
				main.simulation.lifetime_produced[&"brick"] = 13
				hud._refresh_guide()
			55:
				guide.pressed.emit()
				mon.pressed.emit()
			78: mm.set_collapsed(true,false)
			101: mm.set_collapsed(false,false)
			124:
				hud.set_dock_category(&"production")
				hud.signal_research_complete()
				hud.show_toast("Recherche terminée")
			151:
				hud._pocket_toggle_btn.pressed.emit()
			185:
				hud._pocket_toggle_btn.pressed.emit()
				hud.set_dock_category(&"extraction")
		await RenderingServer.frame_post_draw
		if f>=0:
			root.get_texture().get_image().save_jpg(folder+"/%03d.jpg"%f,0.96)
		if f in [0,14,30,58,77,80,89,113]:
			print(f, hud._ind_milestone_panel.size,hud._monument_card.size,mm.size)
		await process_frame
	main.queue_free()
	await create_timer(0.5).timeout
	quit()

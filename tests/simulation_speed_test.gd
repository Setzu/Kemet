extends SceneTree

var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func press(main: Main, key: Key, shift := false) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	event.shift_pressed = shift
	main.get_viewport().push_input(event)
	event.pressed = false
	main.get_viewport().push_input(event)

func _run() -> void:
	var main: Main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.set_process(false)
	var sim := main.simulation
	var buttons := main.hud._speed_buttons
	print("Top bar minimum width: ", main.hud._top_bar_panel.get_combined_minimum_size().x)
	check(main.hud._top_bar_panel.get_combined_minimum_size().x <= 1256, "HUD fits 1280")
	for speed in [1.0, 2.0, 3.0]:
		buttons[speed].pressed.emit()
		var before := sim.sim_time
		main._process(0.1)
		check(is_equal_approx(sim.sim_time - before, speed * 0.1), "Simulation rate")
		check(buttons[speed].theme_type_variation == &"SpeedBtnActive", "Active speed")
	press(main, KEY_SPACE)
	var frozen := sim.sim_time
	main._process(0.2)
	check(sim.sim_time == frozen and not main.hud.is_pause_menu_open(), "Active pause")
	press(main, KEY_2, true)
	check(main.sim_speed_scale == 0.0, "Shift preserves pause")
	var site := sim.place_building(DataRegistry.BUILDING_MASTABA, sim.world_gen.mastaba_origin, false, false, true)
	check(site != null, "Construction during pause")
	main.open_pause_menu()
	press(main, KEY_1)
	main.close_pause_menu()
	check(main.sim_speed_scale == 0.0, "Menu preserves pause")
	buttons[0.0].pressed.emit()
	check(main.sim_speed_scale == 3.0, "Resume last speed")
	press(main, KEY_2)
	check(main.sim_speed_scale == 2.0, "Keyboard speed")
	main.queue_free()
	await process_frame
	print("Simulation speed failures: ", failures)
	quit(1 if failures else 0)

extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var menu := (load("res://scenes/ui/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	var ui := root.get_node("UiSoundPlayer") as UiAudio
	var player := ui._players[&"hover"]
	var bus := AudioServer.get_bus_index("SFX")
	var capture := AudioEffectCapture.new()
	AudioServer.add_bus_effect(bus,capture,0)
	await create_timer(0.35).timeout
	var ok := absf(player.stream.get_length()-0.17)<0.02 and player.bus == &"SFX"
	print("Duration ",player.stream.get_length()," SFX dB ",AudioServer.get_bus_volume_db(bus)," muted ",AudioServer.is_bus_mute(bus))
	for btn in menu._home.get_children():
		if not btn is Button or btn.disabled: continue
		var prev := int(ui._last_played.get(&"hover",-1))
		capture.clear_buffer()
		var ev := InputEventMouseMotion.new()
		ev.position = btn.get_global_rect().get_center()
		ev.global_position = ev.position
		root.push_input(ev,true)
		await create_timer(0.085).timeout
		var peak := 0.0
		for frame in capture.get_buffer(capture.get_frames_available()):
			peak = maxf(peak,frame.length())
		print(btn.text," peak ",peak," triggered ",int(ui._last_played.get(&"hover",-1))>prev)
		ok = ok and int(ui._last_played.get(&"hover",-1))>prev and peak>0.001
		await create_timer(0.13).timeout
	AudioServer.remove_bus_effect(bus,0)
	menu.queue_free()
	await create_timer(0.6).timeout
	await process_frame
	quit(0 if ok else 1)

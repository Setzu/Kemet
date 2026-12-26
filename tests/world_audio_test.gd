extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var game := load("res://scenes/main.tscn").instantiate() as Main
	root.add_child(game)
	await process_frame
	var audio := game._sounds
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/audio/sfx/world/elevenlabs.json"))
	var failures := []
	for cue in catalog:
		var record: Dictionary = catalog[cue]
		var voice := audio._voice(cue, record.loop)
		if voice == null:
			failures.append(cue)
			continue
		if absf(voice.stream.get_length() - record.seconds) > 0.16 or voice.stream.loop != record.loop:
			failures.append(cue)
		if record.loop and cue != "cart_roll" and game.simulation.registry.get_building(cue) == null:
			failures.append("Unknown building " + cue)
		voice.free()
	if catalog.size() != 102: failures.append("catalog")
	game.player.gathered.emit(&"papyrus_reed")
	game.simulation.decor_cleared.emit(Vector2i.ZERO, &"palm", Vector2.ZERO)
	if not audio.cooldown.has("gather_reed") or not audio.cooldown.has("decor"):
		failures.append("signals")
	game.camera_controller.zoom = Vector2.ONE
	var origin := game.simulation.grid.world_to_cell(game.camera_controller.get_screen_center_position())
	for cue in ["bakery", "sawmill", "grain_mill", "brick_workshop"]:
		var id := 100000 + game.simulation.buildings.size()
		var b := BuildingInstance.new(id, game.simulation.registry.get_building(cue), origin)
		b.is_working = true
		game.simulation.buildings[id] = b
	audio.refresh = 0
	audio.update_world(0.5, false)
	if audio.targets.size() != 3: failures.append("loop cap")
	audio.update_world(0.5, true)
	if not audio.loops.is_empty(): failures.append("pause fade")
	game.queue_free()
	await create_timer(0.3).timeout
	print("World audio: ", catalog.size(), " checked, failures: ", failures)
	quit(0 if failures.is_empty() else 1)


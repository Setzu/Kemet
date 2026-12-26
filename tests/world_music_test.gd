extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var music := preload("res://scripts/view/world_music.gd").new()
	root.add_child(music)
	var errors := []
	music.advance(60, true)
	music.advance(10, false)
	if music.playing: errors.append("initial silence")
	music.advance(16, false)
	var first := music.stream
	if not music.playing or music.bus != &"Music": errors.append("start")
	music.advance(2, true)
	await create_timer(0.1).timeout
	if not music.stream_paused: errors.append("pause")
	music.advance(2, false)
	if music.stream_paused or not music.playing or music.stream != first: errors.append("resume")
	music.seek(first.get_length() - 0.3)
	await create_timer(0.8).timeout
	if music.playing or music._wait < 90 or music._wait > 180: errors.append("end")
	music.advance(200, true)
	music.advance(89, false)
	if music.playing: errors.append("rest")
	music.advance(92, false)
	if not music.playing or music.stream == first: errors.append("rotation")
	music.stop()
	music.queue_free()
	await create_timer(0.3).timeout
	print("Music test failures: ", errors)
	quit(0 if errors.is_empty() else 1)


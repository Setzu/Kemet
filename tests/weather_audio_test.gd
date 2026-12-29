extends SceneTree

const Ambient := preload("res://scripts/view/ambient_audio.gd")
const Env := preload("res://scripts/core/systems/environment_system.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var sim := SimulationEngine.new()
	sim.setup_starting_map(1337)
	var camera := Camera2D.new()
	root.add_child(camera)
	var mix := Ambient.new()
	root.add_child(mix)
	mix.set_process(false)
	var failures := []
	var env := sim.environment
	var cues := {Env.EventKind.FAVORABLE_WINDS:"wind", Env.EventKind.SANDSTORM:"storm", Env.EventKind.BUMPER_HARVEST:"harvest", Env.EventKind.MERCHANT_CARAVAN:"caravan", Env.EventKind.NONE:"flood"}
	for event in cues:
		var key: String = cues[event]
		env.active_event = event
		env.current_season = Env.Season.FLOOD
		mix._targets = {"desert":0.8,"nile":1.0}
		mix._mix_weather(env)
		var layer: Ambient.Layer = mix._layers[key]
		mix._process(2.0)
		var voice := layer.voices[layer.current]
		if not voice.playing or voice.bus != &"SFX" or absf(voice.stream.get_length()-12.0)>0.1: failures.append(key)
		print(key," ",voice.stream.get_length(),"s, level ",layer.level)
		voice.seek(11.6)
		await create_timer(0.1).timeout
		mix._process(0.1)
		if voice == layer.voices[layer.current] or not layer.voices[layer.current].playing: failures.append(key+" loop")
		env.active_event = Env.EventKind.NONE
		env.current_season = Env.Season.DRY
		mix.update_world(1.0,sim,camera,false)
		mix._process(2.0)
		if layer.level != 0.0: failures.append(key+" fade")
	env.active_event = Env.EventKind.SANDSTORM
	mix.update_world(1.0,sim,camera,true)
	if not is_equal_approx(mix._targets.storm,0.225): failures.append("pause")
	mix.queue_free()
	camera.queue_free()
	await create_timer(0.35).timeout
	print("Weather audio failures ",failures)
	quit(0 if failures.is_empty() else 1)

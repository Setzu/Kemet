extends Node

# Per-take gain in dB, based on the measured levels of the original WAVs.
const GAINS := {
	"desert": [3, 2],
	"night": [0],
	"nile": [-13, -10],
	"palm": [1],
	"reeds": [7, 6],
	"village": [5, 4, 4, 2],
	"industry": [3, 0],
	"birds": [9],
	"wind": [10],
	"storm": [4],
	"flood": [-12],
	"harvest": [4],
	"caravan": [8],
}
const PATH := "res://assets/audio/sfx/ambience/amb_%s_%02d.wav"
const FADE := 0.65

var _layers := {}
var _targets := {"desert": 0.75}
var _bird: AudioStreamPlayer
var _bird_delay := 12.0
var _daylight := 1.0
var _refresh := 0.0
var _rng := RandomNumberGenerator.new()


class Layer:
	var voices: Array[AudioStreamPlayer] = []
	var clips: Array[AudioStream] = []
	var voice_gains := [0.0, 0.0]
	var take := 0
	var current := 0
	var level := 0.0

	func update(delta: float, target: float, gains: Array) -> void:
		level = move_toward(level, target, delta * 0.55)
		if level == 0.0:
			for voice in voices:
				if voice.playing:
					voice.stop()
			return
		var active := voices[current]
		if not active.playing or active.stream.get_length() - active.get_playback_position() <= FADE:
			current = 1 - current
			active = voices[current]
			active.stream = clips[take]
			voice_gains[current] = gains[take]
			active.volume_db = -80
			active.play()
			take = (take + 1) % clips.size()
		for i in 2:
			var voice := voices[i]
			if not voice.playing:
				continue
			var pos := voice.get_playback_position()
			var envelope := clampf(minf(pos, voice.stream.get_length() - pos) / FADE, 0.0, 1.0)
			voice.volume_db = voice_gains[i] + linear_to_db(maxf(0.0001, level * sqrt(envelope)))


func _voice() -> AudioStreamPlayer:
	var voice := AudioStreamPlayer.new()
	voice.bus = &"SFX"
	add_child(voice)
	return voice


func _ready() -> void:
	_rng.randomize()
	for key in GAINS:
		if key == "birds":
			_bird = _voice()
			_bird.stream = load(PATH % [key, 1])
			continue
		var layer := Layer.new()
		for i in GAINS[key].size():
			layer.clips.append(load(PATH % [key, i + 1]))
		layer.take = _rng.randi_range(0, layer.clips.size() - 1)
		layer.voices.assign([_voice(), _voice()])
		_layers[key] = layer


func _exit_tree() -> void:
	for voice: AudioStreamPlayer in get_children():
		voice.stop()
		voice.stream = null


func _process(delta: float) -> void:
	for key in _layers:
		_layers[key].update(delta, _targets.get(key, 0.0), GAINS[key])
	var river: Layer = _layers["nile"]
	_bird.volume_db = GAINS["birds"][0] + linear_to_db(maxf(0.0001, river.level * _daylight))
	if river.level > 0.35 and _daylight > 0.5:
		_bird_delay -= delta
		if _bird_delay <= 0.0:
			_bird.play()
			_bird_delay = _rng.randf_range(24.0, 55.0)


func update_world(delta: float, sim: SimulationEngine, camera: Camera2D, paused: bool) -> void:
	_refresh -= delta
	if _refresh > 0:
		return
	_refresh = 0.25
	var grid := sim.grid
	var center := grid.world_to_cell(camera.get_screen_center_position())
	var radius := clampi(roundi(8.0 / camera.zoom.x), 6, 14)
	_targets = {"desert": 0.85}
	for y in range(-radius, radius + 1):
		for x in range(-radius, radius + 1):
			var cell := center + Vector2i(x, y)
			var weight := 1.0 - smoothstep(1.0, float(radius), cell.distance_to(center))
			if weight <= 0 or not grid.is_in_bounds(cell) or not sim.sector_manager.is_cell_discovered(cell):
				continue
			if grid.is_water(cell):
				_raise("nile", weight)
			if grid.get_deposit(cell) == DataRegistry.ITEM_PAPYRUS_REED:
				_raise("reeds", weight)
			if grid.get_decor_kind(cell) == &"palm" or grid.get_deposit(cell) == &"dates":
				_raise("palm", weight)
			if grid.has_building(cell):
				var building: BuildingInstance = sim.buildings.get(grid.get_building_id_at(cell))
				if building == null or building.is_under_construction or building.is_paused:
					continue
				match building.data.category:
					BuildingData.Category.HOUSING:
						_raise("village", weight)
					BuildingData.Category.PRODUCTION, BuildingData.Category.EXTRACTION:
						_raise("industry", weight)
	_targets["desert"] -= 0.45 * float(_targets.get("nile", 0.0))
	_mix_day_night(sim.night_strength())
	_mix_weather(sim.environment)
	if paused:
		for key in _targets:
			_targets[key] *= 0.25


func _mix_day_night(night: float) -> void:
	# Equal-power crossfade. Keep some dry wind beneath the insects.
	_daylight = cos(night * PI * 0.5)
	_targets["night"] = 0.8 * sin(night * PI * 0.5)
	_targets["desert"] *= lerpf(0.22, 1.0, _daylight)
	for key in ["village", "industry"]:
		if _targets.has(key):
			_targets[key] *= lerpf(0.4, 1.0, _daylight)


func _mix_weather(env: EnvironmentSystem) -> void:
	# River noise follows the camera. Weather uses real-time fades at every game speed.
	var river := float(_targets.get("nile", 0.0))
	var flow := 0.0
	match env.current_season:
		EnvironmentSystem.Season.RISING: flow = 0.38
		EnvironmentSystem.Season.FLOOD: flow = 0.95
		EnvironmentSystem.Season.RECEDING: flow = 0.27
	if river > 0.0 and flow > 0.0:
		_targets["flood"] = river * flow
		_targets["nile"] = river * (1.0 - 0.55 * flow)
	match env.active_event:
		EnvironmentSystem.EventKind.FAVORABLE_WINDS:
			_targets["wind"] = 0.92
			_targets["desert"] *= 0.45
		EnvironmentSystem.EventKind.SANDSTORM:
			for key in ["desert", "night", "palm", "reeds", "nile", "flood"]:
				if _targets.has(key):
					_targets[key] *= 0.35
			_targets["storm"] = 0.9
		EnvironmentSystem.EventKind.BUMPER_HARVEST:
			_targets["harvest"] = 0.75
		EnvironmentSystem.EventKind.MERCHANT_CARAVAN:
			_targets["caravan"] = 0.72


func _raise(key: String, weight: float) -> void:
	_targets[key] = maxf(_targets.get(key, 0.0), weight)

extends AudioStreamPlayer

const TRACKS := [
	preload("res://assets/audio/music/aube_sur_le_nil.ogg"),
	preload("res://assets/audio/music/la_cour_des_artisans.ogg"),
]
const MIX_DB := [-15.0, -13.0]

var _rng := RandomNumberGenerator.new()
var _index := -1
var _wait := 0.0
var _presence := 1.0


func _ready() -> void:
	bus = &"Music"
	_wait = _rng.randf_range(12.0, 25.0)
	finished.connect(_rest)


func _rest() -> void:
	_wait = _rng.randf_range(90.0, 180.0)


# Main supplies real frame time so fast-forward never shortens musical rests.
func advance(delta: float, paused: bool) -> void:
	if _wait > 0.0:
		if paused:
			return
		_wait -= delta
		if _wait > 0.0:
			return
		_index = _rng.randi_range(0, TRACKS.size() - 1) if _index < 0 else (_index + 1) % TRACKS.size()
		stream = TRACKS[_index]
		volume_db = -80.0
		_presence = 1.0
		play()
		return

	_presence = move_toward(_presence, 0.0 if paused else 1.0, delta / 1.5)
	stream_paused = _presence <= 0.0
	var elapsed := get_playback_position()
	var envelope := smoothstep(0.0, 3.0, elapsed) * smoothstep(0.0, 6.0, stream.get_length() - elapsed)
	volume_db = MIX_DB[_index] + linear_to_db(maxf(0.0001, envelope * _presence))

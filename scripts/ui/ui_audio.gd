class_name UiAudio
extends Node

const CURSOR_ARROW := preload("res://assets/icons/ui/cursor_arrow.png")
const CURSOR_POINTER := preload("res://assets/icons/ui/cursor_pointer.png")

# Gain in dB, leading silence to skip in seconds, priority within one UI action.
const CUES := {
	&"hover": Vector3(-6, 0.0, 1),
	&"click": Vector3(-9, 0.077, 2),
	&"toggle": Vector3(5, 0.080, 3),
	&"close": Vector3(-6, 0.105, 4),
	&"open": Vector3(15, 0.0, 5),
	&"focus": Vector3(-2, 0.0, 6),
	&"speed": Vector3(-12, 0.110, 7),
	&"pause": Vector3(-12, 0.010, 8),
	&"resume": Vector3(-7, 0.010, 8),
	&"confirm": Vector3(-10, 0.015, 9),
	&"save": Vector3(-6, 0.0, 10),
	&"load": Vector3(6, 0.0, 10),
	&"denied": Vector3(-9, 0.0, 11),
	&"notif_bell": Vector3(-5, 0.0, 12),
	&"monument_fanfare": Vector3(-3, 0.0, 14),
}

static var _instance: UiAudio
var _players: Dictionary[StringName, AudioStreamPlayer] = {}
var _pending: StringName = &""
var _last_played: Dictionary = {}


func _ready() -> void:
	_instance = self
	process_mode = Node.PROCESS_MODE_ALWAYS
	for cue in CUES:
		var player := AudioStreamPlayer.new()
		player.name = cue
		var mp3_path := "res://assets/audio/sfx/ui/ui_%s.mp3" % cue
		var wav_path := "res://assets/audio/sfx/ui/ui_%s.wav" % cue
		player.stream = load(mp3_path) if ResourceLoader.exists(mp3_path) else load(wav_path)
		player.bus = &"SFX"
		player.volume_db = CUES[cue].x
		add_child(player)
		_players[cue] = player
	get_tree().node_added.connect(_watch_control)
	_apply_custom_cursors()


func _apply_custom_cursors() -> void:
	if DisplayServer.get_name() == "headless":
		return
	Input.set_custom_mouse_cursor(CURSOR_ARROW, Input.CURSOR_ARROW, Vector2(1, 1))
	Input.set_custom_mouse_cursor(CURSOR_POINTER, Input.CURSOR_POINTING_HAND, Vector2(2, 2))


func _watch_control(node: Node) -> void:
	if node is BaseButton:
		if (node as Control).mouse_default_cursor_shape == Control.CURSOR_ARROW:
			(node as Control).mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var pressed := _button_pressed.bind(node)
		if not node.pressed.is_connected(pressed):
			node.pressed.connect(pressed)
			node.mouse_entered.connect(_hover.bind(node))
	elif node is Slider and not node.drag_ended.is_connected(_slider_released):
		node.drag_ended.connect(_slider_released)


func _button_pressed(button: BaseButton) -> void:
	play(&"toggle" if button.toggle_mode else &"click")


func _hover(button: BaseButton) -> void:
	if not button.disabled and Input.get_mouse_button_mask() == 0:
		play(&"hover")


func _slider_released(changed: bool) -> void:
	if changed:
		play(&"toggle")


static func play(cue: StringName) -> void:
	if not is_instance_valid(_instance):
		return
	# A specific action takes precedence over the generic button click.
	if _instance._pending == &"":
		_instance._flush.call_deferred()
	elif CUES[cue].z <= CUES[_instance._pending].z:
		return
	_instance._pending = cue


func _flush() -> void:
	var cue := _pending
	_pending = &""
	var now := Time.get_ticks_msec()
	var cooldown := 95 if cue == &"hover" else (450 if cue in [&"notif_bell", &"monument_fanfare"] else (200 if cue in [&"focus", &"denied"] else 45))
	if now - int(_last_played.get(cue, -1000)) < cooldown:
		return
	if cue == &"hover" and now - int(_last_played.get(&"action", -1000)) < 180:
		return
	if cue != &"hover":
		_last_played[&"action"] = now
		_players[&"hover"].stop()
	_last_played[cue] = now
	_players[cue].play(CUES[cue].y)

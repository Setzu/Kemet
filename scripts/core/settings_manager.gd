extends Node

signal settings_changed()

const DEFAULT_SETTINGS_PATH: String = "user://settings.cfg"

var fullscreen: bool = false
var master_volume: float = 0.85
var music_volume: float = 0.70
var sfx_volume: float = 0.85
var camera_pan_speed: float = 640.0
var autosave_enabled: bool = true
var minimap_collapsed: bool = false

# Session transition flags set by MainMenu before loading scenes/main.tscn.
var pending_load_save: bool = false
var pending_world_seed: int = 0


func _ready() -> void:
	_ensure_audio_buses()
	load_settings()
	apply_all_settings()


func _ensure_audio_buses() -> void:
	for bus_name in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			var idx := AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")


func load_settings(path: String = DEFAULT_SETTINGS_PATH) -> bool:
	var cfg := ConfigFile.new()
	var err := cfg.load(path)
	if err != OK:
		return false

	fullscreen = bool(cfg.get_value("display", "fullscreen", false))
	master_volume = clampf(float(cfg.get_value("audio", "master_volume", 0.85)), 0.0, 1.0)
	music_volume = clampf(float(cfg.get_value("audio", "music_volume", 0.70)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", 0.85)), 0.0, 1.0)
	camera_pan_speed = clampf(float(cfg.get_value("camera", "pan_speed", 640.0)), 320.0, 1100.0)
	autosave_enabled = bool(cfg.get_value("gameplay", "autosave_enabled", true))
	minimap_collapsed = bool(cfg.get_value("interface", "minimap_collapsed", false))
	return true


func save_settings(path: String = DEFAULT_SETTINGS_PATH) -> bool:
	var cfg := ConfigFile.new()
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("camera", "pan_speed", camera_pan_speed)
	cfg.set_value("gameplay", "autosave_enabled", autosave_enabled)
	cfg.set_value("interface", "minimap_collapsed", minimap_collapsed)
	return cfg.save(path) == OK


func apply_all_settings() -> void:
	_apply_display()
	_apply_audio()
	settings_changed.emit()


func set_fullscreen(enabled: bool) -> void:
	fullscreen = enabled
	_apply_display()
	settings_changed.emit()


func set_master_volume(val: float) -> void:
	master_volume = clampf(val, 0.0, 1.0)
	_apply_bus_volume("Master", master_volume)
	settings_changed.emit()


func set_music_volume(val: float) -> void:
	music_volume = clampf(val, 0.0, 1.0)
	_apply_bus_volume("Music", music_volume)
	settings_changed.emit()


func set_sfx_volume(val: float) -> void:
	sfx_volume = clampf(val, 0.0, 1.0)
	_apply_bus_volume("SFX", sfx_volume)
	settings_changed.emit()


func set_camera_pan_speed(val: float) -> void:
	camera_pan_speed = clampf(val, 320.0, 1100.0)
	settings_changed.emit()


func set_autosave_enabled(enabled: bool) -> void:
	autosave_enabled = enabled
	settings_changed.emit()


# UI-only preference: no settings_changed emission (nothing else depends on it).
func set_minimap_collapsed(collapsed: bool) -> void:
	minimap_collapsed = collapsed


func _apply_display() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var target_mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != target_mode:
		DisplayServer.window_set_mode(target_mode)


func _apply_audio() -> void:
	_ensure_audio_buses()
	_apply_bus_volume("Master", master_volume)
	_apply_bus_volume("Music", music_volume)
	_apply_bus_volume("SFX", sfx_volume)


func _apply_bus_volume(bus_name: String, linear_val: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	var muted := linear_val <= 0.001
	AudioServer.set_bus_mute(idx, muted)
	if not muted:
		AudioServer.set_bus_volume_db(idx, linear_to_db(linear_val))

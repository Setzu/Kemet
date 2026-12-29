extends Node

signal settings_changed()

const DEFAULT_SETTINGS_PATH: String = "user://settings.cfg"
const DEFAULT_PINNED_RESOURCES: Array[StringName] = [
	&"brick",
	&"cut_stone",
	&"planks",
	&"papyrus_scroll",
	&"ration",
	&"bronze_ingot",
	&"gold_bar",
]

const DISPLAY_WINDOWED: int = 0
const DISPLAY_BORDERLESS: int = 1
const DISPLAY_EXCLUSIVE: int = 2

const UI_SCALE_MIN: float = 0.85
const UI_SCALE_MAX: float = 1.25

const KEYBINDING_ORDER: Array[StringName] = [
	&"move_up",
	&"move_down",
	&"move_left",
	&"move_right",
	&"interact",
	&"research",
	&"economy",
	&"inventory",
	&"focus_monument",
	&"pipette",
	&"minimap",
	&"relocate",
	&"demolish",
	&"help",
]

const DEFAULT_KEYBINDINGS: Dictionary = {
	&"move_up": KEY_Z,
	&"move_down": KEY_S,
	&"move_left": KEY_Q,
	&"move_right": KEY_D,
	&"interact": KEY_E,
	&"research": KEY_R,
	&"economy": KEY_G,
	&"inventory": KEY_I,
	&"focus_monument": KEY_H,
	&"pipette": KEY_P,
	&"minimap": KEY_N,
	&"relocate": KEY_M,
	&"demolish": KEY_X,
	&"help": KEY_F1,
}

const KEYBINDING_LABELS_FR: Dictionary = {
	&"move_up": "Haut (déplacement)",
	&"move_down": "Bas (déplacement)",
	&"move_left": "Gauche (déplacement)",
	&"move_right": "Droite (déplacement)",
	&"interact": "Interagir / Récolter",
	&"research": "Arbre des technologies",
	&"economy": "Tableau de bord impérial",
	&"inventory": "Inventaire des ressources",
	&"focus_monument": "Centrer sur le Monument",
	&"pipette": "Pipette (copier bâtiment)",
	&"minimap": "Afficher / Masquer minicarte",
	&"relocate": "Déplacer bâtiment / Monument",
	&"demolish": "Outil de démolition",
	&"help": "Aide & Raccourcis",
}

var fullscreen: bool = false
var window_mode: int = DISPLAY_WINDOWED
var ui_scale: float = 1.0
var language: String = "fr"
var master_volume: float = 0.85
var music_volume: float = 0.70
var sfx_volume: float = 0.85
var audio_alerts := true
var camera_pan_speed: float = 640.0
var autosave_enabled: bool = true
var minimap_collapsed: bool = false
var pinned_resources: Array[StringName] = DEFAULT_PINNED_RESOURCES.duplicate()
var keybindings: Dictionary = DEFAULT_KEYBINDINGS.duplicate()

# Session transition flags set by MainMenu before loading scenes/main.tscn.
var pending_load_save: bool = false
var pending_world_seed: int = 0
var pending_map_profile: StringName = &"classic"
var pending_game_mode: Dictionary = {}
var pending_tutorial_mode: bool = false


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
	var default_wm := DISPLAY_BORDERLESS if fullscreen else DISPLAY_WINDOWED
	window_mode = clampi(int(cfg.get_value("display", "window_mode", default_wm)), DISPLAY_WINDOWED, DISPLAY_EXCLUSIVE)
	fullscreen = window_mode != DISPLAY_WINDOWED
	ui_scale = clampf(float(cfg.get_value("display", "ui_scale", 1.0)), UI_SCALE_MIN, UI_SCALE_MAX)
	var saved_lang := str(cfg.get_value("interface", "language", "fr")).to_lower()
	language = "en" if saved_lang.begins_with("en") else "fr"
	master_volume = clampf(float(cfg.get_value("audio", "master_volume", 0.85)), 0.0, 1.0)
	music_volume = clampf(float(cfg.get_value("audio", "music_volume", 0.70)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", 0.85)), 0.0, 1.0)
	audio_alerts = bool(cfg.get_value("audio", "alerts", true))
	camera_pan_speed = clampf(float(cfg.get_value("camera", "pan_speed", 640.0)), 320.0, 1100.0)
	autosave_enabled = bool(cfg.get_value("gameplay", "autosave_enabled", true))
	minimap_collapsed = bool(cfg.get_value("interface", "minimap_collapsed", false))
	var saved_pins: Variant = cfg.get_value("interface", "pinned_resources", [])
	if saved_pins is Array and not (saved_pins as Array).is_empty():
		pinned_resources.clear()
		for p in (saved_pins as Array):
			var sn := StringName(str(p))
			if sn != &"" and not pinned_resources.has(sn):
				pinned_resources.append(sn)
	else:
		pinned_resources = DEFAULT_PINNED_RESOURCES.duplicate()

	keybindings = DEFAULT_KEYBINDINGS.duplicate()
	for action in KEYBINDING_ORDER:
		var saved_kc := int(cfg.get_value("controls", String(action), int(DEFAULT_KEYBINDINGS[action])))
		if saved_kc > 0:
			keybindings[action] = saved_kc
	return true


func save_settings(path: String = DEFAULT_SETTINGS_PATH) -> bool:
	var cfg := ConfigFile.new()
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.set_value("display", "window_mode", window_mode)
	cfg.set_value("display", "ui_scale", snappedf(ui_scale, 0.01))
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("audio", "alerts", audio_alerts)
	cfg.set_value("camera", "pan_speed", camera_pan_speed)
	cfg.set_value("gameplay", "autosave_enabled", autosave_enabled)
	cfg.set_value("interface", "minimap_collapsed", minimap_collapsed)
	cfg.set_value("interface", "language", language)
	var pin_strs: Array[String] = []
	for p in pinned_resources:
		pin_strs.append(String(p))
	cfg.set_value("interface", "pinned_resources", pin_strs)
	for action in KEYBINDING_ORDER:
		cfg.set_value("controls", String(action), int(keybindings.get(action, DEFAULT_KEYBINDINGS[action])))
	return cfg.save(path) == OK


func apply_all_settings() -> void:
	_apply_display()
	_apply_ui_scale()
	_apply_language()
	_apply_audio()
	settings_changed.emit()


func set_language(lang: String) -> void:
	var norm := "en" if lang.to_lower().begins_with("en") else "fr"
	if language == norm:
		return
	language = norm
	_apply_language()
	settings_changed.emit()


func _apply_language() -> void:
	TranslationServer.set_locale(language)


func set_fullscreen(enabled: bool) -> void:
	fullscreen = enabled
	window_mode = DISPLAY_BORDERLESS if enabled else DISPLAY_WINDOWED
	_apply_display()
	settings_changed.emit()


func set_window_mode(mode: int) -> void:
	window_mode = clampi(mode, DISPLAY_WINDOWED, DISPLAY_EXCLUSIVE)
	fullscreen = window_mode != DISPLAY_WINDOWED
	_apply_display()
	settings_changed.emit()


func set_ui_scale(scale_val: float) -> void:
	ui_scale = clampf(snappedf(scale_val, 0.05), UI_SCALE_MIN, UI_SCALE_MAX)
	_apply_ui_scale()
	settings_changed.emit()


func get_key_for_action(action: StringName) -> int:
	return int(keybindings.get(action, DEFAULT_KEYBINDINGS.get(action, KEY_NONE)))


func set_key_for_action(action: StringName, keycode: int) -> void:
	if not DEFAULT_KEYBINDINGS.has(action) or keycode <= 0 or keycode == KEY_ESCAPE:
		return
	keybindings[action] = keycode
	settings_changed.emit()


func apply_keyboard_layout(layout_id: StringName) -> void:
	if layout_id == &"qwerty":
		keybindings[&"move_up"] = KEY_W
		keybindings[&"move_down"] = KEY_S
		keybindings[&"move_left"] = KEY_A
		keybindings[&"move_right"] = KEY_D
	else:
		keybindings[&"move_up"] = KEY_Z
		keybindings[&"move_down"] = KEY_S
		keybindings[&"move_left"] = KEY_Q
		keybindings[&"move_right"] = KEY_D
	settings_changed.emit()


func reset_keybindings() -> void:
	keybindings = DEFAULT_KEYBINDINGS.duplicate()
	settings_changed.emit()


func is_action_key_pressed(action: StringName) -> bool:
	var primary := get_key_for_action(action)
	if primary != KEY_NONE and Input.is_key_pressed(primary):
		return true
	match action:
		&"move_up":
			return Input.is_key_pressed(KEY_UP)
		&"move_down":
			return Input.is_key_pressed(KEY_DOWN)
		&"move_left":
			return Input.is_key_pressed(KEY_LEFT)
		&"move_right":
			return Input.is_key_pressed(KEY_RIGHT)
	return false


func matches_action_key(action: StringName, keycode: int) -> bool:
	if keycode == get_key_for_action(action):
		return true
	match action:
		&"focus_monument":
			return keycode == KEY_HOME
		&"demolish":
			return keycode == KEY_0 or keycode == KEY_DELETE
	return false


static func get_key_display_name(keycode: int) -> String:
	if keycode <= 0:
		return "—"
	var s := OS.get_keycode_string(keycode)
	return s if not s.is_empty() else str(keycode)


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


func is_resource_pinned(item_id: StringName) -> bool:
	return pinned_resources.has(item_id)


func set_resource_pinned(item_id: StringName, pinned: bool) -> void:
	if item_id == &"":
		return
	if pinned:
		if not pinned_resources.has(item_id):
			pinned_resources.append(item_id)
	else:
		pinned_resources.erase(item_id)


func toggle_resource_pinned(item_id: StringName) -> bool:
	var now_pinned := not is_resource_pinned(item_id)
	set_resource_pinned(item_id, now_pinned)
	save_settings()
	return now_pinned


func reset_pinned_resources() -> void:
	pinned_resources = DEFAULT_PINNED_RESOURCES.duplicate()
	save_settings()


func _apply_display() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var target_mode := DisplayServer.WINDOW_MODE_WINDOWED
	if window_mode == DISPLAY_BORDERLESS:
		target_mode = DisplayServer.WINDOW_MODE_FULLSCREEN
	elif window_mode == DISPLAY_EXCLUSIVE:
		target_mode = DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	if DisplayServer.window_get_mode() != target_mode:
		DisplayServer.window_set_mode(target_mode)


func _apply_ui_scale() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var win := get_window()
	if win != null and not is_equal_approx(win.content_scale_factor, ui_scale):
		win.content_scale_factor = ui_scale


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

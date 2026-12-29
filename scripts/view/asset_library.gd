class_name AssetLibrary
extends RefCounted

const WORKER_SHEET_PATH: String = "res://assets/sprites/worker/worker_spritesheet.png"
const RESOURCE_ICON_DIR: String = "res://assets/icons/resources/"
const TECH_ICON_DIR: String = "res://assets/icons/techs/"
const BUILDING_SPRITE_DIR: String = "res://assets/sprites/buildings/"
const TILE_DIR: String = "res://assets/tiles/"
const UI_ICON_DIR: String = "res://assets/icons/ui/"

const WORKER_COLS: int = 4
const WORKER_ROWS: int = 5
const WORKER_ROW_WALK: int = 0
const WORKER_ROW_CARRY: int = 1
const WORKER_ROW_MINE: int = 2
const WORKER_ROW_BUILDER_WALK: int = 3
const WORKER_ROW_BUILD: int = 4

static var _worker_sheet: Texture2D = null
static var _worker_sheet_loaded: bool = false
static var _resource_icons: Dictionary = {} # StringName -> Texture2D (or null)
static var _tech_icons: Dictionary = {} # StringName -> Texture2D (or null)
static var _building_sprites: Dictionary = {} # StringName -> Texture2D (or null)
static var _tile_textures: Dictionary = {} # StringName -> Texture2D (or null)
static var _ui_icons: Dictionary = {} # StringName -> Texture2D (or null)


static func get_worker_spritesheet() -> Texture2D:
	if not _worker_sheet_loaded:
		_worker_sheet_loaded = true
		if ResourceLoader.exists(WORKER_SHEET_PATH):
			_worker_sheet = load(WORKER_SHEET_PATH) as Texture2D
	return _worker_sheet


static func get_worker_frame_region(row: int, col: int) -> Rect2:
	var sheet := get_worker_spritesheet()
	if sheet == null:
		return Rect2()
	var fw := float(sheet.get_width()) / float(WORKER_COLS)
	var fh := float(sheet.get_height()) / float(WORKER_ROWS)
	var r := clampi(row, 0, WORKER_ROWS - 1)
	var c := clampi(col, 0, WORKER_COLS - 1)
	return Rect2(Vector2(float(c) * fw, float(r) * fh), Vector2(fw, fh))


static func _load_texture_with_fallback(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var loaded := load(res_path) as Texture2D
		if loaded != null:
			return loaded
	var abs_path := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path):
		var img := Image.load_from_file(abs_path)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null


const BOAT_SPRITES := {
	&"skiff": preload("res://assets/sprites/boats/nile_skiff.png"),
	&"cargo_boat": preload("res://assets/sprites/boats/nile_cargo_boat.png"),
	&"barge": preload("res://assets/sprites/boats/nile_barge.png"),
}


static func get_resource_icon(item_id: StringName) -> Texture2D:
	if item_id == &"":
		return null
	if _resource_icons.has(item_id):
		return _resource_icons[item_id]
	var path := RESOURCE_ICON_DIR + String(item_id) + ".png"
	var tex := _load_texture_with_fallback(path)
	_resource_icons[item_id] = tex
	return tex


static func get_building_sprite(visual_style: StringName) -> Texture2D:
	if visual_style == &"":
		return null
	if _building_sprites.has(visual_style):
		return _building_sprites[visual_style]
	var path := BUILDING_SPRITE_DIR + String(visual_style) + ".png"
	var tex := _load_texture_with_fallback(path)
	_building_sprites[visual_style] = tex
	return tex


static func get_tech_icon(tech_id: StringName) -> Texture2D:
	if tech_id == &"":
		return null
	if _tech_icons.has(tech_id):
		return _tech_icons[tech_id]
	var path := TECH_ICON_DIR + String(tech_id) + ".png"
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_tech_icons[tech_id] = tex
	return tex


static func get_tile_texture(tile_name: StringName) -> Texture2D:
	if tile_name == &"":
		return null
	if _tile_textures.has(tile_name):
		return _tile_textures[tile_name]
	var path := TILE_DIR + String(tile_name) + ".png"
	var tex := _load_texture_with_fallback(path)
	_tile_textures[tile_name] = tex
	return tex


static func get_ui_icon(icon_name: StringName) -> Texture2D:
	if icon_name == &"":
		return null
	if _ui_icons.has(icon_name):
		return _ui_icons[icon_name]
	var path := UI_ICON_DIR + String(icon_name) + ".png"
	var tex := _load_texture_with_fallback(path)
	_ui_icons[icon_name] = tex
	return tex

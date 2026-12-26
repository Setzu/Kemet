class_name ItemData
extends Resource

@export var id: StringName = &""
@export var category: StringName = &"raw"
@export var display_name: String = ""
@export var display_name_plural: String = ""
@export var is_feminine: bool = false
@export var primary_color: Color = Color.WHITE
@export var highlight_color: Color = Color.WHITE
@export var border_color: Color = Color.BLACK
@export var icon_shape: StringName = &"clay_ball"
@export var icon_texture: Texture2D

# Economy & global stock integration (data-driven, zero hardcoded item checks).
@export var contributes_to_global_stock: bool = false
@export var auto_archive_when_no_consumer: bool = false
@export var buff_duration_sec: float = 0.0


func get_name_for_quantity(qty: int) -> String:
	if qty == 1 or display_name_plural.is_empty():
		return display_name
	return display_name_plural


func get_delivered_phrase_fr(qty: int) -> String:
	var nm := get_name_for_quantity(qty)
	if is_feminine:
		return "%s %s" % [nm, "livrée" if qty == 1 else "livrées"]
	return "%s %s" % [nm, "livré" if qty == 1 else "livrés"]

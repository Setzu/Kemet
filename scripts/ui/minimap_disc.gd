extends Control


func _ready() -> void:
	clip_children = CanvasItem.CLIP_CHILDREN_ONLY


func _draw() -> void:
	draw_circle(size * 0.5, size.x * 0.5, Color.WHITE, true, -1, true)


func _has_point(point: Vector2) -> bool:
	return point.distance_to(size * 0.5) <= size.x * 0.5

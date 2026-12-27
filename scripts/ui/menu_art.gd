extends RefCounted

const LOGO := preload("res://assets/ui/kemet_wordmark.png")
const FRAME := preload("res://assets/ui/royal_frame.svg")
const FACES := {
	"lapis": preload("res://assets/ui/menu_lapis.svg"),
	"gold": preload("res://assets/ui/menu_gold.svg"),
	"clay": preload("res://assets/ui/menu_clay.svg"),
	"bright": preload("res://assets/ui/menu_bright.svg"),
}


static func frame(panel: PanelContainer) -> void:
	panel.add_theme_stylebox_override("panel", KemetTheme.slice_texture(FRAME, 40, 31, 26))


static func logo(height: int) -> TextureRect:
	var image := TextureRect.new()
	image.texture = LOGO
	image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.custom_minimum_size.y = height
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return image


static func heading(text: String, size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", KemetTheme.get_title_font())
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", Color("ffe6a5"))
	label.add_theme_color_override("font_outline_color", Color("041729"))
	label.add_theme_constant_override("outline_size", 4)
	return label


static func style(btn: Button, face := "lapis", height := 44) -> void:
	btn.custom_minimum_size.y = height
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_size_override("font_size", 16 if height >= 44 else 14)
	btn.add_theme_font_override("font", KemetTheme.get_title_font())
	btn.add_theme_stylebox_override("normal", KemetTheme.slice_texture(FACES[face], 20, 25, 4))
	btn.add_theme_stylebox_override("hover", KemetTheme.slice_texture(FACES["bright"], 20, 25, 4))
	btn.add_theme_stylebox_override("pressed", KemetTheme.slice_texture(FACES["lapis"], 20, 25, 4))
	btn.add_theme_color_override("font_color", Color("31200c") if face == "gold" else Color("fff1d2"))
	btn.add_theme_color_override("font_hover_color", Color("fff4d8"))
	btn.add_theme_color_override("font_pressed_color", Color("ffe097"))


static func action(parent: Container, text: String, callback: Callable, face := "lapis", height := 44) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	style(btn, face, height)
	btn.pressed.connect(callback)
	parent.add_child(btn)
	return btn


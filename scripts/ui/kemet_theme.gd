class_name KemetTheme
extends RefCounted

## Centralized Ancient Egyptian UI Design System for Kemet.
## Palette: Deep Lapis-Lazuli, Warm Ivory/Limestone, Solar Gold, Nile Turquoise, Terracotta.

const LAPIS_DARK: Color = Color(0.043, 0.114, 0.180, 0.96)     # #0B1D2E
const LAPIS_DEEP: Color = Color(0.063, 0.173, 0.271, 0.96)     # #102C45
const LAPIS_BASE: Color = Color(0.086, 0.231, 0.353, 0.96)     # #163B5A
const LAPIS_LIGHT: Color = Color(0.125, 0.314, 0.467, 0.98)    # #205077
const LAPIS_PRESSED: Color = Color(0.055, 0.149, 0.235, 0.98)  # #0E263C

const IVORY_LIGHT: Color = Color(0.988, 0.953, 0.871, 0.98)    # #FCF3DE
const IVORY_BASE: Color = Color(0.961, 0.902, 0.776, 0.98)     # #F5E6C6
const IVORY_HOVER: Color = Color(1.000, 0.976, 0.914, 1.00)    # #FFF9E9
const IVORY_MUTED: Color = Color(0.867, 0.800, 0.675, 0.95)    # #DDCCAC
const IVORY_SHADOW: Color = Color(0.765, 0.678, 0.533, 1.00)   # #C3AD88

const GOLD_BRIGHT: Color = Color(0.957, 0.784, 0.365, 1.00)    # #F4C85D
const GOLD_BASE: Color = Color(0.824, 0.635, 0.275, 1.00)      # #D2A246
const GOLD_DIM: Color = Color(0.576, 0.435, 0.196, 0.95)       # #936F32

const TURQUOISE: Color = Color(0.114, 0.714, 0.788, 1.00)      # #1DB6C9
const TURQUOISE_DEEP: Color = Color(0.063, 0.443, 0.518, 1.00) # #107184
const TERRACOTTA: Color = Color(0.796, 0.329, 0.196, 1.00)     # #CB5432
const TERRACOTTA_DARK: Color = Color(0.545, 0.188, 0.125, 0.96)# #8B3020
const CRIMSON: Color = Color(0.765, 0.220, 0.184, 1.00)        # #C3382F
const SUCCESS: Color = Color(0.176, 0.569, 0.345, 1.00)        # #2D9158

const TEXT_ON_LAPIS: Color = Color(0.980, 0.945, 0.855, 1.00)
const TEXT_ON_LAPIS_MUTED: Color = Color(0.749, 0.827, 0.890, 1.00)
const TEXT_ON_IVORY: Color = Color(0.075, 0.188, 0.290, 1.00)
const TEXT_ON_IVORY_MUTED: Color = Color(0.416, 0.329, 0.224, 1.00)

static var _cached_theme: Theme = null
static var _title_font: Font = null
static var _body_font: Font = null


static func get_title_font() -> Font:
	if _title_font == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["Georgia", "Palatino Linotype", "Book Antiqua", "Segoe UI", "DejaVu Serif"])
		sf.font_weight = 700
		sf.antialiasing = TextServer.FONT_ANTIALIASING_LCD
		_title_font = sf
	return _title_font


static func get_body_font() -> Font:
	if _body_font == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["Segoe UI", "Roboto", "Noto Sans", "Arial", "DejaVu Sans"])
		sf.font_weight = 500
		sf.antialiasing = TextServer.FONT_ANTIALIASING_LCD
		_body_font = sf
	return _body_font


static func make_box(
	bg: Color,
	border: Color,
	radius: int = 10,
	border_w: int = 2,
	pad_x: int = 12,
	pad_y: int = 8,
	shadow_size: int = 8,
	shadow_offset: Vector2 = Vector2(0, 3)
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	if shadow_size > 0:
		sb.shadow_color = Color(0.04, 0.08, 0.14, 0.34)
		sb.shadow_size = shadow_size
		sb.shadow_offset = shadow_offset
	return sb


static func make_tab_box(bg: Color, border: Color, border_w: int = 2, pad_x: int = 16, pad_y: int = 7) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = border_w
	sb.border_width_top = border_w
	sb.border_width_right = border_w
	sb.border_width_bottom = 0
	sb.corner_radius_top_left = 10
	sb.corner_radius_top_right = 10
	sb.corner_radius_bottom_left = 0
	sb.corner_radius_bottom_right = 0
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


static func slice_texture(tex: Texture2D, edge: int, x: int, y: int) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = tex
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		box.set_texture_margin(side, edge)
		box.set_content_margin(side, x if side in [SIDE_LEFT, SIDE_RIGHT] else y)
	return box


const HUD_TEXTURES := {
	"panel": preload("res://assets/ui/hud_panel.svg"),
	"lapis": preload("res://assets/ui/hud_lapis.svg"),
	"bright": preload("res://assets/ui/hud_bright.svg"),
	"gold": preload("res://assets/ui/hud_gold.svg"),
	"clay": preload("res://assets/ui/hud_clay.svg"),
	"papyrus": preload("res://assets/ui/hud_papyrus.svg"),
}


static func hud_box(face: String, x: int, y: int) -> StyleBoxTexture:
	return slice_texture(HUD_TEXTURES[face], 12, x, y)


static func get_theme() -> Theme:
	if _cached_theme != null:
		return _cached_theme

	var th := Theme.new()
	th.default_font = get_body_font()
	th.default_font_size = 13

	# --- PanelContainer variations ---
	th.set_stylebox("panel", "PanelContainer", make_box(LAPIS_DEEP, GOLD_BASE, 12, 2, 14, 10, 10, Vector2(0, 4)))
	th.set_type_variation("LapisBar", "PanelContainer")
	th.set_stylebox("panel", "LapisBar", hud_box("panel", 16, 8))
	th.set_type_variation("LapisDock", "PanelContainer")
	th.set_stylebox("panel", "LapisDock", hud_box("panel", 12, 10))
	th.set_type_variation("LapisModal", "PanelContainer")
	th.set_stylebox("panel", "LapisModal", slice_texture(preload("res://assets/ui/royal_frame.svg"), 40, 24, 21))
	th.set_type_variation("LapisPanel", "PanelContainer")
	th.set_stylebox("panel", "LapisPanel", hud_box("panel", 14, 10))
	th.set_type_variation("IvoryCard", "PanelContainer")
	th.set_stylebox("panel", "IvoryCard", hud_box("papyrus", 14, 11))
	th.set_type_variation("IvorySubCard", "PanelContainer")
	th.set_stylebox("panel", "IvorySubCard", make_box(IVORY_BASE, IVORY_SHADOW, 10, 1, 12, 9, 4, Vector2(0, 2)))
	th.set_type_variation("ToastPill", "PanelContainer")
	th.set_stylebox("panel", "ToastPill", hud_box("panel", 18, 9))

	# --- Global Tooltip styling (Parchment Ivory with Lapis Border!) ---
	th.set_stylebox("panel", "TooltipPanel", make_box(IVORY_LIGHT, LAPIS_BASE, 10, 2, 12, 8, 10, Vector2(0, 4)))
	th.set_color("font_color", "TooltipLabel", TEXT_ON_IVORY)
	th.set_font("font", "TooltipLabel", get_body_font())
	th.set_font_size("font_size", "TooltipLabel", 12)

	# --- Default Button (Lapis Action) ---
	var btn_n := hud_box("lapis", 14, 8)
	var btn_h := hud_box("bright", 14, 8)
	var btn_p := hud_box("panel", 14, 8)
	var btn_d := make_box(Color(0.11, 0.16, 0.21, 0.75), Color(0.32, 0.36, 0.40, 0.65), 9, 1, 14, 8, 0)
	var empty_focus := StyleBoxEmpty.new()
	th.set_stylebox("normal", "Button", btn_n)
	th.set_stylebox("hover", "Button", btn_h)
	th.set_stylebox("pressed", "Button", btn_p)
	th.set_stylebox("disabled", "Button", btn_d)
	th.set_stylebox("focus", "Button", empty_focus)
	th.set_color("font_color", "Button", TEXT_ON_LAPIS)
	th.set_color("font_hover_color", "Button", IVORY_HOVER)
	th.set_color("font_pressed_color", "Button", GOLD_BRIGHT)
	th.set_color("font_disabled_color", "Button", Color(0.58, 0.63, 0.68, 0.8))

	# --- Button Variations ---
	th.set_type_variation("GoldAction", "Button")
	th.set_stylebox("normal", "GoldAction", hud_box("gold", 14, 8))
	th.set_stylebox("hover", "GoldAction", hud_box("gold", 14, 8))
	th.set_stylebox("pressed", "GoldAction", hud_box("lapis", 14, 8))
	th.set_color("font_color", "GoldAction", LAPIS_DARK)
	th.set_color("font_hover_color", "GoldAction", LAPIS_DARK)
	th.set_color("font_pressed_color", "GoldAction", IVORY_LIGHT)

	th.set_type_variation("DangerAction", "Button")
	th.set_stylebox("normal", "DangerAction", hud_box("clay", 12, 7))
	th.set_stylebox("hover", "DangerAction", hud_box("clay", 12, 7))
	th.set_stylebox("pressed", "DangerAction", hud_box("clay", 12, 7))
	th.set_color("font_color", "DangerAction", IVORY_LIGHT)
	th.set_color("font_hover_color", "DangerAction", IVORY_HOVER)

	th.set_type_variation("LapisTab", "Button")
	th.set_stylebox("normal", "LapisTab", hud_box("lapis", 16, 7))
	th.set_stylebox("hover", "LapisTab", hud_box("bright", 16, 7))
	th.set_stylebox("pressed", "LapisTab", hud_box("gold", 16, 7))
	th.set_color("font_pressed_color", "LapisTab", LAPIS_DARK)
	th.set_color("font_color", "LapisTab", TEXT_ON_LAPIS)
	th.set_color("font_hover_color", "LapisTab", IVORY_HOVER)

	th.set_type_variation("IvoryTabActive", "Button")
	th.set_stylebox("normal", "IvoryTabActive", hud_box("gold", 16, 7))
	th.set_stylebox("hover", "IvoryTabActive", hud_box("gold", 16, 7))
	th.set_stylebox("pressed", "IvoryTabActive", hud_box("gold", 16, 7))
	th.set_color("font_pressed_color", "IvoryTabActive", LAPIS_DARK)
	th.set_color("font_color", "IvoryTabActive", TEXT_ON_IVORY)
	th.set_color("font_hover_color", "IvoryTabActive", TEXT_ON_IVORY)

	th.set_type_variation("SpeedBtn", "Button")
	th.set_stylebox("normal", "SpeedBtn", hud_box("lapis", 9, 4))
	th.set_stylebox("hover", "SpeedBtn", hud_box("bright", 9, 4))
	th.set_stylebox("pressed", "SpeedBtn", hud_box("gold", 9, 4))
	th.set_color("font_pressed_color", "SpeedBtn", LAPIS_DARK)
	th.set_color("font_color", "SpeedBtn", TEXT_ON_LAPIS_MUTED)
	th.set_color("font_hover_color", "SpeedBtn", IVORY_LIGHT)

	th.set_type_variation("SpeedBtnActive", "Button")
	th.set_stylebox("normal", "SpeedBtnActive", hud_box("gold", 9, 4))
	th.set_stylebox("hover", "SpeedBtnActive", hud_box("gold", 9, 4))
	th.set_stylebox("pressed", "SpeedBtnActive", hud_box("gold", 9, 4))
	th.set_color("font_pressed_color", "SpeedBtnActive", LAPIS_DARK)
	th.set_color("font_color", "SpeedBtnActive", LAPIS_DARK)
	th.set_color("font_hover_color", "SpeedBtnActive", LAPIS_DARK)

	th.set_type_variation("CloseBtn", "Button")
	th.set_stylebox("normal", "CloseBtn", hud_box("lapis", 8, 3))
	th.set_stylebox("hover", "CloseBtn", hud_box("clay", 8, 3))
	th.set_stylebox("pressed", "CloseBtn", hud_box("clay", 8, 3))
	th.set_color("font_color", "CloseBtn", IVORY_LIGHT)

	# --- ProgressBar ---
	var pb_bg := StyleBoxFlat.new()
	pb_bg.bg_color = Color(0.84, 0.76, 0.62, 0.92)
	pb_bg.border_color = Color(0.66, 0.56, 0.40, 0.85)
	pb_bg.set_border_width_all(1)
	pb_bg.set_corner_radius_all(6)
	var pb_fill := StyleBoxFlat.new()
	pb_fill.bg_color = GOLD_BASE
	pb_fill.set_corner_radius_all(5)
	th.set_stylebox("background", "ProgressBar", pb_bg)
	th.set_stylebox("fill", "ProgressBar", pb_fill)

	th.set_type_variation("TurquoiseProgress", "ProgressBar")
	var pb_t_bg := StyleBoxFlat.new()
	pb_t_bg.bg_color = LAPIS_DARK
	pb_t_bg.border_color = GOLD_DIM
	pb_t_bg.set_border_width_all(1)
	pb_t_bg.set_corner_radius_all(5)
	var pb_t_fill := StyleBoxFlat.new()
	pb_t_fill.bg_color = TURQUOISE
	pb_t_fill.set_corner_radius_all(4)
	th.set_stylebox("background", "TurquoiseProgress", pb_t_bg)
	th.set_stylebox("fill", "TurquoiseProgress", pb_t_fill)

	# --- ScrollBar ---
	var sb_scroll := StyleBoxFlat.new()
	sb_scroll.bg_color = Color(0.06, 0.14, 0.22, 0.55)
	sb_scroll.set_corner_radius_all(4)
	var sb_grab := StyleBoxFlat.new()
	sb_grab.bg_color = GOLD_DIM
	sb_grab.set_corner_radius_all(4)
	var sb_grab_h := StyleBoxFlat.new()
	sb_grab_h.bg_color = GOLD_BRIGHT
	sb_grab_h.set_corner_radius_all(4)
	th.set_stylebox("scroll", "VScrollBar", sb_scroll)
	th.set_stylebox("grabber", "VScrollBar", sb_grab)
	th.set_stylebox("grabber_highlight", "VScrollBar", sb_grab_h)
	th.set_stylebox("grabber_pressed", "VScrollBar", sb_grab_h)

	# --- Labels ---
	th.set_color("font_color", "Label", TEXT_ON_LAPIS)
	th.set_type_variation("RegalTitle", "Label")
	th.set_font("font", "RegalTitle", get_title_font())
	th.set_color("font_color", "RegalTitle", GOLD_BRIGHT)
	th.set_type_variation("IvoryTitle", "Label")
	th.set_font("font", "IvoryTitle", get_title_font())
	th.set_color("font_color", "IvoryTitle", TEXT_ON_IVORY)
	th.set_type_variation("IvoryMuted", "Label")
	th.set_color("font_color", "IvoryMuted", TEXT_ON_IVORY_MUTED)

	_cached_theme = th
	return _cached_theme


static func make_ornament_divider(color: Color = GOLD_DIM) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var l1 := ColorRect.new()
	l1.color = Color(color.r, color.g, color.b, 0.45)
	l1.custom_minimum_size = Vector2(0, 1)
	l1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l1.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l1)
	var gem := ColorRect.new()
	gem.color = TURQUOISE
	gem.custom_minimum_size = Vector2(5, 5)
	gem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(gem)
	var l2 := ColorRect.new()
	l2.color = Color(color.r, color.g, color.b, 0.45)
	l2.custom_minimum_size = Vector2(0, 1)
	l2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l2.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l2)
	return row


# One animation per property group. Reversals start at the current visual state.
static func motion(ctrl: Control, channel: StringName) -> Tween:
	if ctrl.has_meta(channel):
		var previous: Tween = ctrl.get_meta(channel)
		if previous != null and previous.is_valid():
			previous.kill()
	var tw := ctrl.create_tween()
	ctrl.set_meta(channel, tw)
	tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	return tw


static func animate_progress(bar: ProgressBar, target: float, reset := false) -> void:
	target = clampf(target, bar.min_value, bar.max_value)
	if not reset and bar.has_meta(&"_goal") and is_equal_approx(float(bar.get_meta(&"_goal")), target):
		return
	bar.set_meta(&"_goal", target)
	var tw := motion(bar, &"_fill_motion")
	if reset or not bar.is_visible_in_tree() or target < bar.value:
		bar.value = target
		tw.kill()
		return
	tw.tween_property(bar, "value", target, 0.18)


static func animate_show(ctrl: Control, duration: float = 0.18) -> void:
	if ctrl == null:
		return
	ctrl.visible = true
	if not ctrl.is_inside_tree():
		ctrl.modulate.a = 1.0
		return
	ctrl.modulate.a = 0.0
	var tw := motion(ctrl, &"_fade")
	tw.set_trans(Tween.TRANS_CUBIC)
	tw.set_ease(Tween.EASE_OUT)
	tw.tween_property(ctrl, "modulate:a", 1.0, duration)


static func animate_hide(ctrl: Control, duration: float = 0.12) -> void:
	if ctrl == null or not ctrl.visible:
		return
	if not ctrl.is_inside_tree():
		ctrl.visible = false
		return
	var tw := motion(ctrl, &"_fade")
	tw.set_trans(Tween.TRANS_QUAD)
	tw.set_ease(Tween.EASE_IN)
	tw.tween_property(ctrl, "modulate:a", 0.0, duration)
	tw.tween_callback(func() -> void:
		ctrl.visible = false
		ctrl.modulate.a = 1.0
	)


static func pulse_node(ctrl: Control, peak_scale: float = 1.12, tint: Color = GOLD_BRIGHT) -> void:
	if ctrl == null or not ctrl.is_inside_tree():
		return
	ctrl.pivot_offset = ctrl.size * 0.5
	var tw := motion(ctrl, &"_pulse")
	tw.set_parallel(true)
	tw.tween_property(ctrl, "scale", Vector2(peak_scale, peak_scale), 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(ctrl, "modulate", tint, 0.11)
	tw.chain().set_parallel(true)
	tw.tween_property(ctrl, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(ctrl, "modulate", Color.WHITE, 0.24)


static func bind_button_feel(btn: BaseButton) -> void:
	if btn == null:
		return
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.mouse_entered.connect(_hover_light.bind(btn, true))
	btn.mouse_exited.connect(_hover_light.bind(btn, false))
	btn.button_down.connect(func() -> void:
		if btn.is_inside_tree() and not btn.disabled:
			btn.pivot_offset = btn.size * 0.5
			var tw := motion(btn, &"_press")
			tw.tween_property(btn, "scale", Vector2(0.95, 0.95), 0.06)
	)
	btn.button_up.connect(func() -> void:
		if btn.is_inside_tree():
			btn.pivot_offset = btn.size * 0.5
			var tw := motion(btn, &"_press")
			tw.tween_property(btn, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	)


const FOLD_ICON := preload("res://assets/ui/hud_controls/fold.svg")
const UNFOLD_ICON := preload("res://assets/ui/hud_controls/unfold.svg")


static func style_hud_icon(btn: Button, texture: Texture2D) -> void:
	btn.text = ""
	btn.icon = texture
	btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.custom_minimum_size = Vector2(26, 26)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.add_theme_stylebox_override("normal", make_box(LAPIS_DARK, GOLD_DIM, 7, 1, 2, 2, 0))
	btn.add_theme_stylebox_override("hover", make_box(LAPIS_LIGHT, GOLD_BRIGHT, 7, 1, 2, 2, 0))
	btn.add_theme_stylebox_override("pressed", make_box(LAPIS_BASE, GOLD_BRIGHT, 7, 1, 2, 2, 0))
	bind_button_feel(btn)


static func style_tracker_bar(bar: ProgressBar) -> void:
	bar.custom_minimum_size.y = 7
	bar.show_percentage = false
	bar.add_theme_stylebox_override("background", make_box(LAPIS_DARK, GOLD_DIM, 3, 1, 0, 0, 0))
	bar.add_theme_stylebox_override("fill", make_box(GOLD_BASE, GOLD_BRIGHT, 3, 1, 0, 0, 0))

static func _hover_light(btn: BaseButton, hovered: bool) -> void:
	if not btn.is_inside_tree():
		return
	var tint := Color(1.16, 1.09, 0.93) if hovered and not btn.disabled else Color.WHITE
	motion(btn, &"_hover_light").tween_property(btn, "self_modulate", tint, 0.12)

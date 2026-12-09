class_name OpenUITheme
extends Resource

@export var background := Color("101419")
@export var ink := Color("f2ebdd")
@export var muted := Color("a8b0b8")
@export var faint := Color("66717c")
@export var surface := Color("1c2229")
@export var info := Color("4aa8d8")
@export var success := Color("56b87a")
@export var warning := Color("d4a84f")
@export var danger := Color("dc6b68")
@export var purple := Color("a98ad9")
@export var pink := Color("dc82aa")
@export var chart1 := Color("d7ad58")
@export var chart2 := Color("5eb3a6")
@export var chart3 := Color("6d91d7")
@export var chart4 := Color("c87960")
@export var chart5 := Color("8eb45b")
@export var chart6 := Color("b879bd")
@export var radius := 10.0
@export var gap := 4
var preset_name := "default_dark"
var display_font: Font
var body_font: Font
var text_scale := 1.0
var writes_in := false


static func preset(name: String) -> OpenUITheme:
	match name:
		"parchment": return parchment()
		"tavern_board": return tavern_board()
		"tavern_shop": return tavern_shop()
	return default_dark()


static func default_dark() -> OpenUITheme:
	return OpenUITheme.new()


static func parchment() -> OpenUITheme:
	var result := OpenUITheme.new()
	result.background = Color("2a2117")
	result.ink = Color("2b2117")
	result.muted = Color("695844")
	result.faint = Color("9a7b50")
	result.surface = Color("e7d5ae")
	result.info = Color("346477")
	result.success = Color("3f7043")
	result.warning = Color("9f681f")
	result.danger = Color("8f3d32")
	result.purple = Color("715181")
	result.pink = Color("94526b")
	result.chart1 = Color("a87521")
	result.chart2 = Color("367568")
	result.chart3 = Color("3f638d")
	result.chart4 = Color("9b4f38")
	result.chart5 = Color("64783c")
	result.chart6 = Color("76507e")
	result.radius = 5.0
	return result


static func tavern_board() -> OpenUITheme:
	var result := OpenUITheme.new()
	result.preset_name = "tavern_board"
	result.background = Color("3b2414")
	result.ink = Color("2b1d12")
	result.muted = Color("6b5338")
	result.faint = Color("c9ae7c")
	result.surface = Color("e9d8b0")
	result.info = Color("6b5338")
	result.success = Color("566b3b")
	result.warning = Color("c8962e")
	result.danger = Color("8e1b1b")
	result.chart1 = Color("8e1b1b")
	result.radius = 2.0
	result.gap = 6
	result.text_scale = 1.42
	result.writes_in = true
	result.display_font = load("res://assets/fonts/im_fell_english_sc/IMFellEnglishSC-Regular.ttf")
	result.body_font = load("res://assets/fonts/im_fell_english/IMFellEnglish-Regular.ttf")
	return result


static func tavern_shop() -> OpenUITheme:
	var result := OpenUITheme.new()
	result.preset_name = "tavern_shop"
	result.background = Color("23272a")
	result.ink = Color("ece8df")
	result.muted = Color("a9a49a")
	result.faint = Color("6e6f6b")
	result.surface = Color("3a2e22")
	result.info = Color("e8c66a")
	result.success = Color("91aa79")
	result.warning = Color("e8c66a")
	result.danger = Color("d9776b")
	result.chart1 = Color("b08a3e")
	result.radius = 3.0
	result.gap = 6
	result.text_scale = 1.38
	result.writes_in = true
	result.display_font = load("res://assets/fonts/cabin_sketch/CabinSketch-Bold.ttf")
	result.body_font = load("res://assets/fonts/caveat/Caveat-Regular.ttf")
	return result


func build() -> Theme:
	var result := Theme.new()
	if body_font != null: result.default_font = body_font
	for type_name in ["Label", "Button", "CheckBox", "LineEdit", "TextEdit", "OptionButton", "LinkButton"]:
		result.set_color("font_color", type_name, ink)
	result.set_color("font_color", "LinkButton", info)
	result.set_color("font_placeholder_color", "LineEdit", faint)
	result.set_color("font_placeholder_color", "TextEdit", faint)
	result.set_color("font_disabled_color", "Button", faint)
	result.set_font_size("font_size", "Label", roundi(16 * text_scale))
	result.set_font_size("font_size", "Button", roundi(16 * text_scale))
	result.set_constant("separation", "VBoxContainer", gap * 2)
	result.set_constant("separation", "HBoxContainer", gap * 2)
	if preset_name == "tavern_board":
		result.set_stylebox("normal", "Button", _outlined_box(Color(0, 0, 0, 0), danger, 1, 8, 2))
		result.set_stylebox("hover", "Button", _outlined_box(Color(danger, 0.1), danger.darkened(0.1), 1, 8, 3))
		result.set_stylebox("pressed", "Button", _outlined_box(Color(danger, 0.18), danger.darkened(0.2), 1, 8, 3))
		result.set_stylebox("disabled", "Button", _outlined_box(Color(0, 0, 0, 0), muted, 1, 8, 2))
		result.set_color("font_color", "Button", danger)
	elif preset_name == "tavern_shop":
		result.set_stylebox("normal", "Button", _outlined_box(Color("493a28"), Color("b08a3e"), 3, 8, 2))
		result.set_stylebox("hover", "Button", _outlined_box(Color("5a482f"), Color("e3c27a"), 3, 8, 2))
		result.set_stylebox("pressed", "Button", _outlined_box(Color("30261d"), Color("e3c27a"), 3, 8, 2))
		result.set_stylebox("disabled", "Button", _outlined_box(Color("302a25"), faint, 3, 8, 1))
		result.set_color("font_color", "Button", warning)
	else:
		result.set_stylebox("normal", "Button", _box(chart1, radius, 10))
		result.set_stylebox("hover", "Button", _outlined_box(chart1.lightened(0.28), ink, radius, 9, 2))
		result.set_stylebox("pressed", "Button", _box(chart1.darkened(0.12), radius, 10))
		result.set_stylebox("disabled", "Button", _box(surface.lightened(0.08), radius, 10))
		result.set_color("font_color", "Button", ink if surface.get_luminance() > 0.5 else Color("16191d"))
	for type_name in ["LineEdit", "TextEdit", "OptionButton"]:
		result.set_stylebox("normal", type_name, _outlined_box(surface.lightened(0.04), faint, radius, 9))
		result.set_stylebox("focus", type_name, _outlined_box(surface.lightened(0.04), chart1, radius, 9))
	return result


func color(name: Variant, fallback: Color = Color.TRANSPARENT) -> Color:
	var key := str(name)
	if key.is_empty(): return fallback
	match key:
		"ink": return ink
		"muted": return muted
		"faint", "neutral": return faint
		"surface": return surface
		"info": return info
		"success": return success
		"warning": return warning
		"danger": return danger
		"purple": return purple
		"pink": return pink
		"chart1": return chart1
		"chart2": return chart2
		"chart3": return chart3
		"chart4": return chart4
		"chart5": return chart5
		"chart6": return chart6
	return Color.from_string(key, fallback)


func panel(soft := false) -> StyleBoxFlat:
	if preset_name == "tavern_board":
		var note := _box(surface.darkened(0.035) if soft else surface, radius, gap * 2)
		note.shadow_color = Color("00000066")
		note.shadow_size = 6
		note.shadow_offset = Vector2(2, 4)
		return note
	if preset_name == "tavern_shop":
		return _outlined_box(surface.lightened(0.025) if soft else surface, Color("b08a3e"), radius, gap * 2, 2)
	return _outlined_box(surface.lightened(0.055) if soft else surface, faint.darkened(0.15), radius, gap * 3)


func font_size(value: int) -> int:
	return roundi(value * text_scale)


func _box(color_value: Color, radius_value: float, padding: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color_value
	box.corner_radius_top_left = int(radius_value)
	box.corner_radius_top_right = int(radius_value)
	box.corner_radius_bottom_left = int(radius_value)
	box.corner_radius_bottom_right = int(radius_value)
	box.content_margin_left = padding
	box.content_margin_right = padding
	box.content_margin_top = padding
	box.content_margin_bottom = padding
	return box


func _outlined_box(color_value: Color, border_color_value: Color, radius_value: float, padding: int, border := 1) -> StyleBoxFlat:
	var box := _box(color_value, radius_value, padding)
	box.border_width_left = border
	box.border_width_top = border
	box.border_width_right = border
	box.border_width_bottom = border
	box.border_color = border_color_value
	return box

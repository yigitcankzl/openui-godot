@tool
class_name OpenUIWorldTheme
extends Resource

## A world theme is data, not renderer code. Put one theme.tres and its assets in
## addons/openui/world3d/themes/<id>/; a host can also construct this Resource at runtime.
## `part_visuals` is indexed by OpenUI part type and then by the model vocabulary key.
## A missing key intentionally returns null: callers must show the themed generic fallback.

@export_category("Identity")
@export var id := "dungeon"
@export var display_name := "Dungeon"

@export_category("Part visuals")
@export var part_visuals: Dictionary = {}
@export var part_fallbacks: Dictionary = {}

@export_category("Palette")
@export var palette: Dictionary = {
	"bg": Color("10151b"),
	"surface": Color("202a31"),
	"ink": Color("f2e9d4"),
	"muted": Color("a9a18f"),
	"accent": Color("d79a3d"),
	"danger": Color("c95645"),
	"success": Color("75a66b"),
	"outline": Color("413a32"),
}

@export_category("Typography")
@export var display_font: Font
@export var ui_font: Font

@export_category("World lighting")
@export var environment: Environment
@export var key_light_color := Color("ffd9a1")
@export var fill_light_color := Color("8294b5")
@export var key_light_energy := 2.8
@export var fill_light_energy := 0.8

@export_category("Sounds")
@export var sounds: Dictionary = {}


func visual(part_type: String, asset_key: String) -> Resource:
	var table: Variant = part_visuals.get(part_type, {})
	if not table is Dictionary:
		return null
	var value: Variant = (table as Dictionary).get(asset_key.strip_edges().to_lower())
	return value as Resource if value is Resource else null


func has_visual(part_type: String, asset_key: String) -> bool:
	return visual(part_type, asset_key) != null


func fallback_name(part_type: String) -> String:
	return str(part_fallbacks.get(part_type, "themed_%s_standee" % part_type.to_snake_case()))


func color(name: String, fallback := Color.WHITE) -> Color:
	var value: Variant = palette.get(name, fallback)
	return value as Color if value is Color else fallback


func font(display := false) -> Font:
	var value := display_font if display else ui_font
	return value if value != null else ThemeDB.fallback_font


func apply_to_node(node: Node) -> void:
	if node == null:
		return
	for child in node.get_children():
		apply_to_node(child)
	if node is Label3D:
		var label := node as Label3D
		label.font = font(label.font_size >= 54)
		label.modulate = label.modulate * color("ink", Color.WHITE)
		label.outline_modulate = color("bg", Color("10151b"))
	elif node is Label:
		var label_2d := node as Label
		label_2d.add_theme_font_override("font", font(label_2d.get_theme_font_size("font_size") >= 20))
		label_2d.add_theme_color_override("font_color", color("ink", Color.WHITE))

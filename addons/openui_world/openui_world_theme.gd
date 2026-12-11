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
## Optional per-part look knobs, read by parts through style(). Example:
## {"Enemy": {"figure_material": <Material>, "base_color": Color(...)}, "Dice": {"body": Color(...)}}
## Unknown keys are ignored, so a theme only sets what it wants to change.
@export var part_styles: Dictionary = {}

## How parts change into this theme during an animated switch: "flip" (turn edge-on and land),
## "fold" (fold flat into the table and stand up again, for pop-up themes) or "scan" (collapse
## to a bright line and power on again, for holograms). "fold" wins when the two themes differ.
@export_enum("flip", "fold", "scan") var part_transition := "flip"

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
## Optional heavier weight of ui_font (same family). Falls back to ui_font.
@export var ui_font_bold: Font

@export_category("World lighting")
@export var environment: Environment
## Optional camera attributes (depth of field, exposure) applied with the environment.
@export var camera_attributes: CameraAttributes
@export var key_light_color := Color("ffd9a1")
@export var fill_light_color := Color("8294b5")
@export var key_light_energy := 2.8
@export var fill_light_energy := 0.8

@export_category("Sounds")
@export var sounds: Dictionary = {}

@export_category("Lexicon")
## Optional words the host's HUD and the renderer's own prompts use in this world. The program
## text never changes with the theme; only the frame around it does (a sci-fi world counts
## CREDITS, a fantasy one GOLD). Missing keys fall back to LEXICON_DEFAULTS. Keys:
## title (HUD title; empty = host's own), currency (HUD word), currency_short, price
## ({amount}, {currency}, {currency_short}), buy_prompt / take_prompt ({name}, {price}),
## hp (HUD label), speaker ({speaker}), speaker_case ("upper", "lower" or "none").
@export var lexicon: Dictionary = {}

const WINDOW_FRAME := preload("res://addons/openui/world3d/openui_window_frame.gd")

const LEXICON_DEFAULTS := {
	"title": "",
	"currency": "GOLD",
	"currency_short": "g",
	"price": "{amount}{currency_short}",
	"buy_prompt": "[E] Buy {name} · {price}",
	"take_prompt": "[E] Take {name}",
	"hp": "HP",
	"speaker": "{speaker}",
	"speaker_case": "upper",
}


## A lexicon word, or its default (see LEXICON_DEFAULTS), or fallback for unknown keys.
func word(key: String, fallback := "") -> String:
	return str(lexicon.get(key, LEXICON_DEFAULTS.get(key, fallback)))


## An amount of money in this world's words: 25g, 25 gold, 25 CR.
func price_text(amount: int) -> String:
	return word("price").format({"amount": amount, "currency": word("currency"), "currency_short": word("currency_short")})


## The interaction prompt for buying (or taking, take = true) a named item.
func item_prompt(item_name: String, price: int, take := false) -> String:
	return word("take_prompt" if take else "buy_prompt").format({"name": item_name, "price": price_text(price)})


## A speaker name as this world letters it ("STORYTELLER", "COMMS // STORYTELLER").
func speaker_text(speaker: String) -> String:
	match word("speaker_case"):
		"upper": speaker = speaker.to_upper()
		"lower": speaker = speaker.to_lower()
	return word("speaker").format({"speaker": speaker})


func visual(part_type: String, asset_key: String) -> Resource:
	var table: Variant = part_visuals.get(part_type, {})
	if not table is Dictionary:
		return null
	var value: Variant = (table as Dictionary).get(asset_key.strip_edges().to_lower())
	return value as Resource if value is Resource else null


func has_visual(part_type: String, asset_key: String) -> bool:
	return visual(part_type, asset_key) != null


## Model vocabulary keys this theme draws for a part type, sorted (used by pickers).
func visual_keys(part_type: String) -> Array[String]:
	var out: Array[String] = []
	var table: Variant = part_visuals.get(part_type, {})
	if table is Dictionary:
		for key in table: out.append(str(key))
	out.sort()
	return out


func fallback_name(part_type: String) -> String:
	return str(part_fallbacks.get(part_type, "themed_%s_standee" % part_type.to_snake_case()))


func style(part_type: String, key: String, fallback: Variant = null) -> Variant:
	var table: Variant = part_styles.get(part_type, {})
	if table is Dictionary and (table as Dictionary).has(key): return table[key]
	return fallback


func color(name: String, fallback := Color.WHITE) -> Color:
	var value: Variant = palette.get(name, fallback)
	return value as Color if value is Color else fallback


## Text colour for HUD drawn over the dark 3D view: palette "hud_ink" if set, otherwise
## whichever of ink and surface stands out more from bg (a paper theme's ink is dark).
func overlay_ink() -> Color:
	if palette.get("hud_ink") is Color: return palette["hud_ink"]
	var bg := color("bg", Color.BLACK)
	var ink := color("ink")
	var surface := color("surface", ink)
	return ink if absf(ink.get_luminance() - bg.get_luminance()) >= absf(surface.get_luminance() - bg.get_luminance()) else surface


## Background of HUD chips and panels over the 3D view: palette "hud_panel", else bg at 82 %.
## Border: palette "hud_border". A paper theme sets both to a light sheet with an ink rule.
func hud_panel() -> Color:
	if palette.get("hud_panel") is Color: return palette["hud_panel"]
	return Color(color("bg"), 0.82)


## How this world shows OpenUI Lang arriving: a Control the host puts over the 3D view (see
## OpenUIStreamView). part_styles.Stream.script picks a subclass (a theme can also override this
## method); without one, a plain strip in this theme's palette and fonts.
func make_stream_view() -> Control:
	var script: Variant = style("Stream", "script", null)
	var stream_view: Object = (script as Script).new() if script is Script else OpenUIStreamView.new()
	stream_view.set("world_theme", self)
	return stream_view as Control


## How this world frames an in-game Window (shop, quest log, character sheet) and styles the
## standard components inside it: an OpenUIWindowFrame. part_styles.Window.script picks a subclass
## (a theme can also override this method); without one, a plain panel in the palette and fonts.
func make_window_frame() -> Control:
	var script: Variant = style("Window", "script", null)
	var frame: Object = (script as Script).new() if script is Script else WINDOW_FRAME.new()
	frame.call("setup", self)
	return frame as Control


## A sound of this world (keys: tick, complete, spawn, roll, switch, click), or null.
func sound(key: String) -> AudioStream:
	return sounds.get(key) as AudioStream if sounds.get(key) is AudioStream else null


## Called by the view when a part leaves this theme (switch or reskin), before the next theme
## dresses it. Themes that add their own nodes to parts take them off here; default: nothing.
func release_node(_node: Node) -> void:
	pass


## Sets a part mesh's render layers, the way themes hide a part's own look under their skin.
## Godot keeps a geometry's light pairs when only its layer mask changes, and a later unpair then
## leaves a dangling pair ("indexing did not unpair geometries from light", then a crash on the
## next switch). Taking the instance out of the scene for the change drops and rebuilds them.
static func set_render_layers(visual: VisualInstance3D, mask: int) -> void:
	if visual == null or visual.layers == mask: return
	var instance := visual.get_instance()
	RenderingServer.instance_set_visible(instance, false)
	visual.layers = mask
	RenderingServer.instance_set_visible(instance, visual.is_visible_in_tree())


func font(display := false) -> Font:
	var value := display_font if display else ui_font
	return value if value != null else ThemeDB.fallback_font


func bold_font() -> Font:
	return ui_font_bold if ui_font_bold != null else font()


## Restyles generated labels. The original colour is remembered in metadata, so applying
## a theme twice (or switching back and forth) never compounds tints. A node (and its subtree)
## can opt out with set_meta("openui_theme_skip", true) or keep its own colour with "openui_theme_keep_color".
func apply_to_node(node: Node) -> void:
	if node == null:
		return
	# A skipped node is left alone together with everything under it (a theme's own dressing).
	if node.get_meta("openui_theme_skip", false):
		return
	for child in node.get_children():
		apply_to_node(child)
	if node is Label3D:
		var label := node as Label3D
		if not label.has_meta("openui_base_modulate"): label.set_meta("openui_base_modulate", label.modulate)
		label.font = _font_for(label, label.font_size)
		if not label.get_meta("openui_theme_keep_color", false):
			var base: Color = label.get_meta("openui_base_modulate")
			var ink := color("ink", Color.WHITE)
			label.modulate = Color(ink.r, ink.g, ink.b, base.a)
		label.outline_modulate = Color(color("bg", Color("10151b")), label.outline_modulate.a)
	elif node is Label:
		var label_2d := node as Label
		label_2d.add_theme_font_override("font", _font_for(label_2d, label_2d.get_theme_font_size("font_size")))
		if not label_2d.get_meta("openui_theme_keep_color", false):
			label_2d.add_theme_color_override("font_color", color("ink", Color.WHITE))


## Font for a generated label: metadata "openui_font_role" = display | body | bold wins, then the
## legacy "openui_display_font" flag, then size (large text gets the display face).
func _font_for(node: Node, size: int) -> Font:
	match str(node.get_meta("openui_font_role", "")):
		"display": return font(true)
		"body": return font()
		"bold": return bold_font()
	return font(bool(node.get_meta("openui_display_font", size >= 54 if node is Label3D else size >= 20)))


## A Godot UI Theme built from the palette and the two fonts, for host HUDs and tool panels.
func make_ui_theme(base_size := 16) -> Theme:
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = base_size
	var ink := color("ink")
	var surface := color("surface")
	var accent := color("accent")
	var outline := color("outline")
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(color("bg"), 0.94)
	panel.border_color = outline
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(3)
	panel.set_content_margin_all(14)
	panel.shadow_color = Color(0, 0, 0, 0.5)
	panel.shadow_size = 14
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)
	for type in ["Label", "Button", "LineEdit", "TextEdit", "CheckBox", "OptionButton"]:
		t.set_color("font_color", type, ink)
	t.set_color("font_color", "Label", ink)
	t.set_color("font_hover_color", "Button", accent.lightened(0.2))
	t.set_color("font_pressed_color", "Button", accent)
	t.set_color("font_focus_color", "Button", ink)
	t.set_color("font_disabled_color", "Button", color("muted"))
	t.set_color("font_placeholder_color", "LineEdit", Color(color("muted"), 0.7))
	t.set_color("caret_color", "LineEdit", accent)
	t.set_color("selection_color", "LineEdit", Color(accent, 0.35))
	var button := StyleBoxFlat.new()
	button.bg_color = surface
	button.border_color = outline
	button.set_border_width_all(1)
	button.set_corner_radius_all(3)
	button.content_margin_left = 12
	button.content_margin_right = 12
	button.content_margin_top = 6
	button.content_margin_bottom = 6
	var hover := button.duplicate() as StyleBoxFlat
	hover.border_color = accent
	hover.bg_color = surface.lightened(0.06)
	var pressed := button.duplicate() as StyleBoxFlat
	pressed.border_color = accent
	pressed.bg_color = Color(accent, 0.25)
	t.set_stylebox("normal", "Button", button)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("hover_pressed", "Button", pressed)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_stylebox("disabled", "Button", button)
	var field := StyleBoxFlat.new()
	field.bg_color = color("bg").darkened(0.2)
	field.border_color = outline
	field.set_border_width_all(1)
	field.border_width_bottom = 2
	field.set_corner_radius_all(2)
	field.content_margin_left = 10
	field.content_margin_right = 10
	field.content_margin_top = 6
	field.content_margin_bottom = 6
	var field_focus := field.duplicate() as StyleBoxFlat
	field_focus.border_color = accent
	t.set_stylebox("normal", "LineEdit", field)
	t.set_stylebox("focus", "LineEdit", field_focus)
	t.set_stylebox("read_only", "LineEdit", field)
	t.set_stylebox("normal", "TextEdit", field)
	t.set_stylebox("focus", "TextEdit", field_focus)
	return t

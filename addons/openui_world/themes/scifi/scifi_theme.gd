@tool
extends OpenUIWorldTheme

## Sci-fi holo-table theme. Same data contract as every theme (palette, fonts, part_styles,
## light rig, part_visuals keyed by the model vocabulary), plus the optional hooks the paper
## theme introduced:
##   apply_to_node(part)   - the renderer already calls this; here it adds a ScifiSkin child
##   release_node(part)    - the renderer calls this when the part leaves sci-fi; the skin scans out
##   dress_stage(host)     - swap the host's room for a command deck and a holo-table
##   undress_stage(host)   - put the host's own room back
##   camera_pose(target)   - the locked 3/4 view over the table
##   thumbnail_subject(type, key) - the part inspector's model thumbnail (a lit hologram)
## Hosts that never call the stage hooks still get holographic parts.

const KIT := preload("res://addons/openui/world3d/themes/scifi/scifi_kit.gd")
const SKIN := preload("res://addons/openui/world3d/themes/scifi/scifi_skin.gd")
const STAGE := preload("res://addons/openui/world3d/themes/scifi/scifi_stage.gd")
const SKINNED := ["Enemy", "Item", "MapTable", "ChoiceCard", "Note", "PriceTag", "Say", "CoinPile", "Dice", "Prop"]
const SILENT := ["Area", "Counter", "Shelf", "Board", "Table", "CameraFocus"]

## Where the table sits in the host's world and how the crew leans over it.
@export var camera_target := Vector3(0.0, 0.8, 0.36)
@export var camera_distance := 3.0
@export var camera_pitch := 42.0
@export var camera_fov := 38.0


func apply_to_node(node: Node) -> void:
	if node == null: return
	if node is Node3D and node.has_meta("openui_type"):
		var type_name := str(node.get_meta("openui_type"))
		if SKINNED.has(type_name):
			skin_for(node as Node3D).refresh()
			return
		if SILENT.has(type_name): return
	_style_text(node)


## The part leaves sci-fi: its skin scans out (or goes at once when nothing animates) and gives
## the part its own meshes back. A second call finishes a scan-out that is still running.
func release_node(node: Node) -> void:
	if node == null or not node.has_meta("scifi_skin"): return
	var skin: Variant = node.get_meta("scifi_skin")
	if is_instance_valid(skin): (skin as Node).call("release", node.has_meta("openui_flip_tween"))
	else: node.remove_meta("scifi_skin")


## The ScifiSkin of a part, created on first use. Public so tests and hosts can inspect it.
func skin_for(part: Node3D) -> Node3D:
	var existing: Variant = part.get_meta("scifi_skin") if part.has_meta("scifi_skin") else null
	if is_instance_valid(existing) and existing is Node3D and not bool((existing as Node3D).get("_leaving")) and (existing as Node3D).get("theme") == self:
		return existing as Node3D
	var skin := SKIN.new()
	skin.setup(part, self)
	part.add_child(skin)
	part.set_meta("scifi_skin", skin)
	return skin


## Custom host parts keep their geometry; their lettering moves to the theme fonts and ice ink.
## Honours the same label metadata as the base theme (skip, keep colour, font role).
func _style_text(node: Node) -> void:
	if node.get_meta("openui_theme_skip", false) or node.is_in_group("scifi_skin"): return
	for child in node.get_children(): _style_text(child)
	if node is Label3D:
		var label := node as Label3D
		label.font = _font_for(label, label.font_size)
		if not label.get_meta("openui_theme_keep_color", false): label.modulate = color("ink")
		label.outline_modulate = color("bg")
	elif node is Label:
		var label_2d := node as Label
		label_2d.add_theme_font_override("font", _font_for(label_2d, label_2d.get_theme_font_size("font_size")))
		if not label_2d.get_meta("openui_theme_keep_color", false): label_2d.add_theme_color_override("font_color", color("ink"))


## Tool panels and HUD forms as holo-deck glass: near-black panes with a cyan rule and cut
## (chamfered) corners, readouts in the mono face, cyan fill when a control is lit.
func make_ui_theme(base_size := 16) -> Theme:
	var t := super.make_ui_theme(base_size)
	var ink := color("ink")
	var cyan := color("accent")
	var glass := color("hud_panel", Color(0.02, 0.04, 0.08, 0.9))
	var line := color("hud_border", cyan)
	var pane := chamfer_box(Color(glass, 0.94), Color(line, 0.85), 12, 1)
	pane.set_content_margin_all(16)
	pane.shadow_color = Color(cyan, 0.08)
	pane.shadow_size = 10
	t.set_stylebox("panel", "PanelContainer", pane)
	t.set_stylebox("panel", "Panel", pane)
	for type in ["Label", "Button", "LineEdit", "TextEdit", "CheckBox", "OptionButton"]:
		t.set_color("font_color", type, ink)
	t.set_color("font_hover_color", "Button", color("bg"))
	t.set_color("font_pressed_color", "Button", color("bg"))
	t.set_color("font_focus_color", "Button", ink)
	t.set_color("font_placeholder_color", "LineEdit", Color(color("muted"), 0.85))
	t.set_color("font_placeholder_color", "TextEdit", Color(color("muted"), 0.85))
	var button := chamfer_box(Color(glass, 0.8), Color(cyan, 0.7), 6, 1)
	button.content_margin_left = 12
	button.content_margin_right = 12
	button.content_margin_top = 5
	button.content_margin_bottom = 6
	var hot := button.duplicate() as StyleBoxFlat
	hot.bg_color = cyan
	hot.border_color = color("ink")
	for state in ["normal", "disabled"]: t.set_stylebox(state, "Button", button)
	for state in ["hover", "pressed", "hover_pressed"]: t.set_stylebox(state, "Button", hot)
	# Fields are dark wells with a lit underline that turns white in focus.
	var field := StyleBoxFlat.new()
	field.bg_color = Color(0.0, 0.02, 0.05, 0.85)
	field.border_color = Color(cyan, 0.75)
	field.border_width_bottom = 1
	field.content_margin_left = 8
	field.content_margin_right = 8
	field.content_margin_top = 5
	field.content_margin_bottom = 5
	var focus := field.duplicate() as StyleBoxFlat
	focus.border_color = ink
	focus.border_width_bottom = 2
	for type in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", type, field)
		t.set_stylebox("focus", type, focus)
		t.set_stylebox("read_only", type, field)
		t.set_color("caret_color", type, cyan)
		t.set_color("selection_color", type, Color(cyan, 0.3))
	return t


## A glass pane with two cut corners (top-left, bottom-right), the deck's one frame shape.
static func chamfer_box(fill: Color, line: Color, cut: int, width := 1) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = line
	box.set_border_width_all(width)
	box.corner_detail = 1
	box.corner_radius_top_left = cut
	box.corner_radius_bottom_right = cut
	box.anti_aliasing = true
	return box


## Model thumbnail for the part inspector: the same hologram (enemies, scenery) or solid ware
## (items) the table projects, at rest and fully materialized.
func thumbnail_subject(part_type: String, key: String) -> Node3D:
	var res := visual(part_type, key)
	var node: Node3D
	if res is PackedScene:
		node = (res as PackedScene).instantiate() as Node3D
	elif res is Mesh:
		node = MeshInstance3D.new()
		(node as MeshInstance3D).mesh = res
	else:
		return null
	if part_type == "Enemy" or part_type == "Prop":
		# the table's hologram is additive, which a transparent thumbnail cannot keep: the same
		# fresnel and scanlines, written with alpha instead
		if _thumb_shader == null:
			_thumb_shader = Shader.new()
			_thumb_shader.code = THUMB_HOLO
		var mat := ShaderMaterial.new()
		mat.shader = _thumb_shader
		mat.set_shader_parameter("tint", color("danger") if part_type == "Enemy" else color("terrain", color("ink")))
		KIT.project_model(node, mat)
	return node


static var _thumb_shader: Shader
const THUMB_HOLO := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_always, cull_back, shadows_disabled;
uniform vec4 tint : source_color;
varying vec3 world_pos;
void vertex() { world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 n = normalize(NORMAL);
	float facing = abs(dot(n, VIEW));
	float fres = pow(1.0 - facing, 2.0);
	float scan = smoothstep(0.5, 1.0, sin(world_pos.y * 40.0 * 6.2832) * 0.5 + 0.5);
	ALBEDO = tint.rgb * (0.55 + 0.45 * facing + fres * 1.2 + scan * 0.25) + vec3(fres * fres * 0.5);
	ALPHA = clamp(0.62 + fres * 0.5 + scan * 0.15, 0.0, 1.0);
}
"""


func dress_stage(host: Node) -> void:
	if host == null: return
	var stage: Node = host.get_node_or_null("ScifiStage")
	if stage == null:
		stage = STAGE.new()
		stage.name = "ScifiStage"
		host.add_child(stage)
	stage.call("dress", host, self)


func undress_stage(host: Node) -> void:
	if host == null: return
	var stage: Node = host.get_node_or_null("ScifiStage")
	if stage != null: stage.call("undress")


## Every glance keeps the same 3/4 angle over the table; only a small push toward the subject.
func camera_pose(target: String) -> Dictionary:
	var push := {"table": 1.0, "enemy_floor": 1.0, "loot_spot": 0.9, "dice_tray": 0.95, "card_row": 0.95, "board": 0.94}
	var shift := {"enemy_floor": Vector3(0.0, 0.16, -0.08), "loot_spot": Vector3(0, 0, 0.04), "board": Vector3(0.1, 0.02, -0.02)}
	return {
		"target": camera_target + (shift.get(target, Vector3.ZERO) as Vector3),
		"dist": camera_distance * float(push.get(target, 1.0)),
		"pitch": camera_pitch,
		"yaw": 0.0,
		"fov": camera_fov,
	}


## In-game Windows (shops, quest logs, character sheets) in this world's look: scifi_window.gd.
func make_window_frame() -> Control:
	var script: Variant = style("Window", "script", preload("res://addons/openui/world3d/themes/scifi/scifi_window.gd"))
	var frame: Object = (script as Script).new()
	frame.call("setup", self)
	return frame as Control

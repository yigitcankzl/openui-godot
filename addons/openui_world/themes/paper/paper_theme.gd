@tool
extends OpenUIWorldTheme

## Paper pop-up book theme. Same data contract as every theme (palette, fonts, part_styles,
## light rig, part_visuals keyed by the model vocabulary), plus three optional hooks a host
## may call:
##   apply_to_node(part)   - the renderer already calls this; here it adds a PaperSkin child
##   release_node(part)    - the renderer calls this when the part leaves paper; the skin folds away
##   dress_stage(host)     - swap the host's room for a desk, an open book and one lamp
##   undress_stage(host)   - put the host's own room back
##   camera_pose(target)   - the locked 3/4 view over the book
## Hosts that never call the stage hooks still get paper parts.

const KIT := preload("res://addons/openui_world/themes/paper/paper_kit.gd")
const SKIN := preload("res://addons/openui_world/themes/paper/paper_skin.gd")
const STAGE := preload("res://addons/openui_world/themes/paper/paper_stage.gd")
const SKINNED := ["Enemy", "Item", "MapTable", "ChoiceCard", "Note", "PriceTag", "Say", "CoinPile", "Dice", "Prop"]
const SILENT := ["Area", "Counter", "Shelf", "Board", "Table", "CameraFocus"]

## Where the book sits in the host's world and how far the reader leans over it.
@export var camera_target := Vector3(0.0, 0.74, 0.42)
@export var camera_distance := 2.45
@export var camera_pitch := 46.0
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


## The part leaves paper: its skin folds down (or goes at once when nothing animates) and
## gives the part its own meshes back. A second call finishes a fold that is still running.
func release_node(node: Node) -> void:
	if node == null or not node.has_meta("paper_skin"): return
	var skin: Variant = node.get_meta("paper_skin")
	if is_instance_valid(skin): (skin as Node).call("release", node.has_meta("openui_flip_tween"))
	else: node.remove_meta("paper_skin")


## The PaperSkin of a part, created on first use. Public so tests and hosts can inspect it.
func skin_for(part: Node3D) -> Node3D:
	var existing: Variant = part.get_meta("paper_skin") if part.has_meta("paper_skin") else null
	if is_instance_valid(existing) and existing is Node3D and not bool((existing as Node3D).get("_leaving")) and (existing as Node3D).get("theme") == self:
		return existing as Node3D
	var skin := SKIN.new()
	skin.setup(part, self)
	part.add_child(skin)
	part.set_meta("paper_skin", skin)
	return skin


## Custom host parts keep their geometry; their lettering moves to the paper fonts and ink.
## Honours the same label metadata as the base theme (skip, keep colour, font role).
func _style_text(node: Node) -> void:
	if node.get_meta("openui_theme_skip", false) or node.is_in_group("paper_skin"): return
	for child in node.get_children(): _style_text(child)
	if node is Label3D:
		var label := node as Label3D
		label.font = _font_for(label, label.font_size)
		if not label.get_meta("openui_theme_keep_color", false): label.modulate = color("ink")
		label.outline_modulate = color("surface")
	elif node is Label:
		var label_2d := node as Label
		label_2d.add_theme_font_override("font", _font_for(label_2d, label_2d.get_theme_font_size("font_size")))
		if not label_2d.get_meta("openui_theme_keep_color", false): label_2d.add_theme_color_override("font_color", color("ink"))


## Tool panels and HUD forms as printed card: paper sheet, ink rules, square corners,
## a hard offset shadow like a piece pasted on the page, vermilion only where it matters.
func make_ui_theme(base_size := 16) -> Theme:
	var t := super.make_ui_theme(base_size)
	var ink := color("ink")
	var paper := color("surface")
	var accent := color("accent")
	var sheet := StyleBoxFlat.new()
	sheet.bg_color = paper
	sheet.border_color = ink
	sheet.set_border_width_all(2)
	sheet.set_content_margin_all(16)
	sheet.shadow_color = Color(0.1, 0.07, 0.04, 0.45)
	sheet.shadow_size = 1
	sheet.shadow_offset = Vector2(5, 6)
	t.set_stylebox("panel", "PanelContainer", sheet)
	t.set_stylebox("panel", "Panel", sheet)
	for type in ["Label", "Button", "LineEdit", "TextEdit", "CheckBox", "OptionButton"]:
		t.set_color("font_color", type, ink)
	t.set_color("font_hover_color", "Button", accent)
	t.set_color("font_pressed_color", "Button", accent)
	t.set_color("font_focus_color", "Button", ink)
	t.set_color("font_placeholder_color", "LineEdit", Color(color("muted"), 0.8))
	t.set_color("font_placeholder_color", "TextEdit", Color(color("muted"), 0.8))
	var button := StyleBoxFlat.new()
	button.bg_color = paper
	button.border_color = ink
	button.set_border_width_all(1)
	button.border_width_bottom = 2
	button.content_margin_left = 12
	button.content_margin_right = 12
	button.content_margin_top = 5
	button.content_margin_bottom = 6
	var hover := button.duplicate() as StyleBoxFlat
	hover.border_color = accent
	var pressed := button.duplicate() as StyleBoxFlat
	pressed.border_color = accent
	pressed.bg_color = paper.darkened(0.06)
	for state in ["normal", "disabled"]: t.set_stylebox(state, "Button", button)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("hover_pressed", "Button", pressed)
	# Fields are ruled lines on the page: no box, an ink underline that turns vermilion in focus.
	var field := StyleBoxFlat.new()
	field.bg_color = Color(color("paper_shadow"), 0.35)
	field.border_color = ink
	field.border_width_bottom = 1
	field.content_margin_left = 8
	field.content_margin_right = 8
	field.content_margin_top = 5
	field.content_margin_bottom = 5
	var focus := field.duplicate() as StyleBoxFlat
	focus.border_color = accent
	focus.border_width_bottom = 2
	for type in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", type, field)
		t.set_stylebox("focus", type, focus)
		t.set_stylebox("read_only", type, field)
		t.set_color("caret_color", type, accent)
		t.set_color("selection_color", type, Color(accent, 0.25))
	return t


func dress_stage(host: Node) -> void:
	if host == null: return
	var stage: Node = host.get_node_or_null("PaperStage")
	if stage == null:
		stage = STAGE.new()
		stage.name = "PaperStage"
		host.add_child(stage)
	stage.call("dress", host, self)


func undress_stage(host: Node) -> void:
	if host == null: return
	var stage: Node = host.get_node_or_null("PaperStage")
	if stage != null: stage.call("undress")


## Every glance keeps the same 3/4 angle over the book; only a small push toward the subject.
func camera_pose(target: String) -> Dictionary:
	var push := {"table": 1.0, "enemy_floor": 0.96, "loot_spot": 0.8, "dice_tray": 0.95, "card_row": 0.95, "board": 0.94}
	var shift := {"enemy_floor": Vector3(0.0, 0.08, -0.04), "loot_spot": Vector3(0, 0, 0.04), "board": Vector3(0.1, 0.02, -0.02)}
	# a fight is seen a little lower, so faces under a hat brim or a hood face the reader
	var pitch := {"enemy_floor": camera_pitch - 7.0}
	return {
		"target": camera_target + (shift.get(target, Vector3.ZERO) as Vector3),
		"dist": camera_distance * float(push.get(target, 1.0)),
		"pitch": float(pitch.get(target, camera_pitch)),
		"yaw": 0.0,
		"fov": camera_fov,
	}


## Inspector thumbnails: the same folded-card model the table shows (cut-outs stay cut-outs).
func thumbnail_subject(part_type: String, key: String) -> Node3D:
	var res := visual(part_type, key)
	if not res is PackedScene: return null
	var node := (res as PackedScene).instantiate() as Node3D
	if part_type == "Enemy": KIT.pose_figure(node)
	KIT.papercraft(node, self)
	return node


## In-game Windows (shops, quest logs, character sheets) in this world's look: paper_window.gd.
func make_window_frame() -> Control:
	var script: Variant = style("Window", "script", preload("res://addons/openui_world/themes/paper/paper_window.gd"))
	var frame: Object = (script as Script).new()
	frame.call("setup", self)
	return frame as Control

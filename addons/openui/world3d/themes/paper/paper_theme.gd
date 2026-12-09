@tool
extends OpenUIWorldTheme

## Paper pop-up book theme. Same data contract as every theme (palette, fonts, light rig,
## part_visuals keyed by the model vocabulary), plus three optional hooks a host may call:
##   apply_to_node(part)   - the renderer already calls this; here it adds a PaperSkin child
##   dress_stage(host)     - swap the host's room for a desk, an open book and one lamp
##   undress_stage(host)   - put the host's own room back
##   camera_pose(target)   - the locked 3/4 view over the book
## Hosts that never call the stage hooks still get paper parts.

const SKIN := preload("res://addons/openui/world3d/themes/paper/paper_skin.gd")
const STAGE := preload("res://addons/openui/world3d/themes/paper/paper_stage.gd")
const SKINNED := ["Enemy", "Item", "MapTable", "ChoiceCard", "Note", "PriceTag", "Say", "CoinPile", "Dice"]
const SILENT := ["Area", "Counter", "Shelf", "Board", "Table", "CameraFocus"]

## Where the book sits in the host's world and how far the reader leans over it.
@export var camera_target := Vector3(0.0, 0.74, 0.34)
@export var camera_distance := 2.95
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
func _style_text(node: Node) -> void:
	for child in node.get_children():
		if child.is_in_group("paper_skin"): continue
		_style_text(child)
	if node is Label3D:
		var label := node as Label3D
		label.font = font(label.font_size >= 54)
		label.modulate = color("ink")
		label.outline_modulate = color("surface")
	elif node is Label:
		var label_2d := node as Label
		label_2d.add_theme_font_override("font", font(label_2d.get_theme_font_size("font_size") >= 20))
		label_2d.add_theme_color_override("font_color", color("ink"))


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
	var push := {"table": 0.94, "enemy_floor": 0.96, "loot_spot": 0.92, "dice_tray": 0.95, "card_row": 0.95, "board": 0.94}
	var shift := {"enemy_floor": Vector3(0.0, 0.08, -0.04), "loot_spot": Vector3(0, 0, 0.04), "board": Vector3(0.1, 0.02, -0.02)}
	return {
		"target": camera_target + (shift.get(target, Vector3.ZERO) as Vector3),
		"dist": camera_distance * float(push.get(target, 1.0)),
		"pitch": camera_pitch,
		"yaw": 0.0,
		"fov": camera_fov,
	}

extends Node3D

const PreviewStage := preload("res://examples/parts_preview/preview_stage.gd")
const MapTablePart := preload("res://addons/openui/world3d/parts/map_table.gd")

var _map_table: Node3D
var _nodes := [
	{"id": "tavern", "name": "The Gilded Mug", "x": 0, "y": 1.0, "kind": "city"},
	{"id": "pine_road", "name": "Pine Road", "x": 1.0, "y": 0.1, "kind": "tree"},
	{"id": "old_keep", "name": "Old Keep", "x": 2.2, "y": 0.8, "kind": "tower"},
	{"id": "mist_cave", "name": "Mist Cave", "x": 3.3, "y": 0.0, "kind": "cave"},
	{"id": "stones", "name": "Standing Stones", "x": 3.9, "y": 1.2, "kind": "stone"},
	{"id": "millbrook", "name": "Millbrook", "x": 1.7, "y": 1.6, "kind": "city"},
]
var _paths := [["tavern", "pine_road"], ["pine_road", "old_keep"], ["old_keep", "mist_cave"], ["old_keep", "stones"], ["tavern", "millbrook"], ["millbrook", "old_keep"]]


func _ready() -> void:
	var stage := PreviewStage.build(self, {"dof": false})
	var camera := stage.camera as Camera3D
	PreviewStage.frame(camera, Vector3(0.0, stage.table_height, 0.0), 1.5, 52.0, 0.0, 40.0)
	_map_table = MapTablePart.new()
	add_child(_map_table)
	_map_table.position = Vector3(0, stage.table_height, 0)
	_map_table.configure({
		"nodes": _nodes,
		"paths": _paths,
		"current": "tavern",
		"action": {"kind": "travel_to"},
	})
	_map_table.sfx.connect(func(name: String) -> void:
		print("map sfx: ", name)
	)
	_map_table.activated.connect(func(event: Dictionary) -> void:
		print("map activated: ", JSON.stringify(event))
	)
	_map_table.appear()
	if not has_meta("shoot"):
		_demo()


func shot_delay(_i: int) -> float:
	return 0.6


func shot_state(i: int) -> void:
	if not is_instance_valid(_map_table):
		return
	if i == 2:
		_map_table.set_focused(true)
		_map_table.configure({"nodes": _nodes, "paths": _paths, "current": "old_keep", "action": {"kind": "travel_to"}})


func _demo() -> void:
	await get_tree().create_timer(0.95).timeout
	if is_instance_valid(_map_table):
		_map_table.set_focused(true)
	await get_tree().create_timer(0.6).timeout
	if is_instance_valid(_map_table):
		_map_table.configure({"nodes": _nodes, "paths": _paths, "current": "old_keep", "action": {"kind": "travel_to"}})
	await get_tree().create_timer(0.5).timeout
	if is_instance_valid(_map_table):
		_map_table.call("_emit_pick", "old_keep")

extends Node3D

const PreviewStage := preload("res://examples/parts_preview/preview_stage.gd")
const MapTablePart := preload("res://addons/openui/world3d/parts/map_table.gd")

var _map_table: Node3D
var _nodes := [
	{"id": "tavern", "name": "Tavern", "x": 0, "y": 0, "kind": "city"},
	{"id": "pine_road", "name": "Pine Road", "x": 1, "y": 0.4, "kind": "tree"},
	{"id": "old_keep", "name": "Old Keep", "x": 2.1, "y": 0.1, "kind": "tower"},
	{"id": "mist_cave", "name": "Mist Cave", "x": 2.7, "y": 1.0, "kind": "cave"},
]
var _paths := [["tavern", "pine_road"], ["pine_road", "old_keep"], ["old_keep", "mist_cave"]]


func _ready() -> void:
	var stage := PreviewStage.build(self)
	var camera := stage.camera as Camera3D
	camera.position = Vector3(0.0, 1.45, 2.5)
	camera.rotation_degrees = Vector3(-29.0, 0.0, 0.0)
	_map_table = MapTablePart.new()
	add_child(_map_table)
	_map_table.position = Vector3(0, stage.table_height + 0.01, 0)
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
	_demo()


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

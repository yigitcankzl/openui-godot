extends Node3D

const PreviewStage := preload("res://examples/parts_preview/preview_stage.gd")
const NotePart := preload("res://addons/openui/world3d/parts/note.gd")

var _note: Node3D


func _ready() -> void:
	var stage := PreviewStage.build(self)
	var camera := stage.camera as Camera3D
	camera.position = Vector3(0.0, 1.18, 1.9)
	camera.rotation_degrees = Vector3(-16.0, 0.0, 0.0)
	_note = NotePart.new()
	add_child(_note)
	_note.position = Vector3(0.0, 1.03, -1.56)
	_note.configure({
		"title": "Wanted: Moonwell Moss",
		"body": "Gather six bundles before dawn. Avoid the old bridge after midnight.",
		"reward": "45 gold",
		"difficulty": "Hard",
		"action": {"kind": "accept_quest", "id": "moonwell_moss"},
	})
	_note.sfx.connect(func(name: String) -> void:
		print("note sfx: ", name)
	)
	_note.activated.connect(func(event: Dictionary) -> void:
		print("note activated: ", JSON.stringify(event))
	)
	_note.appear()
	_demo()


func _demo() -> void:
	await get_tree().create_timer(0.9).timeout
	if is_instance_valid(_note):
		_note.set_focused(true)
	await get_tree().create_timer(0.75).timeout
	if is_instance_valid(_note):
		_note.call("_activate")

extends Node3D

const PreviewStage := preload("res://examples/parts_preview/preview_stage.gd")
const DicePart := preload("res://addons/openui/world3d/parts/dice.gd")

var _dice: Node3D


func _ready() -> void:
	var stage := PreviewStage.build(self)
	var camera := stage.camera as Camera3D
	camera.position = Vector3(0.06, 1.35, 2.2)
	camera.rotation_degrees = Vector3(-27.0, 0.0, 0.0)
	_dice = DicePart.new()
	add_child(_dice)
	_dice.position = Vector3(0.0, stage.table_height + 0.03, 0.0)
	_dice.configure({
		"sides": "d20",
		"count": 2,
		"action": {"kind": "roll_attack"},
		"seed": 4102,
	})
	_dice.sfx.connect(func(name: String) -> void:
		print("dice sfx: ", name)
	)
	_dice.activated.connect(func(event: Dictionary) -> void:
		print("dice activated: ", JSON.stringify(event))
	)
	_dice.appear()
	_demo()


func _demo() -> void:
	await get_tree().create_timer(0.8).timeout
	if is_instance_valid(_dice):
		_dice.set_focused(true)
	await get_tree().create_timer(0.7).timeout
	if is_instance_valid(_dice):
		_dice.call("_activate")

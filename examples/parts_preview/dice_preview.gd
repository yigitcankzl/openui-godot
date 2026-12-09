extends Node3D

const PreviewStage := preload("res://examples/parts_preview/preview_stage.gd")
const DicePart := preload("res://addons/openui/world3d/parts/dice.gd")

var _trays: Array[Node3D] = []


func _ready() -> void:
	var stage := PreviewStage.build(self)
	var camera := stage.camera as Camera3D
	PreviewStage.frame(camera, Vector3(0.0, stage.table_height + 0.04, 0.1), 1.9, 40.0, 0.0, 40.0)
	var configs := [
		{"x": -0.52, "props": {"sides": "d6", "count": 2, "action": {"kind": "roll_damage"}, "seed": 77}},
		{"x": 0.52, "props": {"sides": "d20", "count": 1, "action": {"kind": "roll_attack"}, "seed": 4102}},
	]
	for entry in configs:
		var dice := DicePart.new()
		add_child(dice)
		dice.position = Vector3(entry.x, stage.table_height, 0.1)
		dice.configure(entry.props)
		dice.sfx.connect(func(name: String) -> void:
			print("dice sfx: ", name)
		)
		dice.activated.connect(func(event: Dictionary) -> void:
			print("dice activated: ", JSON.stringify(event))
		)
		dice.appear()
		_trays.append(dice)
	if not has_meta("shoot"):
		_demo()


func shot_delay(i: int) -> float:
	return 3.8 if i == 1 else 0.45


func shot_state(i: int) -> void:
	for dice in _trays:
		if not is_instance_valid(dice):
			continue
		if i == 2:
			dice.set_focused(true)
		dice.call("_activate")


func _demo() -> void:
	await get_tree().create_timer(0.8).timeout
	for dice in _trays:
		if is_instance_valid(dice):
			dice.set_focused(true)
	await get_tree().create_timer(0.7).timeout
	for dice in _trays:
		if is_instance_valid(dice):
			dice.call("_activate")

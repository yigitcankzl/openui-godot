extends Node3D

const PreviewStage := preload("res://examples/parts_preview/preview_stage.gd")
const ChoiceCardPart := preload("res://addons/openui/world3d/parts/choice_card.gd")

var _card: Node3D


func _ready() -> void:
	var stage := PreviewStage.build(self)
	var camera := stage.camera as Camera3D
	camera.position = Vector3(0.0, 1.42, 2.45)
	camera.rotation_degrees = Vector3(-23.0, 0.0, 0.0)
	_card = ChoiceCardPart.new()
	add_child(_card)
	_card.position = Vector3(0, stage.table_height - 0.04, 0.08)
	_card.configure({
		"label": "Take the northern pass",
		"hint": "Fast route. High ambush risk.",
		"action": {"kind": "pick_route", "id": "north_pass"},
	})
	_card.sfx.connect(func(name: String) -> void:
		print("card sfx: ", name)
	)
	_card.activated.connect(func(event: Dictionary) -> void:
		print("card activated: ", JSON.stringify(event))
	)
	_card.appear()
	_demo()


func _demo() -> void:
	await get_tree().create_timer(0.8).timeout
	if is_instance_valid(_card):
		_card.set_focused(true)
	await get_tree().create_timer(0.65).timeout
	if is_instance_valid(_card):
		_card.call("_activate")

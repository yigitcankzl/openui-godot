extends Node3D

const PreviewStage := preload("res://examples/parts_preview/preview_stage.gd")
const EnemyPart := preload("res://addons/openui/world3d/parts/enemy.gd")

var _enemy: Node3D


func _ready() -> void:
	var stage := PreviewStage.build(self)
	var camera := stage.camera as Camera3D
	camera.position = Vector3(0.0, 1.6, 2.35)
	camera.rotation_degrees = Vector3(-26.0, 0.0, 0.0)
	_enemy = EnemyPart.new()
	add_child(_enemy)
	_enemy.position = Vector3(0, stage.table_height - 0.02, -0.12)
	_enemy.configure({
		"name": "Bone Stalker",
		"model": "res://assets/kaykit_adventurers/characters/Rogue_Hooded.glb",
		"hp": 26,
		"max_hp": 32,
		"action": {"kind": "target_enemy", "id": "bone_stalker"},
	})
	_enemy.sfx.connect(func(name: String) -> void:
		print("enemy sfx: ", name)
	)
	_enemy.activated.connect(func(event: Dictionary) -> void:
		print("enemy activated: ", JSON.stringify(event))
	)
	_enemy.appear()
	_demo()


func _demo() -> void:
	await get_tree().create_timer(0.95).timeout
	if is_instance_valid(_enemy):
		_enemy.set_focused(true)
	await get_tree().create_timer(0.55).timeout
	if is_instance_valid(_enemy):
		_enemy.call("_activate")
	await get_tree().create_timer(0.45).timeout
	if is_instance_valid(_enemy):
		_enemy.configure({"hp": 19, "max_hp": 32})

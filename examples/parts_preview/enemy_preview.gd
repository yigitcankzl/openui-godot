extends Node3D

const PreviewStage := preload("res://examples/parts_preview/preview_stage.gd")
const EnemyPart := preload("res://addons/openui/world3d/parts/enemy.gd")

var _enemy: Node3D


func _ready() -> void:
	var stage := PreviewStage.build(self, {"table": false, "dof": false})
	var camera := stage.camera as Camera3D
	PreviewStage.frame(camera, Vector3(0.0, 0.66, 0.0), 2.5, 8.0, -14.0, 38.0)
	_enemy = EnemyPart.new()
	add_child(_enemy)
	_enemy.position = Vector3(0, 0.0, 0.0)
	_enemy.rotation.y = 0.35
	_enemy.configure({
		"name": "Bone Stalker",
		"model": "res://assets/kaykit_skeletons/Skeleton_Warrior.glb",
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
	if not has_meta("shoot"):
		_demo()


func shot_delay(i: int) -> float:
	return 1.25 if i == 1 else 0.3


func shot_state(i: int) -> void:
	if not is_instance_valid(_enemy):
		return
	if i == 1:
		_enemy.appear()
	else:
		_enemy.set_focused(true)
		_enemy.configure({"hp": 19, "max_hp": 32})


func _demo() -> void:
	await get_tree().create_timer(1.2).timeout
	if is_instance_valid(_enemy):
		_enemy.set_focused(true)
	await get_tree().create_timer(0.55).timeout
	if is_instance_valid(_enemy):
		_enemy.call("_activate")
	await get_tree().create_timer(0.45).timeout
	if is_instance_valid(_enemy):
		_enemy.configure({"hp": 19, "max_hp": 32})

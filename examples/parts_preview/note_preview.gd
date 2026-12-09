extends Node3D

const PreviewStage := preload("res://examples/parts_preview/preview_stage.gd")
const NotePart := preload("res://addons/openui/world3d/parts/note.gd")
const BOARD_Z := -2.4

var _note: Node3D


func _ready() -> void:
	var stage := PreviewStage.build(self, {"shelves": false})
	var camera := stage.camera as Camera3D
	_build_board()
	PreviewStage.frame(camera, Vector3(0.0, 1.3, BOARD_Z), 1.75, 5.0, 0.0, 38.0)
	_note = NotePart.new()
	add_child(_note)
	_note.position = Vector3(0.0, 1.3, BOARD_Z + 0.07)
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
	if not has_meta("shoot"):
		_demo()


func _build_board() -> void:
	var wood := PreviewStage.pbr("oak_wood_planks", "oak_wood_planks", Vector3(1.6, 1.6, 1.6), Color("9a8878"), 0.85)
	var frame := PreviewStage.pbr("oak_wood_planks", "oak_wood_planks", Vector3(1.2, 1.2, 1.2), Color("4e3c30"), 0.8)
	PreviewStage.box(self, Vector3(0, 1.3, BOARD_Z + 0.02), Vector3(1.5, 1.4, 0.05), wood)
	PreviewStage.box(self, Vector3(0, 2.02, BOARD_Z + 0.04), Vector3(1.62, 0.09, 0.08), frame)
	PreviewStage.box(self, Vector3(0, 0.58, BOARD_Z + 0.04), Vector3(1.62, 0.09, 0.08), frame)
	PreviewStage.box(self, Vector3(-0.79, 1.3, BOARD_Z + 0.04), Vector3(0.09, 1.5, 0.08), frame)
	PreviewStage.box(self, Vector3(0.79, 1.3, BOARD_Z + 0.04), Vector3(0.09, 1.5, 0.08), frame)
	# plank seams
	var seam := StandardMaterial3D.new()
	seam.albedo_color = Color("2a1a10")
	for x in [-0.5, 0.0, 0.5]:
		PreviewStage.box(self, Vector3(x, 1.3, BOARD_Z + 0.047), Vector3(0.008, 1.4, 0.004), seam)
	# Older scraps pinned behind the hero note give the board a lived-in look.
	_scrap(Vector3(-0.52, 1.62, BOARD_Z + 0.06), 0.2, Vector2(0.26, 0.32))
	_scrap(Vector3(0.53, 0.98, BOARD_Z + 0.06), -0.16, Vector2(0.28, 0.24))
	_scrap(Vector3(0.5, 1.72, BOARD_Z + 0.06), 0.1, Vector2(0.22, 0.28))


func _scrap(pos: Vector3, tilt: float, size: Vector2) -> void:
	var mesh := MeshInstance3D.new()
	var quad := PlaneMesh.new()
	quad.orientation = PlaneMesh.FACE_Z
	quad.size = size
	mesh.mesh = quad
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("a8926c")
	mat.roughness = 0.95
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material_override = mat
	mesh.position = pos
	mesh.rotation.z = tilt
	add_child(mesh)
	var nail := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.012
	s.height = 0.014
	nail.mesh = s
	var nm := StandardMaterial3D.new()
	nm.albedo_color = Color("3d3a38")
	nm.metallic = 0.8
	nm.roughness = 0.4
	nail.material_override = nm
	nail.position = pos + Vector3(0, size.y * 0.42, 0.01)
	add_child(nail)


func shot_delay(_i: int) -> float:
	return 0.5


func shot_state(i: int) -> void:
	if not is_instance_valid(_note):
		return
	if i == 2:
		_note.set_focused(true)


func _demo() -> void:
	await get_tree().create_timer(0.9).timeout
	if is_instance_valid(_note):
		_note.set_focused(true)
	await get_tree().create_timer(0.75).timeout
	if is_instance_valid(_note):
		_note.call("_activate")

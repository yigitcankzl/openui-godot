class_name AdventureScene
extends Node3D

const PreviewStage := preload("res://examples/parts_preview/preview_stage.gd")
const TABLE_HEIGHT := 0.62

@export var force_replay := false

var state := AdventureState.new()
var view := OpenUIWorldView.new()
var gm := AdventureGM.new()
var camera: Camera3D
var _yaw := 0.0
var _pitch := 0.0
var _gold_label := Label.new()
var _hp_label := Label.new()


func _ready() -> void:
	var stage := PreviewStage.build(self, {"dof": false, "shelves": false})
	camera = stage.camera as Camera3D
	PreviewStage.frame(camera, Vector3(0.0, 1.03, -0.34), 3.25, 16.0, 0.0, 48.0)
	_pitch = camera.rotation.x
	_build_board()
	_build_hud()
	add_child(view)
	view.interaction_enabled = true
	view.register_anchor("table", _anchor("TableAnchor", Vector3(0, TABLE_HEIGHT + 0.035, -0.02)))
	view.register_anchor("card_row", _anchor("CardRowAnchor", Vector3(0, TABLE_HEIGHT + 0.08, 0.48)))
	view.register_anchor("enemy_floor", _anchor("EnemyFloorAnchor", Vector3(0, 0.0, -1.32)))
	view.register_anchor("board", _anchor("BoardAnchor", Vector3(0, 1.30, -2.28)))
	view.register_anchor("loot_spot", _anchor("LootAnchor", Vector3(0.98, TABLE_HEIGHT + 0.08, 0.24)))
	view.register_anchor("storyteller", _anchor("StorytellerAnchor", Vector3(0, -0.48, -2.18)))
	add_child(gm)
	gm.setup(view, state, force_replay)
	state.changed.connect(_refresh_hud)
	_refresh_hud()
	gm.begin()


func _process(_delta: float) -> void:
	if camera == null or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: return
	# Seated look: enough agency to inspect the table, but no walking away from the scene.
	camera.rotation.x = _pitch
	rotation.y = _yaw


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw = clampf(_yaw - event.relative.x * 0.0018, -0.42, 0.42)
		_pitch = clampf(_pitch - event.relative.y * 0.0018, -0.28, 0.16)


func _anchor(name: String, position: Vector3) -> Marker3D:
	var marker := Marker3D.new()
	marker.name = name
	marker.position = position
	add_child(marker)
	return marker


func _build_board() -> void:
	var wood := PreviewStage.pbr("oak_wood_planks", "oak_wood_planks", Vector3(1.55, 1.55, 1.55), Color("9a8878"), 0.85)
	var frame := PreviewStage.pbr("oak_wood_planks", "oak_wood_planks", Vector3(1.2, 1.2, 1.2), Color("4e3c30"), 0.8)
	PreviewStage.box(self, Vector3(0, 1.30, -2.40), Vector3(1.9, 1.62, 0.06), wood)
	PreviewStage.box(self, Vector3(0, 2.13, -2.35), Vector3(2.03, 0.1, 0.09), frame)
	PreviewStage.box(self, Vector3(0, 0.47, -2.35), Vector3(2.03, 0.1, 0.09), frame)
	PreviewStage.box(self, Vector3(-1.0, 1.30, -2.35), Vector3(0.1, 1.75, 0.09), frame)
	PreviewStage.box(self, Vector3(1.0, 1.30, -2.35), Vector3(0.1, 1.75, 0.09), frame)
	var seam := StandardMaterial3D.new()
	seam.albedo_color = Color("2a1a10")
	for x in [-0.62, -0.2, 0.2, 0.62]: PreviewStage.box(self, Vector3(x, 1.30, -2.305), Vector3(0.008, 1.56, 0.004), seam)
	# Two old scraps make the quest board feel lived-in without competing with the hero note.
	_scrap(Vector3(-0.67, 1.7, -2.30), 0.16, Vector2(0.3, 0.35))
	_scrap(Vector3(0.7, 0.86, -2.30), -0.12, Vector2(0.28, 0.26))


func _scrap(pos: Vector3, tilt: float, size: Vector2) -> void:
	var mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.orientation = PlaneMesh.FACE_Z
	plane.size = size
	mesh.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("a8926c")
	mat.roughness = 0.95
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material_override = mat
	mesh.position = pos
	mesh.rotation.z = tilt
	add_child(mesh)
	var nail := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.018
	sphere.height = 0.022
	nail.mesh = sphere
	var nail_mat := StandardMaterial3D.new()
	nail_mat.albedo_color = Color("3d3a38")
	nail_mat.metallic = 0.8
	nail.material_override = nail_mat
	nail.position = pos + Vector3(0, size.y * 0.42, 0.015)
	add_child(nail)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "MinimalHUD"
	add_child(layer)
	var title := Label.new()
	title.text = "THE STORYTELLER'S TABLE"
	title.position = Vector2(30, 22)
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color("e7bd72"))
	title.add_theme_color_override("font_shadow_color", Color(0.03, 0.015, 0.01, 0.9))
	title.add_theme_constant_override("shadow_offset_x", 2)
	title.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(title)
	_hp_label.position = Vector2(30, 51)
	_hp_label.add_theme_font_size_override("font_size", 16)
	_hp_label.add_theme_color_override("font_color", Color("f1d4a3"))
	layer.add_child(_hp_label)
	_gold_label.position = Vector2(30, 74)
	_gold_label.add_theme_font_size_override("font_size", 16)
	_gold_label.add_theme_color_override("font_color", Color("ffd66b"))
	layer.add_child(_gold_label)
	var crosshair := Label.new()
	crosshair.text = "+"
	crosshair.position = Vector2(636, 346)
	crosshair.add_theme_font_size_override("font_size", 22)
	crosshair.add_theme_color_override("font_color", Color(1.0, 0.9, 0.67, 0.72))
	layer.add_child(crosshair)


func _refresh_hud() -> void:
	if not is_instance_valid(_hp_label): return
	_hp_label.text = "HP  %d / %d" % [state.hp, state.max_hp]
	_gold_label.text = "GOLD  %d" % state.gold

extends Node3D

signal activated(event: Dictionary)
signal sfx(name: String)

const FONT_PATH := "res://assets/fonts/im_fell_english/IMFellEnglish-Regular.ttf"

var _props: Dictionary = {
	"label": "Take the lantern path",
	"hint": "+2 stealth, -1 speed",
	"action": "",
}

var _built := false
var _focused := false
var _taken := false

var _card_root := Node3D.new()
var _card_mesh := MeshInstance3D.new()
var _back_mesh := MeshInstance3D.new()
var _frame_mesh := MeshInstance3D.new()
var _label := Label3D.new()
var _hint := Label3D.new()
var _hit := Area3D.new()
var _card_material := StandardMaterial3D.new()


func _ready() -> void:
	_ensure_built()
	set_process_unhandled_input(true)


func configure(props: Dictionary) -> void:
	_ensure_built()
	_props = _props.duplicate(true)
	for key in props.keys():
		_props[key] = props[key]
	_apply_props()


func appear() -> void:
	_ensure_built()
	_taken = false
	visible = true
	_card_root.position = Vector3(0, -0.22, 0)
	_card_root.rotation = Vector3(0, 0, 0)
	_card_root.scale = Vector3.ONE * 0.86
	sfx.emit("card_pop")
	var tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.set_parallel(true)
	tween.tween_property(_card_root, "position:y", 0.0, 0.38)
	tween.tween_property(_card_root, "scale", Vector3.ONE, 0.38)


func disappear() -> void:
	var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.set_parallel(true)
	tween.tween_property(self, "scale", Vector3.ONE * 0.02, 0.2)
	tween.tween_property(self, "position:y", position.y - 0.1, 0.2)
	tween.chain().tween_callback(queue_free)


func set_focused(on: bool) -> void:
	_focused = on
	if _taken:
		return
	_card_material.emission_enabled = on
	_card_material.emission = Color("f8c77f") if on else Color.BLACK
	_card_material.emission_energy_multiplier = 0.5 if on else 0.0
	var cam := get_viewport().get_camera_3d()
	var tilt_x := -0.14
	var tilt_y := 0.0
	if cam != null:
		var dir := (cam.global_position - _card_root.global_position).normalized()
		tilt_y = clamp(dir.x, -0.32, 0.32) * 0.2
	var target := Vector3(tilt_x, tilt_y, 0) if on else Vector3.ZERO
	create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT).tween_property(_card_root, "rotation", target, 0.14)
	var target_pos := 0.08 if on else 0.0
	create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT).tween_property(_card_root, "position:y", target_pos, 0.14)


func _unhandled_input(event: InputEvent) -> void:
	if not _focused or _taken:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		_activate()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_build_card()
	_build_text()
	_build_interaction()
	_apply_props()


func _build_card() -> void:
	add_child(_card_root)

	var face := PlaneMesh.new()
	face.size = Vector2(0.54, 0.78)
	_card_mesh.mesh = face
	_card_mesh.position = Vector3(0, 0.39, 0.0)
	_card_material.albedo_color = Color("e5d0a6")
	_card_material.roughness = 0.9
	_card_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_card_mesh.material_override = _card_material
	_card_root.add_child(_card_mesh)

	var back := PlaneMesh.new()
	back.size = Vector2(0.54, 0.78)
	_back_mesh.mesh = back
	_back_mesh.position = Vector3(0, 0.39, -0.01)
	_back_mesh.rotation.y = PI
	var back_material := StandardMaterial3D.new()
	back_material.albedo_color = Color("6f2f44")
	back_material.roughness = 0.65
	_back_mesh.material_override = back_material
	_card_root.add_child(_back_mesh)

	var frame := BoxMesh.new()
	frame.size = Vector3(0.57, 0.81, 0.03)
	_frame_mesh.mesh = frame
	_frame_mesh.position = Vector3(0, 0.39, -0.005)
	var frame_material := StandardMaterial3D.new()
	frame_material.albedo_color = Color("8a6132")
	frame_material.roughness = 0.55
	_frame_mesh.material_override = frame_material
	_card_root.add_child(_frame_mesh)

	var stand := MeshInstance3D.new()
	var stand_mesh := BoxMesh.new()
	stand_mesh.size = Vector3(0.2, 0.08, 0.2)
	stand.mesh = stand_mesh
	stand.position = Vector3(0, 0.04, 0.03)
	var stand_mat := StandardMaterial3D.new()
	stand_mat.albedo_color = Color("4a311f")
	stand_mat.roughness = 0.8
	stand.material_override = stand_mat
	_card_root.add_child(stand)


func _build_text() -> void:
	var font := _load_serif_font()
	_label.font = font
	_label.font_size = 35
	_label.pixel_size = 0.0012
	_label.width = 420.0
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.position = Vector3(-0.22, 0.59, 0.014)
	_label.modulate = Color("2f1f12")
	_label.outline_size = 0
	_card_root.add_child(_label)

	_hint.font = font
	_hint.font_size = 22
	_hint.pixel_size = 0.0011
	_hint.width = 420.0
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.position = Vector3(-0.22, 0.27, 0.014)
	_hint.modulate = Color("6b4727")
	_hint.outline_size = 0
	_card_root.add_child(_hint)


func _build_interaction() -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.62, 0.9, 0.25)
	shape.shape = box
	shape.position = Vector3(0, 0.43, 0)
	_hit.add_child(shape)
	_hit.input_ray_pickable = true
	_hit.input_event.connect(_on_hit_input)
	_hit.mouse_entered.connect(func() -> void:
		set_focused(true)
	)
	_hit.mouse_exited.connect(func() -> void:
		set_focused(false)
	)
	add_child(_hit)


func _apply_props() -> void:
	_label.text = str(_props.get("label", "")).substr(0, 64)
	_hint.text = str(_props.get("hint", "")).substr(0, 90)


func _on_hit_input(_camera: Camera3D, event: InputEvent, _position: Vector3, _normal: Vector3, _shape_idx: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_activate()


func _activate() -> void:
	if _taken:
		return
	_taken = true
	sfx.emit("card_pick")
	var cam := get_viewport().get_camera_3d()
	var target := global_position + Vector3(0, 0.55, -0.9)
	if cam != null:
		target = cam.global_position - cam.global_basis.z * 0.75 + cam.global_basis.y * 0.08
	activated.emit({
		"action": _props.get("action"),
		"label": _props.get("label"),
	})
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.set_parallel(true)
	tween.tween_property(_card_root, "rotation:y", _card_root.rotation.y + PI, 0.42)
	tween.tween_property(self, "global_position", target, 0.42)
	tween.tween_property(_card_root, "scale", Vector3.ONE * 0.15, 0.42)
	tween.chain().tween_callback(func() -> void:
		queue_free()
	)


func _load_serif_font() -> Font:
	if ResourceLoader.exists(FONT_PATH):
		return load(FONT_PATH) as Font
	return ThemeDB.fallback_font

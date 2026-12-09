extends Node3D

signal activated(event: Dictionary)
signal sfx(name: String)

var _props: Dictionary = {
	"sides": "d6",
	"count": 1,
	"action": "",
	"seed": null,
}

var _built := false
var _focused := false
var _rolling := false
var _settle_time := 0.0
var _throw_index := 0
var _roll_ticket := 0

var _rng := RandomNumberGenerator.new()
var _tray := Node3D.new()
var _table := StaticBody3D.new()
var _table_mesh := MeshInstance3D.new()
var _dice_root := Node3D.new()
var _hit := Area3D.new()

var _dice_bodies: Array[RigidBody3D] = []
var _result_labels: Array[Label3D] = []
var _target_rolls: Array[int] = []
var _die_size := 0.2


func _ready() -> void:
	_ensure_built()
	set_physics_process(true)
	set_process_unhandled_input(true)


func configure(props: Dictionary) -> void:
	_ensure_built()
	_props = _props.duplicate(true)
	for key in props.keys():
		_props[key] = props[key]
	_rebuild_dice()


func appear() -> void:
	_ensure_built()
	visible = true
	scale = Vector3.ONE * 0.94
	position.y -= 0.05
	var tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.set_parallel(true)
	tween.tween_property(self, "scale", Vector3.ONE, 0.28)
	tween.tween_property(self, "position:y", position.y + 0.05, 0.28)
	sfx.emit("dice_spawn")


func disappear() -> void:
	var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.set_parallel(true)
	tween.tween_property(self, "scale", Vector3.ONE * 0.01, 0.22)
	tween.tween_property(self, "position:y", position.y - 0.16, 0.22)
	tween.chain().tween_callback(queue_free)


func set_focused(on: bool) -> void:
	_focused = on
	var material := _table_mesh.material_override as StandardMaterial3D
	if material == null:
		return
	material.emission_enabled = on
	material.emission = Color("f2c97d") if on else Color.BLACK
	material.emission_energy_multiplier = 0.35 if on else 0.0


func _unhandled_input(event: InputEvent) -> void:
	if not _focused:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		_activate()


func _physics_process(delta: float) -> void:
	if not _rolling:
		return
	var settled := true
	for body in _dice_bodies:
		if body.linear_velocity.length() > 0.06 or body.angular_velocity.length() > 0.08:
			settled = false
			break
	if settled:
		_settle_time += delta
		if _settle_time > 0.35:
			_finish_roll()
	else:
		_settle_time = 0.0


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_rng.randomize()
	add_child(_tray)
	_build_table()
	_build_interaction()
	_tray.add_child(_dice_root)
	_rebuild_dice()


func _build_table() -> void:
	_table.name = "DiceTable"
	_tray.add_child(_table)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.5, 0.18, 1.05)
	collider.shape = shape
	collider.position = Vector3(0, -0.08, 0)
	_table.add_child(collider)

	var floor_mesh := BoxMesh.new()
	floor_mesh.size = Vector3(1.5, 0.16, 1.05)
	_table_mesh.mesh = floor_mesh
	_table_mesh.position = Vector3(0, -0.08, 0)
	_table_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var table_mat := StandardMaterial3D.new()
	table_mat.albedo_color = Color("4c3020")
	table_mat.roughness = 0.88
	_table_mesh.material_override = table_mat
	_tray.add_child(_table_mesh)

	var rim_mesh := BoxMesh.new()
	rim_mesh.size = Vector3(1.6, 0.14, 1.12)
	var rim := MeshInstance3D.new()
	rim.mesh = rim_mesh
	rim.position = Vector3(0, 0.02, 0)
	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color("241810")
	rim_mat.roughness = 0.72
	rim.material_override = rim_mat
	_tray.add_child(rim)


func _build_interaction() -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.65, 0.6, 1.2)
	shape.shape = box
	shape.position = Vector3(0, 0.2, 0)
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


func _rebuild_dice() -> void:
	for body in _dice_bodies:
		if is_instance_valid(body):
			body.queue_free()
	_dice_bodies.clear()
	_result_labels.clear()
	var count := clampi(int(_props.get("count", 1)), 1, 5)
	var sides := _sides_count()
	var spacing := 0.22
	for i in count:
		var body := RigidBody3D.new()
		body.mass = 0.2
		body.linear_damp = 0.08
		body.angular_damp = 0.08
		body.continuous_cd = true
		body.freeze = true
		body.position = Vector3((i - (count - 1) * 0.5) * spacing, 0.25, 0)

		var collision := CollisionShape3D.new()
		if sides == 6:
			var box := BoxShape3D.new()
			box.size = Vector3.ONE * _die_size
			collision.shape = box
		else:
			var sphere := SphereShape3D.new()
			sphere.radius = _die_size * 0.56
			collision.shape = sphere
		body.add_child(collision)

		var visual := MeshInstance3D.new()
		if sides == 6:
			var cube := BoxMesh.new()
			cube.size = Vector3.ONE * _die_size
			visual.mesh = cube
		else:
			var sphere_mesh := SphereMesh.new()
			sphere_mesh.radius = _die_size * 0.55
			sphere_mesh.height = _die_size * 1.1
			sphere_mesh.radial_segments = 12
			sphere_mesh.rings = 6
			visual.mesh = sphere_mesh
		var material := StandardMaterial3D.new()
		material.albedo_color = Color("f4efe5") if sides == 6 else Color("e3d7be")
		material.roughness = 0.44
		material.metallic = 0.0
		visual.material_override = material
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		body.add_child(visual)
		if sides == 6:
			_add_d6_labels(body)
		else:
			var top := Label3D.new()
			top.text = "20"
			top.font_size = 26
			top.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			top.position = Vector3(0, 0.19, 0)
			top.modulate = Color("2c210f")
			body.add_child(top)
			_result_labels.append(top)
		_dice_root.add_child(body)
		_dice_bodies.append(body)


func _add_d6_labels(body: RigidBody3D) -> void:
	var faces := [
		{"text": "1", "pos": Vector3(0, _die_size * 0.52, 0), "rot": Vector3(-PI * 0.5, 0, 0)},
		{"text": "6", "pos": Vector3(0, -_die_size * 0.52, 0), "rot": Vector3(PI * 0.5, PI, 0)},
		{"text": "3", "pos": Vector3(_die_size * 0.52, 0, 0), "rot": Vector3(0, PI * 0.5, PI * 0.5)},
		{"text": "4", "pos": Vector3(-_die_size * 0.52, 0, 0), "rot": Vector3(0, -PI * 0.5, -PI * 0.5)},
		{"text": "2", "pos": Vector3(0, 0, _die_size * 0.52), "rot": Vector3(0, PI, 0)},
		{"text": "5", "pos": Vector3(0, 0, -_die_size * 0.52), "rot": Vector3(0, 0, 0)},
	]
	for face in faces:
		var label := Label3D.new()
		label.text = str(face.text)
		label.font_size = 28
		label.position = face.pos
		label.rotation = face.rot
		label.modulate = Color("2a1c12")
		label.outline_size = 0
		label.no_depth_test = false
		body.add_child(label)


func _on_hit_input(_camera: Camera3D, event: InputEvent, _position: Vector3, _normal: Vector3, _shape_idx: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_activate()


func _activate() -> void:
	if _rolling:
		return
	_throw_index += 1
	_roll_ticket += 1
	var ticket := _roll_ticket
	var seed := _props.get("seed")
	if seed != null:
		_rng.seed = int(seed) + _throw_index
	_target_rolls.clear()
	var sides := _sides_count()
	for i in _dice_bodies.size():
		var body := _dice_bodies[i]
		var roll := _rng.randi_range(1, sides)
		_target_rolls.append(roll)
		body.freeze = false
		body.sleeping = false
		body.global_position = global_position + Vector3((i - (_dice_bodies.size() - 1) * 0.5) * 0.18, 0.72 + i * 0.06, _rng.randf_range(-0.05, 0.05))
		body.global_rotation = Vector3(_rng.randf() * TAU, _rng.randf() * TAU, _rng.randf() * TAU)
		body.linear_velocity = Vector3.ZERO
		body.angular_velocity = Vector3.ZERO
		body.apply_central_impulse(Vector3(_rng.randf_range(-0.9, 0.9), _rng.randf_range(2.3, 3.1), _rng.randf_range(-0.9, 0.9)))
		body.apply_torque_impulse(Vector3(_rng.randf_range(-3.5, 3.5), _rng.randf_range(-3.5, 3.5), _rng.randf_range(-3.5, 3.5)))
	_rolling = true
	_settle_time = 0.0
	sfx.emit("dice_throw")
	get_tree().create_timer(1.6).timeout.connect(func() -> void:
		if _rolling and ticket == _roll_ticket:
			_finish_roll()
	)


func _finish_roll() -> void:
	_rolling = false
	var sides := _sides_count()
	var rolls: Array[int] = []
	for i in _dice_bodies.size():
		var body := _dice_bodies[i]
		var target := _target_rolls[i] if i < _target_rolls.size() else 1
		body.linear_velocity = Vector3.ZERO
		body.angular_velocity = Vector3.ZERO
		body.freeze = true
		if sides == 6:
			var yaw := _rng.randf() * TAU
			body.global_basis = (_basis_for_d6(target) * Basis(Vector3.UP, yaw)).orthonormalized()
			rolls.append(_read_d6_top(body))
		else:
			rolls.append(target)
			if i < _result_labels.size():
				_result_labels[i].text = str(target)
	var total := 0
	for value in rolls:
		total += value
	sfx.emit("dice_settle")
	activated.emit({
		"action": _props.get("action"),
		"roll": total if rolls.size() > 1 else (rolls[0] if not rolls.is_empty() else 0),
		"rolls": rolls,
	})


func _read_d6_top(body: RigidBody3D) -> int:
	var checks := [
		{"axis": body.global_basis.y, "value": 1},
		{"axis": -body.global_basis.y, "value": 6},
		{"axis": body.global_basis.x, "value": 3},
		{"axis": -body.global_basis.x, "value": 4},
		{"axis": body.global_basis.z, "value": 2},
		{"axis": -body.global_basis.z, "value": 5},
	]
	var best := -1000.0
	var result := 1
	for check in checks:
		var dot := (check.axis as Vector3).dot(Vector3.UP)
		if dot > best:
			best = dot
			result = int(check.value)
	return result


func _basis_for_d6(value: int) -> Basis:
	match value:
		1:
			return Basis.IDENTITY
		2:
			return Basis(Vector3.RIGHT, -PI * 0.5)
		3:
			return Basis(Vector3.FORWARD, -PI * 0.5)
		4:
			return Basis(Vector3.FORWARD, PI * 0.5)
		5:
			return Basis(Vector3.RIGHT, PI * 0.5)
		6:
			return Basis(Vector3.FORWARD, PI)
		_:
			return Basis.IDENTITY


func _sides_count() -> int:
	return 20 if str(_props.get("sides", "d6")).to_lower() == "d20" else 6

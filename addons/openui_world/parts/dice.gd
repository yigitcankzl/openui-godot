@tool
extends Node3D

signal activated(event: Dictionary)
signal sfx(name: String)

const CHALK_FONT := "res://assets/fonts/caveat/Caveat-Regular.ttf"
const NUMBER_FONT := "res://assets/fonts/cabin_sketch/CabinSketch-Bold.ttf"
const TRAY_SIZE := Vector2(0.8, 0.62)
const FELT_TOP := 0.014
const D6_EDGE := 0.14
const D20_RADIUS := 0.105
const PHI := 1.6180339887

# Faces of the icosahedron as indices into the 12 vertices built in _ico_vertices().
const ICO_FACES := [
	[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11],
	[1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
	[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9],
	[4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1],
]
# d6 face value -> outward local normal; opposite faces sum to 7.
const D6_NORMALS := {1: Vector3.UP, 6: Vector3.DOWN, 3: Vector3.RIGHT, 4: Vector3.LEFT, 2: Vector3.BACK, 5: Vector3.FORWARD}
const PIPS := {
	1: [Vector2(0, 0)],
	2: [Vector2(-1, 1), Vector2(1, -1)],
	3: [Vector2(-1, 1), Vector2(0, 0), Vector2(1, -1)],
	4: [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, -1), Vector2(1, 1)],
	5: [Vector2(-1, -1), Vector2(-1, 1), Vector2(0, 0), Vector2(1, -1), Vector2(1, 1)],
	6: [Vector2(-1, -1), Vector2(-1, 0), Vector2(-1, 1), Vector2(1, -1), Vector2(1, 0), Vector2(1, 1)],
}

var _props: Dictionary = {
	"sides": "d6",
	"count": 1,
	"action": "",
	"seed": null,
}

@export_enum("d6", "d20") var sides: String = "d6":
	set(value):
		sides = value
		_editor_reconfigure()
@export_range(1, 5, 1) var count: int = 1:
	set(value):
		count = value
		_editor_reconfigure()
@export var action: Dictionary = {}:
	set(value):
		action = value
		_editor_reconfigure()
@export var seed: int = 0:
	set(value):
		seed = value
		_editor_reconfigure()

var _built := false
var _focused := false
var _rolling := false
var _settle_time := 0.0
var _throw_index := 0
var _roll_ticket := 0
var _last_total := -1

var _rng := RandomNumberGenerator.new()
var _tray := Node3D.new()
var _table := StaticBody3D.new()
var _felt := MeshInstance3D.new()
var _felt_material := StandardMaterial3D.new()
var _dice_root := Node3D.new()
var _hit := Area3D.new()
var _chalk := Label3D.new()
var _chalk_small := Label3D.new()

var _dice_bodies: Array[RigidBody3D] = []
var _dice_materials: Array[StandardMaterial3D] = []
var _target_rolls: Array[int] = []
var _face_normals: Array[Vector3] = []  # d20 only, index = face number - 1
var _syncing_exports := false
var world_theme: OpenUIWorldTheme
var _rim_mat := StandardMaterial3D.new()
var _brass_mat := StandardMaterial3D.new()


func _ready() -> void:
	_ensure_built()
	set_physics_process(true)
	set_process_unhandled_input(true)


func set_world_theme(next: OpenUIWorldTheme) -> void:
	world_theme = next
	if _built: _apply_theme_colors()


func _style(key: String, fallback: Color) -> Color:
	var value: Variant = world_theme.style("Dice", key, fallback) if world_theme != null else fallback
	return value if value is Color else fallback


## Tray felt, rim, studs, die body and numbers follow part_styles.Dice of the active theme.
func _apply_theme_colors() -> void:
	_felt_material.albedo_color = _style("tray_felt", Color("2f5a3f"))
	_rim_mat.albedo_color = _style("tray_rim", Color("3a2418"))
	_brass_mat.albedo_color = world_theme.color("trim", Color("c9a24c")) if world_theme != null else Color("c9a24c")
	var ink := world_theme.color("ink", Color("e9e6d6")) if world_theme != null else Color("e9e6d6")
	_chalk.modulate = Color(ink, 0.75)
	_chalk_small.modulate = Color(ink, 0.55)
	var idle_chalk: Variant = world_theme.style("Dice", "chalk_idle", true) if world_theme != null else true
	_chalk.visible = bool(idle_chalk) or _last_total >= 0
	_chalk_small.visible = _chalk.visible
	_rim_mat.clearcoat_enabled = world_theme == null
	for body in _dice_bodies:
		if not is_instance_valid(body): continue
		for child in body.get_children():
			if child is MeshInstance3D and (child as MeshInstance3D).material_override is StandardMaterial3D and _sides_count() == 20:
				((child as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = _style("body", Color("20395c"))
			elif child is Label3D:
				(child as Label3D).modulate = _style("numbers", Color("f0cf7a"))


func configure(props: Dictionary) -> void:
	_ensure_built()
	_props = _props.duplicate(true)
	for key in props.keys():
		_props[key] = props[key]
	_sync_exports_from_props()
	_rebuild_dice()


func appear() -> void:
	_ensure_built()
	if Engine.is_editor_hint():
		visible = true
		scale = Vector3.ONE
		position.y = 0.0
		return
	visible = true
	# Land at the size the anchor placed it at, so a later re-placement (theme switch) agrees.
	var target := scale
	scale = target * 0.94
	position.y -= 0.05
	var tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.set_parallel(true)
	tween.tween_property(self, "scale", target, 0.28)
	tween.tween_property(self, "position:y", position.y + 0.05, 0.28)
	sfx.emit("dice_spawn")


func disappear() -> void:
	if Engine.is_editor_hint():
		queue_free()
		return
	var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.set_parallel(true)
	tween.tween_property(self, "scale", Vector3.ONE * 0.01, 0.22)
	tween.tween_property(self, "position:y", position.y - 0.16, 0.22)
	tween.chain().tween_callback(queue_free)


func set_focused(on: bool) -> void:
	_focused = on
	_felt_material.emission_enabled = on
	_felt_material.emission = Color("6f8f4c")
	_felt_material.emission_energy_multiplier = 0.28 if on else 0.0
	for mat in _dice_materials:
		mat.emission_enabled = on
		mat.emission = Color("ffd88a")
		mat.emission_energy_multiplier = 0.07 if on else 0.0
	_chalk.modulate.a = 1.0 if on else 0.8


func _unhandled_input(event: InputEvent) -> void:
	if not _focused:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		_activate()


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if not _rolling:
		return
	var settled := true
	for body in _dice_bodies:
		if body.linear_velocity.length() > 0.06 or body.angular_velocity.length() > 0.08:
			settled = false
			break
	if settled:
		_settle_time += delta
		if _settle_time > 0.3:
			_finish_roll()
	else:
		_settle_time = 0.0


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_rng.randomize()
	add_child(_tray)
	_build_tray()
	_build_chalk()
	_build_interaction()
	_tray.add_child(_dice_root)
	_rebuild_dice()


# --- tray -----------------------------------------------------------------

func _build_tray() -> void:
	_table.name = "DiceTable"
	_tray.add_child(_table)
	var wall_h := 0.4
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(TRAY_SIZE.x, 0.2, TRAY_SIZE.y)
	floor_shape.shape = floor_box
	floor_shape.position = Vector3(0, FELT_TOP - 0.1, 0)
	_table.add_child(floor_shape)
	for side in [[Vector3(TRAY_SIZE.x * 0.5 + 0.02, wall_h * 0.5, 0), Vector3(0.04, wall_h, TRAY_SIZE.y + 0.08)],
			[Vector3(-TRAY_SIZE.x * 0.5 - 0.02, wall_h * 0.5, 0), Vector3(0.04, wall_h, TRAY_SIZE.y + 0.08)],
			[Vector3(0, wall_h * 0.5, TRAY_SIZE.y * 0.5 + 0.02), Vector3(TRAY_SIZE.x + 0.08, wall_h, 0.04)],
			[Vector3(0, wall_h * 0.5, -TRAY_SIZE.y * 0.5 - 0.02), Vector3(TRAY_SIZE.x + 0.08, wall_h, 0.04)]]:
		var wall := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = side[1]
		wall.shape = shape
		wall.position = side[0]
		_table.add_child(wall)
	var phys := PhysicsMaterial.new()
	phys.friction = 0.7
	phys.bounce = 0.28
	_table.physics_material_override = phys

	# Green baize with a faint weave, framed by a dark leather-wrapped rim.
	var felt_mesh := BoxMesh.new()
	felt_mesh.size = Vector3(TRAY_SIZE.x, FELT_TOP, TRAY_SIZE.y)
	_felt.mesh = felt_mesh
	_felt.position = Vector3(0, FELT_TOP * 0.5, 0)
	_felt_material.albedo_color = Color("2f5a3f")
	_felt_material.albedo_texture = _felt_texture()
	_felt_material.uv1_scale = Vector3(5, 3.5, 1)
	_felt_material.roughness = 1.0
	_felt_material.rim_enabled = true
	_felt_material.rim = 0.5
	_felt_material.rim_tint = 0.6
	_felt.material_override = _felt_material
	_tray.add_child(_felt)
	var rim_mat := _rim_mat
	rim_mat.albedo_color = Color("3a2418")
	rim_mat.roughness = 0.55
	rim_mat.clearcoat_enabled = true
	rim_mat.clearcoat = 0.3
	var rim_h := 0.055
	var rim_w := 0.06
	for rim in [[Vector3(0, rim_h * 0.5, TRAY_SIZE.y * 0.5 + rim_w * 0.5), Vector3(TRAY_SIZE.x + rim_w * 2, rim_h, rim_w)],
			[Vector3(0, rim_h * 0.5, -TRAY_SIZE.y * 0.5 - rim_w * 0.5), Vector3(TRAY_SIZE.x + rim_w * 2, rim_h, rim_w)],
			[Vector3(TRAY_SIZE.x * 0.5 + rim_w * 0.5, rim_h * 0.5, 0), Vector3(rim_w, rim_h, TRAY_SIZE.y)],
			[Vector3(-TRAY_SIZE.x * 0.5 - rim_w * 0.5, rim_h * 0.5, 0), Vector3(rim_w, rim_h, TRAY_SIZE.y)]]:
		var m := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = rim[1]
		m.mesh = b
		m.position = rim[0]
		m.material_override = rim_mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_tray.add_child(m)
	# Brass studs on the rim corners.
	var brass := _brass_mat
	brass.albedo_color = Color("c9a24c")
	brass.metallic = 0.8
	brass.roughness = 0.3
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var stud := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.016
			sm.height = 0.024
			stud.mesh = sm
			stud.position = Vector3(sx * (TRAY_SIZE.x * 0.5 + rim_w * 0.5), rim_h, sz * (TRAY_SIZE.y * 0.5 + rim_w * 0.5))
			stud.material_override = brass
			_tray.add_child(stud)


func _felt_texture() -> Texture2D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.frequency = 0.35
	noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	var tex := NoiseTexture2D.new()
	tex.noise = noise
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(0.78, 0.8, 0.78), Color(1.12, 1.12, 1.1)])
	tex.color_ramp = gradient
	return tex


func _build_chalk() -> void:
	var font := load(CHALK_FONT) as Font if ResourceLoader.exists(CHALK_FONT) else ThemeDB.fallback_font
	for label in [_chalk, _chalk_small]:
		label.font = font
		label.outline_size = 0
		label.shaded = false
		label.double_sided = false
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.modulate = Color("e9e6d6", 0.8)
		label.set_meta("openui_theme_keep_color", true)
		label.rotation = Vector3(-PI * 0.5, 0.0, 0.07)
		_tray.add_child(label)
	_chalk.font_size = 96
	_chalk.pixel_size = 0.0012
	_chalk.position = Vector3(-TRAY_SIZE.x * 0.5 + 0.14, FELT_TOP + 0.0015, TRAY_SIZE.y * 0.5 - 0.09)
	_chalk_small.font_size = 54
	_chalk_small.pixel_size = 0.001
	_chalk_small.modulate = Color("e9e6d6", 0.6)
	_chalk_small.position = Vector3(-TRAY_SIZE.x * 0.5 + 0.14, FELT_TOP + 0.0015, TRAY_SIZE.y * 0.5 - 0.17)
	_update_chalk()


func _update_chalk() -> void:
	var sides := _sides_count()
	var count := _dice_bodies.size()
	_chalk_small.text = "%dd%d" % [maxi(count, 1), sides]
	_chalk.text = "= %d" % _last_total if _last_total >= 0 else "?"
	if world_theme != null and not bool(world_theme.style("Dice", "chalk_idle", true)):
		_chalk.visible = _last_total >= 0
		_chalk_small.visible = _chalk.visible


func _build_interaction() -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(TRAY_SIZE.x + 0.15, 0.4, TRAY_SIZE.y + 0.15)
	shape.shape = box
	shape.position = Vector3(0, 0.18, 0)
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


# --- dice geometry ---------------------------------------------------------

func _ico_vertices() -> Array[Vector3]:
	var raw: Array[Vector3] = [
		Vector3(-1, PHI, 0), Vector3(1, PHI, 0), Vector3(-1, -PHI, 0), Vector3(1, -PHI, 0),
		Vector3(0, -1, PHI), Vector3(0, 1, PHI), Vector3(0, -1, -PHI), Vector3(0, 1, -PHI),
		Vector3(PHI, 0, -1), Vector3(PHI, 0, 1), Vector3(-PHI, 0, -1), Vector3(-PHI, 0, 1),
	]
	var out: Array[Vector3] = []
	for v in raw:
		out.append(v.normalized() * D20_RADIUS)
	return out


func _ico_mesh(verts: Array[Vector3]) -> ArrayMesh:
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	for face in ICO_FACES:
		var a := verts[face[0]]
		var b := verts[face[1]]
		var c := verts[face[2]]
		var centroid := (a + b + c) / 3.0
		if (b - a).cross(c - a).dot(centroid) > 0.0:
			var t := b
			b = c
			c = t
		var n := centroid.normalized()
		# Pull each face's vertices 2% toward its centre so the edges read as a bevel line.
		for v in [a, b, c]:
			positions.append(v.lerp(centroid, 0.015))
			normals.append(n)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _rounded_cube_mesh(edge: float, radius: float) -> ArrayMesh:
	var h := edge * 0.5
	var inner := h - radius
	var samples: Array[float] = []
	for i in 5:
		samples.append(-h + radius * float(i) / 4.0)
	samples.append(0.0)
	for i in range(4, -1, -1):
		samples.append(h - radius * float(i) / 4.0)
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for n in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]:
		var u: Vector3 = n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
		var v: Vector3 = n.cross(u)
		var base := positions.size()
		for sj in samples:
			for si in samples:
				var p: Vector3 = n * h + u * si + v * sj
				var clamped := Vector3(clampf(p.x, -inner, inner), clampf(p.y, -inner, inner), clampf(p.z, -inner, inner))
				var dir := (p - clamped).normalized()
				positions.append(clamped + dir * radius)
				normals.append(dir)
		var cols := samples.size()
		for j in cols - 1:
			for i in cols - 1:
				var i0 := base + j * cols + i
				var i1 := i0 + 1
				var i2 := i0 + cols
				var i3 := i2 + 1
				for tri in [[i0, i1, i2], [i1, i3, i2]]:
					var a := positions[tri[0]]
					var b := positions[tri[1]]
					var c := positions[tri[2]]
					if (b - a).cross(c - a).dot(n) > 0.0:
						indices.append_array([tri[0], tri[2], tri[1]])
					else:
						indices.append_array([tri[0], tri[1], tri[2]])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _rebuild_dice() -> void:
	for body in _dice_bodies:
		if is_instance_valid(body):
			body.queue_free()
	_dice_bodies.clear()
	_dice_materials.clear()
	_face_normals.clear()
	_last_total = -1
	var count := clampi(int(_props.get("count", 1)), 1, 5)
	var sides := _sides_count()
	var spacing := 0.23
	var verts := _ico_vertices()
	var ico_mesh := _ico_mesh(verts) if sides == 20 else null
	var cube_mesh := _rounded_cube_mesh(D6_EDGE, D6_EDGE * 0.13) if sides == 6 else null
	if sides == 20:
		_assign_d20_numbers(verts)
	for i in count:
		var body := RigidBody3D.new()
		body.mass = 0.2
		body.linear_damp = 0.1
		body.angular_damp = 0.12
		body.continuous_cd = true
		body.freeze = true
		var phys := PhysicsMaterial.new()
		phys.friction = 0.6
		phys.bounce = 0.32
		body.physics_material_override = phys
		var rest_y := _rest_height(sides)
		body.position = Vector3((i - (count - 1) * 0.5) * spacing, FELT_TOP + rest_y, 0.02 * (1.0 if i % 2 == 0 else -1.0))

		var collision := CollisionShape3D.new()
		if sides == 6:
			var box := BoxShape3D.new()
			box.size = Vector3.ONE * D6_EDGE
			collision.shape = box
		else:
			var convex := ConvexPolygonShape3D.new()
			convex.points = PackedVector3Array(verts)
			collision.shape = convex
		body.add_child(collision)

		var visual := MeshInstance3D.new()
		visual.mesh = cube_mesh if sides == 6 else ico_mesh
		var material := StandardMaterial3D.new()
		if sides == 6:
			material.albedo_color = Color("ece0c2")
			material.roughness = 0.34
			material.clearcoat_enabled = true
			material.clearcoat = 0.35
			material.clearcoat_roughness = 0.35
			material.subsurf_scatter_enabled = true
			material.subsurf_scatter_strength = 0.25
		else:
			material.albedo_color = Color("20395c")
			material.roughness = 0.22
			material.metallic = 0.1
			material.clearcoat_enabled = true
			material.clearcoat = 0.8
			material.clearcoat_roughness = 0.15
		visual.material_override = material
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		body.add_child(visual)
		_dice_materials.append(material)
		if sides == 6:
			_add_d6_pips(body)
		else:
			_add_d20_numbers(body, verts)
		_dice_root.add_child(body)
		_dice_bodies.append(body)
		# Resting pose: a believable half-rolled orientation, never floating.
		var rest_value := _rng.randi_range(1, sides)
		_set_rest_pose(body, rest_value, _rng.randf() * TAU)
	_update_chalk()
	_apply_theme_colors()


func _rest_height(sides: int) -> float:
	if sides == 6:
		return D6_EDGE * 0.5
	return D20_RADIUS * 0.7947  # inradius / circumradius of an icosahedron


func _assign_d20_numbers(verts: Array[Vector3]) -> void:
	# Opposite faces sum to 21, as on a real die.
	var normals: Array[Vector3] = []
	for face in ICO_FACES:
		normals.append(((verts[face[0]] + verts[face[1]] + verts[face[2]]) / 3.0).normalized())
	var number_of_face: Array[int] = []
	number_of_face.resize(20)
	number_of_face.fill(0)
	var next := 1
	for i in 20:
		if number_of_face[i] != 0:
			continue
		var opposite := 0
		for j in 20:
			if normals[j].dot(normals[i]) < -0.99:
				opposite = j
				break
		number_of_face[i] = next
		number_of_face[opposite] = 21 - next
		next += 1
	_face_normals.resize(20)
	for i in 20:
		_face_normals[number_of_face[i] - 1] = normals[i]


func _face_of_number(verts: Array[Vector3], number: int) -> int:
	var n := _face_normals[number - 1]
	for i in 20:
		var f: Array = ICO_FACES[i]
		if ((verts[f[0]] + verts[f[1]] + verts[f[2]]) / 3.0).normalized().dot(n) > 0.99:
			return i
	return 0


func _add_d20_numbers(body: RigidBody3D, verts: Array[Vector3]) -> void:
	var font := load(NUMBER_FONT) as Font if ResourceLoader.exists(NUMBER_FONT) else ThemeDB.fallback_font
	for number in range(1, 21):
		var fi := _face_of_number(verts, number)
		var f: Array = ICO_FACES[fi]
		var centroid: Vector3 = (verts[f[0]] + verts[f[1]] + verts[f[2]]) / 3.0
		var n := centroid.normalized()
		var up_dir: Vector3 = (verts[f[0]] - centroid).normalized()
		var x_axis := up_dir.cross(n).normalized()
		var label := Label3D.new()
		label.text = str(number)
		label.font = font
		label.font_size = 64
		label.pixel_size = 0.00085 if number < 10 else 0.00068
		label.modulate = Color("f0cf7a")
		label.set_meta("openui_theme_keep_color", true)
		label.set_meta("openui_display_font", true)
		label.outline_size = 0
		label.shaded = false
		label.double_sided = false
		label.basis = Basis(x_axis, up_dir, n)
		label.position = centroid + n * 0.0012
		body.add_child(label)


func _add_d6_pips(body: RigidBody3D) -> void:
	var pip_mat := StandardMaterial3D.new()
	pip_mat.albedo_color = Color("2a1710")
	pip_mat.roughness = 0.5
	var pip_mesh := CylinderMesh.new()
	pip_mesh.top_radius = D6_EDGE * 0.075
	pip_mesh.bottom_radius = D6_EDGE * 0.075
	pip_mesh.height = 0.0014
	pip_mesh.radial_segments = 20
	pip_mesh.rings = 1
	for value in D6_NORMALS.keys():
		var n: Vector3 = D6_NORMALS[value]
		var u: Vector3 = n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
		var v: Vector3 = n.cross(u)
		for p in PIPS[value]:
			var pip := MeshInstance3D.new()
			pip.mesh = pip_mesh
			pip.material_override = pip_mat
			pip.basis = Basis(u, n, v)
			pip.position = n * (D6_EDGE * 0.5 + 0.0003) + u * (p.x * D6_EDGE * 0.25) + v * (p.y * D6_EDGE * 0.25)
			pip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			body.add_child(pip)


func _face_normal(sides: int, value: int) -> Vector3:
	if sides == 6:
		return D6_NORMALS[value]
	return _face_normals[value - 1]


func _set_rest_pose(body: Node3D, value: int, yaw: float) -> void:
	# Orient so `value`'s face points up, then spin around the vertical axis.
	var sides := _sides_count()
	var q := Quaternion(_face_normal(sides, value), Vector3.UP)
	body.basis = Basis(Vector3.UP, yaw) * Basis(q)
	body.position.y = FELT_TOP + _rest_height(sides)


# --- interaction ----------------------------------------------------------

func _on_hit_input(_camera: Camera3D, event: InputEvent, _position: Vector3, _normal: Vector3, _shape_idx: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_activate()


func _activate() -> void:
	if _rolling:
		return
	if Engine.is_editor_hint():
		var sides_count := _sides_count()
		var rolls: Array[int] = []
		for i in clampi(int(_props.get("count", 1)), 1, 5):
			rolls.append(_rng.randi_range(1, sides_count))
		var total := 0
		for value in rolls:
			total += value
		_last_total = total
		_update_chalk()
		activated.emit({
			"action": _props.get("action"),
			"roll": total if rolls.size() > 1 else (rolls[0] if not rolls.is_empty() else 0),
			"rolls": rolls,
		})
		return
	_throw_index += 1
	_roll_ticket += 1
	var ticket := _roll_ticket
	var seed := _props.get("seed")
	if seed != null:
		_rng.seed = int(seed) + _throw_index
	_target_rolls.clear()
	var sides := _sides_count()
	_chalk.text = "..."
	for i in _dice_bodies.size():
		var body := _dice_bodies[i]
		var roll := _rng.randi_range(1, sides)
		_target_rolls.append(roll)
		body.freeze = false
		body.sleeping = false
		body.position = Vector3((i - (_dice_bodies.size() - 1) * 0.5) * 0.2, 0.42 + i * 0.07, 0.2 + _rng.randf_range(-0.05, 0.05))
		body.rotation = Vector3(_rng.randf() * TAU, _rng.randf() * TAU, _rng.randf() * TAU)
		body.linear_velocity = Vector3.ZERO
		body.angular_velocity = Vector3.ZERO
		body.apply_central_impulse(Vector3(_rng.randf_range(-0.25, 0.25), _rng.randf_range(0.1, 0.35), _rng.randf_range(-0.55, -0.2)) * body.mass * 4.0)
		body.apply_torque_impulse(Vector3(_rng.randf_range(-0.07, 0.07), _rng.randf_range(-0.07, 0.07), _rng.randf_range(-0.07, 0.07)))
	_rolling = true
	_settle_time = 0.0
	sfx.emit("dice_throw")
	get_tree().create_timer(3.2).timeout.connect(func() -> void:
		if _rolling and ticket == _roll_ticket:
			_finish_roll()
	)


func _finish_roll() -> void:
	_rolling = false
	var sides := _sides_count()
	var rolls: Array[int] = []
	var tween := create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	for i in _dice_bodies.size():
		var body := _dice_bodies[i]
		var target := _target_rolls[i] if i < _target_rolls.size() else 1
		body.linear_velocity = Vector3.ZERO
		body.angular_velocity = Vector3.ZERO
		body.freeze = true
		rolls.append(target)
		# Settle onto the face the throw rolled: a short last tumble instead of a hard snap.
		var q := Quaternion(_face_normal(sides, target), Vector3.UP)
		var final_basis := Basis(Vector3.UP, _rng.randf() * TAU) * Basis(q)
		var start_q := body.basis.get_rotation_quaternion()
		var end_q := final_basis.get_rotation_quaternion()
		tween.tween_method(func(t: float) -> void:
			if is_instance_valid(body):
				body.basis = Basis(start_q.slerp(end_q, t))
		, 0.0, 1.0, 0.2)
		tween.tween_property(body, "position:y", FELT_TOP + _rest_height(sides), 0.2)
	var total := 0
	for value in rolls:
		total += value
	_last_total = total
	tween.chain().tween_callback(func() -> void:
		_update_chalk()
		sfx.emit("dice_settle")
		activated.emit({
			"action": _props.get("action"),
			"roll": total if rolls.size() > 1 else (rolls[0] if not rolls.is_empty() else 0),
			"rolls": rolls,
		})
	)


func _sides_count() -> int:
	return 20 if str(_props.get("sides", "d6")).to_lower() == "d20" else 6


func _editor_reconfigure() -> void:
	if not Engine.is_editor_hint() or _syncing_exports:
		return
	configure(_props_from_exports())


func _sync_exports_from_props() -> void:
	_syncing_exports = true
	sides = str(_props.get("sides", sides))
	count = clampi(int(_props.get("count", count)), 1, 5)
	action = _props.get("action", action) if _props.get("action", action) is Dictionary else {}
	seed = int(_props.get("seed", seed)) if _props.get("seed", null) != null else 0
	_syncing_exports = false


func _props_from_exports() -> Dictionary:
	return {
		"sides": sides,
		"count": count,
		"action": action,
		"seed": null if seed == 0 else seed,
	}

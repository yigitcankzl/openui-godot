extends Node3D

signal activated(event: Dictionary)
signal sfx(name: String)

const FONT_PATH := "res://assets/fonts/im_fell_english/IMFellEnglish-Regular.ttf"

var _props: Dictionary = {
	"title": "New Task",
	"body": "Meet the blacksmith before sundown.",
	"reward": "18 gold",
	"difficulty": "Easy",
	"action": "",
}

var _built := false
var _focused := false
var _active := false
var _going_away := false

var _paper_root := Node3D.new()
var _paper_mesh := MeshInstance3D.new()
var _pin := MeshInstance3D.new()
var _pin_head := MeshInstance3D.new()
var _title := Label3D.new()
var _body := Label3D.new()
var _meta := Label3D.new()
var _hit := Area3D.new()
var _dust := GPUParticles3D.new()

var _paper_material := StandardMaterial3D.new()
var _ink_color := Color("2f1f10")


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
	_going_away = false
	_active = true
	scale = Vector3.ONE
	visible = true
	_paper_root.position = Vector3(-0.28, 0.58, 0.08)
	_paper_root.rotation = Vector3(0.42, 0.1, -0.45)
	_paper_root.scale = Vector3.ONE * 0.9
	sfx.emit("note_flutter")
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(_paper_root, "position", Vector3.ZERO, 0.42)
	tween.parallel().tween_property(_paper_root, "rotation", Vector3(0.02, 0.0, 0.0), 0.42)
	tween.parallel().tween_property(_paper_root, "scale", Vector3.ONE, 0.42)
	tween.chain().tween_property(_paper_root, "rotation:z", 0.08, 0.06)
	tween.tween_property(_paper_root, "rotation:z", -0.05, 0.08)
	tween.tween_property(_paper_root, "rotation:z", 0.02, 0.08)
	tween.tween_callback(func() -> void:
		sfx.emit("note_pin")
	)


func disappear() -> void:
	if _going_away:
		return
	_going_away = true
	var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.set_parallel(true)
	tween.tween_property(self, "scale", Vector3.ONE * 0.03, 0.22)
	tween.tween_property(self, "position:y", position.y - 0.2, 0.22)
	tween.tween_property(_paper_mesh, "transparency", 1.0, 0.22)
	tween.chain().tween_callback(queue_free)


func set_focused(on: bool) -> void:
	_focused = on
	_paper_material.emission_enabled = on
	_paper_material.emission = Color("f4c87d") if on else Color.BLACK
	_paper_material.emission_energy_multiplier = 0.45 if on else 0.0
	var target_scale := Vector3.ONE * (1.05 if on else 1.0)
	create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT).tween_property(_paper_root, "scale", target_scale, 0.14)


func _unhandled_input(event: InputEvent) -> void:
	if not _focused or not _active:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		_activate()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_build_meshes()
	_build_text()
	_build_interaction()
	_build_particles()
	_apply_props()


func _build_meshes() -> void:
	add_child(_paper_root)
	var paper := PlaneMesh.new()
	paper.size = Vector2(0.84, 0.58)
	paper.subdivide_width = 20
	paper.subdivide_depth = 6
	_paper_mesh.mesh = paper
	_paper_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_paper_mesh.position = Vector3(0, 0, -0.005)
	_paper_material.albedo_texture = _paper_texture()
	_paper_material.roughness = 0.97
	_paper_material.metallic = 0.0
	_paper_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_paper_material.normal_enabled = false
	_paper_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_paper_mesh.material_override = _paper_material
	_paper_root.add_child(_paper_mesh)

	var curve := ShaderMaterial.new()
	curve.shader = Shader.new()
	curve.shader.code = "shader_type spatial;\nrender_mode cull_disabled;\nuniform float curl = 0.07;\nvoid vertex(){ float u = UV.x * 3.1415926; VERTEX.z += sin(u) * curl; }\n"
	_paper_mesh.material_overlay = curve

	var pin_mesh := CylinderMesh.new()
	pin_mesh.height = 0.07
	pin_mesh.top_radius = 0.008
	pin_mesh.bottom_radius = 0.008
	_pin.mesh = pin_mesh
	_pin.position = Vector3(0.0, 0.26, -0.016)
	_pin.rotation.x = PI * 0.5
	var pin_material := StandardMaterial3D.new()
	pin_material.albedo_color = Color("9e9d9b")
	pin_material.roughness = 0.3
	_pin.material_override = pin_material
	_paper_root.add_child(_pin)

	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.017
	head_mesh.height = 0.034
	_pin_head.mesh = head_mesh
	_pin_head.position = Vector3(0.0, 0.28, -0.012)
	var head_material := StandardMaterial3D.new()
	head_material.albedo_color = Color("be2f2f")
	head_material.roughness = 0.35
	_pin_head.material_override = head_material
	_paper_root.add_child(_pin_head)


func _build_text() -> void:
	var font := _load_serif_font()
	_title.position = Vector3(-0.35, 0.18, 0.01)
	_title.font = font
	_title.font_size = 34
	_title.pixel_size = 0.00125
	_title.modulate = _ink_color
	_title.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	_title.no_depth_test = false
	_title.outline_size = 0
	_paper_root.add_child(_title)

	_body.position = Vector3(-0.34, 0.06, 0.01)
	_body.font = font
	_body.font_size = 23
	_body.pixel_size = 0.00115
	_body.width = 560.0
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.modulate = _ink_color
	_body.outline_size = 0
	_body.no_depth_test = false
	_paper_root.add_child(_body)

	_meta.position = Vector3(-0.34, -0.19, 0.01)
	_meta.font = font
	_meta.font_size = 22
	_meta.pixel_size = 0.0011
	_meta.modulate = Color("5c3b1e")
	_meta.outline_size = 0
	_meta.no_depth_test = false
	_paper_root.add_child(_meta)


func _build_interaction() -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.9, 0.65, 0.08)
	shape.shape = box
	_hit.input_ray_pickable = true
	_hit.add_child(shape)
	add_child(_hit)
	_hit.input_event.connect(_on_hit_input)
	_hit.mouse_entered.connect(func() -> void:
		set_focused(true)
	)
	_hit.mouse_exited.connect(func() -> void:
		set_focused(false)
	)


func _build_particles() -> void:
	_dust.one_shot = true
	_dust.amount = 28
	_dust.lifetime = 0.45
	_dust.explosiveness = 0.9
	_dust.draw_pass_1 = QuadMesh.new()
	var material := ParticleProcessMaterial.new()
	material.gravity = Vector3(0, -2.3, 0)
	material.initial_velocity_min = 0.35
	material.initial_velocity_max = 0.7
	material.scale_min = 0.03
	material.scale_max = 0.06
	material.angle_min = -90
	material.angle_max = 90
	_dust.process_material = material
	_dust.position = Vector3(0, 0.02, -0.02)
	add_child(_dust)


func _apply_props() -> void:
	_title.text = str(_props.get("title", "Note")).substr(0, 42)
	_body.text = str(_props.get("body", "")).substr(0, 180)
	var reward := str(_props.get("reward", ""))
	var difficulty := str(_props.get("difficulty", ""))
	_meta.text = "Reward: %s   |   %s" % [reward, difficulty]


func _paper_texture() -> Texture2D:
	var image := Image.create(512, 320, false, Image.FORMAT_RGBA8)
	image.fill(Color("ddc08f"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 77137
	for y in image.get_height():
		for x in image.get_width():
			var grain := rng.randf_range(-0.08, 0.08)
			var stain := sin(float(x) * 0.022) * 0.02 + cos(float(y) * 0.028) * 0.015
			var shade := clamp(0.95 + grain + stain, 0.75, 1.08)
			var c := Color(0.88 * shade, 0.75 * shade, 0.55 * shade, 1.0)
			if x % 113 == 0 or y % 79 == 0:
				c = c.darkened(0.05)
			image.set_pixel(x, y, c)
	return ImageTexture.create_from_image(image)


func _load_serif_font() -> Font:
	if ResourceLoader.exists(FONT_PATH):
		return load(FONT_PATH) as Font
	return ThemeDB.fallback_font


func _on_hit_input(_camera: Camera3D, event: InputEvent, _position: Vector3, _normal: Vector3, _shape_idx: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_activate()


func _activate() -> void:
	if not _active or _going_away:
		return
	_going_away = true
	sfx.emit("note_rip")
	_dust.restart()
	_dust.emitting = true
	var target := global_position + Vector3(0, 0.35, -0.9)
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		target = cam.global_position - cam.global_basis.z * 0.72 - cam.global_basis.x * 0.23 + cam.global_basis.y * 0.06
	activated.emit({
		"action": _props.get("action"),
		"title": _props.get("title"),
		"reward": _props.get("reward"),
		"difficulty": _props.get("difficulty"),
	})
	var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.set_parallel(true)
	tween.tween_property(self, "global_position", target, 0.45)
	tween.tween_property(_paper_root, "rotation:z", _paper_root.rotation.z - 0.45, 0.45)
	tween.tween_property(_paper_root, "scale", Vector3.ONE * 0.2, 0.45)
	tween.chain().tween_callback(func() -> void:
		queue_free()
	)

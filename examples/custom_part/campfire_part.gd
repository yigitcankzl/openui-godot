extends Node3D

signal activated(event: Dictionary)

var props: Dictionary = {}
var _intensity := 1.0
var _action: Dictionary = {}
var _outline := StandardMaterial3D.new()
var _logs := MeshInstance3D.new()
var _flame := GPUParticles3D.new()
var _light := OmniLight3D.new()
var _hit := Area3D.new()


func _ready() -> void:
	_setup_outline()
	_build_logs()
	_build_flame()
	_build_light()
	_build_hit_area()


func configure(next: Dictionary) -> void:
	props = next
	_intensity = clampf(float(next.get("intensity", 1.0)), 0.2, 3.0)
	_action = next.get("action", {}) if next.get("action", {}) is Dictionary else {}
	_apply_intensity()


func appear() -> void:
	if Engine.is_editor_hint():
		return
	var target := scale
	scale = target * 0.05
	create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(self, "scale", target, 0.2)


func disappear() -> void:
	if Engine.is_editor_hint():
		queue_free()
		return
	var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(self, "scale", scale * 0.06, 0.14)
	tween.parallel().tween_property(self, "position:y", position.y - 0.12, 0.14)
	tween.tween_callback(queue_free)


func set_focused(on: bool) -> void:
	_logs.material_overlay = _outline if on else null


func interaction_label() -> String:
	return "[E] Stoke fire"


func activate() -> void:
	_pulse()
	activated.emit({"action": _action, "intensity": _intensity, "label": "Stoke the campfire"})


func _setup_outline() -> void:
	_outline.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_outline.albedo_color = Color("ffd17e")
	_outline.emission_enabled = true
	_outline.emission = Color("ff8b3a")
	_outline.emission_energy_multiplier = 1.8
	_outline.cull_mode = BaseMaterial3D.CULL_FRONT
	_outline.grow = true
	_outline.grow_amount = 0.014


func _build_logs() -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.18
	mesh.bottom_radius = 0.2
	mesh.height = 0.16
	_logs.mesh = mesh
	_logs.rotation_degrees = Vector3(90, 0, 0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("4b2e1f")
	mat.roughness = 0.92
	_logs.material_override = mat
	add_child(_logs)


func _build_flame() -> void:
	_flame.amount = 64
	_flame.lifetime = 0.85
	_flame.explosiveness = 0.1
	_flame.draw_pass_1 = QuadMesh.new()
	var quad := _flame.draw_pass_1 as QuadMesh
	quad.size = Vector2(0.16, 0.16)
	var sprite := StandardMaterial3D.new()
	sprite.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sprite.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sprite.albedo_color = Color("ffb25c", 0.86)
	quad.material = sprite
	var process := ParticleProcessMaterial.new()
	process.gravity = Vector3(0, 0.55, 0)
	process.direction = Vector3(0, 1, 0)
	process.initial_velocity_min = 0.06
	process.initial_velocity_max = 0.24
	process.scale_min = 0.45
	process.scale_max = 1.15
	process.angle_min = -15
	process.angle_max = 15
	process.damping_min = 0.3
	process.damping_max = 0.7
	process.color = Color("ff9138", 0.9)
	_flame.process_material = process
	_flame.position = Vector3(0, 0.06, 0)
	add_child(_flame)


func _build_light() -> void:
	_light.position = Vector3(0, 0.24, 0)
	_light.omni_range = 3.2
	_light.light_color = Color("ffb866")
	add_child(_light)


func _build_hit_area() -> void:
	_hit.collision_layer = 8
	_hit.collision_mask = 0
	_hit.set_meta("openui_part", self)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.28
	capsule.height = 0.5
	shape.shape = capsule
	shape.position = Vector3(0, 0.28, 0)
	_hit.add_child(shape)
	add_child(_hit)


func _apply_intensity() -> void:
	_flame.amount = int(42 + _intensity * 42.0)
	_flame.speed_scale = 0.7 + _intensity * 0.5
	_light.light_energy = 0.9 + _intensity * 2.1
	_light.omni_range = 2.4 + _intensity * 1.7


func _pulse() -> void:
	if Engine.is_editor_hint():
		return
	var start_energy := _light.light_energy
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(_light, "light_energy", start_energy * 1.6, 0.08)
	tween.tween_property(_light, "light_energy", start_energy, 0.22)

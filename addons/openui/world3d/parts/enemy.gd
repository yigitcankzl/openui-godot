extends Node3D

signal activated(event: Dictionary)
signal sfx(name: String)

const FALLBACK_MODELS := [
	"res://assets/kaykit_adventurers/characters/Barbarian.glb",
	"res://assets/kaykit_adventurers/characters/Rogue_Hooded.glb",
]

var _props: Dictionary = {
	"name": "Bandit",
	"model": "",
	"hp": 14,
	"max_hp": 14,
	"action": "",
}

var _built := false
var _focused := false
var _dead := false
var _hp := 14
var _max_hp := 14
var _last_model := ""

var _actor_root := Node3D.new()
var _model_root := Node3D.new()
var _hit := Area3D.new()
var _smoke := GPUParticles3D.new()
var _flash := OmniLight3D.new()
var _health_sprite := Sprite3D.new()
var _health_viewport := SubViewport.new()
var _hp_fill := ColorRect.new()
var _hp_text := Label.new()
var _name_text := Label.new()

var _mesh_materials: Array[StandardMaterial3D] = []


func _ready() -> void:
	_ensure_built()
	set_process_unhandled_input(true)


func configure(props: Dictionary) -> void:
	_ensure_built()
	var previous_hp := _hp
	_props = _props.duplicate(true)
	for key in props.keys():
		_props[key] = props[key]
	_max_hp = maxi(1, int(_props.get("max_hp", previous_hp)))
	_hp = clampi(int(_props.get("hp", previous_hp)), 0, _max_hp)
	_sync_model()
	_sync_health()
	if _hp <= 0 and not _dead:
		_die()
	elif _hp < previous_hp and not _dead:
		_hit_reaction()


func appear() -> void:
	_ensure_built()
	visible = true
	_dead = false
	_actor_root.position = Vector3(0, -0.52, 0)
	_actor_root.rotation = Vector3(0, 0, 0)
	_actor_root.scale = Vector3.ONE * 0.86
	_smoke.restart()
	_smoke.emitting = true
	_flash.light_energy = 0.0
	var tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.set_parallel(true)
	tween.tween_property(_actor_root, "position:y", 0.0, 0.55)
	tween.tween_property(_actor_root, "scale", Vector3.ONE, 0.55)
	tween.chain().tween_callback(func() -> void:
		sfx.emit("enemy_spawn")
	)


func disappear() -> void:
	var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.set_parallel(true)
	tween.tween_property(self, "position:y", position.y - 0.2, 0.2)
	tween.tween_property(self, "scale", Vector3.ONE * 0.05, 0.2)
	tween.chain().tween_callback(queue_free)


func set_focused(on: bool) -> void:
	_focused = on
	_health_sprite.modulate = Color("ffe3a8") if on else Color.WHITE
	var scale_target := Vector3.ONE * (1.045 if on else 1.0)
	create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT).tween_property(_actor_root, "scale", scale_target, 0.12)


func _unhandled_input(event: InputEvent) -> void:
	if not _focused or _dead:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		_activate()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	add_child(_actor_root)
	_actor_root.add_child(_model_root)
	_build_interaction()
	_build_spawn_fx()
	_build_health_billboard()
	_sync_model()
	_sync_health()


func _build_interaction() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.36
	capsule.height = 1.45
	shape.shape = capsule
	shape.position = Vector3(0, 0.9, 0)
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


func _build_spawn_fx() -> void:
	_smoke.one_shot = true
	_smoke.emitting = false
	_smoke.amount = 60
	_smoke.lifetime = 0.75
	_smoke.explosiveness = 0.6
	_smoke.position = Vector3(0, 0.12, 0)
	var puff := SphereMesh.new()
	puff.radius = 0.055
	puff.height = 0.11
	_smoke.draw_pass_1 = puff
	var process := ParticleProcessMaterial.new()
	process.gravity = Vector3(0, -1.2, 0)
	process.initial_velocity_min = 0.7
	process.initial_velocity_max = 1.4
	process.scale_min = 0.65
	process.scale_max = 1.1
	process.color = Color("90857b", 0.65)
	_smoke.process_material = process
	add_child(_smoke)

	_flash.light_color = Color("ffd6b2")
	_flash.omni_range = 2.2
	_flash.position = Vector3(0, 1.1, 0.15)
	_flash.light_energy = 0.0
	add_child(_flash)


func _build_health_billboard() -> void:
	_health_viewport.disable_3d = true
	_health_viewport.size = Vector2i(256, 72)
	_health_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_health_viewport.transparent_bg = true

	var root_control := Control.new()
	root_control.set_anchors_preset(Control.PRESET_FULL_RECT)
	_health_viewport.add_child(root_control)

	var panel := ColorRect.new()
	panel.color = Color(0, 0, 0, 0.45)
	panel.position = Vector2(6, 14)
	panel.size = Vector2(244, 50)
	root_control.add_child(panel)

	var hp_back := ColorRect.new()
	hp_back.color = Color("3b1c1c")
	hp_back.position = Vector2(14, 40)
	hp_back.size = Vector2(228, 12)
	root_control.add_child(hp_back)

	_hp_fill.color = Color("d75454")
	_hp_fill.position = Vector2(14, 40)
	_hp_fill.size = Vector2(228, 12)
	root_control.add_child(_hp_fill)

	_name_text.position = Vector2(14, 16)
	_name_text.size = Vector2(228, 18)
	_name_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_name_text.add_theme_font_size_override("font_size", 14)
	_name_text.add_theme_color_override("font_color", Color("f6e5c5"))
	root_control.add_child(_name_text)

	_hp_text.position = Vector2(14, 30)
	_hp_text.size = Vector2(228, 14)
	_hp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_hp_text.add_theme_font_size_override("font_size", 12)
	_hp_text.add_theme_color_override("font_color", Color("ffd8a6"))
	root_control.add_child(_hp_text)

	add_child(_health_viewport)
	_health_sprite.texture = _health_viewport.get_texture()
	_health_sprite.position = Vector3(0, 2.0, 0)
	_health_sprite.pixel_size = 0.0022
	_health_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(_health_sprite)


func _sync_model() -> void:
	var requested := str(_props.get("model", ""))
	var model_path := _resolve_model_path(requested)
	if model_path.is_empty():
		return
	if model_path == _last_model and _model_root.get_child_count() > 0:
		return
	_last_model = model_path
	for child in _model_root.get_children():
		child.queue_free()
	_mesh_materials.clear()
	var packed := load(model_path) as PackedScene
	if packed == null:
		return
	var model := packed.instantiate() as Node3D
	model.scale = Vector3.ONE * 0.32
	model.rotation = Vector3(0, PI, 0)
	_model_root.add_child(model)
	_cache_mesh_materials(model)


func _resolve_model_path(requested: String) -> String:
	if not requested.is_empty() and ResourceLoader.exists(requested):
		return requested
	for candidate in FALLBACK_MODELS:
		if ResourceLoader.exists(candidate):
			return candidate
	return ""


func _cache_mesh_materials(root: Node3D) -> void:
	for mesh_node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := mesh_node as MeshInstance3D
		var mat := mesh.material_override as StandardMaterial3D
		if mat == null:
			var active := mesh.get_active_material(0)
			mat = (active.duplicate() as StandardMaterial3D) if active is StandardMaterial3D else StandardMaterial3D.new()
		else:
			mat = mat.duplicate() as StandardMaterial3D
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mesh.material_override = mat
		_mesh_materials.append(mat)


func _sync_health() -> void:
	_name_text.text = str(_props.get("name", "Enemy")).substr(0, 24)
	_hp_text.text = "HP %d / %d" % [_hp, _max_hp]
	var ratio := clamp(float(_hp) / float(_max_hp), 0.0, 1.0)
	_hp_fill.size.x = 228.0 * ratio
	_hp_fill.color = Color("cb473f").lerp(Color("5ec66f"), ratio)


func _hit_reaction() -> void:
	sfx.emit("enemy_hit")
	_flash.light_energy = 2.8
	create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT).tween_property(_flash, "light_energy", 0.0, 0.22)
	var knock := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	knock.tween_property(_actor_root, "position", Vector3(0, 0.03, 0.2), 0.08)
	knock.tween_property(_actor_root, "position", Vector3.ZERO, 0.16)
	for mat in _mesh_materials:
		mat.emission_enabled = true
		mat.emission = Color("ffd4cc")
		mat.emission_energy_multiplier = 0.9
	create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN).tween_method(func(value: float) -> void:
		for mat in _mesh_materials:
			mat.emission_energy_multiplier = value
	, 0.9, 0.0, 0.18)


func _die() -> void:
	_dead = true
	sfx.emit("enemy_die")
	_hit.input_ray_pickable = false
	_hit.monitoring = false
	var fall := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.set_parallel(true)
	fall.tween_property(_actor_root, "rotation:x", -1.25, 0.52)
	fall.tween_property(_actor_root, "position:y", -0.24, 0.52)
	fall.tween_method(func(alpha: float) -> void:
		_set_alpha(alpha)
	, 1.0, 0.0, 0.62)


func _set_alpha(alpha: float) -> void:
	for mat in _mesh_materials:
		var c := mat.albedo_color
		c.a = alpha
		mat.albedo_color = c
	_health_sprite.modulate.a = alpha


func _on_hit_input(_camera: Camera3D, event: InputEvent, _position: Vector3, _normal: Vector3, _shape_idx: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_activate()


func _activate() -> void:
	if _dead:
		return
	sfx.emit("enemy_target")
	activated.emit({
		"action": _props.get("action"),
		"name": _props.get("name"),
		"hp": _hp,
		"max_hp": _max_hp,
	})

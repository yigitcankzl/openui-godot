@tool
extends Node3D

signal activated(event: Dictionary)
signal sfx(name: String)

const FONT_PATH := "res://assets/fonts/im_fell_english/IMFellEnglish-Regular.ttf"
const FONT_SC_PATH := "res://assets/fonts/im_fell_english_sc/IMFellEnglishSC-Regular.ttf"
const PAPER_SIZE := Vector2(0.64, 0.8)
const REST_TILT := -0.035

const PAPER_SHADER := """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

uniform vec2 paper_size = vec2(0.64, 0.8);
uniform float curl = 0.022;
uniform float glow = 0.0;
uniform float dissolve = 0.0;
uniform vec3 paper_light : source_color = vec3(0.93, 0.84, 0.64);
uniform vec3 paper_dark : source_color = vec3(0.84, 0.72, 0.5);
uniform vec3 burn_color : source_color = vec3(0.36, 0.2, 0.09);
uniform sampler2D blotch : repeat_enable, filter_linear_mipmap;
uniform sampler2D fiber : repeat_enable, filter_linear_mipmap;

float edge_dist(vec2 uv) {
	vec2 m = min(uv, 1.0 - uv) * paper_size;
	return min(m.x, m.y);
}

void vertex() {
	float v = 0.5 - VERTEX.y / paper_size.y;
	float t = clamp((v - 0.5) / 0.5, 0.0, 1.0);
	float side = abs(VERTEX.x) / (paper_size.x * 0.5);
	VERTEX.z += curl * (t * t * (0.55 + 0.45 * side * side)) + curl * 0.25 * side * side * (1.0 - t);
	float dzdy = -curl * 2.0 * t * (0.55 + 0.45 * side * side) / (0.5 * paper_size.y);
	NORMAL = normalize(vec3(0.0, -dzdy, 1.0));
}

void fragment() {
	float d = edge_dist(UV);
	float torn = (texture(fiber, UV * 1.7).r - 0.5) * 0.02 + 0.004;
	float n_big = texture(blotch, UV * 1.3).r;
	float n_mid = texture(blotch, UV * 3.7 + 0.31).r;
	float n_fine = texture(fiber, UV * vec2(9.0, 11.0)).r;
	if (d < torn) discard;
	if (n_big < dissolve * 1.1 - 0.05) discard;
	vec3 col = mix(paper_dark, paper_light, smoothstep(0.2, 0.9, n_big * 0.7 + n_mid * 0.45));
	col *= 0.9 + 0.2 * n_fine;
	// folded-letter creases
	float crease_h = smoothstep(0.004, 0.0, abs(UV.y - 0.5)) * 0.22;
	float crease_v = smoothstep(0.004, 0.0, abs(UV.x - 0.5)) * 0.14;
	col *= 1.0 - crease_h - crease_v;
	// aged, scorched border and corner stains
	float edge = 1.0 - smoothstep(0.0, 0.065, d + (n_mid - 0.5) * 0.04);
	col = mix(col, burn_color, edge * 0.85);
	float stain = smoothstep(0.58, 0.8, texture(blotch, UV * 0.8 + 0.6).r) * 0.22;
	col = mix(col, paper_dark * 0.7, stain);
	// ink rules (title underline and reward divider)
	float rule1 = smoothstep(0.0022, 0.0009, abs((0.5 - UV.y) * paper_size.y - 0.13)) * step(abs(UV.x - 0.5), 0.36);
	float rule2 = smoothstep(0.0022, 0.0009, abs((0.5 - UV.y) * paper_size.y + 0.205)) * step(abs(UV.x - 0.5), 0.36);
	col = mix(col, vec3(0.2, 0.12, 0.06), max(rule1, rule2) * 0.85);
	ALBEDO = col;
	ROUGHNESS = 0.92;
	SPECULAR = 0.15;
	EMISSION = vec3(1.0, 0.78, 0.4) * glow * (0.25 + 0.2 * n_big) * col;
}
"""

var _props: Dictionary = {
	"title": "New Task",
	"body": "Meet the blacksmith before sundown.",
	"reward": "18 gold",
	"difficulty": "Easy",
	"action": "",
}

@export var title: String = "New Task":
	set(value):
		title = value
		_editor_reconfigure()
@export_multiline var body: String = "Meet the blacksmith before sundown.":
	set(value):
		body = value
		_editor_reconfigure()
@export var reward: String = "18 gold":
	set(value):
		reward = value
		_editor_reconfigure()
@export_enum("Easy", "Medium", "Hard") var difficulty: String = "Easy":
	set(value):
		difficulty = value
		_editor_reconfigure()
@export var action: Dictionary = {}:
	set(value):
		action = value
		_editor_reconfigure()

var _built := false
var _focused := false
var _active := false
var _going_away := false
var _syncing_exports := false

var _paper_root := Node3D.new()
var _paper_mesh := MeshInstance3D.new()
var _title := Label3D.new()
var _body := Label3D.new()
var _reward := Label3D.new()
var _seal_label := Label3D.new()
var _seal := MeshInstance3D.new()
var _coin: Node3D
var _hit := Area3D.new()
var _dust := GPUParticles3D.new()
var _paper_material := ShaderMaterial.new()
var _ink_color := Color("2a1a0c")
var _texts: Array[Label3D] = []


func _ready() -> void:
	_ensure_built()
	set_process_unhandled_input(true)


func configure(props: Dictionary) -> void:
	_ensure_built()
	_props = _props.duplicate(true)
	for key in props.keys():
		_props[key] = props[key]
	_sync_exports_from_props()
	_apply_props()


func appear() -> void:
	_ensure_built()
	if Engine.is_editor_hint():
		_going_away = false
		_active = true
		visible = true
		scale = Vector3.ONE
		_paper_root.position = Vector3.ZERO
		_paper_root.rotation = Vector3(0.0, 0.0, REST_TILT)
		_paper_root.scale = Vector3.ONE
		_paper_material.set_shader_parameter("dissolve", 0.0)
		return
	_going_away = false
	_active = true
	scale = Vector3.ONE
	visible = true
	_paper_material.set_shader_parameter("dissolve", 0.0)
	_paper_root.position = Vector3(-0.28, 0.58, 0.08)
	_paper_root.rotation = Vector3(0.42, 0.1, -0.45)
	_paper_root.scale = Vector3.ONE * 0.9
	sfx.emit("note_flutter")
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(_paper_root, "position", Vector3.ZERO, 0.42)
	tween.parallel().tween_property(_paper_root, "rotation", Vector3(0.0, 0.0, 0.0), 0.42)
	tween.parallel().tween_property(_paper_root, "scale", Vector3.ONE, 0.42)
	tween.chain().tween_property(_paper_root, "rotation:z", 0.06, 0.06)
	tween.tween_property(_paper_root, "rotation:z", -0.07, 0.08)
	tween.tween_property(_paper_root, "rotation:z", REST_TILT, 0.08)
	tween.tween_callback(func() -> void:
		sfx.emit("note_pin")
	)


func disappear() -> void:
	if Engine.is_editor_hint():
		queue_free()
		return
	if _going_away:
		return
	_going_away = true
	var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.set_parallel(true)
	tween.tween_property(self, "scale", Vector3.ONE * 0.03, 0.22)
	tween.tween_property(self, "position:y", position.y - 0.2, 0.22)
	tween.tween_method(func(v: float) -> void:
		_paper_material.set_shader_parameter("dissolve", v)
	, 0.0, 1.0, 0.22)
	tween.chain().tween_callback(queue_free)


func set_focused(on: bool) -> void:
	_focused = on
	var glow := 1.0 if on else 0.0
	if Engine.is_editor_hint():
		_paper_material.set_shader_parameter("glow", glow)
		_paper_root.scale = Vector3.ONE * (1.06 if on else 1.0)
		_paper_root.position.z = 0.03 if on else 0.0
		return
	create_tween().tween_method(func(v: float) -> void:
		_paper_material.set_shader_parameter("glow", v)
	, float(_paper_material.get_shader_parameter("glow")), glow, 0.14)
	var target_scale := Vector3.ONE * (1.06 if on else 1.0)
	var tw := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT).set_parallel(true)
	tw.tween_property(_paper_root, "scale", target_scale, 0.14)
	tw.tween_property(_paper_root, "position:z", 0.03 if on else 0.0, 0.14)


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


func _noise_tex(seed_value: int, freq: float) -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	noise.frequency = freq
	noise.seed = seed_value
	var tex := NoiseTexture2D.new()
	tex.noise = noise
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	return tex


func _build_meshes() -> void:
	add_child(_paper_root)
	_paper_root.rotation.z = REST_TILT
	var paper := PlaneMesh.new()
	paper.orientation = PlaneMesh.FACE_Z
	paper.size = PAPER_SIZE
	paper.subdivide_width = 24
	paper.subdivide_depth = 30
	_paper_mesh.mesh = paper
	_paper_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var shader := Shader.new()
	shader.code = PAPER_SHADER
	_paper_material.shader = shader
	_paper_material.set_shader_parameter("paper_size", PAPER_SIZE)
	_paper_material.set_shader_parameter("glow", 0.0)
	_paper_material.set_shader_parameter("dissolve", 0.0)
	_paper_material.set_shader_parameter("blotch", _noise_tex(311, 0.012))
	_paper_material.set_shader_parameter("fiber", _noise_tex(97, 0.04))
	_paper_mesh.material_override = _paper_material
	_paper_root.add_child(_paper_mesh)

	# Iron nail with a domed head and a soft contact shadow ring on the paper.
	var nail_mat := StandardMaterial3D.new()
	nail_mat.albedo_color = Color("3d3a38")
	nail_mat.metallic = 0.85
	nail_mat.roughness = 0.38
	var shaft := MeshInstance3D.new()
	var shaft_mesh := CylinderMesh.new()
	shaft_mesh.top_radius = 0.004
	shaft_mesh.bottom_radius = 0.003
	shaft_mesh.height = 0.05
	shaft_mesh.radial_segments = 8
	shaft.mesh = shaft_mesh
	shaft.rotation.x = PI * 0.5
	shaft.position = Vector3(0, 0.325, 0.0)
	shaft.material_override = nail_mat
	_paper_root.add_child(shaft)
	var head := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.02
	head_mesh.height = 0.022
	head_mesh.radial_segments = 20
	head_mesh.rings = 6
	head.mesh = head_mesh
	head.position = Vector3(0, 0.325, 0.016)
	head.material_override = nail_mat
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_paper_root.add_child(head)
	var ring := MeshInstance3D.new()
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.017
	ring_mesh.outer_radius = 0.024
	ring_mesh.rings = 20
	ring_mesh.ring_segments = 6
	ring.mesh = ring_mesh
	ring.rotation.x = PI * 0.5
	ring.scale = Vector3(1, 0.12, 1)
	ring.position = Vector3(0, 0.325, 0.006)
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color("2b1d12")
	ring_mat.roughness = 1.0
	ring.material_override = ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_paper_root.add_child(ring)

	# Red wax seal carrying the difficulty.
	var seal_mesh := CylinderMesh.new()
	seal_mesh.top_radius = 0.052
	seal_mesh.bottom_radius = 0.058
	seal_mesh.height = 0.012
	seal_mesh.radial_segments = 24
	_seal.mesh = seal_mesh
	_seal.rotation.x = PI * 0.5
	_seal.position = Vector3(0.2, -0.29, 0.03)
	var seal_mat := StandardMaterial3D.new()
	seal_mat.albedo_color = Color("9b2424")
	seal_mat.roughness = 0.35
	seal_mat.clearcoat_enabled = true
	seal_mat.clearcoat = 0.6
	_seal.material_override = seal_mat
	_paper_root.add_child(_seal)

	if true:
		_coin = _make_coin()
		_coin.position = Vector3(-0.215, -0.29, 0.035)
		_paper_root.add_child(_coin)


func _make_coin() -> Node3D:
	var coin := Node3D.new()
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color("e2b13c")
	gold.metallic = 0.7
	gold.roughness = 0.32
	gold.emission_enabled = true
	gold.emission = Color("8a5a12")
	gold.emission_energy_multiplier = 0.45
	var disc := MeshInstance3D.new()
	var disc_mesh := CylinderMesh.new()
	disc_mesh.top_radius = 0.034
	disc_mesh.bottom_radius = 0.034
	disc_mesh.height = 0.008
	disc_mesh.radial_segments = 28
	disc.mesh = disc_mesh
	disc.rotation.x = PI * 0.5
	disc.material_override = gold
	coin.add_child(disc)
	var rim := MeshInstance3D.new()
	var rim_mesh := TorusMesh.new()
	rim_mesh.inner_radius = 0.027
	rim_mesh.outer_radius = 0.035
	rim_mesh.rings = 28
	rim_mesh.ring_segments = 8
	rim.mesh = rim_mesh
	rim.rotation.x = PI * 0.5
	rim.position.z = 0.004
	rim.material_override = gold
	coin.add_child(rim)
	var mark := Label3D.new()
	mark.text = "G"
	mark.font = _load_font(FONT_SC_PATH)
	mark.font_size = 48
	mark.pixel_size = 0.0007
	mark.modulate = Color("7a4a0e")
	mark.outline_size = 0
	mark.shaded = false
	mark.position = Vector3(0, 0, 0.0055)
	coin.add_child(mark)
	coin.rotation = Vector3(0.0, -0.25, 0.2)
	return coin


func _make_label(font: Font, size: int, pixel: float, width_m: float, color: Color) -> Label3D:
	var label := Label3D.new()
	label.font = font
	label.font_size = size
	label.pixel_size = pixel
	label.width = width_m / pixel
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.modulate = color
	label.outline_size = 0
	label.double_sided = true
	label.shaded = false
	label.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_paper_root.add_child(label)
	_texts.append(label)
	return label


func _build_text() -> void:
	var font := _load_font(FONT_PATH)
	var font_sc := _load_font(FONT_SC_PATH)
	_title = _make_label(font_sc, 72, 0.0008, 0.52, _ink_color)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_title.line_spacing = -6
	_title.position = Vector3(0, 0.29, 0.012)
	_body = _make_label(font, 58, 0.0008, 0.5, Color("3a2412"))
	_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_body.line_spacing = -2
	_body.position = Vector3(0, 0.095, 0.012)
	_reward = _make_label(font_sc, 60, 0.0008, 0.3, Color("5a2f10"))
	_reward.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_reward.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_reward.autowrap_mode = TextServer.AUTOWRAP_OFF
	_reward.position = Vector3(-0.15, -0.29, 0.03)
	_seal_label = _make_label(font_sc, 34, 0.0008, 0.11, Color("f3dcc0"))
	_seal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_seal_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_seal_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_seal_label.position = Vector3(0.2, -0.29, 0.04)


func _build_interaction() -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(PAPER_SIZE.x + 0.06, PAPER_SIZE.y + 0.06, 0.08)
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
	_dust.emitting = false
	_dust.amount = 28
	_dust.lifetime = 0.45
	_dust.explosiveness = 0.9
	var quad := QuadMesh.new()
	quad.size = Vector2(0.03, 0.03)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = Color("d9c294", 0.8)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	quad.material = mat
	_dust.draw_pass_1 = quad
	var material := ParticleProcessMaterial.new()
	material.gravity = Vector3(0, -2.3, 0)
	material.initial_velocity_min = 0.35
	material.initial_velocity_max = 0.7
	material.scale_min = 0.5
	material.scale_max = 1.2
	_dust.process_material = material
	_dust.position = Vector3(0, 0.02, 0.02)
	add_child(_dust)


func _apply_props() -> void:
	var title := str(_props.get("title", "Note")).substr(0, 42)
	_title.text = title
	_title.font_size = 80 if title.length() <= 22 else 64
	_body.text = str(_props.get("body", "")).substr(0, 180)
	var reward := str(_props.get("reward", ""))
	_reward.text = reward.substr(0, 14)
	_reward.visible = not reward.is_empty()
	if _coin != null:
		_coin.visible = not reward.is_empty()
	var difficulty := str(_props.get("difficulty", ""))
	_seal_label.text = difficulty.substr(0, 6).to_upper()
	_seal_label.visible = not difficulty.is_empty()
	_seal.visible = not difficulty.is_empty()
	var seal_mat := _seal.material_override as StandardMaterial3D
	match difficulty.to_lower():
		"easy":
			seal_mat.albedo_color = Color("3f6b34")
		"medium":
			seal_mat.albedo_color = Color("a8691f")
		_:
			seal_mat.albedo_color = Color("9b2424")


func _load_font(path: String) -> Font:
	if ResourceLoader.exists(path):
		return load(path) as Font
	return ThemeDB.fallback_font


func _on_hit_input(_camera: Camera3D, event: InputEvent, _position: Vector3, _normal: Vector3, _shape_idx: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_activate()


func _activate() -> void:
	if not _active or _going_away:
		return
	if Engine.is_editor_hint():
		activated.emit({
			"action": _props.get("action"),
			"title": _props.get("title"),
			"reward": _props.get("reward"),
			"difficulty": _props.get("difficulty"),
		})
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


func _editor_reconfigure() -> void:
	if not Engine.is_editor_hint() or _syncing_exports:
		return
	configure(_props_from_exports())


func _sync_exports_from_props() -> void:
	_syncing_exports = true
	title = str(_props.get("title", title))
	body = str(_props.get("body", body))
	reward = str(_props.get("reward", reward))
	difficulty = str(_props.get("difficulty", difficulty))
	action = _props.get("action", action) if _props.get("action", action) is Dictionary else {}
	_syncing_exports = false


func _props_from_exports() -> Dictionary:
	return {
		"title": title,
		"body": body,
		"reward": reward,
		"difficulty": difficulty,
		"action": action,
	}

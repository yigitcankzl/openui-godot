@tool
extends Node3D

signal activated(event: Dictionary)
signal sfx(name: String)

const FALLBACK_MODELS := [
	"res://assets/kaykit_skeletons/Skeleton_Warrior.glb",
	"res://assets/kaykit_skeletons/Skeleton_Minion.glb",
	"res://assets/kaykit_adventurers/characters/Barbarian.glb",
	"res://assets/kaykit_adventurers/characters/Rogue_Hooded.glb",
]
const BLADE_PATH := "res://assets/kaykit_skeletons/Skeleton_Blade.gltf"
const SHIELD_PATH := "res://assets/kaykit_skeletons/Skeleton_Shield_Small_A.gltf"
const NAME_FONT := "res://assets/fonts/im_fell_english_sc/IMFellEnglishSC-Regular.ttf"
const MODEL_SCALE := 0.46
const PROP_SCRIPT := preload("res://addons/openui_world/parts/prop.gd")
const LABEL_DECLUTTER := preload("res://addons/openui_world/openui_label_declutter.gd")
const BAR_HEIGHT := 1.22
const BAR_WIDTH := 0.5
## Nameplates keep a constant on-screen size: world scale = camera distance * this factor.
const NAMEPLATE_SCREEN := 0.3
const IDLE_NAMES := ["Idle_Combat", "Idle", "2H_Melee_Idle", "Unarmed_Idle"]

const RUNE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform vec3 tint : source_color = vec3(0.45, 1.0, 0.62);
uniform float strength = 1.0;
void fragment() {
	vec2 p = UV - 0.5;
	float r = length(p) * 2.0;
	float a = atan(p.y, p.x);
	float ring_out = smoothstep(0.93, 0.95, r) * smoothstep(1.0, 0.97, r);
	float ring_mid = smoothstep(0.66, 0.68, r) * smoothstep(0.72, 0.70, r);
	float ticks = step(0.55, fract(a * 12.0 / 6.2831853 + 0.5)) * smoothstep(0.7, 0.74, r) * smoothstep(0.92, 0.89, r);
	float star = smoothstep(0.03, 0.0, abs(r * cos(a * 3.0 + 0.6) - 0.5)) * step(r, 0.68);
	float halo = smoothstep(1.0, 0.2, r) * 0.18;
	float v = clamp(ring_out + ring_mid * 0.8 + ticks * 0.6 + star * 0.7 + halo, 0.0, 1.0);
	ALBEDO = tint * v * strength;
	ALPHA = v * strength;
}
"""

var _props: Dictionary = {
	"name": "Bandit",
	"model": "",
	"hp": 14,
	"max_hp": 14,
	"scale": 1.0,
	"action": "",
	"level": 0,
	"tint": "",
}

var asset_registry: RefCounted
var world_theme: OpenUIWorldTheme

@export var title: String = "Bandit":
	set(value):
		title = value
		_editor_reconfigure()
@export_file("*.glb", "*.gltf") var model: String = "":
	set(value):
		model = value
		_editor_reconfigure()
@export var hp: int = 14:
	set(value):
		hp = max(0, value)
		_editor_reconfigure()
@export var max_hp: int = 14:
	set(value):
		max_hp = max(1, value)
		if hp > max_hp:
			hp = max_hp
		_editor_reconfigure()
@export var scale_amount: float = 1.0:
	set(value):
		scale_amount = maxf(0.2, value)
		_editor_reconfigure()
@export var action: Dictionary = {}:
	set(value):
		action = value
		_editor_reconfigure()
@export_range(0, 20) var level: int = 0:
	set(value):
		level = maxi(0, value)
		_editor_reconfigure()
@export var tint: String = "":
	set(value):
		tint = value
		_editor_reconfigure()

var _built := false
var _focused := false
var _dead := false
var _wounded := false
var _hp := 14
var _max_hp := 14
var _last_model := ""
var _anim: AnimationPlayer
var _idle_name := ""
var _fallback_requested := ""

var _actor_root := Node3D.new()
var _model_root := Node3D.new()
var _hit := Area3D.new()
var _smoke := GPUParticles3D.new()
var _flash := OmniLight3D.new()
var _rune := MeshInstance3D.new()
var _rune_material := ShaderMaterial.new()
var _bar := Node3D.new()
var _bar_fill := MeshInstance3D.new()
var _bar_fill_mat := StandardMaterial3D.new()
var _name_text := Label3D.new()
var _hp_text := Label3D.new()
var _bar_mats: Array[StandardMaterial3D] = []
var _level_text := Label3D.new()
var _plate := MeshInstance3D.new()
var _plate_mat := StandardMaterial3D.new()
var _base := Node3D.new()
var _base_rim_mat := StandardMaterial3D.new()
var _base_top_mat := StandardMaterial3D.new()
var _figure_mats: Array[ShaderMaterial] = []
var _smoke_ramp := Gradient.new()

var _mesh_materials: Array[StandardMaterial3D] = []
var _syncing_exports := false
var _base_scale := 1.0


func _ready() -> void:
	_ensure_built()
	_play_idle()
	set_process_unhandled_input(true)


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		# A theme switch squashes the parent; counter-scaling then would leave a giant plate when it lands.
		if not has_meta("openui_flip_tween"):
			var distance := maxf(0.3, cam.global_position.distance_to(_bar.global_position))
			# a host that pulls the camera back to frame a wider scene shrinks plates with the figures
			var host_scale := float(cam.get_meta("openui_nameplate_scale", 1.0))
			_bar.global_basis = cam.global_basis.scaled(Vector3.ONE * distance * NAMEPLATE_SCREEN * host_scale * (1.08 if _focused else 1.0))
		_face_camera(cam, delta)


## Skeletons always turn to the player, whatever way their anchor points.
func _face_camera(cam: Camera3D, delta: float) -> void:
	if Engine.is_editor_hint() or _dead: return
	var local := to_local(cam.global_position)
	if Vector2(local.x, local.z).length() < 0.05: return
	var yaw := atan2(local.x, local.z)
	_model_root.rotation.y = lerp_angle(_model_root.rotation.y, yaw, 1.0 - exp(-delta * 8.0))


func configure(props: Dictionary) -> void:
	_ensure_built()
	var previous_hp := _hp
	_props = _props.duplicate(true)
	for key in props.keys():
		_props[key] = props[key]
	_sync_exports_from_props()
	_max_hp = maxi(1, int(_props.get("max_hp", previous_hp)))
	_hp = clampi(int(_props.get("hp", previous_hp)), 0, _max_hp)
	_base_scale = maxf(0.2, float(_props.get("scale", 1.0)))
	_sync_model()
	_sync_health()
	_sync_tint()
	_actor_root.scale = Vector3.ONE * (_base_scale * (1.035 if _focused else 1.0))
	if Engine.is_editor_hint():
		_dead = _hp <= 0
		return
	if _hp <= 0 and not _dead:
		_die()
	elif _hp < previous_hp and not _dead:
		_hit_reaction()


func set_asset_registry(registry: RefCounted) -> void:
	asset_registry = registry


func set_world_theme(next: OpenUIWorldTheme) -> void:
	world_theme = next
	if is_node_ready() or _built:
		_last_model = ""
		_sync_model()
		_style_from_theme()
		_sync_health()
		_sync_tint()


func appear() -> void:
	_ensure_built()
	if Engine.is_editor_hint():
		visible = true
		_dead = false
		_wounded = false
		_actor_root.position = Vector3.ZERO
		_actor_root.rotation = Vector3.ZERO
		_actor_root.scale = Vector3.ONE * _base_scale
		_bar.scale = Vector3.ONE
		_sync_health()
		return
	visible = true
	_dead = false
	_wounded = false
	_set_alpha(1.0)
	_set_bar_alpha(1.0)
	_actor_root.position = Vector3.ZERO
	_actor_root.rotation = Vector3.ZERO
	_actor_root.scale = Vector3.ONE * _base_scale
	_bar.scale = Vector3.ONE * 0.9
	_bar.visible = true
	# One calm beat: the figure fades in where it stands with a small settle, the rune under it
	# glows and dims, the nameplate follows. No rising out of the ground, no smoke burst.
	_rune_material.set_shader_parameter("strength", 0.8)
	_flash.light_color = _theme_color("accent", Color("7dffb0"))
	_flash.light_energy = 0.5
	var fade := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	fade.tween_property(_flash, "light_energy", 0.0, 0.5)
	var rune_fade := create_tween()
	rune_fade.tween_interval(0.3)
	rune_fade.tween_method(func(v: float) -> void:
		_rune_material.set_shader_parameter("strength", v)
	, 0.8, float(_theme_style("rune_rest", 0.28)), 0.6)
	_set_bar_alpha(0.0)
	var bar_in := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT).set_parallel(true)
	bar_in.tween_property(_bar, "scale", Vector3.ONE, 0.25).set_delay(0.12)
	bar_in.tween_method(func(alpha: float) -> void: _set_bar_alpha(alpha), 0.0, 1.0, 0.25).set_delay(0.12)
	_actor_root.scale = Vector3.ONE * _base_scale * 0.94
	create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT).tween_property(_actor_root, "scale", Vector3.ONE * _base_scale, 0.32)
	PROP_SCRIPT.fade_in(_model_root, 0.32)
	_play_idle()
	get_tree().create_timer(0.6).timeout.connect(func() -> void:
		sfx.emit("enemy_spawn")
	)
	_sync_health()


func disappear() -> void:
	if Engine.is_editor_hint():
		queue_free()
		return
	var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.set_parallel(true)
	tween.tween_property(self, "position:y", position.y - 0.2, 0.2)
	tween.tween_property(self, "scale", Vector3.ONE * 0.05, 0.2)
	tween.chain().tween_callback(queue_free)


func set_focused(on: bool) -> void:
	_focused = on
	_set_figure_flash(_theme_color("accent", Color("ffb35c")), 0.12 if on else 0.0)
	var target := Vector3.ONE * (1.1 if on else 1.0)
	if Engine.is_editor_hint():
		_bar.scale = target
		_actor_root.scale = Vector3.ONE * (_base_scale * (1.035 if on else 1.0))
		return
	create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT).tween_property(_bar, "scale", target, 0.12)
	var scale_target := Vector3.ONE * (_base_scale * (1.035 if on else 1.0))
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
	_build_base()
	_build_spawn_fx()
	_build_health_bar()
	_style_from_theme()
	_sync_model()
	_sync_health()


func _build_interaction() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.1
	shape.shape = capsule
	shape.position = Vector3(0, 0.55, 0)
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
	# Summoning rune flat on the ground.
	var quad := QuadMesh.new()
	quad.size = Vector2(1.15, 1.15)
	_rune.mesh = quad
	_rune.rotation.x = -PI * 0.5
	_rune.position = Vector3(0, 0.004, 0)
	var shader := Shader.new()
	shader.code = RUNE_SHADER
	_rune_material.shader = shader
	_rune_material.set_shader_parameter("strength", 0.28)
	_rune.material_override = _rune_material
	_rune.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rune)

	# Soft grey-green smoke puffs.
	_smoke.one_shot = true
	_smoke.emitting = false
	_smoke.amount = 36
	_smoke.lifetime = 1.3
	_smoke.explosiveness = 0.35
	_smoke.position = Vector3(0, 0.05, 0)
	_smoke.local_coords = false
	var puff := QuadMesh.new()
	puff.size = Vector2(0.5, 0.5)
	var puff_mat := StandardMaterial3D.new()
	puff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	puff_mat.billboard_keep_scale = true
	puff_mat.vertex_color_use_as_albedo = true
	puff_mat.albedo_texture = _soft_disc()
	puff_mat.particles_anim_h_frames = 1
	puff_mat.particles_anim_v_frames = 1
	puff.material = puff_mat
	_smoke.draw_pass_1 = puff
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	process.emission_ring_axis = Vector3.UP
	process.emission_ring_radius = 0.42
	process.emission_ring_inner_radius = 0.05
	process.emission_ring_height = 0.02
	process.direction = Vector3(0, 1, 0)
	process.spread = 25.0
	process.gravity = Vector3(0, 0.12, 0)
	process.initial_velocity_min = 0.22
	process.initial_velocity_max = 0.55
	process.angle_min = -180.0
	process.angle_max = 180.0
	process.angular_velocity_min = -35.0
	process.angular_velocity_max = 35.0
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.35))
	grow.add_point(Vector2(1, 1.7))
	var grow_tex := CurveTexture.new()
	grow_tex.curve = grow
	process.scale_curve = grow_tex
	var ramp := _smoke_ramp
	ramp.colors = PackedColorArray([Color(0.62, 0.78, 0.66, 0.0), Color(0.55, 0.7, 0.58, 0.55), Color(0.3, 0.38, 0.34, 0.0)])
	ramp.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	process.color_ramp = ramp_tex
	_smoke.process_material = process
	add_child(_smoke)

	_flash.light_color = Color("ffd6b2")
	_flash.omni_range = 2.6
	_flash.position = Vector3(0, 0.7, 0.35)
	_flash.light_energy = 0.0
	add_child(_flash)


func _soft_disc() -> Texture2D:
	var tex := GradientTexture2D.new()
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.0)])
	g.offsets = PackedFloat32Array([0.15, 1.0])
	tex.gradient = g
	return tex


func _bar_quad(size: Vector2, color: Color, priority: int, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = size
	mi.mesh = quad
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(color, 1.0)
	# Opaque and depth-writing, so depth of field treats the plate as the figure's distance,
	# not as the far wall behind it. Layers are separated in z instead of by render priority.
	mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	mat.render_priority = priority
	mi.material_override = mat
	mi.position = pos + Vector3(0, 0, 0.0015 * priority)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bar.add_child(mi)
	_bar_mats.append(mat)
	return mi


func _bar_label(label: Label3D, size: int, pixel: float, color: Color, priority: int) -> void:
	label.font = load(NAME_FONT) as Font if ResourceLoader.exists(NAME_FONT) else ThemeDB.fallback_font
	label.font_size = size
	label.pixel_size = pixel
	label.modulate = color
	label.outline_modulate = Color("120a08")
	label.outline_size = 14
	label.shaded = false
	label.no_depth_test = false
	label.alpha_cut = Label3D.ALPHA_CUT_DISABLED
	label.fixed_size = false
	label.render_priority = priority
	_bar.add_child(label)


func _build_health_bar() -> void:
	_bar.position = Vector3(0, BAR_HEIGHT, 0)
	add_child(_bar)
	# two figures side by side keep their plates apart (nameplates keep their place before scenery names)
	LABEL_DECLUTTER.register(_bar, "both", 0)
	# A small dark plate: name on top, a thin HP gauge with the numbers beside it. The plate is
	# opaque, so it writes depth and depth of field keeps the whole nameplate sharp.
	var plate_mesh := QuadMesh.new()
	plate_mesh.size = Vector2(1, 1)
	_plate.mesh = plate_mesh
	_plate_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_plate_mat.albedo_color = Color("120d0a")
	_plate.material_override = _plate_mat
	_plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_plate.position = Vector3(0, 0.02, -0.002)
	_bar.add_child(_plate)
	_bar_quad(Vector2(BAR_WIDTH + 0.02, 0.05), Color("d9cbb0", 0.85), 1, Vector3(0, -0.02, 0))
	_bar_quad(Vector2(BAR_WIDTH, 0.034), Color("120d0a", 0.96), 2, Vector3(0, -0.02, 0))
	_bar_fill = _bar_quad(Vector2(1, 0.026), Color("cb473f"), 3, Vector3(0, -0.02, 0))
	_bar_fill_mat = _bar_fill.material_override as StandardMaterial3D
	_bar_label(_name_text, 64, 0.00105, Color("f6e5c5"), 5)
	_name_text.position = Vector3(0, 0.068, 0.012)
	_name_text.outline_size = 18
	_name_text.set_meta("openui_display_font", false)
	_name_text.set_meta("openui_theme_keep_color", true)
	_bar_label(_hp_text, 54, 0.00095, Color("ffffff"), 6)
	_hp_text.outline_size = 12
	_hp_text.position = Vector3(BAR_WIDTH * 0.5 + 0.1, -0.02, 0.012)
	_hp_text.set_meta("openui_display_font", false)
	_hp_text.set_meta("openui_theme_keep_color", true)
	_bar_label(_level_text, 48, 0.00095, Color("e8913a"), 6)
	_level_text.outline_size = 10
	_level_text.position = Vector3(-BAR_WIDTH * 0.5 - 0.085, -0.02, 0.012)
	_level_text.set_meta("openui_display_font", false)
	_level_text.set_meta("openui_theme_keep_color", true)


## Every miniature stands on a bevelled base; its painted rim carries the theme's danger colour.
func _build_base() -> void:
	_base.name = "MiniBase"
	add_child(_base)
	var plinth := MeshInstance3D.new()
	var plinth_mesh := CylinderMesh.new()
	plinth_mesh.top_radius = 0.33
	plinth_mesh.bottom_radius = 0.36
	plinth_mesh.height = 0.07
	plinth_mesh.radial_segments = 40
	plinth.mesh = plinth_mesh
	plinth.position.y = 0.035
	_base_top_mat.albedo_color = Color("2a2420")
	_base_top_mat.roughness = 0.62
	plinth.material_override = _base_top_mat
	_base.add_child(plinth)
	var rim := MeshInstance3D.new()
	var rim_mesh := CylinderMesh.new()
	rim_mesh.top_radius = 0.365
	rim_mesh.bottom_radius = 0.365
	rim_mesh.height = 0.022
	rim_mesh.radial_segments = 40
	rim.mesh = rim_mesh
	rim.position.y = 0.011
	_base_rim_mat.albedo_color = Color("a3261f")
	_base_rim_mat.roughness = 0.45
	_base_rim_mat.metallic = 0.2
	rim.material_override = _base_rim_mat
	_base.add_child(rim)
	_model_root.position.y = 0.07


func _theme_color(key: String, fallback: Color) -> Color:
	return world_theme.color(key, fallback) if world_theme != null else fallback


func _theme_style(key: String, fallback: Variant) -> Variant:
	return world_theme.style("Enemy", key, fallback) if world_theme != null else fallback


## Base, plate, rune and smoke pick their colours from the theme (palette + part_styles.Enemy).
func _style_from_theme() -> void:
	var danger := _theme_color("danger", Color("a3261f"))
	var accent := _theme_color("accent", Color("e8913a"))
	var ink := _theme_color("ink", Color("f6e5c5"))
	var show_base := bool(_theme_style("base", true))
	_base.visible = show_base
	_model_root.position.y = 0.07 if show_base else 0.0
	_base_top_mat.albedo_color = _theme_style("base_color", Color("2a2420"))
	_base_rim_mat.albedo_color = _theme_style("base_rim_color", danger)
	_name_text.modulate = Color(ink, _name_text.modulate.a)
	_name_text.outline_modulate = Color(_theme_color("bg", Color("120a08")), _name_text.outline_modulate.a)
	_hp_text.modulate = Color(ink.darkened(0.05), _hp_text.modulate.a)
	_hp_text.outline_modulate = _name_text.outline_modulate
	_level_text.modulate = Color(accent, _level_text.modulate.a)
	_level_text.outline_modulate = _name_text.outline_modulate
	if world_theme != null:
		_name_text.font = world_theme.bold_font()
		_hp_text.font = world_theme.bold_font()
		_level_text.font = world_theme.bold_font()
	_plate_mat.albedo_color = Color(_theme_color("bg", Color("120d0a")).darkened(0.25), 1.0)
	if _bar_mats.size() >= 2:
		_bar_mats[0].albedo_color = Color(_theme_style("plate_edge", ink.darkened(0.25)), _bar_mats[0].albedo_color.a)
		_bar_mats[1].albedo_color = Color(_theme_color("bg", Color("120d0a")), _bar_mats[1].albedo_color.a)
	var rune_color: Color = _theme_style("rune_color", danger.lightened(0.2))
	_rune_material.set_shader_parameter("tint", Vector3(rune_color.r, rune_color.g, rune_color.b))
	var smoke: Color = _theme_style("smoke_color", Color(0.55, 0.7, 0.58))
	_smoke_ramp.colors = PackedColorArray([Color(smoke, 0.0), Color(smoke, 0.5), Color(smoke.darkened(0.45), 0.0)])


func _sync_model() -> void:
	var requested := str(_props.get("model", ""))
	var resolved := _resolve_model(requested)
	var identity := str(resolved.get("identity", ""))
	var packed := resolved.get("resource") as PackedScene
	if packed == null:
		if bool(resolved.get("fallback", false)):
			if identity == _last_model and _model_root.get_child_count() > 0: return
			_last_model = identity
			for child in _model_root.get_children(): child.queue_free()
			_mesh_materials.clear()
			_build_fallback_model(requested)
			return
		return
	if identity == _last_model and _model_root.get_child_count() > 0:
		return
	_last_model = identity
	_fallback_requested = ""
	for child in _model_root.get_children():
		_model_root.remove_child(child)
		if Engine.is_editor_hint():
			child.free()
		else:
			child.queue_free()
	_mesh_materials.clear()
	_anim = null
	_idle_name = ""
	var model := packed.instantiate() as Node3D
	model.scale = Vector3.ONE * MODEL_SCALE
	_model_root.add_child(model)
	_cache_mesh_materials(model)
	_setup_animation(model)
	if bool(resolved.get("equip", false)):
		_equip(model)
	if is_inside_tree():
		_play_idle()


func _resolve_model(requested: String) -> Dictionary:
	if world_theme != null:
		var themed := world_theme.visual("Enemy", requested)
		if themed is PackedScene:
			return {"resource": themed, "identity": "%s:%s" % [world_theme.id, requested], "equip": requested.begins_with("skeleton_")}
		return {"resource": null, "identity": "%s:fallback:%s" % [world_theme.id, requested], "fallback": true}
	if asset_registry != null:
		var resolved: Dictionary = asset_registry.call("resolve", requested, "skeleton_warrior")
		var resource := resolved.get("resource") as PackedScene
		return {"resource": resource, "identity": str(resolved.get("key", requested)), "equip": str(resolved.get("key", "")).begins_with("skeleton_")}
	if not requested.is_empty() and ResourceLoader.exists(requested):
		return {"resource": load(requested), "identity": requested, "equip": requested.contains("kaykit_skeletons")}
	for candidate in FALLBACK_MODELS:
		if ResourceLoader.exists(candidate):
			return {"resource": load(candidate), "identity": candidate, "equip": candidate.contains("kaykit_skeletons")}
	return {}


## Honest fallback: a lettered card standee in the theme's colours, never another creature.
func _build_fallback_model(requested: String) -> void:
	var card_color: Color = _theme_style("standee_card", _theme_color("ink", Color("d9cbb0")))
	var ink := _theme_color("bg", Color("14100d"))
	var danger := _theme_color("danger", Color("a3261f"))
	var holder := Node3D.new()
	holder.name = "Standee"
	holder.rotation.x = deg_to_rad(-6.0)
	_model_root.add_child(holder)
	var frame := MeshInstance3D.new()
	var frame_mesh := BoxMesh.new()
	frame_mesh.size = Vector3(0.62, 0.92, 0.03)
	frame.mesh = frame_mesh
	frame.position.y = 0.5
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = card_color.darkened(0.55)
	frame_mat.roughness = 0.7
	frame.material_override = frame_mat
	holder.add_child(frame)
	var face := MeshInstance3D.new()
	var face_mesh := QuadMesh.new()
	face_mesh.size = Vector2(0.56, 0.86)
	face.mesh = face_mesh
	face.position = Vector3(0, 0.5, 0.0155)
	var face_mat := StandardMaterial3D.new()
	face_mat.albedo_color = card_color
	face_mat.roughness = 0.9
	face.material_override = face_mat
	holder.add_child(face)
	var seal := MeshInstance3D.new()
	var seal_mesh := CylinderMesh.new()
	seal_mesh.top_radius = 0.06
	seal_mesh.bottom_radius = 0.06
	seal_mesh.height = 0.012
	seal.mesh = seal_mesh
	seal.rotation.x = PI * 0.5
	seal.position = Vector3(0, 0.82, 0.02)
	var seal_mat := StandardMaterial3D.new()
	seal_mat.albedo_color = danger
	seal_mat.roughness = 0.4
	seal.material_override = seal_mat
	holder.add_child(seal)
	var lettering := Label3D.new()
	lettering.name = "StandeeLettering"
	lettering.text = str(_props.get("name", requested)).replace(" ", "\n")
	lettering.font = world_theme.font(true) if world_theme != null else ThemeDB.fallback_font
	lettering.font_size = 96
	lettering.pixel_size = 0.0016
	lettering.modulate = ink
	lettering.outline_size = 0
	lettering.width = 300
	lettering.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lettering.position = Vector3(0, 0.46, 0.018)
	lettering.shaded = true
	lettering.set_meta("openui_theme_skip", true)
	holder.add_child(lettering)
	_fit_label(lettering, 96, 0.5)
	_fallback_requested = requested


func _cache_mesh_materials(root: Node3D) -> void:
	_figure_mats.clear()
	var figure_shader: Variant = _theme_style("figure_shader", null)
	var eye_color: Color = _theme_style("eye_color", Color("6dff9e"))
	for mesh_node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := mesh_node as MeshInstance3D
		if mesh.mesh == null:
			continue
		for surface in mesh.mesh.get_surface_count():
			var active := mesh.get_active_material(surface)
			if active is StandardMaterial3D:
				var source := active as StandardMaterial3D
				if mesh.name.contains("Eyes"):
					var eyes := source.duplicate() as StandardMaterial3D
					mesh.set_surface_override_material(surface, eyes)
					eyes.emission_enabled = true
					eyes.emission = eye_color
					eyes.emission_energy_multiplier = 2.5
					continue
				if figure_shader is Shader:
					# The theme's figure shader repaints the stock model (e.g. a painted miniature).
					var figure := ShaderMaterial.new()
					figure.shader = figure_shader
					figure.set_shader_parameter("source_texture", source.albedo_texture)
					figure.set_shader_parameter("source_tint", source.albedo_color)
					for key in ["figure_light", "figure_dark", "paint"]:
						var value: Variant = _theme_style(key, null)
						if value != null: figure.set_shader_parameter(key, value)
					mesh.set_surface_override_material(surface, figure)
					_figure_mats.append(figure)
					continue
				var mat := source.duplicate() as StandardMaterial3D
				mat.set_meta("openui_base_albedo", mat.albedo_color)
				mesh.set_surface_override_material(surface, mat)
				_mesh_materials.append(mat)


func _sync_tint() -> void:
	var raw := str(_props.get("tint", "")).strip_edges()
	var color := Color.from_string(raw, Color.WHITE) if not raw.is_empty() else Color.WHITE
	for mat in _mesh_materials:
		var base: Color = mat.get_meta("openui_base_albedo", mat.albedo_color)
		mat.albedo_color = Color(base.r * color.r, base.g * color.g, base.b * color.b, mat.albedo_color.a)
	for figure in _figure_mats: figure.set_shader_parameter("tint", color)


## Emission flash on both stock and themed figure materials (focus glow, hit flash).
func _set_figure_flash(color: Color, energy: float) -> void:
	for mat in _mesh_materials:
		mat.emission_enabled = energy > 0.0
		mat.emission = color
		mat.emission_energy_multiplier = energy
	for figure in _figure_mats: figure.set_shader_parameter("flash", Color(color, energy))


func _setup_animation(model: Node3D) -> void:
	var found := model.find_children("*", "AnimationPlayer", true, false)
	if found.is_empty():
		return
	_anim = found[0] as AnimationPlayer
	for candidate in IDLE_NAMES:
		if _anim.has_animation(candidate):
			_idle_name = candidate
			break
	if _idle_name.is_empty() and not _anim.get_animation_list().is_empty():
		_idle_name = _anim.get_animation_list()[0]
	if not _idle_name.is_empty():
		_anim.get_animation(_idle_name).loop_mode = Animation.LOOP_LINEAR
	_anim.animation_finished.connect(_on_anim_finished)


func _equip(model: Node3D) -> void:
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return
	var skeleton := found[0] as Skeleton3D
	for entry in [["handslot.r", BLADE_PATH], ["handslot.l", SHIELD_PATH]]:
		if skeleton.find_bone(entry[0]) < 0 or not ResourceLoader.exists(entry[1]):
			continue
		var attach := BoneAttachment3D.new()
		attach.bone_name = entry[0]
		skeleton.add_child(attach)
		attach.add_child((load(entry[1]) as PackedScene).instantiate())


func _play_idle() -> void:
	if _anim != null and _anim.is_inside_tree() and not _idle_name.is_empty() and not _dead:
		_anim.play(_idle_name)


func _on_anim_finished(anim_name: StringName) -> void:
	if _dead:
		return
	if anim_name != StringName(_idle_name):
		_play_idle()


func _sync_health() -> void:
	var display_name := str(_props.get("name", "Enemy"))
	if not _fallback_requested.is_empty(): display_name += "\nunknown model \"%s\" · standee" % _fallback_requested
	_name_text.text = display_name.substr(0, 64)
	_fit_label(_name_text, 64, BAR_WIDTH * 1.7)
	_name_text.position.y = 0.068 + (0.045 if not _fallback_requested.is_empty() else 0.0)
	var name_width := (_name_text.font if _name_text.font != null else ThemeDB.fallback_font).get_multiline_string_size(_name_text.text, HORIZONTAL_ALIGNMENT_CENTER, -1, _name_text.font_size).x * _name_text.pixel_size
	var plate_width := maxf(BAR_WIDTH + 0.36, name_width + 0.12)
	var plate_top := _name_text.position.y + 0.05 + (0.05 if not _fallback_requested.is_empty() else 0.0)
	var plate_bottom := -0.06
	_plate.scale = Vector3(plate_width, plate_top - plate_bottom, 1.0)
	_plate.position = Vector3(0, (plate_top + plate_bottom) * 0.5, -0.002)
	_hp_text.text = "%d/%d" % [_hp, _max_hp]
	var lv := int(_props.get("level", 0))
	_level_text.text = "LV %d" % lv if lv > 0 else ""
	var ratio := clampf(float(_hp) / float(_max_hp), 0.0, 1.0)
	var width := BAR_WIDTH * ratio
	_bar_fill.scale = Vector3(maxf(width, 0.0001), 1.0, 1.0)
	_bar_fill.position = Vector3(-BAR_WIDTH * 0.5 + width * 0.5, -0.02, 0.0045)
	var low := _theme_color("danger", Color("cb473f"))
	var high: Color = _theme_style("hp_full_color", Color("62c56f"))
	_bar_fill_mat.albedo_color = Color(low.lerp(high, ratio), _bar_fill_mat.albedo_color.a)
	_set_wounded(ratio <= 0.5 and _hp > 0)


## Shrinks a nameplate until its whole text fits, so a name is never clipped or abbreviated.
func _fit_label(label: Label3D, max_size: int, max_width: float) -> void:
	var font := label.font if label.font != null else ThemeDB.fallback_font
	var fit := max_size
	while fit > 24 and font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fit).x * label.pixel_size > max_width: fit -= 4
	label.font_size = fit


## Badly hurt skeletons hunch forward, so a half-dead enemy reads at a glance.
func _set_wounded(on: bool) -> void:
	if on == _wounded or _dead: return
	_wounded = on
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(_actor_root, "rotation:x", 0.24 if on else 0.0, 0.5)


func _hit_reaction() -> void:
	sfx.emit("enemy_hit")
	if _anim != null and _anim.has_animation("Hit_A"):
		_anim.play("Hit_A")
		_anim.queue(_idle_name) if not _idle_name.is_empty() else null
	_flash.light_color = Color("ffd6b2")
	_flash.light_energy = 2.8
	create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT).tween_property(_flash, "light_energy", 0.0, 0.22)
	var knock := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	knock.tween_property(_actor_root, "position", Vector3(0, 0.0, -0.06), 0.08)
	knock.tween_property(_actor_root, "position", Vector3.ZERO, 0.16)
	var hit_color := _theme_color("danger", Color("ff9d8a")).lightened(0.35)
	_set_figure_flash(hit_color, 0.9)
	var flash_out := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	flash_out.tween_method(func(value: float) -> void:
		_set_figure_flash(hit_color, value)
	, 0.9, 0.12 if _focused else 0.0, 0.2)


func _die() -> void:
	_dead = true
	sfx.emit("enemy_die")
	_hit.input_ray_pickable = false
	_hit.monitoring = false
	# Nameplate and bar leave with the death, not after it.
	var bar_out := create_tween()
	bar_out.tween_method(func(alpha: float) -> void: _set_bar_alpha(alpha), 1.0, 0.0, 0.35)
	bar_out.tween_callback(func() -> void: _bar.visible = false)
	var fall := create_tween()
	if _anim != null and _anim.has_animation("Death_A"):
		_anim.play("Death_A")
		fall.tween_interval(1.1)
	else:
		fall.tween_property(_actor_root, "rotation:x", -1.25, 0.5)
	fall.tween_callback(func() -> void:
		for mat in _mesh_materials:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	)
	fall.tween_method(func(alpha: float) -> void:
		_set_alpha(alpha)
	, 1.0, 0.0, 0.6)


func _set_bar_alpha(alpha: float) -> void:
	for mat in _bar_mats:
		var c2 := mat.albedo_color
		c2.a = alpha
		mat.albedo_color = c2
		mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED if alpha >= 0.999 else BaseMaterial3D.TRANSPARENCY_ALPHA
	var plate_color := _plate_mat.albedo_color
	plate_color.a = alpha
	_plate_mat.albedo_color = plate_color
	_plate_mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED if alpha >= 0.999 else BaseMaterial3D.TRANSPARENCY_ALPHA
	for label in [_name_text, _hp_text, _level_text]:
		label.modulate.a = alpha
		label.outline_modulate.a = alpha * 0.95


func _set_alpha(alpha: float) -> void:
	for mat in _mesh_materials:
		var c := mat.albedo_color
		c.a = alpha
		mat.albedo_color = c
		if alpha >= 1.0:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	for figure in _figure_mats: figure.set_shader_parameter("fade", alpha)
	_base.visible = alpha > 0.05 and bool(_theme_style("base", true))
	_rune_material.set_shader_parameter("strength", float(_theme_style("rune_rest", 0.28)) * alpha)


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


func _editor_reconfigure() -> void:
	if not Engine.is_editor_hint() or _syncing_exports:
		return
	configure(_props_from_exports())


func _sync_exports_from_props() -> void:
	_syncing_exports = true
	title = str(_props.get("name", title))
	model = str(_props.get("model", model))
	max_hp = maxi(1, int(_props.get("max_hp", max_hp)))
	hp = clampi(int(_props.get("hp", hp)), 0, max_hp)
	scale_amount = maxf(0.2, float(_props.get("scale", scale_amount)))
	action = _props.get("action", action) if _props.get("action", action) is Dictionary else {}
	level = maxi(0, int(_props.get("level", level)))
	tint = str(_props.get("tint", tint)) if _props.get("tint", tint) != null else ""
	_syncing_exports = false


func _props_from_exports() -> Dictionary:
	return {
		"name": title,
		"model": model,
		"hp": hp,
		"max_hp": max_hp,
		"scale": scale_amount,
		"action": action,
		"level": level,
		"tint": tint,
	}

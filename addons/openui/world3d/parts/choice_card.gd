@tool
extends Node3D

signal activated(event: Dictionary)
signal sfx(name: String)

const FONT_SC_PATH := "res://assets/fonts/im_fell_english_sc/IMFellEnglishSC-Regular.ttf"
const FONT_PATH := "res://assets/fonts/im_fell_english/IMFellEnglish-Regular.ttf"
const CARD_SIZE := Vector2(0.46, 0.74)
const LEAN := -0.2  # radians, card leans back onto its stand
const ICONS := ["star", "moon", "sun", "eye", "key"]

const FRONT_SHADER := """
shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform vec2 card_size = vec2(0.46, 0.74);
uniform int icon = 0;
uniform float glow = 0.0;
uniform float hue_shift = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float band(float d, float c, float w) { return smoothstep(w, w * 0.35, abs(d - c)); }

float sd_box(vec2 p, vec2 b) {
	vec2 q = abs(p) - b;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
}

float sd_icon(vec2 p, int kind) {
	float a = atan(p.y, p.x);
	float r = length(p);
	if (kind == 0) { // star
		float rs = 0.05 + 0.085 * pow(0.5 + 0.5 * cos(a * 5.0 - 1.5708), 1.6);
		return r - rs;
	} else if (kind == 1) { // crescent moon
		return max(r - 0.1, -(length(p - vec2(0.045, 0.02)) - 0.085));
	} else if (kind == 2) { // sun
		float disc = r - 0.055;
		float rays = max(r - 0.125, -(r - 0.08)) + step(0.5, fract(a * 12.0 / 6.2831853)) * 0.2;
		return min(disc, rays);
	} else if (kind == 3) { // eye
		float lens = abs(p.y) - 0.062 * (1.0 - pow(abs(p.x) / 0.115, 2.0)) ;
		float outline = max(lens, abs(p.x) - 0.115);
		float iris = r - 0.03;
		return min(outline > 0.0 ? 1.0 : (lens > -0.011 ? -0.001 : 1.0), iris);
	}
	// key
	float ring = abs(length(p - vec2(0.0, 0.06)) - 0.04) - 0.012;
	float shaft = sd_box(p - vec2(0.0, -0.03), vec2(0.011, 0.075));
	float teeth = sd_box(p - vec2(0.022, -0.085), vec2(0.022, 0.011));
	float teeth2 = sd_box(p - vec2(0.018, -0.055), vec2(0.018, 0.009));
	return min(min(ring, shaft), min(teeth, teeth2));
}

void fragment() {
	vec2 p = (UV - 0.5) * card_size * vec2(1.0, -1.0);
	vec2 q = abs(p) - card_size * 0.5 + 0.03;
	float sd = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.03;
	if (sd > 0.0) discard;
	float d = -sd;
	vec3 gold = vec3(0.88, 0.62, 0.2);
	vec3 navy_a = vec3(0.012, 0.016, 0.06);
	vec3 navy_b = vec3(0.04, 0.025, 0.1);
	vec3 col = mix(navy_a, navy_b, UV.y);
	// faint star dust
	vec2 sc = floor(UV * card_size * 260.0);
	col += vec3(0.5, 0.45, 0.3) * step(0.992, hash(sc)) * 0.35;
	float gold_mask = 0.0;
	// border: thick outer band, gap, hairline, corner diamonds
	float b1 = smoothstep(0.011, 0.0095, d) ;
	float b2 = band(d, 0.0185, 0.0014);
	float b3 = band(d, 0.026, 0.0008);
	gold_mask = max(max(b1, b2), b3 * 0.7);
	vec2 cd = abs(p) - (card_size * 0.5 - vec2(0.048));
	float diamond = smoothstep(0.016, 0.012, abs(cd.x) + abs(cd.y));
	gold_mask = max(gold_mask, diamond);
	// art window (arch)
	vec2 wp = p - vec2(0.0, 0.37 - 0.29 * 0.74);
	float win_half = 0.15;
	float arch_y = wp.y - 0.04;
	float win_d = (arch_y > 0.0) ? length(vec2(wp.x, arch_y)) - win_half : max(abs(wp.x) - win_half, abs(wp.y + 0.0) - 0.15);
	win_d = max(win_d, wp.y - 0.19);
	win_d = max(win_d, -wp.y - 0.15);
	float win_in = smoothstep(0.002, -0.002, win_d);
	vec3 dusk = mix(vec3(0.5, 0.2, 0.12), vec3(0.13, 0.08, 0.3), smoothstep(-0.15, 0.17, wp.y));
	col = mix(col, dusk, win_in);
	// little stars in the window
	col += win_in * vec3(0.9, 0.8, 0.5) * step(0.985, hash(sc + 17.0)) * 0.8;
	float win_line = band(win_d, 0.0, 0.0022) + band(win_d, 0.012, 0.0009) * 0.7;
	gold_mask = max(gold_mask, clamp(win_line, 0.0, 1.0));
	// icon, gold on dusk
	float ic = sd_icon(wp - vec2(0.0, 0.01), icon);
	float ic_fill = smoothstep(0.002, -0.002, ic);
	col = mix(col, vec3(0.98, 0.78, 0.36), ic_fill * win_in);
	// title plate
	vec2 tp = p - vec2(0.0, 0.37 - 0.63 * 0.74);
	float plate = sd_box(tp, vec2(0.185, 0.075));
	float plate_line = band(plate, 0.0, 0.0014) + band(plate, -0.01, 0.0007) * 0.7;
	gold_mask = max(gold_mask, clamp(plate_line, 0.0, 1.0));
	col = mix(col, vec3(0.1, 0.045, 0.1), smoothstep(0.0, -0.003, plate) * 0.9);
	// small divider flourish above the hint
	vec2 fp = p - vec2(0.0, 0.37 - 0.77 * 0.74);
	float flourish = smoothstep(0.0012, 0.0004, abs(fp.y)) * step(abs(fp.x), 0.12) * smoothstep(0.015, 0.0, abs(fp.x) - 0.0) ;
	float fl_dia = smoothstep(0.011, 0.008, abs(fp.x) + abs(fp.y));
	float fl_line = smoothstep(0.0012, 0.0004, abs(fp.y)) * step(abs(fp.x), 0.12) * step(0.014, abs(fp.x));
	gold_mask = max(gold_mask, max(fl_dia, fl_line));
	col = mix(col, gold, clamp(gold_mask, 0.0, 1.0));
	ALBEDO = col;
	METALLIC = gold_mask * 0.55;
	ROUGHNESS = mix(0.8, 0.3, gold_mask);
	EMISSION = (gold * gold_mask * 0.18 + vec3(0.9, 0.6, 0.2) * glow * (0.015 + gold_mask * 0.6)) ;
}
"""

const BACK_SHADER := """
shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform vec2 card_size = vec2(0.46, 0.74);
void fragment() {
	vec2 p = (UV - 0.5) * card_size * vec2(1.0, -1.0);
	vec2 q = abs(p) - card_size * 0.5 + 0.03;
	float sd = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.03;
	if (sd > 0.0) discard;
	float d = -sd;
	vec3 gold = vec3(0.88, 0.62, 0.2);
	vec3 col = mix(vec3(0.16, 0.025, 0.06), vec3(0.08, 0.015, 0.05), length(p) * 1.8);
	float m = 0.0;
	m = max(m, smoothstep(0.011, 0.0095, d));
	m = max(m, smoothstep(0.0016, 0.0006, abs(d - 0.02)));
	// concentric diamonds
	float dia = abs(p.x) * 1.0 + abs(p.y) * 0.62;
	for (int i = 1; i < 6; i++) {
		m = max(m, smoothstep(0.0016, 0.0006, abs(dia - 0.05 * float(i))) * 0.8);
	}
	float rays = smoothstep(0.005, 0.0, abs(fract(atan(p.y, p.x) * 8.0 / 6.2831853) - 0.5) - 0.47) * step(length(p), 0.2) * step(0.04, length(p));
	m = max(m, rays * 0.6);
	m = max(m, smoothstep(0.02, 0.016, length(p)));
	col = mix(col, gold, clamp(m, 0.0, 1.0));
	ALBEDO = col;
	METALLIC = m * 0.5;
	ROUGHNESS = mix(0.8, 0.35, m);
}
"""

var _props: Dictionary = {
	"label": "Take the lantern path",
	"hint": "+2 stealth, -1 speed",
	"action": "",
}

@export var label: String = "Take the lantern path":
	set(value):
		label = value
		_editor_reconfigure()
@export var hint: String = "+2 stealth, -1 speed":
	set(value):
		hint = value
		_editor_reconfigure()
@export_enum("star", "moon", "sun", "eye", "key") var icon: String = "star":
	set(value):
		icon = value
		_editor_reconfigure()
@export var action: Dictionary = {}:
	set(value):
		action = value
		_editor_reconfigure()

var _built := false
var _focused := false
var _taken := false
var _syncing_exports := false

var _card_root := Node3D.new()
var _front := MeshInstance3D.new()
var _back := MeshInstance3D.new()
var _body := MeshInstance3D.new()
var _label := Label3D.new()
var _hint := Label3D.new()
var _hit := Area3D.new()
var _front_material := ShaderMaterial.new()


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
		_taken = false
		visible = true
		_card_root.position = Vector3(0, 0.03, 0.0)
		_card_root.rotation = Vector3(LEAN, 0.0, 0.0)
		_card_root.scale = Vector3.ONE
		return
	_taken = false
	visible = true
	_card_root.position = Vector3(0, 0.16, 0.0)
	_card_root.rotation = Vector3(LEAN - 0.3, PI, 0)
	_card_root.scale = Vector3.ONE * 0.9
	sfx.emit("card_pop")
	var tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.set_parallel(true)
	tween.tween_property(_card_root, "position:y", 0.03, 0.5)
	tween.tween_property(_card_root, "rotation", Vector3(LEAN, 0.0, 0.0), 0.5)
	tween.tween_property(_card_root, "scale", Vector3.ONE, 0.5)


func disappear() -> void:
	if Engine.is_editor_hint():
		queue_free()
		return
	var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.set_parallel(true)
	tween.tween_property(self, "scale", Vector3.ONE * 0.02, 0.2)
	tween.tween_property(self, "position:y", position.y - 0.1, 0.2)
	tween.chain().tween_callback(queue_free)


func set_focused(on: bool) -> void:
	_focused = on
	if _taken:
		return
	if Engine.is_editor_hint():
		_front_material.set_shader_parameter("glow", 1.0 if on else 0.0)
		_card_root.rotation = Vector3(LEAN + (0.1 if on else 0.0), 0.0, 0.0)
		_card_root.position = Vector3(0, 0.03 + (0.05 if on else 0.0), 0.0 + (0.03 if on else 0.0))
		return
	create_tween().tween_method(func(v: float) -> void:
		_front_material.set_shader_parameter("glow", v)
	, float(_front_material.get_shader_parameter("glow")), 1.0 if on else 0.0, 0.14)
	var cam := get_viewport().get_camera_3d()
	var yaw := 0.0
	if on and cam != null:
		var local := to_local(cam.global_position)
		yaw = clampf(local.x, -0.8, 0.8) * 0.08
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT).set_parallel(true)
	tween.tween_property(_card_root, "rotation", Vector3(LEAN + (0.1 if on else 0.0), yaw, 0), 0.16)
	tween.tween_property(_card_root, "position", Vector3(0, 0.03 + (0.05 if on else 0.0), 0.0 + (0.03 if on else 0.0)), 0.16)


func _unhandled_input(event: InputEvent) -> void:
	if not _focused or _taken:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		_activate()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_build_stand()
	_build_card()
	_build_text()
	_build_interaction()
	_apply_props()


func _wood(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.62
	return m


func _build_stand() -> void:
	var wood := _wood(Color("5a3a26"))
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color("c9a24c")
	brass.metallic = 0.8
	brass.roughness = 0.3
	var plate := MeshInstance3D.new()
	var plate_mesh := BoxMesh.new()
	plate_mesh.size = Vector3(0.34, 0.018, 0.17)
	plate.mesh = plate_mesh
	plate.position = Vector3(0, 0.009, 0.045)
	plate.material_override = wood
	plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(plate)
	var lip := MeshInstance3D.new()
	var lip_mesh := BoxMesh.new()
	lip_mesh.size = Vector3(0.34, 0.03, 0.02)
	lip.mesh = lip_mesh
	lip.position = Vector3(0, 0.03, 0.115)
	lip.material_override = wood
	lip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(lip)
	for sx in [-1.0, 1.0]:
		var stud := MeshInstance3D.new()
		var stud_mesh := SphereMesh.new()
		stud_mesh.radius = 0.008
		stud_mesh.height = 0.012
		stud.mesh = stud_mesh
		stud.position = Vector3(sx * 0.15, 0.019, 0.115)
		stud.material_override = brass
		add_child(stud)
	# Back brace that props the card up.
	var brace := MeshInstance3D.new()
	var brace_mesh := BoxMesh.new()
	brace_mesh.size = Vector3(0.03, 0.36, 0.014)
	brace.mesh = brace_mesh
	brace.position = Vector3(0, 0.17, -0.07)
	brace.rotation.x = 0.32
	brace.material_override = wood
	brace.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(brace)


func _build_card() -> void:
	add_child(_card_root)
	_card_root.position = Vector3(0, 0.03, 0.0)
	_card_root.rotation.x = LEAN
	# Pivot is the bottom edge; the card body sits above it.
	var holder := Node3D.new()
	holder.position = Vector3(0, CARD_SIZE.y * 0.5 + 0.045, 0.105)
	_card_root.add_child(holder)

	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(CARD_SIZE.x - 0.02, CARD_SIZE.y - 0.02, 0.006)
	_body.mesh = body_mesh
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color("20102a")
	body_mat.roughness = 0.5
	_body.material_override = body_mat
	_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	holder.add_child(_body)

	var face := QuadMesh.new()
	face.size = CARD_SIZE
	_front.mesh = face
	_front.position = Vector3(0, 0, 0.0032)
	var front_shader := Shader.new()
	front_shader.code = FRONT_SHADER
	_front_material.shader = front_shader
	_front_material.set_shader_parameter("card_size", CARD_SIZE)
	_front_material.set_shader_parameter("icon", 0)
	_front_material.set_shader_parameter("glow", 0.0)
	_front.material_override = _front_material
	_front.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(_front)

	_back.mesh = face
	_back.position = Vector3(0, 0, -0.0032)
	_back.rotation.y = PI
	var back_shader := Shader.new()
	back_shader.code = BACK_SHADER
	var back_mat := ShaderMaterial.new()
	back_mat.shader = back_shader
	back_mat.set_shader_parameter("card_size", CARD_SIZE)
	_back.material_override = back_mat
	_back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(_back)
	_card_root.set_meta("holder", holder)


func _holder() -> Node3D:
	return _card_root.get_meta("holder") as Node3D


func _build_text() -> void:
	var font_sc := _load_font(FONT_SC_PATH)
	var font := _load_font(FONT_PATH)
	_label.font = font_sc
	_label.font_size = 64
	_label.pixel_size = 0.0007
	_label.width = 0.32 / 0.0007
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.line_spacing = -8
	_label.position = Vector3(0, 0.37 - 0.63 * CARD_SIZE.y, 0.0058)
	_label.modulate = Color("f1d27c")
	_label.outline_size = 0
	_label.shaded = false
	_label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_holder().add_child(_label)

	_hint.font = font
	_hint.font_size = 44
	_hint.pixel_size = 0.0007
	_hint.width = 0.34 / 0.0007
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.line_spacing = -6
	_hint.position = Vector3(0, 0.37 - 0.875 * CARD_SIZE.y, 0.0058)
	_hint.modulate = Color("d9c8a4")
	_hint.outline_size = 0
	_hint.shaded = false
	_hint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_holder().add_child(_hint)


func _build_interaction() -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.5, 0.82, 0.25)
	shape.shape = box
	shape.position = Vector3(0, 0.4, 0.06)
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
	var label := str(_props.get("label", "")).substr(0, 64)
	_label.text = label
	_label.font_size = 64 if label.length() <= 16 else (54 if label.length() <= 28 else 44)
	_hint.text = str(_props.get("hint", "")).substr(0, 90)
	var icon_name := str(_props.get("icon", ""))
	var index := ICONS.find(icon_name)
	if index < 0:
		index = absi(label.hash()) % ICONS.size()
	_front_material.set_shader_parameter("icon", index)


func _on_hit_input(_camera: Camera3D, event: InputEvent, _position: Vector3, _normal: Vector3, _shape_idx: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_activate()


func _activate() -> void:
	if _taken:
		return
	if Engine.is_editor_hint():
		_taken = true
		activated.emit({
			"action": _props.get("action"),
			"label": _props.get("label"),
		})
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


func _load_font(path: String) -> Font:
	if ResourceLoader.exists(path):
		return load(path) as Font
	return ThemeDB.fallback_font


func _editor_reconfigure() -> void:
	if not Engine.is_editor_hint() or _syncing_exports:
		return
	configure(_props_from_exports())


func _sync_exports_from_props() -> void:
	_syncing_exports = true
	label = str(_props.get("label", label))
	hint = str(_props.get("hint", hint))
	icon = str(_props.get("icon", icon))
	action = _props.get("action", action) if _props.get("action", action) is Dictionary else {}
	_syncing_exports = false


func _props_from_exports() -> Dictionary:
	return {
		"label": label,
		"hint": hint,
		"icon": icon,
		"action": action,
	}

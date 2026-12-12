extends Node3D

const SPEC := "res://addons/openui/library/game.spec.json"
const RECORDING := "res://examples/integrations/tps-demo/upgrade_faster.oui"
const DIRECTOR := "res://examples/integrations/demo_director.gd"
const CAPTION := "res://examples/integrations/stream_caption.gd"
## Hand-authored OpenUI Lang answer (not a model recording) staged into the level with the game's own scenes.
const AMBUSH := "res://examples/integrations/tps-demo/ambush.oui"
const AMBUSH_REQUEST := "\"Set up an ambush in the cargo hall: three robots behind cover, alarm flares.\""
const ROBOT := "res://enemies/red_robot/red_robot.tscn"
const PROPS := "res://level/geometry/models/props.glb"
## Meshes of the level's own props.glb used as cover (stacked pairs keep their offset).
const COVER_MESHES := {"crate": ["prop_cargobox3_021"], "crates": ["prop_cargobox5b_022", "prop_cargobox5a_019"], "container": ["prop_container2_010"], "barrel": ["prop_barrel3_013"], "gas": ["prop_gastriple_009"], "flare": ["prop_lightstick_000"]}
## Light stick colour -> [light colour, energy, range]: white and cyan light the scene, red is a small accent.
const FLARES := {"white": [Color(0.9, 0.95, 1.0), 4.2, 9.0], "cyan": [Color(0.3, 0.85, 1.0), 2.4, 8.0], "orange": [Color(1.0, 0.5, 0.12), 1.8, 6.0], "red": [Color(1.0, 0.16, 0.1), 1.0, 3.5]}
const SCAN_SHADER := """shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never;
uniform vec4 tint : source_color = vec4(0.38, 0.86, 1.0, 1.0);
uniform float strength = 0.0;
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	ALBEDO = tint.rgb * (0.12 + rim) * strength;
}
"""
## The cargo hall floor below the spawn walkway; `at: [x, z]` is dropped onto it with a ray.
const FLOOR_PROBE_Y := -3.5
const FONT := "res://menu/font/PT_Sans-Web-Bold.ttf"
const CYAN := Color("60dcff")
const TERMINAL_SIZE := Vector2i(1024, 672)
const QUAD_SIZE := Vector2(3.2, 2.1)
const UPGRADES := {
	"rapid": {"cost": 35, "fire_rate": 0.11, "damage": 10, "ammo": 45, "name": "Rapid Coil"},
	"impact": {"cost": 45, "fire_rate": 0.22, "damage": 18, "ammo": 30, "name": "Impact Rounds"},
	"reserve": {"cost": 25, "fire_rate": 0.22, "damage": 10, "ammo": 75, "name": "Reserve Magazine"},
}

## The TPS demo's menu language: skewed translucent boxes, white hairlines, cyan focus, PT Sans Bold.
class HoloTheme:
	extends OpenUITheme
	func panel(_soft := false) -> StyleBoxFlat:
		var box := super._box(Color(1, 1, 1, 0.045), 4.0, gap * 3)
		box.set_border_width_all(2)
		box.border_color = Color(1, 1, 1, 0.2)
		box.border_width_left = 5
		box.border_color = Color(1, 1, 1, 0.2)
		return box
	func _box(color_value: Color, radius_value: float, padding: int) -> StyleBoxFlat:
		var box := super._box(color_value, minf(radius_value, 4.0), padding)
		box.skew = Vector2(0.35, 0)
		box.content_margin_left = padding + 10
		box.content_margin_right = padding + 10
		return box
	func _outlined_box(color_value: Color, border_color_value: Color, radius_value: float, padding: int, border := 1) -> StyleBoxFlat:
		var box := _box(Color(color_value, 0.3) if color_value.a > 0.9 else color_value, radius_value, padding)
		box.set_border_width_all(maxi(border, 3))
		box.border_color = border_color_value
		return box

var base_weapon := {"credits": 100, "fire_rate": 0.22, "damage": 10, "ammo": 30, "equipped": "Standard SMG"}
var weapon := base_weapon.duplicate(true)
var player: Node
var view: OpenUIView
var viewport := SubViewport.new()
var quad := MeshInstance3D.new()
var font: Font
var director
var hud_name := Label.new()
var hud_rows: Dictionary = {}
var ammo_label := Label.new()
var streaming := false
var scene: OpenUISceneRenderer
var caption: CanvasLayer
var cover_templates: Dictionary = {}
var cover_bodies: Array[RID] = [] # rays that drop objects on the floor ignore the cover placed so far
var instant := false

func _enter_tree() -> void:
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

func _ready() -> void:
	await get_tree().process_frame
	font = load(FONT) as Font if ResourceLoader.exists(FONT) else null
	player = $Level/SpawnedNodes.get_node_or_null("1")
	if player == null: return
	_hide_debug_overlay()
	_apply_weapon()
	_build_terminal()
	_build_hud()
	_build_scene_renderer()
	if OS.get_environment("OPENUI_INGAME_TEST") == "1":
		_world_selftest()
		return
	var director_script := load(DIRECTOR) as Script
	if director_script != null and director_script.call("enabled"):
		director = director_script.new()
		add_child(director)
		director.set_pointer_scale(1.5)
		if OS.get_environment("OPENUI_DEMO_BEAT") == "world": _run_world_demo()
		else: _run_demo()
	else:
		await _stream_upgrade()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).physical_keycode == KEY_P:
		_play_ambush()

func _build_terminal() -> void:
	viewport.name = "UpgradeViewport"
	viewport.size = TERMINAL_SIZE
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.transparent_bg = false
	add_child(viewport)
	var backdrop := ColorRect.new()
	backdrop.color = Color("060c14")
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(backdrop)
	var scan := ColorRect.new()
	scan.color = Color(CYAN, 0.9)
	scan.position = Vector2(0, 0)
	scan.size = Vector2(TERMINAL_SIZE.x, 6)
	viewport.add_child(scan)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]: margin.add_theme_constant_override("margin_" + side, 34)
	margin.add_theme_constant_override("margin_top", 30)
	margin.add_theme_constant_override("margin_bottom", 22)
	viewport.add_child(margin)
	view = OpenUIView.new()
	view.library = OpenUIComponentRegistry.from_file(SPEC)
	view.reveal_pacing = true
	margin.add_child(view)
	_apply_holo_theme()
	view.register_tool("get_weapon", func(_args: Dictionary) -> Variant: return weapon.duplicate(true))
	view.register_tool("buy_upgrade", _buy_upgrade)
	var chip := _label("RECORDED REPLAY", 21, Color("06121c"))
	var chip_box := StyleBoxFlat.new()
	chip_box.bg_color = CYAN
	chip_box.skew = Vector2(0.35, 0)
	chip_box.content_margin_left = 14; chip_box.content_margin_right = 14; chip_box.content_margin_top = 1; chip_box.content_margin_bottom = 2
	chip.add_theme_stylebox_override("normal", chip_box)
	chip.position = Vector2(TERMINAL_SIZE.x - 250, TERMINAL_SIZE.y - 44)
	viewport.add_child(chip)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = viewport.get_texture()
	material.albedo_color = Color(1.25, 1.25, 1.25)
	material.cull_mode = BaseMaterial3D.CULL_BACK
	var mesh := QuadMesh.new()
	mesh.size = QUAD_SIZE
	quad.mesh = mesh
	quad.material_override = material
	quad.position = Vector3(62.3, 1.45, 75.9)
	quad.rotation_degrees = Vector3(0, 52, 0)
	$Level.add_child(quad)
	var frame := MeshInstance3D.new()
	var frame_mesh := BoxMesh.new()
	frame_mesh.size = Vector3(QUAD_SIZE.x + 0.14, QUAD_SIZE.y + 0.14, 0.06)
	frame.mesh = frame_mesh
	var frame_material := StandardMaterial3D.new()
	frame_material.albedo_color = Color("0c141d")
	frame_material.emission_enabled = true
	frame_material.emission = Color("23b8ea")
	frame_material.emission_energy_multiplier = 0.35
	frame.material_override = frame_material
	$Level.add_child(frame)
	frame.global_transform = quad.global_transform.translated_local(Vector3(0, 0, -0.04))

func _apply_holo_theme() -> void:
	var holo := HoloTheme.new()
	holo.background = Color("060c14")
	holo.surface = Color("0b1622")
	holo.ink = Color("eef8ff")
	holo.muted = Color("8fb3c4")
	holo.faint = Color("3d5a6b")
	holo.info = CYAN
	holo.success = Color("7cf2c0")
	holo.warning = Color("ffb35c")
	holo.danger = Color("ff6b5e")
	holo.chart1 = Color("0d6f9c")
	holo.radius = 4.0
	holo.gap = 5
	holo.text_scale = 1.5
	if font != null:
		holo.body_font = font
		holo.display_font = font
	view.library.ui_theme = holo
	view.theme = holo.build()
	view.theme.set_stylebox("panel", "PanelContainer", StyleBoxEmpty.new())

func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	if font != null: label.add_theme_font_override("font", font)
	return label

## Weapon readout in the canvas_items-stretched 1920x1080 HUD space, styled like the TPS demo menu.
func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	var panel := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.02, 0.05, 0.08, 0.78)
	box.skew = Vector2(0.18, 0)
	box.border_width_left = 6
	box.border_color = CYAN
	box.set_corner_radius_all(6)
	box.content_margin_left = 34; box.content_margin_right = 40; box.content_margin_top = 18; box.content_margin_bottom = 22
	panel.add_theme_stylebox_override("panel", box)
	panel.position = Vector2(64, 720)
	layer.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var caption := _label("WEAPON", 22, Color(CYAN, 0.85))
	column.add_child(caption)
	hud_name.add_theme_font_size_override("font_size", 40)
	hud_name.add_theme_color_override("font_color", Color.WHITE)
	if font != null: hud_name.add_theme_font_override("font", font)
	column.add_child(hud_name)
	for key in ["fire", "damage", "ammo"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		var name_label := _label({"fire": "ROUNDS/S", "damage": "DAMAGE", "ammo": "MAGAZINE"}[key], 24, Color("a9c3cf"))
		name_label.custom_minimum_size.x = 150
		row.add_child(name_label)
		var track := Panel.new()
		track.custom_minimum_size = Vector2(300, 16)
		track.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var track_box := StyleBoxFlat.new()
		track_box.bg_color = Color(1, 1, 1, 0.12)
		track_box.skew = Vector2(0.5, 0)
		track.add_theme_stylebox_override("panel", track_box)
		row.add_child(track)
		var fill := Panel.new()
		var fill_box := StyleBoxFlat.new()
		fill_box.bg_color = Color.WHITE
		fill_box.skew = Vector2(0.5, 0)
		fill.add_theme_stylebox_override("panel", fill_box)
		fill.size = Vector2(0, 16)
		track.add_child(fill)
		var value := _label("", 28, Color.WHITE)
		value.custom_minimum_size.x = 90
		row.add_child(value)
		var delta := _label("", 26, CYAN)
		row.add_child(delta)
		column.add_child(row)
		hud_rows[key] = {"fill": fill, "fill_box": fill_box, "value": value, "delta": delta}
	ammo_label.add_theme_font_size_override("font_size", 84)
	ammo_label.add_theme_color_override("font_color", Color.WHITE)
	ammo_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	ammo_label.add_theme_constant_override("shadow_offset_y", 4)
	if font != null: ammo_label.add_theme_font_override("font", font)
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_label.position = Vector2(1500, 930)
	ammo_label.size = Vector2(340, 100)
	layer.add_child(ammo_label)
	_update_hud(false)

func _hud_values() -> Dictionary:
	return {"fire": 1.0 / float(weapon.fire_rate), "damage": float(weapon.damage), "ammo": float(weapon.ammo)}

func _update_hud(animate: bool) -> void:
	hud_name.text = str(weapon.equipped).to_upper()
	var now := _hud_values()
	var base := {"fire": 1.0 / float(base_weapon.fire_rate), "damage": float(base_weapon.damage), "ammo": float(base_weapon.ammo)}
	var limits := {"fire": 10.0, "damage": 20.0, "ammo": 80.0}
	for key in hud_rows:
		var row: Dictionary = hud_rows[key]
		var fill := row.fill as Panel
		var width := 300.0 * clampf(float(now[key]) / float(limits[key]), 0.04, 1.0)
		(row.value as Label).text = ("%.1f" % now[key]) if key == "fire" else str(int(now[key]))
		var change := float(now[key]) / float(base[key]) - 1.0
		(row.delta as Label).text = "" if absf(change) < 0.01 else "+%d%%" % roundi(change * 100.0)
		(row.fill_box as StyleBoxFlat).bg_color = CYAN if absf(change) >= 0.01 else Color.WHITE
		if animate:
			fill.create_tween().tween_property(fill, "size:x", width, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			if absf(change) >= 0.01:
				var label := row.value as Label
				label.modulate = Color(CYAN, 1.0) * 1.6
				label.create_tween().tween_property(label, "modulate", Color.WHITE, 0.8)
		else:
			fill.size.x = width
	ammo_label.text = "%d / %d" % [int(player.get_meta("openui_ammo", weapon.ammo)) if player != null else int(weapon.ammo), int(weapon.ammo)]

func _stream_upgrade() -> void:
	if streaming or view == null: return
	streaming = true
	view.reset()
	var program := FileAccess.get_file_as_string(RECORDING)
	var step := maxi(12, program.length() / 75)
	for offset in range(0, program.length(), step):
		view.push(program.substr(offset, step))
		await get_tree().create_timer(1.0 / 30.0).timeout
	view.end_stream()
	streaming = false

func _buy_upgrade(args: Dictionary) -> Variant:
	var id := str(args.get("upgrade_id", ""))
	if not UPGRADES.has(id): return {"ok": false, "error": "unknown upgrade"}
	var upgrade: Dictionary = UPGRADES[id]
	if int(weapon.credits) < int(upgrade.cost): return {"ok": false, "error": "not enough credits"}
	weapon.credits = int(weapon.credits) - int(upgrade.cost)
	weapon.fire_rate = float(upgrade.fire_rate)
	weapon.damage = int(upgrade.damage)
	weapon.ammo = int(upgrade.ammo)
	weapon.equipped = "SMG + " + str(upgrade.name)
	_apply_weapon()
	_update_hud(true)
	return weapon.duplicate(true)

func _apply_weapon() -> void:
	if player == null: return
	var timer := player.get_node_or_null("FireCooldown") as Timer
	if timer != null: timer.wait_time = float(weapon.fire_rate)
	player.set_meta("openui_ammo", int(weapon.ammo))
	player.set_meta("openui_damage", int(weapon.damage))

func _hide_debug_overlay() -> void:
	var debug := $Level.get_node_or_null("Debug") as CanvasItem
	if debug != null:
		debug.visible = false
		if debug is Label:
			(debug as Label).set_process(false)

# --- in-game encounter: OpenUI Lang staged into the level itself (P replays it) ---

## Robot(at, facing?), Cover(kind, at, turn?), Flare(at, color?): the game's red robot scene with its own AI,
## the level's prop meshes with collision, and light sticks with a coloured light, placed on the floor.
func _build_scene_renderer() -> void:
	scene = OpenUISceneRenderer.new()
	scene.name = "OpenUIEncounter"
	scene.target = $Level/SpawnedNodes
	add_child(scene)
	scene.register("Robot(at: number[], facing?: number)", _spawn_robot, Callable(), Callable(),
		"The level's red robot at [x, z], facing degrees (0 = +z). It guards and fires at the player.")
	scene.register("Cover(kind: \"crate\" | \"crates\" | \"container\" | \"barrel\" | \"gas\", at: number[], turn?: number)", _place_cover, Callable(), Callable(),
		"A prop from the level with collision, at [x, z], turned by degrees.")
	scene.register("Flare(at: number[], color?: \"white\" | \"cyan\" | \"orange\" | \"red\")", _place_flare, Callable(), Callable(),
		"A light stick on the floor that lights the area in its colour.")

func _floor(at: Variant) -> Vector3:
	var xz := Vector2(float(at[0]), float(at[1])) if at is Array and (at as Array).size() >= 2 else Vector2(64, 50)
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(Vector3(xz.x, FLOOR_PROBE_Y, xz.y), Vector3(xz.x, FLOOR_PROBE_Y - 20.0, xz.y))
	query.collide_with_areas = false
	query.exclude = cover_bodies
	var hit := space.intersect_ray(query)
	return Vector3(xz.x, (hit.position as Vector3).y if not hit.is_empty() else -6.4, xz.y)

func _spawn_robot(p: Dictionary) -> Node3D:
	var robot := (load(ROBOT) as PackedScene).instantiate() as Node3D
	robot.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(float(p.get("facing", 0)))), _floor(p.at))
	$Level/SpawnedNodes.add_child(robot, true)
	if not instant:
		var model := robot.get_node_or_null("RedRobotModel") as Node3D
		if model != null:
			var size := model.scale
			model.scale = size * 0.05
			model.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(model, "scale", size, 0.35)
		_scan(robot)
	return robot

func _place_cover(p: Dictionary) -> Node3D:
	var holder := _prop(str(p.kind), true)
	holder.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(float(p.get("turn", 0)))), _floor(p.at))
	$Level/SpawnedNodes.add_child(holder)
	if not instant: _drop_in(holder)
	return holder

func _place_flare(p: Dictionary) -> Node3D:
	var holder := _prop("flare", false)
	holder.position = _floor(p.at)
	var flare: Array = FLARES.get(str(p.get("color", "white")), FLARES.white)
	var color: Color = flare[0]
	var energy: float = flare[1]
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 0.0 if not instant else energy
	light.omni_range = flare[2]
	light.shadow_enabled = true
	light.position = Vector3(0, 1.7, 0) # robot chest height, so the stick lights faces, not just the floor
	holder.add_child(light)
	for mesh in holder.find_children("*", "MeshInstance3D", true, false):
		var glow := StandardMaterial3D.new()
		glow.albedo_color = color
		glow.emission_enabled = true
		glow.emission = color
		glow.emission_energy_multiplier = 6.0
		(mesh as MeshInstance3D).material_override = glow
	$Level/SpawnedNodes.add_child(holder)
	if not instant:
		var tween := light.create_tween()
		tween.tween_property(light, "light_energy", energy * 1.5, 0.12)
		tween.tween_property(light, "light_energy", energy * 0.75, 0.3)
		tween.tween_property(light, "light_energy", energy, 0.6).set_trans(Tween.TRANS_SINE)
	return holder

## A Node3D holding copies of the level's prop meshes for `kind`, bottom on y = 0 and centred, plus a box collider.
func _prop(kind: String, solid: bool) -> Node3D:
	if cover_templates.is_empty():
		var props := (load(PROPS) as PackedScene).instantiate()
		for key in COVER_MESHES:
			var group := Node3D.new()
			var first_origin := Vector3.INF
			for mesh_name in COVER_MESHES[key]:
				var source := props.find_child(mesh_name, true, false) as MeshInstance3D
				if source == null: continue
				var copy := source.duplicate() as MeshInstance3D
				if first_origin == Vector3.INF: first_origin = source.transform.origin
				copy.transform.origin = source.transform.origin - first_origin
				group.add_child(copy)
			var box := AABB()
			var first := true
			for mesh in group.find_children("*", "MeshInstance3D", true, false):
				var piece := (mesh as MeshInstance3D)
				var local := _relative_transform(piece, group) * piece.get_aabb()
				box = local if first else box.merge(local)
				first = false
			for child in group.get_children(): (child as Node3D).position -= Vector3(box.get_center().x, box.position.y, box.get_center().z)
			group.set_meta("size", box.size)
			cover_templates[key] = group
		props.free()
	var template := cover_templates.get(kind, cover_templates.crate) as Node3D
	var holder := template.duplicate() as Node3D
	holder.name = "OpenUI" + kind.capitalize()
	if solid:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box_shape := BoxShape3D.new()
		var size: Vector3 = template.get_meta("size")
		box_shape.size = size
		shape.shape = box_shape
		shape.position.y = size.y * 0.5
		body.add_child(shape)
		holder.add_child(body)
		cover_bodies.append(body.get_rid())
	return holder

func _relative_transform(node: Node3D, ancestor: Node3D) -> Transform3D:
	var result := Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != ancestor:
		result = (current as Node3D).transform * result
		current = current.get_parent()
	return result

func _drop_in(node: Node3D) -> void:
	var land := node.position
	node.position = land + Vector3(0, 2.2, 0)
	var tween := node.create_tween()
	tween.tween_property(node, "position", land, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(_scan.bind(node))

## A short cyan rim pulse (0.6 s) on everything an answer line spawned, then the meshes are left as they were.
func _scan(node: Node) -> void:
	var material := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = SCAN_SHADER
	material.shader = shader
	var meshes := node.find_children("*", "MeshInstance3D", true, false)
	for mesh in meshes:
		# The laser beam is hidden by its own alpha, so an overlay would light it up; skip it.
		if (mesh as Node).get_parent().name != "RayFrom": (mesh as MeshInstance3D).material_overlay = material
	var tween := node.create_tween()
	tween.tween_method(func(value: float) -> void: material.set_shader_parameter("strength", value), 0.9, 0.0, 0.5).set_ease(Tween.EASE_IN)
	tween.tween_callback(func() -> void:
		for mesh in meshes:
			if is_instance_valid(mesh): (mesh as MeshInstance3D).material_overlay = null)

func _play_ambush(chunk := 7, interval := 1.0 / 30.0) -> void:
	if caption == null: _build_caption()
	scene.reset()
	cover_bodies.clear()
	var text := FileAccess.get_file_as_string(AMBUSH)
	for offset in range(0, text.length(), chunk):
		scene.push(text.substr(offset, chunk))
		caption.call("show_source", text.substr(0, offset + chunk))
		await get_tree().create_timer(interval).timeout
	scene.end_stream()
	caption.call("show_source", text)

func _build_caption() -> void:
	caption = (load(CAPTION) as Script).new()
	add_child(caption)
	caption.call("setup", AMBUSH_REQUEST, "HAND-AUTHORED REPLAY  ·  not a model call", Rect2(Vector2(40, 36), Vector2(660, 0)),
		{"bg": Color(0.02, 0.05, 0.08, 0.84), "ink": Color("eef8ff"), "dim": Color(1, 1, 1, 0.38), "accent": CYAN, "font": font, "size": 21, "lines": 11, "radius": 6, "border_width": 2, "border": Color(CYAN, 0.5), "chip_bg": CYAN, "chip_ink": Color("06121c")})

func _stage_world_camera() -> void:
	var level_camera := $Level.get_node_or_null("Camera3D") as Camera3D
	if level_camera == null: return
	level_camera.current = true
	level_camera.fov = 56.0
	level_camera.global_position = Vector3(56.4, -0.2, 57.3)
	level_camera.look_at(Vector3(69.0, -6.0, 57.0), Vector3.UP)
	var drift := level_camera.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	drift.tween_property(level_camera, "global_position", Vector3(57.2, -0.3, 57.2), 5.0)

func _run_world_demo() -> void:
	quad.visible = false
	# The player waits up on the spawn walkway, just outside the robots' 20 m detection sphere, so they hold
	# their posts for the shot; in normal play (P) they come for the player.
	player.global_position = Vector3(65.6, -1.05, 79.6)
	_stage_world_camera()
	await director.lead_in()
	await _play_ambush()
	await director.wait(0.9)
	await director.capture("OPENUI_SHOT_AFTER")
	await director.wait(1.0)
	get_tree().quit()

## OPENUI_INGAME_TEST=1: the encounter streamed in small chunks must spawn the same game objects as a one-shot parse.
func _world_selftest() -> void:
	instant = true
	var text := FileAccess.get_file_as_string(AMBUSH)
	var expected := {}
	var failures: Array[String] = []
	for chunk in [0, 1, 4, 13]:
		scene.reset()
		cover_bodies.clear()
		await get_tree().process_frame
		if chunk == 0:
			var result := scene.set_program(text)
			if not result.get("errors", []).is_empty(): failures.append("parse errors: %s" % [result.errors])
		else:
			await scene.play(text, chunk, 0.0)
		var snapshot := {}
		for key in scene.rendered():
			var node := scene.handle(key) as Node3D
			if node != null: snapshot[key] = [scene.rendered()[key].type, node.get_class(), node.global_position.snappedf(0.01), node.get_parent().name]
		if chunk == 0:
			expected = snapshot
			var robots := 0
			for key in snapshot:
				if snapshot[key][0] == "Robot":
					robots += 1
					if not (scene.handle(key) as Node).has_method("hit") or snapshot[key][3] != "SpawnedNodes": failures.append("%s is not the game's robot in SpawnedNodes" % key)
					if absf(float(snapshot[key][2].y) + 6.4) > 0.5: failures.append("%s is not on the hall floor (%s)" % [key, snapshot[key][2]])
			if robots != 3 or snapshot.size() != 10: failures.append("expected 3 robots and 10 objects, got %d and %d" % [robots, snapshot.size()])
			if (scene.handle("wall") as Node).find_children("*", "CollisionShape3D", true, false).is_empty(): failures.append("cover has no collision")
		elif snapshot != expected:
			failures.append("chunk %d: streamed encounter differs from the one-shot parse" % chunk)
	print("OPENUI_INGAME_TEST %s %s" % ["PASS" if failures.is_empty() else "FAIL", "; ".join(failures) if not failures.is_empty() else "ambush: 3 robots, 4 covers, 3 light sticks on the hall floor, streamed == one-shot at chunk 1/4/13"])
	get_tree().quit(0 if failures.is_empty() else 1)

# --- demo staging (OPENUI_DEMO=1 only) ---

func _stage_camera() -> void:
	player.global_position = Vector3(65.6, -1.05, 79.6)
	player.rotation.y = deg_to_rad(-140.0)
	var level_camera := $Level.get_node_or_null("Camera3D") as Camera3D
	if level_camera != null:
		level_camera.current = true
		level_camera.fov = 60.0
		var target := quad.global_position
		level_camera.global_position = target + quad.global_transform.basis.z * 3.25 + quad.global_transform.basis.x * -1.6 + Vector3(0, -0.05, 0)
		level_camera.look_at(target + quad.global_transform.basis.x * -0.8 + Vector3(0, -0.5, 0), Vector3.UP)
	var crosshair := player.get_node_or_null("Crosshair") as CanvasItem
	if crosshair != null: crosshair.visible = false

func _run_demo() -> void:
	_stage_camera()
	await director.lead_in()
	await _stream_upgrade()
	await director.wait(0.5)
	await director.capture("OPENUI_SHOT_BEFORE")
	var button := _first_button("rapid")
	if button != null:
		var local := button.get_global_rect().get_center()
		var screen := _terminal_to_screen(local)
		director.show_pointer_at(screen + Vector2(-420, 260))
		await director.glide_to(screen, 0.65)
		await director.wait(0.15)
		await director.click(viewport, local)
	await director.wait(0.5)
	director.hide_pointer(viewport)
	await director.wait(0.7)
	await director.capture("OPENUI_SHOT_AFTER")
	await director.wait(1.3)
	get_tree().quit()

## Maps a pixel on the terminal SubViewport to the 1920x1080 canvas the pointer layer draws in.
func _terminal_to_screen(local: Vector2) -> Vector2:
	var uv := local / Vector2(TERMINAL_SIZE)
	var point := quad.global_transform * Vector3((uv.x - 0.5) * QUAD_SIZE.x, (0.5 - uv.y) * QUAD_SIZE.y, 0.0)
	var on_window := get_viewport().get_camera_3d().unproject_position(point)
	return on_window

func _first_button(statement_id: String) -> Button:
	var node := view.statement_node(statement_id)
	if node == null: return null
	var buttons := node.find_children("*", "Button", true, false)
	return buttons[0] as Button if not buttons.is_empty() else null

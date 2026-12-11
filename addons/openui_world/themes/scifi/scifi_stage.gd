extends Node3D

## Stage dressing for hosts that opt in (the adventure does): the host's room is hidden, a
## holo-table stands on a dark command deck, the host's anchors move onto the projection
## glass, and its 2D chrome becomes squared glass readouts. undress() reverts all of it, so
## a live theme switch is lossless.

const KIT := preload("res://addons/openui/world3d/themes/scifi/scifi_kit.gd")
const DRESSING := preload("res://addons/openui/world3d/themes/scifi/scifi_dressing.gd")
const TABLE_CENTER := Vector3(0.0, 0.0, 0.42)
const TABLE_TOP := 0.74
const GLASS := Vector2(2.62, 1.66)   # the lit projection area
const BODY := Vector2(2.86, 1.88)    # the table slab around it
const BULKHEAD_RADIUS := 4.5          # apothem of the deck's ring wall
const BULKHEAD_SEGMENTS := 12
const INSPECTOR_FOOT := 62.0  # px kept free under the part inspector for the mode badge

## Anchor name -> [position, uniform scale] on the table glass.
const ANCHORS := {
	"table": [Vector3(0.0, TABLE_TOP, 0.46), 1.15],
	"card_row": [Vector3(0.0, TABLE_TOP, -0.2), 0.78],
	"enemy_floor": [Vector3(-0.2, TABLE_TOP, 0.18), 0.86],
	"dice_tray": [Vector3(0.84, TABLE_TOP, 0.56), 0.82],
	"loot_spot": [Vector3(-0.05, TABLE_TOP, 0.4), 1.15],
	"purse": [Vector3(1.0, TABLE_TOP, 0.9), 0.9],
	"board": [Vector3(0.42, TABLE_TOP, 0.32), 1.0],
	"counter": [Vector3(0.0, TABLE_TOP, 0.42), 1.0],
	"shelf": [Vector3(0.0, TABLE_TOP, 0.1), 0.9],
	"scenery": [Vector3(0.0, TABLE_TOP, 0.42), 0.3],
}

var host: Node
var theme: Resource
var dressed := false
var _hidden: Dictionary = {}       # node -> previous visible
var _anchor_saved: Dictionary = {} # name -> Transform3D
var _camera_env: Environment
var _env: Environment
var _set := Node3D.new()
var _overrides: Dictionary = {}    # control instance id -> {key: [had, value]}
var _controls: Dictionary = {}     # control instance id -> weakref
var _restyle_clock := 0.0
var _natural_sizes: Dictionary = {}  # control instance id -> font size before one-line fitting
var _time := 0.0
var _status_lights: Array[MeshInstance3D] = []
var _station_lights: Array[OmniLight3D] = []


func dress(next_host: Node, next_theme: Resource) -> void:
	host = next_host
	theme = next_theme
	if dressed: return
	dressed = true
	_hide_room()
	_build_set()
	_move_anchors()
	_reposition_after_switch()
	_set_environment()
	_restyle_chrome()
	set_process(true)


func undress() -> void:
	if not dressed: return
	dressed = false
	set_process(false)
	for node in _hidden:
		if is_instance_valid(node): (node as Node3D).visible = bool(_hidden[node])
	_hidden.clear()
	for child in _set.get_children(): child.queue_free()
	_status_lights.clear()
	_station_lights.clear()
	_restore_anchors()
	_reposition_after_switch()
	var camera := _camera()
	if camera != null: camera.environment = _camera_env
	_restore_chrome()


func _process(delta: float) -> void:
	_time += delta
	_restyle_clock += delta
	if _restyle_clock > 0.4:
		_restyle_clock = 0.0
		_restyle_chrome()
	# the console's status pips step through a slow pattern
	for i in _status_lights.size():
		var on := int(_time * 2.0 + i * 1.7) % 5 != 0
		_status_lights[i].visible = on
	_yield_readouts(delta)


## The rim readouts are dressing: when the program's scenery (a keep, a stall) stands in front
## of one, the readout collapses like a screen switching off and comes back once the corner is
## clear, so a tall hologram and its name never sit on top of a data board.
func _yield_readouts(delta: float) -> void:
	var view := _view() if host != null else null
	var props: Array[Node3D] = []
	if view != null:
		for key in view._nodes:
			var part: Variant = view._nodes[key]
			if not is_instance_valid(part) or not part is Node3D: continue
			var node := part as Node3D
			if node.get_meta("openui_type", "") != "Prop" or not node.is_visible_in_tree(): continue
			if node.has_method("prop_shape") and str(node.call("prop_shape").get("kind", "")) == "flat": continue
			props.append(node)
	for board in get_tree().get_nodes_in_group(DRESSING.READOUT_GROUP):
		var stand := board as Node3D
		if stand == null or not is_ancestor_of(stand): continue
		var blocked := false
		for prop in props:
			var d := prop.global_position - stand.global_position
			# beside it (x) and on the glass in front of it (toward the reader)
			if absf(d.x) < 0.5 and d.z > -0.2 and d.z < 0.95: blocked = true
		var shown := float(stand.get_meta("readout_shown", 1.0))
		shown = move_toward(shown, 0.0 if blocked else 1.0, delta * 5.0)
		stand.set_meta("readout_shown", shown)
		stand.scale = Vector3(1.0, maxf(shown, 0.02), 1.0)
		stand.visible = shown > 0.03


# ------------------------------------------------------------------ room

func _keep(node: Node) -> bool:
	if node == self or node is Camera3D or node is Marker3D or node is CanvasLayer or node is WorldEnvironment: return true
	if node is OpenUIWorldView: return true
	return not node is Node3D


func _hide_room() -> void:
	for child in host.get_children():
		if _keep(child): continue
		var n := child as Node3D
		_hidden[n] = n.visible
		n.visible = false
	if _set.get_parent() == null:
		_set.name = "ScifiSet"
		add_child(_set)


## A rectangle with 45-degree corners, extruded: the footprint of everything on the deck.
static func _chamfer_points(size: Vector2, c: float) -> PackedVector2Array:
	var h := size * 0.5
	return PackedVector2Array([
		Vector2(-h.x + c, -h.y), Vector2(h.x - c, -h.y), Vector2(h.x, -h.y + c), Vector2(h.x, h.y - c),
		Vector2(h.x - c, h.y), Vector2(-h.x + c, h.y), Vector2(-h.x, h.y - c), Vector2(-h.x, -h.y + c),
	])


static func _slab(size: Vector2, c: float, height: float, top_only := false) -> ArrayMesh:
	var pts := _chamfer_points(size, c)
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var n := pts.size()
	for i in n:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		# top fan (clockwise seen from above -> front faces up in Godot)
		positions.append_array([Vector3(0, height, 0), Vector3(a.x, height, a.y), Vector3(b.x, height, b.y)])
		normals.append_array([Vector3.UP, Vector3.UP, Vector3.UP])
		if top_only: continue
		var side := Vector3(b.y - a.y, 0, -(b.x - a.x)).normalized() * -1.0
		positions.append_array([Vector3(a.x, 0, a.y), Vector3(a.x, height, a.y), Vector3(b.x, height, b.y)])
		positions.append_array([Vector3(a.x, 0, a.y), Vector3(b.x, height, b.y), Vector3(b.x, 0, b.y)])
		for k in 6: normals.append(side)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = positions
	arr[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


func _add(mesh: Mesh, mat: Material, at: Vector3, shadow := true) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_set.add_child(node)
	return node


func _build_set() -> void:
	var cyan := KIT.cyan(theme)
	var amber := KIT.amber(theme)
	var steel := KIT.color(theme, "outline", KIT.STEEL)
	var hull_dark := KIT.solid(steel.darkened(0.45), 0.42, 0.55)
	var hull_mid := KIT.solid(steel.darkened(0.15), 0.5, 0.45)
	var center := TABLE_CENTER
	# deck: dark plating with a faint metre grid that falls off into the fog
	var deck := KIT.floor_strip(Vector2(24, 18), _deck_material(), 0.0)
	deck.position = Vector3(0, 0.0, 0.0)
	_set.add_child(deck)
	# pedestal and a stepped plinth under the table
	_add(_slab(Vector2(3.3, 2.3), 0.4, 0.06), hull_dark, center)
	_add(_slab(Vector2(3.34, 2.34), 0.41, 0.012), KIT.emissive(cyan, 0.8), center + Vector3(0, 0.024, 0), false)
	_add(_slab(Vector2(2.2, 1.2), 0.24, TABLE_TOP - 0.12), hull_dark, center)
	# table slab: a dark body, a lit seam around its waist, a bevelled lip, then the glass
	_add(_slab(BODY, 0.34, 0.1), hull_mid, center + Vector3(0, TABLE_TOP - 0.115, 0))
	_add(_slab(BODY + Vector2(0.024, 0.024), 0.345, 0.012), KIT.emissive(cyan, 2.4), center + Vector3(0, TABLE_TOP - 0.07, 0), false)
	_add(_slab(BODY, 0.34, 0.02), hull_dark, center + Vector3(0, TABLE_TOP - 0.022, 0))
	var glass := _add(_slab(GLASS, 0.28, 0.001, true), _glass_material(), center + Vector3(0, TABLE_TOP - 0.0012, 0), false)
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glass_outline(center + Vector3(0, TABLE_TOP + 0.0004, 0), cyan)
	# the near edge is the crew's console: status pips and one amber warning strip
	_console(center, cyan, amber, hull_mid)
	_deck_stations(cyan)
	_lights(cyan)
	DRESSING.build(_set, theme, center, TABLE_TOP, GLASS, BODY, glass.material_override as ShaderMaterial)


func _glass_material() -> ShaderMaterial:
	var mat := KIT.grid(GLASS * 0.5, Color("040a14"), KIT.cyan(theme))
	mat.set_shader_parameter("minor_alpha", 0.04)
	mat.set_shader_parameter("major_alpha", 0.1)
	# the table's own signature: a hex lattice of projector cells, a few of them waking with
	# data, instead of the default square tron grid
	mat.set_shader_parameter("hex", float(_knob("hex_cell", 0.11)))
	mat.set_shader_parameter("hex_alpha", 0.13)
	mat.set_shader_parameter("hex_cells", 0.06)
	mat.set_shader_parameter("rings", 0.3)
	mat.set_shader_parameter("sweep", 0.0)
	# Compatibility (the web build) has no glow pass and a flatter curve: lift the grid there
	mat.set_shader_parameter("glow", 2.2 if _compat() else 1.0)
	mat.set_shader_parameter("edge_glow", 0.0)
	return mat


static func _compat() -> bool:
	return str(RenderingServer.get_current_rendering_method()) == "gl_compatibility"


func _deck_material() -> ShaderMaterial:
	var mat := KIT.grid(Vector2(7.0, 5.0), _knob("deck", Color("03060c")), KIT.cyan(theme))
	mat.set_shader_parameter("minor", 0.5)
	mat.set_shader_parameter("major", 2.0)
	mat.set_shader_parameter("minor_alpha", 0.0)
	mat.set_shader_parameter("major_alpha", 0.07)
	mat.set_shader_parameter("hex", 0.9)
	mat.set_shader_parameter("hex_alpha", 0.03)
	mat.set_shader_parameter("rings", 0.0)
	mat.set_shader_parameter("sweep", 0.0)
	return mat


## A crisp lit line around the glass, with brighter ticks at the chamfers.
func _glass_outline(at: Vector3, cyan: Color) -> void:
	var pts := _chamfer_points(GLASS, 0.28)
	var line := KIT.emissive(cyan, 2.0)
	var hot := KIT.emissive(KIT.ice(theme), 3.0)
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		var length := a.distance_to(b)
		var mid := (a + b) * 0.5
		var strip := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(length, 0.008)
		strip.mesh = plane
		strip.material_override = hot if i % 2 == 1 else line
		strip.position = at + Vector3(mid.x, 0.0, mid.y)
		strip.rotation.y = -atan2(b.y - a.y, b.x - a.x)
		strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_set.add_child(strip)


func _console(center: Vector3, cyan: Color, amber: Color, hull: Material) -> void:
	var front_z := center.z + BODY.y * 0.5
	var y := TABLE_TOP - 0.06
	# a sloped lip along the near edge
	var lip := MeshInstance3D.new()
	lip.mesh = KIT.box(Vector3(BODY.x - 0.9, 0.06, 0.16))
	lip.material_override = hull
	lip.position = Vector3(0, y - 0.01, front_z + 0.05)
	lip.rotation.x = deg_to_rad(28)
	_set.add_child(lip)
	var pip_mesh := KIT.box(Vector3(0.036, 0.008, 0.014))
	for i in 9:
		var pip := MeshInstance3D.new()
		pip.mesh = pip_mesh
		pip.material_override = KIT.emissive(KIT.ice(theme) if i % 4 == 0 else cyan, 1.4 if i % 4 == 0 else 0.9)
		pip.position = Vector3(-0.62 + i * 0.07, y + 0.026, front_z + 0.055)
		pip.rotation.x = deg_to_rad(28)
		_set.add_child(pip)
		_status_lights.append(pip)
	# the one warm mark on the deck: a hazard strip by the console
	for i in 4:
		var stripe := MeshInstance3D.new()
		stripe.mesh = KIT.box(Vector3(0.026, 0.008, 0.02))
		stripe.material_override = KIT.emissive(amber, 1.5)
		stripe.position = Vector3(0.42 + i * 0.055, y + 0.026, front_z + 0.055)
		stripe.rotation = Vector3(deg_to_rad(28), 0, deg_to_rad(-30))
		_set.add_child(stripe)


## The command deck is walled in: a ring bulkhead with crew stations built into it, so the
## top of the frame shows one continuous wall of lit desks and screens rather than separate
## boxes floating in the fog. Each station has a sloped desk with a lit screen and front lip,
## a wall screen above it, and a light line running round the whole ring at shoulder height.
func _deck_stations(cyan: Color) -> void:
	var steel: Color = _knob("hull", KIT.color(theme, "outline", KIT.STEEL))
	var wall_mat := KIT.solid(steel.darkened(0.55), 0.5, 0.45)
	var desk_mat := KIT.solid(steel.darkened(0.2), 0.42, 0.55)
	var screen_energy := float(_knob("screen_energy", 1.0))
	var screen := StandardMaterial3D.new()
	screen.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	screen.albedo_texture = KIT.tex("screen")
	screen.albedo_color = Color(cyan.r, cyan.g, cyan.b) * (0.75 * screen_energy)
	var wall_screen := screen.duplicate() as StandardMaterial3D
	wall_screen.albedo_color = Color(cyan.r, cyan.g, cyan.b) * (0.45 * screen_energy)
	var line := KIT.emissive(cyan, 0.9)
	var seam := KIT.emissive(cyan, 0.6)
	var segments := BULKHEAD_SEGMENTS
	var apothem := BULKHEAD_RADIUS
	var length := 2.0 * apothem * tan(PI / segments)
	var hub := TABLE_CENTER + Vector3(0, 0, -0.2)
	# only the far half of the ring: the camera stands on the open near side
	for i in segments / 2 + 1:
		var a := PI + TAU * float(i) / segments
		var out := Vector3(cos(a), 0, sin(a))
		var station := Node3D.new()
		station.position = hub + out * apothem
		_set.add_child(station)
		# local -z faces the table
		station.look_at(hub, Vector3.UP)
		# the bulkhead itself: a MegaKit wall panel (CC0), the box only if the model is missing
		var panel := DRESSING._model("WallAstra_Straight")
		if panel != null:
			panel.rotation.y = PI * 0.5
			panel.scale = Vector3(0.35, 2.6 / 3.0, (length + 0.02) / 4.0)
			panel.position = Vector3(0, 0, 0.2)
			station.add_child(panel)
		else:
			_station_part(station, KIT.box(Vector3(length + 0.02, 2.6, 0.14)), wall_mat, Vector3(0, 1.3, 0.07))
		_station_part(station, KIT.box(Vector3(length, 0.02, 0.02)), line, Vector3(0, 1.62, -0.01), false)
		_station_part(station, KIT.box(Vector3(0.02, 2.6, 0.02)), seam, Vector3(length * 0.5, 1.3, -0.01), false)
		# a recessed wall screen above the desk
		_station_part(station, KIT.box(Vector3(length * 0.62, 0.34, 0.02)), wall_screen, Vector3(0, 1.3, -0.01), false)
		# the sloped desk: body, lit screen on its top, and a lit front lip
		var desk := Node3D.new()
		desk.position = Vector3(0, 0.86, -0.3)
		desk.rotation.x = deg_to_rad(-22)
		station.add_child(desk)
		_station_part(desk, KIT.box(Vector3(length * 0.84, 0.07, 0.5)), desk_mat, Vector3.ZERO)
		_station_part(desk, KIT.box(Vector3(length * 0.6, 0.004, 0.32)), screen, Vector3(0, 0.037, 0.0), false)
		_station_part(desk, KIT.box(Vector3(length * 0.84, 0.012, 0.012)), line, Vector3(0, 0.03, -0.25), false)
		_station_part(station, KIT.box(Vector3(length * 0.7, 0.84, 0.3)), wall_mat, Vector3(0, 0.42, -0.2))
		# the stations behind the table throw a little cyan on the deck in front of them
		if sin(a) < -0.2:
			var spill := OmniLight3D.new()
			spill.light_color = cyan
			spill.light_energy = 0.7 * screen_energy
			spill.light_specular = 0.4
			spill.omni_range = 2.0
			spill.omni_attenuation = 1.6
			spill.position = station.position - out * 0.8 + Vector3(0, 1.1, 0)
			_set.add_child(spill)
			_station_lights.append(spill)


func _station_part(parent: Node3D, mesh: Mesh, mat: Material, at: Vector3, shadow := true) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


## Stage knobs from the theme's part_styles.Stage (deck, hull, key_color, key_energy,
## glow_energy, rim_color, screen_energy), else the built-in look.
func _knob(key: String, fallback: Variant) -> Variant:
	if theme != null and theme.has_method("style"): return theme.call("style", "Stage", key, fallback)
	return fallback


func _lights(cyan: Color) -> void:
	var key := SpotLight3D.new()
	key.name = "ScifiKey"
	key.light_color = _knob("key_color", Color("d4e4ff"))
	key.light_energy = float(_knob("key_energy", 3.2)) * (0.72 if _compat() else 1.0)
	key.spot_range = 8.0
	key.spot_angle = 34.0
	key.spot_angle_attenuation = 1.4
	key.shadow_enabled = true
	key.shadow_blur = 1.2
	key.shadow_bias = 0.03
	key.position = Vector3(-1.4, 3.6, 1.9)
	_set.add_child(key)
	key.look_at_from_position(key.position, Vector3(0.1, TABLE_TOP, 0.3))
	var glow := OmniLight3D.new()
	glow.name = "ScifiTableGlow"
	glow.light_color = cyan
	glow.light_energy = float(_knob("glow_energy", 0.9))
	glow.light_specular = 0.0
	glow.omni_range = 2.6
	glow.omni_attenuation = 1.2
	glow.position = TABLE_CENTER + Vector3(0, TABLE_TOP + 0.05, 0)
	_set.add_child(glow)
	var rim := SpotLight3D.new()
	rim.name = "ScifiRim"
	rim.light_color = _knob("rim_color", Color("7fdcff"))
	rim.light_energy = 2.2
	rim.spot_range = 8.0
	rim.spot_angle = 40.0
	rim.position = Vector3(1.8, 2.6, -2.4)
	_set.add_child(rim)
	rim.look_at_from_position(rim.position, Vector3(0, TABLE_TOP + 0.3, 0.4))
	# a cool overhead fill so the table's body and the deck round it read, not just the glass
	var fill := OmniLight3D.new()
	fill.name = "ScifiOverhead"
	fill.light_color = Color(0.7, 0.82, 1.0)
	fill.light_energy = 1.4
	fill.light_specular = 0.2
	fill.omni_range = 5.5
	fill.omni_attenuation = 1.1
	fill.position = TABLE_CENTER + Vector3(0, 3.2, -0.6)
	_set.add_child(fill)


# ------------------------------------------------------------------ anchors + camera

func _view() -> Node:
	for child in host.get_children():
		if child is OpenUIWorldView: return child
	return null


func _move_anchors() -> void:
	var view := _view()
	if view == null: return
	var anchors: Dictionary = view.get("_anchors")
	if not anchors.has("counter"):
		# a shop needs a counter; on the table it is the middle of the glass
		var counter := Marker3D.new()
		counter.name = "ScifiCounterAnchor"
		add_child(counter)
		view.call("register_anchor", "counter", counter)
	var last: Node3D
	var last_name := ""
	for anchor_name in ANCHORS:
		var marker := anchors.get(anchor_name) as Node3D
		if marker == null or not is_instance_valid(marker): continue
		_anchor_saved[anchor_name] = marker.global_transform
		var spec: Array = ANCHORS[anchor_name]
		marker.global_transform = Transform3D(Basis().scaled(Vector3.ONE * float(spec[1])), spec[0])
		last = marker
		last_name = anchor_name
	if last != null: view.call("register_anchor", last_name, last)


## Place the parts on the moved anchors right away (this runs inside theme_changed). An animated
## switch keeps each part at its old size until its own turn, then lands it at the new one.
func _reposition_after_switch() -> void:
	var view := _view()
	if is_instance_valid(view) and view.has_method("_reposition_anchors"): view.call("_reposition_anchors")


func _restore_anchors() -> void:
	var view := _view()
	if view == null: return
	var anchors: Dictionary = view.get("_anchors")
	var last: Node3D
	var last_name := ""
	for anchor_name in _anchor_saved:
		var marker := anchors.get(anchor_name) as Node3D
		if marker == null or not is_instance_valid(marker): continue
		marker.global_transform = _anchor_saved[anchor_name]
		last = marker
		last_name = anchor_name
	_anchor_saved.clear()
	if last != null: view.call("register_anchor", last_name, last)


func _camera() -> Camera3D:
	var camera: Variant = host.get("camera")
	if camera is Camera3D: return camera
	return get_viewport().get_camera_3d() if is_inside_tree() else null


func _set_environment() -> void:
	var camera := _camera()
	if camera == null: return
	_camera_env = camera.environment
	if _env == null:
		var source: Variant = theme.get("environment")
		_env = (source as Environment).duplicate() if source is Environment else Environment.new()
	camera.environment = _env


# ------------------------------------------------------------------ 2D chrome

func _layers() -> Array[Node]:
	var out: Array[Node] = []
	for child in host.get_children():
		if child is CanvasLayer: out.append(child)
	return out


func _restyle_chrome() -> void:
	for layer in _layers():
		_restyle(layer)
		_stack_strips(layer)


## Readouts are taller than bare lettering: the top-left stack (title, HP, credits) is re-spaced
## so no strip overlaps the one above it.
func _stack_strips(layer: Node) -> void:
	var stack: Array[Label] = []
	for child in layer.get_children():
		if child is Label and (child as Label).visible and (child as Label).position.x < 200.0 and (child as Label).position.y < 240.0:
			stack.append(child as Label)
	if stack.size() < 2: return
	stack.sort_custom(func(a: Label, b: Label) -> bool: return a.position.y < b.position.y)
	for i in range(1, stack.size()):
		var above := stack[i - 1]
		var floor_y := above.position.y + above.get_combined_minimum_size().y + 4.0
		if stack[i].position.y < floor_y:
			_set_prop(stack[i], "position", Vector2(stack[i].position.x, floor_y))


func _restyle(node: Node) -> void:
	# The theme picker and the part inspector style themselves from the theme resource; the
	# stream x-ray is a dark code view with its own syntax colours and stays as it is.
	if node is OpenUIPartInspector:
		# the inspector's pane ends above the bottom-right mode badge instead of running under it
		var pane := node.get_node_or_null("PartInspector") as Control
		if pane != null and pane.offset_bottom > -INSPECTOR_FOOT: _set_prop(pane, "offset_bottom", -INSPECTOR_FOOT)
		return
	if node.name == "OpenUIWorldThemePicker" or node is OpenUIXRay: return
	if node.get_meta("openui_theme_skip", false): return
	if node is TextureRect and (node as TextureRect).texture is GradientTexture2D:
		_set_prop(node as Control, "self_modulate", Color(1, 1, 1, 0))
	elif node is Button:
		_style_button(node as Button)
	elif node is LineEdit:
		_style_line_edit(node as LineEdit)
	elif node is Label:
		_style_label(node as Label)
	elif node is HSlider:
		_style_slider(node as HSlider)
	elif node is PanelContainer or node is Panel:
		_set_override(node as Control, "stylebox", "panel", _frame(false, 12))
	for child in node.get_children(): _restyle(child)


## Lettering: narration in Chakra Petch, the HUD title in its bold capitals, readouts in the
## theme's UI face (JetBrains Mono).
func _style_label(label: Label) -> void:
	# a line we stepped down to fit keeps the face chosen for its natural size
	var size := int(_natural_sizes.get(label.get_instance_id(), label.get_theme_font_size("font_size")))
	var title := size >= 32 and label.get_parent() is CanvasLayer and label.position.y < 120.0
	var f: Font = KIT.font(theme, true) if title else (KIT.FONT_TEXT if size >= 28 else (KIT.font(theme, true) if size >= 20 else KIT.font(theme, false)))
	_set_override(label, "font", "font", f)
	if title:
		_set_prop(label, "uppercase", true)
		_set_override(label, "font_size", "font_size", 24)
	_set_override(label, "color", "font_color", KIT.ice(theme))
	_set_override(label, "color", "font_shadow_color", Color(0.0, 0.02, 0.05, 0.85))
	var over_scene := label.get_parent() is CanvasLayer or label.get_parent().get_class() == "Control"
	if over_scene and label.text.strip_edges().length() > 1:
		var speaker := size <= 22 and label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER
		if speaker:
			_set_override(label, "color", "font_color", KIT.cyan(theme))
			_set_override(label, "font", "font", KIT.font(theme, false))
		else:
			_set_override(label, "stylebox", "normal", _strip(size))
			if label.autowrap_mode != TextServer.AUTOWRAP_OFF and label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
				_fit_one_line(label)


## A spoken line stays on one line: when the readout narrows (the part inspector opens beside
## it) the lettering steps down a few sizes instead of wrapping.
func _fit_one_line(label: Label) -> void:
	var id := label.get_instance_id()
	if not _natural_sizes.has(id): _natural_sizes[id] = label.get_theme_font_size("font_size")
	var natural := int(_natural_sizes[id])
	var box := label.get_theme_stylebox("normal")
	var room := label.size.x - (box.get_margin(SIDE_LEFT) + box.get_margin(SIDE_RIGHT) if box != null else 0.0) - 8.0
	var font := label.get_theme_font("font")
	var fit := natural
	while fit > 18 and font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fit).x > room: fit -= 1
	if label.get_theme_font_size("font_size") != fit: _set_override(label, "font_size", "font_size", fit)


func _style_button(button: Button) -> void:
	_set_override(button, "font", "font", KIT.font(theme, false))
	_set_override(button, "color", "font_color", KIT.ice(theme))
	_set_override(button, "color", "font_hover_color", KIT.VOID)
	_set_override(button, "color", "font_pressed_color", KIT.VOID)
	_set_override(button, "stylebox", "normal", _button_box(false))
	_set_override(button, "stylebox", "hover", _button_box(true))
	_set_override(button, "stylebox", "pressed", _button_box(true))
	_set_override(button, "stylebox", "focus", StyleBoxEmpty.new())


func _button_box(hot: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = KIT.cyan(theme) if hot else Color(0.02, 0.05, 0.1, 0.7)
	box.border_color = KIT.cyan(theme)
	box.set_border_width_all(1)
	box.set_content_margin_all(6)
	box.content_margin_left = 12
	box.content_margin_right = 12
	return box


func _style_slider(slider: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = KIT.color(theme, "outline", KIT.STEEL)
	track.content_margin_top = 2
	track.content_margin_bottom = 2
	var filled := StyleBoxFlat.new()
	filled.bg_color = KIT.cyan(theme)
	filled.content_margin_top = 2
	filled.content_margin_bottom = 2
	_set_override(slider, "stylebox", "slider", track)
	_set_override(slider, "stylebox", "grabber_area", filled)
	_set_override(slider, "stylebox", "grabber_area_highlight", filled)
	_set_override(slider, "icon", "grabber", _grabber(false))
	_set_override(slider, "icon", "grabber_highlight", _grabber(true))


static var _grabbers: Dictionary = {}


## A small lit diamond, white when held.
func _grabber(hot: bool) -> Texture2D:
	if _grabbers.has(hot): return _grabbers[hot]
	var size := 16
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var fill := KIT.ice(theme) if hot else KIT.cyan(theme)
	for y in size:
		for x in size:
			var d := absf(x + 0.5 - size * 0.5) + absf(y + 0.5 - size * 0.5)
			if d <= size * 0.5 - 1.0: image.set_pixel(x, y, fill if d <= size * 0.5 - 3.0 or hot else KIT.VOID)
	var texture := ImageTexture.create_from_image(image)
	_grabbers[hot] = texture
	return texture


func _style_line_edit(edit: LineEdit) -> void:
	_set_override(edit, "font", "font", KIT.font(theme, false))
	_set_override(edit, "color", "font_color", KIT.ice(theme))
	_set_override(edit, "color", "font_placeholder_color", KIT.color(theme, "muted", KIT.MUTED))
	_set_override(edit, "color", "caret_color", KIT.cyan(theme))
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.01, 0.03, 0.07, 0.85)
	box.border_color = KIT.cyan(theme)
	box.border_width_bottom = 1
	box.set_content_margin_all(6)
	_set_override(edit, "stylebox", "normal", box)
	_set_override(edit, "stylebox", "focus", box)


func _frame(hot: bool, margin: int) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = KIT.tex("frame_9_hot" if hot else "frame_9")
	box.texture_margin_left = 16
	box.texture_margin_right = 16
	box.texture_margin_top = 16
	box.texture_margin_bottom = 16
	box.set_content_margin_all(margin)
	box.content_margin_left = margin + 2
	box.content_margin_right = margin + 2
	return box


func _strip(size: int) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = KIT.tex("strip_9")
	box.texture_margin_left = 4
	box.texture_margin_right = 4
	box.texture_margin_top = 4
	box.texture_margin_bottom = 4
	box.content_margin_left = 14
	box.content_margin_right = 12
	box.content_margin_top = 5 if size >= 30 else 2
	box.content_margin_bottom = 5 if size >= 30 else 2
	return box


func _set_override(control: Control, kind: String, item: String, value: Variant) -> void:
	var id := control.get_instance_id()
	if not _overrides.has(id):
		_overrides[id] = {}
		_controls[id] = weakref(control)
	var saved: Dictionary = _overrides[id]
	var key := kind + ":" + item
	if not saved.has(key):
		match kind:
			"font": saved[key] = [control.has_theme_font_override(item), control.get_theme_font(item) if control.has_theme_font_override(item) else null]
			"color": saved[key] = [control.has_theme_color_override(item), control.get_theme_color(item) if control.has_theme_color_override(item) else null]
			"stylebox": saved[key] = [control.has_theme_stylebox_override(item), control.get_theme_stylebox(item) if control.has_theme_stylebox_override(item) else null]
			"icon": saved[key] = [control.has_theme_icon_override(item), control.get_theme_icon(item) if control.has_theme_icon_override(item) else null]
			"font_size": saved[key] = [control.has_theme_font_size_override(item), control.get_theme_font_size(item) if control.has_theme_font_size_override(item) else 0]
	elif kind == "stylebox" or kind == "icon":
		return  # already styled; keep the same box so layouts don't jitter
	match kind:
		"font": control.add_theme_font_override(item, value)
		"color": control.add_theme_color_override(item, value)
		"stylebox": control.add_theme_stylebox_override(item, value)
		"icon": control.add_theme_icon_override(item, value)
		"font_size": control.add_theme_font_size_override(item, value)


func _set_prop(control: Control, prop: String, value: Variant) -> void:
	var id := control.get_instance_id()
	if not _overrides.has(id):
		_overrides[id] = {}
		_controls[id] = weakref(control)
	var saved: Dictionary = _overrides[id]
	if not saved.has("prop:" + prop): saved["prop:" + prop] = [true, control.get(prop)]
	control.set(prop, value)


func _restore_chrome() -> void:
	for id in _overrides:
		var control := (_controls[id] as WeakRef).get_ref() as Control
		if control == null: continue
		var saved: Dictionary = _overrides[id]
		for key in saved:
			var parts := (key as String).split(":")
			var kind := parts[0]
			var item := parts[1]
			var had: bool = saved[key][0]
			var value: Variant = saved[key][1]
			match kind:
				"prop": control.set(item, value)
				"font":
					if had: control.add_theme_font_override(item, value)
					else: control.remove_theme_font_override(item)
				"color":
					if had: control.add_theme_color_override(item, value)
					else: control.remove_theme_color_override(item)
				"stylebox":
					if had: control.add_theme_stylebox_override(item, value)
					else: control.remove_theme_stylebox_override(item)
				"icon":
					if had: control.add_theme_icon_override(item, value)
					else: control.remove_theme_icon_override(item)
				"font_size":
					if had: control.add_theme_font_size_override(item, value)
					else: control.remove_theme_font_size_override(item)
	_overrides.clear()
	_controls.clear()
	_natural_sizes.clear()

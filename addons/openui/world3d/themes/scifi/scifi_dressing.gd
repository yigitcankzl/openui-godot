extends RefCounted

## Set dressing for the sci-fi stage (ScifiStage builds the deck, the holo-table, its console
## and the ring of crew stations, then calls build()): what makes the black around the table
## read as a command deck.
##   - a console bezel round the glass: a raised chamfered rim with panel seams, lit segments,
##     corner caps and a line of readouts along the far side
##   - two holo emitters beside the far corners projecting slowly turning holograms (a planet
##     with a ring, a station), and two data panels hovering high behind the table
##   - a slow radar sweep across the glass
##   - a cargo bay to either side: crates, shelving, lockers, barrels, a terminal and pipe
##     columns (CC0 models), lit by cool work lamps
## The table's glass, the space straight behind the action and the HUD corners stay clear.
## Holograms use the theme's own holo/beam/panel shaders (they already branch for
## Compatibility); everything else is StandardMaterial3D.

const KIT := preload("res://addons/openui/world3d/themes/scifi/scifi_kit.gd")
const READOUT_GROUP := "scifi_rim_readout"


## center: table centre on the deck; top: glass height; glass / body: the lit area and the
## slab around it (both chamfered rectangles).
static func build(set: Node3D, theme: Resource, center: Vector3, top: float, glass: Vector2, body: Vector2, glass_mat: ShaderMaterial) -> void:
	# a slow radar sweep across the projection glass
	if glass_mat != null: glass_mat.set_shader_parameter("sweep", 0.2)
	_bezel(set, theme, center, top, glass, body)
	_emitters(set, theme, center, top, body)
	_panels(set, theme, center, top, body)
	_bay(set, theme, center)


# ------------------------------------------------------------------ bezel

static func _chamfer(size: Vector2, c: float) -> PackedVector2Array:
	var h := size * 0.5
	return PackedVector2Array([
		Vector2(-h.x + c, -h.y), Vector2(h.x - c, -h.y), Vector2(h.x, -h.y + c), Vector2(h.x, h.y - c),
		Vector2(h.x - c, h.y), Vector2(-h.x + c, h.y), Vector2(-h.x, h.y - c), Vector2(-h.x, -h.y + c),
	])


## A flat chamfered ring between two outlines, with an outer and an inner wall.
static func _ring_mesh(inner: PackedVector2Array, outer: PackedVector2Array, height: float) -> ArrayMesh:
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var n := inner.size()
	for i in n:
		var a := inner[i]
		var b := inner[(i + 1) % n]
		var oa := outer[i]
		var ob := outer[(i + 1) % n]
		# top (clockwise seen from above faces up)
		positions.append_array([Vector3(a.x, height, a.y), Vector3(oa.x, height, oa.y), Vector3(ob.x, height, ob.y)])
		positions.append_array([Vector3(a.x, height, a.y), Vector3(ob.x, height, ob.y), Vector3(b.x, height, b.y)])
		for k in 6: normals.append(Vector3.UP)
		# outer wall faces out, inner wall faces the glass
		var out_n := Vector3(ob.y - oa.y, 0, -(ob.x - oa.x)).normalized() * -1.0
		positions.append_array([Vector3(oa.x, 0, oa.y), Vector3(oa.x, height, oa.y), Vector3(ob.x, height, ob.y)])
		positions.append_array([Vector3(oa.x, 0, oa.y), Vector3(ob.x, height, ob.y), Vector3(ob.x, 0, ob.y)])
		for k in 6: normals.append(out_n)
		positions.append_array([Vector3(a.x, 0, a.y), Vector3(b.x, height, b.y), Vector3(a.x, height, a.y)])
		positions.append_array([Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y), Vector3(b.x, height, b.y)])
		for k in 6: normals.append(-out_n)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = positions
	arr[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


static func _bezel(set: Node3D, theme: Resource, c: Vector3, top: float, glass: Vector2, body: Vector2) -> void:
	var cyan := KIT.cyan(theme)
	var amber := KIT.amber(theme)
	var steel := KIT.color(theme, "outline", KIT.STEEL)
	var rim := Node3D.new()
	rim.name = "ConsoleBezel"
	rim.position = Vector3(c.x, top - 0.004, c.z)
	set.add_child(rim)
	var inner := _chamfer(glass + Vector2(0.05, 0.05), 0.3)
	var outer := _chamfer(body + Vector2(0.02, 0.02), 0.345)
	var plate := MeshInstance3D.new()
	plate.name = "Rim"
	plate.mesh = _ring_mesh(inner, outer, 0.026)
	plate.material_override = KIT.solid(steel.darkened(0.25), 0.38, 0.6)
	rim.add_child(plate)
	# a thin lit line just inside the rim's outer edge
	var trim := MeshInstance3D.new()
	trim.name = "RimLight"
	trim.mesh = _ring_mesh(_chamfer(body - Vector2(0.03, 0.03), 0.33), _chamfer(body - Vector2(0.018, 0.018), 0.335), 0.0275)
	trim.material_override = KIT.emissive(cyan, 1.2)
	trim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rim.add_child(trim)
	# panel seams across the long sides, and a lit segment between every other pair
	var seam := KIT.solid(steel.darkened(0.7), 0.6, 0.2)
	var lit := KIT.emissive(cyan, 0.9)
	var band := (body.y - glass.y) * 0.5
	for side in [-1.0, 1.0]:
		var z: float = side * (glass.y * 0.5 + 0.025 + band * 0.5)
		for i in 9:
			var x := -0.96 + i * 0.24
			_part(rim, KIT.box(Vector3(0.006, 0.003, band * 0.8)), seam, Vector3(x, 0.027, z))
			if i % 2 == 0 and i < 8:
				_part(rim, KIT.box(Vector3(0.1, 0.002, 0.008)), lit, Vector3(x + 0.12, 0.0275, z + side * band * 0.22))
	# corner caps: a raised block on each chamfer with a status lens (amber on the near left)
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]
	for k in corners.size():
		var d: Vector2 = corners[k]
		var at := Vector3(d.x * (body.x * 0.5 - 0.13), 0.026, d.y * (body.y * 0.5 - 0.13))
		var cap := _part(rim, KIT.box(Vector3(0.12, 0.018, 0.05)), KIT.solid(steel.darkened(0.45), 0.4, 0.55), at + Vector3(0, 0.009, 0))
		cap.rotation.y = -d.x * d.y * PI * 0.25
		cap.name = "CornerCap"
		var lens := _part(rim, KIT.cyl(0.012, 0.012, 0.006, 8), KIT.emissive(amber if k == 2 else cyan, 1.6), at + Vector3(0, 0.021, 0))
		lens.name = "StatusLens"
	# a strip of readouts along the far side of the rim, under the action
	var readout := Node3D.new()
	readout.name = "FarReadouts"
	readout.position = Vector3(0, 0.0278, -(glass.y * 0.5 + 0.025 + band * 0.5))
	rim.add_child(readout)
	var screen := StandardMaterial3D.new()
	screen.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	screen.albedo_texture = KIT.tex("screen")
	screen.albedo_color = Color(cyan.r, cyan.g, cyan.b) * 0.6
	for x in [-0.72, 0.72]:
		var pane := _part(readout, KIT.box(Vector3(0.36, 0.001, 0.05)), screen, Vector3(x, 0, 0))
		pane.name = "ReadoutScreen"
	var words := ["HOLO-TABLE 07", "SECTOR LINK · NOMINAL"]
	for i in words.size():
		var label := KIT.label(str(words[i]), 22, 0.0011, KIT.FONT_MONO, Color(KIT.ice(theme), 0.75))
		label.name = "ReadoutText"
		label.rotation.x = -PI * 0.5
		label.position = Vector3(-0.22 + i * 0.46, 0.001, 0)
		readout.add_child(label)


# ------------------------------------------------------------------ holograms

## Emitter columns standing on the deck beside the table's far corners. Each projects a small
## hologram that turns slowly: a ringed planet on the left, a station on the right.
static func _emitters(set: Node3D, theme: Resource, c: Vector3, top: float, body: Vector2) -> void:
	var cyan := KIT.cyan(theme)
	var steel := KIT.color(theme, "outline", KIT.STEEL)
	var hull := KIT.solid(steel.darkened(0.35), 0.4, 0.55)
	for side in [-1.0, 1.0]:
		var emitter := Node3D.new()
		emitter.name = "HoloEmitterLeft" if side < 0.0 else "HoloEmitterRight"
		emitter.position = Vector3(c.x + side * (body.x * 0.5 + 0.3), 0, c.z - body.y * 0.5 + 0.05)
		set.add_child(emitter)
		_part(emitter, KIT.cyl(0.1, 0.13, 0.06, 6), hull, Vector3(0, 0.03, 0))
		_part(emitter, KIT.cyl(0.055, 0.075, top + 0.1, 6), hull, Vector3(0, (top + 0.1) * 0.5, 0))
		_part(emitter, KIT.cyl(0.085, 0.07, 0.03, 6), hull, Vector3(0, top + 0.115, 0))
		var lens := _part(emitter, KIT.cyl(0.06, 0.06, 0.006, 12), KIT.emissive(cyan, 1.2), Vector3(0, top + 0.133, 0))
		lens.name = "Lens"
		_part(emitter, KIT.box(Vector3(0.012, top - 0.1, 0.004)), KIT.emissive(cyan, 0.9), Vector3(0, top * 0.5, 0.07))
		var cone := _part(emitter, KIT.cyl(0.13, 0.05, 0.36, 16), KIT.beam(cyan, 0.3), Vector3(0, top + 0.31, 0), false)
		cone.name = "Beam"
		(cone.material_override as ShaderMaterial).set_shader_parameter("height", 0.36)
		var holo := Node3D.new()
		holo.name = "Hologram"
		holo.position = Vector3(0, top + 0.43, 0)
		emitter.add_child(holo)
		var mat := KIT.holo(cyan, 1.0)
		if side < 0.0:
			_part(holo, KIT.ball(0.085, 10, 6), mat, Vector3.ZERO, false).name = "Planet"
			var ring := _part(holo, KIT.ring(0.12, 0.15, 24, 4), mat, Vector3.ZERO, false)
			ring.name = "PlanetRing"
			ring.rotation = Vector3(0.45, 0, 0.2)
			_part(holo, KIT.ball(0.022, 6, 3), mat, Vector3(0.2, 0.05, 0), false).name = "Moon"
		else:
			_part(holo, KIT.cyl(0.02, 0.02, 0.24, 6), mat, Vector3.ZERO, false).name = "Spindle"
			var wheel := _part(holo, KIT.ring(0.1, 0.13, 16, 4), mat, Vector3.ZERO, false)
			wheel.name = "Wheel"
			for k in 3:
				var spoke := _part(holo, KIT.box(Vector3(0.2, 0.008, 0.008)), mat, Vector3.ZERO, false)
				spoke.name = "Spoke"
				spoke.rotation.y = k * PI / 3.0
			_part(holo, KIT.box(Vector3(0.05, 0.05, 0.05)), mat, Vector3(0, 0.1, 0), false).name = "Dock"
		holo.rotation.y = side * 0.6
		if set.is_inside_tree():
			var spin := holo.create_tween().set_loops()
			spin.tween_property(holo, "rotation:y", holo.rotation.y + side * TAU, 14.0).from(holo.rotation.y)


## Two angled holo readouts stand on the outer far corners of the rim, facing the crew: a nav
## board and a threat board. They frame the space behind the action instead of filling it; the
## program comes first, so ScifiStage scans a readout off while scenery stands in front of it.
static func _panels(set: Node3D, theme: Resource, c: Vector3, top: float, body: Vector2) -> void:
	var cyan := KIT.cyan(theme)
	var amber := KIT.amber(theme)
	var far := c.z - body.y * 0.5 + 0.1
	var specs := [
		[Vector3(c.x - body.x * 0.5 + 0.08, top + 0.03, far - 0.04), 0.62, "NAV // SECTOR 7", ["ROUTE    04 NODES", "DRIFT    0.02 AU", "BEACON   ACTIVE"], cyan],
		[Vector3(c.x + body.x * 0.5 - 0.08, top + 0.03, far - 0.04), -0.62, "THREAT BOARD", ["CONTACTS  02", "SHIELD    98%", "HULL      NOMINAL"], amber],
	]
	for spec in specs:
		var size := Vector2(0.44, 0.26)
		var stand := Node3D.new()
		stand.name = "RimReadout"
		stand.position = spec[0]
		stand.rotation.y = float(spec[1])
		set.add_child(stand)
		# the stage folds a readout away while program scenery stands in front of it
		stand.add_to_group(READOUT_GROUP)
		_part(stand, KIT.box(Vector3(0.12, 0.012, 0.06)), KIT.solid(KIT.color(theme, "outline", KIT.STEEL).darkened(0.4), 0.4, 0.55), Vector3(0, 0.006, 0))
		_part(stand, KIT.box(Vector3(0.1, 0.004, 0.012)), KIT.emissive(spec[4], 1.4), Vector3(0, 0.014, 0.024), false)
		var panel := Node3D.new()
		panel.name = "DataPanel"
		panel.position = Vector3(0, 0.03 + size.y * 0.5, 0)
		panel.rotation.x = -0.32
		stand.add_child(panel)
		var tint: Color = spec[4]
		var face := KIT.quad(size, KIT.panel(size, tint, {"header": 0.07, "glow": 1.3, "fill": Color(0.02, 0.05, 0.1, 0.55)}))
		face.name = "Pane"
		face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		panel.add_child(face)
		var title := KIT.label(str(spec[2]), 30, 0.0009, KIT.FONT_DISPLAY, KIT.ice(theme))
		title.name = "PanelTitle"
		title.position = Vector3(-size.x * 0.5 + 0.025, size.y * 0.5 - 0.025, 0.002)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		panel.add_child(title)
		var lines: Array = spec[3]
		for i in lines.size():
			var row := KIT.label(str(lines[i]), 22, 0.0009, KIT.FONT_MONO, Color(tint, 0.85))
			row.name = "PanelRow"
			row.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			row.position = Vector3(-size.x * 0.5 + 0.025, size.y * 0.5 - 0.075 - i * 0.04, 0.002)
			panel.add_child(row)
		# a small bar graph in the lower right corner
		for k in 6:
			var h := 0.015 + 0.045 * absf(sin(k * 1.7 + float(spec[1]) * 3.0))
			var bar := _part(panel, KIT.box(Vector3(0.016, h, 0.002)), KIT.emissive(tint, 1.4), Vector3(size.x * 0.5 - 0.14 + k * 0.022, -size.y * 0.5 + 0.03 + h * 0.5, 0.003), false)
			bar.name = "Bar"
		if set.is_inside_tree():
			var bob := panel.create_tween().set_loops()
			var y := panel.position.y
			bob.tween_property(panel, "position:y", y + 0.012, 2.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			bob.tween_property(panel, "position:y", y, 2.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


# ------------------------------------------------------------------ the bay behind

## The deck to either side of the table is a working bay: cargo, shelving, lockers, barrels,
## a terminal and pipe columns (Quaternius Sci-Fi Essentials and Modular Sci-Fi MegaKit, CC0),
## textured and lit by a few cool lamps so the background reads as a real room. They keep to
## the sides so the space straight behind the action stays open.
const BAY := [
	# [model, position from the table centre, yaw degrees, scale]
	["Prop_Shelves_WideTall", Vector3(-3.25, 0, -2.0), 70.0, 0.62],
	["Prop_Crate_Large", Vector3(-2.55, 0, -3.0), 15.0, 0.42],
	["Prop_Locker", Vector3(-3.45, 0, -0.75), 85.0, 0.66],
	["Prop_Barrel_Large", Vector3(-2.35, 0, -1.65), 0.0, 0.7],
	["Prop_Barrel_Large", Vector3(-2.05, 0, -1.95), 40.0, 0.7],
	["Column_Pipes", Vector3(-1.75, 0, -3.65), 0.0, 0.55],
	["Prop_Crate_Large", Vector3(2.5, 0, -2.9), -15.0, 0.42],
	["Prop_Computer", Vector3(2.3, 0, -1.6), -60.0, 0.75],
	["Prop_Barrel1", Vector3(2.85, 0, -1.25), 0.0, 0.62],
	["Prop_Shelves_WideTall", Vector3(3.3, 0, -0.6), -90.0, 0.62],
	["Column_Pipes", Vector3(1.75, 0, -3.65), 0.0, 0.55],
]
const MODELS_DIR := "res://addons/openui/world3d/themes/scifi/models/"


static func _bay(set: Node3D, theme: Resource, c: Vector3) -> void:
	var bay := Node3D.new()
	bay.name = "CargoBay"
	set.add_child(bay)
	for spec in BAY:
		var node := _model(str(spec[0]))
		if node == null: continue
		node.position = Vector3(0, 0, c.z) + (spec[1] as Vector3)
		node.rotation.y = deg_to_rad(float(spec[2]))
		node.scale = Vector3.ONE * float(spec[3])
		bay.add_child(node)
	# cool work lamps over each side, and a little cyan from the table on the nearest pieces
	for x in [-2.7, 2.7]:
		var lamp := OmniLight3D.new()
		lamp.name = "BayLamp"
		lamp.light_color = Color(0.78, 0.88, 1.0)
		lamp.light_energy = 2.2
		lamp.light_specular = 0.5
		lamp.omni_range = 3.4
		lamp.omni_attenuation = 1.3
		lamp.position = Vector3(x, 2.3, c.z - 1.9)
		bay.add_child(lamp)
		var spill := OmniLight3D.new()
		spill.name = "DeckSpill"
		spill.light_color = KIT.cyan(theme)
		spill.light_energy = 1.2
		spill.light_specular = 0.3
		spill.omni_range = 2.4
		spill.position = Vector3(x * 0.8, 1.0, c.z - 0.9)
		bay.add_child(spill)


## One bay model, shadows off (the key light only reaches the table).
static func _model(name: String) -> Node3D:
	var path := MODELS_DIR + name + ".gltf"
	if not ResourceLoader.exists(path): return null
	var node := (load(path) as PackedScene).instantiate() as Node3D
	node.name = name.to_pascal_case()
	for mesh in node.find_children("*", "GeometryInstance3D", true, false):
		(mesh as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static func _part(parent: Node3D, mesh: Mesh, mat: Material, at: Vector3, shadow := true) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

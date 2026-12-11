extends Node3D

## Stage dressing for hosts that opt in (the adventure does). The dungeon keeps the host's own
## table and room; this turns them into a game master's corner of a tavern: a book stack and
## scrolls at the GM's end of the table, a dice tower and a dice bag at the other, candles,
## a hanging lantern, a rug, and shelves, barrels and a banner against the back wall, where
## the depth of field keeps them soft. The middle of the table and the floor straight behind
## it stay clear: that is where the action and the program's own scenery stand.
## undress() takes every piece and light off again, so a live theme switch is lossless.
## Everything is StandardMaterial3D and unshadowed omni lights, so it looks the same under
## the Compatibility renderer (the web build).

const DIR := "res://addons/openui/world3d/themes/dungeon/props/dressing/"
const KAYKIT := "res://addons/openui/world3d/assets/kaykit_dungeon/"
const ITEMS := "res://addons/openui/world3d/assets/kaykit_adventurers/items/"
const PROPS := "res://addons/openui/world3d/themes/dungeon/props/"
const MAP_ART := "res://addons/openui/world3d/themes/paper/cutouts/map_sheet.png"
## The host table (examples/adventure): top, rail top, centre z and half extents.
const TOP := 0.62
const RAIL := 0.675
const TABLE_Z := 0.5
const HALF := Vector2(1.65, 0.75)
const WALL_Z := -2.45
## The host's play mat: its size and the height of its top face (anchors stand on it).
const MAT := Vector2(3.12, 1.32)
const MAT_TOP := 0.64
## Battle-mat grid pitch in metres (AdventureStage MAT_SHADER `grid`), centred on the mat.
const GRID := 0.16

var host: Node
var theme: Resource
var dressed := false
var _set := Node3D.new()
var _flames: Array[OmniLight3D] = []
var _flame_base: Array[float] = []
var _time := 0.0
var _materials: Dictionary = {}


func dress(next_host: Node, next_theme: Resource) -> void:
	host = next_host
	theme = next_theme
	if dressed: return
	dressed = true
	if _set.get_parent() == null:
		_set.name = "DungeonSet"
		add_child(_set)
	_build()
	set_process(true)


func undress() -> void:
	if not dressed: return
	dressed = false
	set_process(false)
	for child in _set.get_children(): child.queue_free()
	_flames.clear()
	_flame_base.clear()


func _process(delta: float) -> void:
	_time += delta
	for i in _flames.size():
		var t := _time * (7.0 + i * 1.3) + i * 2.1
		_flames[i].light_energy = _flame_base[i] * (0.9 + 0.07 * sin(t) + 0.05 * sin(t * 2.7 + 1.0))


# ------------------------------------------------------------------ the set

func _build() -> void:
	_rug()
	_mat_marks()
	_gm_end()
	_dice_end()
	_back_wall()
	_lights()


## A worn red rug under the table: the floor around the legs reads as a room, not a void.
func _rug() -> void:
	var rug := MeshInstance3D.new()
	rug.name = "Rug"
	var plane := PlaneMesh.new()
	plane.size = Vector2(4.4, 2.9)
	rug.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _rug_texture()
	mat.roughness = 0.95
	rug.material_override = mat
	rug.position = Vector3(0, 0.004, TABLE_Z - 0.1)
	_set.add_child(rug)


## The game master's end of the table (back left): a book stack with a candle on it, a
## half-unrolled map tucked under it, scrolls, a tankard and a few coins.
func _gm_end() -> void:
	var gm := _group("GameMasterCorner", Vector3(-1.38, RAIL, -0.2))
	_keep_clear(gm, Vector2(0.2, 0.18))
	_book(gm, Vector3(0.0, 0.0, 0.0), Vector3(0.3, 0.05, 0.22), Color("4a1c16"), 0.12)
	_book(gm, Vector3(0.01, 0.05, 0.0), Vector3(0.26, 0.045, 0.19), Color("1f2d26"), -0.1)
	_book(gm, Vector3(-0.01, 0.095, 0.01), Vector3(0.22, 0.035, 0.16), Color("2a2238"), 0.2)
	_model(gm, DIR + "candle_triple.gltf", Vector3(0.0, 0.13, 0.0), 0.6, 0.2)
	_flame(gm, Vector3(0.0, 0.33, 0.0), 0.55, 1.4)
	# rolled maps and scrolls along the GM's rail, one map showing its inked edge
	_scroll(_set, Vector3(-1.62, RAIL + 0.02, 0.2), 0.24, 1.45, Color("b8a27a"), Color("7b1f17"), true)
	_scroll(_set, Vector3(-1.6, RAIL + 0.055, 0.24), 0.18, 1.6, Color("a89068"), Color("1f3b5a"))
	_scroll(_set, Vector3(-1.61, RAIL + 0.02, 0.62), 0.22, 1.5, Color("cdb88e"), Color("4a3a1a"))
	_model(_set, PROPS + "coin_stack_small.gltf.glb", Vector3(-1.56, RAIL, 0.72), 0.4, 0.16)
	_model(_set, PROPS + "coin_stack_small.gltf.glb", Vector3(-1.6, RAIL, 0.8), 2.1, 0.16)


## The other end (back right): a wooden dice tower with its tray, a dice bag and spare dice.
func _dice_end() -> void:
	var tower := _group("DiceTower", Vector3(1.48, RAIL, -0.16))
	_keep_clear(tower, Vector2(0.16, 0.2))
	tower.rotation.y = -0.35
	var wood := _mat("tower_wood", Color("5a3a24"), 0.7)
	var dark := _mat("tower_dark", Color("2a1a10"), 0.8)
	var gilt := _mat("gilt", Color("b48f4e"), 0.38, 0.75)
	_box(tower, Vector3(0, 0.012, 0.08), Vector3(0.2, 0.024, 0.3), dark)
	for side in [-1.0, 1.0]:
		_box(tower, Vector3(side * 0.095, 0.035, 0.12), Vector3(0.012, 0.03, 0.22), wood)
	_box(tower, Vector3(0, 0.035, 0.225), Vector3(0.2, 0.03, 0.012), wood)
	# the tower: two side walls, a back, a front panel open at the bottom, a crenellated top
	for side in [-1.0, 1.0]:
		_box(tower, Vector3(side * 0.065, 0.2, -0.02), Vector3(0.014, 0.38, 0.12), wood)
	_box(tower, Vector3(0, 0.2, -0.075), Vector3(0.14, 0.38, 0.012), wood)
	_box(tower, Vector3(0, 0.25, 0.035), Vector3(0.12, 0.28, 0.012), wood)
	# the dark mouth the dice tumble out of, under the front panel
	_box(tower, Vector3(0, 0.06, -0.015), Vector3(0.116, 0.1, 0.1), _mat("tower_mouth", Color("0d0806"), 0.9))
	_box(tower, Vector3(0, 0.39, -0.02), Vector3(0.15, 0.012, 0.13), gilt)
	for x in [-0.055, 0.0, 0.055]:
		_box(tower, Vector3(x, 0.415, 0.035), Vector3(0.026, 0.04, 0.012), wood)
		_box(tower, Vector3(x, 0.415, -0.075), Vector3(0.026, 0.04, 0.012), wood)
	# a die that just came out of the tower, two more on the rail
	_d6(tower, Vector3(0.03, 0.04, 0.14), 0.028, Vector3(0, 0.4, 0))
	_d6(_set, Vector3(1.6, RAIL + 0.014, 0.3), 0.028, Vector3(0, 1.1, 0))
	_d6(_set, Vector3(1.57, RAIL + 0.014, 0.37), 0.028, Vector3(0, 0.3, PI * 0.5))
	_dice_bag(Vector3(1.6, RAIL, 0.6))
	_model(_set, DIR + "skull_candle.gltf", Vector3(1.62, RAIL, 0.02), -0.9, 0.15)
	_flame(_set, Vector3(1.62, RAIL + 0.24, 0.02), 0.45, 1.2)


## Back wall, kept dark and soft (depth of field in Forward+): candle shelves either side of
## the host's quest board, a bench of melted candles under it, wall shelves and a lantern on the
## left, a banner, a second torch and a barrel corner on the right.
func _back_wall() -> void:
	_model(_set, KAYKIT + "wall_shelves.gltf.glb", Vector3(-2.45, 0.0, WALL_Z + 0.13), 0.0, 0.5)
	_model(_set, DIR + "lantern_standing.gltf", Vector3(-2.35, 0.0, -1.7), 0.3, 0.5)
	_flame(_set, Vector3(-2.35, 0.33, -1.7), 0.45, 1.6)
	var bench := _model(_set, DIR + "bench.gltf", Vector3(0.0, 0.0, WALL_Z + 0.22), 0.0, 0.5)
	bench.name = "CandleBench"
	for spec in [[-0.38, "candle_melted", 0.22], [-0.3, "candle_thin", 0.2], [0.33, "candle_melted", 0.18], [0.41, "candle_thin", 0.24]]:
		_model(_set, DIR + str(spec[1]) + ".gltf", Vector3(float(spec[0]), 0.25, WALL_Z + 0.22), 0.0, float(spec[2]))
	_flame(_set, Vector3(-0.34, 0.5, WALL_Z + 0.35), 0.35, 1.2)
	_flame(_set, Vector3(0.37, 0.5, WALL_Z + 0.35), 0.35, 1.2)
	for x in [-1.55, 1.55]:
		_model(_set, DIR + "shelf_small_candles.gltf.glb", Vector3(x, 1.05, WALL_Z + 0.02), 0.0, 0.5)
		_flame(_set, Vector3(x, 1.36, WALL_Z + 0.25), 0.35, 1.2)
	_model(_set, DIR + "banner_patternA_red.gltf.glb", Vector3(2.25, 0.8, WALL_Z - 0.12), 0.0, 0.42)
	var torch := _model(_set, KAYKIT + "torch_mounted.gltf.glb", Vector3(1.2, 1.7, WALL_Z + 0.03), 0.0, 1.0)
	torch.name = "TorchRight"
	_flame(_set, Vector3(1.2, 2.05, WALL_Z + 0.4), 0.8, 3.0)
	_model(_set, KAYKIT + "stool.gltf.glb", Vector3(2.05, 0.0, 0.35), 0.8, 0.62)
	_model(_set, KAYKIT + "chest.gltf.glb", Vector3(-2.3, 0.0, -0.45), 1.3, 0.4)


## Wet-erase marker on the battle mat: the GM has drawn the dungeon the minis stand in (a hall,
## a vault, corridors, a stair, rubble and an X), in one dull red at half strength so every part
## on top still reads first.
func _mat_marks() -> void:
	var marks := MeshInstance3D.new()
	marks.name = "MatMarks"
	var plane := PlaneMesh.new()
	plane.size = MAT
	marks.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = _marks_texture()
	mat.roughness = 0.55
	marks.material_override = mat
	marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marks.position = Vector3(0, MAT_TOP + 0.0008, TABLE_Z)
	_set.add_child(marks)


func _lights() -> void:
	# a lantern hanging over the GM's end: warm light from above-left that the minis catch
	var lantern := _model(_set, DIR + "lantern_hanging.gltf", Vector3(-1.05, 2.15, 0.15), 0.4, 0.5)
	lantern.name = "HangingLantern"
	_flame(_set, Vector3(-1.05, 1.62, 0.15), 1.1, 3.2)
	# a soft warm fill from the player's side so faces and nameplates read
	var fill := OmniLight3D.new()
	fill.name = "PlayerSideFill"
	fill.light_color = Color("ffc890")
	fill.light_energy = 0.7
	fill.light_specular = 0.2
	fill.omni_range = 3.6
	fill.omni_attenuation = 1.4
	fill.position = Vector3(0.3, 1.7, 1.9)
	_set.add_child(fill)


# ------------------------------------------------------------------ pieces

## Program scenery (Prop parts) keeps off a dressed corner and the strip in front of it, so
## a tall miniature never stands in front of the dice tower or the candles (OpenUISceneryLayout).
func _keep_clear(node: Node3D, half: Vector2) -> void:
	node.add_to_group("openui_scenery_keepout")
	node.set_meta("openui_keepout", half)
	node.set_meta("openui_keepout_reach", 0.3)


func _group(group_name: String, at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = group_name
	node.position = at
	_set.add_child(node)
	return node


func _model(parent: Node3D, path: String, at: Vector3, yaw: float, scale_by: float) -> Node3D:
	var packed := load(path) as PackedScene
	var node: Node3D = packed.instantiate() as Node3D if packed != null else Node3D.new()
	node.name = path.get_file().get_basename().get_basename().to_pascal_case()
	node.position = at
	node.rotation.y = yaw
	node.scale = Vector3.ONE * scale_by
	parent.add_child(node)
	return node


## An unshadowed warm point light that flickers a little (candles, lantern, torch).
func _flame(parent: Node3D, at: Vector3, energy: float, reach: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.name = "Flame"
	light.light_color = Color("ffa04a")
	light.light_energy = energy
	light.light_specular = 0.3
	light.omni_range = reach
	light.omni_attenuation = 1.6
	light.position = at
	parent.add_child(light)
	_flames.append(light)
	_flame_base.append(energy)
	return light


func _mat(key: String, color: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	if _materials.has(key): return _materials[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = rough
	mat.metallic = metal
	_materials[key] = mat
	return mat


func _box(parent: Node3D, at: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = mat
	mesh.position = at
	parent.add_child(mesh)
	return mesh


## A leather-bound book lying flat: two boards and a spine around a slightly smaller page block,
## two gilt bands on the spine. size = (length, thickness, width).
func _book(parent: Node3D, at: Vector3, size: Vector3, leather: Color, yaw: float) -> Node3D:
	var book := Node3D.new()
	book.name = "Book"
	book.position = at + Vector3(0, size.y * 0.5, 0)
	book.rotation.y = yaw
	parent.add_child(book)
	var cover := _mat("leather_" + leather.to_html(), leather, 0.62)
	var pages := _mat("pages", Color("d9c9a3"), 0.9)
	var gilt := _mat("gilt", Color("b48f4e"), 0.38, 0.75)
	var board := 0.005
	_box(book, Vector3(0, -size.y * 0.5 + board * 0.5, 0), Vector3(size.x, board, size.z), cover)
	_box(book, Vector3(0, size.y * 0.5 - board * 0.5, 0), Vector3(size.x, board, size.z), cover)
	_box(book, Vector3(0, 0, -size.z * 0.5 + 0.004), Vector3(size.x, size.y, 0.008), cover)
	_box(book, Vector3(0, 0, 0.003), Vector3(size.x - 0.012, size.y - board * 2.0, size.z - 0.012), pages)
	for x in [-size.x * 0.3, size.x * 0.3]:
		_box(book, Vector3(x, 0, -size.z * 0.5 - 0.0005), Vector3(0.008, size.y * 0.9, 0.008), gilt)
	return book


## A rolled scroll lying on its side with a ribbon round its middle.
func _scroll(parent: Node3D, at: Vector3, length: float, yaw: float, paper: Color, ribbon: Color, inked := false) -> void:
	var scroll := Node3D.new()
	scroll.name = "Scroll"
	scroll.position = at
	scroll.rotation = Vector3(0, yaw, PI * 0.5)
	parent.add_child(scroll)
	var roll := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.02
	cyl.bottom_radius = 0.02
	cyl.height = length
	cyl.radial_segments = 16
	roll.mesh = cyl
	roll.material_override = _map_material(paper) if inked else _mat("parchment_" + paper.to_html(), paper, 0.92)
	scroll.add_child(roll)
	var band := MeshInstance3D.new()
	var ring := CylinderMesh.new()
	ring.top_radius = 0.0215
	ring.bottom_radius = 0.0215
	ring.height = 0.02
	ring.radial_segments = 16
	band.mesh = ring
	band.material_override = _mat("ribbon_" + ribbon.to_html(), ribbon, 0.7)
	scroll.add_child(band)


## Parchment printed with the paper theme's map art: the outside of a rolled map.
func _map_material(paper: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = paper
	var art := load(MAP_ART) as Texture2D if ResourceLoader.exists(MAP_ART) else null
	if art != null: mat.albedo_texture = art
	mat.uv1_scale = Vector3(0.5, 0.6, 1)
	mat.uv1_offset = Vector3(0.2, 0.2, 0)
	mat.roughness = 0.9
	return mat


## A drawstring dice bag in purple velvet with a gold cord.
func _dice_bag(at: Vector3) -> void:
	var bag := Node3D.new()
	bag.name = "DiceBag"
	bag.position = at
	_set.add_child(bag)
	var velvet := _mat("velvet", Color("40203f"), 0.95)
	var body := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.06
	sphere.height = 0.09
	body.mesh = sphere
	body.material_override = velvet
	body.position = Vector3(0, 0.042, 0)
	bag.add_child(body)
	var neck := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.032
	cyl.bottom_radius = 0.018
	cyl.height = 0.04
	neck.mesh = cyl
	neck.material_override = velvet
	neck.position = Vector3(0, 0.1, 0)
	bag.add_child(neck)
	var cord := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.017
	torus.outer_radius = 0.023
	cord.mesh = torus
	cord.material_override = _mat("gilt", Color("b48f4e"), 0.38, 0.75)
	cord.position = Vector3(0, 0.088, 0)
	bag.add_child(cord)


## A bone-white six-sided die with dark red pips (one generated texture for every die).
func _d6(parent: Node3D, at: Vector3, size: float, rot: Vector3) -> void:
	var mat: StandardMaterial3D = _materials.get("d6")
	if mat == null:
		mat = StandardMaterial3D.new()
		mat.albedo_texture = _pip_texture()
		mat.roughness = 0.45
		_materials["d6"] = mat
	var die := _box(parent, at, Vector3.ONE * size, mat)
	die.name = "Die"
	die.rotation = rot


# ------------------------------------------------------------------ generated textures

## BoxMesh UVs are a 3 x 2 atlas: one face per cell. Faces 1..6 in that order.
static func _pip_texture() -> ImageTexture:
	var cell := 48
	var img := Image.create(cell * 3, cell * 2, false, Image.FORMAT_RGBA8)
	img.fill(Color("e8dcc4"))
	var spots := {
		1: [Vector2(0.5, 0.5)],
		2: [Vector2(0.27, 0.27), Vector2(0.73, 0.73)],
		3: [Vector2(0.25, 0.25), Vector2(0.5, 0.5), Vector2(0.75, 0.75)],
		4: [Vector2(0.27, 0.27), Vector2(0.73, 0.27), Vector2(0.27, 0.73), Vector2(0.73, 0.73)],
		5: [Vector2(0.25, 0.25), Vector2(0.75, 0.25), Vector2(0.5, 0.5), Vector2(0.25, 0.75), Vector2(0.75, 0.75)],
		6: [Vector2(0.27, 0.22), Vector2(0.73, 0.22), Vector2(0.27, 0.5), Vector2(0.73, 0.5), Vector2(0.27, 0.78), Vector2(0.73, 0.78)],
	}
	var pip := Color("7a1a12")
	for face in 6:
		var origin := Vector2((face % 3) * cell, (face / 3) * cell)
		for spot in spots[face + 1]:
			var c: Vector2 = origin + (spot as Vector2) * cell
			for y in range(-6, 7):
				for x in range(-6, 7):
					if x * x + y * y <= 26: img.set_pixel(int(c.x) + x, int(c.y) + y, pip)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## The GM's dungeon in marker, drawn on a transparent sheet the size of the mat, snapped to
## the mat's grid. Cells are counted from the mat centre: i along x, j along z (toward the player).
static func _marks_texture() -> ImageTexture:
	var ppm := 300.0
	var w := int(MAT.x * ppm)
	var h := int(MAT.y * ppm)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var ink := Color(0.36, 0.08, 0.06, 0.4)
	var faint := Color(0.36, 0.08, 0.06, 0.24)
	var cell := GRID * ppm
	var cx := w * 0.5
	var cz := h * 0.5
	var pen := func(i0: float, j0: float, i1: float, j1: float, color: Color, width: float) -> void:
		var a := Vector2(cx + i0 * cell, cz + j0 * cell)
		var b := Vector2(cx + i1 * cell, cz + j1 * cell)
		var steps := int(maxf(a.distance_to(b) / 3.0, 1.0))
		for k in steps + 1:
			var p := a.lerp(b, float(k) / steps)
			# a hand on a marker: the stroke wanders by a pixel and swells a little
			var wobble := sin(k * 0.37 + i0 * 3.1 + j0 * 1.7) * 1.1
			var r := width * (0.85 + 0.15 * sin(k * 0.21 + j1))
			var n := (b - a).orthogonal().normalized()
			var q := p + n * wobble
			img.fill_rect(Rect2i(int(q.x - r * 0.5), int(q.y - r * 0.5), int(ceil(r)), int(ceil(r))), color)
	# walls as runs between cell corners; a gap is a door
	var walls := [
		# the hall where fights happen, and the vault in front of it
		[-3, -3, 4, -3], [-3, -3, -3, -2], [-3, -1, -3, 0], [4, -3, 4, -2], [4, -1, 4, 0],
		[-3, 0, -1, 0], [1, 0, 4, 0], [-2, 0, -2, 3], [2, 0, 2, 3], [-2, 3, 2, 3],
		# corridors out of the hall
		[-3, -2, -6, -2], [-3, -1, -6, -1], [4, -2, 6, -2], [4, -1, 6, -1],
		# a side room on the left with a stair, a room on the right
		[-6, -3, -8.5, -3], [-8.5, -3, -8.5, 2], [-8.5, 2, -6, 2], [-6, 2, -6, -1], [-6, -3, -6, -2],
		[6, -3, 8.5, -3], [8.5, -3, 8.5, 2.5], [8.5, 2.5, 6, 2.5], [6, 2.5, 6, -1], [6, -3, 6, -2],
	]
	for wall in walls: pen.call(float(wall[0]), float(wall[1]), float(wall[2]), float(wall[3]), ink, 4.0)
	# door ticks
	for door in [[-1, 0, -1, 0.35], [1, 0, 1, 0.35], [-3, -2, -3.35, -2], [-3, -1, -3.35, -1]]:
		pen.call(float(door[0]), float(door[1]), float(door[2]), float(door[3]), ink, 3.0)
	# a stair in the left room, rubble hatching in a hall corner, an X in the right room
	for k in 5: pen.call(-8.2, -2.6 + k * 0.3, -6.4, -2.6 + k * 0.3, faint, 3.0)
	for k in 6: pen.call(2.9 + k * 0.18, -2.9, 3.9, -2.4 + k * 0.08 - 0.5 + k * 0.08, faint, 2.5)
	pen.call(7.0, 0.6, 7.6, 1.2, ink, 4.0)
	pen.call(7.6, 0.6, 7.0, 1.2, ink, 4.0)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## A worn red rug: a field with a darker border band and a thin gold rule, frayed by noise.
static func _rug_texture() -> ImageTexture:
	var w := 220
	var h := 145
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.08
	var field := Color("5a1d16")
	var band := Color("2e1410")
	var gold := Color("8a6a36")
	for y in h:
		for x in w:
			var edge := mini(mini(x, w - 1 - x), mini(y, h - 1 - y))
			var c := field
			if edge < 14: c = band
			elif edge < 16: c = gold
			elif edge < 22: c = band.lerp(field, 0.4)
			# a diamond medallion pattern in the field
			var u := absf(fmod(float(x) / 18.0, 2.0) - 1.0) + absf(fmod(float(y) / 18.0, 2.0) - 1.0)
			if edge >= 22 and absf(u - 1.0) < 0.08: c = c.lerp(gold, 0.35)
			var n := noise.get_noise_2d(x, y)
			c = c.darkened(0.12 + 0.12 * n)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

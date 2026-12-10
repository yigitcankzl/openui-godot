extends RefCounted

## Set dressing for the paper stage (PaperStage builds the desk, the book and the lamp, then
## calls build()): what turns a white sheet into a pop-up book on a craftsman's desk.
##   - the book itself: stacked page edges, a cloth spine with headbands at both ends of the
##     gutter, and a vermilion ribbon marker draped over the head of the book
##   - pop-up scenery that folds up along the head of the spread: a mountain range with a keep
##     behind a tree line, one pair per page (the right page shows the art mirrored)
##   - the desk around it: a closed book on a kraft portfolio, an ink pot with a quill, a
##     pencil, and two offcuts of pop-up pieces waiting to be glued in
## The middle of the spread stays clear for the program's parts and scenery. Everything is
## built in code from the paper cutout shader and StandardMaterial3D, so it renders the same
## under Forward+ and Compatibility.

const KIT := preload("res://addons/openui/world3d/themes/paper/paper_kit.gd")
const FIBRE := preload("res://addons/openui/world3d/themes/paper/textures/paper_fibre.jpg")
const FIBRE_NORMAL := preload("res://addons/openui/world3d/themes/paper/textures/paper_fibre_normal.jpg")
const KRAFT := preload("res://addons/openui/world3d/themes/paper/textures/kraft.jpg")
const GILT := Color("b48f4e")

static var _page_edges: ImageTexture


## ambientCG paper fibre on the printed spread instead of the generic grain.
static func dress_page(page_mat: ShaderMaterial) -> void:
	page_mat.set_shader_parameter("grain", FIBRE)
	page_mat.set_shader_parameter("grain_normal", FIBRE_NORMAL)
	page_mat.set_shader_parameter("grain_scale", 2.6)


## Fine horizontal lines for the side of the page block, so it reads as stacked leaves.
static func page_edges() -> ImageTexture:
	if _page_edges != null: return _page_edges
	var img := Image.create(8, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		var v := 0.93 if y % 4 != 0 else 0.72
		if y % 16 == 7: v = 0.82
		for x in 8: img.set_pixel(x, y, Color(v, v * 0.97, v * 0.9))
	img.generate_mipmaps()
	_page_edges = ImageTexture.create_from_image(img)
	return _page_edges


## book_center: the centre of the book on the desk; book_size: the open spread; top: the page
## height at the outer edges; desk_y: the desk surface.
static func build(set: Node3D, theme: Resource, book_center: Vector3, book_size: Vector2, top: float, desk_y: float) -> void:
	_spine(set, theme, book_center, book_size, desk_y, top)
	_ribbon(set, theme, book_center, book_size, desk_y, top)
	_popups(set, theme, book_center, book_size, top)
	_desk(set, theme, book_center, book_size, desk_y)


# ------------------------------------------------------------------ the book

## The cloth spine shows at the head and tail of the gutter as a rounded bead with a striped
## headband on top.
static func _spine(set: Node3D, theme: Resource, c: Vector3, size: Vector2, desk_y: float, top: float) -> void:
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = (KIT.color(theme, "accent", KIT.VERMILION) as Color).darkened(0.45)
	cloth.albedo_texture = KIT.GRAIN
	cloth.roughness = 0.85
	var band := StandardMaterial3D.new()
	band.albedo_color = GILT
	band.roughness = 0.5
	band.metallic = 0.4
	for side in [-1.0, 1.0]:
		var z: float = c.z + side * (size.y * 0.5 + 0.045)
		var bead := MeshInstance3D.new()
		bead.name = "SpineHead" if side < 0.0 else "SpineTail"
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.035
		cyl.bottom_radius = 0.035
		cyl.height = 0.03
		cyl.radial_segments = 20
		bead.mesh = cyl
		bead.material_override = cloth
		bead.rotation.x = PI * 0.5
		bead.position = Vector3(c.x, desk_y + 0.022, z)
		set.add_child(bead)
		var headband := MeshInstance3D.new()
		headband.name = "Headband"
		var hb := CylinderMesh.new()
		hb.top_radius = 0.012
		hb.bottom_radius = 0.012
		hb.height = 0.05
		headband.mesh = hb
		headband.material_override = band
		headband.rotation.z = PI * 0.5
		headband.position = Vector3(c.x, top - 0.026, c.z + side * (size.y * 0.5 + 0.006))
		set.add_child(headband)


## A vermilion ribbon marker: out of the gutter at the head of the book, over the page edge
## and down onto the blotter, a little off the spine.
static func _ribbon(set: Node3D, theme: Resource, c: Vector3, size: Vector2, desk_y: float, top: float) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = (KIT.color(theme, "accent", KIT.VERMILION) as Color).darkened(0.35)
	mat.roughness = 0.6
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ribbon := Node3D.new()
	ribbon.name = "Ribbon"
	ribbon.position = Vector3(c.x + 0.05, 0, c.z - size.y * 0.5)
	ribbon.rotation.y = 0.18
	set.add_child(ribbon)
	var segments := [
		# [start, end] in the ribbon's own space: z toward the reader, y up
		[Vector3(0, top - 0.017, 0.16), Vector3(0, top - 0.017, 0.0)],
		[Vector3(0, top - 0.017, 0.0), Vector3(0, desk_y + 0.004, -0.05)],
		[Vector3(0, desk_y + 0.004, -0.05), Vector3(0.02, desk_y + 0.004, -0.24)],
	]
	for seg in segments:
		var a: Vector3 = seg[0]
		var b: Vector3 = seg[1]
		var strip := MeshInstance3D.new()
		strip.name = "RibbonStrip"
		var plane := PlaneMesh.new()
		plane.size = Vector2(0.03, a.distance_to(b) + 0.004)
		strip.mesh = plane
		strip.material_override = mat
		strip.position = (a + b) * 0.5
		# the plane's depth axis (z) runs along the ribbon, its face (y) up
		var along := (b - a).normalized()
		var across := Vector3.UP.cross(along).normalized()
		strip.basis = Basis(across, along.cross(across), along)
		ribbon.add_child(strip)
	# a forked tail on the blotter
	var tail := MeshInstance3D.new()
	tail.name = "RibbonTail"
	var prism := PrismMesh.new()
	prism.size = Vector3(0.03, 0.03, 0.001)
	tail.mesh = prism
	tail.material_override = mat
	tail.rotation = Vector3(-PI * 0.5, 0, 0)
	tail.position = Vector3(0.021, desk_y + 0.0042, -0.255)
	ribbon.add_child(tail)


# ------------------------------------------------------------------ pop-up scenery

## Two layers per page fold up along the head of the spread: the range behind, the tree line
## in front. Each stands on the page and leans back a little, like a real pop-up.
static func _popups(set: Node3D, theme: Resource, c: Vector3, size: Vector2, top: float) -> void:
	var page_w := size.x * 0.5
	var head := c.z - size.y * 0.5
	var layers := [
		["popup_range", head + 0.03, 0.3, -0.16, 0.0],
		["popup_trees", head + 0.075, 0.17, -0.1, 0.12],
	]
	var popups := Node3D.new()
	popups.name = "PopUpScenery"
	set.add_child(popups)
	for layer in layers:
		var art := KIT.tex(str(layer[0]))
		if art == null: continue
		for side in [-1.0, 1.0]:
			var width := page_w - 0.12
			var piece := Node3D.new()
			piece.name = ("Range" if str(layer[0]) == "popup_range" else "Trees") + ("Left" if side < 0.0 else "Right")
			piece.position = Vector3(c.x + side * (page_w * 0.5 + 0.005), top - 0.021, float(layer[1]))
			popups.add_child(piece)
			var built := KIT.sheet(art, float(layer[2]), theme, 0.004, width)
			var hinge: Node3D = built.hinge
			piece.add_child(hinge)
			if side > 0.0:
				# the right page carries the same art mirrored, so the two halves meet at the gutter
				for mesh in [built.front, built.edge]:
					((mesh as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("uv_rect", Vector4(1, 0, -1, 1))
			var lean := float(layer[3])
			hinge.rotation.x = lean
			if set.is_inside_tree():
				var tween := KIT.fold_up(set, hinge, float(layer[4]) + (0.06 if side > 0.0 else 0.0), 0.7)
				tween.tween_property(hinge, "rotation:x", lean, 0.25)


# ------------------------------------------------------------------ the desk

static func _desk(set: Node3D, theme: Resource, c: Vector3, size: Vector2, desk_y: float) -> void:
	var desk := Node3D.new()
	desk.name = "DeskThings"
	set.add_child(desk)
	var right := c.x + size.x * 0.5
	var left := c.x - size.x * 0.5
	var head := c.z - size.y * 0.5
	# far right: a kraft portfolio, an ink pot on it with a quill, a pencil beside
	var pad := _box(desk, Vector3(right + 0.36, desk_y + 0.008, head - 0.12), Vector3(0.44, 0.014, 0.56), _kraft(), "Portfolio")
	pad.rotation.y = -0.22
	_ink_pot(desk, Vector3(right + 0.32, desk_y + 0.015, head - 0.2))
	_pencil(desk, Vector3(right + 0.22, desk_y + 0.007, head + 0.42), 0.35)
	# far left: a closed book on a second one, and two offcuts of pop-up pieces
	_closed_book(desk, Vector3(left - 0.34, desk_y, head - 0.08), Vector3(0.46, 0.07, 0.34), Color("2e3a4a"), 0.32, theme)
	_closed_book(desk, Vector3(left - 0.32, desk_y + 0.07, head - 0.1), Vector3(0.38, 0.055, 0.27), (KIT.color(theme, "accent", KIT.VERMILION) as Color).darkened(0.5), 0.12, theme)
	for spec in [["land_tree", Vector3(left - 0.22, desk_y + 0.004, c.z + 0.32), 0.17, 0.5], ["icon_star", Vector3(left - 0.4, desk_y + 0.004, c.z + 0.48), 0.1, -0.4]]:
		var art := KIT.tex(str(spec[0]))
		if art == null: continue
		var aspect := float(art.get_width()) / float(art.get_height())
		var h := float(spec[2])
		var scrap := KIT.flat(art, Vector2(h * aspect, h), theme, 0.0)
		scrap.name = "Offcut"
		scrap.position = spec[1]
		scrap.rotation.y = float(spec[3])
		desk.add_child(scrap)


static func _kraft() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = KRAFT
	mat.uv1_scale = Vector3(1.2, 1.2, 1.2)
	mat.roughness = 0.9
	return mat


static func _box(parent: Node3D, at: Vector3, box_size: Vector3, mat: Material, node_name: String) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.name = node_name
	var box := BoxMesh.new()
	box.size = box_size
	mesh.mesh = box
	mesh.material_override = mat
	mesh.position = at
	parent.add_child(mesh)
	return mesh


## A squat glass ink pot with a brass collar, black ink inside and a quill standing in it.
static func _ink_pot(parent: Node3D, at: Vector3) -> void:
	var pot := Node3D.new()
	pot.name = "InkPot"
	pot.position = at
	parent.add_child(pot)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color("1c2a33")
	glass.metallic = 0.3
	glass.roughness = 0.08
	glass.metallic_specular = 0.8
	var brass := StandardMaterial3D.new()
	brass.albedo_color = GILT
	brass.metallic = 0.8
	brass.roughness = 0.35
	var body := MeshInstance3D.new()
	body.name = "Glass"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.05
	cyl.bottom_radius = 0.058
	cyl.height = 0.06
	cyl.radial_segments = 8
	body.mesh = cyl
	body.material_override = glass
	body.position.y = 0.03
	pot.add_child(body)
	var shoulder := MeshInstance3D.new()
	shoulder.name = "Shoulder"
	var cone := CylinderMesh.new()
	cone.top_radius = 0.024
	cone.bottom_radius = 0.05
	cone.height = 0.022
	cone.radial_segments = 8
	shoulder.mesh = cone
	shoulder.material_override = glass
	shoulder.position.y = 0.071
	pot.add_child(shoulder)
	var collar := MeshInstance3D.new()
	collar.name = "Collar"
	var ring := CylinderMesh.new()
	ring.top_radius = 0.027
	ring.bottom_radius = 0.027
	ring.height = 0.016
	collar.mesh = ring
	collar.material_override = brass
	collar.position.y = 0.089
	pot.add_child(collar)
	# the quill: a thin shaft and a long cream vane, leaning out of the pot
	var quill := Node3D.new()
	quill.name = "Quill"
	quill.position = Vector3(0, 0.06, 0)
	quill.rotation = Vector3(-0.32, 0.5, 0.22)
	pot.add_child(quill)
	var shaft := MeshInstance3D.new()
	shaft.name = "Shaft"
	var stick := CylinderMesh.new()
	stick.top_radius = 0.0025
	stick.bottom_radius = 0.004
	stick.height = 0.34
	shaft.mesh = stick
	var bone := StandardMaterial3D.new()
	bone.albedo_color = Color("e8dcc0")
	bone.roughness = 0.5
	shaft.material_override = bone
	shaft.position.y = 0.17
	quill.add_child(shaft)
	var vane := MeshInstance3D.new()
	vane.name = "Vane"
	var leaf := SphereMesh.new()
	leaf.radius = 0.5
	leaf.height = 1.0
	leaf.radial_segments = 12
	leaf.rings = 8
	vane.mesh = leaf
	var feather := StandardMaterial3D.new()
	feather.albedo_color = Color("efe6d2")
	feather.roughness = 0.95
	vane.material_override = feather
	vane.scale = Vector3(0.05, 0.22, 0.008)
	vane.position = Vector3(0.012, 0.23, 0)
	quill.add_child(vane)


## A hexagonal pencil lying on the blotter, sharpened.
static func _pencil(parent: Node3D, at: Vector3, yaw: float) -> void:
	var pencil := Node3D.new()
	pencil.name = "Pencil"
	pencil.position = at
	pencil.rotation.y = yaw
	parent.add_child(pencil)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("c8902e")
	paint.roughness = 0.45
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("dcb98a")
	wood.roughness = 0.8
	var body := MeshInstance3D.new()
	body.name = "Body"
	var hexa := CylinderMesh.new()
	hexa.top_radius = 0.0065
	hexa.bottom_radius = 0.0065
	hexa.height = 0.2
	hexa.radial_segments = 6
	body.mesh = hexa
	body.material_override = paint
	body.rotation.z = PI * 0.5
	pencil.add_child(body)
	var tip := MeshInstance3D.new()
	tip.name = "Tip"
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0008
	cone.bottom_radius = 0.0065
	cone.height = 0.026
	cone.radial_segments = 6
	tip.mesh = cone
	tip.material_override = wood
	tip.rotation.z = -PI * 0.5
	tip.position.x = 0.113
	pencil.add_child(tip)


## A closed cloth-bound book: boards, spine and a page block showing its stacked edges, with
## a gilt title panel on the cover.
static func _closed_book(parent: Node3D, at: Vector3, s: Vector3, cloth_color: Color, yaw: float, theme: Resource) -> void:
	var book := Node3D.new()
	book.name = "ClosedBook"
	book.position = at + Vector3(0, s.y * 0.5, 0)
	book.rotation.y = yaw
	parent.add_child(book)
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = cloth_color
	cloth.albedo_texture = KIT.GRAIN
	cloth.uv1_scale = Vector3(2, 2, 2)
	cloth.roughness = 0.8
	var pages := StandardMaterial3D.new()
	pages.albedo_color = KIT.color(theme, "surface", KIT.PAPER)
	pages.albedo_texture = page_edges()
	pages.uv1_scale = Vector3(1, 1, 1)
	pages.roughness = 0.95
	var gilt := StandardMaterial3D.new()
	gilt.albedo_color = GILT
	gilt.metallic = 0.75
	gilt.roughness = 0.35
	var board := 0.006
	_box(book, Vector3(0, -s.y * 0.5 + board * 0.5, 0), Vector3(s.x, board, s.z), cloth, "BackBoard")
	_box(book, Vector3(0, s.y * 0.5 - board * 0.5, 0), Vector3(s.x, board, s.z), cloth, "FrontBoard")
	_box(book, Vector3(-s.x * 0.5 + 0.006, 0, 0), Vector3(0.012, s.y, s.z), cloth, "Spine")
	_box(book, Vector3(0.004, 0, 0), Vector3(s.x - 0.02, s.y - board * 2.0, s.z - 0.014), pages, "Pages")
	_box(book, Vector3(0.02, s.y * 0.5 + 0.0004, 0), Vector3(s.x * 0.42, 0.0008, s.z * 0.3), gilt, "TitlePanel")

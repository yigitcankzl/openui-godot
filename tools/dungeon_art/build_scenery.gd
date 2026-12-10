extends SceneTree

## Builds the dungeon theme's scenery set: one PackedScene per Prop key, written to
## addons/openui/world3d/themes/dungeon/scenery/<key>.tscn and listed in dungeon/theme.tres
## under part_visuals.Prop. Each piece is miniature terrain at part scale (a skeleton miniature
## stands about 1.1 tall): CC0 KayKit models from scenery/models/ (license beside them) where a
## model exists, otherwise a few Godot primitives in the same flat low-poly paint. Pieces stand on
## an earth base like the miniatures do. Run from the repo root:
##   $GODOT --headless --path . -s tools/dungeon_art/build_scenery.gd [key ...]

const PROP := preload("res://addons/openui/world3d/parts/prop.gd")
const OUT := "res://addons/openui/world3d/themes/dungeon/scenery/"
const HB := OUT + "models/halloween/"
const KD := OUT + "models/dungeon/"
const WATER_SHADER := preload("res://addons/openui/world3d/themes/dungeon/scenery/water.gdshader")
const PORTAL_SHADER := preload("res://addons/openui/world3d/themes/dungeon/scenery/portal.gdshader")
const HERO := "res://addons/openui/world3d/assets/kaykit_adventurers/characters/Barbarian.glb"

# flat paint, picked to sit with the KayKit palette under the candle light
const WOOD := Color("8a5a3c")
const WOOD_DARK := Color("5a3a27")
const STONE := Color("98a2ad")
const STONE_DARK := Color("67707b")
const ROOF := Color("c0643c")
const CANVAS := Color("d6c39b")
const CLOTH := Color("a8322b")
const EARTH := Color("3a3028")
const EARTH_TOP := Color("4b3f33")
const MOSS := Color("5f6b3a")
const REED := Color("7d7a3e")
const IRON := Color("3b3d42")

var _mats := {}
var _root: Node3D


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var wanted: Array = OS.get_cmdline_user_args()
	var failed := 0
	for key in PROP.KEYS:
		if not wanted.is_empty() and not wanted.has(key): continue
		_root = Node3D.new()
		_root.name = str(key).to_pascal_case()
		root.add_child(_root)
		await call("_build_" + key)
		_set_owner(_root, _root)
		var packed := PackedScene.new()
		var err := packed.pack(_root)
		if err == OK: err = ResourceSaver.save(packed, OUT + "%s.tscn" % key)
		if err != OK:
			failed += 1
			push_error("scenery %s failed: %d" % [key, err])
		else:
			var box := _bounds(_root)
			print("scenery %-10s size %s" % [key, box.size])
		_root.free()
	print("dungeon scenery built, failures: %d" % failed)
	quit(1 if failed > 0 else 0)


# ------------------------------------------------------------------ helpers

func _set_owner(node: Node, owner_node: Node) -> void:
	for child in node.get_children():
		child.owner = owner_node
		if not child.scene_file_path.is_empty(): continue  # keep imported models as instances
		_set_owner(child, owner_node)


func _mat(color: Color, roughness := 0.85, emission := 0.0) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f" % [color.to_html(), roughness, emission]
	if _mats.has(key): return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	_mats[key] = m
	return m


func _model(path: String, name: String, at := Vector3.ZERO, scale := 1.0, yaw := 0.0, parent: Node3D = null) -> Node3D:
	var node := (load(path) as PackedScene).instantiate() as Node3D
	node.name = name
	node.position = at
	node.scale = Vector3.ONE * scale
	node.rotation.y = deg_to_rad(yaw)
	(parent if parent != null else _root).add_child(node)
	return node


func _mesh(name: String, mesh: Mesh, material: Material, at := Vector3.ZERO, rot_deg := Vector3.ZERO, parent: Node3D = null) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = name
	node.mesh = mesh
	node.material_override = material
	node.position = at
	node.rotation_degrees = rot_deg
	(parent if parent != null else _root).add_child(node)
	return node


func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


func _cyl(top: float, bottom: float, height: float, segments := 8) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = height
	c.radial_segments = segments
	c.rings = 1
	return c


func _rock(radius: float, height: float, segments := 6) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = height
	s.radial_segments = segments
	s.rings = 3
	return s


## The miniature's earth base: a low bevelled disc, a touch irregular, with a darker skirt.
func _base(rx: float, rz: float, name := "Base") -> Node3D:
	var holder := Node3D.new()
	holder.name = name
	_root.add_child(holder)
	var skirt := _mesh("Skirt", _cyl(1.0, 1.06, 0.05, 11), _mat(EARTH, 0.95), Vector3(0, 0.025, 0), Vector3.ZERO, holder)
	skirt.scale = Vector3(rx, 1.0, rz)
	var top := _mesh("Top", _cyl(0.94, 1.0, 0.02, 11), _mat(EARTH_TOP, 0.97), Vector3(0, 0.055, 0), Vector3(0, 14, 0), holder)
	top.scale = Vector3(rx, 1.0, rz)
	# a few pebbles and a tuft so the base reads as ground, not a coaster
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(_root.name)
	for i in 4:
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.55, 0.85)
		var pebble := _mesh("Pebble", _rock(rng.randf_range(0.03, 0.05), rng.randf_range(0.03, 0.05), 5), _mat(STONE_DARK, 0.9), Vector3(cos(a) * rx * d, 0.07, sin(a) * rz * d), Vector3(0, rng.randf() * 90.0, 0), holder)
		pebble.name = "Pebble%d" % i
	for i in 2:
		var a := rng.randf() * TAU
		var tuft := Node3D.new()
		tuft.name = "Tuft%d" % i
		tuft.position = Vector3(cos(a) * rx * 0.7, 0.06, sin(a) * rz * 0.7)
		holder.add_child(tuft)
		for j in 3:
			var blade := _mesh("Blade%d" % j, _cyl(0.0, 0.012, 0.12, 4), _mat(MOSS, 0.9), Vector3((j - 1) * 0.015, 0.06, 0), Vector3((j - 1) * 14.0, 0, (j - 1) * -18.0), tuft)
	return holder


func _bounds(node: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for m in node.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null: continue
		var w := mi.global_transform * mi.get_aabb()
		box = w if first else box.merge(w)
		first = false
	return box


## Scales a model so its height (y extent) is `height`, standing on y = lift.
func _fit_height(node: Node3D, height: float, lift := 0.0) -> void:
	var box := _bounds(node)
	if box.size.y <= 0.0001: return
	node.scale *= height / box.size.y
	box = _bounds(node)
	node.position.y += lift - box.position.y


# ------------------------------------------------------------------ pieces

func _build_tree() -> void:
	_base(0.38, 0.34)
	var tree := _model(HB + "tree_dead_large.gltf", "DeadTree", Vector3(0, 0, 0), 1.0, 20.0)
	_fit_height(tree, 1.85, 0.06)
	_model(KD + "rubble_half.gltf.glb", "Roots", Vector3(0.18, 0.04, 0.12), 0.05, 40.0)


func _build_pine() -> void:
	_base(0.48, 0.44)
	var pine := _model(HB + "tree_pine_orange_large.gltf", "Pine", Vector3.ZERO, 1.0, 10.0)
	_fit_height(pine, 1.95, 0.05)


func _build_rock() -> void:
	var big := _model(KD + "rubble_half.gltf.glb", "Boulder", Vector3(-0.05, 0, 0), 1.0, 25.0)
	_fit_height(big, 0.55, 0.0)
	var small := _model(KD + "rubble_large.gltf.glb", "Scree", Vector3(0.32, 0, 0.12), 1.0, -40.0)
	_fit_height(small, 0.2, 0.0)


func _build_tower() -> void:
	_base(0.62, 0.6)
	var stone := _mat(STONE, 0.9)
	var dark := _mat(STONE_DARK, 0.9)
	var hole := _mat(Color("1b1714"), 1.0)
	_mesh("Plinth", _cyl(0.5, 0.56, 0.14, 12), dark, Vector3(0, 0.12, 0))
	_mesh("Shaft", _cyl(0.42, 0.48, 1.45, 12), stone, Vector3(0, 0.9, 0))
	_mesh("Band", _cyl(0.47, 0.45, 0.08, 12), dark, Vector3(0, 1.0, 0))
	_mesh("Corbel", _cyl(0.52, 0.42, 0.14, 12), dark, Vector3(0, 1.66, 0))
	_mesh("Parapet", _cyl(0.53, 0.53, 0.14, 12), stone, Vector3(0, 1.8, 0))
	for i in 8:
		var a := TAU * i / 8.0 + 0.2
		_mesh("Merlon%d" % i, _box(Vector3(0.15, 0.16, 0.12)), stone, Vector3(cos(a) * 0.47, 1.94, sin(a) * 0.47), Vector3(0, -rad_to_deg(a) + 90.0, 0))
	_mesh("Roof", _cyl(0.0, 0.4, 0.62, 12), _mat(ROOF, 0.8), Vector3(0, 2.13, 0))
	_mesh("Finial", _cyl(0.012, 0.012, 0.16, 4), _mat(IRON, 0.5), Vector3(0, 2.5, 0))
	_mesh("Pennant", _box(Vector3(0.16, 0.08, 0.008)), _mat(CLOTH, 0.8), Vector3(0.08, 2.53, 0))
	_mesh("Door", _box(Vector3(0.2, 0.34, 0.04)), _mat(WOOD_DARK, 0.85), Vector3(0, 0.36, 0.46))
	_mesh("DoorArch", _cyl(0.1, 0.1, 0.04, 8), _mat(WOOD_DARK, 0.85), Vector3(0, 0.53, 0.46), Vector3(90, 0, 0))
	for y in [0.78, 1.32]:
		_mesh("Window", _box(Vector3(0.07, 0.16, 0.05)), hole, Vector3(0.08, y, 0.43))
	_mesh("SideWindow", _box(Vector3(0.05, 0.16, 0.07)), hole, Vector3(0.42, 1.12, 0.12), Vector3(0, 70, 0))


func _build_gate() -> void:
	var gate := _model(HB + "arch_gate.gltf", "Gate", Vector3.ZERO, 1.0, 0.0)
	_fit_height(gate, 1.62, 0.04)
	for side in [-1.0, 1.0]:
		var rubble := _model(KD + "rubble_large.gltf.glb", "Rubble", Vector3(side * 0.95, 0, 0.12), 1.0, side * 30.0)
		_fit_height(rubble, 0.16, 0.0)
	_mesh("Threshold", _box(Vector3(1.75, 0.05, 0.42)), _mat(STONE_DARK, 0.9), Vector3(0, 0.025, 0))


func _build_wall_ruin() -> void:
	var wall := _model(KD + "wall_broken.gltf.glb", "Wall", Vector3(0, 0, 0), 1.0, 0.0)
	_fit_height(wall, 1.28, 0.0)
	var rubble := _model(KD + "rubble_half.gltf.glb", "Fallen", Vector3(0.52, 0, 0.32), 1.0, 35.0)
	_fit_height(rubble, 0.3, 0.0)
	var scree := _model(KD + "rubble_large.gltf.glb", "Scree", Vector3(-0.42, 0, 0.3), 1.0, -15.0)
	_fit_height(scree, 0.14, 0.0)


func _build_house() -> void:
	# a timber-framed cottage on a stone footing, roof in the KayKit terracotta
	_mesh("Yard", _box(Vector3(1.5, 0.04, 1.45)), _mat(EARTH_TOP, 0.97), Vector3(0, 0.02, 0.05))
	var plaster := _mat(Color("d8c7a4"), 0.95)
	var timber := _mat(WOOD_DARK, 0.85)
	var hole := _mat(Color("1b1714"), 1.0)
	_mesh("Footing", _box(Vector3(1.18, 0.16, 0.92)), _mat(STONE, 0.9), Vector3(0, 0.12, 0))
	_mesh("Walls", _box(Vector3(1.1, 0.62, 0.84)), plaster, Vector3(0, 0.51, 0))
	for x in [-0.54, 0.54]:
		for z in [-0.41, 0.41]:
			_mesh("Post", _box(Vector3(0.07, 0.64, 0.07)), timber, Vector3(x, 0.51, z))
	for z in [-0.43, 0.43]:
		_mesh("Beam", _box(Vector3(1.14, 0.06, 0.05)), timber, Vector3(0, 0.8, z))
		_mesh("Sill", _box(Vector3(1.14, 0.05, 0.05)), timber, Vector3(0, 0.22, z))
	_mesh("Brace", _box(Vector3(0.05, 0.62, 0.04)), timber, Vector3(-0.3, 0.51, 0.435), Vector3(0, 0, 32))
	_mesh("Brace2", _box(Vector3(0.05, 0.62, 0.04)), timber, Vector3(0.3, 0.51, 0.435), Vector3(0, 0, -32))
	var roof := PrismMesh.new()
	roof.size = Vector3(1.34, 0.62, 1.04)
	_mesh("Roof", roof, _mat(ROOF, 0.8), Vector3(0, 1.12, 0))
	var gable := PrismMesh.new()
	gable.size = Vector3(1.1, 0.5, 0.82)
	_mesh("Gable", gable, plaster, Vector3(0, 1.07, 0))
	_mesh("Ridge", _box(Vector3(0.08, 0.06, 1.08)), _mat(Color("8f4529"), 0.8), Vector3(0, 1.44, 0))
	_mesh("Chimney", _box(Vector3(0.16, 0.42, 0.16)), _mat(STONE_DARK, 0.9), Vector3(0.32, 1.38, -0.18))
	_mesh("ChimneyCap", _box(Vector3(0.2, 0.05, 0.2)), _mat(STONE, 0.9), Vector3(0.32, 1.6, -0.18))
	_mesh("Door", _box(Vector3(0.22, 0.4, 0.03)), timber, Vector3(0.1, 0.4, 0.43))
	_mesh("DoorFrame", _box(Vector3(0.28, 0.05, 0.04)), timber, Vector3(0.1, 0.62, 0.435))
	var lamp_lit := _mat(Color("f2b25c"), 0.6, 0.8)
	for spec in [[-0.3, lamp_lit], [0.38, hole]]:
		_mesh("Window", _box(Vector3(0.18, 0.16, 0.03)), spec[1], Vector3(spec[0], 0.56, 0.43))
		_mesh("Shutter", _box(Vector3(0.05, 0.18, 0.02)), timber, Vector3(float(spec[0]) - 0.12, 0.56, 0.44))
	_mesh("SideWindow", _box(Vector3(0.03, 0.16, 0.18)), lamp_lit, Vector3(0.56, 0.56, 0.0))
	_mesh("Step", _box(Vector3(0.32, 0.05, 0.14)), _mat(STONE, 0.9), Vector3(0.1, 0.06, 0.52))
	var barrel := _model(KD + "barrel_small.gltf.glb", "RainBarrel", Vector3(-0.5, 0.04, 0.55), 1.0, 20.0)
	_fit_height(barrel, 0.2, 0.04)
	var glow := OmniLight3D.new()
	glow.name = "WindowGlow"
	glow.light_color = Color("ffb35a")
	glow.light_energy = 0.4
	glow.omni_range = 0.8
	glow.position = Vector3(-0.3, 0.56, 0.7)
	glow.set_meta("openui_flicker", true)
	_root.add_child(glow)


func _build_tent() -> void:
	_base(0.62, 0.66)
	var canvas := _mat(CANVAS, 0.95)
	var cloth := _mat(CLOTH, 0.9)
	var prism := PrismMesh.new()
	prism.size = Vector3(1.0, 0.82, 1.05)
	_mesh("Canvas", prism, canvas, Vector3(0, 0.47, 0))
	var trim := PrismMesh.new()
	trim.size = Vector3(1.04, 0.86, 0.12)
	for z in [-0.5, 0.5]:
		_mesh("Hem", trim, cloth, Vector3(0, 0.49, z))
	var door := PrismMesh.new()
	door.size = Vector3(0.4, 0.5, 0.02)
	_mesh("Door", door, _mat(Color("1f1915"), 1.0), Vector3(0, 0.33, 0.565))
	var flap := PrismMesh.new()
	flap.size = Vector3(0.24, 0.5, 0.02)
	flap.left_to_right = 0.0
	_mesh("Flap", flap, canvas, Vector3(0.2, 0.33, 0.6), Vector3(0, -32, 0))
	_mesh("RidgePole", _cyl(0.018, 0.018, 1.25, 5), _mat(WOOD_DARK, 0.8), Vector3(0, 0.89, 0), Vector3(90, 0, 0))
	for z in [-0.6, 0.6]:
		_mesh("Pole", _cyl(0.018, 0.018, 0.92, 5), _mat(WOOD_DARK, 0.8), Vector3(0, 0.46, z))
	for corner in [Vector3(-0.62, 0, 0.62), Vector3(0.62, 0, 0.62), Vector3(-0.62, 0, -0.62), Vector3(0.62, 0, -0.62)]:
		_mesh("Peg", _cyl(0.01, 0.014, 0.1, 4), _mat(WOOD, 0.8), corner + Vector3(0, 0.09, 0))
	var pennant := _mesh("Pennant", _box(Vector3(0.18, 0.1, 0.008)), cloth, Vector3(0.1, 1.08, 0.6))
	_mesh("PennantPole", _cyl(0.008, 0.008, 0.28, 4), _mat(WOOD_DARK, 0.8), Vector3(0, 1.0, 0.6))


func _build_campfire() -> void:
	_mesh("Ash", _cyl(0.24, 0.26, 0.02, 10), _mat(Color("2a2522"), 1.0), Vector3(0, 0.01, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 9:
		var a := TAU * i / 9.0
		var stone := _mesh("Stone%d" % i, _rock(0.075, 0.09, 6), _mat(STONE if i % 2 == 0 else STONE_DARK, 0.9), Vector3(cos(a) * 0.3, 0.04, sin(a) * 0.3), Vector3(0, rng.randf() * 180.0, 0))
		stone.scale = Vector3(1.0, rng.randf_range(0.8, 1.1), rng.randf_range(0.8, 1.2))
	for i in 4:
		var a := TAU * i / 4.0 + 0.4
		var log := _mesh("Log%d" % i, _cyl(0.03, 0.035, 0.42, 6), _mat(WOOD_DARK if i % 2 == 0 else WOOD, 0.85), Vector3(cos(a) * 0.07, 0.13, sin(a) * 0.07))
		log.rotation = Vector3(0, -a, deg_to_rad(52.0))
		log.rotate_object_local(Vector3.UP, 0.0)
		log.look_at_from_position(log.position, Vector3(0, 0.3, 0), Vector3.UP)
		log.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	var flame_outer := _mat(Color("ff7a1f"), 0.5, 2.4)
	flame_outer.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_outer.albedo_color = Color(1.0, 0.48, 0.12) * 1.6
	var flame_inner := _mat(Color("ffd15a"), 0.5, 3.0)
	flame_inner.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_inner.albedo_color = Color(1.0, 0.85, 0.4) * 1.8
	var flames := Node3D.new()
	flames.name = "Flames"
	_root.add_child(flames)
	for i in 3:
		var a := TAU * i / 3.0
		var f := _mesh("Flame%d" % i, _cyl(0.0, 0.07, 0.3, 5), flame_outer, Vector3(cos(a) * 0.04, 0.2, sin(a) * 0.04), Vector3(cos(a) * 8.0, 0, sin(a) * 8.0), flames)
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var core := _mesh("Core", _cyl(0.0, 0.05, 0.36, 5), flame_inner, Vector3(0, 0.22, 0), Vector3.ZERO, flames)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var light := OmniLight3D.new()
	light.name = "FireLight"
	light.light_color = Color("ff9a40")
	light.light_energy = 1.4
	light.omni_range = 1.6
	light.omni_attenuation = 1.4
	light.position = Vector3(0, 0.45, 0.05)
	light.set_meta("openui_flicker", true)
	_root.add_child(light)


func _build_statue() -> void:
	_base(0.42, 0.42)
	var dark := _mat(STONE_DARK, 0.9)
	_mesh("Plinth", _box(Vector3(0.5, 0.3, 0.5)), _mat(STONE, 0.9), Vector3(0, 0.21, 0))
	_mesh("Cap", _box(Vector3(0.58, 0.06, 0.58)), dark, Vector3(0, 0.39, 0))
	_mesh("Foot", _box(Vector3(0.58, 0.05, 0.58)), dark, Vector3(0, 0.085, 0))
	var figure := Node3D.new()
	figure.name = "Figure"
	figure.position = Vector3(0, 0.42, 0)
	_root.add_child(figure)
	await _bake_pose(HERO, "Cheer", 0.55, figure, ["Barbarian_Body", "Barbarian_Head", "Barbarian_ArmLeft", "Barbarian_ArmRight", "Barbarian_LegLeft", "Barbarian_LegRight", "Barbarian_Cape", "Barbarian_Hat", "2H_Axe"])
	_fit_height(figure, 1.12, 0.42)


## A rigged KayKit character frozen in one frame of a clip, baked to static meshes and painted
## as carved grey stone.
func _bake_pose(path: String, clip: String, at: float, parent: Node3D, keep: Array) -> void:
	var actor := (load(path) as PackedScene).instantiate() as Node3D
	_root.add_child(actor)
	var player := actor.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	player.play(clip)
	player.seek(at, true)
	player.pause()
	await process_frame
	await process_frame
	var stone := _mat(Color("a7a9a3"), 0.95)
	var weathered := _mat(Color("8d9189"), 0.95)
	for m in actor.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if not keep.has(str(mi.name)): continue
		var skeleton := mi.get_node_or_null(mi.skeleton) as Skeleton3D
		var node := MeshInstance3D.new()
		node.name = str(mi.name).replace("Barbarian_", "Statue")
		node.mesh = _skin_pose(mi, skeleton) if mi.skin != null and skeleton != null else mi.mesh
		node.material_override = weathered if str(mi.name).contains("Cape") or str(mi.name).contains("Axe") else stone
		parent.add_child(node)
		node.global_transform = skeleton.global_transform if mi.skin != null and skeleton != null else mi.global_transform
	_root.remove_child(actor)
	actor.free()


## Linear-blend skinning on the CPU, in the skeleton's space (works headless, where the
## renderer-side skin is not available to bake_mesh_from_current_skeleton_pose).
func _skin_pose(mi: MeshInstance3D, skeleton: Skeleton3D) -> ArrayMesh:
	var out := ArrayMesh.new()
	var skin := mi.skin
	var poses: Array[Transform3D] = []
	for b in skin.get_bind_count():
		var bone := skin.get_bind_bone(b)
		if bone < 0: bone = skeleton.find_bone(skin.get_bind_name(b))
		poses.append(skeleton.get_bone_global_pose(bone) * skin.get_bind_pose(b))
	for surface in mi.mesh.get_surface_count():
		var arrays := mi.mesh.surface_get_arrays(surface)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / maxi(verts.size(), 1)
		for v in verts.size():
			var p := Vector3.ZERO
			var n := Vector3.ZERO
			for k in per:
				var w := weights[v * per + k]
				if w <= 0.0: continue
				var t := poses[bones[v * per + k]]
				p += (t * verts[v]) * w
				n += (t.basis * normals[v]) * w
			verts[v] = p
			normals[v] = n.normalized()
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_BONES] = null
		arrays[Mesh.ARRAY_WEIGHTS] = null
		arrays[Mesh.ARRAY_TANGENT] = null
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


func _build_well() -> void:
	_base(0.55, 0.55)
	var stone := _mat(STONE, 0.9)
	var dark := _mat(STONE_DARK, 0.9)
	_mesh("Ring", _cyl(0.36, 0.4, 0.38, 10), stone, Vector3(0, 0.25, 0))
	_mesh("Lip", _cyl(0.4, 0.38, 0.06, 10), dark, Vector3(0, 0.46, 0))
	_mesh("Water", _cyl(0.3, 0.3, 0.02, 10), _mat(Color("16242b"), 0.15), Vector3(0, 0.43, 0))
	for i in 10:
		var a := TAU * i / 10.0
		_mesh("Course%d" % i, _box(Vector3(0.2, 0.025, 0.03)), dark, Vector3(cos(a) * 0.395, 0.27, sin(a) * 0.395), Vector3(0, -rad_to_deg(a) + 90.0, 0))
	for x in [-0.34, 0.34]:
		_mesh("Post", _box(Vector3(0.06, 0.72, 0.06)), _mat(WOOD_DARK, 0.85), Vector3(x, 0.78, 0))
	_mesh("Axle", _cyl(0.025, 0.025, 0.74, 6), _mat(WOOD, 0.85), Vector3(0, 0.92, 0), Vector3(0, 0, 90))
	_mesh("Crank", _box(Vector3(0.03, 0.14, 0.03)), _mat(IRON, 0.5), Vector3(0.4, 0.88, 0))
	_mesh("Rope", _cyl(0.006, 0.006, 0.3, 4), _mat(Color("b09a6e"), 0.9), Vector3(0, 0.76, 0))
	var bucket := _model(KD + "barrel_small.gltf.glb", "Bucket", Vector3(0, 0.56, 0), 1.0, 0.0)
	_fit_height(bucket, 0.1, 0.56)
	var roof := PrismMesh.new()
	roof.size = Vector3(0.95, 0.3, 0.6)
	_mesh("Roof", roof, _mat(ROOF, 0.8), Vector3(0, 1.29, 0))
	_mesh("RoofBeam", _box(Vector3(0.82, 0.05, 0.08)), _mat(WOOD_DARK, 0.85), Vector3(0, 1.15, 0))


func _build_crystal() -> void:
	_base(0.42, 0.4)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color("8fb7ff")
	glass.roughness = 0.12
	glass.metallic = 0.1
	glass.emission_enabled = true
	glass.emission = Color("6f8dff")
	glass.emission_energy_multiplier = 0.9
	glass.rim_enabled = true
	glass.rim = 0.7
	var deep := glass.duplicate() as StandardMaterial3D
	deep.albedo_color = Color("6a5cd6")
	deep.emission = Color("7c5cff")
	var shards := [[Vector3(0, 0.06, 0), 0.82, 0.12, Vector3(0, 0, 4)], [Vector3(0.16, 0.06, 0.06), 0.5, 0.08, Vector3(14, 0, -22)],
		[Vector3(-0.15, 0.06, 0.04), 0.58, 0.09, Vector3(-10, 0, 24)], [Vector3(0.05, 0.06, -0.15), 0.44, 0.07, Vector3(-24, 0, -6)],
		[Vector3(-0.06, 0.06, 0.17), 0.3, 0.06, Vector3(26, 0, 10)]]
	for i in shards.size():
		var spec: Array = shards[i]
		var shard := Node3D.new()
		shard.name = "Shard%d" % i
		shard.position = spec[0]
		shard.rotation_degrees = spec[3]
		_root.add_child(shard)
		var length: float = spec[1]
		var radius: float = spec[2]
		var mat := glass if i % 2 == 0 else deep
		_mesh("Prism", _cyl(radius, radius * 0.9, length * 0.78, 6), mat, Vector3(0, length * 0.39, 0), Vector3.ZERO, shard)
		_mesh("Tip", _cyl(0.0, radius, length * 0.22, 6), mat, Vector3(0, length * 0.89, 0), Vector3.ZERO, shard)
	var rubble := _model(KD + "rubble_large.gltf.glb", "Bedrock", Vector3(0.05, 0.03, 0.02), 1.0, 60.0)
	_fit_height(rubble, 0.12, 0.04)
	var light := OmniLight3D.new()
	light.name = "CrystalGlow"
	light.light_color = Color("8fa2ff")
	light.light_energy = 0.9
	light.omni_range = 1.3
	light.position = Vector3(0, 0.5, 0.15)
	_root.add_child(light)


func _build_portal() -> void:
	var arch := _model(HB + "arch.gltf", "Arch", Vector3.ZERO, 1.0, 0.0)
	_fit_height(arch, 1.75, 0.05)
	_mesh("Step", _box(Vector3(1.85, 0.05, 0.5)), _mat(STONE_DARK, 0.9), Vector3(0, 0.025, 0))
	var swirl := ShaderMaterial.new()
	swirl.shader = PORTAL_SHADER
	var quad := QuadMesh.new()
	quad.size = Vector2(1.04, 1.4)
	var face := _mesh("Rift", quad, swirl, Vector3(0, 0.78, 0.0))
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var light := OmniLight3D.new()
	light.name = "RiftGlow"
	light.light_color = Color("9a6bff")
	light.light_energy = 1.1
	light.omni_range = 1.6
	light.position = Vector3(0, 0.8, 0.35)
	light.set_meta("openui_flicker", true)
	_root.add_child(light)


func _build_cart() -> void:
	var wood := _mat(WOOD, 0.85)
	var dark := _mat(WOOD_DARK, 0.85)
	_mesh("Bed", _box(Vector3(0.95, 0.06, 0.6)), wood, Vector3(0, 0.36, 0))
	for z in [-0.29, 0.29]:
		_mesh("Side", _box(Vector3(0.95, 0.16, 0.04)), dark, Vector3(0, 0.46, z))
	_mesh("Tail", _box(Vector3(0.04, 0.16, 0.6)), dark, Vector3(-0.46, 0.46, 0))
	for z in [-0.18, 0.18]:
		_mesh("Shaft", _box(Vector3(0.7, 0.035, 0.035)), dark, Vector3(0.8, 0.3, z), Vector3(0, 0, -12))
	for z in [-0.35, 0.35]:
		var wheel := Node3D.new()
		wheel.name = "Wheel"
		wheel.position = Vector3(-0.05, 0.25, z)
		_root.add_child(wheel)
		_mesh("Rim", _cyl(0.25, 0.25, 0.05, 12), dark, Vector3.ZERO, Vector3(90, 0, 0), wheel)
		_mesh("Tread", _cyl(0.21, 0.21, 0.055, 12), wood, Vector3.ZERO, Vector3(90, 0, 0), wheel)
		_mesh("Hub", _cyl(0.05, 0.05, 0.09, 8), _mat(IRON, 0.5), Vector3.ZERO, Vector3(90, 0, 0), wheel)
		for k in 3:
			_mesh("Spoke%d" % k, _box(Vector3(0.03, 0.4, 0.06)), dark, Vector3(0, 0, 0.002 * k), Vector3(0, 0, 60.0 * k), wheel)
	var barrel := _model(KD + "barrel_small.gltf.glb", "Cargo", Vector3(-0.2, 0.39, 0.0), 1.0, 30.0)
	_fit_height(barrel, 0.32, 0.39)
	var crate := _model(KD + "box_large.gltf.glb", "Box", Vector3(0.22, 0.39, 0.05), 1.0, -12.0)
	_fit_height(crate, 0.26, 0.39)


func _build_barrel() -> void:
	var barrel := _model(KD + "barrel_large.gltf.glb", "Barrel", Vector3(-0.06, 0, 0), 1.0, 15.0)
	_fit_height(barrel, 0.58, 0.0)
	var small := _model(KD + "barrel_small.gltf.glb", "Keg", Vector3(0.3, 0, 0.16), 1.0, -30.0)
	_fit_height(small, 0.3, 0.0)


func _build_crate() -> void:
	var crates := _model(KD + "crates_stacked.gltf.glb", "Crates", Vector3.ZERO, 1.0, -15.0)
	_fit_height(crates, 0.7, 0.0)


func _build_banner() -> void:
	_base(0.32, 0.3)
	var post := _model(HB + "post.gltf", "Post", Vector3(0, 0, 0), 1.0, 90.0)
	_fit_height(post, 1.58, 0.05)
	var box := _bounds(post)
	var banner := _model(KD + "banner_thin_red.gltf.glb", "Banner", Vector3.ZERO, 1.0, 0.0)
	_fit_height(banner, 0.95, 0.0)
	var b := _bounds(banner)
	# hang it from the end of the gallows arm
	banner.position += Vector3(box.end.x - 0.12 - b.get_center().x, box.end.y - 0.1 - b.end.y, -b.get_center().z)


func _build_signpost() -> void:
	_base(0.3, 0.28)
	var wood := _mat(WOOD, 0.85)
	var dark := _mat(WOOD_DARK, 0.85)
	_mesh("Post", _box(Vector3(0.08, 1.15, 0.08)), dark, Vector3(0, 0.62, 0))
	_mesh("Cap", _cyl(0.0, 0.07, 0.08, 4), dark, Vector3(0, 1.23, 0), Vector3(0, 45, 0))
	var boards := [[1.02, 1.0, 14.0], [0.82, -1.0, -10.0], [0.62, 1.0, -28.0]]
	for i in boards.size():
		var spec: Array = boards[i]
		var arm := Node3D.new()
		arm.name = "Arrow%d" % i
		arm.position = Vector3(0, spec[0], 0)
		arm.rotation_degrees = Vector3(0, spec[2], 0)
		_root.add_child(arm)
		var dir: float = spec[1]
		var length := 0.5 if i < 2 else 0.38
		_mesh("Board", _box(Vector3(length, 0.12, 0.035)), wood, Vector3(dir * (length * 0.5 + 0.02), 0, 0.05), Vector3.ZERO, arm)
		var tip := PrismMesh.new()
		tip.size = Vector3(0.12, 0.1, 0.035)
		_mesh("Point", tip, wood, Vector3(dir * (length + 0.065), 0, 0.05), Vector3(0, 0, -90.0 * dir), arm)
		_mesh("Letters", _box(Vector3(length * 0.6, 0.018, 0.004)), _mat(Color("2a1d14"), 0.9), Vector3(dir * (length * 0.5 + 0.02), 0.0, 0.07), Vector3.ZERO, arm)


func _build_bridge() -> void:
	var deck_mat_scene := KD + "floor_wood_large.gltf.glb"
	var dark := _mat(WOOD_DARK, 0.85)
	var stone := _mat(STONE, 0.9)
	var top := 0.42
	var ramp := 0.78
	var middle := 1.0
	var width := 0.62
	var angle := atan2(top, ramp)
	var slope := Vector2(ramp, top).length()
	# deck: KayKit plank floor tiles, one flat span and two ramps
	var spans := [[Vector3(0, top, 0), 0.0, middle], [Vector3(-(middle * 0.5 + ramp * 0.5), top * 0.5, 0), angle, slope], [Vector3(middle * 0.5 + ramp * 0.5, top * 0.5, 0), -angle, slope]]
	for i in spans.size():
		var spec: Array = spans[i]
		var holder := Node3D.new()
		holder.name = ["Span", "RampLeft", "RampRight"][i]
		holder.position = spec[0]
		holder.rotation.z = spec[1]
		_root.add_child(holder)
		var deck := _model(deck_mat_scene, "Deck", Vector3(0, -0.03, 0), 1.0, 0.0, holder)
		var box := _bounds(deck)
		deck.scale = Vector3(float(spec[2]) / box.size.x, 0.4, width / box.size.z)
	# stone piers under the span
	for x in [-middle * 0.5 + 0.08, middle * 0.5 - 0.08]:
		_mesh("Pier", _box(Vector3(0.16, top - 0.02, width + 0.06)), stone, Vector3(x, (top - 0.02) * 0.5, 0))
		_mesh("PierCap", _box(Vector3(0.2, 0.04, width + 0.1)), _mat(STONE_DARK, 0.9), Vector3(x, top - 0.04, 0))
	# railings: posts along both edges and a rail following the deck
	for z in [-width * 0.5 + 0.02, width * 0.5 - 0.02]:
		var xs := [-(middle * 0.5 + ramp) + 0.06, -(middle * 0.5), 0.0, middle * 0.5, middle * 0.5 + ramp - 0.06]
		for x in xs:
			var y := _deck_height(x, top, ramp, middle)
			_mesh("RailPost", _box(Vector3(0.045, 0.26, 0.045)), dark, Vector3(x, y + 0.13, z))
		for i in xs.size() - 1:
			var a := Vector3(xs[i], _deck_height(xs[i], top, ramp, middle) + 0.24, z)
			var b := Vector3(xs[i + 1], _deck_height(xs[i + 1], top, ramp, middle) + 0.24, z)
			var rail := _mesh("Rail", _box(Vector3(a.distance_to(b) + 0.04, 0.035, 0.035)), _mat(WOOD, 0.85), (a + b) * 0.5)
			rail.rotation.z = atan2(b.y - a.y, b.x - a.x)


func _deck_height(x: float, top: float, ramp: float, middle: float) -> float:
	var d := absf(x) - middle * 0.5
	if d <= 0.0: return top + 0.01
	return top * clampf(1.0 - d / ramp, 0.0, 1.0) + 0.01


func _build_river() -> void:
	var water := ShaderMaterial.new()
	water.shader = WATER_SHADER
	var plane := PlaneMesh.new()
	plane.size = Vector2(5.6, 0.7)
	plane.subdivide_width = 24
	var surface := _mesh("Water", plane, water, Vector3(0, 0.012, 0))
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	# stones and reed clumps along both banks, thinning out toward the faded ends
	for i in 18:
		var x := rng.randf_range(-2.3, 2.3)
		var z := (0.36 + rng.randf_range(-0.03, 0.06)) * (1.0 if i % 2 == 0 else -1.0)
		var stone := _mesh("BankStone%d" % i, _rock(rng.randf_range(0.04, 0.08), rng.randf_range(0.04, 0.07), 5), _mat(STONE_DARK if i % 3 else STONE, 0.9), Vector3(x, 0.02, z), Vector3(0, rng.randf() * 180.0, 0))
		stone.scale.x = rng.randf_range(1.0, 1.6)
	for i in 8:
		var x := rng.randf_range(-2.0, 2.0)
		var z := (0.4 + rng.randf_range(0.0, 0.08)) * (1.0 if i % 2 == 1 else -1.0)
		var clump := Node3D.new()
		clump.name = "Reeds%d" % i
		clump.position = Vector3(x, 0.0, z)
		_root.add_child(clump)
		for j in 5:
			var h := rng.randf_range(0.18, 0.34)
			var blade := _mesh("Reed%d" % j, _cyl(0.0, 0.012, h, 4), _mat(REED if j % 2 else MOSS, 0.9), Vector3(rng.randf_range(-0.05, 0.05), h * 0.5, rng.randf_range(-0.04, 0.04)), Vector3(rng.randf_range(-14, 14), 0, rng.randf_range(-14, 14)), clump)
			if j == 2:
				_mesh("Head", _cyl(0.018, 0.018, 0.07, 5), _mat(Color("5a3a24"), 0.9), Vector3(blade.position.x, h + 0.02, blade.position.z), Vector3.ZERO, clump)

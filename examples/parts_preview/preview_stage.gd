extends RefCounted
## Warm tavern corner used by every part preview: plank table, stone wall, candle, barrels, depth of field.

const POLY := "res://assets/polyhaven/"
const DUNGEON := "res://assets/kaykit_dungeon/"
const ITEMS := "res://assets/kaykit_adventurers/items/"
const TABLE_TOP := 0.62


static func tex(path: String) -> Texture2D:
	return load(path) as Texture2D


static func pbr(folder: String, base: String, uv: Vector3, tint := Color.WHITE, rough := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex("%s%s/textures/%s_diff_1k.jpg" % [POLY, folder, base])
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = tex("%s%s/textures/%s_nor_gl_1k.jpg" % [POLY, folder, base])
	m.roughness = rough
	m.uv1_scale = uv
	m.uv1_triplanar = true
	m.uv1_triplanar_sharpness = 4.0
	return m


static func model(root: Node3D, path: String, pos: Vector3, yaw := 0.0, scale := 1.0) -> Node3D:
	var packed := load(path) as PackedScene
	var node := packed.instantiate() as Node3D
	node.position = pos
	node.rotation.y = yaw
	node.scale = Vector3.ONE * scale
	root.add_child(node)
	return node


static func box(root: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	root.add_child(mi)
	return mi


static func build(root: Node3D, opts := {}) -> Dictionary:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("120c0b")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("9a8672")
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_white = 6.0
	e.glow_enabled = true
	e.glow_intensity = 0.75
	e.glow_bloom = 0.1
	e.glow_hdr_threshold = 1.1
	e.fog_enabled = true
	e.fog_light_color = Color("4a2e1d")
	e.fog_density = 0.035
	e.ssao_enabled = true
	e.ssao_radius = 0.6
	e.ssao_intensity = 1.6
	e.adjustment_enabled = true
	e.adjustment_saturation = 0.85
	e.adjustment_contrast = 1.06
	env.environment = e
	var attrs := CameraAttributesPractical.new()
	attrs.dof_blur_far_enabled = opts.get("dof", true)
	attrs.dof_blur_far_distance = 3.2
	attrs.dof_blur_far_transition = 2.2
	attrs.dof_blur_amount = 0.07
	env.camera_attributes = attrs
	root.add_child(env)

	var camera := Camera3D.new()
	camera.current = true
	camera.fov = 40.0
	root.add_child(camera)

	# Floor, wall and table.
	var floor_mat := pbr("oak_wood_planks", "oak_wood_planks", Vector3(0.8, 0.8, 0.8), opts.get("floor_tint", Color("6d6560")))
	box(root, Vector3(0, -0.05, -0.5), Vector3(9, 0.1, 8), floor_mat)
	var wall_mat := pbr("medieval_wall_01", "medieval_wall_01", Vector3(0.55, 0.55, 0.55), opts.get("wall_tint", Color("958d86")))
	box(root, Vector3(0, 1.6, -2.55), Vector3(9, 3.4, 0.2), wall_mat)
	var wood := pbr("oak_wood_planks", "oak_wood_planks", Vector3(1.3, 1.3, 1.3), Color("8f8276"), 0.8)
	var dark_wood := pbr("oak_wood_planks", "oak_wood_planks", Vector3(1.1, 1.1, 1.1), Color("5c4e44"), 0.85)
	var with_table: bool = opts.get("table", true)
	if with_table:
		box(root, Vector3(0, TABLE_TOP - 0.045, 0), Vector3(3.3, 0.09, 1.7), wood)
		box(root, Vector3(0, TABLE_TOP - 0.11, 0.0), Vector3(3.1, 0.07, 1.5), dark_wood)
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				box(root, Vector3(sx * 1.4, (TABLE_TOP - 0.1) * 0.5, sz * 0.68), Vector3(0.14, TABLE_TOP - 0.1, 0.14), dark_wood)

	# Backdrop: barrels, crates, shelves and a torch give the frame a tavern silhouette.
	if opts.get("clutter", true):
		model(root, DUNGEON + "barrel_large.gltf.glb", Vector3(-2.35, 0, -1.75), 0.4, 0.55)
		model(root, DUNGEON + "barrel_large.gltf.glb", Vector3(-1.45, 0, -2.05), 1.2, 0.5)
		model(root, DUNGEON + "keg.gltf.glb", Vector3(2.2, 0, -1.9), 2.4, 0.5)
		model(root, DUNGEON + "crates_stacked.gltf.glb", Vector3(2.9, 0, -1.55), -0.5, 0.5)
	if opts.get("shelves", true):
		model(root, DUNGEON + "shelves.gltf.glb", Vector3(0.1, 0.55, -2.4), 0.0, 1.0)
	if opts.get("clutter", true): model(root, DUNGEON + "chair.gltf.glb", Vector3(-1.0, 0, 1.35), 3.4, 0.7)
	var torch := model(root, DUNGEON + "torch_mounted.gltf.glb", Vector3(-1.2, 1.7, -2.42), 0.0, 1.0)
	var torch_light := OmniLight3D.new()
	torch_light.light_color = Color("ff9a4a")
	torch_light.light_energy = 1.6
	torch_light.omni_range = 4.5
	torch_light.position = Vector3(-1.2, 2.1, -2.05)
	root.add_child(torch_light)
	torch.visible = true

	# Props that sit on the table edges, never inside the camera's hero area.
	if with_table and opts.get("props", true):
		model(root, DUNGEON + "candle_lit.gltf.glb", Vector3(1.28, TABLE_TOP, -0.42), 0.0, 0.2)
		model(root, ITEMS + "mug_full.gltf", Vector3(-1.38, TABLE_TOP + 0.08, -0.5), 0.5, 0.2)
		model(root, DUNGEON + "bottle_A_brown.gltf.glb", Vector3(-1.2, TABLE_TOP, -0.66), 0.0, 0.22)
		model(root, DUNGEON + "coin.gltf.glb", Vector3(1.05, TABLE_TOP + 0.01, 0.52), 0.7, 0.35)
		model(root, DUNGEON + "coin.gltf.glb", Vector3(1.16, TABLE_TOP + 0.01, 0.46), 0.2, 0.35)

	# Lights: warm key from upper left, candle on the table, cool kicker from behind.
	var key := DirectionalLight3D.new()
	key.light_color = Color("ffe2c4")
	key.light_energy = 1.0
	key.rotation_degrees = Vector3(-52, -28, 0)
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 9.0
	key.shadow_blur = 1.6
	root.add_child(key)
	var candle := OmniLight3D.new()
	candle.light_color = Color("ffa24f")
	candle.light_energy = 1.6
	candle.omni_range = 3.2
	candle.position = Vector3(1.28, TABLE_TOP + 0.3, -0.42)
	candle.shadow_enabled = true
	candle.shadow_blur = 1.5
	root.add_child(candle)
	var kicker := OmniLight3D.new()
	kicker.light_color = Color("7f95d8")
	kicker.light_energy = 0.7
	kicker.omni_range = 5.0
	kicker.position = Vector3(-1.9, 1.6, 1.4)
	root.add_child(kicker)

	return {"camera": camera, "table_height": TABLE_TOP, "env": e, "key": key, "candle": candle, "kicker": kicker, "torch_light": torch_light}


## Aim the camera at `target` from `dist` away at pitch (degrees, positive looks down) and yaw (degrees).
static func frame(camera: Camera3D, target: Vector3, dist: float, pitch := 24.0, yaw := 0.0, fov := 40.0) -> void:
	camera.fov = fov
	var basis := Basis.from_euler(Vector3(-deg_to_rad(pitch), deg_to_rad(yaw), 0.0))
	camera.position = target + basis * Vector3(0, 0, dist)
	camera.basis = basis

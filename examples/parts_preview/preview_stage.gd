extends RefCounted


static func build(root: Node3D) -> Dictionary:
	var env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("181116")
	environment.ambient_light_color = Color("a78664")
	environment.ambient_light_energy = 0.4
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.glow_enabled = true
	environment.glow_strength = 0.55
	env.environment = environment
	root.add_child(env)

	var camera := Camera3D.new()
	camera.current = true
	camera.fov = 43.0
	camera.position = Vector3(0.0, 1.55, 2.95)
	camera.rotation_degrees = Vector3(-22.0, 0.0, 0.0)
	root.add_child(camera)

	var key := DirectionalLight3D.new()
	key.light_energy = 2.1
	key.light_color = Color("ffd9b2")
	key.rotation_degrees = Vector3(-48, 25, 0)
	key.shadow_enabled = true
	root.add_child(key)

	var rim := OmniLight3D.new()
	rim.position = Vector3(-1.5, 1.4, -1.4)
	rim.light_color = Color("8fa6ff")
	rim.light_energy = 0.9
	rim.omni_range = 6.0
	root.add_child(rim)

	var warm := OmniLight3D.new()
	warm.position = Vector3(1.4, 1.0, 1.0)
	warm.light_color = Color("ffbe7e")
	warm.light_energy = 1.6
	warm.omni_range = 5.5
	root.add_child(warm)

	var floor := MeshInstance3D.new()
	var floor_mesh := BoxMesh.new()
	floor_mesh.size = Vector3(5.0, 0.08, 5.0)
	floor.mesh = floor_mesh
	floor.position = Vector3(0, -0.04, 0)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color("3b2b22")
	floor_mat.roughness = 0.93
	floor.material_override = floor_mat
	root.add_child(floor)

	var wall := MeshInstance3D.new()
	var wall_mesh := BoxMesh.new()
	wall_mesh.size = Vector3(4.8, 2.6, 0.08)
	wall.mesh = wall_mesh
	wall.position = Vector3(0, 1.26, -1.65)
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color("2d1f29")
	wall_mat.roughness = 0.88
	wall.material_override = wall_mat
	root.add_child(wall)

	var table := MeshInstance3D.new()
	var table_mesh := BoxMesh.new()
	table_mesh.size = Vector3(2.3, 0.1, 1.38)
	table.mesh = table_mesh
	table.position = Vector3(0, 0.55, 0)
	var table_mat := StandardMaterial3D.new()
	table_mat.albedo_color = Color("6d4b33")
	table_mat.roughness = 0.82
	table.material_override = table_mat
	root.add_child(table)

	return {
		"camera": camera,
		"table_height": 0.61,
	}

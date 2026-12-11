extends SceneTree
## Renders isometric card thumbnails of Kenney's CC0 city structures for the City Advisor panel.
## Run inside the Starter-Kit-City-Builder clone (needs a renderer, e.g. under xvfb):
##   $GODOT --path <clone> --rendering-method forward_plus --audio-driver Dummy -s <this file> -- <out dir>

const MODELS := ["building-small-a", "building-small-b", "building-small-c", "building-small-d", "building-garage", "pavement-fountain", "grass-trees-tall", "road-straight-lightposts"]
const SIZE := Vector2i(640, 512)
const OUT_SIZE := Vector2i(320, 256)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir := args[0] if args.size() > 0 else "/tmp"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var viewport := SubViewport.new()
	viewport.size = SIZE
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("dfe3f2")
	environment.ambient_light_energy = 0.9
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world_env := WorldEnvironment.new()
	world_env.environment = environment
	viewport.add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	viewport.add_child(sun)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.55
	viewport.add_child(camera)
	var pivot := Node3D.new()
	viewport.add_child(pivot)
	for model_name in MODELS:
		for child in pivot.get_children(): child.free()
		var model := (load("res://models/%s.glb" % model_name) as PackedScene).instantiate() as Node3D
		pivot.add_child(model)
		model.position = Vector3(-0.5, 0, -0.5)
		var height := _height(model)
		var focus := Vector3(0, height * 0.5, 0)
		camera.size = 2.0 + height * 1.1
		camera.position = focus + Vector3(1, 0.95, 1).normalized() * 10.0
		camera.look_at(focus, Vector3.UP)
		for i in 4: await process_frame
		await RenderingServer.frame_post_draw
		var image := _fit(viewport.get_texture().get_image())
		image.save_png("%s/%s.png" % [out_dir, model_name])
		print("THUMB ", model_name)
	quit()


func _height(node: Node) -> float:
	var top := 0.0
	if node is MeshInstance3D:
		var mesh_node := node as MeshInstance3D
		var box := mesh_node.global_transform * mesh_node.get_aabb()
		top = box.end.y
	for child in node.get_children(): top = maxf(top, _height(child))
	return top


## Crops to the opaque pixels and centers them on an OUT_SIZE canvas with a small margin.
func _fit(source: Image) -> Image:
	var used := source.get_used_rect()
	var cropped := source.get_region(used)
	var room := Vector2(OUT_SIZE) * 0.9
	var factor := minf(room.x / used.size.x, room.y / used.size.y)
	cropped.resize(maxi(1, roundi(used.size.x * factor)), maxi(1, roundi(used.size.y * factor)), Image.INTERPOLATE_LANCZOS)
	var result := Image.create(OUT_SIZE.x, OUT_SIZE.y, false, Image.FORMAT_RGBA8)
	result.blit_rect(cropped, Rect2i(Vector2i.ZERO, cropped.get_size()), (OUT_SIZE - cropped.get_size()) / 2)
	return result

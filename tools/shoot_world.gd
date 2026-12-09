# Usage: xvfb-run -a -s "-screen 0 1920x1080x24" $GODOT --path . --rendering-method gl_compatibility -s tools/shoot_world.gd
extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/shots"))
	var scene := (load("res://examples/tavern_3d/tavern.tscn") as PackedScene).instantiate()
	scene.force_replay = true
	root.add_child(scene)
	await create_timer(0.6).timeout
	var player: TavernPlayer = scene.player
	var world_shop: TavernWorldShop = scene.world_shop
	player.release_mouse()
	player.frozen = true
	world_shop.view.interactor.set_physics_process(false)
	world_shop.view.interactor.focus_part(null)
	player.position = Vector3(2.65, 0, 0.10)
	player.camera.fov = 57.0
	player.look_at_point(Vector3(3.35, 1.38, -2.05))
	scene.talk_to(scene.brom, "What do you have for sale?")
	await world_shop.answered
	await create_timer(0.2).timeout
	await _snap("/tmp/world-buy-before.png")
	world_shop.view.activate("sword")
	await create_timer(0.14).timeout
	await _snap("res://docs/shots/world-buy.png")
	await create_timer(0.75).timeout
	await _snap("/tmp/world-followup-before.png")
	scene.talk_to(scene.brom, "Only what I can afford")
	await world_shop.answered
	await create_timer(0.42).timeout
	await _snap("res://docs/shots/world-followup.png")
	player.position = Vector3(-1.25, 0, -0.25)
	player.look_at_point(Vector3(-3.45, 0.95, -3.15))
	scene.talk_to(scene.mara, "What work do you have for me?")
	await scene.board.answered
	await create_timer(0.2).timeout
	await _snap("/tmp/world-accept-before.png")
	_button(scene.board, "Accept").pressed.emit()
	await create_timer(0.3).timeout
	await _snap("res://docs/shots/world-accept.png")
	quit()


func _button(surface: TavernSurface, label: String) -> Button:
	for node in surface.view.find_children("*", "Button", true, false):
		if (node as Button).text == label and not (node as Button).disabled: return node as Button
	return null


func _snap(path: String) -> void:
	await process_frame
	var image := root.get_texture().get_image()
	if image.get_width() != 1280: image.resize(1280, roundi(1280.0 * image.get_height() / image.get_width()), Image.INTERPOLATE_LANCZOS)
	image.save_png(path)
	print("shot: " + path)

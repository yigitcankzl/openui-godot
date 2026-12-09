# Usage: xvfb-run ... godot --path . --resolution 1920x1080 -s tools/shoot_tavern_style.gd
extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _snap(file: String) -> void:
	await process_frame
	var image := root.get_texture().get_image()
	image.resize(1280, 720, Image.INTERPOLATE_LANCZOS)
	image.save_png("res://docs/shots/" + file)
	print("shot: " + file)


func _until_idle(surface: TavernSurface) -> void:
	var deadline := Time.get_ticks_msec() + 20000
	while (surface.busy or surface.client.is_active()) and Time.get_ticks_msec() < deadline: await process_frame
	await create_timer(0.45).timeout


func _run() -> void:
	var scene := (load("res://examples/tavern_3d/tavern.tscn") as PackedScene).instantiate()
	scene.force_replay = true
	root.add_child(scene)
	await create_timer(0.5).timeout
	var player: TavernPlayer = scene.player
	player.release_mouse()
	player.position = Vector3(-2.6, 0, -1.5)
	player.look_at_point(Vector3(-2.9, 1.05, -3.65))
	scene.talk_to(scene.mara, "What work do you have for me?")
	await create_timer(2.2).timeout
	await _snap("tavern-style-board-stream.png")
	await _until_idle(scene.board)
	await _snap("tavern-style-board.png")
	player.position = Vector3(3.0, 0, -0.7)
	player.look_at_point(Vector3(3.0, 1.45, -2.45))
	scene.talk_to(scene.brom, "What do you have for sale?")
	await _until_idle(scene.shop)
	for node in scene.shop.view.find_children("*", "Button", true, false):
		if (node as Button).text == "Buy":
			(node as Button).pressed.emit()
			break
	await create_timer(0.1).timeout
	await _snap("tavern-style-shop-buy.png")
	quit()

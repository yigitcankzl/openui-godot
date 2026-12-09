# Art review sheet: forward_plus and gl_compatibility both use this deterministic layout.
extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _snap(file: String) -> void:
	await create_timer(0.45).timeout
	await process_frame
	var image := root.get_texture().get_image()
	image.resize(1280, 720, Image.INTERPOLATE_LANCZOS)
	image.save_png("res://docs/shots/" + file)
	print("art shot: " + file)

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/shots"))
	var scene := (load("res://examples/tavern_3d/tavern.tscn") as PackedScene).instantiate()
	scene.force_replay = true
	root.add_child(scene)
	await create_timer(0.6).timeout
	var player: TavernPlayer = scene.player
	player.release_mouse()
	player.position = Vector3(0.45, 0, 3.9)
	player.look_at_point(Vector3(0.0, 1.15, -1.6))
	scene._xray.set_active(false)
	await _snap("art-before.png")
	await _snap("art-wide-room.png")
	player.position = Vector3(-1.55, 0, -1.55)
	player.look_at_point(Vector3(-1.5, 1.05, -3.35))
	scene.talk_to(scene.mara, "What work do you have for me?")
	await scene.board.answered
	scene._xray.set_active(false)
	await _snap("art-mara-close.png")
	player.position = Vector3(-1.2, 0, -1.7)
	player.look_at_point(Vector3(-3.0, 1.0, -3.7))
	await _snap("art-board.png")
	player.position = Vector3(4.6, 0, -1.15)
	player.look_at_point(Vector3(4.45, 1.2, -3.35))
	scene.talk_to(scene.brom, "What do you have for sale?")
	await scene.shop.answered
	scene._xray.set_active(false)
	await _snap("art-brom-close.png")
	player.position = Vector3(3.0, 0, -0.7)
	player.look_at_point(Vector3(3.0, 1.48, -2.42))
	await _snap("art-shop.png")
	var buy: Button
	for node in scene.shop.view.find_children("*", "Button", true, false):
		if (node as Button).text == "Buy": buy = node as Button; break
	if buy != null: buy.pressed.emit()
	await _snap("art-buy-moment.png")
	quit()

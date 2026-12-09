# Usage: godot --path . --rendering-method forward_plus -s tools/shoot_tavern.gd
# Drives the tavern (replay mode) and saves screenshots to docs/shots/.
extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _snap(file: String) -> void:
	await create_timer(0.6).timeout
	await process_frame
	root.get_texture().get_image().save_png("res://docs/shots/" + file)
	print("shot: " + file)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/shots"))
	var scene := (load("res://examples/tavern_3d/tavern.tscn") as PackedScene).instantiate()
	scene.force_replay = true
	root.add_child(scene)
	await create_timer(0.5).timeout
	var player: TavernPlayer = scene.player
	player.release_mouse()
	player.position = Vector3(-2.3, 0, -1.4)
	player.look_at_point(Vector3(-2.95, 1.1, -3.5))
	scene.talk_to(scene.mara, "What work do you have for me?")
	await create_timer(3.0).timeout
	await _snap("tavern-board.png")
	player.position = Vector3(3.0, 0, -0.7)
	player.look_at_point(Vector3(3.0, 1.45, -2.45))
	scene.talk_to(scene.brom, "What do you have for sale?")
	await create_timer(3.0).timeout
	await _snap("tavern-shop.png")
	scene.state.buy("iron_sword")
	await create_timer(0.5).timeout
	await _snap("tavern-shop-bought.png")
	for node in scene.shop.view.find_children("*", "Button", true, false):
		if (node as Button).text == "Buy":
			scene.shop.hover((node as Button).get_global_rect().get_center())
			break
	await _snap("tavern-hover.png")
	scene.shop.unhover()
	player.position = Vector3(-1.0, 0, 1.6)
	player.look_at_point(Vector3(-4.0, 1.0, -2.6))
	scene.state.accept("rats_cellar")
	await create_timer(0.8).timeout
	await _snap("tavern-marker.png")
	player.position = Vector3(0.4, 0, 3.8)
	player.look_at_point(Vector3(0.5, 1.4, -3.0))
	await _snap("tavern-room.png")
	quit()

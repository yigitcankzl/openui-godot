extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var scene := (load("res://examples/adventure/adventure.tscn") as PackedScene).instantiate() as AdventureScene
	scene.force_replay = true
	scene.auto_begin = false
	root.add_child(scene)
	scene.gm.begin()
	while scene.gm.client.is_active(): await process_frame
	await process_frame
	scene._open_free_prompt()
	scene._prompt_input.text = "a merchant on the bridge sells poisoned wine"
	await create_timer(0.35).timeout
	var image := root.get_texture().get_image()
	if image.get_width() != 1280: image.resize(1280, roundi(1280.0 * image.get_height() / image.get_width()), Image.INTERPOLATE_LANCZOS)
	image.save_png("res://docs/shots/freeprompt.png")
	print("shot: freeprompt.png")
	quit()

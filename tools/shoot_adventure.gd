extends SceneTree

var scene: AdventureScene


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/shots"))
	scene = (load("res://examples/adventure/adventure.tscn") as PackedScene).instantiate() as AdventureScene
	scene.force_replay = true
	root.add_child(scene)
	await _until_idle(1)
	await _settle()
	await _snap("res://docs/shots/adv-1-map.png")

	scene.view.activate("old_keep")
	await _until_idle(2)
	await _settle()
	await _snap("res://docs/shots/adv-2-ambush.png")

	scene.view.activate("dice")
	await _until_idle(3, 6000)
	await _settle()
	await _snap("res://docs/shots/adv-3-victory.png")

	scene.view.activate("dice")
	await _until_idle(4, 6000)
	await _settle()
	await _snap("res://docs/shots/adv-4-loot.png")

	scene.view.activate("relic")
	await _until_idle(5)
	await _settle()
	await _snap("res://docs/shots/adv-5-quest.png")
	scene.view.activate("quest_note")
	await _frames(12)
	quit()


func _until_idle(expected: int, timeout_ms := 4500) -> void:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if scene.gm.beat == expected and not scene.gm.client.is_active() and not scene.gm.session.current_program.is_empty():
			await process_frame
			return
		await process_frame


func _settle() -> void:
	await _frames(42)


func _frames(count: int) -> void:
	for _i in count: await process_frame


func _snap(path: String) -> void:
	await process_frame
	var image := root.get_texture().get_image()
	if image.get_width() != 1280: image.resize(1280, roundi(1280.0 * image.get_height() / image.get_width()), Image.INTERPOLATE_LANCZOS)
	image.save_png(path)
	print("shot: " + path)

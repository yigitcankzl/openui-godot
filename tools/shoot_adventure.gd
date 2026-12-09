extends SceneTree
## Renders the five story beats (plus mid-action "-b" moments) of the adventure scene.
## ADV_OUT overrides the output directory; the default writes docs/shots.

var scene: AdventureScene
var out := "res://docs/shots/"
var rendered := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if OS.get_environment("ADV_OUT") != "": out = OS.get_environment("ADV_OUT").path_join("")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	scene = (load("res://examples/adventure/adventure.tscn") as PackedScene).instantiate() as AdventureScene
	scene.force_replay = true
	root.add_child(scene)
	scene.gm.beat_rendered.connect(func(n: int) -> void: rendered = n)
	scene.gm.failed.connect(func(m: String) -> void: print("FAILED ", m))
	await _until_idle(1)
	await _wait(450)
	await _snap("adv-1b-unroll.png")
	await _wait(2600)
	await _snap("adv-1-map.png")

	scene.view.activate("old_keep")
	await _until_idle(2)
	await _wait(700)
	await _snap("adv-2b-rise.png")
	await _wait(2600)
	await _snap("adv-2-ambush.png")

	scene.view.activate("dice")
	await _wait(900)
	await _snap("adv-3b-roll.png")
	await _until_idle(3)
	await _wait(2200)
	await _snap("adv-3-victory.png")

	scene.view.activate("dice")
	await _until_idle(4)
	await _wait(450)
	await _snap("adv-4b-fall.png")
	await _wait(2600)
	await _snap("adv-4-loot.png")

	scene.view.activate("relic")
	await _wait(350)
	await _snap("adv-5b-fly.png")
	await _until_idle(5)
	await _wait(500)
	await _snap("adv-5c-note.png")
	await _wait(2600)
	await _snap("adv-5-quest.png")
	scene.view.activate("quest_note")
	await _wait(300)
	quit()


func _until_idle(expected: int, timeout_ms := 9000) -> void:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if rendered >= expected and not scene.gm.client.is_active():
			await process_frame
			return
		await process_frame


func _wait(ms: int) -> void:
	var deadline := Time.get_ticks_msec() + ms
	while Time.get_ticks_msec() < deadline: await process_frame


func _snap(file: String) -> void:
	await process_frame
	var image := root.get_texture().get_image()
	if image.get_width() != 1280: image.resize(1280, roundi(1280.0 * image.get_height() / image.get_width()), Image.INTERPOLATE_LANCZOS)
	image.save_png(out + file)
	print("shot: " + file + " t " + str(Time.get_ticks_msec()) + " fps " + str(Engine.get_frames_per_second()) + " beat " + str(scene.gm.beat))

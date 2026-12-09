extends SceneTree
## Captures progressive timed-replay frames; every line and object comes from the
## selected .ouirec through the normal session/view streaming path.

var scene: AdventureScene
var enemy_count := 0
var dice_seen := false
var captured := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/shots"))
	scene = (load("res://examples/adventure/adventure.tscn") as PackedScene).instantiate() as AdventureScene
	scene.force_replay = true
	scene.auto_begin = false
	root.add_child(scene)
	scene._xray.set_active(true)
	# The product replays at the recording's original timing. Stretch only this
	# capture so each proof frame has a readable half-built statement.
	scene.gm.replay.timing_scale = 2.0
	scene.gm.begin("Offer three roads.")
	await _idle()
	if not _activate_old_keep():
		print("stream showcase: missing Old Keep choice")
		quit(1)
		return
	var start_deadline := Time.get_ticks_msec() + 5000
	while scene.gm._request_count < 2 and Time.get_ticks_msec() < start_deadline: await process_frame
	while scene.gm.client.is_active() and captured < 3:
		var enemies := 0
		var has_dice := false
		for key in scene.view._nodes:
			var node := scene.view.statement_node(str(key))
			if node == null: continue
			var type_name := str(node.get_meta("openui_type", ""))
			if type_name == "Enemy" and node.visible: enemies += 1
			elif type_name == "Dice" and node.visible: has_dice = true
		if captured == 0 and enemies >= 1: await _snap_after_frame("stream-overlay-1.png")
		elif captured == 1 and enemies >= 2: await _snap_after_frame("stream-overlay-2.png")
		elif captured == 2 and has_dice: await _snap_after_frame("stream-overlay-3.png")
		await process_frame
	if captured < 3:
		print("stream showcase: stream ended after %d progressive shots" % captured)
		quit(1)
	else:
		quit()


func _activate_old_keep() -> bool:
	for key in scene.view._nodes:
		var node := scene.view.statement_node(str(key))
		if node != null and str(node.get_meta("openui_type", "")) == "ChoiceCard":
			var props: Dictionary = node.get_meta("openui_props", {})
			if str(props.get("label", "")).to_lower().contains("keep"):
				scene.view.activate(str(key))
				return true
	return false


func _idle() -> void:
	while scene.gm.client.is_active(): await process_frame
	await process_frame


func _snap_after_frame(file: String) -> void:
	await process_frame
	var image := root.get_texture().get_image()
	if image.get_width() != 1280: image.resize(1280, roundi(1280.0 * image.get_height() / image.get_width()), Image.INTERPOLATE_LANCZOS)
	image.save_png("res://docs/shots/" + file)
	captured += 1
	print("shot: " + file)

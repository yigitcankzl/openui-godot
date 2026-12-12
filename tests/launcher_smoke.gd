extends SceneTree

## The launcher builds without errors (desktop and web share it), leads with the themed
## adventure, shows all three theme snapshots, and every card opens an existing scene.


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failure := ""
	# The default window (1152x648) and 720p: every card, the Play stamp and the footer fit.
	for window in [Vector2i(1152, 648), Vector2i(1280, 720)]:
		failure += await _check(window)
	print("launcher smoke: " + ("OK" if failure.is_empty() else "FAIL " + failure))
	quit(0 if failure.is_empty() else 1)


func _check(window: Vector2i) -> String:
	root.size = window
	var launcher := (load("res://examples/launcher/launcher.tscn") as PackedScene).instantiate() as Control
	root.add_child(launcher)
	await process_frame
	await process_frame
	var failure := ""
	var buttons: Array = launcher.get("_buttons")
	if buttons.size() != 4: failure += "expected 4 demo cards; "
	elif not (buttons[0] as Button).has_focus(): failure += "the adventure card does not start focused; "
	for demo in launcher.get("DEMOS"):
		if not ResourceLoader.exists(str(demo.scene)): failure += "missing scene %s; " % demo.scene
	for entry in launcher.get("THEMES"):
		if not ResourceLoader.exists(str(entry.image)): failure += "missing snapshot %s; " % entry.image
	var text := ""
	for label in launcher.find_children("*", "Label", true, false): text += (label as Label).text + "\n"
	if not text.contains("One OpenUI program, three themes"): failure += "hero subtitle missing; "
	var bounds := Rect2(Vector2.ZERO, Vector2(window))
	for button in buttons:
		var rect := ((button as Button).get_parent() as Control).get_global_rect()
		if not bounds.encloses(rect): failure += "%s overflows the %s window (%s); " % [(button as Button).name, window, rect]
	for label in launcher.find_children("*", "Label", true, false):
		var line := label as Label
		if (line.text == "Play the adventure" or line.text.begins_with("Recorded model answers")) and not bounds.encloses(line.get_global_rect()):
			failure += "\"%s\" is clipped at %s (%s); " % [line.text.left(24), window, line.get_global_rect()]
	launcher.free()
	return failure

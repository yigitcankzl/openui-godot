extends SceneTree

## The launcher builds without errors (desktop and web share it), leads with the themed
## adventure, shows all three theme snapshots, and every card opens an existing scene.


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var launcher := (load("res://examples/launcher/launcher.tscn") as PackedScene).instantiate() as Control
	root.add_child(launcher)
	await process_frame
	await process_frame
	var failure := ""
	var buttons: Array = launcher.get("_buttons")
	if buttons.size() != 3: failure += "expected 3 demo cards; "
	elif not (buttons[0] as Button).has_focus(): failure += "the adventure card does not start focused; "
	for demo in launcher.get("DEMOS"):
		if not ResourceLoader.exists(str(demo.scene)): failure += "missing scene %s; " % demo.scene
	for entry in launcher.get("THEMES"):
		if not ResourceLoader.exists(str(entry.image)): failure += "missing snapshot %s; " % entry.image
	var text := ""
	for label in launcher.find_children("*", "Label", true, false): text += (label as Label).text + "\n"
	if not text.contains("One OpenUI program, three themes"): failure += "hero subtitle missing; "
	# the hero card and the side cards fit the 1280x720 window
	for button in buttons:
		var rect := ((button as Button).get_parent() as Control).get_global_rect()
		if rect.end.y > 720.0 or rect.end.x > 1280.0: failure += "%s overflows the window (%s); " % [(button as Button).name, rect]
	print("launcher smoke: " + ("OK" if failure.is_empty() else "FAIL " + failure))
	quit(0 if failure.is_empty() else 1)

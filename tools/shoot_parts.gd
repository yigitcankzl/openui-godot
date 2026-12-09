# Usage: xvfb-run -a -s "-screen 0 1280x720x24" $GODOT --path . --resolution 1280x720 -s tools/shoot_parts.gd -- note dice
# Renders each parts preview scene twice (rest state, then hover/activated state) to docs/shots/part-<name>-{1,2}.png.
extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _snap(file: String) -> void:
	await process_frame
	await process_frame
	var image := root.get_texture().get_image()
	image.save_png("res://docs/shots/" + file)
	print("shot: " + file)


func _run() -> void:
	var names := OS.get_cmdline_user_args()
	if names.is_empty():
		names = PackedStringArray(["note", "dice", "enemy", "map_table", "choice_card"])
	for part in names:
		var scene := (load("res://examples/parts_preview/%s_preview.tscn" % part) as PackedScene).instantiate()
		scene.set_meta("shoot", true)
		root.add_child(scene)
		await create_timer(1.6).timeout
		scene.call("shot_state", 1)
		await create_timer(float(scene.call("shot_delay", 1))).timeout
		await _snap("part-%s-1.png" % part)
		scene.call("shot_state", 2)
		await create_timer(float(scene.call("shot_delay", 2))).timeout
		await _snap("part-%s-2.png" % part)
		scene.queue_free()
		await process_frame
	quit(0)

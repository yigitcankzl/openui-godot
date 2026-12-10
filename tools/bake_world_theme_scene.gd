extends SceneTree

const WORLD_BAKER := preload("res://addons/openui/world3d/openui_world_baker.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var theme_id := str(args[0]) if not args.is_empty() else "paper"
	var out := str(args[1]) if args.size() > 1 else "res://baked/adventure_ambush_%s.tscn" % theme_id
	var scene := (load("res://examples/adventure/adventure.tscn") as PackedScene).instantiate() as AdventureScene
	scene.force_replay = true
	scene.auto_begin = false
	root.add_child(scene)
	await process_frame
	await process_frame
	var ambush := FileAccess.get_file_as_string("res://examples/adventure/recordings/beat-2.oui")
	if scene.view.set_program(ambush).get("errors", []).size() > 0:
		push_error("adventure ambush program did not parse")
		quit(1)
		return
	_check(scene.view.set_theme(theme_id, false), "theme could not be loaded: %s" % theme_id)
	await process_frame
	await process_frame
	await create_timer(2.5).timeout
	var result := WORLD_BAKER.save_view_to_path(scene.view, out, scene.bake_context())
	print("themed bake: ", JSON.stringify(result))
	quit(0 if result.get("status", "") == "ok" else 1)


func _check(condition: bool, message: String) -> void:
	if not condition: push_error(message)

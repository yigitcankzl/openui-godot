extends SceneTree
## Bakes the live adventure ambush beat (with table/floor scenery) to a .tscn.
## godot --path . --script tools/bake_adventure_scene.gd -- res://baked/adventure_ambush.tscn

const WORLD_BAKER := preload("res://addons/openui/world3d/openui_world_baker.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var out := "res://baked/adventure_ambush.tscn"
	var args := OS.get_cmdline_user_args()
	if not args.is_empty(): out = args[0]
	var scene := (load("res://examples/adventure/adventure.tscn") as PackedScene).instantiate() as AdventureScene
	scene.force_replay = true
	root.add_child(scene)
	var deadline := Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < deadline and not (scene.gm.beat == 1 and not scene.gm.client.is_active() and not scene.gm.session.current_program.is_empty()):
		await process_frame
	scene.view.activate("old_keep")
	deadline = Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < deadline and not (scene.gm.beat == 2 and not scene.gm.client.is_active() and not scene.gm.session.current_program.is_empty()):
		await process_frame
	await create_timer(2.5).timeout
	var result := WORLD_BAKER.save_view_to_path(scene.view, out, scene.bake_context())
	print("bake: ", JSON.stringify(result))
	if result.status == "ok":
		# Cross-check: load the .tscn fresh and compare every part's global position with the live view.
		var baked := (load(out) as PackedScene).instantiate() as Node3D
		root.add_child(baked)
		await process_frame
		var worst := 0.0
		var count := 0
		for node in baked.find_children("*", "Node3D", true, false):
			var id := str(node.get_meta("openui_statement_id", ""))
			var live := scene.view.statement_node(id) if not id.is_empty() else null
			if live == null: continue
			worst = maxf(worst, live.global_position.distance_to((node as Node3D).global_position))
			count += 1
		print("bake check: %d parts, max deviation %.4f" % [count, worst])
	quit(0 if result.status == "ok" else 1)

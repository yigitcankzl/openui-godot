extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/shots"))
	var scene := (load("res://examples/adventure/adventure.tscn") as PackedScene).instantiate() as AdventureScene
	scene.force_replay = true
	root.add_child(scene)
	await _until_idle(scene, 1)
	scene.view.activate("old_keep")
	await _until_idle(scene, 2)
	scene.focus_on("enemy_floor", {"zoom": 1.45})
	await create_timer(1.6).timeout
	var ashbone := scene.view.statement_node("ashbone")
	if ashbone != null:
		scene.view.interactor.focus_part(ashbone)
		scene._edit_overlay.open_focused()
	await create_timer(2.0).timeout  # let the CameraFocus glance finish so both shots share a camera
	await process_frame
	root.get_texture().get_image().save_png("res://docs/shots/edit-ingame-panel.png")
	scene._edit_overlay._ask_input.text = "make Ashbone stronger"
	scene._edit_overlay._submit_ask()
	await create_timer(1.2).timeout
	await process_frame
	root.get_texture().get_image().save_png("res://docs/shots/edit-ask-patch.png")
	quit()


func _until_idle(scene: AdventureScene, expected_beat: int, timeout_ms := 5000) -> void:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if scene.gm.beat == expected_beat and not scene.gm.client.is_active() and not scene.gm.session.current_program.is_empty():
			await process_frame
			return
		await process_frame

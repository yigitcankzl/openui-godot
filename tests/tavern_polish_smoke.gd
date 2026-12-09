extends SceneTree

var _failure := ""


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition: _failure += message + "; "


func _run() -> void:
	var scene := (load("res://examples/tavern_3d/tavern.tscn") as PackedScene).instantiate()
	scene.force_replay = true
	root.add_child(scene)
	for i in 5: await process_frame
	_check(not scene.mara.character.find_child("Knife", true, false).visible, "Mara knife visible")
	_check(scene.mara.find_child("InnkeeperMug", true, false) != null, "Mara mug missing")
	_check(scene.brom.position.x > 4.7, "Brom still behind sign")
	_check(int(ProjectSettings.get_setting("rendering/lights_and_shadows/positional_shadow/atlas_size")) >= 4096, "shadow atlas")
	_check(scene.feedback._journal.get_global_rect().position.x >= 0.0, "journal clipped")
	scene._xray.set_panel_side(true)
	scene._xray.set_active(true)
	await create_timer(0.4).timeout
	_check(bool(scene._xray._panel_on_right), "X-ray panel side state")
	scene.state.buy("iron_sword")
	await process_frame
	var held := scene.player.camera.get_node_or_null("HeldItem") as Node3D
	_check(held != null and held.scale.x < 0.5 and held.position.y < -0.35, "held item view-model scale: %s" % held)
	if _failure.is_empty():
		print("tavern polish: OK (loadout, composition, HUD, shadows, view-model)")
		quit()
	else:
		print("tavern polish: FAIL " + _failure)
		quit(1)

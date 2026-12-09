extends SceneTree

var _failure := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var scene := (load("res://examples/adventure/adventure.tscn") as PackedScene).instantiate() as AdventureScene
	scene.force_replay = true
	root.add_child(scene)
	await _until_idle(scene, 1)
	_check_beat(scene, ["map", "old_keep", "river", "mist_cave"])
	_check(scene.gm.is_replay(), "replay was not selected")
	_check(scene.view.find_children("*", "Panel", true, false).is_empty(), "a Control panel leaked into the world")

	# Beat 2 is reached by the same card activation a player uses in-world.
	scene.view.activate("old_keep")
	await _until_idle(scene, 2)
	_check(scene.state.location == "old_keep", "travel did not update location")
	_check_beat(scene, ["map", "ashbone", "graveguard", "dice"])

	# Dice physics owns the result. The test waits for its activated event through
	# the GM's next beat; it never advances the story on a timer.
	scene.view.activate("dice")
	await _until_idle(scene, 3, 6000)
	var wounded := int(scene.state.enemies["skeleton_a"].hp)
	_check(wounded < 8 and wounded > 0, "first dice result did not produce a partial hit")
	_check_beat(scene, ["ashbone", "graveguard", "dice"])

	scene.view.activate("dice")
	await _until_idle(scene, 4, 6000)
	_check(int(scene.state.enemies["skeleton_a"].hp) == 0, "second roll did not kill skeleton")
	_check_beat(scene, ["graveguard", "relic", "coins"])

	scene.view.activate("relic")
	await _until_idle(scene, 5)
	_check(scene.state.gold == 35, "loot did not raise gold")
	_check(scene.state.inventory.size() == 1, "loot item missing from inventory")
	_check_beat(scene, ["quest_note", "coins"])

	scene.view.activate("quest_note")
	await process_frame
	_check(scene.state.note_count == 1, "quest note was not accepted")
	_check(scene.view.find_children("*", "Panel", true, false).is_empty(), "a Control panel appeared during replay")
	if _failure.is_empty():
		print("adventure smoke: OK (location %s, hp %d, gold %d, inventory %d, notes %d)" % [scene.state.location, scene.state.enemies["skeleton_a"].hp, scene.state.gold, scene.state.inventory.size(), scene.state.note_count])
		quit(0)
	else:
		print("adventure smoke: FAIL " + _failure)
		quit(1)


func _check_beat(scene: AdventureScene, ids: Array[String]) -> void:
	_check(scene.view.rendered_node_count() >= ids.size(), "beat %d rendered too few world parts" % scene.gm.beat)
	for id in ids: _check(scene.view.statement_node(id) != null, "beat %d missing part %s" % [scene.gm.beat, id])
	_check(scene.view.find_children("*", "Panel", true, false).is_empty(), "beat %d rendered a Control panel" % scene.gm.beat)


func _check(condition: bool, message: String) -> void:
	if not condition: _failure += message + "; "


func _until_idle(scene: AdventureScene, expected_beat: int, timeout_ms := 4000) -> void:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if scene.gm.beat == expected_beat and not scene.gm.client.is_active() and not scene.gm.session.current_program.is_empty():
			await process_frame
			return
		await process_frame
	_failure += "timed out waiting for beat %d; " % expected_beat

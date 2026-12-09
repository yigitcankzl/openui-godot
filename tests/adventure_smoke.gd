extends SceneTree

var _failure := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var scene := (load("res://examples/adventure/adventure.tscn") as PackedScene).instantiate() as AdventureScene
	scene.force_replay = true
	scene.auto_begin = false
	root.add_child(scene)
	scene.gm.replay.timing_scale = 0.0
	scene.gm.begin()
	await _until_idle(scene, 1)
	_check(_count_type(scene, "ChoiceCard") >= 3 or _count_type(scene, "MapTable") >= 1, "beat 1 missing travel choices")
	_check(scene.gm.is_replay(), "replay was not selected")
	_check(scene.view.find_children("*", "Panel", true, false).is_empty(), "a Control panel leaked into the world")

	# Beat 2 is reached by the same card activation a player uses in-world.
	_activate_type(scene, "ChoiceCard", "keep")
	await _until_idle(scene, 2)
	_check(scene.state.location == "old_keep", "travel did not update location")
	_check(_count_type(scene, "Enemy") >= 2 and _count_type(scene, "Dice") >= 1, "beat 2 missing encounter parts")

	# Dice physics owns the result. The test waits for its activated event through
	# the GM's next beat; it never advances the story on a timer.
	_activate_type(scene, "Dice")
	await _until_idle(scene, 3, 6000)
	var wounded := int(scene.state.enemies["skeleton_a"].hp)
	_check(wounded < 8 and wounded > 0, "first dice result did not produce a partial hit")
	_check(_count_type(scene, "Enemy") >= 1 and _count_type(scene, "Dice") >= 1, "beat 3 missing wounded encounter")

	_activate_type(scene, "Dice")
	await _until_idle(scene, 4, 6000)
	_check(int(scene.state.enemies["skeleton_a"].hp) == 0, "second roll did not kill skeleton")
	_check(_count_type(scene, "Item") >= 1 and _count_type(scene, "CoinPile") >= 1, "beat 4 missing loot")

	_activate_type(scene, "Item")
	await _until_idle(scene, 5)
	_check(scene.state.gold == 35, "loot did not raise gold")
	_check(scene.state.inventory.size() == 1, "loot item missing from inventory")
	_check(_count_type(scene, "Note") >= 1, "beat 5 missing quest note")

	_activate_type(scene, "Note")
	await process_frame
	_check(scene.state.note_count == 1, "quest note was not accepted")
	_check(scene.view.find_children("*", "Panel", true, false).is_empty(), "a Control panel appeared during replay")
	if _failure.is_empty():
		print("adventure smoke: OK (location %s, hp %d, gold %d, inventory %d, notes %d)" % [scene.state.location, scene.state.enemies["skeleton_a"].hp, scene.state.gold, scene.state.inventory.size(), scene.state.note_count])
		quit(0)
	else:
		print("adventure smoke: FAIL " + _failure)
		quit(1)


func _count_type(scene: AdventureScene, type_name: String) -> int:
	var count := 0
	for key in scene.view._nodes:
		var node := scene.view.statement_node(str(key))
		if node != null and str(node.get_meta("openui_type", "")) == type_name: count += 1
	return count


func _activate_type(scene: AdventureScene, type_name: String, label := "") -> void:
	for key in scene.view._nodes:
		var node := scene.view.statement_node(str(key))
		if node == null or str(node.get_meta("openui_type", "")) != type_name: continue
		var props: Dictionary = node.get_meta("openui_props", {})
		if not label.is_empty() and not (str(props.get("label", "")) + str(props.get("name", ""))).to_lower().contains(label): continue
		scene.view.activate(str(key))
		return
	_check(false, "beat %d missing activatable %s" % [scene.gm.beat, type_name])


func _check(condition: bool, message: String) -> void:
	if not condition: _failure += message + "; "


func _until_idle(scene: AdventureScene, expected_beat: int, timeout_ms := 4000) -> void:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if scene.gm.beat == expected_beat and scene.gm._request_count >= expected_beat and not scene.gm.client.is_active() and not scene.gm.session.current_program.is_empty():
			await process_frame
			return
		await process_frame
	_failure += "timed out waiting for beat %d; " % expected_beat

extends SceneTree

## The adventure's first seconds: a hint and a waiting line are up before the first chunk, the
## camera fits the three choice cards into the view beside the stream strip (in every stage
## theme), and the first move folds the hint away.

var _failure := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	# headless windows are tiny; measure framing at the size the game ships at
	root.size = Vector2i(1280, 720)
	var scene := (load("res://examples/adventure/adventure.tscn") as PackedScene).instantiate() as AdventureScene
	scene.force_replay = true
	scene.start_theme = "paper"
	root.add_child(scene)
	await process_frame
	_check(scene.opening_active, "opening did not start with auto_begin")
	_check(scene._hint_layer.visible and scene._hint.visible, "opening hint is not shown")
	_check(scene._waiting.modulate.a > 0.9, "waiting line is not shown before the first chunk")
	await _until_cards(scene)
	await create_timer(1.8).timeout
	_check(scene._waiting.modulate.a < 0.1, "waiting line stayed after the answer arrived")
	for theme_id in ["paper", "scifi", "dungeon"]:
		if theme_id != scene.view.current_theme().id:
			scene.view.set_theme(theme_id, false)
			await create_timer(1.4).timeout
		_check_cards_fill(scene, theme_id)
	var hint_text := ""
	for label in scene._hint_labels: hint_text += label.text + " "
	_check(hint_text.contains("Pick a road") and hint_text.contains("switch theme") and hint_text.contains("ask the storyteller"), "hint text: " + hint_text)
	# the first move ends the opening
	for key in scene.view._nodes:
		var node := scene.view.statement_node(str(key))
		if node != null and str(node.get_meta("openui_type", "")) == "ChoiceCard":
			scene.view.activate(str(key))
			break
	await create_timer(0.8).timeout
	_check(not scene.opening_active, "opening still active after a card was chosen")
	_check(not scene._hint_layer.visible, "hint still visible after the first move")
	if _failure.is_empty():
		print("adventure opening smoke: OK")
		quit(0)
	else:
		print("adventure opening smoke: FAIL " + _failure)
		quit(1)


## Every card's face lies inside the view, right of the stream strip, and the row spans at
## least half the viewport width (readable, not three stamps at the far edge).
func _check_cards_fill(scene: AdventureScene, theme_id: String) -> void:
	var viewport := scene.get_viewport().get_visible_rect().size
	var strip := scene.stream_view.strip_rect().end.x if scene.stream_view != null else 0.0
	var xs: Array[float] = []
	for node in scene.view.find_children("ChoiceCard_*", "Node3D", true, false):
		var card := node as Node3D
		for lift in [0.05, 0.4]:
			var at := card.global_position + Vector3(0, lift * card.global_basis.get_scale().y, 0)
			var p := scene.camera.unproject_position(at)
			_check(p.y > 60.0 and p.y < viewport.y - 120.0, "%s: card off the free band (y %.0f)" % [theme_id, p.y])
			xs.append(p.x)
	_check(xs.size() >= 6, "%s: expected three cards" % theme_id)
	if xs.size() < 6: return
	xs.sort()
	_check(xs[0] > strip - 40.0, "%s: a card sits under the stream strip (x %.0f, strip %.0f)" % [theme_id, xs[0], strip])
	_check(xs[-1] < viewport.x, "%s: a card is cut off on the right (x %.0f)" % [theme_id, xs[-1]])
	_check(xs[-1] - xs[0] > viewport.x * 0.45, "%s: the card row is too small (%.0f px)" % [theme_id, xs[-1] - xs[0]])


func _until_cards(scene: AdventureScene) -> void:
	var deadline := Time.get_ticks_msec() + 12000
	while Time.get_ticks_msec() < deadline:
		if scene.view.find_children("ChoiceCard_*", "Node3D", true, false).size() >= 3 and not scene.gm.client.is_active(): return
		await process_frame
	_check(false, "cards never landed")


func _check(condition: bool, message: String) -> void:
	if not condition: _failure += message + "; "

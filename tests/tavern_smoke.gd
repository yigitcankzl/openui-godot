extends SceneTree

var _failure := ""


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition: _failure += message + "; "


func _run() -> void:
	var state := root.get_node("GameState") as TavernGameState
	var scene := (load("res://examples/tavern_3d/tavern.tscn") as PackedScene).instantiate()
	scene.force_replay = true
	scene.autoplay_recordings = false  # these checks ask from an empty board (tests/replay_mode_smoke.gd covers autoplay)
	root.add_child(scene)
	for i in 5: await process_frame
	_check(scene.mara != null and scene.brom != null, "npcs missing")
	_check(scene.mara.character != null and scene.brom.character != null, "KayKit characters missing")
	_check(scene.mara.animator != null and scene.brom.animator != null, "character animations missing")
	_check(scene.mara.animator.has_animation("Idle") and scene.mara.animator.has_animation("Interact"), "Mara animation clips missing")
	_check(scene.brom.animator.has_animation("Idle") and scene.brom.animator.has_animation("Interact"), "Brom animation clips missing")
	_check(scene.feedback.find_child("ShopProp_iron_sword", true, false) != null, "real sword prop missing")
	_check(scene.feedback.find_child("ShopProp_oak_shield", true, false) != null, "real shield prop missing")
	_check(state.gold == 120, "start gold")
	# Every recording renders without parse errors and shows a game component.
	for pair in [[scene.mara, "What work do you have for me?", "QuestCard"], [scene.mara, "Anything dangerous that pays well?", "QuestCard"], [scene.mara, "Something easy and quick?", "QuestCard"], [scene.brom, "What do you have for sale?", "ItemSlot"], [scene.brom, "Show me your best weapons.", "ItemSlot"], [scene.brom, "What can I afford with my gold?", "ItemSlot"]]:
		var npc: TavernNPC = pair[0]
		var surface := npc.surface
		_check(scene.talk_to(npc, pair[1]), "ask refused: " + pair[1])
		await _until_idle(surface)
		var errors: Array = surface.view.last_result.get("errors", [])
		_check(errors.is_empty(), "render errors for %s: %s" % [pair[1], JSON.stringify(errors)])
		_check(not _buttons(surface, "").is_empty() and not surface.view.find_children("*", "Control", true, false).filter(func(n: Node) -> bool: return n.get_meta("openui_type", "") == pair[2]).is_empty(), "no %s for %s" % [pair[2], pair[1]])
	# Buy through the view's action path: gold drops, item owned, UI refreshes without a model call.
	await _until_idle(scene.brom.surface)
	var shop: TavernSurface = scene.brom.surface
	scene.talk_to(scene.brom, "What do you have for sale?")
	await _until_idle(shop)
	await process_frame
	var buy := _find_button(shop, "Buy")
	_check(buy != null, "no Buy button")
	var before := state.gold
	var history_before := shop.session.history.size()
	var requests_before := shop.client.is_active()
	if buy != null: buy.pressed.emit()
	for i in 3: await process_frame
	_check(state.gold < before, "gold did not drop")
	_check(state.inventory.size() == 2, "item not in inventory")
	_check(_find_button(shop, "Owned") != null, "UI did not show Owned")
	_check(scene.player.camera.get_node_or_null("HeldItem") != null, "bought item not held")
	_check(scene.feedback.find_child("CoinBurst", true, false) != null, "coin burst missing")
	_check(shop.session.history.size() == history_before and not requests_before and not shop.client.is_active(), "buy should not call the model")
	# Accept a quest: marker spawns.
	var board: TavernSurface = scene.mara.surface
	scene.talk_to(scene.mara, "What work do you have for me?")
	await _until_idle(board)
	await process_frame
	var accept := _find_button(board, "Accept")
	_check(accept != null, "no Accept button")
	if accept != null: accept.pressed.emit()
	for i in 3: await process_frame
	_check(state.active_quests.size() == 1, "quest not active")
	_check(scene.markers.size() == 1, "marker not spawned")
	_check(_find_button(board, "Accepted") != null, "UI did not show Accepted")
	_check(scene.feedback.find_child("QuestTear", true, false) != null, "quest tear missing")
	_check(scene.feedback._quest_list.get_child_count() == 1, "journal quest missing")
	if _failure.is_empty():
		print("tavern: OK (gold %d, owned %d, markers %d)" % [state.gold, state.inventory.size(), scene.markers.size()])
		quit()
	else:
		print("tavern: FAIL " + _failure)
		quit(1)


func _until_idle(surface: TavernSurface) -> void:
	var deadline := Time.get_ticks_msec() + 20000
	await process_frame
	while (surface.busy or surface.client.is_active()) and Time.get_ticks_msec() < deadline: await process_frame
	await process_frame


func _buttons(surface: TavernSurface, prefix: String) -> Array[Button]:
	var result: Array[Button] = []
	for node in surface.view.find_children("*", "Button", true, false):
		if (node as Button).text.begins_with(prefix) and (node as Button).is_visible_in_tree(): result.append(node)
	return result


func _find_button(surface: TavernSurface, text: String) -> Button:
	for button in _buttons(surface, text):
		if button.text == text and (text == "Owned" or text == "Accepted" or not button.disabled): return button
	return null

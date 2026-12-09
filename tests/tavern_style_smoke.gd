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
	for i in 4: await process_frame
	_check(scene.board.pixels.x == 720 and scene.shop.pixels.x == 1100, "surface resolution")
	_check(scene.board.view.library.ui_theme.preset_name == "tavern_board", "board preset")
	_check(scene.shop.view.library.ui_theme.preset_name == "tavern_shop", "shop preset")
	_check(scene.board.view.library.ui_theme.body_font != null and scene.shop.view.library.ui_theme.body_font != null, "theme fonts")
	var board_material := scene.board.quad.material_override as StandardMaterial3D
	var shop_material := scene.shop.quad.material_override as StandardMaterial3D
	_check(board_material.emission_energy_multiplier <= 0.1 and shop_material.emission_energy_multiplier <= 0.1, "surface emission")
	var mute_event := InputEventKey.new()
	mute_event.physical_keycode = KEY_M
	mute_event.pressed = true
	scene.ui_audio._unhandled_input(mute_event)
	_check(bool(scene.ui_audio.get("muted")), "M audio mute")
	var defaults := OpenUITheme.default_dark()
	_check(defaults.preset_name == "default_dark" and defaults.body_font == null and not defaults.writes_in, "default theme changed")

	var quest := OpenUIGameComponents.create("QuestCard")
	root.add_child(quest)
	var quest_props := {"title": "Rats", "giver": "Mara", "reward": 35, "accepted": false}
	OpenUIGameComponents.update(quest, "QuestCard", quest_props, OpenUITheme.tavern_board())
	quest_props.accepted = true
	OpenUIGameComponents.update(quest, "QuestCard", quest_props, OpenUITheme.tavern_board())
	_check(bool(quest.get("introduced")) and bool((quest.get("stamp") as Label).visible), "quest physical feedback")
	var coin := OpenUIGameComponents.create("Coin")
	root.add_child(coin)
	OpenUIGameComponents.update(coin, "Coin", {"amount": 120}, OpenUITheme.tavern_shop())
	OpenUIGameComponents.update(coin, "Coin", {"amount": 60}, OpenUITheme.tavern_shop())
	_check(coin.get("roll_tween") != null, "coin counter roll")

	scene.queue_free()
	quest.queue_free()
	coin.queue_free()
	await process_frame
	if _failure.is_empty():
		print("tavern style: OK (board 720px, shop 1100px, low emission, themed feedback)")
		quit()
	else:
		print("tavern style: FAIL " + _failure)
		quit(1)

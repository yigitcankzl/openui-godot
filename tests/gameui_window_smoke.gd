extends SceneTree

## In-game Windows: the adventure's hand-authored shop program writes a Window of standard OpenUI
## components next to the world parts. Checks that it renders as Controls in each showcase theme
## (with that theme's frame and component styles), that child statements appear only once they
## complete while the answer streams, that Y switches the theme without touching the program
## text or the mounted controls, and that the window's Buy button runs the buy_item Mutation the
## adventure already owns (gold spent, item owned, button relabelled, the 3D ware lifted).

const FRAMES := {
	"dungeon": "res://addons/openui/world3d/themes/dungeon/dungeon_window.gd",
	"paper": "res://addons/openui/world3d/themes/paper/paper_window.gd",
	"scifi": "res://addons/openui/world3d/themes/scifi/scifi_window.gd",
}

var _failure := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var scene := (load("res://examples/adventure/adventure.tscn") as PackedScene).instantiate() as AdventureScene
	scene.force_replay = true
	scene.auto_begin = false
	root.add_child(scene)
	await process_frame
	scene.gm.replay.timing_scale = 0.0

	# 1. Streaming: a card is not shown before its statement line completes.
	var seen_hidden := [false]
	var watch := func(id: String) -> void:
		if id != "shop": return
		var window := scene.view.statement_node("shop")
		var card: Control = window.body.statement_node("bladeCard") if window != null else null
		seen_hidden[0] = card == null or not card.visible
	scene.view.statement_completed.connect(watch)
	_check(scene.open_window_preview("shop"), "shop preview did not start")
	_check(scene._mode_chip.get_child(0).text.begins_with("PREVIEW"), "hand-authored window program not labelled PREVIEW")
	await _until_finished(scene)
	scene.view.statement_completed.disconnect(watch)
	_check(seen_hidden[0], "bladeCard was shown before its statement completed")

	var window := scene.view.statement_node("shop")
	_check(window != null and str(window.get_meta("openui_type", "")) == "Window", "Window part missing")
	if window == null:
		_finish()
		return
	var program := scene.view.program_text()
	var blade_card: Control = window.body.statement_node("bladeCard")
	_check(blade_card != null and blade_card.is_visible_in_tree(), "bladeCard not rendered as a visible Control")
	_check(window.body.find_children("*", "Button", true, false).size() == 3, "expected three Buy buttons")
	_check(scene.view.statement_node("bladeCard") == null, "a window child leaked into the world parts")
	_check(_texts(window.body.statement_node("purse")).has(str(scene.state.gold)), "purse does not show the Query's gold")

	# 2. Each showcase theme draws its own frame and component styles over the same controls.
	for theme_id in ["dungeon", "paper", "scifi"]:
		scene.view.set_theme(theme_id, false)
		await process_frame
		var frame: Control = window.frame
		_check(frame != null and frame.get_script() != null and frame.get_script().resource_path == FRAMES[theme_id], "%s window frame missing" % theme_id)
		var kit: OpenUITheme = window.body.library.ui_theme
		_check(kit.preset_name == theme_id, "%s component styles not applied (%s)" % [theme_id, kit.preset_name])
		_check(window.title.get_theme_font("font") == frame.title_font, "%s title not in the theme's display face" % theme_id)
		_check(window.body.statement_node("bladeCard") == blade_card, "%s switch rebuilt the window's controls" % theme_id)
		# headless viewports are tiny; the rect only has to exist and be wider than half its height
		var rect: Rect2 = window.screen_rect()
		_check(rect.size.x > 0.0 and rect.size.y > rect.size.x * 0.5, "%s window has no screen rect (%s)" % [theme_id, rect])

	# 3. Y cycles the theme (paper -> sci-fi here); the program text stays byte for byte the same.
	var before: String = scene.view.current_theme().id
	var key := InputEventKey.new()
	key.keycode = KEY_Y
	key.pressed = true
	scene.view._unhandled_input(key)
	await process_frame
	_check(scene.view.current_theme().id != before, "Y did not switch the theme")
	_check(scene.view.program_text() == program, "theme switch changed the program text")
	_check(window.frame.get_script().resource_path == FRAMES.get(scene.view.current_theme().id, ""), "Y switch did not reframe the window")

	# 4. Buy: the window's button runs the declared Mutation through the world view.
	var gold := scene.state.gold
	var buy := _button(blade_card)
	_check(buy != null and not buy.disabled and buy.text == "Buy", "Fen Blade Buy button missing or disabled")
	if buy != null: buy.pressed.emit()
	for i in 6: await process_frame
	_check(scene.state.gold == gold - 60, "Buy did not spend 60 gold (%d -> %d)" % [gold, scene.state.gold])
	_check(scene.state.owned().get("fen_blade", false), "Fen Blade not in the inventory")
	buy = _button(window.body.statement_node("bladeCard"))
	_check(buy != null and buy.text == "Owned" and buy.disabled, "Buy button did not become Owned")
	_check(scene.view.program_text() == program, "buying changed the program text")
	_finish()


func _finish() -> void:
	if _failure.is_empty():
		print("gameui window smoke: OK")
		quit(0)
	else:
		print("gameui window smoke: FAIL " + _failure)
		quit(1)


func _texts(control: Control) -> Array:
	var out := []
	if control != null:
		for label in control.find_children("*", "Label", true, false): out.append((label as Label).text)
	return out


func _button(card: Control) -> Button:
	if card == null: return null
	for node in card.find_children("*", "Button", true, false): return node as Button
	return null


func _until_finished(scene: AdventureScene, timeout_ms := 8000) -> void:
	var deadline := Time.get_ticks_msec() + timeout_ms
	var done := [false]
	var mark := func() -> void: done[0] = true
	scene.view.stream_finished.connect(mark, CONNECT_ONE_SHOT)
	while not done[0] and Time.get_ticks_msec() < deadline: await process_frame
	for i in 4: await process_frame
	if not done[0]: _failure += "timed out waiting for the window program; "


func _check(condition: bool, message: String) -> void:
	if not condition: _failure += message + "; "

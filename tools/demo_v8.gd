extends "res://tools/demo_v7.gd"

## Demo video v8 (tools/record_demo_v8.sh), Movie Maker at 1920x1080. v8 reuses the v7 live take;
## this script only shoots the new replay footage. No captions are drawn here: record_demo_v8.sh
## lays one caption style over every shot.
##
##   part=worlds  the take's recording replayed to the finished scene (stream strip tucked away,
##                camera framing every part), then held in dungeon, Y -> paper, Y -> sci-fi.
##                Marks w_<theme> .. w_<theme>_end around each hold, y_<theme> at each key press.
##                Chip: REPLAY. clean=1 hides the game's 2D layers (HUD, strip, chip) for the
##                triptych panels, which record_demo_v8.sh labels REPLAY itself.
##   part=menus   the adventure's hand-authored in-game Windows: B (Brom's shop) streams in, the
##                pointer clicks Buy on the Fen Blade (gold drops, Owned, SOLD), Y switches world
##                and window together, then C (character sheet and quest log). Chip: PREVIEW ·
##                hand-authored program.

## Seconds each theme is held in part=worlds (hold=<s> overrides).
var hold := 2.6

var _stream_done := false
var _clean := false


func _initialize() -> void:
	super._initialize()
	_clean = OS.get_cmdline_user_args().has("clean=1")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("hold="): hold = float(arg.substr(5))


func _run() -> void:
	first_frame = Engine.get_frames_drawn()
	match part:
		"worlds": await _worlds()
		"menus": await _menus()
		_:
			await super._run()
			return
	quit(0)


func _worlds() -> void:
	scene = await _new_scene(true)
	scene.gm.replay.game_clock = false
	_build_overlay()
	if not await _replay_to_end():
		quit(1)
		return
	# the strip tucks away and the camera frames every part; the Say's subtitle stays off
	_pin_stream(false)
	(scene.get("_subtitle_box") as Control).visible = false
	if _clean: _hide_scene_chrome()
	await _wait(2.0)
	for theme_id in ["dungeon", "paper", "scifi"]:
		if scene.view.current_theme().id != theme_id:
			var before := scene.view.program_text()
			_mark("y_%s" % theme_id)
			_press_key(KEY_Y)
			await process_frame
			if scene.view.current_theme().id != theme_id: push_error("Y selected %s, expected %s" % [scene.view.current_theme().id, theme_id])
			if scene.view.program_text() != before: push_error("the program changed with the theme")
			await _wait(maxf(scene.view.theme_transition_length(), 0.6) + 0.8)
		_mark("w_%s" % theme_id)
		await _wait(hold)
		_mark("w_%s_end" % theme_id)


func _menus() -> void:
	scene = await _new_scene(true)
	_build_overlay()
	scene.view.stream_finished.connect(func() -> void: _stream_done = true)
	await _wait(0.8)
	_mark("shop")
	await _open_window(KEY_B)
	_mark("shop_done")
	await _wait(0.8)
	var window := scene.view.statement_node("shop")
	var card: Control = window.get("body").statement_node("bladeCard") if window != null else null
	var buy: Button = null
	if card != null:
		for node in card.find_children("*", "Button", true, false):
			buy = node as Button
			break
	if buy == null:
		push_error("no Buy button on the Fen Blade card")
		quit(1)
		return
	var gold_before: int = scene.state.gold
	await _click_screen(buy)
	_mark("buy")
	await _wait(1.6)
	print("V8_BUY gold %d -> %d, button '%s'" % [gold_before, scene.state.gold, buy.text])
	_hide_pointer()
	_mark("y_menus")
	_press_key(KEY_Y)
	await _wait(maxf(scene.view.theme_transition_length(), 0.6) + 1.2)
	_mark("character")
	await _open_window(KEY_C)
	_mark("character_done")
	await _wait(2.4)
	_mark("end")


func _open_window(key: Key) -> void:
	_stream_done = false
	_press_key(key)
	var waited := 0.0
	while not _stream_done and waited < 20.0:
		await process_frame
		waited += 1.0 / FPS


## demo_v4's _click_control with the Window's CanvasLayer scale taken into account: the window
## lays itself out in a 720p reference frame and scales up to the screen.
func _click_screen(control: Control) -> void:
	var at := control.get_global_transform_with_canvas() * (control.size * 0.5)
	await _point_to(at, 0.6)
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	Input.parse_input_event(motion)
	await process_frame
	_pulse_pointer()
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = at
		click.global_position = at
		Input.parse_input_event(click)
		await process_frame
		await process_frame

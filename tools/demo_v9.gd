extends "res://tools/demo_v8.gd"

## Demo video v9 (tools/record_demo_v9.sh). Every shot is a replay rendered natively at 1920x1080;
## v9 draws no caption strips (the voice-over and YouTube subtitles carry the words), so the
## inherited caption panel never shows. Parts:
##
##   part=main7   the v7 take's request typed and sent, then the committed live recording replayed
##                with its recorded arrival times (replay.game_clock), rolls, inspector, Bake, Y.
##                Once the first object lands, the game's chip reads "REPLAY of a live answer ·
##                <model> · first object <s>", measured on this replay's clock from the Ask click.
##   part=worlds  as in demo_v8.gd (clean=1 hold=<s> for the triptych panels)
##   part=menus   as in demo_v8.gd

var _ask_at := -1.0
var _chip_done := false


func _build_overlay() -> void:
	super._build_overlay()
	caption.visible = false


func _mark(name: String) -> void:
	super._mark(name)
	if name == "ask":
		_ask_at = _clock()
		if not scene.view.statement_completed.is_connected(_on_replay_statement):
			scene.view.statement_completed.connect(_on_replay_statement)


func _on_replay_statement(id: String) -> void:
	if _chip_done or _ask_at < 0.0 or source == "live": return
	var node := scene.view.statement_node(id)
	if node == null or ["Area", "CameraFocus", "Say", "Query", "Mutation", "Action"].has(str(node.get_meta("openui_type", ""))): return
	_chip_done = true
	var model := str(scene.gm.current_recording_metadata.get("model", "unknown model"))
	var seconds := _clock() - _ask_at
	ModeChip.set_text(scene._mode_chip, "REPLAY of a live answer · %s · first object %.1f s" % [model, seconds])
	print("V9_FIRST_OBJECT %.2f" % seconds)


## record_demo_v9.sh renders a 1280x720 canvas stretched (canvas_items) to a 1920x1080 window, so
## the 3D is drawn at 1080p and the 2D UI at 1.5x. The pointer is drawn in canvas space; the mouse
## events go in window space.
func _click_control(control: Control, travel := 0.55) -> void:
	var at := control.get_global_transform_with_canvas() * (control.size * 0.5)
	await _point_to(at, travel)
	var window_at := root.get_final_transform() * at
	var motion := InputEventMouseMotion.new()
	motion.position = window_at
	motion.global_position = window_at
	Input.parse_input_event(motion)
	await process_frame
	_pulse_pointer()
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = window_at
		click.global_position = window_at
		Input.parse_input_event(click)
		await process_frame
		await process_frame


func _click_screen(control: Control) -> void:
	await _click_control(control, 0.6)

extends SceneTree

## Demo video v11, the Playground shot (tools/record_demo_v11.sh, Movie Maker at 1920x1080 with the
## UI at 1.5x). The Playground opens on its first sample, the upstream default-library KPI and
## product cards (@openuidev/react-ui, MIT); the view is cleared, Stream replays the text through
## push() at the Playground's default chunk size and rate (16 characters, 60 chunks/s), then Y is
## pressed three times (Dark -> Parchment -> Paper card -> Sci-fi glass) and the result is held.
## Offline: no key, no model call. Prints V4_MARK lines (seconds on the movie clock).

const FPS := 30.0
var first_frame := 0
var pg: Node


func _initialize() -> void:
	_run.call_deferred()


func _clock() -> float:
	return (Engine.get_frames_drawn() - first_frame) / FPS


func _mark(name: String) -> void:
	print("V4_MARK %s %.3f" % [name, _clock()])


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _press_y() -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_Y
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame


func _run() -> void:
	pg = (load("res://examples/playground/playground.tscn") as PackedScene).instantiate()
	root.add_child(pg)
	await process_frame
	await process_frame
	first_frame = Engine.get_frames_drawn()
	pg.get("panel_view").reset()
	pg.call("_set_status", "Ready · the upstream KPI sample")
	_mark("open")
	await _wait(1.0)
	_mark("stream")
	pg.call("_start_stream")
	while pg.get("_streaming") and _clock() < 30.0:
		await process_frame
	_mark("stream_done")
	print("V11_NODES %d" % pg.call("_active_view").rendered_node_count())
	await _wait(1.6)
	for i in 3:
		_mark("y%d" % (i + 1))
		await _press_y()
		await _wait(0.7)
	_mark("scifi")
	print("V11_THEME %s" % pg.call("current_theme_id"))
	await _wait(3.0)
	_mark("end")
	quit(0)

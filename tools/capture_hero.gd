extends SceneTree

## The README hero: replay one untouched live ambush at its recorded chunk timings, then send
## the same Y input a player uses to cycle paper -> sci-fi -> dungeon.

const RECORDING := "res://examples/adventure/recordings/live/20261210T011211_beat-2.ouirec"

var scene: AdventureScene


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not FileAccess.file_exists(RECORDING):
		push_error("missing hero recording: " + RECORDING)
		quit(1)
		return
	scene = (load("res://examples/adventure/adventure.tscn") as PackedScene).instantiate() as AdventureScene
	scene.force_replay = true
	scene.auto_begin = false
	scene.start_theme = "paper"
	root.add_child(scene)
	await create_timer(0.45).timeout
	scene.gm.replay.game_clock = true
	scene.gm.beat = 2
	if not scene.gm._load_replay(RECORDING):
		quit(1)
		return
	scene.gm._start_turn(str(scene.gm.current_recording_metadata.get("prompt", "")))
	while scene.gm.client.is_active(): await process_frame
	await create_timer(0.9).timeout
	await _press_y("scifi")
	await create_timer(scene.view.theme_transition_length() + 1.0).timeout
	await _press_y("dungeon")
	await create_timer(scene.view.theme_transition_length() + 1.1).timeout
	quit()


func _press_y(expected_theme: String) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_Y
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	if scene.view.current_theme().id != expected_theme:
		push_error("Y selected %s, expected %s" % [scene.view.current_theme().id, expected_theme])
		quit(1)


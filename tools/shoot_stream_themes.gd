extends SceneTree

## Streaming inside a theme, from recorded LIVE model output. Replays the same untouched .ouirec
## files (examples/adventure/recordings/live/) through the normal session -> stream parser ->
## world view path in one theme per run, on the game clock so every theme is caught at the same
## moment of the same stream:
##   xvfb-run -a -s "-screen 0 1280x720x24" nice -n 10 $GODOT --rendering-method forward_plus \
##     --fixed-fps 30 --resolution 1280x720 --path . -s tools/shoot_stream_themes.gd -- theme=paper [stream prompt dragon]
## stream: docs/shots/stream-<id>-mid.png (MID_AFTER seconds after the first Enemy statement
##   completes, later statements still arriving) and stream-<id>-done.png (the answer complete).
## prompt: freeprompt-<id>.png, the T dialog with the off-script request typed in.
## dragon: freeprompt-dragon-<id>.png, the live answer to the
##   unknown-creature request (the theme's honest fallback for a model key it has no art for).
## SHOT_OUT=/tmp/x/ writes elsewhere; MID_AFTER=<seconds> moves the mid moment.

const LIVE := "res://examples/adventure/recordings/live/"
const DRAGON_REQUEST := "A moss dragon, not a skeleton, guards the bridge."

var scene: AdventureScene
var out := OS.get_environment("SHOT_OUT") if OS.get_environment("SHOT_OUT") != "" else "res://docs/shots/"
var theme_id := "paper"
var wanted: Array[String] = []
var _first_enemy_at := -1


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("theme="): theme_id = arg.substr(6)
		else: wanted.append(arg)
	if wanted.is_empty(): wanted = ["stream", "prompt", "dragon"]
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	scene = (load("res://examples/adventure/adventure.tscn") as PackedScene).instantiate() as AdventureScene
	scene.force_replay = true
	scene.auto_begin = false
	scene.start_theme = theme_id
	root.add_child(scene)
	await _settle(0.6)
	scene.view.set_theme(theme_id, false)
	scene.gm.replay.game_clock = true
	await _settle(0.4)
	if wanted.has("stream"): await _stream()
	if wanted.has("prompt"): await _prompt()
	if wanted.has("dragon"): await _dragon()
	quit()


## The live ambush (beat 2), caught mid-stream and complete.
func _stream() -> void:
	var path := _newest("_beat-2.ouirec")
	if path.is_empty():
		push_error("no live beat-2 recording")
		return
	scene.view.statement_completed.connect(_note_enemy)
	scene.gm.beat = 2
	scene.gm._load_replay(path)
	scene.gm._start_turn(str(scene.gm.current_recording_metadata.get("prompt", "")))
	while _first_enemy_at < 0: await process_frame
	var env := OS.get_environment("MID_AFTER")
	# a tenth of a second after the statement completed: the part is on its way into the world
	var after := float(env) if env.is_valid_float() else 0.1
	if after > 0.0: await _settle(after)
	if not scene.gm.client.is_active(): push_warning("stream already finished at the mid shot")
	await _snap("stream-%s-mid.png" % theme_id)
	while scene.gm.client.is_active(): await process_frame
	await _settle(1.7)
	await _snap("stream-%s-done.png" % theme_id)
	scene.view.statement_completed.disconnect(_note_enemy)


func _note_enemy(id: String) -> void:
	var part := scene.view.statement_node(id)
	if _first_enemy_at < 0 and part != null and str(part.get_meta("openui_type", "")) == "Enemy":
		_first_enemy_at = Time.get_ticks_msec()


func _prompt() -> void:
	scene._open_free_prompt()
	scene._prompt_input.text = DRAGON_REQUEST
	scene._prompt_input.caret_column = DRAGON_REQUEST.length()
	await _settle(0.5)
	await _snap("freeprompt-%s.png" % theme_id)
	scene._prompt_panel.hide()


## The off-script request through the T dialog: replay picks the closest recorded live answer.
func _dragon() -> void:
	scene._open_free_prompt()
	scene._prompt_input.text = DRAGON_REQUEST
	scene._submit_free_prompt()
	await _settle(0.3)
	while scene.gm.client.is_active(): await process_frame
	await _settle(2.0)
	await _snap("freeprompt-dragon-%s.png" % theme_id)


func _newest(suffix: String) -> String:
	var matches: Array[String] = []
	for file in DirAccess.get_files_at(ProjectSettings.globalize_path(LIVE)):
		if str(file).ends_with(suffix): matches.append(str(file))
	matches.sort()
	return LIVE + matches[-1] if not matches.is_empty() else ""


func _settle(seconds: float) -> void:
	await create_timer(seconds).timeout
	await process_frame


func _snap(file_name: String) -> void:
	await process_frame
	await process_frame
	var image := root.get_texture().get_image()
	if image.get_width() != 1280:
		image.resize(1280, roundi(1280.0 * image.get_height() / image.get_width()), Image.INTERPOLATE_LANCZOS)
	image.save_png(out + file_name)
	print("shot: " + file_name)

extends SceneTree

## The committed live take, replayed and shot in every theme: how calm a first build and a Y switch
## look, and how each world reads once it has settled. Run under Xvfb (Forward+) at a fixed 30 fps:
##   xvfb-run -a -s "-screen 0 1280x720x24" nice -n 10 $GODOT --audio-driver Dummy \
##     --rendering-method forward_plus --fixed-fps 30 --resolution 1280x720 --path . \
##     -s tools/shoot_take_themes.gd -- [start=dungeon] [build] [switch] [out=/tmp/x/] [take=res://...]
## Writes <out>/take-<theme>.png once each theme has settled (dungeon, then Y -> paper, Y -> sci-fi).
## "build" adds build-NN.jpg (10 fps, the answer arriving); "switch" adds switch-<theme>-NN.jpg
## (10 fps for 2 s after each Y). The take: DEFAULT_TAKE below unless take= names another (a recorded model answer, no network).

const DEFAULT_TAKE := "res://examples/adventure/recordings/live/20261211T160850_free-skeleton-knights-guard-stone.ouirec"
const STRIP_SIZE := Vector2i(640, 360)
## Frames (30 fps) a world gets to settle before its shot: the camera drifts to its framing.
const SETTLE_FRAMES := 105

var scene: AdventureScene
var out := "/tmp/openui_take_themes/"
var start := "dungeon"
var build := false
var switch := false
var take := DEFAULT_TAKE


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("start="): start = arg.substr(6)
		elif arg.begins_with("out="): out = arg.substr(4)
		elif arg.begins_with("take="): take = arg.substr(5)
		elif arg == "build": build = true
		elif arg == "switch": switch = true
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	scene = (load("res://examples/adventure/adventure.tscn") as PackedScene).instantiate() as AdventureScene
	scene.force_replay = true
	scene.auto_begin = false
	scene.record_live = false
	scene.start_theme = start
	root.add_child(scene)
	await process_frame
	await process_frame
	scene.view.interactor.set_physics_process(false)
	await _frames(20)
	if not scene.gm._load_replay(take):
		push_error("cannot load " + take)
		quit(1)
		return
	scene.gm._start_turn(str(scene.gm.current_recording_metadata.get("prompt", "")))
	var index := 0
	while scene.gm.client.is_active():
		if build:
			await _strip("build-%03d.jpg" % index)
			index += 1
		else: await process_frame
	# the answer is in: keep filming the build while it settles, then tuck the strip away
	for i in 30:
		if build:
			await _strip("build-%03d.jpg" % index)
			index += 1
		else: await _frames(3)
	var strip := scene.stream_view
	if strip != null: strip.linger_seconds = 0.01
	(scene.get("_subtitle_box") as Control).visible = false
	await _frames(SETTLE_FRAMES)
	await _snap("take-%s.png" % scene.view.current_theme().id)
	for i in 2:
		_press_key(KEY_Y)
		await process_frame
		var id := scene.view.current_theme().id
		print("switch to %s, transition %.2f s" % [id, scene.view.theme_transition_length()])
		for f in 20:
			if switch: await _strip("switch-%s-%02d.jpg" % [id, f])
			else: await _frames(3)
		await _frames(SETTLE_FRAMES)
		await _snap("take-%s.png" % id)
	quit()


func _frames(count: int) -> void:
	for i in count: await process_frame


## One 10 fps strip frame (three 30 fps frames apart), small JPG.
func _strip(file_name: String) -> void:
		for key in rects: print("   %s %s pos=%s" % [key, rects[key], scene.view._nodes[key].global_position])
	var image := root.get_texture().get_image()
	image.resize(STRIP_SIZE.x, STRIP_SIZE.y, Image.INTERPOLATE_BILINEAR)
	image.save_jpg(out.path_join(file_name), 0.85)


func _snap(file_name: String) -> void:
	await _frames(2)
	var image := root.get_texture().get_image()
	if image.get_width() != 1280:
		image.resize(1280, roundi(1280.0 * image.get_height() / image.get_width()), Image.INTERPOLATE_LANCZOS)
	image.save_png(out.path_join(file_name))
	print("shot: " + file_name)


func _press_key(keycode: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.pressed = pressed
		Input.parse_input_event(event)

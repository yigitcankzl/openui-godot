extends SceneTree

## Headless: each theme's stream view is fed by the real stream of a recorded live answer (the
## ambush, through session -> stream parser -> world view), links every completed part statement
## to the part it spawned, and (once the adventure has made room) never covers a part on screen.
## Also checks every theme ships the six sounds and that the sounds node heard the stream.

const LIVE := "res://examples/adventure/recordings/live/"
const SOUND_KEYS := ["tick", "complete", "spawn", "roll", "switch", "click"]

var scene: AdventureScene
var failures: Array[String] = []
var _links: Array = []
var _open_seen := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	scene = (load("res://examples/adventure/adventure.tscn") as PackedScene).instantiate() as AdventureScene
	scene.force_replay = true
	scene.auto_begin = false
	root.add_child(scene)
	await process_frame
	await process_frame
	var path := _newest("_beat-2.ouirec")
	_check(not path.is_empty(), "a live beat-2 recording exists")
	var recorded: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var source := ""
	for chunk in recorded.chunks: source += str(chunk.text)
	var expected := OpenUIStreamView.split_statements(source)
	for theme_id in ["paper", "scifi", "dungeon"]:
		scene.view.set_theme(theme_id, false)
		await process_frame
		var theme := scene.view.current_theme()
		for key in SOUND_KEYS: _check(theme.sound(key) != null, "%s has a %s sound" % [theme_id, key])
		var stream := scene.stream_view
		_check(stream != null and stream.get_script().resource_path.contains("/%s/" % theme_id), "%s supplies its own stream view" % theme_id)
		if stream == null: continue
		_links.clear()
		_open_seen = 0
		stream.linked.connect(_on_linked)
		scene.view.chunk_pushed.connect(_on_chunk)
		scene.sounds.played.clear()
		scene.gm.replay.game_clock = true
		scene.gm.beat = 2
		scene.gm._load_replay(path)
		scene.gm._start_turn(str(recorded.get("prompt", "")))
		var deadline := Time.get_ticks_msec() + 20000
		while scene.gm.client.is_active() and Time.get_ticks_msec() < deadline: await process_frame
		_check(not scene.gm.client.is_active(), "%s: the replay finished" % theme_id)
		scene.view.chunk_pushed.disconnect(_on_chunk)
		_check(_open_seen > 0, "%s: a statement was shown open while parsing" % theme_id)
		var shown := stream.statements()
		_check(shown.size() == expected.size(), "%s: stream view lists %d statements (got %d)" % [theme_id, expected.size(), shown.size()])
		for entry in shown: _check(entry.done, "%s: statement %s completed" % [theme_id, entry.id])
		var linked_types: Array[String] = []
		for link in _links:
			var part := scene.view.statement_node(str(link[0]))
			_check(part != null and part == link[1], "%s: link %s points at the part it spawned" % [theme_id, link[0]])
			if part != null: linked_types.append(str(part.get_meta("openui_type", "")))
			_check(stream.part_number(str(link[0])) > 0, "%s: %s got a number" % [theme_id, link[0]])
		_check(linked_types.count("Enemy") == 2 and linked_types.has("Dice"), "%s: two enemies and the die were linked (%s)" % [theme_id, linked_types])
		_check(not linked_types.has("CameraFocus") and not linked_types.has("Area"), "%s: frames are not linked" % theme_id)
		for key in ["tick", "complete", "spawn"]: _check(int(scene.sounds.played.get(key, 0)) > 0, "%s: %s sound fired" % [theme_id, key])
		# let the camera make room, then nothing may sit under the strip
		await create_timer(2.5).timeout
		var strip := stream.occupied_rect()
		_check(strip.size.x > 0.0, "%s: strip is on screen after the answer" % theme_id)
		var screen := root.get_visible_rect()
		_check(strip.get_area() <= screen.get_area() * 0.25, "%s: strip covers at most 25%% of the screen" % theme_id)
		var rects := OpenUIStreamView.scene_part_rects(scene.view, scene.camera)
		_check(rects.size() >= 3, "%s: parts have screen rects (%d)" % [theme_id, rects.size()])
		for key in rects:
			var rect: Rect2 = rects[key]
			_check(not rect.intersects(strip), "%s: strip %s clears part %s %s" % [theme_id, strip, key, rect])
		stream.linked.disconnect(_on_linked)
	if failures.is_empty():
		print("theme stream smoke: OK (3 themes, live ambush replay, links, room, sounds)")
		quit(0)
	else:
		for failure in failures: printerr("FAIL: " + failure)
		quit(1)


func _on_linked(id: String, part: Node3D) -> void:
	_links.append([id, part])


func _on_chunk(_text: String) -> void:
	for entry in scene.stream_view.statements():
		if entry.open: _open_seen += 1


func _check(condition: bool, message: String) -> void:
	if not condition: failures.append(message)


func _newest(suffix: String) -> String:
	var matches: Array[String] = []
	for file in DirAccess.get_files_at(ProjectSettings.globalize_path(LIVE)):
		if str(file).ends_with(suffix): matches.append(str(file))
	matches.sort()
	return LIVE + matches[-1] if not matches.is_empty() else ""

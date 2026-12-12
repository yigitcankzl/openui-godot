extends SceneTree

## Once a part is on the table it stays where it first appeared. Every adventure recording
## (.ouirec) streams into the adventure scene chunk by chunk, in the dungeon, paper and sci-fi
## themes; from the frame a part shows until the stream has settled, no scenery prop (Prop) and
## no figure (Enemy) moves: later arrivals (a second figure, the dice tray) find room around what
## is already standing instead of pushing it aside.

const LIVE := "res://examples/adventure/recordings/live/"
const THEMES := ["dungeon", "paper", "scifi"]
const WATCHED := ["Prop", "Enemy"]
## Metres a watched part may drift (float noise).
const TOLERANCE := 0.002
## Chunks pushed between two frames (positions are checked after every chunk).
const CHUNKS_PER_FRAME := 4

var _failure := ""
var _checked := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var files: Array[String] = []
	for file in DirAccess.get_files_at(LIVE):
		if file.ends_with(".ouirec"): files.append(LIVE + file)
	files.sort()
	_check(files.size() >= 3, "expected adventure recordings in " + LIVE)
	var verbose := OS.get_cmdline_user_args().has("verbose")
	for theme in THEMES:
		var scene := (load("res://examples/adventure/adventure.tscn") as PackedScene).instantiate() as AdventureScene
		scene.force_replay = true
		scene.auto_begin = false
		scene.record_live = false
		scene.start_theme = theme
		root.add_child(scene)
		for i in 4: await process_frame
		for path in files:
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
			if not parsed is Dictionary: continue
			var moves := await _stream(scene.view, parsed.get("chunks", []))
			_checked += 1
			for key in moves:
				var line := "%s %s: %s moved %.3f m after it showed" % [theme, path.get_file(), key, moves[key]]
				if verbose: print(line)
				_check(false, line)
		scene.queue_free()
		await process_frame
	print("layout stability smoke: %s (%d streams in %d themes, props and figures stay where they first showed)" % ["OK" if _failure.is_empty() else "FAIL " + _failure, _checked, THEMES.size()])
	quit(0 if _failure.is_empty() else 1)


## Streams one recording a chunk per frame, then lets it settle; returns {key: metres} for every
## watched part that moved after it first showed.
func _stream(view: OpenUIWorldView, chunks: Array) -> Dictionary:
	var first := {}
	var worst := {}
	for i in chunks.size():
		view.push(str((chunks[i] as Dictionary).get("text", "")))
		_watch(view, first, worst)
		if i % CHUNKS_PER_FRAME == 0: await process_frame
	view.end_stream()
	for i in 3:
		await process_frame
		_watch(view, first, worst)
	# a glide waits GLIDE_HOLD, then runs GLIDE_TIME: when one is pending, give it the time to show
	if _gliding(view):
		var until := Time.get_ticks_msec() + int((OpenUIWorldView.GLIDE_HOLD + OpenUIWorldView.GLIDE_TIME) * 1000.0) + 300
		while Time.get_ticks_msec() < until:
			await process_frame
			_watch(view, first, worst)
	var moves := {}
	for key in worst:
		if float(worst[key]) > TOLERANCE: moves[key] = worst[key]
	return moves


func _watch(view: OpenUIWorldView, first: Dictionary, worst: Dictionary) -> void:
	for key in view._nodes:
		var value: Variant = view._nodes[key]
		if not is_instance_valid(value) or not str(view._types.get(key, "")) in WATCHED: continue
		var part := value as Node3D
		if not view._appeared.has(key) or not part.is_visible_in_tree(): continue
		var id := "%s#%d" % [key, part.get_instance_id()]
		if not first.has(id):
			first[id] = part.global_position
			continue
		var moved := (first[id] as Vector3).distance_to(part.global_position)
		worst[id] = maxf(float(worst.get(id, 0.0)), moved)


func _gliding(view: OpenUIWorldView) -> bool:
	for key in view._nodes:
		var part: Variant = view._nodes[key]
		if not is_instance_valid(part) or not str(view._types.get(key, "")) in WATCHED: continue
		for meta in [OpenUIWorldView.GLIDE_PENDING_META, OpenUIWorldView.GLIDE_TWEEN_META]:
			if (part as Node3D).has_meta(meta): return true
	return false


func _check(condition: bool, message: String) -> void:
	if not condition and _failure.is_empty(): _failure = message

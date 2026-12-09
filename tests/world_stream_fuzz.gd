extends SceneTree

const DEFAULT_SEEDS := 80

var _streams := 0
var _mismatches := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var recordings := _world_recordings()
	if recordings.size() < 8:
		_fail("expected at least 8 world recordings, found %d" % recordings.size())
		return
	var seeds := _seed_count()
	for recording_index in recordings.size():
		var item: Dictionary = recordings[recording_index]
		for seed_index in seeds:
			var seed := recording_index * 1_000_003 + seed_index
			if not _stream_matches(str(item.path), str(item.source), seed):
				return
			_streams += 1
	print("world stream fuzz: %d streams, %d mismatches (%d recordings)" % [_streams, _mismatches, recordings.size()])
	quit(0)


func _stream_matches(label: String, source: String, seed: int) -> bool:
	var expected := _render_signature(source)
	var view := _make_view()
	var identities: Dictionary = {}
	var streamed := ""
	var previous_count := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var offset := 0
	while offset < source.length():
		var size := rng.randi_range(1, 56)
		var chunk := source.substr(offset, size)
		offset += chunk.length()
		streamed += chunk
		view.push(chunk)
		var next_count := view.rendered_node_count()
		if next_count < previous_count:
			view.free()
			return _fail("%s seed %d: part count regressed %d -> %d" % [label, seed, previous_count, next_count])
		previous_count = next_count
		if not _check_identities(view, identities, _completed_ids(streamed), label, seed):
			view.free()
			return false
	view.end_stream()
	var actual := _tree_signature(view)
	view.free()
	if not _same(expected, actual):
		return _fail("%s seed %d: final tree mismatch" % [label, seed])
	return true


func _check_identities(view: OpenUIWorldView, identities: Dictionary, complete_ids: Array[String], label: String, seed: int) -> bool:
	for id in identities:
		var node := view.statement_node(id)
		if node == null or node.get_instance_id() != identities[id]:
			return _fail("%s seed %d: completed statement %s lost node identity" % [label, seed, id])
	for id in complete_ids:
		if identities.has(id):
			continue
		var node := view.statement_node(id)
		if node != null:
			identities[id] = node.get_instance_id()
	return true


func _render_signature(source: String) -> Array:
	var view := _make_view()
	view.set_program(source)
	var signature := _tree_signature(view)
	view.free()
	return signature


func _tree_signature(view: OpenUIWorldView) -> Array:
	var mount := view.get_node_or_null("OpenUIWorldContent") as Node3D
	var result: Array = []
	if mount == null:
		return result
	for child in mount.get_children():
		if child is Node3D and child.has_meta("openui_managed"):
			result.append(_node_signature(child as Node3D))
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("key", "")) < str(b.get("key", ""))
	)
	return result


func _node_signature(node: Node3D) -> Dictionary:
	var children: Array = []
	for child in node.get_children():
		if child is Node3D and child.has_meta("openui_managed"):
			children.append(_node_signature(child as Node3D))
	children.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("key", "")) < str(b.get("key", ""))
	)
	return {
		"type": str(node.get_meta("openui_type", "")),
		"key": str(node.get_meta("openui_key", "")),
		"props": node.get_meta("openui_props", {}),
		"children": children,
	}


func _world_recordings() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for path in _find_files("res://examples", ".oui"):
		if not path.contains("/recordings/"):
			continue
		var source := FileAccess.get_file_as_string(path)
		var view := _make_view()
		view.set_program(source)
		var root_value: Variant = view.last_result.get("root")
		var is_world := root_value is Dictionary and str((root_value as Dictionary).get("type", "")) == "Area"
		if is_world:
			result.append({"path": path, "source": source})
		view.free()
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("path", "")) < str(b.get("path", ""))
	)
	return result


func _make_view() -> OpenUIWorldView:
	var view := OpenUIWorldView.new()
	view.interaction_enabled = false
	root.add_child(view)
	var anchors := {
		"table": Vector3(0, 0, 0),
		"card_row": Vector3(0, 0.01, 0.15),
		"dice_tray": Vector3(0.32, 0.01, 0.18),
		"enemy_floor": Vector3(0, 0, -0.5),
		"loot_spot": Vector3(0, 0, -0.4),
		"board": Vector3(-0.45, 0.0, -0.32),
		"storyteller": Vector3(0, 1.2, -0.8),
		"counter": Vector3(0, 0.0, 0.25),
		"shelf": Vector3(0.55, 0.0, 0.1),
		"hand": Vector3(0.2, 0.25, 0.45),
	}
	for name in anchors:
		var marker := Marker3D.new()
		marker.name = "Anchor_" + name
		marker.position = anchors[name]
		view.add_child(marker)
		view.register_anchor(name, marker)
	return view


func _completed_ids(source: String) -> Array[String]:
	var clean := OpenUILexer.preprocess(source)
	var end := _completed_end(clean)
	var result: Array[String] = []
	if end <= 0:
		return result
	for statement in OpenUIParser.parse(clean.substr(0, end)).statements:
		if not result.has(str(statement.id)):
			result.append(str(statement.id))
	return result


func _completed_end(source: String) -> int:
	var depth := 0
	var ternary := 0
	var quote := ""
	var escaped := false
	var completed := 0
	for i in source.length():
		var c := source[i]
		if escaped:
			escaped = false
			continue
		if not quote.is_empty():
			if c == "\\":
				escaped = true
			elif c == quote:
				quote = ""
			continue
		if c == "\"" or c == "'":
			quote = c
		elif ["(", "[", "{"].has(c):
			depth += 1
		elif [")", "]", "}"].has(c) and depth > 0:
			depth -= 1
		elif c == "?" and depth == 0:
			ternary += 1
		elif c == ":" and depth == 0 and ternary > 0:
			ternary -= 1
		elif c == "\n" and depth == 0 and ternary == 0:
			completed = i + 1
	return completed


func _find_files(path: String, suffix: String) -> Array[String]:
	var result: Array[String] = []
	var directory := DirAccess.open(path)
	if directory == null:
		return result
	directory.list_dir_begin()
	var name := directory.get_next()
	while not name.is_empty():
		var child := path.path_join(name)
		if directory.current_is_dir():
			if not name.begins_with("."):
				result.append_array(_find_files(child, suffix))
		elif name.ends_with(suffix):
			result.append(child)
		name = directory.get_next()
	directory.list_dir_end()
	result.sort()
	return result


func _seed_count() -> int:
	var args := OS.get_cmdline_user_args()
	var index := args.find("--seeds")
	return maxi(1, int(args[index + 1])) if index >= 0 and index + 1 < args.size() else DEFAULT_SEEDS


func _same(a: Variant, b: Variant) -> bool:
	if (a is int or a is float) and (b is int or b is float):
		return float(a) == float(b)
	if typeof(a) != typeof(b):
		return false
	if a is Array:
		if a.size() != b.size():
			return false
		for i in a.size():
			if not _same(a[i], b[i]):
				return false
		return true
	if a is Dictionary:
		if a.size() != b.size():
			return false
		for key in a:
			if not b.has(key) or not _same(a[key], b[key]):
				return false
		return true
	return a == b


func _fail(message: String) -> bool:
	_mismatches += 1
	push_error("world stream fuzz: " + message)
	print("world stream fuzz: %d streams, %d mismatches" % [_streams, _mismatches])
	quit(1)
	return false

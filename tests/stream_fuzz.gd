extends SceneTree

const DEFAULT_SEEDS := 160
const TRUNCATION_STRIDE := 16
const RESULT_KEYS: Array[String] = ["root", "state", "errors", "errorObjects", "unresolved", "orphans", "incomplete"]
const EDGE_PROGRAM := """root = Col([greeting, timer])
greeting = Text("hé🔥: escaped \\"quote\\" and \\\\ slash") // streamed Unicode and escapes
timer = Timer($seconds, "countdown")
$seconds = 90
"""
const MALFORMED: Array[String] = [
	'root = Col([Text("ok"), Text("truncated")',
	'root = Col([known, mystery])\nknown = Text("still here")\nmystery = MadeUpWidget({oops: true})',
	'root = first\nfirst = Text("old")\nfirst = Text("later wins")',
	'root = Col([title])\r\ntitle = Text("CRLF")\r\n',
	'Here is the UI:\n```openui\nroot = Text("fenced")\n```\nThanks!',
	'```\nroot = Col([Text("unclosed fence")])',
]

var _library: OpenUIComponentRegistry
var _mismatches := 0
var _streams := 0
var _recovery_cases := 0


func _initialize() -> void:
	_library = OpenUIComponentRegistry.from_file("res://addons/openui/library/intelligent_ui.spec.json")
	var seeds := _seed_count()
	var corpus := _corpus()
	# Guard against the corpus silently shrinking; new recordings only add to it.
	if corpus.size() < 79:
		_fail("expected at least 79 programs, found %d" % corpus.size())
		return
	for program_index in corpus.size():
		var item: Dictionary = corpus[program_index]
		var baseline := _batch(str(item.source))
		for seed_index in seeds:
			var seed := program_index * 1_000_003 + seed_index
			if not _stream_matches(str(item.name), str(item.source), baseline, seed): return
			_streams += 1
			if seed_index % TRUNCATION_STRIDE == 0 and not item.source.is_empty():
				var rng := RandomNumberGenerator.new()
				rng.seed = seed + 0x51A7
				var prefix: String = item.source.substr(0, rng.randi_range(0, item.source.length() - 1))
				if not _stream_matches(str(item.name) + " (truncated)", prefix, _batch(prefix), seed + 0x7A11, true): return
				_recovery_cases += 1
	for seed_index in seeds:
		for case_index in MALFORMED.size():
			var source := MALFORMED[case_index]
			if not _stream_matches("malformed/%d" % case_index, source, _batch(source), seed_index * 101 + case_index, true): return
			_recovery_cases += 1
	print("stream fuzz: %d streams, %d mismatches (%d recovery cases)" % [_streams, _mismatches, _recovery_cases])
	quit(0)


func _stream_matches(label: String, source: String, expected: Dictionary, seed: int, recovery := false) -> bool:
	var view := OpenUIView.new()
	view.library = _library
	view.reveal_pacing = false
	root.add_child(view)
	var identities := {}
	var previous_count := 0
	var streamed := ""
	var offset := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	while offset < source.length():
		var size := 1 if seed % DEFAULT_SEEDS == 0 else rng.randi_range(1, 64)
		var chunk := source.substr(offset, size)
		offset += chunk.length()
		streamed += chunk
		view.push(chunk)
		var next_count := view.rendered_node_count()
		if next_count < previous_count:
			view.free()
			return _fail("%s seed %d: node count shrank %d -> %d" % [label, seed, previous_count, next_count])
		previous_count = next_count
		if not source.contains("```") and not _check_identities(view, identities, _completed_ids(streamed), label, seed):
			view.free()
			return false
	var actual := view.end_stream()
	var state := view.state_snapshot()
	if not _same_result(expected, actual) or not _same(expected.get("state", {}), state):
		var difference := _difference(expected, actual)
		view.free()
		return _fail("%s seed %d: %s" % [label, seed, difference])
	if recovery and not _valid_partial(actual):
		view.free()
		return _fail("%s seed %d: invalid partial result" % [label, seed])
	view.free()
	return true


func _check_identities(view: OpenUIView, identities: Dictionary, complete_ids: Array[String], label: String, seed: int) -> bool:
	for id in identities:
		var current := view.statement_node(id)
		if current == null or current.get_instance_id() != identities[id]:
			return _fail("%s seed %d: completed statement %s lost node identity" % [label, seed, id])
	for id in complete_ids:
		if identities.has(id): continue
		var node := view.statement_node(id)
		if node != null: identities[id] = node.get_instance_id()
	return true


func _completed_ids(source: String) -> Array[String]:
	var clean := OpenUILexer.preprocess(source)
	var end := _completed_end(clean)
	var result: Array[String] = []
	if end <= 0: return result
	for statement in OpenUIParser.parse(clean.substr(0, end)).statements:
		if not result.has(str(statement.id)): result.append(str(statement.id))
	return result


func _completed_end(source: String) -> int:
	var depth := 0
	var ternary := 0
	var quote := ""
	var escaped := false
	var completed := 0
	for i in source.length():
		var c := source[i]
		if escaped: escaped = false; continue
		if not quote.is_empty():
			if c == "\\": escaped = true
			elif c == quote: quote = ""
			continue
		if c == "\"" or c == "'": quote = c
		elif ["(", "[", "{"].has(c): depth += 1
		elif [")", "]", "}"].has(c) and depth > 0: depth -= 1
		elif c == "?" and depth == 0: ternary += 1
		elif c == ":" and depth == 0 and ternary > 0: ternary -= 1
		elif c == "\n" and depth == 0 and ternary == 0: completed = i + 1
	return completed


func _batch(source: String) -> Dictionary:
	var view := OpenUIView.new()
	view.library = _library
	view.reveal_pacing = false
	root.add_child(view)
	var result := view.set_program(source).duplicate(true)
	result.state = view.state_snapshot()
	view.free()
	return result


func _valid_partial(result: Dictionary) -> bool:
	if not result.get("errors", []) is Array or not result.get("state", {}) is Dictionary: return false
	var rendered: Variant = result.get("root")
	return rendered == null or (rendered is Dictionary and rendered.has("type") and rendered.has("props"))


func _same_result(expected: Dictionary, actual: Dictionary) -> bool:
	for key in RESULT_KEYS:
		if not _same(expected.get(key), actual.get(key)): return false
	return true


func _difference(expected: Dictionary, actual: Dictionary) -> String:
	for key in RESULT_KEYS:
		if not _same(expected.get(key), actual.get(key)):
			return "%s expected %s got %s" % [key, _short(expected.get(key)), _short(actual.get(key))]
	return "state snapshot differs"


func _same(a: Variant, b: Variant) -> bool:
	if (a is int or a is float) and (b is int or b is float): return float(a) == float(b)
	if typeof(a) != typeof(b): return false
	if a is Array:
		if a.size() != b.size(): return false
		for i in a.size():
			if not _same(a[i], b[i]): return false
		return true
	if a is Dictionary:
		if a.size() != b.size(): return false
		for key in a:
			if not b.has(key) or not _same(a[key], b[key]): return false
		return true
	return a == b


func _corpus() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for path in _find_files("res://tests/fixtures", ".oui"):
		result.append({"name": path, "source": FileAccess.get_file_as_string(path)})
	for path in _find_files("res://tests/fixtures", "chunks.json"):
		var chunks: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		result.append({"name": path, "source": "".join(chunks)})
	for path in _find_files("res://examples", ".oui"):
		if path.contains("/recordings/"):
			result.append({"name": path, "source": FileAccess.get_file_as_string(path)})
	result.append({"name": "synthetic/edge-cases", "source": EDGE_PROGRAM})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.name < b.name)
	return result


func _find_files(path: String, suffix: String) -> Array[String]:
	var result: Array[String] = []
	var directory := DirAccess.open(path)
	if directory == null: return result
	directory.list_dir_begin()
	var name := directory.get_next()
	while not name.is_empty():
		var child := path.path_join(name)
		if directory.current_is_dir():
			if not name.begins_with("."): result.append_array(_find_files(child, suffix))
		elif name.ends_with(suffix): result.append(child)
		name = directory.get_next()
	directory.list_dir_end()
	result.sort()
	return result


func _seed_count() -> int:
	var args := OS.get_cmdline_user_args()
	var index := args.find("--seeds")
	return maxi(1, int(args[index + 1])) if index >= 0 and index + 1 < args.size() else DEFAULT_SEEDS


func _short(value: Variant) -> String:
	var text := JSON.stringify(value)
	return text if text.length() <= 300 else text.substr(0, 297) + "..."


func _fail(message: String) -> bool:
	_mismatches += 1
	push_error("stream fuzz: " + message)
	print("stream fuzz: %d streams, %d mismatches (%d recovery cases)" % [_streams, _mismatches, _recovery_cases])
	quit(1)
	return false

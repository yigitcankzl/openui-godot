extends SceneTree

## Incremental evaluation must equal a from-scratch parse at every push, and re-evaluation after
## $state / Query changes must equal a from-scratch parse of the same text.

const KEYS: Array[String] = ["root", "state", "errors", "errorObjects", "unresolved", "orphans", "incomplete", "statements"]
const SEEDS := 2

var _library: OpenUIComponentRegistry
var _checks := 0
var _mismatches := 0
var _reused := 0
var _evaluated := 0


func _initialize() -> void:
	_library = OpenUIComponentRegistry.from_file("res://addons/openui/library/intelligent_ui.spec.json")
	var seeds := SEEDS
	var args := OS.get_cmdline_user_args()
	if args.has("--seeds"): seeds = int(args[args.find("--seeds") + 1])
	var corpus := _corpus()
	for item in corpus:
		for seed in seeds:
			if not _stream(str(item.name), str(item.source), seed): break
		if not _state_changes(str(item.name), str(item.source)): break
		if _mismatches > 0: break
	for source in _random_programs(_random_count()):
		for seed in seeds:
			if not _stream("random", source, seed): break
		if not _state_changes("random", source): break
		if _mismatches > 0: break
	for source in _extra_programs():
		for seed in seeds:
			if not _stream("extra", source, seed): break
		if not _state_changes("extra", source): break
	print("incremental equivalence: %d programs, %d checks, %d mismatches (%d statements evaluated, %d reused from cache)" % [corpus.size(), _checks, _mismatches, _evaluated, _reused])
	quit(1 if _mismatches > 0 else 0)


func _random_count() -> int:
	var args := OS.get_cmdline_user_args()
	return int(args[args.find("--programs") + 1]) if args.has("--programs") else 40


## Random programs mixing forward references, redefinitions, cycles, ternaries on $state, Each, bindings and
## member access, in random statement order.
static func _random_programs(count: int) -> Array[String]:
	var rng := RandomNumberGenerator.new()
	rng.seed = 987654
	var programs: Array[String] = []
	for n in count:
		var ids: Array[String] = []
		for i in rng.randi_range(3, 8): ids.append("s%d" % i)
		var all: Array[String] = []
		for id in ids:
			var other := ids[rng.randi_range(0, ids.size() - 1)]
			var text := ""
			match rng.randi_range(0, 7):
				0: text = 'Text("%s v%d")' % [id, rng.randi_range(0, 3)]
				1: text = 'Text($a == 1 ? "one" : "other")'
				2: text = 'Col([%s, %s])' % [other, ids[rng.randi_range(0, ids.size() - 1)]]
				3: text = 'Col(Each([1, 2, 3], it, Text("n" + it)))'
				4: text = 'Input("f_%s", $b, "hint")' % id
				5: text = 'Text(%s.text + "!")' % other
				6: text = 'Card([%s, Text($a ? "t" : "f")])' % other
				_: text = '%s' % other
			all.append("%s = %s" % [id, text])
		all.append("$a = %d" % rng.randi_range(0, 2))
		all.append('$b = "x"')
		var root_kids: Array[String] = []
		for i in rng.randi_range(1, 5): root_kids.append(ids[rng.randi_range(0, ids.size() - 1)])
		all.append("root = Col([%s])" % ", ".join(root_kids))
		if rng.randf() < 0.4: all.append("%s = Text(\"redefined\")" % ids[rng.randi_range(0, ids.size() - 1)])
		for i in range(all.size() - 1, 0, -1):
			if rng.randf() < 0.5:
				var j := rng.randi_range(0, i)
				var swap := all[i]
				all[i] = all[j]
				all[j] = swap
		programs.append("\n".join(all) + "\n")
	return programs


static func _extra_programs() -> Array[String]:
	return [
		# Shared statements, redefinition, forward refs, cycles, ternaries, Each scope, comments and strings with markers.
		'root = Col([a, b, a, loop1, each])\n# comment\na = Text("x # not a comment // either")\nb = Text(a.text + "y")\nloop1 = Col([loop2])\nloop2 = Col([loop1, late])\neach = Col(Each([1, 2, 3], n, Text("n" + n)))\na = Text("redefined")\nlate = Text("late")\n',
		'$mode = "a"\nroot = Col([Text($mode == "a" ? "is a" : "other", "body"), Input("n", $mode, "t"), missing])\n$extra = 5\nmissing = Text("now")\n',
		'root = Stack([card])\n\n\ncard = Card([Text("multi\nline # string"), Text(\'single\')])\n// trailing\n',
		'   \n  root = Col([t])\n\nt = Text("lead")  \n\n',
		# Fenced, CRLF, unclosed and malformed model output.
		'Here is the UI:\n```openui\nroot = Col([a, b])\na = Text("fenced")\n```\nb = Text("outside")\nThanks!',
		'```\nroot = Col([Text("unclosed fence")])',
		'root = Col([title])\r\ntitle = Text("CRLF")  // c\r\n# x\r\n',
		'root = Col([Text("ok"), Text("truncated")',
		'root = Col([known, mystery])\nknown = Text("still here")\nmystery = MadeUpWidget({oops: true})',
		'root = first\nfirst = Text("old")\nfirst = Text("later wins")',
	]


func _stream(label: String, source: String, seed: int) -> bool:
	var stream := OpenUIStreamParser.new(_library.spec, _library.functions, true)
	var reference := OpenUIProgram.new(_library.spec, _library.functions, true)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed * 7919 + source.length()
	var offset := 0
	while offset < source.length():
		var size := 1 if seed == 0 else rng.randi_range(1, 64)
		var chunk := source.substr(offset, size)
		offset += chunk.length()
		var actual := stream.push(chunk)
		var text := stream.source_text()
		var expected := reference.parse(text)
		expected.errors = expected.errors.filter(func(error: Dictionary) -> bool: return error.code != "no-root")
		expected.errorObjects = expected.errorObjects.filter(func(error: Dictionary) -> bool: return error.code != "no-root")
		_checks += 1
		_evaluated += stream.program().evaluated_count
		_reused += stream.program().get("_statement_order").size() - stream.program().evaluated_count
		var cleaned: String = stream.get("_cleaned")
		if not source.contains("```") and cleaned != OpenUILexer.preprocess(source.substr(0, offset)):
			return _fail("%s seed %d @%d: cleaned text differs" % [label, seed, offset])
		for key in KEYS:
			if not _same(expected.get(key), actual.get(key)):
				return _fail("%s seed %d @%d: %s expected %s got %s" % [label, seed, offset, key, _short(expected.get(key)), _short(actual.get(key))])
	return true


func _state_changes(label: String, source: String) -> bool:
	var program := OpenUIProgram.new(_library.spec, _library.functions, true)
	program.parse(source)
	var rng := RandomNumberGenerator.new()
	rng.seed = source.length()
	var names: Array = program.state.keys()
	for round in 4:
		for name in names:
			program.state[name] = [null, true, 3, "x", "", 7.5, "#ff0000"][rng.randi_range(0, 6)]
		var actual := program.reevaluate()
		var reference := OpenUIProgram.new(_library.spec, _library.functions, true)
		reference.state = program.state.duplicate(true)
		var expected := reference.parse(source)
		_checks += 1
		for key in KEYS:
			if not _same(expected.get(key), actual.get(key)):
				return _fail("%s state round %d: %s expected %s got %s" % [label, round, key, _short(expected.get(key)), _short(actual.get(key))])
	# Query result change.
	var queries := program.runtime_calls("query")
	for query in queries:
		program.runtime_values[query.statementId] = {"rows": [1, 2, 3]}
		var actual := program.reevaluate()
		var reference := OpenUIProgram.new(_library.spec, _library.functions, true)
		reference.state = program.state.duplicate(true)
		reference.runtime_values = program.runtime_values.duplicate(true)
		var expected := reference.parse(source)
		_checks += 1
		for key in KEYS:
			if not _same(expected.get(key), actual.get(key)):
				return _fail("%s query %s: %s expected %s got %s" % [label, query.statementId, key, _short(expected.get(key)), _short(actual.get(key))])
	return true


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
		if path.contains("/recordings/"): result.append({"name": path, "source": FileAccess.get_file_as_string(path)})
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


func _short(value: Variant) -> String:
	var text := JSON.stringify(value)
	return text if text.length() <= 400 else text.substr(0, 397) + "..."


func _fail(message: String) -> bool:
	_mismatches += 1
	push_error("incremental equivalence: " + message)
	return false

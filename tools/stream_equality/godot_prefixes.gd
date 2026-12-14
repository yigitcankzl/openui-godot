extends SceneTree

## Our side of the streaming-equality check (tools/stream_equality/run.mjs drives it).
##
## Streams every program of the corpus into OpenUIStreamParser one character at a time and writes the
## canonical result after every push (and after end()) as JSON lines. run.mjs replays the same text through
## @openuidev/lang-core's streaming parser and compares each prefix.
##
##   godot --headless -s tools/stream_equality/godot_prefixes.gd -- --out <file or - for stdout> [--only <substring>]
##       [--random <count>]   random programs from each of the two incremental generators (default 100)
##
## Output, one JSON value per line:
##   {"case": name, "library": id, "source": text}   starts a program
##   {...canonical...} or "="                         the result after each pushed character ("=": unchanged)
##   {"end": {...canonical...}}                       the result after end()
##   {"done": count}                                  last line

const FIXTURES := "res://tests/fixtures"
const LIBRARIES := {
	"intelligent_ui": "res://addons/openui/library/intelligent_ui.spec.json",
	"default": "res://addons/openui/library/default.spec.json",
	"game": "res://addons/openui/library/game.spec.json",
	"world": "res://addons/openui/library/world.spec.json",
}
const LIBRARY_ORDER: Array[String] = ["intelligent_ui", "default", "game", "world"]
const RANDOM_PROGRAMS := 100

var _specs := {}
var _names := {}
var _out: FileAccess
var _cases := 0
var _random := RANDOM_PROGRAMS


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out_path := args[args.find("--out") + 1] if args.has("--out") else "user://stream_equality.jsonl"
	var only := args[args.find("--only") + 1] if args.has("--only") else ""
	if args.has("--random"): _random = int(args[args.find("--random") + 1])
	_specs["fixture"] = _json(FIXTURES + "/library.json")
	for id in LIBRARIES:
		_specs[id] = _json(LIBRARIES[id])
		var names := {}
		for name in (_specs[id] as Dictionary).get("schema", {}).get("properties", {}): names[name] = true
		_names[id] = names
	if out_path != "-":
		_out = FileAccess.open(out_path, FileAccess.WRITE)
		if _out == null:
			push_error("cannot write " + out_path)
			quit(2)
			return
	for item in corpus():
		if only.is_empty() or str(item.name).contains(only): _stream(item)
	_emit(JSON.stringify({"done": _cases}))
	if _out != null: _out.close()
	quit(0)


## Every program the repository streams in its tests: the conformance fixtures (with their own library),
## the upstream default-library examples, every recorded answer (.oui and the raw chunks of .ouirec live
## recordings), the hand-written examples, and the stream fuzzers' synthetic and random programs.
func corpus() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for path in _find_files(FIXTURES, ".oui"):
		result.append({"name": path, "library": "fixture", "source": _read(path)})
	for path in _find_files(FIXTURES, "chunks.json"):
		result.append({"name": path, "library": "fixture", "source": "".join(_json(path))})
	var examples: Dictionary = _json(FIXTURES + "/default_library_examples.json")
	for example in examples.examples:
		result.append({"name": "default_library_examples/" + str(example.title), "library": "default", "source": str(example.program)})
	for root_path in ["res://examples", "res://addons"]:
		for path in _find_files(root_path, ".oui"):
			if path.begins_with("res://examples/integrations/"): continue
			var source := _read(path)
			result.append({"name": path, "library": _pick_library(source), "source": source})
		for path in _find_files(root_path, ".ouirec"):
			var recording: Dictionary = _json(path)
			var text := ""
			for chunk in recording.get("chunks", []): text += str(chunk.text)
			result.append({"name": path, "library": _pick_library(text), "source": text})
	var stream_fuzz: GDScript = load("res://tests/stream_fuzz.gd")
	result.append({"name": "stream_fuzz/edge-cases", "library": "intelligent_ui", "source": stream_fuzz.EDGE_PROGRAM})
	for i in stream_fuzz.MALFORMED.size():
		result.append({"name": "stream_fuzz/malformed/%d" % i, "library": "intelligent_ui", "source": stream_fuzz.MALFORMED[i]})
	var equiv: GDScript = load("res://tests/incremental_equiv.gd")
	var view: GDScript = load("res://tests/incremental_view.gd")
	var generated := {
		"incremental_equiv/random": equiv._random_programs(_random),
		"incremental_equiv/extra": equiv._extra_programs(),
		"incremental_view/random": view._random_programs(_random),
		"incremental_view/extra": view._extra(),
	}
	for label in generated:
		var sources: Array = generated[label]
		for i in sources.size():
			result.append({"name": "%s/%d" % [label, i], "library": "intelligent_ui", "source": sources[i]})
	return result


## One output line, to the --out file or, with `--out -`, to stdout.
func _emit(line: String) -> void:
	if _out != null: _out.store_line(line)
	else: printraw(line + "\n")


func _stream(item: Dictionary) -> void:
	_cases += 1
	var source := str(item.source)
	var library := str(item.library)
	_emit(JSON.stringify({"case": item.name, "library": library, "source": source}))
	var stream := OpenUIStreamParser.new(_specs[library], _functions(library))
	var previous := ""
	for i in source.length():
		var line := _canonical(stream.push(source[i]))
		_emit("\"=\"" if line == previous else line)
		previous = line
	_emit("{\"end\":%s}" % _canonical(stream.end()))


## The fixture library's @Upper as the fixtures define it. Every other library's functions are host
## functions that lang-core does not ship, so both sides use the same stand-in: it returns its first argument.
func _functions(library: String) -> Dictionary:
	var result := {}
	var spec: Dictionary = _specs[library]
	for name in spec.get("schema", {}).get("functions", {}):
		if library == "fixture" and name == "Upper":
			result[name] = func(args: Dictionary) -> String: return str(args.get("text", "")).to_upper()
		else:
			var params: Dictionary = spec.schema.functions[name].get("params", {})
			var first := str(params.get("properties", {}).keys()[0]) if not params.get("properties", {}).is_empty() else ""
			result[name] = func(args: Dictionary) -> Variant: return args.get(first)
	return result


## The canonical form of the fixtures README ("How the tree is summarized"): root, errors as {code,
## statementId}, unresolved, orphans, incomplete and state.
func _canonical(result: Dictionary) -> String:
	var errors: Array = []
	for error in result.get("errors", []):
		var entry := {"code": error.get("code")}
		if error.get("statementId") != null and str(error.get("statementId")) != "": entry.statementId = error.statementId
		errors.append(entry)
	return JSON.stringify({
		"root": result.get("root"),
		"errors": errors,
		"unresolved": result.get("unresolved", []),
		"orphans": result.get("orphans", []),
		"incomplete": result.get("incomplete", false),
		"state": result.get("state", {}),
	}, "", true, true)


## The bundled library whose component names the program uses most (string literals ignored).
func _pick_library(text: String) -> String:
	var strings := RegEx.create_from_string("\"(?:[^\"\\\\]|\\\\.)*\"?")
	var calls := RegEx.create_from_string("\\b([A-Z][A-Za-z0-9_]*)\\s*\\(")
	var used := {}
	for found in calls.search_all(strings.sub(text, "\"\"", true)): used[found.get_string(1)] = true
	var best := "intelligent_ui"
	var best_score := 0
	for id in LIBRARY_ORDER:
		var score := 0
		for name in used: if (_names[id] as Dictionary).has(name): score += 1
		if score > best_score:
			best = id
			best_score = score
	return best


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


func _read(path: String) -> String:
	return FileAccess.get_file_as_string(path)


func _json(path: String) -> Variant:
	return JSON.parse_string(_read(path))

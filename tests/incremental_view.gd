extends SceneTree

## The incrementally reconciled tree must show exactly what a from-scratch render of the same program
## shows, at every push and after $state changes.

const SEEDS := 2

var _library: OpenUIComponentRegistry
var _checks := 0
var _mismatches := 0
var _visited := 0
var _nodes_total := 0


func _initialize() -> void:
	_library = OpenUIComponentRegistry.from_file("res://addons/openui/library/intelligent_ui.spec.json")
	var seeds := SEEDS
	var args := OS.get_cmdline_user_args()
	if args.has("--seeds"): seeds = int(args[args.find("--seeds") + 1])
	var corpus := _corpus()
	for item in corpus:
		for seed in seeds:
			if not _stream(str(item.name), str(item.source), seed): break
		if _mismatches > 0: break
	if _mismatches == 0:
		for source in _extra():
			for seed in seeds:
				if not _stream("extra", source, seed): break
	if _mismatches == 0:
		for source in _random_programs(_random_count()):
			for seed in seeds:
				if not _stream("random", source, seed): break
			if _mismatches > 0: break
	if _mismatches == 0: _state_changes()
	if _mismatches == 0: _bounded_work()
	print("incremental view: %d programs, %d checks, %d mismatches (%d of %d nodes visited by reconcile)" % [corpus.size(), _checks, _mismatches, _visited, _nodes_total])
	quit(1 if _mismatches > 0 else 0)


static func _extra() -> Array[String]:
	return [
		'root = Col([a, b, a, Text("inline"), c])\na = Text("shared")\nb = Card([Text("in card"), a])\n',
		'root = Col([a, b, c, d])\nd = Text("last")\nc = Text("third")\nb = Text("second")\na = Text("first")\n',
		'root = Col([x])\nx = Text("one")\nx = Text("two")\nroot = Col([x, Text("more")])\n',
		'root = Col([a, Row([b, c])])\na = Text("a")\nb = Text("b")\nc = Text("c")\nroot = Col([Row([b, c]), a])\n',
	]


func _random_count() -> int:
	var args := OS.get_cmdline_user_args()
	return int(args[args.find("--programs") + 1]) if args.has("--programs") else 40


## Random trees of Col/Row/Card statements: shared children, forward references, redefinitions, inline nodes.
static func _random_programs(count: int) -> Array[String]:
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242
	var programs: Array[String] = []
	for n in count:
		var ids: Array[String] = []
		for i in rng.randi_range(3, 9): ids.append("s%d" % i)
		var lines: Array[String] = []
		for id in ids:
			var kind := rng.randi_range(0, 3)
			var kids: Array[String] = []
			for i in rng.randi_range(0, 4):
				match rng.randi_range(0, 2):
					0: kids.append(ids[rng.randi_range(0, ids.size() - 1)])
					1: kids.append('Text("t%d")' % rng.randi_range(0, 9))
					_: kids.append(ids[rng.randi_range(0, ids.size() - 1)])
			if kind == 0 or kids.is_empty(): lines.append('%s = Text("%s v%d")' % [id, id, rng.randi_range(0, 3)])
			else: lines.append("%s = %s([%s])" % [id, ["Col", "Row", "Card"][kind - 1], ", ".join(kids)])
		var root_kids: Array[String] = []
		for i in rng.randi_range(1, 5): root_kids.append(ids[rng.randi_range(0, ids.size() - 1)])
		var all: Array[String] = ["root = Col([%s])" % ", ".join(root_kids)]
		all.append_array(lines)
		if rng.randf() < 0.4: all.append("root = Col([%s, Text(\"tail\")])" % ", ".join(root_kids.slice(0, 2)))
		if rng.randf() < 0.4: all.append(lines[rng.randi_range(0, lines.size() - 1)].replace("v", "w"))
		if rng.randf() < 0.5:
			for i in range(all.size() - 1, 0, -1):
				var j := rng.randi_range(0, i)
				var swap := all[i]
				all[i] = all[j]
				all[j] = swap
		programs.append("\n".join(all) + "\n")
	return programs


func _stream(label: String, source: String, seed: int) -> bool:
	var view := _view()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed * 104729 + source.length()
	var offset := 0
	while offset < source.length():
		var chunk := source.substr(offset, 1 if seed == 0 else rng.randi_range(1, 48))
		offset += chunk.length()
		view.push(chunk)
		_visited += view.reconciled_count
		_nodes_total += view.rendered_node_count()
		var stream: OpenUIStreamParser = view.get("_stream")
		var reference := _view()
		reference.set_program(stream.source_text())
		_checks += 1
		var actual := _signature(view, view)
		var expected := _signature(reference, reference)
		reference.free()
		if not _same(actual, expected):
			view.free()
			return _fail("%s seed %d @%d: tree differs\n  program %s\n  streamed %s\n  fresh    %s" % [label, seed, offset, JSON.stringify(source), _short(actual), _short(expected)])
	view.end_stream()
	var reference := _view()
	reference.set_program(source)
	var ok := _same(_signature(view, view), _signature(reference, reference))
	reference.free()
	view.free()
	return true if ok else _fail("%s seed %d: final tree differs" % [label, seed])


## Once the list statement is complete, a push must evaluate and reconcile a bounded number of statements
## and nodes however long the program already is.
func _bounded_work() -> bool:
	var ids: Array[String] = []
	var lines: Array[String] = []
	for i in 399: ids.append("item%d" % i)
	lines.append("root = Col([%s])" % ", ".join(ids))
	for i in 399: lines.append('item%d = Text("Streaming row %d")' % [i, i])
	var source := "\n".join(lines) + "\n"
	var view := _view()
	var root_end := source.find("\n") + 1
	view.push(source.substr(0, root_end))
	var worst_nodes := 0
	var worst_statements := 0
	var offset := root_end
	while offset < source.length():
		view.push(source.substr(offset, 12))
		offset += 12
		worst_nodes = maxi(worst_nodes, view.reconciled_count)
		worst_statements = maxi(worst_statements, view.get("_program").evaluated_count)
	view.end_stream()
	view.free()
	print("bounded work: <= %d nodes reconciled and <= %d statements evaluated per 12-character push (399 rows)" % [worst_nodes, worst_statements])
	_checks += 1
	if worst_nodes > 6 or worst_statements > 6: return _fail("per-push work grew with program size: %d nodes, %d statements" % [worst_nodes, worst_statements])
	return true


func _state_changes() -> bool:
	var source := FileAccess.get_file_as_string("res://examples/tavern_3d/recordings/mara_quests.oui")
	var program := 'root = Col([Input("name", $name, "Your name"), Text("Hello " + $name), Checkbox("ok", "Agree", $ok), Text($ok ? "agreed" : "waiting"), Col([Text($name)])])\n$name = "Ada"\n$ok = false\n'
	var view := _view()
	view.set_program(program)
	for round in 4:
		view.get("_program").state["name"] = ["Bob", "", "Ünï", "x"][round]
		view.get("_program").state["ok"] = round % 2 == 0
		view.call("_rerender")
		var reference := _view()
		reference.set_program(program)
		reference.get("_program").state["name"] = view.get("_program").state["name"]
		reference.get("_program").state["ok"] = view.get("_program").state["ok"]
		reference.call("_rerender")
		_checks += 1
		var same := _same(_signature(view, view), _signature(reference, reference))
		reference.free()
		if not same:
			view.free()
			return _fail("state round %d: tree differs" % round)
	view.free()
	return true


func _view() -> OpenUIView:
	var view := OpenUIView.new()
	view.library = _library
	view.reveal_pacing = false
	root.add_child(view)
	return view


## Visible managed nodes in tree order with their display props.
func _signature(view: OpenUIView, node: Node) -> Array:
	var out: Array = []
	for child in node.get_children():
		if not child is Control: continue
		if child.has_meta("openui_managed"):
			if not child.visible: continue
			out.append({"type": child.get_meta("openui_type"), "props": view.call("_resolve_bindings", child.get_meta("openui_props")), "children": _signature(view, child)})
		else:
			out.append_array(_signature(view, child))
	return out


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
	return text if text.length() <= 600 else text.substr(0, 597) + "..."


func _fail(message: String) -> bool:
	_mismatches += 1
	push_error("incremental view: " + message)
	return false

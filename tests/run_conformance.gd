extends SceneTree

const FIXTURES := "res://tests/fixtures"
const AREAS: Array[String] = ["actions", "editing", "entry", "errors", "evaluation", "grammar", "state", "streaming"]

var _spec: Dictionary
var _passed := 0
var _total := 0
var _l2_passed := 0
var _l2_total := 0


func _initialize() -> void:
	_spec = _json(FIXTURES + "/library.json")
	for area in AREAS:
		var cases := _directories(FIXTURES + "/" + area)
		for case_name in cases:
			_run_case(area + "/" + case_name)
	for area in AREAS:
		for case_name in _directories(FIXTURES + "/" + area):
			var directory := FIXTURES + "/" + area + "/" + case_name
			if FileAccess.file_exists(directory + "/interactions.json"):
				_run_interactions(area + "/" + case_name, directory)
	print("L1 conformance: %d/%d" % [_passed, _total])
	print("L2 conformance: %d/%d" % [_l2_passed, _l2_total])
	print("official conformance: %d/%d (%d L1 + %d L2)" % [_passed + _l2_passed, _total + _l2_total, _passed, _l2_passed])
	quit(0 if _passed == _total and _total == 59 and _l2_passed == _l2_total and _l2_total == 12 else 1)


func _run_case(id: String) -> void:
	_total += 1
	var directory := FIXTURES + "/" + id
	var diffs: Array[String] = []
	if FileAccess.file_exists(directory + "/validation.json"):
		diffs = _run_validation(directory)
	else:
		diffs = _run_program(id, directory)
	if diffs.is_empty():
		_passed += 1
		print("PASS " + id)
	else:
		print("FAIL %s: %s" % [id, diffs[0]])


func _run_program(id: String, directory: String) -> Array[String]:
	var expected: Dictionary = _json(directory + "/expected.json")
	if FileAccess.file_exists(directory + "/chunks.json"):
		var chunks: Array = _json(directory + "/chunks.json")
		var stream := OpenUIStreamParser.new(_spec, {"Upper": _upper})
		for chunk in chunks: stream.push(chunk)
		var diffs := _check(expected, stream.end(), id)
		for i in diffs.size(): diffs[i] = "streamed " + diffs[i]
		var batch := OpenUIProgram.new(_spec, {"Upper": _upper}).parse("".join(chunks))
		var batch_diffs := _check(expected, batch, id)
		for diff in batch_diffs: diffs.append("batch " + diff)
		return diffs
	var input := _read(directory + "/input.oui")
	var program := OpenUIProgram.new(_spec, {"Upper": _upper})
	var actual: Dictionary
	if FileAccess.file_exists(directory + "/patch.oui"):
		var merged := program.merge(input, _read(directory + "/patch.oui"))
		actual = program.parse(merged.text)
		actual.statements = merged.statements
	else:
		actual = program.parse(input)
	return _check(expected, actual, id)


func _run_validation(directory: String) -> Array[String]:
	var fixture: Dictionary = _json(directory + "/validation.json")
	var diffs: Array[String] = []
	for i in fixture.cases.size():
		var item: Dictionary = fixture.cases[i]
		var valid := OpenUIValidation.is_valid(item.value, item.rules)
		if valid != item.valid:
			diffs.append("validation case %d expected %s got %s" % [i, item.valid, valid])
	return diffs


func _run_interactions(id: String, directory: String) -> void:
	_l2_total += 1
	var fixture: Dictionary = _json(directory + "/interactions.json")
	var events: Array[Dictionary] = []
	var tool_calls: Array[Dictionary] = []
	var view := OpenUIView.new()
	view.library = OpenUIComponentRegistry.new(_spec)
	view.reveal_pacing = false
	view.action.connect(func(event: Dictionary) -> void: events.append(event.duplicate(true)))
	root.add_child(view)
	var index := 0
	while index < fixture.interactions.size() and fixture.interactions[index].has("tool"):
		_register_fixture_tool(view, fixture.interactions[index], tool_calls)
		index += 1
	view.set_program(_read(directory + "/input.oui"))
	var diffs: Array[String] = []
	while index < fixture.interactions.size():
		var step: Dictionary = fixture.interactions[index]
		if step.has("tool"):
			_register_fixture_tool(view, step, tool_calls)
		elif step.has("click"):
			var button := view.statement_node(str(step.click)) as Button
			if button == null: diffs.append("step %d: nothing rendered for %s" % [index, step.click]); break
			button.pressed.emit()
		elif step.has("type"):
			var pair: Array = step.type
			var outer := view.statement_node(str(pair[0]))
			if outer == null: diffs.append("step %d: nothing rendered for %s" % [index, pair[0]]); break
			var input := OpenUIInputComponents.field(outer) as LineEdit
			input.text = str(pair[1])
			input.text_changed.emit(str(pair[1]))
		index += 1
	var expected: Dictionary = fixture.expected
	var wanted_events: Array = expected.get("events", [])
	if events.size() != wanted_events.size():
		diffs.append("events expected %s got %s" % [_short(wanted_events), _short(events)])
	else:
		for i in wanted_events.size():
			for key in wanted_events[i]:
				if not _same(wanted_events[i][key], events[i].get(key)):
					diffs.append("event %d.%s expected %s got %s" % [i, key, _short(wanted_events[i][key]), _short(events[i].get(key))])
	var state := view.state_snapshot()
	for key in expected.get("state", {}):
		if not _same(expected.state[key], state.get(key)):
			diffs.append("state %s expected %s got %s" % [key, _short(expected.state[key]), _short(state.get(key))])
	if expected.has("toolCalls"):
		var unique_calls: Array[Dictionary] = []
		for call in tool_calls:
			if unique_calls.is_empty() or not _same(unique_calls.back(), call): unique_calls.append(call)
		if not _same(expected.toolCalls, unique_calls):
			diffs.append("toolCalls expected %s got %s" % [_short(expected.toolCalls), _short(unique_calls)])
	view.free()
	if diffs.is_empty():
		_l2_passed += 1
		print("PASS %s#interactions" % id)
	else:
		print("FAIL %s#interactions: %s" % [id, diffs[0]])


func _register_fixture_tool(view: OpenUIView, step: Dictionary, calls: Array[Dictionary]) -> void:
	var tool_name := str(step.tool)
	var result: Variant = step.get("result")
	view.register_tool(tool_name, func(args: Dictionary) -> Variant:
		calls.append({"tool": tool_name, "args": args.duplicate(true)})
		return result
	)


func _check(expected: Dictionary, actual: Dictionary, id: String) -> Array[String]:
	var diffs: Array[String] = []
	for key in ["root", "errors", "unresolved", "orphans", "incomplete"]:
		if not _matches(key, expected.get(key), actual.get(key)):
			diffs.append("%s expected %s got %s" % [key, _short(expected.get(key)), _short(actual.get(key))])
	for key in ["state", "statements", "errorObjects"]:
		if expected.has(key) and not _matches(key, expected[key], actual.get(key)):
			diffs.append("%s expected %s got %s" % [key, _short(expected[key]), _short(actual.get(key))])
	if id.contains("-roundtrip-") and actual.root != null:
		var text := OpenUIProgram.serialize_root(actual.root, _spec)
		var again := OpenUIProgram.new(_spec, {"Upper": _upper}).parse(text)
		if not _same(expected.root, again.root):
			diffs.append("roundtrip %s produced %s" % [_short(text), _short(again.root)])
	return diffs


func _matches(key: String, expected: Variant, actual: Variant) -> bool:
	if key == "errors":
		return actual is Array and expected.size() == actual.size() and _claims(expected, actual)
	if key == "errorObjects":
		return actual is Array and _claims(expected, actual)
	if key == "unresolved" or key == "orphans":
		return _same(_as_set(expected), _as_set(actual))
	return _same(expected, actual)


func _claims(expected: Array, actual: Array) -> bool:
	var ordered := expected.duplicate(true)
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.size() > b.size())
	var pool := actual.duplicate(true)
	for wanted in ordered:
		var found := -1
		for i in pool.size():
			var candidate: Dictionary = pool[i]
			var agrees := true
			for key in wanted:
				if not _same(wanted[key], candidate.get(key)):
					agrees = false
					break
			if agrees:
				found = i
				break
		if found < 0: return false
		pool.remove_at(found)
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


func _as_set(value: Variant) -> Array:
	if not value is Array: return []
	var result: Array = []
	for item in value:
		if not result.has(item): result.append(item)
	result.sort()
	return result


func _directories(path: String) -> Array[String]:
	var result: Array[String] = []
	var directory := DirAccess.open(path)
	if directory == null: return result
	directory.list_dir_begin()
	var name := directory.get_next()
	while not name.is_empty():
		if directory.current_is_dir() and not name.begins_with("."): result.append(name)
		name = directory.get_next()
	directory.list_dir_end()
	result.sort()
	return result


func _read(path: String) -> String:
	return FileAccess.get_file_as_string(path)


func _json(path: String) -> Variant:
	return JSON.parse_string(_read(path))


func _short(value: Variant) -> String:
	var text := JSON.stringify(value)
	return text if text.length() <= 360 else text.substr(0, 357) + "..."


func _upper(args: Dictionary) -> String:
	return str(args.get("text", "")).to_upper()

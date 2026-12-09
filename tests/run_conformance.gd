extends SceneTree

const FIXTURES := "res://tests/fixtures"
const AREAS: Array[String] = ["actions", "editing", "entry", "errors", "evaluation", "grammar", "state", "streaming"]

var _spec: Dictionary
var _passed := 0
var _total := 0


func _initialize() -> void:
	_spec = _json(FIXTURES + "/library.json")
	for area in AREAS:
		var cases := _directories(FIXTURES + "/" + area)
		for case_name in cases:
			_run_case(area + "/" + case_name)
	print("L1 conformance: %d/%d" % [_passed, _total])
	quit(0 if _passed == _total and _total == 59 else 1)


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

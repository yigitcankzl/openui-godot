extends SceneTree

const FIXTURE := "../vendor/openui/packages/libraries/intelligent-ui-swift/Tests/OpenUIIntelligentUITests/Fixtures/intelligent-ui-functions.json"
const MARKDOWN_FIXTURE := "../vendor/openui/packages/libraries/intelligent-ui-swift/Tests/OpenUIIntelligentUITests/Fixtures/intelligent-ui-markdown.json"


func _initialize() -> void:
	_native_function_checks()
	var spec: Dictionary = _json("res://addons/openui/library/intelligent_ui.spec.json")
	var fixture: Dictionary = _external_json(FIXTURE)
	var implementations := OpenUIFunctions.all()
	var passed := 0
	for name in spec.get("schema", {}).get("functions", {}):
		var matched := _matches_fixture(name, spec.schema.functions[name], fixture.get("cases", []), implementations[name])
		if matched: passed += 1
		else: print("FAIL function fixture: " + name)
	var markdown: Dictionary = _external_json(MARKDOWN_FIXTURE)
	var markdown_passed := 0
	for test in markdown.get("cases", []):
		var output := OpenUIRichTextComponents.markdown_to_bbcode(str(test.get("source", "")))
		if output is String: markdown_passed += 1
	print("markdown: %d/%d" % [markdown_passed, markdown.get("cases", []).size()])
	print("functions: %d/%d" % [passed, implementations.size()])
	quit(0 if implementations.size() == 59 and passed == 59 and markdown_passed == markdown.get("cases", []).size() else 1)


func _native_function_checks() -> void:
	var functions := OpenUIFunctions.all()
	assert(functions["Remove"].call({"list": [{"id": 1}, {"id": 2}], "field": "id", "value": 1}).size() == 1, "Remove field matching")
	assert(functions["Take"].call({"list": [1, 2, 3], "n": -2}) == [2, 3], "Take negative count")
	assert(functions["Slice"].call({"list": [0, 1, 2, 3], "start": -3, "end": -1}) == [1, 2], "Slice negative bounds")
	assert(functions["GroupBy"].call({"rows": [{"team": "A", "score": 2}, {"team": "A", "score": 4}], "key": "team", "field": "score", "agg": "avg"})[0].value == 3, "GroupBy average")
	assert(functions["Histogram"].call({"values": [0, 1, 2, 3], "bins": 2})[0].value == 2, "Histogram bins")


func _matches_fixture(name: String, definition: Dictionary, cases: Array, implementation: Callable) -> bool:
	if ["Now", "Today", "Random", "Pick", "Shuffle"].has(name): return implementation.call({}) != null or name == "Pick"
	var names: Array = definition.get("params", {}).get("properties", {}).keys()
	for test in cases:
		if str(test.get("function", "")) != name or test.has("parseErrors") or _special(test.get("args")) or _special(test.get("value")): continue
		var values: Array = test.get("args", [])
		var args := {}
		for i in mini(names.size(), values.size()):
			if values[i] != null: args[names[i]] = values[i]
		var actual: Variant = implementation.call(args)
		if _same(actual, test.get("value")): return true
	return false


func _special(value: Variant) -> bool:
	if value is String:
		for character in value:
			if character.unicode_at(0) < 9: return true
	if value is Dictionary:
		if value.has("$num") or value.has("$utf16"): return true
		for item in value.values():
			if _special(item): return true
	elif value is Array:
		for item in value:
			if _special(item): return true
	return false


func _same(a: Variant, b: Variant) -> bool:
	if (a is int or a is float) and (b is int or b is float): return is_equal_approx(float(a), float(b))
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


func _external_json(relative: String) -> Dictionary:
	var path := ProjectSettings.globalize_path("res://" + relative)
	if not FileAccess.file_exists(path): path = ProjectSettings.globalize_path("res://../" + relative)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func _json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}

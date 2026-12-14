extends SceneTree


var _failures: Array[String] = []


func _initialize() -> void:
	var library := OpenUIComponentRegistry.from_file("res://addons/openui/library/intelligent_ui.spec.json")
	var program := OpenUIProgram.new(library.spec, library.functions, true)

	var optional_null := program.parse('root = Text("Hello", null)')
	_check(optional_null.root != null and optional_null.errors.is_empty(), "optional null should use omission")

	var invalid_enum := program.parse('root = Button("Save", null, "not-a-variant")')
	_check(invalid_enum.root != null, "invalid optional enum should keep the component")
	_check(_warnings_only(invalid_enum.errors), "invalid optional enum should be a warning")

	var extra_args := program.parse('root = Text("Hello", "md", "muted", "normal", false, false, 99)')
	_check(extra_args.root != null, "extra args should not drop the root")
	_check(_warnings_only(extra_args.errors), "extra args should be warnings")

	var mixed_list := program.parse('root = List(["one", "two"], "number", true)')
	_check(mixed_list.root != null and mixed_list.errors.is_empty(), "mixed scalar/component slot should accept strings")

	var bad_child := program.parse('root = Col([Button()])')
	_check(bad_child.root != null and _warnings_only(bad_child.errors), "invalid known child should warn while its parent renders")

	var malformed_run := program.parse('root = Col([button]))\nbutton = Button("Run", @Run(job))\njob = Mutation("save", {})')
	_check(malformed_run.root != null and malformed_run.errors.is_empty(), "recoverable trailing syntax should render")

	var inline_query := program.parse('root = Col([Text("ok"), Query("load", {}, {})])')
	_check(inline_query.root != null, "inline Query should not erase its parent root")
	_check(not inline_query.errors.is_empty(), "inline Query should remain diagnosed")

	var default_spec := {
		"root": "Box",
		"schema": {
			"type": "object",
			"properties": {"Box": {"$ref": "#/$defs/Box"}},
			"$defs": {"Box": {"type": "object", "properties": {"mode": {"type": "string", "enum": ["a", "b"], "default": "a"}}, "required": []}},
		},
	}
	var defaults := OpenUIProgram.new(default_spec)
	var null_default := defaults.parse("root = Box(null)")
	# lang-core keeps an explicit null for an optional prop (summaries leave it out); renderers apply the default.
	_check(null_default.root != null and not null_default.root.props.has("mode") and null_default.errors.is_empty(), "null should leave an optional prop out")
	var bad_default := defaults.parse('root = Box("bad")')
	_check(bad_default.root != null and bad_default.root.props.mode == "a" and _warnings_only(bad_default.errors), "invalid enum should apply its default")

	if _failures.is_empty():
		print("leniency: OK")
		quit(0)
	else:
		print("leniency: FAIL " + "; ".join(_failures))
		quit(1)


func _warnings_only(errors: Array) -> bool:
	if errors.is_empty(): return false
	for error in errors:
		if str(error.get("severity", "error")) != "warning": return false
	return true


func _check(condition: bool, message: String) -> void:
	if not condition: _failures.append(message)

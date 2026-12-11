class_name OpenUIValidation
extends RefCounted

## OpenUI form validation rules from language.md section 5.4.


static func is_valid(value: Variant, rules: Dictionary) -> bool:
	for name in rules:
		var argument: Variant = rules[name]
		if argument == null or (argument is bool and not argument):
			continue
		if not _passes(str(name), value, argument):
			return false
	return true


## Name of the first rule that value breaks ("required", "email", "minLength", ...), or "" when it passes.
static func first_failure(value: Variant, rules: Dictionary) -> String:
	for name in rules:
		var argument: Variant = rules[name]
		if argument == null or (argument is bool and not argument):
			continue
		if not _passes(str(name), value, argument):
			return str(name)
	return ""


static func _passes(rule: String, value: Variant, argument: Variant) -> bool:
	if rule == "required":
		return not _empty(value)
	if _empty(value):
		return true
	match rule:
		"email":
			return value is String and _regex("^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$", value)
		"url":
			if not value is String: return false
			return _regex("^[A-Za-z][A-Za-z0-9+.-]*://[^/\\s]+(?:/.*)?$", value)
		"numeric":
			if value is int or value is float: return true
			if not value is String or value.strip_edges().is_empty(): return false
			return _regex("^[+-]?(?:[0-9]+(?:\\.[0-9]*)?|\\.[0-9]+)", value.strip_edges())
		"minLength": return not value is String or value.length() >= int(argument)
		"maxLength": return not value is String or value.length() <= int(argument)
		"min":
			var parsed := _parse_float(value)
			return parsed == null or parsed >= float(argument)
		"max":
			var parsed := _parse_float(value)
			return parsed == null or parsed <= float(argument)
		"pattern": return not value is String or _regex(str(argument), value)
	return true


static func _empty(value: Variant) -> bool:
	if value == null or (value is String and value.is_empty()): return true
	if value is Array and value.is_empty(): return true
	if value is Dictionary:
		if value.has("value"): return _empty(value.value)
		return value.is_empty()
	return false


static func _parse_float(value: Variant) -> Variant:
	if value is int or value is float: return float(value)
	var text := str(value)
	var regex := RegEx.new()
	regex.compile("^[+-]?(?:[0-9]+(?:\\.[0-9]*)?|\\.[0-9]+)")
	var match := regex.search(text.strip_edges())
	return match.get_string().to_float() if match else null


static func _regex(pattern: String, value: String) -> bool:
	var regex := RegEx.new()
	return regex.compile(pattern) == OK and regex.search(value) != null

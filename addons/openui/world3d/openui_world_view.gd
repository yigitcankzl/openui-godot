class_name OpenUIWorldView
extends Node3D

signal action(event: Dictionary)
signal tool_call(name: String, args: Dictionary, callback: Callable)
signal stream_finished
signal unknown_component(name: String, props: Dictionary)
signal chunk_pushed(text: String)
signal statement_completed(id: String)
signal source_changed(text: String)
signal theme_changed(theme: OpenUIWorldTheme)
signal part_edited(statement_id: String, statement: String, changes: Dictionary)

const WORLD_SPEC := "res://addons/openui/library/world.spec.json"
const WORLD_PROMPT := "res://addons/openui/library/world.prompt.txt"
const WORLD_ASSET_BUNDLE := preload("res://addons/openui/world3d/openui_world_asset_bundle.gd")
const WORLD_THEME_SCRIPT := preload("res://addons/openui/world3d/openui_world_theme.gd")
const DUNGEON_THEME := preload("res://addons/openui/world3d/themes/dungeon/theme.tres")
const WORLD_BAKER := preload("res://addons/openui/world3d/openui_world_baker.gd")

@export var library: OpenUIComponentRegistry
@export var interaction_enabled := true
@export var theme: OpenUIWorldTheme = DUNGEON_THEME
@export var theme_switcher_enabled := true

var last_result: Dictionary = {}
var reconciled_count := 0
var interactor: OpenUIWorldInteract
var state: Dictionary:
	get: return _program.state.duplicate(true) if _program != null else {}

var _source := ""
var _program: OpenUIProgram
var _stream: OpenUIStreamParser
var _streaming := false
var _components := OpenUIWorldComponents.new()
var _mount: Node3D
var _nodes: Dictionary = {}
var _types: Dictionary = {}
var _applied: Dictionary = {}
var _anchors: Dictionary = {}
var _tools: Dictionary = {}
var _state_defaults: Dictionary = {}
var _query_args: Dictionary = {}
var _query_tokens: Dictionary = {}
var _query_timers: Dictionary = {}
var _emitted_completed: Dictionary = {}
var _appeared: Dictionary = {}
var _fallback_anchor_name := "table"
var _base_library_spec: Dictionary = {}
var _theme_picker: CanvasLayer
var _theme_button: Button
var _theme_paths: Array[String] = []
var _theme_index := 0
var _theme_environment: WorldEnvironment
var _theme_key_light: DirectionalLight3D
var _theme_fill_light: DirectionalLight3D


func _ready() -> void:
	_ensure_ready()


func _ensure_ready() -> void:
	if _mount != null: return
	WORLD_ASSET_BUNDLE.ensure_legacy_assets()
	if library == null: library = OpenUIComponentRegistry.from_file(WORLD_SPEC)
	_refresh_library_spec()
	_mount = Node3D.new()
	_mount.name = "OpenUIWorldContent"
	add_child(_mount)
	interactor = OpenUIWorldInteract.new()
	interactor.name = "OpenUIWorldInteract"
	interactor.process_mode = Node.PROCESS_MODE_INHERIT if interaction_enabled else Node.PROCESS_MODE_DISABLED
	add_child(interactor)
	if theme == null: theme = DUNGEON_THEME
	_apply_theme_rig()
	_set_theme_picker()
	set_process_unhandled_input(theme_switcher_enabled)


func push(chunk: String) -> Dictionary:
	_ensure_ready()
	if not _streaming:
		var previous_state := _program.state.duplicate(true) if _program != null else {}
		_stream = OpenUIStreamParser.new(library.spec, library.functions, true)
		_stream.program().state = previous_state
		_source = ""
		_streaming = true
		_emitted_completed.clear()
		source_changed.emit(_source)
	_source += chunk
	chunk_pushed.emit(chunk)
	last_result = _stream.push(chunk)
	_program = _stream.program()
	_reconcile(last_result.get("root"))
	_emit_completed(_stream.take_new_completed_ids())
	return last_result


func end_stream() -> Dictionary:
	_ensure_ready()
	if _stream == null: return set_program(_source)
	last_result = _stream.end()
	_program = _stream.program()
	_streaming = false
	_capture_defaults()
	_reconcile(last_result.get("root"), true)
	_sync_queries()
	_emit_completed(last_result.get("statements", []))
	stream_finished.emit()
	return last_result


func set_program(text: String) -> Dictionary:
	_ensure_ready()
	var previous_state := _program.state.duplicate(true) if _program != null else {}
	_source = text
	_stream = null
	_streaming = false
	_program = OpenUIProgram.new(library.spec, library.functions, true)
	_program.state = previous_state
	last_result = _program.parse(_source)
	_capture_defaults()
	_reconcile(last_result.get("root"), true)
	_sync_queries()
	source_changed.emit(_source)
	_emit_completed(last_result.get("statements", []))
	return last_result


func apply_patch(text: String) -> Dictionary:
	_ensure_ready()
	if _program == null: return set_program(text)
	var merged := _program.merge(_source, text)
	_source = str(merged.text)
	last_result = _program.parse(_source)
	last_result.statements = merged.statements
	_streaming = false
	_reconcile(last_result.get("root"), true)
	_sync_queries()
	source_changed.emit(_source)
	_emit_completed(last_result.get("statements", []))
	return last_result


func reset() -> void:
	for timer in _query_timers.values():
		if is_instance_valid(timer): (timer as Timer).queue_free()
	for part in _nodes.values():
		if is_instance_valid(part): _remove_part(part as Node3D)
	_nodes.clear()
	_types.clear()
	_applied.clear()
	_query_args.clear()
	_query_tokens.clear()
	_query_timers.clear()
	_state_defaults.clear()
	_emitted_completed.clear()
	_appeared.clear()
	_source = ""
	last_result.clear()
	_stream = null
	_program = null
	_streaming = false


func register_anchor(anchor_name: String, node: Node3D) -> void:
	if anchor_name.is_empty() or node == null: return
	_anchors[anchor_name.to_lower()] = node
	_reposition_anchors()


## Register a model-facing asset key without exposing a res:// path to the model.
func register_asset(key: String, resource: Resource) -> void:
	_components.register_asset(key, resource)


## Register a host-provided world part. script_or_scene accepts a GDScript, PackedScene, or loadable path.
func register_part(name: String, script_or_scene: Variant, schema: Dictionary) -> bool:
	_ensure_ready()
	var registered := _components.register_part(name, script_or_scene, schema)
	if not registered:
		return false
	_refresh_library_spec()
	# Keep the rendered scene in sync if parts are registered after an initial program.
	if not _streaming and not _source.is_empty():
		set_program(_source)
	return true


func library_prompt() -> String:
	_ensure_ready()
	var base := FileAccess.get_file_as_string(WORLD_PROMPT)
	var addendum := _components.prompt_addendum().strip_edges()
	return base if addendum.is_empty() else base + "\n\n" + addendum + "\n"


func register_tool(tool_name: String, implementation: Callable) -> void:
	_tools[tool_name] = implementation
	_query_args.clear()
	_sync_queries()


func refresh_queries() -> void:
	if _program == null or _streaming: return
	for query in _program.runtime_calls("query"): _fetch_query(query, true)


func statement_node(statement_id: String) -> Node3D:
	var value: Variant = _nodes.get(statement_id)
	return value as Node3D if is_instance_valid(value) else null


## Re-skins the mounted scene in place. No program parse or state reset happens here.
## A theme can be a Resource or a theme id found below world3d/themes/.
func set_theme(next: Variant, animate := true) -> bool:
	var resolved: OpenUIWorldTheme = _resolve_theme(next)
	if resolved == null: return false
	theme = resolved
	_apply_theme_rig()
	for key in _nodes:
		var value: Variant = _nodes[key]
		if not is_instance_valid(value): continue
		var part := value as Node3D
		part.set_meta("openui_theme", theme)
		if part.has_method("set_world_theme"): part.call("set_world_theme", theme)
		if part.has_method("configure"):
			part.call("configure", part.get_meta("openui_props", {}).duplicate(true))
		_set_theme_labels(part)
		if animate and is_inside_tree() and not Engine.is_editor_hint():
			var original_scale := part.scale
			part.scale = original_scale * Vector3(0.94, 0.94, 0.94)
			part.rotation.y += 0.045
			var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tween.tween_property(part, "scale", original_scale, 0.22)
			tween.parallel().tween_property(part, "rotation:y", part.rotation.y - 0.045, 0.22)
	_update_theme_picker()
	theme_changed.emit(theme)
	return true


func current_theme() -> OpenUIWorldTheme:
	return theme


func _apply_theme_rig() -> void:
	if theme == null: return
	if theme.environment != null:
		if _theme_environment == null:
			_theme_environment = WorldEnvironment.new()
			_theme_environment.name = "OpenUIThemeEnvironment"
			add_child(_theme_environment)
		_theme_environment.environment = theme.environment
	if _theme_key_light == null:
		_theme_key_light = DirectionalLight3D.new()
		_theme_key_light.name = "OpenUIThemeKeyLight"
		_theme_key_light.rotation_degrees = Vector3(-48, -28, 0)
		_theme_key_light.shadow_enabled = true
		add_child(_theme_key_light)
	if _theme_fill_light == null:
		_theme_fill_light = DirectionalLight3D.new()
		_theme_fill_light.name = "OpenUIThemeFillLight"
		_theme_fill_light.rotation_degrees = Vector3(-32, 148, 0)
		_theme_fill_light.shadow_enabled = false
		add_child(_theme_fill_light)
	_theme_key_light.light_color = theme.key_light_color
	_theme_key_light.light_energy = theme.key_light_energy
	_theme_fill_light.light_color = theme.fill_light_color
	_theme_fill_light.light_energy = theme.fill_light_energy


func statement_text(statement_id: String) -> String:
	for statement in OpenUIParser.parse(_source).statements:
		if str(statement.id) == statement_id: return str(statement.raw)
	return ""


## Edit a generated part while keeping OpenUI Lang as the source of truth.
## Friendly aliases are accepted: colour/color -> tint, size -> scale, variant -> model.
func edit_part(statement_id: String, changes: Dictionary) -> Dictionary:
	var part := statement_node(statement_id)
	if part == null: return {"status": "missing", "statement": ""}
	var props: Dictionary = part.get_meta("openui_props", {}).duplicate(true)
	var normalized := _normalize_edit_changes(str(part.get_meta("openui_type", "")), changes)
	for key in normalized: props[key] = normalized[key]
	var statement := _serialize_part_statement(statement_id, str(part.get_meta("openui_type", "")), props)
	if statement.is_empty(): return {"status": "unsupported", "statement": ""}
	var result := apply_patch(statement)
	if result.get("errors", []).is_empty():
		_apply_edit_transform(part, props)
		part_edited.emit(statement_id, statement, normalized)
	return {"status": "ok" if result.get("errors", []).is_empty() else "error", "statement": statement, "changes": normalized, "result": result}


func bake_to_path(path: String, context: Array = []) -> Dictionary:
	return WORLD_BAKER.save_view_to_path(self, path, context)


func duplicate_part(statement_id: String, new_statement_id := "") -> Dictionary:
	var raw := statement_text(statement_id)
	if raw.is_empty(): return {"status": "missing"}
	var id := new_statement_id.strip_edges()
	if id.is_empty(): id = "%s_copy" % statement_id
	if statement_node(id) != null: return {"status": "exists"}
	var equals := raw.find("=")
	if equals < 0: return {"status": "invalid"}
	var renamed := id + " " + raw.substr(equals)
	var root_raw := statement_text("root")
	var close := root_raw.rfind("]")
	if close < 0: return {"status": "root_not_list"}
	var prefix := root_raw.substr(0, close).strip_edges()
	var separator := "" if prefix.ends_with("[") else ", "
	var next_root := root_raw.substr(0, close) + separator + id + root_raw.substr(close)
	return {"status": "ok" if apply_patch("%s\n%s" % [next_root, renamed]).get("errors", []).is_empty() else "error", "id": id}


func delete_part(statement_id: String) -> Dictionary:
	var root_raw := statement_text("root")
	if root_raw.is_empty() or statement_node(statement_id) == null: return {"status": "missing"}
	var next_root := root_raw
	for needle in ["[%s, " % statement_id, ", %s]" % statement_id, "[%s]" % statement_id]:
		if next_root.contains(needle):
			next_root = next_root.replace(needle, "[" if needle.begins_with("[%s," % statement_id) else "]" if needle.begins_with(",") else "[]")
			break
	var result := apply_patch("%s\n%s = null" % [next_root, statement_id])
	return {"status": "ok" if result.get("errors", []).is_empty() else "error", "result": result}


func rendered_node_count() -> int:
	return _nodes.size()


func state_snapshot() -> Dictionary:
	return state


func program_text() -> String:
	return _source


func activate(statement_id: String) -> void:
	var part := statement_node(statement_id)
	if part == null: return
	if part.has_method("activate"):
		part.call("activate")
	elif part.has_method("_activate"):
		part.call("_activate")


func _emit_completed(ids: Array) -> void:
	for raw_id in ids:
		var id := str(raw_id)
		if id.is_empty() or _emitted_completed.has(id): continue
		_emitted_completed[id] = true
		_appear_part(id)
		statement_completed.emit(id)


func _capture_defaults() -> void:
	if _state_defaults.is_empty() and _program != null: _state_defaults = _program.state.duplicate(true)


func _refresh_library_spec() -> void:
	if library == null:
		return
	if _base_library_spec.is_empty():
		_base_library_spec = library.spec.duplicate(true)
	library.spec = _components.extend_spec(_base_library_spec)


func _reconcile(root_value: Variant, final := false) -> void:
	reconciled_count = 0
	var seen := {}
	if root_value is Dictionary: _reconcile_component(root_value, _mount, "root", seen)
	if final:
		for key in _nodes.keys().duplicate():
			if seen.has(key): continue
			var old: Variant = _nodes.get(key)
			_nodes.erase(key)
			_types.erase(key)
			_applied.erase(key)
			_appeared.erase(key)
			if is_instance_valid(old): _remove_part(old as Node3D)
	_layout_anchor_groups()


func _reconcile_component(data: Dictionary, parent: Node3D, path: String, seen: Dictionary) -> String:
	var type_name := str(data.get("type", ""))
	if type_name.is_empty(): return ""
	var statement_id := str(data.get("statementId", ""))
	var key := statement_id if not statement_id.is_empty() and not seen.has(statement_id) else path
	seen[key] = true
	reconciled_count += 1
	var part: Node3D
	var existing: Variant = _nodes.get(key)
	if is_instance_valid(existing): part = existing as Node3D
	if part == null or not is_instance_valid(part) or _types.get(key) != type_name:
		if is_instance_valid(part): _remove_part(part)
		part = _components.create(type_name)
		if part == null:
			unknown_component.emit(type_name, data.get("props", {}))
			return ""
		part.name = (type_name + "_" + key).validate_node_name()
		part.set_meta("openui_managed", true)
		part.set_meta("openui_key", key)
		part.set_meta("openui_type", type_name)
		part.set_meta("openui_statement_id", statement_id)
		part.set_meta("openui_theme", theme)
		_nodes[key] = part
		_types[key] = type_name
		parent.add_child(part)
		if part.has_signal("activated"): part.connect("activated", _on_part_activated.bind(part))
		_apply_part(part, data)
		if _streaming and not _emitted_completed.has(statement_id): part.visible = false
		else: _appear_part(key)
	else:
		if part.get_parent() != parent: part.reparent(parent)
		if _applied.get(key) != data: _apply_part(part, data)
	var raw_props: Variant = data.get("props", {})
	var props: Dictionary = raw_props if raw_props is Dictionary else {}
	var children: Array[Dictionary] = []
	_collect_components(props, path, children)
	var child_parts: Array[Node3D] = []
	var child_keys: Array[String] = []
	for child in children:
		var child_key := _reconcile_component(child.value, part, child.path, seen)
		var child_value: Variant = _nodes.get(child_key)
		var child_part: Node3D = child_value as Node3D if is_instance_valid(child_value) else null
		if child_part != null:
			child_parts.append(child_part)
			child_keys.append(child_key)
	if part.has_method("layout"): part.call("layout", child_parts, child_keys)
	_place_at_anchor(part, type_name, props, parent)
	return key


func _appear_part(key: String) -> void:
	if _appeared.has(key): return
	var part := statement_node(key)
	if part == null: return
	_appeared[key] = true
	part.visible = true
	if part.has_method("appear"): part.call_deferred("appear")


func _apply_part(part: Node3D, data: Dictionary) -> void:
	var key := str(part.get_meta("openui_key", ""))
	_applied[key] = data.duplicate(true)
	var resolved_props: Variant = _resolve_bindings(data.get("props", {}))
	var props: Dictionary = resolved_props if resolved_props is Dictionary else {}
	part.set_meta("openui_props", props)
	part.set_meta("openui_theme", theme)
	if part.has_method("set_world_theme"): part.call("set_world_theme", theme)
	if part.has_method("configure"): part.call("configure", props)
	_apply_edit_transform(part, props)
	_set_theme_labels(part)
	if part.has_method("lift_to_hand"):
		var owned := bool(props.get("owned", false))
		var was_owned := bool(part.get_meta("openui_owned_seen", false))
		part.set_meta("openui_owned_seen", owned)
		var hand := _anchors.get("hand") as Node3D
		if owned and not was_owned and hand != null: part.call("lift_to_hand", hand)


func _collect_components(value: Variant, path: String, out: Array[Dictionary]) -> void:
	if value is Dictionary and value.has("type") and value.has("props"):
		out.append({"value": value, "path": path})
		return
	if value is Array:
		for i in value.size(): _collect_components(value[i], "%s/%d" % [path, i], out)
	elif value is Dictionary:
		for key in value: _collect_components(value[key], "%s/%s" % [path, key], out)


func _resolve_bindings(value: Variant) -> Variant:
	if value is Dictionary:
		if value.has("type") and value.has("props"): return value
		if value.has("$binding"): return _program.state.get(str(value["$binding"])) if _program != null else null
		var object := {}
		for key in value: object[key] = _resolve_bindings(value[key])
		return object
	if value is Array:
		var array: Array = []
		for item in value: array.append(_resolve_bindings(item))
		return array
	return value


func _place_at_anchor(part: Node3D, type_name: String, props: Dictionary, parent: Node3D) -> void:
	var anchor_name := str(props.get("anchor", "")).to_lower()
	if anchor_name.is_empty() and type_name == "Say": anchor_name = str(props.get("speaker", "")).to_lower()
	var anchor := _anchors.get(anchor_name) as Node3D
	if anchor == null and type_name != "Area" and not _fallback_anchor_name.is_empty():
		anchor = _anchors.get(_fallback_anchor_name.to_lower()) as Node3D
	if anchor != null and is_instance_valid(anchor):
		part.global_transform = anchor.global_transform
	elif parent == _mount and type_name != "Area": part.position = Vector3.ZERO
	_apply_edit_transform(part, props, true)


func _reposition_anchors() -> void:
	for key in _nodes:
		var value: Variant = _nodes[key]
		if not is_instance_valid(value): continue
		var part := value as Node3D
		_place_at_anchor(part, str(_types.get(key, "")), part.get_meta("openui_props", {}), part.get_parent() as Node3D)
	_layout_anchor_groups()


func _layout_anchor_groups() -> void:
	var groups: Dictionary = {}
	for key in _nodes:
		var value: Variant = _nodes[key]
		if not is_instance_valid(value): continue
		var part := value as Node3D
		var props: Dictionary = part.get_meta("openui_props", {})
		var anchor_name := str(props.get("anchor", "")).to_lower()
		if anchor_name.is_empty(): continue
		var type_name := str(_types.get(key, ""))
		var eligible := (anchor_name == "card_row" and type_name == "ChoiceCard") \
			or (anchor_name == "enemy_floor" and type_name == "Enemy") \
			or (anchor_name == "counter" and (type_name == "Item" or type_name == "CoinPile")) \
			or (anchor_name == "loot_spot" and (type_name == "Item" or type_name == "CoinPile"))
		if not eligible: continue
		if not groups.has(anchor_name): groups[anchor_name] = []
		groups[anchor_name].append(part)
	for anchor_name in groups:
		var anchor := _anchors.get(anchor_name) as Node3D
		if anchor == null or not is_instance_valid(anchor): continue
		var parts: Array = groups[anchor_name]
		if anchor_name == "card_row": _layout_row(anchor, parts, 0.46, 1.45)
		elif anchor_name == "enemy_floor": _layout_row(anchor, parts, 0.9, 1.8)
		elif anchor_name == "counter": _layout_arc(anchor, parts, 0.52, 0.08)
		elif anchor_name == "loot_spot": _layout_loot(anchor, parts)


func _layout_row(anchor: Node3D, parts: Array, minimum_width: float, fill_ratio: float) -> void:
	var count := parts.size()
	if count == 0: return
	var spacing := maxf(minimum_width, minf(1.1 / maxi(count - 1, 1), minimum_width * fill_ratio))
	if count == 1: spacing = 0.0
	for i in count:
		var part := parts[i] as Node3D
		part.global_position = _anchor_position(anchor, Vector3((i - (count - 1) * 0.5) * spacing, 0, 0))


func _layout_arc(anchor: Node3D, parts: Array, minimum_spacing: float, depth: float) -> void:
	var count := parts.size()
	if count == 0: return
	var spacing := maxf(minimum_spacing, minf(0.76, 1.8 / maxi(count, 1)))
	for i in count:
		var part := parts[i] as Node3D
		if part.has_method("shop_slot_position"):
			part.call("shop_slot_position", i, count, spacing)
		var x := (i - (count - 1) * 0.5) * spacing
		var z := depth * (1.0 - absf(i - (count - 1) * 0.5) / maxi((count - 1) * 0.5, 1.0))
		part.global_position = _anchor_position(anchor, Vector3(x, 0, z))


func _layout_loot(anchor: Node3D, parts: Array) -> void:
	var count := parts.size()
	if count == 1:
		(parts[0] as Node3D).global_position = _anchor_position(anchor, Vector3.ZERO)
		return
	var spacing := minf(0.36, 0.75 / count)
	for i in count:
		var part := parts[i] as Node3D
		var x := (i - (count - 1) * 0.5) * spacing
		part.global_position = _anchor_position(anchor, Vector3(x, 0, absf(x) * 0.2))


func _anchor_position(anchor: Node3D, offset: Vector3) -> Vector3:
	return anchor.global_position + anchor.global_basis.orthonormalized() * offset


func _remove_part(part: Node3D) -> void:
	_appeared.erase(str(part.get_meta("openui_key", "")))
	if part.has_method("disappear"): part.call("disappear")
	else: part.queue_free()


func _on_part_activated(event: Dictionary, part: Node3D) -> void:
	if _streaming: return
	if part.has_method("purchase_juice"): part.call("purchase_juice")
	var props: Dictionary = part.get_meta("openui_props", {})
	var plan: Variant = event.get("action", props.get("action"))
	var label := str(event.get("label", props.get("name", props.get("label", ""))))
	if plan is Dictionary and plan.has("actions"): _run_actions(plan.actions, 0, label, event)
	elif _program != null and _program.runtime_calls("mutation").size() == 1:
		# shortcut: recover one unambiguous direct Mutation used as an Action, require an explicit Action when multiple mutations exist.
		var mutation: Dictionary = _program.runtime_calls("mutation")[0]
		var routed := event.duplicate(true)
		routed["tool"] = str(mutation.tool)
		routed["tool_args"] = mutation.args.duplicate(true) if mutation.args is Dictionary else {}
		routed["via_tool"] = true
		_start_mutation(mutation, func() -> void: _emit_assistant(label, null, false, routed), routed)
	else: _emit_assistant(label, null, false, event)


func _run_actions(steps: Array, index: int, label: String, source_event: Dictionary = {}) -> void:
	if index >= steps.size(): return
	var step: Dictionary = steps[index]
	var name := str(step.get("action", ""))
	var args: Array = step.get("args", [])
	match name:
		"Set":
			if args.size() >= 2 and _program != null:
				_program.state[str(args[0])] = args[1]
				_rerender()
		"Reset":
			if _program != null:
				for target in args: _program.state[str(target)] = _state_defaults.get(str(target))
				_rerender()
		"Run":
			if not args.is_empty():
				var id := str(args[0])
				var mutation := _find_call("mutation", id)
				if not mutation.is_empty():
					var routed := source_event.duplicate(true)
					routed["tool"] = str(mutation.tool)
					routed["tool_args"] = mutation.args.duplicate(true) if mutation.args is Dictionary else {}
					routed["via_tool"] = true
					if not _start_mutation(mutation, _run_actions.bind(steps, index + 1, label, routed), routed): return
					return
				var query := _find_call("query", id)
				if not query.is_empty(): _fetch_query(query, true)
		"ToAssistant": _emit_assistant(str(args[0]) if not args.is_empty() else label, args[1] if args.size() > 1 else null, args.size() > 1, source_event)
		"OpenUrl": _emit_event("open_url", "", {"url": str(args[0]) if not args.is_empty() else ""})
		_:
			var params := {}
			var names := library.action_param_names(name)
			for i in mini(names.size(), args.size()): params[names[i]] = args[i]
			_emit_event(name, "", params)
	_run_actions(steps, index + 1, label, source_event)


func _emit_assistant(message: String, context: Variant, has_context: bool, world_event: Dictionary = {}) -> void:
	var params := {}
	if has_context: params.context = context
	_emit_event("continue_conversation", message, params, world_event)


func _emit_event(type_name: String, message: String, params: Dictionary, world_event: Dictionary = {}) -> void:
	action.emit({"type": type_name, "params": params, "humanFriendlyMessage": message, "formName": null, "formState": state_snapshot(), "world_event": world_event})


func _rerender() -> void:
	if _program == null: return
	last_result = _program.reevaluate()
	_reconcile(last_result.get("root"), true)
	_sync_queries()


func _sync_queries() -> void:
	if _program == null or _streaming: return
	var live := {}
	for query in _program.runtime_calls("query"):
		var id := str(query.statementId)
		live[id] = true
		if not _query_args.has(id) or _query_args[id] != query.args:
			_fetch_query(query)
			_update_query_timer(query)
	for id in _query_timers.keys().duplicate():
		if live.has(id): continue
		(_query_timers[id] as Timer).queue_free()
		_query_timers.erase(id)


func _fetch_query(query: Dictionary, force := false) -> void:
	var id := str(query.statementId)
	if not force and _query_args.get(id) == query.args: return
	_query_args[id] = query.args.duplicate(true) if query.args is Dictionary or query.args is Array else query.args
	var token := int(_query_tokens.get(id, 0)) + 1
	_query_tokens[id] = token
	_call_tool(str(query.tool), query.args if query.args is Dictionary else {}, _query_done.bind(id, token))


func _query_done(value: Variant, id: String, token: int) -> void:
	if _program == null or _query_tokens.get(id) != token: return
	_program.runtime_values[id] = value
	_rerender()


func _update_query_timer(query: Dictionary) -> void:
	var id := str(query.statementId)
	var seconds := float(query.refresh)
	if seconds <= 0.0:
		if _query_timers.has(id):
			(_query_timers[id] as Timer).queue_free()
			_query_timers.erase(id)
		return
	var timer := _query_timers.get(id) as Timer
	if timer == null:
		timer = Timer.new()
		timer.name = "QueryRefresh_" + id.validate_node_name()
		timer.timeout.connect(_refresh_query.bind(id))
		add_child(timer)
		_query_timers[id] = timer
	timer.wait_time = maxf(seconds, 0.05)
	timer.start()


func _refresh_query(id: String) -> void:
	var query := _find_call("query", id)
	if not query.is_empty(): _fetch_query(query, true)


func _find_call(kind: String, id: String) -> Dictionary:
	if _program == null: return {}
	for call in _program.runtime_calls(kind):
		if call.statementId == id: return call
	return {}


func _start_mutation(mutation: Dictionary, continuation: Callable, source_event: Dictionary = {}) -> bool:
	var id := str(mutation.statementId)
	var tool_name := str(mutation.tool)
	if not _tool_available(tool_name): return false
	_program.runtime_values[id] = {"status": "loading", "data": null, "error": null}
	var args: Dictionary = mutation.args.duplicate(true) if mutation.args is Dictionary else {}
	# Interaction-heavy parts (especially Dice) are the source of random results. Carry
	# that result into a declared mutation without asking the model to calculate it.
	if source_event.has("roll") and (not args.has("roll") or int(args.get("roll", 0)) <= 0): args["roll"] = source_event.roll
	_call_tool(tool_name, args, _mutation_done.bind(id, continuation))
	return true


func _mutation_done(value: Variant, id: String, continuation: Callable) -> void:
	if _program == null: return
	_program.runtime_values[id] = {"status": "success", "data": value, "error": null}
	_rerender()
	continuation.call()


func _tool_available(tool_name: String) -> bool:
	return _tools.has(tool_name) or not get_signal_connection_list("tool_call").is_empty()


func _call_tool(tool_name: String, args: Dictionary, callback: Callable) -> bool:
	if not _tool_available(tool_name): return false
	var called := [false]
	var once := func(value: Variant) -> void:
		if called[0]: return
		called[0] = true
		callback.call(value)
	tool_call.emit(tool_name, args, once)
	if _tools.has(tool_name) and not called[0]:
		var implementation: Callable = _tools[tool_name]
		var value: Variant = implementation.call(args)
		if value is Signal: (value as Signal).connect(once, CONNECT_ONE_SHOT)
		else: once.call(value)
	return true


func _resolve_theme(value: Variant) -> OpenUIWorldTheme:
	if value is OpenUIWorldTheme: return value as OpenUIWorldTheme
	var id := str(value).strip_edges().to_lower()
	if id.is_empty(): return null
	var path := "res://addons/openui/world3d/themes/%s/theme.tres" % id
	return load(path) as OpenUIWorldTheme if ResourceLoader.exists(path) else null


func _set_theme_labels(part: Node3D) -> void:
	if theme == null: return
	theme.apply_to_node(part)
	# The theme is also applied to the interaction prompt, which is a sibling of parts.
	if interactor != null and interactor.has_method("set_world_theme"):
		interactor.call("set_world_theme", theme)


func _set_theme_picker() -> void:
	if not theme_switcher_enabled or _theme_picker != null: return
	_theme_paths.clear()
	var dir := DirAccess.open("res://addons/openui/world3d/themes")
	if dir != null:
		dir.list_dir_begin()
		var entry := dir.get_next()
		while not entry.is_empty():
			if dir.current_is_dir() and ResourceLoader.exists("res://addons/openui/world3d/themes/%s/theme.tres" % entry):
				_theme_paths.append(entry.to_lower())
			entry = dir.get_next()
		dir.list_dir_end()
	_theme_paths.sort()
	_theme_index = maxi(0, _theme_paths.find(theme.id))
	_theme_picker = CanvasLayer.new()
	_theme_picker.name = "OpenUIWorldThemePicker"
	_theme_picker.layer = 40
	add_child(_theme_picker)
	_theme_button = Button.new()
	_theme_button.name = "ThemeButton"
	_theme_button.anchor_left = 1.0
	_theme_button.anchor_right = 1.0
	_theme_button.offset_left = -240.0
	_theme_button.offset_right = -16.0
	_theme_button.offset_top = 18.0
	_theme_button.offset_bottom = 56.0
	_theme_button.focus_mode = Control.FOCUS_NONE
	_theme_button.pressed.connect(_cycle_theme)
	_theme_picker.add_child(_theme_button)
	_update_theme_picker()


func _update_theme_picker() -> void:
	if _theme_button == null: return
	_theme_button.text = "WORLD  ·  %s  [Y]" % (theme.display_name.to_upper() if theme != null else "THEME")
	if theme != null:
		_theme_button.add_theme_font_override("font", theme.font())
		_theme_button.add_theme_font_size_override("font_size", 14)
		_theme_button.add_theme_color_override("font_color", theme.color("ink"))
		var box := StyleBoxFlat.new()
		box.bg_color = theme.color("surface")
		box.border_color = theme.color("accent")
		box.set_border_width_all(1)
		box.set_corner_radius_all(5)
		box.set_content_margin_all(8)
		_theme_button.add_theme_stylebox_override("normal", box)
		_theme_button.add_theme_stylebox_override("hover", box.duplicate())


func _cycle_theme() -> void:
	if _theme_paths.is_empty(): return
	_theme_index = posmod(_theme_index + 1, _theme_paths.size())
	set_theme(_theme_paths[_theme_index], true)


func _unhandled_input(event: InputEvent) -> void:
	if not theme_switcher_enabled: return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_Y:
		_cycle_theme()
		get_viewport().set_input_as_handled()


func _normalize_edit_changes(type_name: String, changes: Dictionary) -> Dictionary:
	var normalized := {}
	for raw_key in changes:
		var key := str(raw_key)
		match key.to_lower():
			"name": normalized["name"] = changes[raw_key]
			"title": normalized["name"] = changes[raw_key]
			"colour", "color", "tint": normalized["tint"] = str(changes[raw_key])
			"variant": normalized["model"] = changes[raw_key]
			"size": normalized["scale"] = float(changes[raw_key])
			"hp", "max_hp", "model", "sides", "count", "price", "rarity", "text", "body", "reward", "difficulty", "label", "hint", "icon", "amount", "owned", "desc", "speaker", "current", "nodes", "paths", "action", "anchor", "scale": normalized[key] = changes[raw_key]
			"position", "rotation": normalized[key] = changes[raw_key]
			_: normalized[key] = changes[raw_key]
	return normalized


func _apply_edit_transform(part: Node3D, props: Dictionary, preserve_anchor := false) -> void:
	var offset: Variant = props.get("position", null)
	if offset is Dictionary:
		part.position += Vector3(float(offset.get("x", 0.0)), float(offset.get("y", 0.0)), float(offset.get("z", 0.0))) if not preserve_anchor else Vector3.ZERO
	var rot: Variant = props.get("rotation", null)
	if rot is Dictionary:
		part.rotation = Vector3(float(rot.get("x", part.rotation.x)), float(rot.get("y", part.rotation.y)), float(rot.get("z", part.rotation.z)))


func _serialize_part_statement(statement_id: String, type_name: String, props: Dictionary) -> String:
	var order: Array[String] = []
	match type_name:
		"Enemy": order = ["name", "model", "hp", "max_hp", "action", "anchor", "scale"]
		"Dice": order = ["sides", "count", "action", "seed", "anchor"]
		"Item": order = ["name", "model", "price", "desc", "action", "owned", "anchor", "tint"]
		"Note": order = ["title", "body", "reward", "difficulty", "action", "anchor"]
		"MapTable": order = ["nodes", "paths", "current", "action", "anchor"]
		"ChoiceCard": order = ["label", "hint", "icon", "action", "anchor"]
		"PriceTag": order = ["text", "price"]
		"Say": order = ["speaker", "text", "anchor"]
		"CoinPile": order = ["amount", "anchor"]
		_: return ""
	var values: Array[String] = []
	var last := -1
	for i in order.size():
		var key := order[i]
		if props.has(key) and props[key] != null and not (props[key] is String and str(props[key]).is_empty() and key in ["action", "anchor"]): last = i
	for i in last + 1:
		var key := order[i]
		values.append(_literal(props.get(key, null)))
	return "%s = %s(%s)" % [statement_id, type_name, ", ".join(values)]


func _literal(value: Variant) -> String:
	if value == null: return "null"
	match typeof(value):
		TYPE_STRING: return JSON.stringify(str(value))
		TYPE_BOOL: return "true" if bool(value) else "false"
		TYPE_INT, TYPE_FLOAT: return str(value)
		TYPE_ARRAY:
			var items: Array[String] = []
			for item in value: items.append(_literal(item))
			return "[%s]" % ", ".join(items)
		TYPE_DICTIONARY:
			var fields: Array[String] = []
			for key in value:
				fields.append("%s: %s" % [str(key), _literal(value[key])])
			return "{%s}" % ", ".join(fields)
	return "null"

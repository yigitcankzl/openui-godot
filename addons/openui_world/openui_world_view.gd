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
const WORLD_ASSET_BUNDLE := preload("res://addons/openui_world/openui_world_asset_bundle.gd")
const WORLD_THEME_SCRIPT := preload("res://addons/openui_world/openui_world_theme.gd")
const WORLD_BAKER := preload("res://addons/openui_world/openui_world_baker.gd")
const SCENERY_LAYOUT := preload("res://addons/openui_world/openui_scenery_layout.gd")
const LABEL_DECLUTTER := preload("res://addons/openui_world/openui_label_declutter.gd")

@export var library: OpenUIComponentRegistry
@export var interaction_enabled := true
## Empty means the dungeon theme, loaded when the view enters the tree (not at script load).
@export var theme: OpenUIWorldTheme
@export var theme_switcher_enabled := true
## Let the theme install its WorldEnvironment and key/fill lights (skipped automatically when the
## host scene already has its own WorldEnvironment).
@export var apply_theme_rig := true
## While streaming, ghosts hold the spots of parts still arriving and of children referenced
## before they are defined (OpenUIWorldPlaceholder); they go as the parts appear and at end_stream().
@export var stream_placeholders := true

## A switch cross-fades the whole frame over this many seconds (see set_theme).
const THEME_FADE_TIME := 0.42
## Each part settles from this share of its size over THEME_SETTLE_TIME, a beat after the one on
## its left (THEME_SETTLE_STAGGER, at most six beats).
const THEME_SETTLE_FROM := 0.97
const THEME_SETTLE_TIME := 0.3
const THEME_SETTLE_STAGGER := 0.03
const SHOWCASE_THEMES := ["paper", "scifi", "dungeon"]
## A part the layout moves while an answer streams in waits GLIDE_HOLD seconds for the new spot to
## hold, then glides there over GLIDE_TIME (see _glide_moved_parts).
const GLIDE_HOLD := 0.3
const GLIDE_TIME := 0.5
## Half width and half depth (anchor units) of one figure slot and of the dice tray, reserved
## for a fight before its parts arrive (see _scenery_zones).
const FIGURE_ZONE := Vector2(0.55, 0.55)
const DICE_TRAY_ZONE := Vector2(0.6, 0.38)
const FIGURE_ZONE_SLOTS := 3
const FIGURE_SLOT_META := "openui_figure_slot"
## How far behind the front pair (in figure spacings) the back rank of a fight stands.
const FIGURE_BACK_RANK := 0.6
const GLIDE_TARGET_META := "openui_glide_target"
const GLIDE_AT_META := "openui_glide_at"
const GLIDE_PENDING_META := "openui_glide_pending"
const GLIDE_TWEEN_META := "openui_glide_tween"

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
var _theme_button: Control
var _theme_paths: Array[String] = []
var _theme_index := 0
var _theme_environment: WorldEnvironment
var _theme_key_light: DirectionalLight3D
var _theme_fill_light: DirectionalLight3D
var _theme_generation := 0
var _fade_layer: CanvasLayer
var _stream_settling := false
var _placements: Dictionary = {}
var _ghost_root: Node3D
var _ghosts: Dictionary = {} # slot -> OpenUIWorldPlaceholder, live only while streaming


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
	# scenery names and nameplates that would print over each other on screen make room
	var declutter := LABEL_DECLUTTER.new()
	declutter.name = "OpenUILabelDeclutter"
	declutter.view = self
	add_child(declutter)
	if theme == null: theme = _resolve_theme("dungeon")
	# Deferred: by then the host scene has finished building, so a host-owned environment is visible.
	call_deferred("_apply_theme_rig")
	_set_theme_picker()
	set_process_unhandled_input(theme_switcher_enabled)


func push(chunk: String) -> Dictionary:
	_ensure_ready()
	if not _streaming:
		var previous_state := _program.state.duplicate(true) if _program != null else {}
		_stream = OpenUIStreamParser.new(library.spec, library.functions, true)
		_stream.program().state = previous_state
		# a new program starts with no query values, so every Query fetches again
		_query_args.clear()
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
	_sync_placeholders()
	return last_result


func end_stream() -> Dictionary:
	_ensure_ready()
	if _stream == null: return set_program(_source)
	last_result = _stream.end()
	_program = _stream.program()
	_streaming = false
	_clear_placeholders()
	_capture_defaults()
	# the stream's last layout still glides (a part moved by the final statement)
	_stream_settling = true
	_reconcile(last_result.get("root"), true)
	_stream_settling = false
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
	_clear_placeholders()
	_query_args.clear()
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
	_clear_placeholders()
	_reconcile(last_result.get("root"), true)
	_sync_queries()
	source_changed.emit(_source)
	_emit_completed(last_result.get("statements", []))
	return last_result


func reset() -> void:
	_clear_placeholders()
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
	_placements.clear()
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
## A theme can be a Resource or a theme id found below addons/openui_world/themes/.
## With animate, the switch is a calm cross-fade: the last frame of the old world fades out over
## the new one (THEME_FADE_TIME), every part takes its new look in place at once and settles with
## a small ease, light and fog change underneath the fade. Nothing scatters, flies in or moves
## across the table; a theme's own skin adds its short entrance (a pop-up unfolding, a hologram
## flickering on) inside the fade. part_transition only names that entrance now.
func set_theme(next: Variant, animate := true) -> bool:
	var resolved: OpenUIWorldTheme = _resolve_theme(next)
	if resolved == null: return false
	var previous := theme
	theme = resolved
	# Y continues from whichever theme is showing, however it got there.
	if _theme_paths.has(theme.id): _theme_index = _theme_paths.find(theme.id)
	var animated := animate and is_inside_tree() and not Engine.is_editor_hint() and previous != resolved
	_theme_generation += 1
	if animated: _crossfade()
	_apply_theme_rig()
	var order: Array[Node3D] = _parts_in_screen_order()
	var moving: Array[Node3D] = []
	var sizes := {}
	var delay := 0.0
	for part in order:
		part.set_meta("openui_theme", theme)
		if not animated or not part.is_visible_in_tree() or not _flippable(part):
			_reskin_part(part)
			continue
		moving.append(part)
		_morph_part(part, delay, previous)
		sizes[part] = part.scale
		delay = minf(delay + THEME_SETTLE_STAGGER, THEME_SETTLE_STAGGER * 6.0)
	_update_theme_picker()
	theme_changed.emit(theme)
	# A host may re-place its anchors for the new theme (a book instead of a table): a part still
	# settling eases toward its new size instead of its old one.
	for part in moving:
		if not is_instance_valid(part) or not part.has_meta("openui_flip_home"): continue
		if part.scale.is_equal_approx(sizes[part]): continue
		_retarget_settle(part, part.scale / THEME_SETTLE_FROM)
	return true


func current_theme() -> OpenUIWorldTheme:
	return theme


## True while an answer is being pushed (between the first push() and end_stream()).
func is_streaming() -> bool:
	return _streaming


## True once a statement's line has completed in the current answer (always true outside a stream).
func is_statement_complete(statement_id: String) -> bool:
	return not _streaming or _emitted_completed.has(statement_id)


## Seconds a full animated theme switch takes for the current scene (0 when nothing animates).
func theme_transition_length() -> float:
	var count := 0
	for part in _parts_in_screen_order():
		if part.is_visible_in_tree() and _flippable(part): count += 1
	if count == 0: return 0.0
	return maxf(THEME_FADE_TIME, minf(count - 1, 6) * THEME_SETTLE_STAGGER + THEME_SETTLE_TIME)


func _reskin_part(part: Node3D) -> void:
	if not is_instance_valid(part): return
	part.set_meta("openui_theme", theme)
	if part.has_method("set_world_theme"): part.call("set_world_theme", theme)
	if part.has_method("configure"):
		part.call("configure", part.get_meta("openui_props", {}).duplicate(true))
	_set_theme_labels(part)


func _flippable(part: Node3D) -> bool:
	var type_name := str(part.get_meta("openui_type", ""))
	return not type_name in ["Area", "Counter", "Shelf", "Board", "Table", "Say", "CameraFocus", "PriceTag", "Window"]


func _parts_in_screen_order() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for key in _nodes:
		var value: Variant = _nodes[key]
		if is_instance_valid(value): out.append(value as Node3D)
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera != null:
		out.sort_custom(func(a: Node3D, b: Node3D) -> bool:
			return camera.unproject_position(a.global_position).x < camera.unproject_position(b.global_position).x)
	return out


## Undo a running switch animation on a part, so a switch during a switch starts from rest.
func _stop_part_transition(part: Node3D) -> void:
	var running: Variant = part.get_meta("openui_flip_tween") if part.has_meta("openui_flip_tween") else null
	if running is Tween and (running as Tween).is_valid(): (running as Tween).kill()
	if part.has_meta("openui_flip_hidden"):
		part.visible = true
		part.remove_meta("openui_flip_hidden")
	if part.has_meta("openui_flip_home"):
		var home: Array = part.get_meta("openui_flip_home")
		part.rotation = home[0]
		part.scale = home[1]
		part.position.y = home[2]
	for key in ["openui_flip_home", "openui_flip_tween", "openui_theme_target_scale"]:
		if part.has_meta(key): part.remove_meta(key)


## The resting pose a part lands in, read when its turn comes (after the host re-placed anchors).
func _capture_flip_home(part: Node3D) -> Array:
	var target: Vector3 = part.get_meta("openui_theme_target_scale", part.scale)
	if part.has_meta("openui_theme_target_scale"): part.remove_meta("openui_theme_target_scale")
	var home := [part.rotation, target, part.position.y]
	part.set_meta("openui_flip_home", home)
	return home


func _end_part_transition(part: Node3D) -> void:
	if not is_instance_valid(part): return
	for key in ["openui_flip_home", "openui_flip_tween"]:
		if part.has_meta(key): part.remove_meta(key)


## One part's switch: the outgoing theme lets go of it at once (its skin, if any, comes off), the
## part takes the new look in place and settles from a hair smaller (THEME_SETTLE_FROM). The
## cross-fade over the whole frame carries the change; the part never leaves its spot.
func _morph_part(part: Node3D, delay: float, previous: OpenUIWorldTheme) -> void:
	_stop_part_transition(part)
	var home := _capture_flip_home(part)
	var home_scale: Vector3 = home[1]
	if previous != null: previous.release_node(part)
	_reskin_part(part)
	var tween := part.create_tween()
	part.set_meta("openui_flip_tween", tween)
	part.scale = home_scale * THEME_SETTLE_FROM
	if delay > 0.0: tween.tween_interval(delay)
	tween.tween_property(part, "scale", home_scale, THEME_SETTLE_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_callback(_end_part_transition.bind(part))


## The host re-placed a part's anchor during the switch: settle toward the new size instead.
func _retarget_settle(part: Node3D, target: Vector3) -> void:
	var running: Variant = part.get_meta("openui_flip_tween") if part.has_meta("openui_flip_tween") else null
	if running is Tween and (running as Tween).is_valid(): (running as Tween).kill()
	var home: Array = part.get_meta("openui_flip_home")
	home[1] = target
	part.set_meta("openui_flip_home", home)
	part.scale = target * THEME_SETTLE_FROM
	var tween := part.create_tween()
	part.set_meta("openui_flip_tween", tween)
	tween.tween_property(part, "scale", target, THEME_SETTLE_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_callback(_end_part_transition.bind(part))


## The last frame of the old world, laid over the new one and faded out. Drawn under the host's
## HUD layers (CanvasLayer -1), so the HUD restyles crisply; the world never shows a half-built
## frame. Works the same in Forward+ and Compatibility (one viewport read-back per switch).
func _crossfade() -> void:
	var viewport := get_viewport()
	if viewport == null or DisplayServer.get_name() == "headless": return
	var image := viewport.get_texture().get_image()
	if image == null or image.is_empty(): return
	if _fade_layer != null and is_instance_valid(_fade_layer): _fade_layer.queue_free()
	_fade_layer = CanvasLayer.new()
	_fade_layer.name = "OpenUIThemeCrossfade"
	_fade_layer.layer = -1
	add_child(_fade_layer)
	var rect := TextureRect.new()
	rect.texture = ImageTexture.create_from_image(image)
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_layer.add_child(rect)
	var layer := _fade_layer
	var tween := rect.create_tween()
	tween.tween_property(rect, "modulate:a", 0.0, THEME_FADE_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(func() -> void: if is_instance_valid(layer): layer.queue_free())


## Light and fog of the theme. A switch is covered by the cross-fade, so they change at once.
func _apply_theme_rig() -> void:
	if theme == null or not apply_theme_rig: return
	if _theme_environment == null and _host_owns_environment(): return
	if theme.environment != null:
		if _theme_environment == null:
			_theme_environment = WorldEnvironment.new()
			_theme_environment.name = "OpenUIThemeEnvironment"
			add_child(_theme_environment)
		var next_env := theme.environment
		_theme_environment.environment = next_env
		_theme_environment.camera_attributes = _renderer_camera_attributes(theme.camera_attributes)
	if _theme_key_light == null:
		_theme_key_light = DirectionalLight3D.new()
		_theme_key_light.name = "OpenUIThemeKeyLight"
		_theme_key_light.rotation_degrees = Vector3(-56, -32, 0)
		_theme_key_light.shadow_enabled = true
		_theme_key_light.shadow_blur = 1.4
		_theme_key_light.directional_shadow_max_distance = 12.0
		add_child(_theme_key_light)
	if _theme_fill_light == null:
		_theme_fill_light = DirectionalLight3D.new()
		_theme_fill_light.name = "OpenUIThemeFillLight"
		_theme_fill_light.rotation_degrees = Vector3(-24, 160, 0)
		_theme_fill_light.shadow_enabled = false
		add_child(_theme_fill_light)
	_theme_key_light.light_color = theme.key_light_color
	_theme_key_light.light_energy = theme.key_light_energy
	_theme_fill_light.light_color = theme.fill_light_color
	_theme_fill_light.light_energy = theme.fill_light_energy


## A host that already set up its own WorldEnvironment keeps its look; the theme then only
## restyles parts. Hosts that want the theme to own light and fog leave the environment out.
func _host_owns_environment() -> bool:
	if not is_inside_tree(): return false
	for node in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		if node != _theme_environment and not is_ancestor_of(node): return true
	return false


func statement_text(statement_id: String) -> String:
	for statement in OpenUIParser.parse(_source).statements:
		if str(statement.id) == statement_id: return str(statement.raw)
	return ""


## Edit a generated part while keeping OpenUI Lang as the source of truth.
## Only the changed arguments are rewritten in the statement text, so expressions in the other
## arguments (bindings such as `game.enemies[0].hp`) survive the edit. Friendly aliases are
## accepted: colour/color -> tint, size -> scale, variant -> model, title -> name.
## Placement keys (offset: Vector3 or {x, z}, yaw: degrees) are not part of any signature: they
## are kept per statement, survive re-renders and theme switches, bake into the .tscn, and are
## shown as a `# placed` comment by statement_source().
func edit_part(statement_id: String, changes: Dictionary) -> Dictionary:
	var part := statement_node(statement_id)
	if part == null: return {"status": "missing", "statement": ""}
	var type_name := str(part.get_meta("openui_type", ""))
	var normalized := _normalize_edit_changes(type_name, changes)
	var placement := {}
	for key in ["offset", "yaw"]:
		if normalized.has(key):
			placement[key] = normalized[key]
			normalized.erase(key)
	# Parts without a scale parameter keep their size as a hand placement instead.
	if normalized.has("scale") and not part_parameters(type_name).has("scale"):
		placement["size"] = float(normalized["scale"])
		normalized.erase("scale")
	var statement := statement_text(statement_id)
	var result := {}
	if not normalized.is_empty():
		statement = _rewrite_statement(statement_id, type_name, normalized)
		if statement.is_empty(): return {"status": "unsupported", "statement": ""}
		result = apply_patch(statement)
		if not result.get("errors", []).is_empty():
			return {"status": "error", "statement": statement, "changes": normalized, "result": result}
	if not placement.is_empty():
		var current: Dictionary = _placements.get(statement_id, {"offset": Vector3.ZERO, "yaw": 0.0})
		if placement.has("offset"): current["offset"] = _as_offset(placement["offset"])
		if placement.has("yaw"): current["yaw"] = float(placement["yaw"])
		if placement.has("size"): current["size"] = clampf(float(placement["size"]), 0.2, 4.0)
		_placements[statement_id] = current
		_reposition_anchors()
	part_edited.emit(statement_id, statement, normalized.merged(placement))
	return {"status": "ok", "statement": statement, "source": statement_source(statement_id), "changes": normalized, "placement": placement, "result": result}


## The statement as written in the program, plus a `# placed` comment when the part was moved
## or turned by hand. Comments are ignored by the parser, so this text is valid OpenUI Lang.
func statement_source(statement_id: String) -> String:
	var raw := statement_text(statement_id)
	var placed: Dictionary = _placements.get(statement_id, {})
	if raw.is_empty() or placed.is_empty(): return raw
	var offset: Vector3 = placed.get("offset", Vector3.ZERO)
	var yaw := float(placed.get("yaw", 0.0))
	var size := float(placed.get("size", 1.0))
	var notes: Array[String] = []
	if not offset.is_zero_approx(): notes.append("moved x %+.2f z %+.2f" % [offset.x, offset.z])
	if not is_zero_approx(yaw): notes.append("turned %d°" % roundi(yaw))
	if not is_equal_approx(size, 1.0): notes.append("size %.2f×" % size)
	if notes.is_empty(): return raw
	return "%s\n# placed by hand: %s" % [raw, ", ".join(notes)]


func placement_of(statement_id: String) -> Dictionary:
	return (_placements.get(statement_id, {}) as Dictionary).duplicate()


## Ordered parameter names for a part type, read from the library signature.
func part_parameters(type_name: String) -> Array[String]:
	var out: Array[String] = []
	var components: Variant = library.spec.get("components", {}) if library != null else {}
	var entry: Variant = (components as Dictionary).get(type_name, {}) if components is Dictionary else {}
	var signature := str((entry as Dictionary).get("signature", "")) if entry is Dictionary else ""
	var open := signature.find("(")
	var close := signature.rfind(")")
	if open < 0 or close <= open: return out
	for chunk in signature.substr(open + 1, close - open - 1).split(","):
		var name := chunk.strip_edges().get_slice(":", 0).strip_edges().trim_suffix("?")
		if not name.is_empty(): out.append(name)
	return out


func _rewrite_statement(statement_id: String, type_name: String, changes: Dictionary) -> String:
	var order := part_parameters(type_name)
	var raw := statement_text(statement_id)
	var args: Array[String] = []
	var call_open := raw.find("(", raw.find("="))
	var call_close := _matching_paren(raw, call_open)
	if raw.is_empty() or call_open < 0 or call_close < 0 or order.is_empty():
		var props: Dictionary = statement_node(statement_id).get_meta("openui_props", {}).duplicate(true)
		for key in changes: props[key] = changes[key]
		return _serialize_part_statement(statement_id, type_name, props)
	args = _split_args(raw.substr(call_open + 1, call_close - call_open - 1))
	for key in changes:
		var index := order.find(str(key))
		if index < 0: continue
		while args.size() <= index: args.append("null")
		args[index] = _literal(changes[key])
	while not args.is_empty() and args[args.size() - 1] == "null": args.pop_back()
	return "%s = %s(%s)" % [statement_id, type_name, ", ".join(args)]


static func _matching_paren(text: String, open: int) -> int:
	if open < 0: return -1
	var depth := 0
	var quote := ""
	var i := open
	while i < text.length():
		var c := text[i]
		if not quote.is_empty():
			if c == "\\": i += 1
			elif c == quote: quote = ""
		elif c == "\"" or c == "'": quote = c
		elif c in ["(", "[", "{"]: depth += 1
		elif c in [")", "]", "}"]:
			depth -= 1
			if depth == 0: return i
		i += 1
	return -1


static func _split_args(text: String) -> Array[String]:
	var out: Array[String] = []
	var depth := 0
	var quote := ""
	var current := ""
	var i := 0
	while i < text.length():
		var c := text[i]
		if not quote.is_empty():
			current += c
			if c == "\\" and i + 1 < text.length():
				i += 1
				current += text[i]
			elif c == quote: quote = ""
		elif c == "\"" or c == "'":
			quote = c
			current += c
		elif c in ["(", "[", "{"]:
			depth += 1
			current += c
		elif c in [")", "]", "}"]:
			depth -= 1
			current += c
		elif c == "," and depth == 0:
			out.append(current.strip_edges())
			current = ""
		else: current += c
		i += 1
	if not current.strip_edges().is_empty() or not out.is_empty(): out.append(current.strip_edges())
	return out


static func _as_offset(value: Variant) -> Vector3:
	if value is Vector3: return value
	if value is Vector2: return Vector3(value.x, 0, value.y)
	if value is Dictionary: return Vector3(float(value.get("x", 0.0)), float(value.get("y", 0.0)), float(value.get("z", 0.0)))
	return Vector3.ZERO


func _apply_placements() -> void:
	for statement_id in _placements:
		var part := statement_node(statement_id)
		if part == null or part.has_meta("openui_flip_home"): continue
		var placed: Dictionary = _placements[statement_id]
		part.global_position += part.global_basis.orthonormalized() * (placed.get("offset", Vector3.ZERO) as Vector3)
		part.rotate_object_local(Vector3.UP, deg_to_rad(float(placed.get("yaw", 0.0))))
		part.scale *= float(placed.get("size", 1.0))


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


## Number of streaming ghosts in the world (tests, diagnostics).
func placeholder_count() -> int:
	return _ghosts.size()


## Streaming ghosts by slot: "part|<statement id>" over a part still arriving, "<parent key>|<arg>|<entry>"
## for a referenced child not defined yet.
func placeholder_nodes() -> Dictionary:
	return _ghosts.duplicate()


func _clear_placeholders() -> void:
	for ghost in _ghosts.values(): _drop_ghost(ghost)
	_ghosts.clear()


func _drop_ghost(ghost: Variant) -> void:
	if not is_instance_valid(ghost): return
	var node := ghost as Node
	if node.get_parent() != null: node.get_parent().remove_child(node)
	node.queue_free()


func _sync_placeholders() -> void:
	var wanted := {}
	if stream_placeholders and _streaming and _program != null:
		for key in _nodes:
			var value: Variant = _nodes[key]
			if not is_instance_valid(value): continue
			var part := value as Node3D
			# a part stays hidden until its statement's line completes: hold its spot at its size
			if not _appeared.has(key) and not part.visible:
				var slot := "part|" + str(key)
				wanted[slot] = true
				_ghost(slot, str(key)).configure(str(key), OpenUIWorldPlaceholder.bounds_of(part), _ghost_color())
			# its children's tokens wait until the part itself shows
			if not part.is_visible_in_tree(): continue
			var statement := _program.statement(str(key))
			if statement.is_empty() or statement.get("kind") != "value" or statement.expr.get("k") != "call": continue
			if part.has_method("owns_children"): continue
			_ghost_pending_children(statement.expr, part, str(key), wanted)
	for slot in _ghosts.keys():
		if wanted.has(slot): continue
		_drop_ghost(_ghosts[slot])
		_ghosts.erase(slot)


## Children of `part` its statement references that have not rendered: tokens in a row where the
## part stands (an Area without an anchor stands at the fallback anchor, the table).
func _ghost_pending_children(call: Dictionary, part: Node3D, key: String, wanted: Dictionary) -> void:
	var definition: Variant = _program.library.components.get(str(call.name))
	if definition == null: return
	var props: Dictionary = part.get_meta("openui_props", {})
	var params: Array = definition.params
	var pending: Array = []
	for i in mini(call.args.size(), params.size()):
		var arg: Dictionary = call.args[i]
		if arg.k != "array": continue
		var kept: Variant = props.get(str(params[i].name))
		if not kept is Array: kept = []
		var cursor := 0
		for j in arg.values.size():
			var entry: Dictionary = arg.values[j]
			if entry.k != "ref":
				if cursor < kept.size(): cursor += 1
				continue
			var item: Variant = kept[cursor] if cursor < kept.size() else null
			if item is Dictionary and str(item.get("statementId", "")) == str(entry.n):
				cursor += 1
				continue
			if item != null and not item is Dictionary and not _program.statement(str(entry.n)).is_empty():
				cursor += 1 # a plain value
				continue
			pending.append(["%s|%d|%d" % [key, i, j], str(entry.n)])
	if pending.is_empty(): return
	var stand: Node3D = part
	if str(_types.get(key, "")) == "Area" and str(props.get("anchor", "")).is_empty():
		var fallback := _anchors.get(_fallback_anchor_name.to_lower()) as Node3D
		if fallback != null and is_instance_valid(fallback): stand = fallback
	var unit := clampf(stand.global_basis.get_scale().x, 0.1, 1.0)
	var size := OpenUIWorldPlaceholder.TOKEN_SIZE * unit
	var spacing := size.x * 1.8
	for n in pending.size():
		var slot: String = pending[n][0]
		wanted[slot] = true
		var offset := Vector3((n - (pending.size() - 1) * 0.5) * spacing, 0, 0)
		var at := _anchor_position(stand, offset)
		_ghost(slot, pending[n][1]).configure(pending[n][1], AABB(at - Vector3(size.x * 0.5, 0, size.z * 0.5), size), _ghost_color())


func _ghost(slot: String, reference: String) -> OpenUIWorldPlaceholder:
	var ghost := _ghosts.get(slot) as OpenUIWorldPlaceholder
	if ghost != null and is_instance_valid(ghost): return ghost
	if _ghost_root == null or not is_instance_valid(_ghost_root):
		_ghost_root = Node3D.new()
		_ghost_root.name = "OpenUIWorldPlaceholders"
		add_child(_ghost_root)
	ghost = OpenUIWorldPlaceholder.new()
	ghost.ref_name = reference
	_ghost_root.add_child(ghost)
	_ghosts[slot] = ghost
	return ghost


func _ghost_color() -> Color:
	return theme.color("accent", Color("d7ad58")) if theme != null else Color("d7ad58")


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
	_apply_placements()
	_glide_moved_parts()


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
	# A part that renders its own children (Window: standard UI components as Controls) keeps them.
	if not part.has_method("owns_children"): _collect_components(props, path, children)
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
	if _program != null: props = _program.library.fit_props(str(data.get("type", "")), props)
	part.set_meta("openui_props", props)
	part.set_meta("openui_theme", theme)
	if part.has_method("set_world_theme"): part.call("set_world_theme", theme)
	if part.has_method("configure"): part.call("configure", props)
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
	if anchor_name.is_empty() and type_name == "Prop": anchor_name = "scenery"
	var anchor := _anchors.get(anchor_name) as Node3D
	if anchor == null and type_name != "Area" and not _fallback_anchor_name.is_empty():
		anchor = _anchors.get(_fallback_anchor_name.to_lower()) as Node3D
	if anchor != null and is_instance_valid(anchor):
		part.global_transform = anchor.global_transform
	elif parent == _mount and type_name != "Area": part.position = Vector3.ZERO


func _reposition_anchors() -> void:
	for key in _nodes:
		var value: Variant = _nodes[key]
		if not is_instance_valid(value): continue
		var part := value as Node3D
		_place_at_anchor(part, str(_types.get(key, "")), part.get_meta("openui_props", {}), part.get_parent() as Node3D)
	_layout_anchor_groups()
	_apply_placements()
	_glide_moved_parts(true)


func _layout_anchor_groups() -> void:
	var groups: Dictionary = {}
	var scenery: Array = []
	var others: Array = []
	for key in _nodes:
		var value: Variant = _nodes[key]
		if not is_instance_valid(value): continue
		var part := value as Node3D
		var props: Dictionary = part.get_meta("openui_props", {})
		var anchor_name := str(props.get("anchor", "")).to_lower()
		var type_name := str(_types.get(key, ""))
		if type_name == "Prop" and (anchor_name.is_empty() or anchor_name == "scenery" or not _anchors.has(anchor_name)):
			scenery.append(part)
			continue
		others.append(part)
		if anchor_name.is_empty(): continue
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
		elif anchor_name == "enemy_floor": _layout_figures(anchor, parts)
		elif anchor_name == "counter": _layout_arc(anchor, parts, 0.52, 0.08)
		elif anchor_name == "loot_spot": _layout_loot(anchor, parts)
	# Scenery goes last: it is laid out around wherever the other parts ended up.
	if not scenery.is_empty():
		var stage := _anchors.get("scenery") as Node3D
		if stage == null or not is_instance_valid(stage): stage = _anchors.get(_fallback_anchor_name.to_lower()) as Node3D
		if stage != null and is_instance_valid(stage): SCENERY_LAYOUT.layout(stage, scenery, others, _scenery_zones(others))


## The table zones a fight fills, handed to the scenery layout before the figures and the dice
## arrive, so scenery placed early never stands where they land (OpenUISceneryLayout pins a piece
## once it shows). A fight is a CameraFocus on the enemy floor or a figure on it. The zones: the
## first FIGURE_ZONE_SLOTS figure slots (see _figure_offset) and the dice tray. An anchor's
## `openui_zone` meta (Vector2, half width and half depth in its own units) overrides the size;
## a theme sets a figure's with part_styles.Enemy.zone.
func _scenery_zones(others: Array) -> Array:
	var zones: Array = []
	var fight := false
	for part in others:
		var type_name := str((part as Node3D).get_meta("openui_type", ""))
		var target := str(((part as Node3D).get_meta("openui_props", {}) as Dictionary).get("target", "")).to_lower()
		if type_name == "Enemy" or (type_name == "CameraFocus" and target == "enemy_floor"): fight = true
	if not fight: return zones
	var floor := _anchors.get("enemy_floor") as Node3D
	if floor != null and is_instance_valid(floor):
		# a theme whose figures stand narrower or wider says so (part_styles.Enemy.zone)
		var half: Vector2 = floor.get_meta("openui_zone", theme.style("Enemy", "zone", FIGURE_ZONE) if theme != null else FIGURE_ZONE)
		# the pair is the action; the back rank is only kept free
		for i in FIGURE_ZONE_SLOTS:
			zones.append({"corners": _zone_corners(floor, _figure_offset(floor, i), half), "hero": i < 2, "figure": true})
	var tray := _anchors.get("dice_tray") as Node3D
	if tray != null and is_instance_valid(tray):
		zones.append({"corners": _zone_corners(tray, Vector3.ZERO, tray.get_meta("openui_zone", DICE_TRAY_ZONE))})
	return zones


## World corners of a zone of half size `half` (the anchor's own units) around a spot `offset`
## metres from the anchor.
func _zone_corners(anchor: Node3D, offset: Vector3, half: Vector2) -> Array:
	var basis := anchor.global_basis.orthonormalized()
	var scale_by := anchor.global_basis.get_scale().x
	var centre := _anchor_position(anchor, offset)
	var corners: Array = []
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			corners.append(centre + basis * Vector3(sx * half.x, 0.0, sz * half.y) * scale_by)
	return corners


## While an answer streams in, a part already on the table that the layout moves (a second card
## joins the row; figures and scenery keep their spots) does not jump: it stays where it is drawn
## until the new spot has held for GLIDE_HOLD seconds (a spot the layout takes back at once is
## never shown), then glides there over GLIDE_TIME. Outside a stream, and with snap (anchors
## re-placed for a theme, a hand placement), parts go straight to their spot.
func _glide_moved_parts(snap := false) -> void:
	var gliding := (_streaming or _stream_settling) and not snap and not Engine.is_editor_hint() and is_inside_tree()
	for key in _nodes:
		var value: Variant = _nodes[key]
		if not is_instance_valid(value): continue
		var part := value as Node3D
		var target := part.global_position
		var settled: Variant = (part.get_meta(GLIDE_TARGET_META) if part.has_meta(GLIDE_TARGET_META) else null)
		if settled is Vector3 and (settled as Vector3).distance_to(target) < 0.002:
			# same spot as before: a glide or hold under way keeps drawing where it is
			if part.has_meta(GLIDE_AT_META): part.global_position = part.get_meta(GLIDE_AT_META)
			if part.has_meta(GLIDE_PENDING_META): part.remove_meta(GLIDE_PENDING_META)
			continue
		if not gliding or not settled is Vector3 or not _appeared.has(key) or not part.is_visible_in_tree():
			_stop_glide(part)
			part.set_meta(GLIDE_TARGET_META, target)
			continue
		var shown: Vector3 = part.get_meta(GLIDE_AT_META, settled)
		part.set_meta(GLIDE_AT_META, shown)
		part.global_position = shown
		var pending: Variant = (part.get_meta(GLIDE_PENDING_META) if part.has_meta(GLIDE_PENDING_META) else null)
		if pending is Vector3 and (pending as Vector3).distance_to(target) < 0.002: continue
		part.set_meta(GLIDE_PENDING_META, target)
		get_tree().create_timer(GLIDE_HOLD).timeout.connect(_start_glide.bind(part, target))


func _start_glide(part: Node3D, target: Vector3) -> void:
	if not is_instance_valid(part) or not part.is_inside_tree(): return
	var pending: Variant = (part.get_meta(GLIDE_PENDING_META) if part.has_meta(GLIDE_PENDING_META) else null)
	if not pending is Vector3 or (pending as Vector3).distance_to(target) >= 0.002: return
	part.remove_meta(GLIDE_PENDING_META)
	var running: Variant = (part.get_meta(GLIDE_TWEEN_META) if part.has_meta(GLIDE_TWEEN_META) else null)
	if running is Tween and (running as Tween).is_valid(): (running as Tween).kill()
	var from: Vector3 = part.get_meta(GLIDE_AT_META, part.global_position)
	part.set_meta(GLIDE_TARGET_META, target)
	var tween := part.create_tween()
	part.set_meta(GLIDE_TWEEN_META, tween)
	tween.tween_method(func(t: float) -> void:
		if not is_instance_valid(part): return
		var at := from.lerp(target, t)
		part.set_meta(GLIDE_AT_META, at)
		part.global_position = at, 0.0, 1.0, GLIDE_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(func() -> void:
		if not is_instance_valid(part): return
		for meta in [GLIDE_AT_META, GLIDE_TWEEN_META]:
			if part.has_meta(meta): part.remove_meta(meta))


func _stop_glide(part: Node3D) -> void:
	var running: Variant = (part.get_meta(GLIDE_TWEEN_META) if part.has_meta(GLIDE_TWEEN_META) else null)
	if running is Tween and (running as Tween).is_valid(): (running as Tween).kill()
	for meta in [GLIDE_AT_META, GLIDE_TWEEN_META, GLIDE_PENDING_META]:
		if part.has_meta(meta): part.remove_meta(meta)


## Figures keep the slot they arrived in: a newcomer takes the lowest free one (_figure_offset:
## a pair side by side on the anchor, then a back rank behind them), so a figure joining the
## fight, or one of the last answer's leaving, never shifts the others.
func _layout_figures(anchor: Node3D, parts: Array) -> void:
	var taken := {}
	for part in parts:
		if (part as Node3D).has_meta(FIGURE_SLOT_META): taken[int((part as Node3D).get_meta(FIGURE_SLOT_META))] = true
	for part in parts:
		var node := part as Node3D
		if not node.has_meta(FIGURE_SLOT_META):
			var free := 0
			while taken.has(free): free += 1
			taken[free] = true
			node.set_meta(FIGURE_SLOT_META, free)
		node.global_position = _anchor_position(anchor, _figure_offset(anchor, int(node.get_meta(FIGURE_SLOT_META))))


## Where figure slot i stands from the enemy floor anchor (metres): the first two side by side
## either side of it, the rest in a rank behind them (behind the gap, then outward).
## Miniature-scale anchors (scale < 1) pack figures proportionally closer.
func _figure_offset(anchor: Node3D, i: int) -> Vector3:
	var figure_scale := clampf(anchor.global_basis.get_scale().x, 0.1, 1.0)
	var minimum_width := 0.9 * figure_scale
	var spacing := maxf(minimum_width, minf(1.1, minimum_width * (1.8 if figure_scale >= 1.0 else 1.45)))
	if i < 2: return Vector3(spacing * (-0.5 if i == 0 else 0.5), 0.0, 0.0)
	var j := i - 2
	var across := float((j + 1) / 2) * (-1.0 if j % 2 == 1 else 1.0)
	return Vector3(across * spacing, 0.0, -FIGURE_BACK_RANK * spacing)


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
		if part.has_method("set_display_mode"): part.call("set_display_mode", str(anchor.get_meta("openui_item_display", "")))
		var x := (i - (count - 1) * 0.5) * spacing
		var z := depth * (1.0 - absf(i - (count - 1) * 0.5) / maxi((count - 1) * 0.5, 1.0))
		part.global_position = _anchor_position(anchor, Vector3(x, 0, z))


func _layout_loot(anchor: Node3D, parts: Array) -> void:
	var count := parts.size()
	for part in parts:
		if (part as Node3D).has_method("set_display_mode"): (part as Node3D).call("set_display_mode", str(anchor.get_meta("openui_item_display", "")))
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
	part.set_meta("openui_leaving", true)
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


## A theme asks for far depth of field with `metadata/openui_dof_far` on its camera attributes. It is
## switched on only where the renderer supports it, so the Compatibility renderer loads it without warnings.
func _renderer_camera_attributes(attributes: CameraAttributes) -> CameraAttributes:
	if not (attributes is CameraAttributesPractical) or not bool(attributes.get_meta("openui_dof_far", false)): return attributes
	if RenderingServer.get_current_rendering_method() == "gl_compatibility": return attributes
	var with_dof := attributes.duplicate() as CameraAttributesPractical
	with_dof.dof_blur_far_enabled = true
	return with_dof


func _resolve_theme(value: Variant) -> OpenUIWorldTheme:
	if value is OpenUIWorldTheme: return value as OpenUIWorldTheme
	var id := str(value).strip_edges().to_lower()
	if id.is_empty(): return null
	var path := "res://addons/openui_world/themes/%s/theme.tres" % id
	return load(path) as OpenUIWorldTheme if ResourceLoader.exists(path) else null


func _set_theme_labels(part: Node3D) -> void:
	if theme == null: return
	# The theme that dressed this part last gets to take its own pieces off first.
	var before: Variant = part.get_meta("openui_theme_applied") if part.has_meta("openui_theme_applied") else null
	if before is OpenUIWorldTheme and before != theme: (before as OpenUIWorldTheme).release_node(part)
	part.set_meta("openui_theme_applied", theme)
	theme.apply_to_node(part)
	# The theme is also applied to the interaction prompt, which is a sibling of parts.
	if interactor != null and interactor.has_method("set_world_theme"):
		interactor.call("set_world_theme", theme)


func _set_theme_picker() -> void:
	if not theme_switcher_enabled or _theme_picker != null: return
	_theme_paths = available_themes()
	_theme_index = maxi(0, _theme_paths.find(theme.id))
	_theme_picker = CanvasLayer.new()
	_theme_picker.name = "OpenUIWorldThemePicker"
	_theme_picker.layer = 40
	add_child(_theme_picker)
	# A compact chip, top-right, that grows leftwards so long theme names never clip.
	var chip := PanelContainer.new()
	chip.name = "ThemePicker"
	chip.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	chip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	chip.offset_right = -20.0
	chip.offset_left = -20.0
	chip.offset_top = 18.0
	chip.mouse_filter = Control.MOUSE_FILTER_STOP
	chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	chip.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_cycle_theme(false)
			chip.accept_event())
	_theme_picker.add_child(chip)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(row)
	var swatches := HBoxContainer.new()
	swatches.name = "Swatches"
	swatches.add_theme_constant_override("separation", 3)
	swatches.alignment = BoxContainer.ALIGNMENT_CENTER
	swatches.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in 3:
		var dot := ColorRect.new()
		dot.custom_minimum_size = Vector2(8, 8)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		swatches.add_child(dot)
	row.add_child(swatches)
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", -4)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(text)
	var caption := Label.new()
	caption.name = "Caption"
	caption.text = "WORLD THEME"
	caption.set_meta("openui_theme_keep_color", true)
	text.add_child(caption)
	var title := Label.new()
	title.name = "Title"
	title.set_meta("openui_theme_keep_color", true)
	text.add_child(title)
	var key := Label.new()
	key.name = "KeyCap"
	key.text = "Y"
	key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	key.custom_minimum_size = Vector2(24, 24)
	key.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	key.set_meta("openui_theme_keep_color", true)
	row.add_child(key)
	_theme_button = chip
	_update_theme_picker()


## Theme ids found as folders below addons/openui_world/themes/ (each holding a theme.tres), sorted.
func available_themes() -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open("res://addons/openui_world/themes")
	if dir != null:
		dir.list_dir_begin()
		var entry := dir.get_next()
		while not entry.is_empty():
			if dir.current_is_dir() and ResourceLoader.exists("res://addons/openui_world/themes/%s/theme.tres" % entry):
				out.append(entry.to_lower())
			entry = dir.get_next()
		dir.list_dir_end()
	out.sort()
	return out


func _update_theme_picker() -> void:
	if _theme_button == null or theme == null: return
	var chip := _theme_button
	var box := StyleBoxFlat.new()
	box.bg_color = theme.hud_panel()
	box.border_color = theme.color("hud_border", Color(theme.color("accent"), 0.55))
	box.set_border_width_all(1)
	box.set_corner_radius_all(4)
	box.content_margin_left = 12
	box.content_margin_right = 8
	box.content_margin_top = 5
	box.content_margin_bottom = 6
	chip.add_theme_stylebox_override("panel", box)
	var swatches := chip.find_child("Swatches", true, false)
	var colors := [theme.color("accent"), theme.color("danger"), theme.overlay_ink()]
	for i in swatches.get_child_count():
		(swatches.get_child(i) as ColorRect).color = colors[i]
	var caption := chip.find_child("Caption", true, false) as Label
	caption.add_theme_font_override("font", theme.bold_font())
	caption.add_theme_font_size_override("font_size", 10)
	caption.add_theme_color_override("font_color", theme.color("muted"))
	var title := chip.find_child("Title", true, false) as Label
	title.text = theme.display_name
	title.add_theme_font_override("font", theme.font(true))
	title.add_theme_font_size_override("font_size", 19)
	title.add_theme_color_override("font_color", theme.overlay_ink())
	var key := chip.find_child("KeyCap", true, false) as Label
	key.add_theme_font_override("font", theme.bold_font())
	key.add_theme_font_size_override("font_size", 12)
	key.add_theme_color_override("font_color", theme.color("accent"))
	var key_box := StyleBoxFlat.new()
	key_box.bg_color = Color(theme.color("surface"), 0.9)
	key_box.border_color = Color(theme.color("accent"), 0.5)
	key_box.set_border_width_all(1)
	key_box.border_width_bottom = 2
	key_box.set_corner_radius_all(3)
	key.add_theme_stylebox_override("normal", key_box)
	chip.tooltip_text = "Switch world theme (%d installed)" % maxi(1, _theme_paths.size())


func _cycle_theme(showcase_only := false) -> void:
	var paths: Array = SHOWCASE_THEMES.filter(func(id: String) -> bool: return _theme_paths.has(id)) if showcase_only else _theme_paths
	if paths.is_empty(): return
	set_theme(paths[posmod(paths.find(theme.id) + 1, paths.size())], true)


func _unhandled_input(event: InputEvent) -> void:
	if not theme_switcher_enabled: return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_Y:
		_cycle_theme(true)
		get_viewport().set_input_as_handled()


func _normalize_edit_changes(type_name: String, changes: Dictionary) -> Dictionary:
	var normalized := {}
	for raw_key in changes:
		var key := str(raw_key)
		if type_name == "Prop" and key.to_lower() in ["model", "variant", "name", "title"]:
			normalized["key" if key.to_lower() in ["model", "variant"] else "label"] = changes[raw_key]
			continue
		match key.to_lower():
			"name", "title": normalized["title" if type_name == "Note" else "name"] = changes[raw_key]
			"colour", "color", "tint": normalized["tint"] = str(changes[raw_key])
			"variant": normalized["model"] = changes[raw_key]
			"size": normalized["scale"] = float(changes[raw_key])
			"hp", "max_hp", "model", "sides", "count", "price", "rarity", "text", "body", "reward", "difficulty", "label", "hint", "icon", "amount", "owned", "desc", "speaker", "current", "nodes", "paths", "action", "anchor", "scale": normalized[key] = changes[raw_key]
			"position", "offset", "move": normalized["offset"] = changes[raw_key]
			"rotation", "yaw", "turn": normalized["yaw"] = float(changes[raw_key].get("y", 0.0)) if changes[raw_key] is Dictionary else float(changes[raw_key])
			_: normalized[key] = changes[raw_key]
	return normalized


func _serialize_part_statement(statement_id: String, type_name: String, props: Dictionary) -> String:
	var order: Array[String] = []
	match type_name:
		"Enemy": order = ["name", "model", "hp", "max_hp", "action", "anchor", "scale"]
		"Dice": order = ["sides", "count", "action", "seed", "anchor"]
		"Item": order = ["name", "model", "price", "desc", "action", "owned", "anchor", "tint", "rarity"]
		"Note": order = ["title", "body", "reward", "difficulty", "action", "anchor"]
		"MapTable": order = ["nodes", "paths", "current", "action", "anchor"]
		"ChoiceCard": order = ["label", "hint", "icon", "action", "anchor"]
		"PriceTag": order = ["text", "price"]
		"Say": order = ["speaker", "text", "anchor"]
		"CoinPile": order = ["amount", "anchor"]
		_: order = part_parameters(type_name)
	if order.is_empty(): return ""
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

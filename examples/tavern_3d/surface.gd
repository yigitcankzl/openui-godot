class_name TavernSurface
extends Node3D

## A diegetic OpenUI surface: an OpenUIView inside a SubViewport, mapped onto a quad in the 3D world.
## Pointer input follows Godot's "GUI in 3D" pattern: ray -> quad plane -> UV -> viewport pixels.

signal answered
signal failed(message: String)

const GAME_SPEC := "res://addons/openui/library/game.spec.json"
const GAME_PROMPT := "res://addons/openui/library/game.prompt.txt"

var size_m := Vector2(1.0, 1.0)
var pixels := Vector2i(640, 640)
var viewport := SubViewport.new()
var view: OpenUIView
var client := OpenUILLMClient.new()
var session := OpenUISession.new()
var quad := MeshInstance3D.new()
var replay: OpenUIReplayTransport
## Ordered list of {"match": [keywords], "file": path}; the first match wins, the first entry is the default.
var recordings: Array[Dictionary] = []
var busy := false
var _last_pixel := Vector2(-1000, -1000)
var _hovered := false
var _button_down := false
var _next_quill_ms := 0


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if busy and now >= _next_quill_ms:
		_next_quill_ms = now + 190
		_feedback("quill")


func setup(quad_size: Vector2, pixel_size: Vector2i, persona: String, state: TavernGameState, force_replay := false, style_preset := "tavern_board") -> void:
	size_m = quad_size
	pixels = pixel_size
	viewport.size = pixels
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.transparent_bg = false
	add_child(viewport)
	var backing := Panel.new()
	backing.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := StyleBoxFlat.new()
	box.bg_color = Color("3b2414") if style_preset == "tavern_board" else Color("23272a")
	box.set_border_width_all(14)
	box.border_color = Color("24150d") if style_preset == "tavern_board" else Color("b08a3e")
	box.set_corner_radius_all(3)
	backing.add_theme_stylebox_override("panel", box)
	viewport.add_child(backing)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var content_margin := 20 if style_preset == "tavern_shop" else 28
	for side in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + side, content_margin)
	viewport.add_child(margin)
	view = OpenUIView.new()
	view.library = OpenUIComponentRegistry.from_file(GAME_SPEC)
	view.theme_preset = style_preset
	view.animate_changes = true
	view.name = "View"
	margin.add_child(view)
	view.component_feedback.connect(_feedback)
	client.name = "Client"
	add_child(client)
	session.name = "Session"
	session.prompt_path = GAME_PROMPT
	session.persona = TavernTools.QUERY_NOTE + "\n\n" + persona + "\n\n" + TavernTools.FINAL_RULES
	add_child(session)
	session.bind(view, client)
	TavernTools.register(session, state)
	state.changed.connect(_state_changed)
	session.status_changed.connect(func(status: String) -> void: busy = status == "streaming")
	session.response_done.connect(func(_program: String) -> void: answered.emit())
	session.failed.connect(func(message: String) -> void: failed.emit(message))
	if force_replay or not OpenUILLMClient.is_configured():
		replay = OpenUIReplayTransport.new()
		replay.chunk_size = 14
		client.configuration = {"api_base": "http://replay", "api_key": "replay", "model": "recorded"}
		client.set_transport(replay)
		# Choose the recording before the session asks, so @ToAssistant buttons branch to their own recording.
		view.action.disconnect(session._on_action)
		view.action.connect(func(event: Dictionary) -> void:
			_pick_for_action(event)
			session._on_action(event))
	var mesh := QuadMesh.new()
	mesh.size = size_m
	quad.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_texture = viewport.get_texture()
	material.emission_enabled = true
	material.emission_texture = viewport.get_texture()
	material.emission_energy_multiplier = 0.08
	material.roughness = 0.96
	quad.material_override = material
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(quad)


func show_program(text: String) -> void:
	view.set_program(text)


func is_replay() -> bool:
	return replay != null


## Replay mode: streams one listed recording (a DemoMode entry) as the answer to its exact
## prompt. A "follow_up" entry edits the finished answer on screen (refused while there is none
## or it is still streaming); any other entry replaces it.
func play_entry(entry: Dictionary) -> bool:
	if replay == null: return false
	if bool(entry.get("follow_up", false)):
		if session.current_program.is_empty() or client.is_active(): return false
	else: DemoMode.restart(session, client, view)
	replay.program = FileAccess.get_file_as_string(str(entry.path))
	return session.ask(str(entry.prompt))


func ask(message: String) -> bool:
	if replay != null: _pick(message)
	return session.ask(message)


func _pick_for_action(event: Dictionary) -> void:
	if str(event.get("type", "")) == "continue_conversation": _pick(str(event.get("humanFriendlyMessage", "")))


func _pick(message: String) -> void:
	if recordings.is_empty(): return
	replay.program = FileAccess.get_file_as_string(pick_recording(recordings, message, not session.current_program.is_empty()))


## Closest recording by keyword score; ties and no match fall back to the first (default) entry.
## A follow-up (a surface already on screen) prefers the entry's in-place patch recording.
static func pick_recording(entries: Array[Dictionary], message: String, follow_up := false) -> String:
	var lower := message.to_lower()
	var best := str(entries[0].file)
	var best_score := 0
	for entry in entries:
		var score := 0
		for keyword in entry.match:
			if lower.contains(str(keyword)): score += 1
		if score > best_score:
			best = str(entry.get("patch", entry.file)) if follow_up else str(entry.file)
			best_score = score
	return best


func _state_changed() -> void:
	view.refresh_queries.call_deferred()


func _feedback(kind: String) -> void:
	get_tree().call_group("tavern_ui_audio", "play_sfx", kind, global_position)


## Returns {"hit": bool, "distance": float, "pixel": Vector2} for a world-space ray.
func hit_test(origin: Vector3, direction: Vector3) -> Dictionary:
	var local_origin := quad.global_transform.affine_inverse() * origin
	var local_direction := quad.global_transform.basis.inverse() * direction
	if absf(local_direction.z) < 0.0001 or local_direction.z > 0.0: return {"hit": false}
	var t := -local_origin.z / local_direction.z
	if t < 0.0: return {"hit": false}
	var point := local_origin + local_direction * t
	if absf(point.x) > size_m.x * 0.5 or absf(point.y) > size_m.y * 0.5: return {"hit": false}
	var uv := Vector2(point.x / size_m.x + 0.5, 0.5 - point.y / size_m.y)
	return {"hit": true, "distance": (quad.global_transform * point).distance_to(origin), "pixel": uv * Vector2(pixels)}


func hover(pixel: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = pixel
	motion.global_position = pixel
	motion.relative = pixel - _last_pixel if _hovered else Vector2.ZERO
	# Held button lets Godot start drag and drop (InventoryGrid) on the 3D surface.
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT if _button_down else 0
	_last_pixel = pixel
	_hovered = true
	viewport.push_input(motion)


func unhover() -> void:
	if not _hovered: return
	_hovered = false
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(-1000, -1000)
	motion.global_position = motion.position
	viewport.push_input(motion)


func click(pixel: Vector2, button_index: int, pressed: bool) -> void:
	if button_index == MOUSE_BUTTON_LEFT: _button_down = pressed
	var event := InputEventMouseButton.new()
	event.position = pixel
	event.global_position = pixel
	event.button_index = button_index
	event.pressed = pressed
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed and button_index == MOUSE_BUTTON_LEFT else 0
	viewport.push_input(event)

class_name AdventureWorldEditOverlay
extends CanvasLayer

## Hosts the addon's OpenUIPartInspector in the adventure: Tab or right-click inspects the part
## in focus. With a model, its "Ask the model" line patches the statement live; in replay mode the
## line is hidden (the two bundled patches stay reachable through _on_ask for tools/shoot_world_edit.gd).

const PartInspector := preload("res://addons/openui_world/openui_part_inspector.gd")
const PATCH_REPLIES := [
	{"match": ["ashbone", "strong", "stronger", "harder", "buff", "tough", "tougher"], "file": "res://examples/adventure/recordings/edit_patch_ashbone.oui"},
	{"match": ["golden", "sword", "relic", "gold"], "file": "res://examples/adventure/recordings/edit_patch_golden_sword.oui"},
]

var scene
var world_view: OpenUIWorldView
var gm
var inspector: CanvasLayer = PartInspector.new()


func setup(host) -> void:
	scene = host
	world_view = host.view
	gm = host.gm
	layer = 6
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(inspector)
	inspector.setup(world_view)
	# replay mode: no model to ask for a patch, so the inspector offers direct edits only
	inspector.ask_enabled = gm == null or not gm.is_replay()
	inspector.ask_requested.connect(_on_ask)
	inspector.closed.connect(func() -> void: _make_room(false))
	set_process_unhandled_input(true)


func _unhandled_input(event: InputEvent) -> void:
	var toggle := false
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB:
		toggle = true
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		toggle = true
	if not toggle:
		return
	if inspector.is_open(): close_inspector()
	else: open_focused()
	get_viewport().set_input_as_handled()


func open_focused() -> void:
	var part := _focused_part()
	if part == null: return
	inspector.open(part)
	_make_room(true)


## Slides the subtitle band left so dialogue stays readable beside the inspector.
func _make_room(on: bool) -> void:
	var box: Control = scene.get("_subtitle_box")
	if box == null: return
	box.offset_right = -(PartInspector.PANEL_WIDTH + 24.0) if on else 0.0
	# The narrower band keeps a short line on one line: trim the side margins with it.
	var line: Control = scene.get("_subtitle")
	if line != null:
		line.offset_left = 40.0 if on else 150.0
		line.offset_right = -40.0 if on else -150.0
	# End the panel above the mode chip in the bottom-right corner.
	var panel := inspector.get_node_or_null("PartInspector") as Control
	if panel != null: panel.offset_bottom = -64.0


func close_inspector() -> void:
	inspector.close()


func _focused_part() -> Node3D:
	if world_view == null or world_view.interactor == null: return null
	return world_view.interactor.focused_part()


func _on_ask(statement_id: String, request: String) -> void:
	if gm != null and gm.is_replay():
		var patch_path := _pick_patch(request)
		if patch_path.is_empty():
			inspector.set_status("No recorded patch for that request in replay mode.")
			return
		world_view.apply_patch(FileAccess.get_file_as_string(patch_path))
		var part := world_view.statement_node(statement_id)
		if part != null: inspector.open(part)
		inspector.set_status("Applied recorded patch.")
		return
	if gm == null:
		inspector.set_status("No active session.")
		return
	gm.session.ask("edit %s: %s" % [statement_id, request], {"beat": gm.beat, "state": scene.state.snapshot()})
	inspector.set_status("Asked the model for a patch to %s." % statement_id)


func _pick_patch(request: String) -> String:
	var text := request.to_lower()
	for option in PATCH_REPLIES:
		for needle in option.match:
			if text.contains(str(needle).to_lower()):
				return str(option.file)
	return ""

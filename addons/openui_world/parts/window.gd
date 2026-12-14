extends Node3D

## Window(title, children, subtitle?, side?): an in-game UI window (a shop, a quest log, a
## character sheet) written in the same OpenUI Lang program as the world. Its children are the
## standard OpenUI components (Card, Row, Col, Grid, Title, Text, Badge, Button, List, Chart,
## Icon); they render as ordinary Control nodes through OpenUIView's reconciler, on the screen,
## framed and styled by the active world theme (OpenUIWorldTheme.make_window_frame()).
##
## While the answer streams, each child statement shows up when it completes, with the theme's
## own motion. A theme switch keeps every control and the program text; only the frame and the
## component styles change. Buttons route their Action back to the world view (activated), so
## @Run(Mutation), @Run(Query) and @ToAssistant behave exactly like a world part's action.

signal activated(event: Dictionary)

const REFERENCE_HEIGHT := 720.0
const LAYER := 8
## Reference-frame room kept for the HUD above and the subtitle below a side window.
const TOP := 96.0
const BOTTOM := 132.0

var props: Dictionary = {}
var world_theme: OpenUIWorldTheme
var layer := CanvasLayer.new()
var root := Control.new()
var frame: Control
var content := MarginContainer.new()
var column := VBoxContainer.new()
var kicker := Label.new()
var title := Label.new()
var rule_gap := Control.new()
var body := OpenUIView.new()
var _view: Node
var _revealed: Dictionary = {}
var _opened := false
var _leaving := false


func _init() -> void:
	# Labels inside are the frame's business, not apply_to_node's.
	set_meta("openui_theme_skip", true)
	layer.name = "WindowLayer"
	layer.layer = LAYER
	layer.visible = false
	add_child(layer)
	root.name = "WindowRoot"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	content.name = "Content"
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 2)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(column)
	kicker.name = "Kicker"
	title.name = "Title"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(kicker)
	column.add_child(title)
	rule_gap.custom_minimum_size.y = 16
	rule_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(rule_gap)
	body.name = "Body"
	body.library = OpenUIComponentRegistry.new({})
	body.reveal_pacing = false
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.action_handler = _on_action
	# Build the view's mount now, so its default preset never replaces the theme set below.
	body._ensure_ready()
	column.add_child(body)


func _enter_tree() -> void:
	_find_view()


func _ready() -> void:
	if frame == null: _build_frame()
	set_process(true)


## The world view that owns this part: completion and streaming state come from it.
func _find_view() -> void:
	var node := get_parent()
	while node != null and not node.has_method("is_statement_complete"): node = node.get_parent()
	if node == _view: return
	_view = node
	if _view == null: return
	if not _view.statement_completed.is_connected(_on_statement_completed): _view.statement_completed.connect(_on_statement_completed)
	if not _view.stream_finished.is_connected(_on_stream_finished): _view.stream_finished.connect(_on_stream_finished)


func configure(next: Dictionary) -> void:
	props = next
	if frame == null: _build_frame()
	_letter_header()
	var children: Array = []
	var raw: Variant = props.get("children", [])
	if raw is Array:
		for child in raw:
			if child is Dictionary and child.has("type"): children.append(child)
	# While streaming, children not written yet hold their slots with placeholders in the window's theme.
	body.set_mounted_source(_program(), _children_call())
	body.mount_tree({"type": "Col", "props": {"children": children, "gap": 3}, "statementId": ""}, _streaming())
	_apply_reveal()


func set_world_theme(next: OpenUIWorldTheme) -> void:
	if next == world_theme and frame != null: return
	world_theme = next
	_build_frame()
	if props.is_empty(): return
	_letter_header()
	if _opened and is_inside_tree() and frame != null: frame.call("open_motion", frame)


## Rebuilds the frame for the current theme and restyles every mounted control in place.
func _build_frame() -> void:
	var previous := frame
	if world_theme != null and world_theme.has_method("make_window_frame"): frame = world_theme.make_window_frame()
	else:
		frame = OpenUIWindowFrame.new()
		frame.call("setup", world_theme)
	frame.name = "Frame"
	if content.get_parent() != null: content.get_parent().remove_child(content)
	frame.add_child(content)
	root.add_child(frame)
	if previous != null and is_instance_valid(previous):
		root.remove_child(previous)
		previous.queue_free()
	var pad: Rect2 = frame.get("padding")
	content.add_theme_constant_override("margin_left", int(pad.position.x))
	content.add_theme_constant_override("margin_top", int(pad.position.y))
	content.add_theme_constant_override("margin_right", int(pad.size.x))
	content.add_theme_constant_override("margin_bottom", int(pad.size.y))
	body.library.ui_theme = frame.call("panel_theme")
	body.restyle()
	_letter_header()
	_layout()


func _letter_header() -> void:
	if frame == null: return
	var heading := str(props.get("title", ""))
	var sub := str(props.get("subtitle", "")) if props.get("subtitle") is String else ""
	if sub.is_empty(): sub = str(frame.get("kicker_default"))
	kicker.text = sub.to_upper() if frame.get("kicker_upper") else sub
	kicker.visible = not kicker.text.is_empty()
	title.text = heading.to_upper() if frame.get("title_upper") else heading
	_style_label(kicker, frame.get("kicker_font"), int(frame.get("kicker_size")), frame.call("c", "kicker"))
	_style_label(title, frame.get("title_font"), int(frame.get("title_size")), frame.call("c", "title"))


static func _style_label(label: Label, font: Variant, font_size: int, color: Color) -> void:
	if font is Font: label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)


func _process(_delta: float) -> void:
	layer.visible = is_visible_in_tree() and not props.is_empty()
	if layer.visible: _layout()


## Places the window in the 720p reference frame (scaled to the real viewport) on its side.
func _layout() -> void:
	if frame == null or not is_inside_tree(): return
	var viewport := get_viewport().get_visible_rect().size
	var s := maxf(viewport.y, 1.0) / REFERENCE_HEIGHT
	layer.transform = Transform2D(0.0, Vector2(s, s), 0.0, Vector2.ZERO)
	var ref := viewport / s
	root.size = ref
	var width := float(frame.get("width"))
	var pad: Rect2 = frame.get("padding")
	body.custom_minimum_size = Vector2(width - pad.position.x - pad.size.x, 0.0)
	var mount := body.get_node_or_null("OpenUIContent") as Control
	if mount != null: body.custom_minimum_size.y = mount.get_combined_minimum_size().y
	var height := content.get_combined_minimum_size().y
	var side := str(props.get("side", "right"))
	var top := TOP
	if height > ref.y - TOP - BOTTOM: top = maxf(64.0, ref.y - BOTTOM - height)
	var x := ref.x - width - 28.0
	if side == "left": x = 28.0
	elif side == "center":
		x = (ref.x - width) * 0.5
		top = maxf(64.0, (ref.y - height) * 0.5 - 20.0)
	frame.position = Vector2(x, top)
	frame.size = Vector2(width, height)
	content.position = Vector2.ZERO
	content.size = frame.size
	var rule_y := pad.position.y + rule_gap.position.y + rule_gap.size.y * 0.5
	if not is_equal_approx(float(frame.get("rule_y")), rule_y):
		frame.set("rule_y", rule_y)
		frame.queue_redraw()


## Screen rect (viewport pixels) of the window, for hosts that keep their 3D framing clear of it.
func screen_rect() -> Rect2:
	if frame == null or not layer.visible: return Rect2()
	var s := layer.transform.get_scale()
	return Rect2(frame.position * s, frame.size * s)


## Children are standard UI components rendered here, not world parts (see OpenUIWorldView).
func owns_children() -> bool:
	return true



func _program() -> OpenUIProgram:
	return _view.get("_program") as OpenUIProgram if _view != null else null


## This window's `children` argument as the mounted Col's call, so the body can match each child
## entry to its control ({} when the statement is unknown).
func _children_call() -> Dictionary:
	var program := _program()
	if program == null: return {}
	var statement := program.statement(str(get_meta("openui_statement_id", "")))
	var window: Variant = program.library.components.get("Window")
	if statement.is_empty() or statement.get("kind") != "value" or statement.expr.get("k") != "call" or window == null: return {}
	var params: Array = window.params
	for i in mini(statement.expr.args.size(), params.size()):
		if str(params[i].name) == "children": return {"k": "call", "name": "Col", "args": [statement.expr.args[i]]}
	return {}


func _streaming() -> bool:
	return _view != null and bool(_view.call("is_streaming"))


func _complete(statement_id: String) -> bool:
	return _view == null or not bool(_view.call("is_streaming")) or bool(_view.call("is_statement_complete", statement_id))


## Hides child statements that are still being written; shows (with the theme's motion) the ones
## that just completed.
func _apply_reveal() -> void:
	for key in body._nodes:
		var control: Variant = body._nodes[key]
		if not is_instance_valid(control): continue
		var id := str((control as Control).get_meta("openui_statement_id", ""))
		if id.is_empty() or id != str(key): continue
		if not _complete(id):
			(control as Control).visible = false
			continue
		(control as Control).visible = true
		if _revealed.has(id): continue
		_revealed[id] = true
		if _opened and frame != null and is_inside_tree(): frame.call("reveal_motion", control)
	body.refresh_placeholders()


func _on_statement_completed(_id: String) -> void:
	if not props.is_empty(): _apply_reveal()


func _on_stream_finished() -> void:
	if props.is_empty(): return
	body.mount_tree(body._mounted_root, false)
	_apply_reveal()


func _on_action(plan: Variant, label: String) -> void:
	if _streaming(): return
	activated.emit({"action": plan, "label": label, "window": str(props.get("title", ""))})


func appear() -> void:
	_opened = true
	if not is_inside_tree() or frame == null: return
	_layout()
	frame.call("open_motion", frame)


func disappear() -> void:
	_leaving = true
	if not is_inside_tree() or frame == null:
		queue_free()
		return
	var tween := frame.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(frame, "modulate:a", 0.0, 0.2)
	tween.tween_callback(queue_free)


func interaction_label() -> String:
	return ""

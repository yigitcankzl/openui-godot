class_name OpenUIPlayComponents
extends RefCounted


class FlashcardControl:
	extends PanelContainer
	var content := VBoxContainer.new()
	var text := Label.new()
	var hint := Label.new()
	var flipped := false
	func _init() -> void:
		custom_minimum_size = Vector2(220, 120); mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var box := VBoxContainer.new(); add_child(box); content.name = "Content"; content.size_flags_vertical = Control.SIZE_EXPAND_FILL; box.add_child(content)
		text.name = "Text"; text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; text.size_flags_vertical = Control.SIZE_EXPAND_FILL; content.add_child(text)
		hint.name = "Hint"; hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; box.add_child(hint); gui_input.connect(_input)
	func _input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT: flip()
	func flip() -> void:
		flipped = not flipped; var tween := create_tween(); tween.tween_property(content, "scale:x", 0.02, 0.12); tween.tween_callback(_show_side); tween.tween_property(content, "scale:x", 1.0, 0.12)
	func _show_side() -> void:
		text.text = str(get_meta("back_text", "")) if flipped else str(get_meta("front_text", ""))
		var managed: Array[Node] = []; for child in content.get_children(): if child.has_meta("openui_managed"): managed.append(child)
		for i in managed.size(): (managed[i] as CanvasItem).visible = (i >= managed.size() / 2) == flipped


class CelebrationControl:
	extends Control
	var pieces: Array[Dictionary] = []
	var running := false
	func _init() -> void: mouse_filter = Control.MOUSE_FILTER_IGNORE; custom_minimum_size.y = 120
	func celebrate() -> void:
		pieces.clear(); var random := RandomNumberGenerator.new(); random.seed = 94721
		for i in 72: pieces.append({"p": Vector2(random.randf_range(0, maxf(size.x, 320)), random.randf_range(-120, 0)), "v": Vector2(random.randf_range(-35, 35), random.randf_range(90, 210)), "r": random.randf_range(-5, 5), "c": i % 6})
		running = true; set_process(true)
	func _process(delta: float) -> void:
		if not running: return
		var alive := false
		for piece in pieces: piece.p += piece.v * delta; piece.v.y += 130 * delta; piece.r += delta * 4; if piece.p.y < size.y + 20: alive = true
		running = alive; set_process(alive); queue_redraw()
	func _draw() -> void:
		var colors := [Color("f0b94d"), Color("e96868"), Color("55b99b"), Color("6d91d7"), Color("b879bd"), Color("f18ab2")]
		for piece in pieces: draw_set_transform(piece.p, piece.r); draw_rect(Rect2(-4, -7, 8, 14), colors[piece.c]); draw_set_transform(Vector2.ZERO, 0)


static func supports(type_name: String) -> bool: return ["Flashcard", "Celebration"].has(type_name)
static func create(type_name: String) -> Control: return FlashcardControl.new() if type_name == "Flashcard" else CelebrationControl.new()
static func update(control: Control, type_name: String, props: Dictionary, palette: OpenUITheme) -> void:
	if type_name == "Flashcard":
		var card := control as FlashcardControl; card.set_meta("front_text", props.get("front", "") if props.get("front") is String else ""); card.set_meta("back_text", props.get("back", "") if props.get("back") is String else ""); card.text.text = str(card.get_meta("back_text" if card.flipped else "front_text")); card.hint.text = str(props.get("hint", "Tap to flip")); card.hint.add_theme_color_override("font_color", palette.muted); card.add_theme_stylebox_override("panel", palette.panel(true))
	elif bool(props.get("when", false)) and not bool(control.get_meta("celebrated", false)): control.set_meta("celebrated", true); (control as CelebrationControl).celebrate()
static func content(control: Control, type_name: String) -> Control: return (control as FlashcardControl).content if type_name == "Flashcard" else control

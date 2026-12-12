class_name ReplayChoices
extends VBoxContainer
## Replay mode's prompt picker (see DemoMode): one card per recorded prompt, showing the exact
## prompt, its source tag and a number key, then a row with Replay, Next and a speed toggle.
## Plain Controls; the host restyles them with set_style() so each demo keeps its own look, and
## forwards key events to handle_key() (1-9 pick, R replays, N plays the next one).

signal chosen(index: int)
signal replay_requested
signal next_requested
signal speed_changed(speed: float)

var entries: Array[Dictionary] = []
var current := -1
var speed := 1.0
var max_prompt_lines := 2
var columns := 1:
	set(value):
		columns = maxi(1, value)
		_grid.columns = columns

var controls := HBoxContainer.new()
var replay_button := Button.new()
var next_button := Button.new()
var speed_button := Button.new()

var _grid := GridContainer.new()
var _cards: Array[PanelContainer] = []
var _hover := -1
var _style := {
	"font": null, "bold_font": null, "prompt_size": 15, "tag_size": 11, "key_size": 13, "button_size": 13,
	"ink": Color("e8edf2"), "muted": Color("8da0b0"), "accent": Color("8fd3ef"),
	"card": Color("17212b"), "card_hover": Color("1f2c38"), "card_active": Color("223646"),
	"border": Color("354657"), "corner": 8, "button": Color("1c2b35"),
}


func _init() -> void:
	name = "ReplayChoices"
	add_theme_constant_override("separation", 8)
	_grid.name = "Cards"
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 6)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_grid)
	controls.name = "Controls"
	controls.add_theme_constant_override("separation", 8)
	add_child(controls)
	for pair in [[replay_button, "R   Replay", "ReplayButton"], [next_button, "N   Next", "NextButton"], [speed_button, "Speed 1×", "SpeedButton"]]:
		var button: Button = pair[0]
		button.text = pair[1]
		button.name = pair[2]
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		controls.add_child(button)
	replay_button.pressed.connect(func() -> void: replay_requested.emit())
	next_button.pressed.connect(func() -> void: next_requested.emit())
	speed_button.pressed.connect(_cycle_speed)


func set_entries(list: Array[Dictionary]) -> void:
	entries = list
	for card in _cards: card.queue_free()
	_cards.clear()
	for i in entries.size():
		var card := _make_card(i, entries[i])
		_grid.add_child(card)
		_cards.append(card)
	current = clampi(current, -1, entries.size() - 1)
	_restyle()


## Marks a card as the one playing, without emitting chosen.
func set_current(index: int) -> void:
	current = index
	_restyle()


func choose(index: int) -> void:
	if index < 0 or index >= entries.size(): return
	set_current(index)
	chosen.emit(index)


func next_index() -> int:
	return 0 if entries.is_empty() else (current + 1) % entries.size()


## Returns true when the key was one of ours (the host then marks the event handled).
func handle_key(event: InputEvent) -> bool:
	if not (event is InputEventKey and event.pressed and not event.echo): return false
	var key := event as InputEventKey
	if key.ctrl_pressed or key.alt_pressed or key.meta_pressed: return false
	var number := key.keycode - KEY_1
	if key.keycode >= KEY_KP_1 and key.keycode <= KEY_KP_9: number = key.keycode - KEY_KP_1
	if number >= 0 and number < mini(9, entries.size()):
		choose(number)
		return true
	if key.keycode == KEY_R:
		replay_requested.emit()
		return true
	if key.keycode == KEY_N:
		next_requested.emit()
		return true
	return false


func set_style(values: Dictionary) -> void:
	_style.merge(values, true)
	_restyle()


func _cycle_speed() -> void:
	var at := DemoMode.SPEEDS.find(speed)
	speed = DemoMode.SPEEDS[(at + 1) % DemoMode.SPEEDS.size()]
	speed_button.text = "Speed %d×" % int(speed)
	speed_changed.emit(speed)


func _make_card(index: int, entry: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	card.name = "Choice%d" % (index + 1)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.tooltip_text = str(entry.get("prompt", ""))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	var key := Label.new()
	key.name = "Key"
	key.text = str(index + 1) if index < 9 else "·"
	key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(key)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 1)
	row.add_child(column)
	var prompt := Label.new()
	prompt.name = "Prompt"
	prompt.text = "“%s”" % str(entry.get("prompt", ""))
	prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt.max_lines_visible = max_prompt_lines
	prompt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	prompt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(prompt)
	var tag := Label.new()
	tag.name = "Tag"
	tag.text = DemoMode.tag(entry)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(tag)
	card.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			card.accept_event()
			choose(index))
	card.mouse_entered.connect(func() -> void: _hover = index; _restyle())
	card.mouse_exited.connect(func() -> void:
		if _hover == index: _hover = -1
		_restyle())
	return card


func _restyle() -> void:
	var font: Font = _style.font
	var bold: Font = _style.bold_font if _style.bold_font != null else font
	for i in _cards.size():
		var card := _cards[i]
		var active := i == current
		var box := StyleBoxFlat.new()
		box.bg_color = _style.card_active if active else (_style.card_hover if i == _hover else _style.card)
		box.border_color = _style.accent if active else _style.border
		box.set_border_width_all(1)
		if active: box.border_width_left = 3
		box.set_corner_radius_all(int(_style.corner))
		box.content_margin_left = 10
		box.content_margin_right = 10
		box.content_margin_top = 6
		box.content_margin_bottom = 7
		card.add_theme_stylebox_override("panel", box)
		var key := card.find_child("Key", true, false) as Label
		var prompt := card.find_child("Prompt", true, false) as Label
		var tag := card.find_child("Tag", true, false) as Label
		_paint(key, bold, int(_style.key_size), _style.accent)
		_paint(prompt, font, int(_style.prompt_size), _style.ink)
		_paint(tag, font, int(_style.tag_size), _style.muted)
	for button: Button in [replay_button, next_button, speed_button]:
		if bold != null: button.add_theme_font_override("font", bold)
		button.add_theme_font_size_override("font_size", int(_style.button_size))
		button.add_theme_color_override("font_color", _style.ink)
		button.add_theme_color_override("font_hover_color", _style.accent)
		for state in ["normal", "hover", "pressed"]:
			var flat := StyleBoxFlat.new()
			flat.bg_color = _style.button if state == "normal" else _style.card_hover
			flat.border_color = _style.border if state == "normal" else _style.accent
			flat.set_border_width_all(1)
			flat.set_corner_radius_all(int(_style.corner))
			flat.content_margin_left = 10
			flat.content_margin_right = 10
			flat.content_margin_top = 3
			flat.content_margin_bottom = 4
			button.add_theme_stylebox_override(state, flat)


func _paint(label: Label, font: Font, size: int, color: Color) -> void:
	if label == null: return
	if font != null: label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)

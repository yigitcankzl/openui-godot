extends Control
## Title screen: three big buttons, one per demo. Keys 1-3 or arrows + Enter work too.

const FONT := preload("res://assets/fonts/im_fell_english/IMFellEnglish-Regular.ttf")
const FONT_SC := preload("res://assets/fonts/im_fell_english_sc/IMFellEnglishSC-Regular.ttf")
const INK := Color("2b2117")
const PARCHMENT := Color("e7d5ae")
const GOLD := Color("ffd36a")

const DEMOS := [
	{"title": "The Storyteller's Table", "blurb": "An AI game master. Each answer becomes a game moment: the map unrolls, skeletons rise, dice roll, loot drops.",
		"tag": "Real 3D game objects", "scene": "res://examples/adventure/adventure.tscn"},
	{"title": "Brom's Shop", "blurb": "Walk the tavern. The shopkeeper's wares appear as items on the counter, with price tags and coin piles.",
		"tag": "3D shop and quest board", "scene": "res://examples/tavern_3d/tavern.tscn"},
	{"title": "Panels & 2D", "blurb": "The classic OpenUI view: ask for a screen, watch native Control nodes stream in.",
		"tag": "Control panels", "scene": "res://examples/live_2d/main.tscn"},
]

var _buttons: Array[Button] = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("1d150e")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var glow := TextureRect.new()
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color("5a3c1c"), Color("1d150e00")])
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.45)
	tex.fill_to = Vector2(1.0, 0.45)
	glow.texture = tex
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(glow)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	column.custom_minimum_size = Vector2(760, 0)
	center.add_child(column)

	column.add_child(_label("OpenUI for Godot", FONT_SC, 54, GOLD))
	column.add_child(_label("A model streams its UI. Godot builds it from real nodes.", FONT, 22, Color("d9c7a0")))
	column.add_child(Control.new())
	for i in DEMOS.size():
		var button := _demo_button(i)
		column.add_child(button)
		_buttons.append(button)
	column.add_child(_label("1 / 2 / 3 or arrows + Enter    Esc inside a demo returns here    Replay mode needs no API key", FONT, 16, Color("9a7b50")))
	_buttons[0].grab_focus()


func _label(text: String, font: Font, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


func _demo_button(index: int) -> Button:
	var demo: Dictionary = DEMOS[index]
	var button := Button.new()
	button.custom_minimum_size = Vector2(0, 124)
	button.focus_mode = Control.FOCUS_ALL
	button.text = ""
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = PARCHMENT if state != "hover" and state != "focus" else Color("f3e4be")
		box.set_corner_radius_all(6)
		box.set_border_width_all(3 if state == "focus" or state == "hover" else 1)
		box.border_color = GOLD if state == "focus" or state == "hover" else Color("9a7b50")
		box.content_margin_left = 24
		box.content_margin_right = 24
		box.shadow_color = Color(0, 0, 0, 0.45)
		box.shadow_size = 8
		button.add_theme_stylebox_override(state, box)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right"]: margin.add_theme_constant_override("margin_" + side, 24)
	for side in ["top", "bottom"]: margin.add_theme_constant_override("margin_" + side, 10)
	button.add_child(margin)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(box)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := _label("%d  %s" % [index + 1, demo.title], FONT_SC, 30, INK)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	head.add_child(title)
	var tag := _label(demo.tag, FONT, 17, Color("8f3d32"))
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.autowrap_mode = TextServer.AUTOWRAP_OFF
	head.add_child(tag)
	box.add_child(head)
	var blurb := _label(demo.blurb, FONT, 19, Color("4a3a28"))
	blurb.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	blurb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(blurb)
	button.pressed.connect(_open.bind(index))
	return button


func _open(index: int) -> void:
	get_tree().change_scene_to_file(DEMOS[index].scene)


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo): return
	var number: int = event.keycode - KEY_1
	if number >= 0 and number < DEMOS.size():
		_open(number)

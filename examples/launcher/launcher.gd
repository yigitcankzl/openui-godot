extends Control
## Title screen in the paper theme's language: printed cards on a dark desk under one lamp.
## The themed adventure leads; the Playground, the shop and the 2D panels are smaller cards beside
## it. Keys 1-4, arrows + Enter, or a click open a demo. Control-only, so it runs on the web
## export (Compatibility renderer) as it does on desktop.

const DISPLAY := preload("res://addons/openui_world/themes/paper/fonts/DMSerifDisplay-Regular.ttf")
const ITALIC := preload("res://addons/openui_world/themes/paper/fonts/DMSerifDisplay-Italic.ttf")
const BODY := preload("res://addons/openui_world/themes/paper/fonts/Karla.ttf")
const TITLE_STRIP := preload("res://addons/openui_world/themes/paper/cutouts/hud_title.png")

const DESK := Color("201d19")
const LAMP := Color("4a3d2c")
const PAPER := Color("f2e8d5")
const PAPER_HOT := Color("fbf4e6")
const INK := Color("1b1a17")
const INK_SOFT := Color("4d473e")
const MUTED := Color("a39782")
const VERMILION := Color("d9381e")

const THEMES := [
	{"name": "Paper pop-up book", "image": "res://examples/launcher/thumbs/paper.jpg"},
	{"name": "Sci-fi holo-table", "image": "res://examples/launcher/thumbs/scifi.jpg"},
	{"name": "Candlelit dungeon", "image": "res://examples/launcher/thumbs/dungeon.jpg"},
]

const DEMOS := [
	{"title": "The Storyteller's Table", "subtitle": "One OpenUI program, three themes",
		"blurb": "An AI game master streams each scene as OpenUI Lang and the table builds it from real 3D parts: cards stand up, skeletons rise, dice roll.",
		"scene": "res://examples/adventure/adventure.tscn"},
	{"title": "Playground", "blurb": "Paste any OpenUI Lang answer, watch it stream into native nodes, restyle it with Y.",
		"scene": "res://examples/playground/playground.tscn"},
	{"title": "Brom's Shop", "blurb": "Walk the tavern: the shopkeeper's answer becomes wares, price tags and a quest board.",
		"scene": "res://examples/tavern_3d/tavern.tscn"},
	{"title": "Panels & 2D", "blurb": "The classic OpenUI view: a request for a screen streams in as native Control nodes.",
		"scene": "res://examples/live_2d/main.tscn"},
]

var _buttons: Array[Button] = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_desk()
	var page := MarginContainer.new()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]: page.add_theme_constant_override("margin_" + side, 64)
	page.add_theme_constant_override("margin_top", 28)
	page.add_theme_constant_override("margin_bottom", 20)
	add_child(page)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	page.add_child(column)
	column.add_child(_masthead())
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 28)
	column.add_child(row)
	var hero := _hero_card()
	hero.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero.size_flags_stretch_ratio = 1.75
	row.add_child(hero)
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 12)
	row.add_child(side)
	side.add_child(_label("Also on the desk", ITALIC, 22, MUTED))
	for i in range(1, DEMOS.size()): side.add_child(_small_card(i))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(spacer)
	side.add_child(_label(source_note(DemoMode.is_live()), BODY, 16, Color(PAPER, 0.82), true))
	for i in _buttons.size():
		var button := _buttons[i]
		button.focus_neighbor_top = _buttons[(i - 1 + _buttons.size()) % _buttons.size()].get_path()
		button.focus_neighbor_bottom = _buttons[(i + 1) % _buttons.size()].get_path()
		button.focus_neighbor_right = _buttons[1 if i == 0 else i].get_path()
		button.focus_neighbor_left = _buttons[0].get_path()
	_buttons[0].grab_focus()


## Where the answers come from, said plainly on the first screen.
static func source_note(live: bool) -> String:
	if live: return "Live: answers stream from the configured model as you ask. Esc inside a demo comes back here."
	return "Replay mode: each demo lists the prompts it has recorded answers for and plays them through the real streaming renderer. No key, no model calls. Esc inside a demo comes back here."


## A dark desk with one warm lamp pool, the way the paper theme lights its book.
func _build_desk() -> void:
	var desk := ColorRect.new()
	desk.color = DESK
	desk.set_anchors_preset(Control.PRESET_FULL_RECT)
	desk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(desk)
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([LAMP, Color(DESK, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.36, 0.42)
	texture.fill_to = Vector2(1.05, 0.9)
	var lamp := TextureRect.new()
	lamp.texture = texture
	lamp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lamp.stretch_mode = TextureRect.STRETCH_SCALE
	lamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lamp.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(lamp)


## The torn title strip from the game's HUD, and one line on what the project does.
func _masthead() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 30)
	var strip := Label.new()
	strip.text = "OpenUI for Godot"
	strip.add_theme_font_override("font", DISPLAY)
	strip.add_theme_font_size_override("font_size", 38)
	strip.add_theme_color_override("font_color", INK)
	var box := StyleBoxTexture.new()
	box.texture = TITLE_STRIP
	box.modulate_color = PAPER
	box.texture_margin_left = 28
	box.texture_margin_top = 20
	box.texture_margin_right = 28
	box.texture_margin_bottom = 28
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]: box.set_expand_margin(side, 14)
	box.content_margin_left = 16
	box.content_margin_right = 18
	box.content_margin_top = 0
	box.content_margin_bottom = 8
	strip.add_theme_stylebox_override("normal", box)
	row.add_child(strip)
	var line := _label("A model streams OpenUI Lang. Godot builds it from real nodes, as it arrives.", BODY, 19, Color(PAPER, 0.82))
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(line)
	return row


## The adventure: the big printed card, with the same opening shot in all three themes.
func _hero_card() -> PanelContainer:
	var demo: Dictionary = DEMOS[0]
	var button := _card(0)
	var column := _card_column(button, 30, 20)
	column.add_theme_constant_override("separation", 6)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", 14)
	var title := _label(demo.title, DISPLAY, 46, INK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(_keycap("1", 20))
	column.add_child(head)
	column.add_child(_label(demo.subtitle, ITALIC, 25, VERMILION))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 6)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(gap)
	var shots := HBoxContainer.new()
	shots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shots.add_theme_constant_override("separation", 14)
	for entry in THEMES: shots.add_child(_snapshot(entry))
	column.add_child(shots)
	var gap_slip := Control.new()
	gap_slip.custom_minimum_size = Vector2(0, 2)
	gap_slip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(gap_slip)
	column.add_child(_program_slip())
	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(0, 4)
	gap2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(gap2)
	column.add_child(_label(demo.blurb, BODY, 18, INK_SOFT, true))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(spacer)
	var actions := HBoxContainer.new()
	actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actions.add_theme_constant_override("separation", 18)
	var play := _label("Play the adventure", BODY, 19, PAPER)
	var stamp := StyleBoxFlat.new()
	stamp.bg_color = VERMILION
	stamp.content_margin_left = 18
	stamp.content_margin_right = 18
	stamp.content_margin_top = 7
	stamp.content_margin_bottom = 9
	play.add_theme_stylebox_override("normal", stamp)
	actions.add_child(play)
	actions.add_child(_hint_pair("Y", "switch theme"))
	actions.add_child(_hint_pair("T", "ask the storyteller" if DemoMode.is_live() else "recorded requests"))
	column.add_child(actions)
	return button


## The three lines of the recorded answer that every snapshot above draws.
func _program_slip() -> Control:
	var slip := PanelContainer.new()
	slip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color("e9dcc2")
	box.border_color = Color(INK, 0.85)
	box.border_width_left = 3
	box.content_margin_left = 14
	box.content_margin_right = 10
	box.content_margin_top = 6
	box.content_margin_bottom = 7
	slip.add_theme_stylebox_override("panel", box)
	var text := RichTextLabel.new()
	text.bbcode_enabled = true
	text.fit_content = true
	text.scroll_active = false
	text.autowrap_mode = TextServer.AUTOWRAP_OFF
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_theme_font_override("normal_font", BODY)
	text.add_theme_font_size_override("normal_font_size", 15)
	text.add_theme_color_override("default_color", INK_SOFT)
	var lines := PackedStringArray()
	for card in [["keep", "Old Keep", "Crumbled stones under a gray sky."], ["road", "River Road", "A muddy path beside a slow current."], ["cave", "Mire Cave", "A damp mouth in the cliffside."]]:
		lines.append("%s = [color=#%s]ChoiceCard[/color](\"%s\", \"%s\", …)" % [card[0], VERMILION.to_html(false), card[1], card[2]])
	text.text = "\n".join(lines)
	slip.add_child(text)
	return slip


func _snapshot(entry: Dictionary) -> Control:
	var frame := VBoxContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.add_theme_constant_override("separation", 6)
	var mount := PanelContainer.new()
	mount.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var edge := StyleBoxFlat.new()
	edge.bg_color = INK
	edge.set_content_margin_all(2)
	mount.add_theme_stylebox_override("panel", edge)
	var picture := TextureRect.new()
	picture.texture = load(str(entry.image)) as Texture2D
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.custom_minimum_size = Vector2(0, 96)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mount.add_child(picture)
	frame.add_child(mount)
	frame.add_child(_label(str(entry.name), BODY, 15, INK_SOFT))
	return frame


## The Playground, the shop and the 2D panels: smaller cards with the same paper and key.
func _small_card(index: int) -> PanelContainer:
	var demo: Dictionary = DEMOS[index]
	var button := _card(index)
	button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var column := _card_column(button, 20, 10)
	column.add_theme_constant_override("separation", 2)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := _label(demo.title, DISPLAY, 26, INK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(_keycap(str(index + 1), 16))
	column.add_child(head)
	column.add_child(_label(demo.blurb, BODY, 15, INK_SOFT, true))
	return button


## A printed card: the paper sheet sizes itself to its content; a flat Button over the whole
## sheet takes the click, the focus and the keys.
func _card(index: int) -> PanelContainer:
	var card := PanelContainer.new()
	card.name = "Card%d" % (index + 1)
	var button := Button.new()
	button.name = "Demo%d" % (index + 1)
	button.flat = true
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.pressed.connect(_open.bind(index))
	for signal_name in ["focus_entered", "focus_exited", "mouse_entered", "mouse_exited"]:
		button.connect(signal_name, _restyle_card.bind(card, button))
	card.set_meta("button", button)
	_buttons.append(button)
	_restyle_card(card, button)
	return card


func _restyle_card(card: PanelContainer, button: Button) -> void:
	var hot := button.has_focus() or button.is_hovered()
	var box := StyleBoxFlat.new()
	box.bg_color = PAPER_HOT if hot else PAPER
	# a printed card casts a hard offset shadow on the desk, like the paper theme's sheets
	box.shadow_color = Color(0, 0, 0, 0.5)
	box.shadow_size = 1
	box.shadow_offset = Vector2(7, 8) if hot else Vector2(5, 6)
	# the chosen card gets a vermilion rule
	box.border_color = VERMILION if hot else Color(INK, 0.0)
	box.set_border_width_all(2 if hot else 0)
	card.add_theme_stylebox_override("panel", box)


func _card_column(card: PanelContainer, side_margin: int, top_margin: int) -> VBoxContainer:
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right"]: margin.add_theme_constant_override("margin_" + side, side_margin)
	margin.add_theme_constant_override("margin_top", top_margin)
	margin.add_theme_constant_override("margin_bottom", top_margin)
	card.add_child(margin)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(column)
	# the button goes on top of the content so it gets every click on the card
	card.add_child(card.get_meta("button"))
	return column


func _keycap(key: String, size: int) -> Label:
	var cap := _label(key, BODY, size, VERMILION)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var box := StyleBoxFlat.new()
	box.bg_color = Color(VERMILION, 0.0)
	box.border_color = VERMILION
	box.set_border_width_all(2)
	box.content_margin_left = 9
	box.content_margin_right = 9
	box.content_margin_top = 1
	box.content_margin_bottom = 3
	cap.add_theme_stylebox_override("normal", box)
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return cap


func _hint_pair(key: String, text: String) -> Control:
	var pair := HBoxContainer.new()
	pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pair.add_theme_constant_override("separation", 7)
	pair.add_child(_keycap(key, 15))
	var words := _label(text, BODY, 16, INK_SOFT)
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	words.size_flags_vertical = Control.SIZE_FILL
	pair.add_child(words)
	return pair


func _label(text: String, font: Font, size: int, color: Color, wrap := false) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap: label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


func _open(index: int) -> void:
	get_tree().change_scene_to_file(DEMOS[index].scene)


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo): return
	var number: int = event.keycode - KEY_1
	if number >= 0 and number < DEMOS.size():
		_open(number)

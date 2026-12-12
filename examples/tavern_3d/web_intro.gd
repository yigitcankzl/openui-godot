class_name TavernIntro
extends CanvasLayer

## First-load controls card for the web build (and `-- hints` on desktop). Its dismiss click is also the
## user gesture browsers need before they allow pointer lock. H brings it back.

var _player: TavernPlayer
var _live: bool
var _card := PanelContainer.new()


## Chip text: names the answer source so players know what they are talking to.
static func mode_text(live: bool, model: String) -> String:
	if live: return "live answers" if (OS.has_feature("web") or model.is_empty() or model == "default") else "live · " + model
	return "replay mode"


static func wanted() -> bool:
	return OS.has_feature("web") or OS.get_cmdline_user_args().has("hints")


func _init(player: TavernPlayer = null, live := false) -> void:
	_player = player
	_live = live
	layer = 20
	name = "TavernIntro"


func _ready() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.03, 0.02, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	_card.custom_minimum_size = Vector2(560, 0)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color("2a2117", 0.96)
	box.border_color = Color("b88a45")
	box.set_border_width_all(2)
	box.set_corner_radius_all(10)
	box.set_content_margin_all(26)
	_card.add_theme_stylebox_override("panel", box)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	_card.add_child(column)
	column.add_child(_label("The Gilded Flagon", 34, Color("ffe0a0")))
	var mode := "Live answers: the NPCs write their UI with an LLM as you talk." if _live else "Replay mode: talk to Mara or Brom and pick a question. Each answer is a recorded model answer or a hand-authored program, and says which. Same renderer, no model calls."
	column.add_child(_label(mode, 16, Color("d9c7a0"), true))
	column.add_child(HSeparator.new())
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 6)
	for row: Array in [["W A S D", "walk"], ["Mouse", "look around"], ["E  or  click", "talk to the NPC in front of you"], ["Mouse click", "press buttons on the boards"], ["X", "toggle X-ray (the OpenUI source behind a board)"], ["Esc", "free the mouse"], ["H", "show this card again"]]:
		grid.add_child(_label(row[0], 18, Color("ffd36a")))
		grid.add_child(_label(row[1], 18, Color("f2e3c0")))
	column.add_child(grid)
	column.add_child(HSeparator.new())
	column.add_child(_label("Click anywhere to step in", 20, Color.WHITE))
	add_child(_card)
	_show_card()


func _label(text: String, size: int, color: Color, wrap := false) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = 500
	return label


func _show_card() -> void:
	visible = true
	_player.frozen = true
	_player.release_mouse()


func _hide_card() -> void:
	visible = false
	_player.frozen = false
	_player.capture_mouse()


func _input(event: InputEvent) -> void:
	if visible:
		var press: bool = (event is InputEventMouseButton and event.pressed) or (event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_E, KEY_SPACE])
		if press:
			_hide_card()
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_H and not _player.frozen:
		_show_card()
		get_viewport().set_input_as_handled()


## Test hook: when the page sets window.OPENUI_TEST, publish a little state for browser tests.
func _process(_delta: float) -> void:
	if not OS.has_feature("web") or Engine.get_frames_drawn() % 6 != 0: return
	var tavern := get_parent()
	JavaScriptBridge.eval("if (window.OPENUI_TEST) window.OPENUI_STATE = {hint: %s, talking: %s, intro: %s, busy: %s, answers: %d, program: %d};" % [str(tavern._hint.visible), str(tavern._talk_panel.visible), str(visible), str(tavern.board.busy or tavern.shop.busy), tavern.board.session.history.size() + tavern.shop.session.history.size(), tavern.board.session.current_program.length() + tavern.shop.session.current_program.length()], true)

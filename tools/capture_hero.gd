extends SceneTree

## The README hero (tools/record_hero_gif.sh): the adventure's real opening, exactly as a player
## sees it (replay, auto_begin): the newest LIVE recorded beat-1 answer (three ChoiceCards: Old
## Keep, River Road, Mire Cave) streams in the paper theme at its recorded chunk timings while
## the opening camera glides onto the card row; then the same Y input a player uses switches to
## sci-fi and to dungeon. The key cue and caption are drawn by this capture script, over the
## game, not by the game itself.
## Timeline (seconds of movie): 0-1.3 table and slip, 1.3-4.0 streaming, ~6.3 Y -> sci-fi
## (settled ~2.5 s), ~8.8 Y -> dungeon (settled ~2.8 s), end ~11.8; the GIF starts at START.

const EXPECTED_RECORDING := "_beat-1.ouirec"
const CUE_LEAD := 0.45
const PAPER_HOLD := 2.3
const THEME_HOLD := 2.5
const END_HOLD := 2.4

var scene: AdventureScene
var _cue: Control
var _key: PanelContainer
var _first_frame := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_first_frame = Engine.get_frames_drawn()
	scene = (load("res://examples/adventure/adventure.tscn") as PackedScene).instantiate() as AdventureScene
	scene.force_replay = true
	scene.start_theme = "paper"
	root.add_child(scene)
	# auto_begin already started beat 1 in _ready; its chunks follow game time from here on
	scene.gm.replay.game_clock = true
	var path := str(scene.gm.current_recording_metadata.get("path", ""))
	if not path.ends_with(EXPECTED_RECORDING):
		push_error("hero must open on a live recorded beat-1 answer, got: " + path)
		quit(1)
		return
	print("HERO_RECORDING ", path)
	_build_cue()
	while scene.gm.client.is_active(): await process_frame
	await create_timer(PAPER_HOLD - CUE_LEAD).timeout
	await _switch("scifi")
	await create_timer(THEME_HOLD - CUE_LEAD).timeout
	await _switch("dungeon")
	await create_timer(END_HOLD).timeout
	quit()


## Key cue: the keycap and caption fade in, the key presses down as Y is sent, the theme
## changes under it, then the cue fades while the new theme settles.
func _switch(expected_theme: String) -> void:
	var show := _cue.create_tween()
	show.tween_property(_cue, "modulate:a", 1.0, 0.18)
	await create_timer(CUE_LEAD).timeout
	var press := _key.create_tween()
	press.tween_property(_key, "scale", Vector2.ONE * 0.86, 0.07)
	press.tween_property(_key, "scale", Vector2.ONE, 0.16)
	var event := InputEventKey.new()
	event.keycode = KEY_Y
	event.pressed = true
	Input.parse_input_event(event)
	# record_hero_gif.sh cuts its per-theme palettes here
	print("HERO_MARK %s %.3f" % [expected_theme, (Engine.get_frames_drawn() - _first_frame) / 30.0])
	await process_frame
	if scene.view.current_theme().id != expected_theme:
		push_error("Y selected %s, expected %s" % [scene.view.current_theme().id, expected_theme])
		quit(1)
	var hide := _cue.create_tween()
	hide.tween_interval(maxf(scene.view.theme_transition_length(), 0.6) + 0.3)
	hide.tween_property(_cue, "modulate:a", 0.0, 0.3)


## A neutral dark pill top-centre (it has to read over cream paper, navy glass and a dark
## dungeon alike): a light keycap "Y" and "Same OpenUI Lang · new theme".
func _build_cue() -> void:
	var layer := CanvasLayer.new()
	layer.name = "HeroCaptureCue"
	layer.layer = 120
	root.add_child(layer)
	var holder := CenterContainer.new()
	holder.set_anchors_preset(Control.PRESET_TOP_WIDE)
	holder.offset_top = 72.0
	holder.offset_bottom = 162.0
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(holder)
	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.06, 0.06, 0.07, 0.86)
	box.set_corner_radius_all(16)
	box.content_margin_left = 16
	box.content_margin_right = 28
	box.content_margin_top = 12
	box.content_margin_bottom = 12
	box.shadow_color = Color(0, 0, 0, 0.4)
	box.shadow_size = 12
	pill.add_theme_stylebox_override("panel", box)
	holder.add_child(pill)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	pill.add_child(row)
	_key = PanelContainer.new()
	_key.custom_minimum_size = Vector2(66, 66)
	_key.pivot_offset = Vector2(33, 33)
	var cap := StyleBoxFlat.new()
	cap.bg_color = Color("f4f1ea")
	cap.set_corner_radius_all(10)
	cap.border_color = Color("b9b3a6")
	cap.border_width_bottom = 6
	_key.add_theme_stylebox_override("panel", cap)
	var letter := Label.new()
	letter.text = "Y"
	letter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	letter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	letter.add_theme_font_override("font", load("res://addons/openui/world3d/themes/paper/fonts/Karla.ttf") as Font)
	letter.add_theme_font_size_override("font_size", 40)
	letter.add_theme_color_override("font_color", Color("17171a"))
	_key.add_child(letter)
	row.add_child(_key)
	var caption := Label.new()
	caption.text = "Same OpenUI Lang · new theme"
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.add_theme_font_override("font", load("res://addons/openui/world3d/themes/paper/fonts/Karla.ttf") as Font)
	caption.add_theme_font_size_override("font_size", 38)
	caption.add_theme_color_override("font_color", Color.WHITE)
	row.add_child(caption)
	_cue = holder
	_cue.modulate.a = 0.0

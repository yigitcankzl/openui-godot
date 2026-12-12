extends SceneTree

## The README hero (tools/record_hero_gif.sh): the live take the demo opens on, replayed exactly as
## a player sees it. "Two skeleton knights guard a stone bridge by a campfire and a ruined tower"
## (a recorded qwen3-next-80b-instruct answer) streams into the dungeon at its recorded chunk
## timings, played FAST times faster (a "4×" tag says so); then the same Y input a player uses
## switches to the paper pop-up book and to sci-fi, and the settled sci-fi table holds. The tags
## and the key cue are drawn by this capture script, over the game, not by the game itself.
## Timeline (seconds of movie): 0-0.3 empty table, ~0.3-5.1 the answer streams (4×), a short
## settled hold, Y -> paper (~1.7 s), Y -> sci-fi, hold to the end (~9.8 s in all).

const PROMPT := "Two skeleton knights guard a stone bridge by a campfire and a ruined tower. Roll to strike."
const EXPECTED_RECORDING := "20261211T160850_free-skeleton-knights-guard-stone.ouirec"
const FAST := 4.0
const CUE_LEAD := 0.4
const DUNGEON_HOLD := 0.6
const PAPER_HOLD := 1.7
const END_HOLD := 2.3

var scene: AdventureScene
var _cue: Control
var _key: PanelContainer
var _speed: Control
var _first_frame := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_first_frame = Engine.get_frames_drawn()
	scene = (load("res://examples/adventure/adventure.tscn") as PackedScene).instantiate() as AdventureScene
	scene.force_replay = true
	scene.auto_begin = false
	scene.start_theme = "dungeon"
	root.add_child(scene)
	await process_frame
	# the chunks follow game time, so the whole answer plays FAST times faster, timings kept
	scene.gm.replay.game_clock = true
	_build_cue()
	_speed = _pill("%d×  replay of a live answer" % int(FAST), 26, 18)
	_speed.modulate.a = 1.0
	Engine.time_scale = FAST
	if not scene.gm.free_prompt(PROMPT):
		push_error("hero: the replay did not start")
		quit(1)
		return
	var path := str(scene.gm.current_recording_metadata.get("path", ""))
	if not path.ends_with(EXPECTED_RECORDING):
		push_error("hero must replay %s, got: %s" % [EXPECTED_RECORDING, path])
		quit(1)
		return
	print("HERO_RECORDING ", path)
	while scene.gm.client.is_active(): await process_frame
	Engine.time_scale = 1.0
	_speed.modulate.a = 0.0
	await create_timer(DUNGEON_HOLD).timeout
	await _switch("paper")
	await create_timer(PAPER_HOLD - CUE_LEAD).timeout
	await _switch("scifi")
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
	hide.tween_interval(maxf(scene.view.theme_transition_length(), 0.6) + 0.2)
	# gone in one frame: a fade leaves a faint trail once record_hero_gif.sh settles the frames
	hide.tween_callback(func() -> void: _cue.modulate.a = 0.0)


## A neutral dark pill top-centre (it has to read over a dark dungeon, cream paper and navy
## glass alike): a light keycap "Y" and "Same OpenUI Lang · new theme".
func _build_cue() -> void:
	var holder := _holder(72.0, 162.0)
	var pill := _panel(16, 28, 12)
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
	_key.add_child(_text("Y", 40, Color("17171a")))
	row.add_child(_key)
	row.add_child(_text("Same OpenUI Lang · new theme", 38, Color.WHITE))
	_cue = holder
	_cue.modulate.a = 0.0


## A small dark pill top-centre with one line of text (the fast-forward tag).
func _pill(text: String, size: int, margin: int) -> Control:
	var holder := _holder(84.0, 140.0)
	var pill := _panel(margin, margin, 8)
	pill.add_child(_text(text, size, Color.WHITE))
	holder.add_child(pill)
	return holder


func _holder(top: float, bottom: float) -> CenterContainer:
	var layer := CanvasLayer.new()
	layer.name = "HeroCaptureCue"
	layer.layer = 120
	root.add_child(layer)
	var holder := CenterContainer.new()
	holder.set_anchors_preset(Control.PRESET_TOP_WIDE)
	holder.offset_top = top
	holder.offset_bottom = bottom
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(holder)
	return holder


func _panel(left: int, right: int, vertical: int) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.06, 0.06, 0.07, 0.86)
	box.set_corner_radius_all(16)
	box.content_margin_left = left
	box.content_margin_right = right
	box.content_margin_top = vertical
	box.content_margin_bottom = vertical
	box.shadow_color = Color(0, 0, 0, 0.4)
	box.shadow_size = 12
	pill.add_theme_stylebox_override("panel", box)
	return pill


func _text(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", load("res://addons/openui_world/themes/paper/fonts/Karla.ttf") as Font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label

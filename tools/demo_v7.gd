extends "res://tools/demo_v6.gd"

## Demo video v7 (tools/record_demo_v7.sh), Movie Maker at 1280x720. Builds on demo_v4.gd's
## overlay, pointer, rolls, switch and paced live transport; v7 adds its own takes:
##
##   part=main7  the take, opening in dungeon (the adventure's default): T, the request typed and
##               sent, the stream, two rolls, the inspector (HP and model edits) and Bake in
##               dungeon, then Y -> paper -> sci-fi with the edited program. source=live asks the
##               model once (see demo_v4.gd); source=replay replays the newest recording of the
##               request and the chip says REPLAY.
##   part=hook   the opening seconds: the take's recording replayed to the finished scene, then held
##               in dungeon, paper and sci-fi under one title. Chip: REPLAY. record_demo_v7.sh cuts
##               the three holds (marks hook_<theme> .. hook_<theme>_end) into hard cuts.
##   part=xclip7 the X clip: the recording replayed in dungeon from 5 s before the stream ends,
##               Y -> paper, Y -> sci-fi, end card. Chip: REPLAY.
##
## Pacing: the holds this script adds (after the stream, between rolls, around the inspector) are
## shorter than in v4; the stream itself always plays at the speed it arrived.

const PROMPT_V7 := "Two skeleton knights guard a stone bridge by a campfire and a ruined tower. Roll to strike."
const HOOK_TITLE := "One model answer. Three game worlds."
const HOOK_HOLD := 1.3
const START_THEME := "dungeon"

const CAPTION_LOW_Y := 640.0

var hook_title: PanelContainer
var caption_low := false


func _initialize() -> void:
	super._initialize()
	prompt = PROMPT_V7
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("prompt="): prompt = arg.substr(7)


func _run() -> void:
	first_frame = Engine.get_frames_drawn()
	match part:
		"main7": await _main7()
		"hook": await _hook()
		"xclip7": await _xclip7()
		_:
			await super._run()
			return
	quit(0)


func _new_scene(replay: bool) -> AdventureScene:
	var next := (load("res://examples/adventure/adventure.tscn") as PackedScene).instantiate() as AdventureScene
	next.force_replay = replay
	next.auto_begin = false
	next.record_live = false
	next.start_theme = START_THEME
	root.add_child(next)
	await process_frame
	await process_frame
	next.view.interactor.set_physics_process(false)
	return next


## Captions sit top centre between the HUD title and the theme chip. In dungeon the camera
## slides right while the stream strip is up, which brings tall scenery's place names to the
## top of the frame, so while the answer streams the caption sits at the bottom centre instead
## (empty table until the Say arrives; it leaves as the Say's subtitle comes in). Later dungeon
## captions sit left of centre (the dungeon HUD title is narrow).
func _caption(text: String, center_x := 698.0, key := "") -> void:
	var dungeon := scene != null and scene.view.current_theme().id == "dungeon"
	if center_x == 698.0 and key.is_empty() and dungeon: center_x = 640.0 if caption_low else 600.0
	super._caption(text, center_x, key)
	if caption_low and key.is_empty(): caption.position.y = CAPTION_LOW_Y


# --- the take --------------------------------------------------------------------

func _main7() -> void:
	var live := source == "live"
	scene = await _new_scene(not live)
	if live and scene.gm.is_replay():
		push_error("source=live but no model is configured (.env)")
		quit(1)
		return
	model_name = scene.gm.session.model_name()
	if live:
		pacer = PacedTransport.new()
		scene.gm.client.set_transport(pacer)
		scene.gm.client.chunk.connect(func(text: String) -> void:
			live_chunks.append({"t_ms": pacer.arrival_ms, "text": text}))
		scene.gm.model_turn_finished.connect(func(_n: int, _program: String) -> void: _save_live_recording())
		scene.view.statement_completed.connect(_on_live_statement)
	else:
		scene.gm.replay.game_clock = true
		# the client's deadline is wall-clock; Movie Maker can run far slower than real time on a
		# busy machine, and a replay must never be cut short by it
		scene.gm.client.timeout_seconds = 600.0
	_build_overlay()
	scene.gm.client.chunk.connect(func(_text: String) -> void:
		if not first_chunk_marked:
			first_chunk_marked = true
			_mark("first_chunk"))
	_mark("start")
	await _wait(0.4)

	# 1. The request.
	await _key_cue("T", "Ask for a scene", 0.35)
	_press_key(KEY_T)
	await _wait(0.4)
	_hide_caption()
	var input: LineEdit = scene._prompt_input
	input.text = ""
	_mark("typing")
	for i in prompt.length():
		input.text = prompt.substr(0, i + 1)
		input.caret_column = input.text.length()
		await process_frame
	_mark("typed")
	await _wait(0.2)
	var ask_button: Button = scene._prompt_buttons[1]
	await _click_control(ask_button, 0.45)
	_mark("ask")
	caption_low = true
	_caption("Live model writes OpenUI Lang" if live else "Replay of a recorded live answer")
	var started := _clock()
	var parts_caption := false
	var said := false
	while scene.gm.client.is_active() and _clock() - started < 60.0:
		if not parts_caption and _parts_on_table() > 0:
			parts_caption = true
			_caption("Each statement becomes a Godot node")
		if not said and not _statements_of("Say").is_empty():
			said = true
			_hide_caption()
		await process_frame
	_mark("stream_done")
	_pin_stream(true)
	if live and not scene.gm.client.is_active() and live_saved.is_empty(): _save_live_recording()
	if not said: _hide_caption()
	caption_low = false
	await _wait(1.0)
	# the strip tucks away as in the game, so the camera frames every part (die included) again
	_pin_stream(false)

	# 2. Two rolls under the table rule.
	scene.view.action.disconnect(scene.gm._on_world_action)
	var enemies := _statements_of("Enemy")
	var die_id := _first_of("Dice")
	if enemies.is_empty() or die_id.is_empty():
		push_error("the answer has no Enemy/Dice to roll against: %s" % scene.view.program_text())
	else:
		_caption("Roll: the game's rules apply it")
		var target: String = enemies[0]
		for attempt in 3:
			var hp := int(scene.view.statement_node(target).get_meta("openui_props", {}).get("hp", 0))
			if hp <= 0: break
			var roll := await _roll(die_id)
			var damage := 4 + posmod(roll, 3)
			scene.view.edit_part(target, {"hp": maxi(0, hp - damage)})
			_mark("hit_%d" % attempt)
			await _wait(0.5 if hp - damage > 0 else 0.9)
		_hide_caption()

	# 3. The inspector on the surviving enemy, then Bake (in dungeon).
	var survivor: String = enemies[-1] if not enemies.is_empty() else ""
	var part_node := scene.view.statement_node(survivor)
	if part_node != null:
		await _point_at_world(part_node.global_position + Vector3(0, 0.25, 0))
		_pulse_pointer()
		scene.view.interactor.focus_part(part_node)
		scene._edit_overlay.open_focused()
		_pin_stream(false)
		_mark("inspector")
		await _wait(0.4)
		_caption("Edits write OpenUI Lang")
		var inspector = scene._edit_overlay.inspector
		var health: Control = inspector._field_widgets.get("hp")
		if health != null:
			var minus := health.get_child(0) as Button
			for i in 3:
				await _click_control(minus, 0.2 if i > 0 else 0.5)
				await _wait(0.15)
		await _wait(0.6)
		var current := str(scene.view.statement_node(survivor).get_meta("openui_props", {}).get("model", ""))
		var next_model := "skeleton_mage" if current != "skeleton_mage" else "skeleton_warrior"
		var thumb: Button = inspector._thumb_buttons.get(next_model)
		if thumb != null:
			await _click_control(thumb, 0.5)
		_mark("model_swapped")
		await _wait(0.8)
		_caption("Bake to a real .tscn")
		var bake := _find_button(inspector, "Bake .tscn")
		if bake != null:
			var scroll: ScrollContainer = inspector._scroll
			var bottom := int(scroll.get_v_scroll_bar().max_value)
			var glide := scroll.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
			glide.tween_property(scroll, "scroll_vertical", bottom, 0.4)
			await _wait(0.45)
			await _click_control(bake, 0.45)
			print("V4_BAKE_STATUS %s" % inspector._status.text)
		_mark("baked")
		await _wait(0.7)
		scene._edit_overlay.close_inspector()
		scene._edit_overlay._make_room(false)
		_hide_pointer()
		_hide_caption()

	# 4. Y: the edited program, unchanged, in paper and sci-fi.
	_pin_stream(true)
	await _wait(0.2)
	_mark("y_paper")
	await _switch("paper")
	await _wait(0.2)
	_mark("y_scifi")
	await _switch("scifi")
	await _wait(0.5)
	_hide_caption()
	_hide_pointer()
	_mark("end")
	await _wait(0.4)


# --- the hook ----------------------------------------------------------------------

func _hook() -> void:
	scene = await _new_scene(true)
	scene.gm.replay.game_clock = false
	_build_overlay()
	if not await _replay_to_end():
		quit(1)
		return
	_build_hook_title()
	for theme_id in ["dungeon", "paper", "scifi"]:
		if scene.view.current_theme().id != theme_id:
			_press_key(KEY_Y)
			await process_frame
			_pin_stream(true)
			await _wait(maxf(scene.view.theme_transition_length(), 0.6) + 0.8)
		_mark("hook_%s" % theme_id)
		await _wait(HOOK_HOLD)
		_mark("hook_%s_end" % theme_id)


func _replay_to_end() -> bool:
	var recording := _newest_recording_for(prompt)
	if recording.is_empty() or not scene.gm._load_replay(recording):
		push_error("no recording for " + prompt)
		return false
	scene.gm._start_turn(str(scene.gm.current_recording_metadata.get("prompt", prompt)))
	while scene.gm.client.is_active(): await process_frame
	_pin_stream(true)
	# let the fold-up animations settle
	await _wait(2.5)
	return true


func _build_hook_title() -> void:
	hook_title = PanelContainer.new()
	hook_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := _strip_style()
	box.set_border_width_all(3)
	box.shadow_offset = Vector2(7, 7)
	box.content_margin_left = 28
	box.content_margin_right = 30
	box.content_margin_top = 10
	box.content_margin_bottom = 12
	hook_title.add_theme_stylebox_override("panel", box)
	var label := Label.new()
	label.text = HOOK_TITLE
	label.add_theme_font_override("font", font_display)
	label.add_theme_font_size_override("font_size", 30)
	label.add_theme_color_override("font_color", paper.color("ink"))
	hook_title.add_child(label)
	layer.add_child(hook_title)
	hook_title.reset_size()
	var size := hook_title.get_combined_minimum_size()
	hook_title.size = size
	# bottom centre, over the Say's subtitle (hidden for the hook): the top band holds the HUD and
	# tall scenery's place names
	hook_title.position = Vector2(roundf(610.0 - size.x * 0.5), 626.0)
	(scene.get("_subtitle_box") as Control).visible = false


# --- the X clip --------------------------------------------------------------------

func _xclip7() -> void:
	scene = await _new_scene(true)
	scene.gm.replay.game_clock = true
	_build_overlay()
	var recording := _newest_recording_for(prompt)
	if recording.is_empty() or not scene.gm._load_replay(recording):
		push_error("no recording for the X clip")
		quit(1)
		return
	_mark("start")
	await _wait(0.2)
	scene.gm._start_turn(str(scene.gm.current_recording_metadata.get("prompt", prompt)))
	caption_low = true
	_caption("A recorded live answer streams in")
	while scene.gm.client.is_active():
		if caption_low and not _statements_of("Say").is_empty():
			_hide_caption()
			caption_low = false
		await process_frame
	_mark("stream_done")
	_pin_stream(true)
	caption_low = false
	var zero := _clock() - STREAM_SHOWN
	print("V4_MARK clip_start %.3f" % zero)
	await _wait(maxf(0.0, zero + CLIP_SCIFI - 0.45 - _clock()))
	_mark("y_paper")
	await _switch("paper")
	await _wait(maxf(0.0, zero + CLIP_DUNGEON - 0.45 - _clock()))
	_mark("y_scifi")
	await _switch("scifi")
	await _wait(maxf(0.0, zero + CLIP_END_CARD - _clock()))
	_hide_caption()
	_hide_scene_chrome()
	_mark("end_card")
	await _end_card(2.4)

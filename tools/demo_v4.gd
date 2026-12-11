extends SceneTree

## Demo video v4 (tools/record_demo_v4.sh), recorded with Godot Movie Maker at 1280x720.
##
##   part=main  one continuous take: a request typed into the T dialog, the model's OpenUI Lang
##              streaming into the paper book, two die rolls, Y -> sci-fi -> dungeon, the part
##              inspector (HP and model edits), and the inspector's Bake button.
##   part=end   the paper end card.
##   part=xclip the 12 s X clip: replay of the take's recording in paper, Y, Y, end card.
##
##   source=live    (part=main) asks the model configured in .env once. Frame-locked recording
##                  runs slower than the wall clock, so the live chunks are re-timed to the game
##                  clock at their real arrival times (PacedTransport); the screen shows the
##                  stream at the speed it really arrived. The raw arrival times are saved as a
##                  normal .ouirec in examples/adventure/recordings/live/.
##   source=replay  (default) replays the newest recording matching the request; the chip and
##                  captions then say REPLAY, never LIVE.
##
## Captions, key cues and the pointer are drawn by this script over the game, not by the game.
## The die result is resolved with the adventure's own table rule (AdventureState.attack's damage)
## and written back with edit_part, the same call the inspector uses. In the shipped game a roll
## asks the model for the next beat instead; the capture keeps the take to one model call.
## Prints "V4_MARK <name> <movie seconds>" lines that the shell script uses to cut.

const PROMPT := "Two skeleton knights hold a glass bridge. Roll to strike."
const PAPER_THEME := "res://addons/openui/world3d/themes/paper/theme.tres"
const MONO := "res://addons/openui/world3d/themes/scifi/fonts/JetBrainsMono.ttf"
const FPS := 30.0

var part := "main"
var source := "replay"
var prompt := PROMPT
var scene: AdventureScene
var paper: OpenUIWorldTheme
var font_body: Font
var font_bold: Font
var font_display: Font
var layer: CanvasLayer
var caption: PanelContainer
var caption_label: Label
var caption_key: PanelContainer
var caption_key_label: Label
var caption_tween: Tween
var pointer: Node2D
var first_frame := 0
var pacer: PacedTransport
var live_chunks: Array[Dictionary] = []
var live_saved := ""
var first_object_shown := false
var model_name := ""
var first_chunk_marked := false


## Wraps the HTTP transport: every event is held until the game clock reaches the wall-clock
## time it arrived at, so a frame-locked recording shows the stream at its real pace.
class PacedTransport extends OpenUILLMTransport:
	var inner := OpenUIHTTPTransport.new()
	var queue: Array = []
	var started_ms := 0
	var arrival_ms := 0
	var game_ms := 0.0
	var _frame := -1
	var _active := false

	func _init() -> void:
		inner.response.connect(func(code: int, headers: PackedStringArray) -> void: _hold("response", [code, headers]))
		inner.data.connect(func(bytes: PackedByteArray) -> void: _hold("data", [bytes]))
		inner.completed.connect(func() -> void: _hold("completed", []))
		inner.failed.connect(func(message: String) -> void: _hold("failed", [message]))

	func _hold(kind: String, args: Array) -> void:
		queue.append([Time.get_ticks_msec() - started_ms, kind, args])

	func start(url: String, headers: PackedStringArray, body: PackedByteArray) -> void:
		queue.clear()
		started_ms = Time.get_ticks_msec()
		game_ms = 0.0
		_frame = Engine.get_process_frames()
		_active = true
		inner.start(url, headers, body)

	func poll() -> void:
		if not _active: return
		if inner.is_active(): inner.poll()
		var frame := Engine.get_process_frames()
		if frame != _frame:
			game_ms += (frame - _frame) * 1000.0 / 30.0
			_frame = frame
		while not queue.is_empty() and float(queue[0][0]) <= game_ms:
			var event: Array = queue.pop_front()
			arrival_ms = int(event[0])
			match str(event[1]):
				"response": response.emit(event[2][0], event[2][1])
				"data": data.emit(event[2][0])
				"completed":
					_active = false
					completed.emit()
				"failed":
					_active = false
					failed.emit(event[2][0])

	func cancel() -> void:
		inner.cancel()
		queue.clear()
		_active = false

	func is_active() -> bool:
		return _active


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("part="): part = arg.substr(5)
		elif arg.begins_with("source="): source = arg.substr(7)
		elif arg.begins_with("prompt="): prompt = arg.substr(7)
	paper = load(PAPER_THEME) as OpenUIWorldTheme
	font_body = paper.ui_font
	font_bold = paper.bold_font()
	font_display = paper.display_font
	call_deferred("_run")


func _run() -> void:
	first_frame = Engine.get_frames_drawn()
	match part:
		"main": await _main()
		"end": await _end_only()
		"xclip": await _xclip()
		"caption": await _caption_png()
		_:
			push_error("unknown part " + part)
			quit(1)
			return
	quit(0)


# --- takes -------------------------------------------------------------------

func _main() -> void:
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
	_build_overlay()
	scene.gm.client.chunk.connect(func(_text: String) -> void:
		if not first_chunk_marked:
			first_chunk_marked = true
			_mark("first_chunk"))
	_mark("start")
	await _wait(0.6)

	# 1. The request: T opens the storyteller dialog, the request is typed and sent.
	await _key_cue("T", "Ask for a scene", 0.35)
	_press_key(KEY_T)
	await _wait(0.5)
	_hide_caption()
	var input: LineEdit = scene._prompt_input
	input.text = ""
	_mark("typing")
	for i in prompt.length():
		input.text = prompt.substr(0, i + 1)
		input.caret_column = input.text.length()
		await process_frame
	_mark("typed")
	await _wait(0.3)
	var ask_button: Button = scene._prompt_buttons[1]
	await _click_control(ask_button)
	_mark("ask")
	_caption("Live model writes OpenUI Lang" if live else "Replay of a recorded live answer")
	var started := _clock()
	var parts_caption := false
	while scene.gm.client.is_active() and _clock() - started < 40.0:
		if not parts_caption and _parts_on_table() > 0:
			parts_caption = true
			_caption("Each statement becomes a Godot node")
		await process_frame
	_mark("stream_done")
	_pin_stream(true)
	if live and not scene.gm.client.is_active() and live_saved.is_empty(): _save_live_recording()
	_caption("Each statement becomes a Godot node")
	# a fast answer still leaves the finished program on screen long enough to read
	await _wait(maxf(2.4, 14.5 - _clock()))
	_hide_caption()

	# 2. The die: two rolls under the table rule; the first enemy tears when its HP reaches 0.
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
			_pin_stream(true)
			await _wait(1.0 if hp - damage > 0 else 2.2)
		_hide_caption()
	await _wait(0.3)

	# 3. The switch: Y, same program, new theme (twice).
	_mark("y_scifi")
	await _switch("scifi")
	await _wait(0.9)
	_mark("y_dungeon")
	await _switch("dungeon")
	await _wait(1.2)
	_hide_caption()
	_mark("switch_done")

	# 4. The inspector on the surviving enemy: HP down three steps, then a new model.
	var survivor: String = enemies[-1] if not enemies.is_empty() else ""
	var part_node := scene.view.statement_node(survivor)
	if part_node != null:
		scene.cam_target += scene.camera.global_basis.x * 0.3
		await _wait(0.4)
		await _point_at_world(part_node.global_position + Vector3(0, 0.25, 0))
		_pulse_pointer()
		scene.view.interactor.focus_part(part_node)
		scene._edit_overlay.open_focused()
		_pin_stream(false)
		_mark("inspector")
		await _wait(0.9)
		_caption("Edits write OpenUI Lang")
		var inspector = scene._edit_overlay.inspector
		var health: Control = inspector._field_widgets.get("hp")
		if health != null:
			var minus := health.get_child(0) as Button
			for i in 3:
				await _click_control(minus, 0.25 if i > 0 else 0.6)
				await _wait(0.3)
		await _wait(1.2)
		var current := str(scene.view.statement_node(survivor).get_meta("openui_props", {}).get("model", ""))
		var next_model := "skeleton_mage" if current != "skeleton_mage" else "skeleton_warrior"
		var thumb: Button = inspector._thumb_buttons.get(next_model)
		if thumb != null:
			await _click_control(thumb, 0.7)
		_mark("model_swapped")
		await _wait(2.0)
		# 5. Bake: the inspector's own button writes res://baked/part_inspector_<theme>.tscn.
		_caption("Bake to a real .tscn")
		var bake := _find_button(inspector, "Bake .tscn")
		if bake != null:
			# the button row sits below the fold of the inspector's scroll box
			var scroll: ScrollContainer = inspector._scroll
			var bottom := int(scroll.get_v_scroll_bar().max_value)
			var glide := scroll.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
			glide.tween_property(scroll, "scroll_vertical", bottom, 0.5)
			await _wait(0.6)
			await _click_control(bake, 0.6)
			print("V4_BAKE_STATUS %s" % inspector._status.text)
		_mark("baked")
		await _wait(1.8)
	_hide_caption()
	_hide_pointer()
	_mark("end")
	await _wait(0.4)


func _end_only() -> void:
	scene = await _new_scene(true)
	_build_overlay()
	_hide_scene_chrome()
	_mark("start")
	await _end_card(10.5)


func _xclip() -> void:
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
	_caption("A recorded live answer streams in")
	while scene.gm.client.is_active(): await process_frame
	_mark("stream_done")
	_pin_stream(true)
	await _wait(0.3)
	# the clip opens 3 s before this mark; Y at 3 s and 7 s, end card at 10 s
	var zero := _clock() - 3.0
	_mark("y_scifi")
	await _switch("scifi")
	await _wait(maxf(0.0, zero + 7.0 - 0.45 - _clock()))
	_mark("y_dungeon")
	await _switch("dungeon")
	await _wait(maxf(0.0, zero + 10.0 - _clock()))
	_hide_caption()
	_hide_scene_chrome()
	_mark("end_card")
	await _end_card(2.2)


## part=caption text=... out=/abs/path.png: the caption strip alone on a transparent canvas,
## for footage this script cannot draw over (the editor capture).
func _caption_png() -> void:
	var text := "Bake to a real .tscn"
	var out := "/tmp/caption.png"
	var center_x := 640.0
	var top := 18.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("text="): text = arg.substr(5)
		elif arg.begins_with("out="): out = arg.substr(4)
		elif arg.begins_with("x="): center_x = float(arg.substr(2))
		elif arg.begins_with("y="): top = float(arg.substr(2))
	root.transparent_bg = true
	_build_overlay()
	_caption(text, center_x)
	caption.position.y = top
	caption_tween.kill()
	caption.modulate.a = 1.0
	await process_frame
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(out)
	print("V4_CAPTION %s" % out)


# --- the game ------------------------------------------------------------------

func _new_scene(replay: bool) -> AdventureScene:
	var next := (load("res://examples/adventure/adventure.tscn") as PackedScene).instantiate() as AdventureScene
	next.force_replay = replay
	next.auto_begin = false
	next.record_live = false
	next.start_theme = "paper"
	root.add_child(next)
	await process_frame
	await process_frame
	# the capture points at parts itself; the centre-ray focus would fight it
	next.view.interactor.set_physics_process(false)
	return next


func _parts_on_table() -> int:
	var count := 0
	for statement in OpenUIParser.parse(scene.view.program_text()).statements:
		var node := scene.view.statement_node(str(statement.id))
		if node != null and not ["Area", "CameraFocus", "Say", "Query", "Mutation", "Action"].has(str(node.get_meta("openui_type", ""))): count += 1
	return count


func _statements_of(type_name: String) -> Array[String]:
	var out: Array[String] = []
	for statement in OpenUIParser.parse(scene.view.program_text()).statements:
		var node := scene.view.statement_node(str(statement.id))
		if node != null and str(node.get_meta("openui_type", "")) == type_name: out.append(str(statement.id))
	return out


func _first_of(type_name: String) -> String:
	var all := _statements_of(type_name)
	return all[0] if not all.is_empty() else ""


func _roll(die_id: String) -> int:
	var die := scene.view.statement_node(die_id)
	await _point_at_world(die.global_position + Vector3(0, 0.12, 0))
	_pulse_pointer()
	var result := [0]
	var on_roll := func(event: Dictionary) -> void: result[0] = int(event.get("roll", 0))
	die.connect("activated", on_roll)
	die.call("_activate")
	var waited := 0.0
	while result[0] == 0 and waited < 6.0:
		await process_frame
		waited += 1.0 / FPS
	die.disconnect("activated", on_roll)
	print("V4_ROLL %d" % result[0])
	return maxi(1, result[0])


func _switch(theme_id: String) -> void:
	await _key_cue("Y", "Same OpenUI Lang · new theme", 0.45)
	var before := scene.view.program_text()
	_press_key(KEY_Y)
	await process_frame
	_pin_stream(true)
	if scene.view.current_theme().id != theme_id:
		push_error("Y selected %s, expected %s" % [scene.view.current_theme().id, theme_id])
	if scene.view.program_text() != before: push_error("the program changed with the theme")
	await _wait(maxf(scene.view.theme_transition_length(), 0.6) + 0.5)


## Keeps the stream strip (the program text) on screen through the theme switches; unpinned,
## it tucks away as the game does after an answer.
func _pin_stream(on: bool) -> void:
	var strip := scene.stream_view
	if strip == null: return
	strip.linger_seconds = 0.0 if on else 0.01
	# an edit sets the whole program at once, which tucks the strip away; bring it back
	if on and not strip._shown:
		strip._shown = true
		strip._finished_at = -1.0
		strip.queue_redraw()


func _press_key(keycode: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.pressed = pressed
		Input.parse_input_event(event)


func _on_live_statement(id: String) -> void:
	# The game's chip measures with the wall clock, which a frame-locked recording stretches;
	# the paced transport knows when the completing chunk really arrived.
	if first_object_shown: return
	var node := scene.view.statement_node(id)
	if node == null or ["Area", "CameraFocus", "Say", "Query", "Mutation", "Action"].has(str(node.get_meta("openui_type", ""))): return
	first_object_shown = true
	ModeChip.set_text(scene._mode_chip, "LIVE · %s · first object %.1f s" % [model_name, pacer.arrival_ms / 1000.0])


func _save_live_recording() -> void:
	if not live_saved.is_empty() or live_chunks.is_empty(): return
	var dir := "res://examples/adventure/recordings/live/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var date := Time.get_datetime_string_from_system(true)
	live_saved = dir + "%s_free-%s.ouirec" % [date.replace("-", "").replace(":", ""), scene.gm._slug(prompt)]
	var file := FileAccess.open(live_saved, FileAccess.WRITE)
	file.store_string(JSON.stringify({"model": model_name, "date": date, "prompt": prompt, "chunks": live_chunks}, "  "))
	file.close()
	print("V4_LIVE_RECORDING %s chunks=%d first_ms=%d last_ms=%d" % [live_saved, live_chunks.size(), live_chunks[0].t_ms, live_chunks[-1].t_ms])


func _newest_recording_for(text: String) -> String:
	var dir := "res://examples/adventure/recordings/live/"
	var slug := scene.gm._slug(text)
	var files: Array = Array(DirAccess.get_files_at(ProjectSettings.globalize_path(dir))).filter(func(f: String) -> bool: return f.ends_with("_free-%s.ouirec" % slug))
	files.sort()
	if not files.is_empty(): return dir + str(files[-1])
	return scene.gm._closest_recording(text)


func _hide_scene_chrome() -> void:
	for node in scene.find_children("*", "CanvasLayer", true, false):
		(node as CanvasLayer).visible = false


# --- overlay -------------------------------------------------------------------

func _build_overlay() -> void:
	layer = CanvasLayer.new()
	layer.name = "DemoV4Overlay"
	layer.layer = 120
	root.add_child(layer)
	caption = PanelContainer.new()
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.add_theme_stylebox_override("panel", _strip_style())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	caption.add_child(row)
	caption_key = PanelContainer.new()
	caption_key.custom_minimum_size = Vector2(40, 40)
	var cap := StyleBoxFlat.new()
	cap.bg_color = paper.color("ink")
	cap.set_corner_radius_all(6)
	cap.border_color = Color("000000")
	cap.border_width_bottom = 4
	caption_key.add_theme_stylebox_override("panel", cap)
	caption_key_label = Label.new()
	caption_key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption_key_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption_key_label.add_theme_font_override("font", font_bold)
	caption_key_label.add_theme_font_size_override("font_size", 24)
	caption_key_label.add_theme_color_override("font_color", paper.color("surface"))
	caption_key.add_child(caption_key_label)
	row.add_child(caption_key)
	caption_label = Label.new()
	caption_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption_label.add_theme_font_override("font", font_bold)
	caption_label.add_theme_font_size_override("font_size", 25)
	caption_label.add_theme_color_override("font_color", paper.color("ink"))
	row.add_child(caption_label)
	layer.add_child(caption)
	caption.modulate.a = 0.0
	pointer = _build_pointer()
	layer.add_child(pointer)
	pointer.position = Vector2(760, 520)
	pointer.modulate.a = 0.0


## A printed paper strip: cream stock, ink rule, a hard offset ink shadow (the paper theme's
## printed-card look), so it reads over cream paper, navy glass and a dark dungeon alike.
func _strip_style() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = paper.color("surface")
	box.border_color = paper.color("ink")
	box.set_border_width_all(2)
	box.shadow_color = Color(paper.color("ink"), 0.9)
	box.shadow_size = 1
	box.shadow_offset = Vector2(5, 5)
	box.content_margin_left = 18
	box.content_margin_right = 22
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	return box


## Captions sit top centre between the HUD title and the theme chip (x 400-995 at 1280x720).
func _caption(text: String, center_x := 698.0, key := "") -> void:
	caption_label.text = text
	caption_key.visible = not key.is_empty()
	caption_key_label.text = key
	caption.reset_size()
	var size := caption.get_combined_minimum_size()
	caption.size = size
	caption.position = Vector2(roundf(center_x - size.x * 0.5), 18.0)
	if caption_tween != null: caption_tween.kill()
	caption_tween = caption.create_tween()
	caption_tween.tween_property(caption, "modulate:a", 1.0, 0.2)


func _hide_caption() -> void:
	if caption_tween != null: caption_tween.kill()
	caption_tween = caption.create_tween()
	caption_tween.tween_property(caption, "modulate:a", 0.0, 0.25)


func _key_cue(key: String, text: String, lead: float) -> void:
	_caption(text, 698.0, key)
	await _wait(lead)
	caption_key.pivot_offset = caption_key.size * 0.5
	var press := caption_key.create_tween()
	press.tween_property(caption_key, "scale", Vector2.ONE * 0.84, 0.07)
	press.tween_property(caption_key, "scale", Vector2.ONE, 0.16)
	await _wait(0.08)


func _build_pointer() -> Node2D:
	var holder := Node2D.new()
	var arrow := PackedVector2Array([Vector2(0, 0), Vector2(0, 26), Vector2(7, 20), Vector2(12, 31), Vector2(17, 29), Vector2(12, 18), Vector2(20, 18)])
	var outline := Polygon2D.new()
	outline.polygon = arrow
	outline.color = Color.WHITE
	outline.scale = Vector2.ONE * 1.18
	outline.position = Vector2(-1.6, -2.2)
	holder.add_child(outline)
	var fill := Polygon2D.new()
	fill.polygon = arrow
	fill.color = Color("17171a")
	holder.add_child(fill)
	return holder


func _point_to(at: Vector2, seconds := 0.55) -> void:
	if pointer.modulate.a < 0.5:
		pointer.position = at + Vector2(90, 70)
		var show := pointer.create_tween()
		show.tween_property(pointer, "modulate:a", 1.0, 0.15)
	var move := pointer.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	move.tween_property(pointer, "position", at, seconds)
	await _wait(seconds + 0.05)


func _point_at_world(world: Vector3) -> void:
	await _point_to(scene.camera.unproject_position(world))


func _pulse_pointer() -> void:
	var ring := Line2D.new()
	ring.width = 3.0
	ring.default_color = paper.color("accent")
	for i in 33:
		ring.add_point(Vector2.from_angle(TAU * i / 32.0) * 10.0)
	ring.position = pointer.position
	layer.add_child(ring)
	var tween := ring.create_tween().set_parallel(true)
	tween.tween_property(ring, "scale", Vector2.ONE * 2.6, 0.35)
	tween.tween_property(ring, "modulate:a", 0.0, 0.35)
	tween.chain().tween_callback(ring.queue_free)
	var press := pointer.create_tween()
	press.tween_property(pointer, "scale", Vector2.ONE * 0.86, 0.06)
	press.tween_property(pointer, "scale", Vector2.ONE, 0.12)


func _hide_pointer() -> void:
	var tween := pointer.create_tween()
	tween.tween_property(pointer, "modulate:a", 0.0, 0.2)


## Moves the pointer onto a control and clicks it with real mouse events, so the button shows
## its hover and pressed looks and runs its own handler.
func _click_control(control: Control, travel := 0.55) -> void:
	var at := control.get_global_rect().get_center()
	await _point_to(at, travel)
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	Input.parse_input_event(motion)
	await process_frame
	_pulse_pointer()
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = at
		click.global_position = at
		Input.parse_input_event(click)
		await process_frame
		await process_frame


func _find_button(node: Node, text: String) -> Button:
	for button in node.find_children("*", "Button", true, false):
		if (button as Button).text == text: return button
	return null


## The paper end card: a printed sheet on the empty book.
func _end_card(hold: float) -> void:
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(paper.color("bg"), 0.0)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(shade)
	var holder := CenterContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(holder)
	var sheet := PanelContainer.new()
	var box := _strip_style()
	box.set_border_width_all(3)
	box.shadow_offset = Vector2(10, 10)
	box.content_margin_left = 64
	box.content_margin_right = 64
	box.content_margin_top = 40
	box.content_margin_bottom = 44
	sheet.add_theme_stylebox_override("panel", box)
	holder.add_child(sheet)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 14)
	sheet.add_child(column)
	column.add_child(_card_line("OpenUI for Godot", font_display, 76, paper.color("ink")))
	column.add_child(_card_line("Streamed OpenUI Lang becomes Godot nodes, in any theme", font_body, 22, paper.color("muted")))
	var rule := ColorRect.new()
	rule.custom_minimum_size = Vector2(0, 2)
	rule.color = paper.color("ink")
	column.add_child(rule)
	var code := PanelContainer.new()
	var code_box := StyleBoxFlat.new()
	code_box.bg_color = paper.color("ink")
	code_box.content_margin_left = 18
	code_box.content_margin_right = 18
	code_box.content_margin_top = 8
	code_box.content_margin_bottom = 10
	code.add_theme_stylebox_override("panel", code_box)
	var mono: Font = load(MONO) as Font if ResourceLoader.exists(MONO) else font_bold
	code.add_child(_card_line("git clone https://github.com/yigitcankzl/openui-godot", mono, 24, paper.color("surface")))
	column.add_child(code)
	column.add_child(_card_line("59/59 L1  ·  12/12 L2 conformance", font_bold, 28, paper.color("ink")))
	column.add_child(_card_line("@openuidev", font_bold, 30, paper.color("accent")))
	sheet.modulate.a = 0.0
	var tween := sheet.create_tween().set_parallel(true)
	tween.tween_property(sheet, "modulate:a", 1.0, 0.35)
	tween.tween_property(shade, "color:a", 0.5, 0.35)
	await _wait(hold)


func _card_line(text: String, font: Font, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


# --- time ----------------------------------------------------------------------

func _clock() -> float:
	return (Engine.get_frames_drawn() - first_frame) / FPS


func _mark(name: String) -> void:
	print("V4_MARK %s %.3f" % [name, _clock()])


func _wait(seconds: float) -> void:
	if seconds <= 0.0: return
	await create_timer(seconds).timeout

class_name AdventureScene
extends Node3D

const PreviewStage := preload("res://examples/parts_preview/preview_stage.gd")
const WorldEditOverlay := preload("res://examples/adventure/world_edit_overlay.gd")
const TABLE_HEIGHT := 0.62
const TABLE_Z := 0.5
const FONT := "res://assets/fonts/im_fell_english/IMFellEnglish-Regular.ttf"
const FONT_SC := "res://assets/fonts/im_fell_english_sc/IMFellEnglishSC-Regular.ttf"
## Hand-authored scenes whose program also writes an in-game Window of standard OpenUI
## components (B: Brom's shop, C: the character sheet and quest log). No model is called.
const WINDOW_PREVIEWS := {
	"shop": {"path": "res://examples/adventure/recordings/window-shop.oui", "message": "Show me Brom's wares."},
	"character": {"path": "res://examples/adventure/recordings/window-character.oui", "message": "Show me my character sheet and quest log."},
}
## The shop preview opens with this much in the purse when the tale has not paid out yet, so its
## Buy buttons have something to spend. The host owns gold; the program never sets it.
const PREVIEW_PURSE := 120
const VIGNETTE := """
shader_type canvas_item;
void fragment() {
	vec2 p = (UV - 0.5) * vec2(1.12, 1.0);
	float d = smoothstep(0.34, 0.95, length(p));
	COLOR = vec4(0.015, 0.012, 0.03, d * 0.7);
}
"""

## Camera poses the story can glance at. target/dist/pitch/yaw/fov feed PreviewStage.frame.
const POSES := {
	"seat": {"target": Vector3(0.0, 0.7, 0.35), "dist": 3.0, "pitch": 27.0, "yaw": 0.0, "fov": 44.0},
	"table": {"target": Vector3(0.1, 0.62, 0.5), "dist": 2.4, "pitch": 47.0, "yaw": 0.0, "fov": 42.0},
	"enemy_floor": {"target": Vector3(0.34, 0.82, 0.38), "dist": 1.55, "pitch": 19.0, "yaw": -12.0, "fov": 40.0},
	"loot_spot": {"target": Vector3(0.0, 0.7, 0.6), "dist": 1.2, "pitch": 32.0, "yaw": 0.0, "fov": 40.0},
	"counter": {"target": Vector3(0.0, 0.7, 0.58), "dist": 1.3, "pitch": 30.0, "yaw": 0.0, "fov": 40.0},
	"board": {"target": Vector3(0.0, 1.16, -2.3), "dist": 1.7, "pitch": 4.0, "yaw": 0.0, "fov": 40.0},
}

@export var force_replay := false
## World theme the table opens in; Y cycles through every installed theme.
@export var start_theme := "dungeon"
@export var auto_begin := true
@export var record_live := true

var state := AdventureState.new()
var view := OpenUIWorldView.new()
var gm := AdventureGM.new()
var camera: Camera3D
var hand: Marker3D
var cam_target := Vector3.ZERO
var cam_dist := 3.2
var cam_pitch := 24.0
var cam_yaw := 0.0
var cam_fov := 46.0
var _look_yaw := 0.0
var _look_pitch := 0.0
var _focus_tween: Tween
var _gold_label := Label.new()
var _hp_label := Label.new()
var _speaker_label := Label.new()
var _subtitle := Label.new()
var _subtitle_box := Control.new()
var _subtitle_text := ""
var _candle: OmniLight3D
var _candle_base := 1.6
var _time := 0.0
var _scan_clock := 0.0
var _shown_gold := 0
var _env: Environment
var _board_light: SpotLight3D
var _edit_overlay
var _mode_layer: CanvasLayer
var _mode_chip: PanelContainer
var _xray: OpenUIXRay
var _turn_started_ms := 0
var _first_object_shown := false
var _prompt_panel: Control
var _prompt_input: LineEdit
var _prompt_note: Label
var _stage_theme: OpenUIWorldTheme
var _focus_target := ""
var _focus_props: Dictionary = {}
var _stage := AdventureStage.new()
var _hud_title := Label.new()
var _crosshair := Label.new()
var _quill: Button
var _prompt_title: Label
var _prompt_kicker := Label.new()
var _prompt_buttons: Array[Button] = []
var _vignette_material: ShaderMaterial
var _speaker_name := ""
## The theme's own presentation of the incoming OpenUI Lang (OpenUIWorldTheme.make_stream_view).
var stream_view: OpenUIStreamView
var sounds := OpenUIWorldSounds.new()
var _stream_layer: CanvasLayer
## Pixels the camera has slid the table right to make room for the stream strip, and how far
## it pulled back when the scene was too wide for the space left.
var _room_px := 0.0
var _room_zoom := 1.0
## How far the camera slid (pixels) and pulled back to keep the program's scenery in frame
## (see _fit_scenery). Capped so the miniatures stay readable.
const FIT_MAX_ZOOM := 1.5
var _fit_px := 0.0
## Fastest the frame slides sideways to make room (pixels a second): slow enough to read as one
## calm drift while an answer streams in.
const CAMERA_DRIFT_PX := 220.0
var _fit_zoom := 1.0
## The first choice frames the choices, not the whole empty table (see _opening_pose), and a
## one-line hint says what to do. Both end with the first move.
var opening_active := false
var _hint_layer: CanvasLayer
var _hint: PanelContainer
var _hint_labels: Array[Label] = []
var _hint_keys: Array[PanelContainer] = []
var _waiting: PanelContainer
var _waiting_label: Label
## Replay mode (no model configured): T lists the recorded requests instead of a text field,
## R replays what played last (the opening first), N plays the next recorded request.
var replay_mode := false
var scene_choices: ReplayChoices
var replay_scenes: Array[Dictionary] = []
var mode_note: Label
var _replay_buttons: Array[Button] = []
## -1: the opening (beat 1); otherwise an index into replay_scenes.
var _last_played := -1


func _ready() -> void:
	add_to_group("openui_camera")
	var stage := PreviewStage.build(self, {"dof": false, "shelves": false, "clutter": false, "table": false,
			"wall_tint": Color("585c6c"), "floor_tint": Color("3b3633")})
	camera = stage.camera as Camera3D
	# The active world theme owns environment and key/fill light; the stage keeps only practicals.
	for child in get_children():
		if child is WorldEnvironment:
			remove_child(child)
			child.queue_free()
	(stage.key as DirectionalLight3D).queue_free()
	(stage.kicker as OmniLight3D).queue_free()
	_style_lighting(stage)
	_build_table()
	_apply_pose(POSES.seat)
	_build_board()
	_build_hud()
	_build_subtitle()
	var opening := "res://addons/openui_world/themes/%s/theme.tres" % start_theme
	if ResourceLoader.exists(opening): view.theme = load(opening) as OpenUIWorldTheme
	add_child(view)
	view.interaction_enabled = true
	view.register_anchor("table", _anchor("TableAnchor", Vector3(-0.52, TABLE_HEIGHT + 0.02, 0.42), 1.36))
	# Cards stand beside the map, not in front of it, so they never hide its labels.
	view.register_anchor("card_row", _anchor("CardRowAnchor", Vector3(1.08, TABLE_HEIGHT + 0.02, 0.6), 0.58))
	view.register_anchor("dice_tray", _anchor("DiceTrayAnchor", Vector3(0.92, TABLE_HEIGHT + 0.02, 0.72)))
	# One scale for the whole world: every part is a miniature standing on the table.
	view.register_anchor("enemy_floor", _anchor("EnemyFloorAnchor", Vector3(0.2, TABLE_HEIGHT + 0.02, 0.3), 0.34))
	view.register_anchor("board", _anchor("BoardAnchor", Vector3(0, 1.30, -2.28)))
	view.register_anchor("loot_spot", _anchor("LootAnchor", Vector3(0.0, TABLE_HEIGHT + 0.02, 0.62), 0.62, "tabletop"))
	view.register_anchor("counter", _anchor("CounterAnchor", Vector3(0.0, TABLE_HEIGHT + 0.02, 0.56), 0.56, "tabletop"))
	view.register_anchor("purse", _anchor("PurseAnchor", Vector3(1.05, TABLE_HEIGHT + 0.03, 0.9), 0.9))
	# Scenery (Prop parts) stands behind and around the action on the table, at miniature scale.
	var scenery := _anchor("SceneryAnchor", Vector3(0.0, TABLE_HEIGHT + 0.02, 0.5), 0.27)
	scenery.set_meta("openui_scenery_extent", Vector2(5.4, 2.3))  # the table top, in prop units
	view.register_anchor("scenery", scenery)
	view.register_anchor("storyteller", _anchor("StorytellerAnchor", Vector3(0, -0.48, -2.18)))
	hand = _anchor("HudHand", Vector3.ZERO)
	view.register_anchor("hand", hand)
	add_child(gm)
	gm.setup(view, state, force_replay, record_live)
	var live := gm.replay == null
	replay_mode = not live
	_mode_chip = ModeChip.build(_mode_layer, "LIVE · " + gm.session.model_name() if live else "REPLAY MODE")
	if replay_mode: _build_mode_note()
	gm.model_turn_started.connect(_on_model_turn_started)
	gm.recording_loaded.connect(_on_recording_loaded)
	gm.failed.connect(_show_prompt_note)
	view.statement_completed.connect(_on_statement_completed)
	_build_free_prompt()
	_xray = OpenUIXRay.new()
	_xray.header_font = load(FONT_SC) as Font
	_xray.mode_label = "Stream"
	_xray.attach(view, self)
	_xray.set_active(OS.get_cmdline_user_args().has("showcase"))
	_stream_layer = CanvasLayer.new()
	_stream_layer.name = "StreamLayer"
	_stream_layer.layer = 19
	add_child(_stream_layer)
	add_child(sounds)
	sounds.attach(view)
	state.changed.connect(_refresh_hud)
	_refresh_hud()
	_build_opening_hint()
	if auto_begin:
		opening_active = true
		gm.client.chunk.connect(_on_first_chunk)
		gm.begin()
	_edit_overlay = WorldEditOverlay.new()
	add_child(_edit_overlay)
	_edit_overlay.setup(self)
	view.theme_changed.connect(_apply_world_theme)
	_apply_world_theme(view.current_theme())
	_hint_layer.visible = opening_active
	# glide toward where the choices will stand while the storyteller is still writing
	if opening_active: focus_on("card_row", {"glide": 2.6})


func _process(delta: float) -> void:
	_time += delta
	_scan_clock += delta
	if _scan_clock > 0.2:
		_scan_clock = 0.0
		_scan_subtitle()
		# a docked Window covers the right of the lower third: centre the line in what is left
		var viewport := get_viewport().get_visible_rect().size
		var covered := viewport.x - _window_edge(viewport)
		_subtitle.offset_right = -150.0 if covered <= 0.0 else -(covered + 24.0)
		_subtitle.offset_left = 150.0 if covered <= 0.0 else 40.0
		_speaker_label.offset_right = _subtitle.offset_right
		_speaker_label.offset_left = _subtitle.offset_left
	if camera == null: return
	var room_pose := {"target": cam_target, "dist": cam_dist * _room_zoom * _fit_zoom, "pitch": cam_pitch, "yaw": cam_yaw, "fov": cam_fov}
	PreviewStage.frame(camera, room_pose.target, room_pose.dist, cam_pitch + _look_pitch, cam_yaw + _look_yaw, cam_fov)
	_make_room(delta)
	if opening_active: _place_hint()
	if hand != null: hand.global_position = camera.project_position(Vector2(120.0, 96.0), 1.1)
	if _candle != null:
		_candle.light_energy = _candle_base * (1.0 + 0.1 * sin(_time * 9.0) + 0.06 * sin(_time * 23.0 + 1.3))


func _unhandled_input(event: InputEvent) -> void:
	if replay_mode and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE and _prompt_panel.visible:
		_prompt_panel.hide()
		get_viewport().set_input_as_handled()
	elif replay_mode and scene_choices.handle_key(event):
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_T:
		_open_free_prompt()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_B, KEY_C]:
		open_window_preview("shop" if event.keycode == KEY_B else "character")
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		# with a Window open the pointer stays free for its buttons
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not window_shown(): Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# Seated look: a few degrees of agency around whatever the story is framing.
		_look_yaw = clampf(_look_yaw - event.relative.x * 0.1, -22.0, 22.0)
		_look_pitch = clampf(_look_pitch - event.relative.y * 0.1, -12.0, 14.0)


func _on_model_turn_started(number: int, _message: String) -> void:
	if number > 1: _end_opening()
	_turn_started_ms = Time.get_ticks_msec()
	_first_object_shown = false
	if gm.replay == null: ModeChip.set_text(_mode_chip, "LIVE · %s · waiting for first object" % gm.session.model_name())


## Streams one of the hand-authored window scenes (WINDOW_PREVIEWS) through the normal session
## and world view. The mode chip says PREVIEW.
func open_window_preview(which: String) -> bool:
	var entry: Dictionary = WINDOW_PREVIEWS.get(which, {})
	if entry.is_empty(): return false
	if which == "shop" and state.gold < PREVIEW_PURSE / 2:
		state.gold = PREVIEW_PURSE
		state.changed.emit()
	return gm.play_program(str(entry.path), str(entry.message))


## True while a Window part is on screen.
func window_shown() -> bool:
	return window_rect().size.x > 0.0


## Screen rect of the Window on screen (empty when there is none).
func window_rect() -> Rect2:
	for key in view._nodes:
		var part: Variant = view._nodes[key]
		if is_instance_valid(part) and (part as Node3D).has_method("screen_rect"):
			var rect: Rect2 = (part as Node3D).call("screen_rect")
			if rect.size.x > 0.0: return rect
	return Rect2()


func _on_recording_loaded(metadata: Dictionary) -> void:
	# Bundled .oui beats were written by hand; only timed .ouirec files are model output.
	if str(metadata.get("path", "")).ends_with(".ouirec"): set_program_source("replay", metadata)
	else: set_program_source("preview")


## Says honestly where the program on the table came from, in the bottom-right chip:
## "live" (a model is streaming it now), "replay" (a recorded model answer: needs model and date
## in metadata) or "preview" (a hand-authored program, never model output).
func set_program_source(kind: String, metadata: Dictionary = {}) -> void:
	ModeChip.set_text(_mode_chip, program_source_text(kind, metadata))


static func program_source_text(kind: String, metadata: Dictionary = {}) -> String:
	var model := str(metadata.get("model", "unknown model"))
	match kind:
		"live": return "LIVE · " + model
		"replay":
			var date := str(metadata.get("date", "unknown date"))
			if date.length() > 10: date = date.substr(0, 10)
			return "REPLAY · %s · %s" % [model, date]
	return "PREVIEW · hand-authored program"


func _on_statement_completed(id: String) -> void:
	# a map in the opening program widens the opening frame to hold it beside the cards
	var landed := view.statement_node(id)
	if landed != null and str(landed.get_meta("openui_type", "")) == "Window" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if opening_active and landed != null and str(landed.get_meta("openui_type", "")) == "MapTable":
		focus_on(_focus_target if not _focus_target.is_empty() else "card_row", {"glide": 0.9})
	if gm.replay != null or _first_object_shown or _turn_started_ms <= 0: return
	var part := view.statement_node(id)
	if part == null or ["Area", "CameraFocus", "Say"].has(str(part.get_meta("openui_type", ""))): return
	_first_object_shown = true
	var seconds := (Time.get_ticks_msec() - _turn_started_ms) / 1000.0
	ModeChip.set_text(_mode_chip, "LIVE · %s · first object %.1f s" % [gm.session.model_name(), seconds])


func _build_free_prompt() -> void:
	var layer := CanvasLayer.new()
	layer.name = "FreePromptLayer"
	layer.layer = 30
	add_child(layer)
	var quill := Button.new()
	_quill = quill
	quill.name = "QuillButton"
	quill.text = "T   Recorded requests" if replay_mode else "T   Ask the storyteller"
	quill.position = Vector2(28, 660)
	quill.add_theme_font_override("font", load(FONT_SC) as Font)
	quill.add_theme_font_size_override("font_size", 15)
	quill.pressed.connect(func() -> void: sounds.play("click"); _open_free_prompt())
	layer.add_child(quill)
	var panel := PanelContainer.new()
	panel.name = "FreePromptPanel"
	panel.visible = false
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.position = Vector2(-350, -105)
	panel.custom_minimum_size = Vector2(700, 210)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("17120def")
	style.border_color = Color("c69751")
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)
	_prompt_panel = panel
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)
	var title := Label.new()
	_prompt_title = title
	title.text = "Write a new thread into the tale"
	title.add_theme_font_override("font", load(FONT_SC) as Font)
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color("e7bd72"))
	# a small accent line over the title; the stage restylers leave it to the theme colours below
	_prompt_kicker.text = "THE STORYTELLER IS LISTENING"
	_prompt_kicker.set_meta("openui_theme_skip", true)
	column.add_child(_prompt_kicker)
	column.add_child(title)
	_prompt_input = LineEdit.new()
	_prompt_input.name = "FreePromptInput"
	_prompt_input.placeholder_text = "a merchant on the bridge sells poisoned wine"
	_prompt_input.add_theme_font_override("font", load(FONT) as Font)
	_prompt_input.add_theme_font_size_override("font_size", 21)
	_prompt_input.text_submitted.connect(func(_text: String) -> void: _submit_free_prompt())
	# Esc closes the prompt (the field would otherwise keep the key and the panel stays up)
	_prompt_input.set_meta("openui_esc_closes", true)
	_prompt_input.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_ESCAPE:
			_prompt_panel.hide()
			_prompt_input.accept_event())
	column.add_child(_prompt_input)
	_prompt_note = Label.new()
	_prompt_note.add_theme_font_override("font", load(FONT) as Font)
	_prompt_note.add_theme_font_size_override("font_size", 17)
	_prompt_note.add_theme_color_override("font_color", Color("d8c39e"))
	column.add_child(_prompt_note)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(buttons)
	var cancel := Button.new()
	cancel.text = "Close"
	cancel.pressed.connect(func() -> void: sounds.play("click"); _prompt_panel.hide())
	buttons.add_child(cancel)
	_prompt_buttons.append(cancel)
	var ask := Button.new()
	ask.text = "Ask storyteller"
	ask.pressed.connect(func() -> void: sounds.play("click"); _submit_free_prompt())
	buttons.add_child(ask)
	_prompt_buttons.append(ask)
	if replay_mode: _build_replay_mode(layer, column, buttons)


## Replay mode: the dialog lists the recorded requests (exact prompt, model, date) in place of
## the text field, and two quiet buttons beside the quill replay the last answer or play the next.
func _build_replay_mode(layer: CanvasLayer, column: VBoxContainer, buttons: HBoxContainer) -> void:
	replay_scenes = DemoMode.adventure_scenes()
	_prompt_kicker.text = "REPLAY MODE · RECORDED LIVE ANSWERS"
	_prompt_title.text = "Pick a recorded request"
	_prompt_input.visible = false
	_prompt_buttons[1].visible = false
	_prompt_panel.custom_minimum_size = Vector2(960, 0)
	_prompt_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_prompt_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	scene_choices = ReplayChoices.new()
	scene_choices.columns = 2
	# styled here from the world theme (hover and the playing card included), not by the stage dressing
	scene_choices.set_meta("openui_theme_skip", true)
	scene_choices.set_entries(replay_scenes)
	column.add_child(scene_choices)
	column.move_child(scene_choices, _prompt_input.get_index())
	_prompt_note.text = DemoMode.NOTE
	_prompt_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Close sits on the controls row, after Replay, Next and Speed
	buttons.get_parent().remove_child(buttons)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scene_choices.controls.add_child(spacer)
	scene_choices.controls.add_child(buttons)
	scene_choices.chosen.connect(func(index: int) -> void: sounds.play("click"); play_scene(index))
	scene_choices.replay_requested.connect(replay_last)
	scene_choices.next_requested.connect(func() -> void: play_scene((_last_played + 1) % maxi(replay_scenes.size(), 1)))
	scene_choices.speed_changed.connect(func(speed: float) -> void: DemoMode.apply_speed(gm.replay, speed, 18))
	for pair in [["R   Replay", replay_last], ["N   Next", func() -> void: scene_choices.next_requested.emit()]]:
		var button := Button.new()
		button.name = "ReplayHud" + str(pair[0]).get_slice(" ", 3)
		button.text = pair[0]
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_font_override("font", load(FONT_SC) as Font)
		button.add_theme_font_size_override("font_size", 15)
		button.pressed.connect(func() -> void: sounds.play("click"); (pair[1] as Callable).call())
		layer.add_child(button)
		_replay_buttons.append(button)
		button.resized.connect(_place_replay_buttons)
	_quill.resized.connect(_place_replay_buttons)
	_place_replay_buttons.call_deferred()


## R and N sit in a row after the quill, whatever width the theme's button style gives each.
func _place_replay_buttons() -> void:
	var x := _quill.position.x + _quill.size.x + 10.0
	for button in _replay_buttons:
		button.position = Vector2(x, _quill.position.y)
		x += button.size.x + 10.0


## Replay mode: streams recorded request `index` (replay_scenes) as a new scene, through the
## same session, stream parser and table as a live answer.
func play_scene(index: int) -> bool:
	if not replay_mode or index < 0 or index >= replay_scenes.size(): return false
	_prompt_panel.hide()
	_last_played = index
	scene_choices.set_current(index)
	DemoMode.restart(gm.session, gm.client, view)
	return gm.play_recording(str(replay_scenes[index].path))


## R: plays the last answer again (the opening until a request is picked).
func replay_last() -> bool:
	if not replay_mode: return false
	if _last_played >= 0: return play_scene(_last_played)
	_prompt_panel.hide()
	DemoMode.restart(gm.session, gm.client, view)
	return gm.begin()


func _build_mode_note() -> void:
	mode_note = Label.new()
	mode_note.name = "ReplayModeNote"
	mode_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# top right, under the theme picker: the lower third belongs to the storyteller's line
	mode_note.text = DemoMode.NOTE.replace(" Add a key", "\nAdd a key")
	mode_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	mode_note.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	mode_note.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	mode_note.offset_left = -22.0
	mode_note.offset_right = -22.0
	mode_note.offset_top = 78.0
	mode_note.offset_bottom = 78.0
	mode_note.add_theme_font_size_override("font_size", 12)
	_mode_layer.add_child(mode_note)


func _open_free_prompt() -> void:
	_prompt_panel.show()
	if replay_mode: return
	_prompt_note.text = "LIVE MODEL"
	_prompt_input.grab_focus()


func _submit_free_prompt() -> void:
	var text := _prompt_input.text.strip_edges()
	if text.is_empty(): return
	if gm.free_prompt(text):
		_prompt_note.text = "The storyteller is answering…"
		_prompt_panel.hide()


func _show_prompt_note(message: String) -> void:
	if _prompt_panel == null: return
	_prompt_panel.show()
	_prompt_note.text = message


## Called by the CameraFocus world part. Glances toward a named pose or an anchor.
func focus_on(target: String, props: Dictionary = {}) -> void:
	_focus_target = target
	_focus_props = props.duplicate()
	_focus_props.erase("glide")
	var pose: Dictionary
	var themed: Variant = view.theme.call("camera_pose", target) if view.theme != null and view.theme.has_method("camera_pose") else null
	if themed is Dictionary:
		pose = themed
	elif POSES.has(target):
		pose = (POSES[target] as Dictionary).duplicate()
	else:
		var anchor := view._anchors.get(target.to_lower()) as Node3D
		if anchor == null: return
		pose = (POSES.seat as Dictionary).duplicate()
		pose.target = anchor.global_position
		pose.dist = 2.2
	if not themed is Dictionary: pose.dist = float(pose.dist) * clampf(float(props.get("zoom", 1.0)), 0.5, 2.0)
	if opening_active and target in ["card_row", "table"]: pose = _opening_pose(pose)
	if _focus_tween != null and _focus_tween.is_valid(): _focus_tween.kill()
	if _board_light != null:
		create_tween().tween_property(_board_light, "light_energy", 3.2 if target == "board" else 0.0, 1.0)
	_focus_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	for key in ["target", "dist", "pitch", "yaw", "fov"]:
		_focus_tween.tween_property(self, "cam_" + key, pose[key], float(props.get("glide", 1.25)))


func _apply_pose(pose: Dictionary, with_look := false) -> void:
	cam_target = pose.target
	cam_dist = pose.dist
	cam_pitch = pose.pitch
	cam_yaw = pose.yaw
	cam_fov = pose.fov
	if camera == null: return
	var look_pitch := _look_pitch if with_look else 0.0
	var look_yaw := _look_yaw if with_look else 0.0
	PreviewStage.frame(camera, cam_target, cam_dist, cam_pitch + look_pitch, cam_yaw + look_yaw, cam_fov)


## Static scenery (floor, table, board, lights) the baker copies next to the baked parts.
func bake_context() -> Array:
	var out: Array = []
	for child in get_children():
		if child == view or child == gm or child == _edit_overlay or child is Marker3D or child is Camera3D: continue
		if child is MeshInstance3D or child is Light3D or child.get_class() == "Node3D": out.append(child)
	return out


func _anchor(name: String, position: Vector3, anchor_scale := 1.0, item_display := "") -> Marker3D:
	var marker := Marker3D.new()
	if not item_display.is_empty(): marker.set_meta("openui_item_display", item_display)
	marker.name = name
	marker.position = position
	marker.scale = Vector3.ONE * anchor_scale
	add_child(marker)
	return marker


func _style_lighting(stage: Dictionary) -> void:
	(stage.torch_light as OmniLight3D).light_energy = 0.45
	(stage.torch_light as OmniLight3D).light_color = Color("ff8a3a")
	# A hanging lantern pool of warm light on the table is what makes generated objects pop.
	var pool := SpotLight3D.new()
	pool.position = Vector3(0.1, 2.7, 0.62)
	pool.rotation_degrees = Vector3(-90, 0, 0)
	pool.light_color = Color("ffc58a")
	pool.light_energy = 3.6
	pool.spot_range = 4.2
	pool.spot_angle = 40.0
	pool.spot_angle_attenuation = 1.6
	pool.shadow_enabled = true
	pool.shadow_blur = 1.2
	add_child(pool)
	_stage.practicals.append(pool)
	# Cold rim on the floor behind the table so pale skeletons separate from the wall.
	var rim := SpotLight3D.new()
	rim.position = Vector3(0.1, 2.6, -0.4)
	rim.rotation_degrees = Vector3(-72, 0, 0)
	rim.light_color = Color("a9c4ff")
	rim.name = "RimLight"
	rim.light_energy = 2.2
	rim.spot_range = 5.0
	rim.spot_angle = 30.0
	rim.spot_angle_attenuation = 0.6
	rim.shadow_enabled = true
	add_child(rim)
	# Only switched on while the camera reads the quest board.
	_board_light = SpotLight3D.new()
	_board_light.position = Vector3(0.0, 2.0, -0.7)
	_board_light.rotation_degrees = Vector3(-20, 0, 0)
	_board_light.light_color = Color("ffcf9a")
	_board_light.light_energy = 0.0
	_board_light.spot_range = 3.6
	_board_light.spot_angle = 24.0
	_board_light.spot_angle_attenuation = 0.7
	add_child(_board_light)
	_candle = stage.candle as OmniLight3D
	_candle.position = Vector3(1.2, TABLE_HEIGHT + 0.32, 0.0)
	_candle.light_energy = 1.5
	_candle_base = 1.5


func _build_table() -> void:
	_stage.build(self, TABLE_HEIGHT, TABLE_Z)
	PreviewStage.model(self, PreviewStage.DUNGEON + "candle_lit.gltf.glb", Vector3(1.38, TABLE_HEIGHT + 0.02, 0.0), 0.0, 0.2)
	PreviewStage.model(self, PreviewStage.ITEMS + "mug_full.gltf", Vector3(-1.4, TABLE_HEIGHT + 0.1, 0.02), 0.5, 0.2)


func _build_board() -> void:
	var wood := PreviewStage.pbr("oak_wood_planks", "oak_wood_planks", Vector3(1.55, 1.55, 1.55), Color("786a5f"), 0.85)
	var frame := PreviewStage.pbr("oak_wood_planks", "oak_wood_planks", Vector3(1.2, 1.2, 1.2), Color("3a2d25"), 0.8)
	PreviewStage.box(self, Vector3(0, 1.30, -2.40), Vector3(1.9, 1.62, 0.06), wood)
	PreviewStage.box(self, Vector3(0, 2.13, -2.35), Vector3(2.03, 0.1, 0.09), frame)
	PreviewStage.box(self, Vector3(0, 0.47, -2.35), Vector3(2.03, 0.1, 0.09), frame)
	PreviewStage.box(self, Vector3(-1.0, 1.30, -2.35), Vector3(0.1, 1.75, 0.09), frame)
	PreviewStage.box(self, Vector3(1.0, 1.30, -2.35), Vector3(0.1, 1.75, 0.09), frame)
	var seam := StandardMaterial3D.new()
	seam.albedo_color = Color("2a1a10")
	for x in [-0.62, -0.2, 0.2, 0.62]: PreviewStage.box(self, Vector3(x, 1.30, -2.305), Vector3(0.008, 1.56, 0.004), seam)
	# Two old scraps make the quest board feel lived-in without competing with the hero note.
	_scrap(Vector3(-0.67, 1.7, -2.30), 0.16, Vector2(0.3, 0.35))
	_scrap(Vector3(0.7, 0.86, -2.30), -0.12, Vector2(0.28, 0.26))


func _scrap(pos: Vector3, tilt: float, size: Vector2) -> void:
	var mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.orientation = PlaneMesh.FACE_Z
	plane.size = size
	mesh.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("a8926c")
	mat.roughness = 0.95
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material_override = mat
	mesh.position = pos
	mesh.rotation.z = tilt
	add_child(mesh)
	var nail := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.018
	sphere.height = 0.022
	nail.mesh = sphere
	var nail_mat := StandardMaterial3D.new()
	nail_mat.albedo_color = Color("3d3a38")
	nail_mat.metallic = 0.8
	nail.material_override = nail_mat
	nail.position = pos + Vector3(0, size.y * 0.42, 0.015)
	add_child(nail)


func _build_hud() -> void:
	var vignette_layer := CanvasLayer.new()
	vignette_layer.name = "Vignette"
	vignette_layer.layer = 2
	add_child(vignette_layer)
	var vignette := ColorRect.new()
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vignette_shader := Shader.new()
	vignette_shader.code = VIGNETTE
	var vignette_material := ShaderMaterial.new()
	vignette_material.shader = vignette_shader
	vignette.material = vignette_material
	vignette_layer.add_child(vignette)
	var layer := CanvasLayer.new()
	layer.name = "MinimalHUD"
	layer.layer = 4
	add_child(layer)
	var title := _hud_title
	title.text = "The Storyteller's Table"
	title.position = Vector2(30, 22)
	title.add_theme_font_override("font", load(FONT_SC) as Font)
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color("e7bd72"))
	title.add_theme_color_override("font_shadow_color", Color(0.03, 0.015, 0.01, 0.9))
	title.add_theme_constant_override("shadow_offset_x", 2)
	title.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(title)
	_hp_label.position = Vector2(30, 56)
	_hp_label.add_theme_font_override("font", load(FONT) as Font)
	_hp_label.add_theme_font_size_override("font_size", 21)
	_hp_label.add_theme_color_override("font_color", Color("f1d4a3"))
	layer.add_child(_hp_label)
	_gold_label.position = Vector2(30, 88)
	_gold_label.add_theme_font_override("font", load(FONT) as Font)
	_gold_label.add_theme_font_size_override("font_size", 21)
	_gold_label.add_theme_color_override("font_color", Color("ffd66b"))
	layer.add_child(_gold_label)
	var crosshair := _crosshair
	crosshair.text = "·"
	crosshair.position = Vector2(637, 340)
	crosshair.add_theme_font_size_override("font_size", 22)
	crosshair.add_theme_color_override("font_color", Color(1.0, 0.9, 0.67, 0.72))
	layer.add_child(crosshair)
	_mode_layer = layer


func _refresh_hud() -> void:
	if not is_instance_valid(_hp_label): return
	var lexicon := view.current_theme() if view.current_theme() != null else OpenUIWorldTheme.new()
	_hp_label.text = "%s  %d / %d" % [lexicon.word("hp"), state.hp, state.max_hp]
	_gold_label.text = "%s  %d" % [lexicon.word("currency"), state.gold]
	if state.gold > _shown_gold:
		# Grow down and to the right from the label's top-left corner so the pulse never reaches the HP line above.
		_gold_label.pivot_offset = Vector2.ZERO
		var pulse := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		pulse.tween_property(_gold_label, "scale", Vector2.ONE * 1.12, 0.18)
		pulse.tween_property(_gold_label, "scale", Vector2.ONE, 0.3)
	_shown_gold = state.gold


func _build_subtitle() -> void:
	# A cinematic lower-third, not a chat box: soft gradient, two lines of storybook type.
	var layer := CanvasLayer.new()
	layer.name = "Subtitle"
	layer.layer = 3
	add_child(layer)
	_subtitle_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_subtitle_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_subtitle_box.modulate.a = 0.0
	layer.add_child(_subtitle_box)
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	gradient.colors = PackedColorArray([Color(0.02, 0.012, 0.03, 0.0), Color(0.02, 0.012, 0.03, 0.55), Color(0.02, 0.012, 0.03, 0.88)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0.5, 0.0)
	texture.fill_to = Vector2(0.5, 1.0)
	texture.width = 4
	texture.height = 256
	var band := TextureRect.new()
	band.texture = texture
	band.stretch_mode = TextureRect.STRETCH_SCALE
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	band.offset_top = -230.0
	band.offset_bottom = 0.0
	_subtitle_box.add_child(band)
	_speaker_label.add_theme_font_override("font", load(FONT_SC) as Font)
	_speaker_label.add_theme_font_size_override("font_size", 20)
	_speaker_label.add_theme_color_override("font_color", Color("d9a94e"))
	_speaker_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_speaker_label.add_theme_constant_override("shadow_offset_x", 1)
	_speaker_label.add_theme_constant_override("shadow_offset_y", 2)
	_speaker_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_speaker_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_speaker_label.offset_top = -138.0
	_speaker_label.offset_bottom = -112.0
	_subtitle_box.add_child(_speaker_label)
	_subtitle.add_theme_font_override("font", load(FONT) as Font)
	_subtitle.add_theme_font_size_override("font_size", 34)
	_subtitle.add_theme_color_override("font_color", Color("f6e6c8"))
	_subtitle.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	_subtitle.add_theme_constant_override("shadow_offset_x", 2)
	_subtitle.add_theme_constant_override("shadow_offset_y", 2)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle.max_lines_visible = 2
	_subtitle.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_subtitle.offset_left = 150.0
	_subtitle.offset_right = -150.0
	_subtitle.offset_top = -108.0
	_subtitle.offset_bottom = -20.0
	_subtitle_box.add_child(_subtitle)


## The storyteller's Say part is the source of truth; its 3D bubble is hidden and the line is shown as a subtitle.
func _scan_subtitle() -> void:
	for node in view.find_children("Say_*", "Node3D", true, false):
		var props: Dictionary = node.get_meta("openui_props", {})
		(node as Node3D).visible = false
		var text := str(props.get("text", ""))
		# a Say from the previous program is still fading out: never bring its line back
		if text.is_empty() or text == _subtitle_text or node.get_meta("openui_leaving", false): continue
		_subtitle_text = text
		_speaker_name = str(props.get("speaker", ""))
		_speaker_label.text = view.current_theme().speaker_text(_speaker_name) if view.current_theme() != null else _speaker_name.to_upper()
		_subtitle.text = text
		_subtitle_box.modulate.a = 0.0
		create_tween().tween_property(_subtitle_box, "modulate:a", 1.0, 0.6).set_delay(0.25)


var _theme_applied := false


## Re-dresses the table, the practical lights and every HUD string in the theme's two fonts.
func _apply_world_theme(theme: OpenUIWorldTheme) -> void:
	# Re-applying the theme that is already dressed would restyle the HUD over the stage's own chrome.
	if theme == null or theme == _stage_theme: return
	# Themes may dress the stage (paper swaps the room for a book) and lock the camera angle.
	if _stage_theme != null and _stage_theme != theme and _stage_theme.has_method("undress_stage"): _stage_theme.call("undress_stage", self)
	_stage.apply_theme(theme, maxf(view.theme_transition_length(), 0.0) + 0.4 if _theme_applied else 0.0)
	_theme_applied = true
	var rim := get_node_or_null("RimLight") as SpotLight3D
	if rim != null: rim.light_color = theme.fill_light_color
	if _candle != null: _candle.light_color = theme.key_light_color.lerp(theme.color("accent"), 0.5)
	var display := theme.font(true)
	var body := theme.font()
	var ink := theme.overlay_ink()
	var accent := theme.color("accent")
	var shadow := Color(theme.color("bg"), 0.9)
	var title := theme.word("title")
	_hud_title.text = title if not title.is_empty() else "The Storyteller's Table"
	_style_label(_hud_title, display, 34, accent, shadow)
	_style_label(_hp_label, body, 20, ink, shadow)
	_style_label(_gold_label, theme.bold_font(), 20, accent, shadow)
	_style_label(_speaker_label, theme.bold_font(), 16, accent, shadow)
	_style_label(_subtitle, body, 31, ink, shadow)
	_style_label(_crosshair, body, 26, Color(ink, 0.55), shadow)
	var ui := theme.make_ui_theme(17)
	if _quill != null:
		_quill.theme = ui
		_quill.add_theme_font_override("font", theme.bold_font())
		_quill.add_theme_font_size_override("font_size", 14)
		_quill.add_theme_color_override("font_color", Color(ink, 0.8))
		var quiet := StyleBoxFlat.new()
		quiet.bg_color = Color(theme.color("bg"), 0.55)
		quiet.border_color = Color(theme.color("outline"), 0.9)
		quiet.set_border_width_all(1)
		quiet.set_corner_radius_all(3)
		quiet.content_margin_left = 10
		quiet.content_margin_right = 12
		quiet.content_margin_top = 4
		quiet.content_margin_bottom = 5
		_quill.add_theme_stylebox_override("normal", quiet)
	if _prompt_panel != null:
		_prompt_panel.theme = ui
		var style := StyleBoxFlat.new()
		style.bg_color = Color(theme.color("bg"), 0.96)
		style.border_color = Color(accent, 0.6)
		style.set_border_width_all(1)
		style.set_corner_radius_all(4)
		style.set_content_margin_all(24)
		style.shadow_color = Color(0, 0, 0, 0.55)
		style.shadow_size = 24
		_prompt_panel.add_theme_stylebox_override("panel", style)
		_style_label(_prompt_title, display, 30, accent, shadow)
		_style_label(_prompt_kicker, theme.bold_font(), 12, accent, Color(0, 0, 0, 0))
		_style_label(_prompt_note, body, 16, theme.color("muted"), shadow)
		_prompt_input.add_theme_font_override("font", body)
		for button in _prompt_buttons: button.add_theme_font_override("font", theme.bold_font())
		if scene_choices != null:
			_prompt_note.add_theme_font_size_override("font_size", 14)
			scene_choices.set_style({"font": body, "bold_font": theme.bold_font(), "prompt_size": 17, "tag_size": 12, "key_size": 16, "button_size": 13,
					"ink": ink, "muted": Color(ink, 0.62), "accent": accent, "card": Color(ink, 0.05), "card_hover": Color(accent, 0.12),
					"card_active": Color(accent, 0.2), "border": Color(ink, 0.22), "button": Color(ink, 0.06), "corner": 3})
	for button in _replay_buttons:
		button.theme = ui
		button.add_theme_font_override("font", theme.bold_font())
		button.add_theme_font_size_override("font_size", 14)
		button.add_theme_color_override("font_color", Color(ink, 0.8))
		button.add_theme_stylebox_override("normal", _quill.get_theme_stylebox("normal"))
	if mode_note != null:
		_style_label(mode_note, body, 12, Color(theme.color("muted"), 0.9), shadow)
	if _mode_chip != null and _mode_chip.get_child_count() > 0:
		var chip_box := StyleBoxFlat.new()
		chip_box.bg_color = Color(theme.color("bg"), 0.7)
		chip_box.border_color = Color(theme.color("outline"), 0.9)
		chip_box.set_border_width_all(1)
		chip_box.set_corner_radius_all(3)
		chip_box.content_margin_left = 10
		chip_box.content_margin_right = 10
		chip_box.content_margin_top = 3
		chip_box.content_margin_bottom = 4
		_mode_chip.add_theme_stylebox_override("panel", chip_box)
		var chip_label := _mode_chip.get_child(0) as Label
		_style_label(chip_label, theme.bold_font(), 12, Color(theme.color("muted"), 0.95), shadow)
	if _xray != null: _xray.header_font = theme.bold_font()
	_style_opening_hint(theme)
	_swap_stream_view(theme)
	_refresh_hud()
	_speaker_label.text = theme.speaker_text(_speaker_name)
	_stage_theme = theme
	if theme.has_method("dress_stage"): theme.call("dress_stage", self)
	# a new theme may frame the scene differently; glide there quickly, under the part transition
	if not _focus_target.is_empty():
		var props := _focus_props.duplicate()
		props["glide"] = 0.7
		focus_on(_focus_target, props)


func _style_label(label: Label, font: Font, size: int, color: Color, shadow: Color) -> void:
	if label == null: return
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", shadow)
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 2)


## Each theme shows the incoming OpenUI Lang its own way; the new one takes over the old one's
## state, so a switch mid-answer keeps every line.
func _swap_stream_view(theme: OpenUIWorldTheme) -> void:
	if _stream_layer == null or not theme.has_method("make_stream_view"): return
	var next := theme.make_stream_view() as OpenUIStreamView
	if next == null: return
	var previous := stream_view
	_stream_layer.add_child(next)
	next.attach(view)
	if previous != null:
		next.adopt(previous)
		previous.detach()
		previous.queue_free()
	stream_view = next


## While the stream strip is up, slide the table right (camera h_offset) until no part's screen
## rect reaches the strip, and pull back a little when the scene is too wide for what is left.
## The debug X-ray replaces the strip while it is open.
func _make_room(delta: float) -> void:
	var want := 0.0
	var room := 0.0
	if stream_view != null:
		stream_view.visible = _xray == null or not _xray.active
		room = stream_view.room() if stream_view.visible else 0.0
	var viewport := get_viewport().get_visible_rect().size
	if room > 0.0:
		var strip := stream_view.strip_rect()
		var rects := OpenUIStreamView.scene_part_rects(view, camera)
		# before the first part lands, centre the table in the space the strip leaves
		want = strip.end.x * 0.4 * room
		if not rects.is_empty():
			var union: Rect2 = rects.values()[0]
			for rect in rects.values(): union = union.merge(rect)
			var left := union.position.x - _room_px
			var right := union.end.x - _room_px
			var need := strip.end.x + 28.0 - left
			var spare := _window_edge(viewport) - 16.0 - right
			# while the answer is still arriving the camera never slides back toward the strip
			var floor_px := strip.end.x * 0.4 if stream_view.is_streaming() else 0.0
			want = clampf(maxf(need, floor_px), 0.0, maxf(spare, need)) * room
			# a docked Window leaves less room, so the table may pull back further and faster
			var windowed := _window_edge(viewport) < viewport.x
			if need > spare + 4.0: _room_zoom = minf(_room_zoom + delta * (0.9 if windowed else 0.35), 1.8 if windowed else 1.3)
			elif need < spare - 60.0: _room_zoom = maxf(_room_zoom - delta * 0.2, 1.0)
	else:
		_room_zoom = move_toward(_room_zoom, 1.0, delta * 0.4)
	# the frame drifts, it never jumps: an eased approach with a speed limit (pixels a second)
	_room_px = move_toward(_room_px, lerpf(_room_px, want, 1.0 - exp(-2.5 * delta)), CAMERA_DRIFT_PX * delta)
	_fit_scenery(delta, viewport, room > 0.0)
	var world_per_px := 2.0 * cam_dist * _room_zoom * _fit_zoom * tan(deg_to_rad(cam_fov) * 0.5) / maxf(viewport.y, 1.0)
	camera.h_offset = -(_room_px + _fit_px) * world_per_px


## The program's scenery (Prop parts) can stand wider or taller than the pose was framed for:
## a keep at the back of the table, a bridge beside the fight. While the stream strip is down,
## slide the view sideways and pull back a little until every part, scenery included, is in
## frame under the HUD (and beside the part inspector when it is open). A scene without
## scenery keeps its pose exactly; the pull-back is capped so the miniatures stay readable.
func _fit_scenery(delta: float, viewport: Vector2, strip_up: bool) -> void:
	var want_zoom := 1.0
	var want_px := 0.0
	var union := Rect2()
	var tops: Array[Rect2] = []
	if not strip_up and _scenery_shown():
		var have := false
		for key in view._nodes:
			var part: Variant = view._nodes[key]
			if not is_instance_valid(part) or not part is Node3D: continue
			var node := part as Node3D
			var type_name := str(node.get_meta("openui_type", ""))
			if OpenUIStreamView.FRAME_TYPES.has(type_name) or type_name == "MapTable": continue
			# a river runs on past the table's edge on purpose
			if type_name == "Prop" and node.has_method("prop_shape") and str(node.call("prop_shape").get("kind", "")) == "flat": continue
			var rect := OpenUIStreamView.part_screen_rect(node, camera)
			if rect.size.x <= 0.0 or rect.size.y <= 0.0: continue
			union = rect if not have else union.merge(rect)
			tops.append(rect)
			have = true
		if have:
			var centre := viewport * 0.5
			var right_edge := viewport.x - 14.0
			if _edit_overlay != null and _edit_overlay.inspector.is_open(): right_edge = viewport.x - OpenUIPartInspector.PANEL_WIDTH - 36.0
			right_edge = minf(right_edge, _window_edge(viewport) - 24.0)
			var safe := Rect2(14.0, viewport.y * 0.1, right_edge - 14.0, viewport.y)
			# where the parts would be with no fit applied (pulling back shrinks the picture
			# toward its centre; the slide moves it sideways)
			var left := centre.x + (union.position.x - _fit_px - centre.x) * _fit_zoom
			var right := centre.x + (union.end.x - _fit_px - centre.x) * _fit_zoom
			want_zoom = maxf(1.0, (right - left) / safe.size.x)
			# nothing reaches over the top edge, and a piece standing mostly under the HUD block in the
			# top-left corner stays below it
			var hud := _hud_rects()
			for rect in tops:
				var top := centre.y + (rect.position.y - centre.y) * _fit_zoom
				var limit := safe.position.y
				for block in hud:
					if rect.position.x < block.end.x and rect.end.x > block.position.x and rect.position.y < block.end.y:
						limit = maxf(limit, block.end.y + 6.0)
				if top < limit: want_zoom = maxf(want_zoom, (centre.y - top) / maxf(centre.y - limit, 1.0))
			want_zoom = minf(want_zoom, FIT_MAX_ZOOM if _window_edge(viewport) >= viewport.x else 1.9)
			var l := centre.x + (left - centre.x) / want_zoom
			var r := centre.x + (right - centre.x) / want_zoom
			if r - l > safe.size.x: want_px = safe.get_center().x - (l + r) * 0.5
			elif l < safe.position.x: want_px = safe.position.x - l
			elif r > safe.end.x: want_px = safe.end.x - r
	var k := 1.0 - exp(-1.8 * delta)
	_fit_zoom = move_toward(_fit_zoom, lerpf(_fit_zoom, want_zoom, k), 0.3 * delta)
	_fit_px = move_toward(_fit_px, lerpf(_fit_px, want_px, k), CAMERA_DRIFT_PX * delta)
	# the figures' nameplates shrink with the pulled-back view, so two plates never overlap
	if camera != null: camera.set_meta("openui_nameplate_scale", 1.0 / _fit_zoom)


## Left edge of a Window docked on the right (the viewport's right edge when there is none).
func _window_edge(viewport: Vector2) -> float:
	var rect := window_rect()
	return rect.position.x if rect.size.x > 0.0 and rect.get_center().x > viewport.x * 0.5 else viewport.x


## The title, HP and gold readouts in the top-left corner, as the theme dressed them.
func _hud_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	var layer := get_node_or_null("MinimalHUD")
	if layer == null: return rects
	var screen := get_viewport().get_visible_rect().size
	for node in layer.find_children("*", "Control", true, false):
		var control := node as Control
		if not control.is_visible_in_tree() or control.size.x <= 0.0: continue
		var rect := control.get_global_rect()
		if rect.position.x > screen.x * 0.5 or rect.end.y > screen.y * 0.4: continue
		rects.append(rect)
	return rects


## Standing cards count too: a row of choices stands at the back edge, where a short view
## (the Playground's pane) would cut their tops off.
func _scenery_shown() -> bool:
	for key in view._nodes:
		var part: Variant = view._nodes[key]
		if is_instance_valid(part) and part is Node3D and str((part as Node3D).get_meta("openui_type", "")) in ["Prop", "ChoiceCard"] and (part as Node3D).is_visible_in_tree(): return true
	return false


# ------------------------------------------------------------------ the opening

## Fits the choices into the part of the view the stream strip leaves free: the card row (laid
## out by OpenUIWorldView._layout_row, so its width is known before a card lands) and the map
## when the program has one. Keeps the base pose's angle; only target and distance change.
func _opening_pose(base: Dictionary) -> Dictionary:
	var points: Array[Vector3] = []
	var cards := view._anchors.get("card_row") as Node3D
	if cards != null:
		var count := maxi(3, view.find_children("ChoiceCard_*", "Node3D", true, false).size())
		var card_scale := cards.global_basis.get_scale().x
		var half := (0.55 * (count - 1) * 0.5 + 0.23 * card_scale + 0.04)
		var tall := 0.74 * card_scale
		var right := cards.global_basis.orthonormalized().x
		for side in [-1.0, 1.0]:
			points.append(cards.global_position + right * half * side)
			points.append(cards.global_position + right * half * side + Vector3(0, tall, 0))
	for node in view.find_children("MapTable_*", "Node3D", true, false):
		var map := node as Node3D
		var size := Vector2(1.3, 0.9) * map.global_basis.get_scale().x * 0.5
		for corner in [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(-1, 0, 1), Vector3(1, 0, 1)]:
			points.append(map.global_position + map.global_basis.orthonormalized() * Vector3(corner.x * size.x, 0.0, corner.z * size.y))
	if points.is_empty(): return base
	var pose := base.duplicate()
	var center := Vector3.ZERO
	for point in points: center += point
	pose.target = center / points.size()
	var viewport := get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(1280, 720)
	var strip := stream_view.strip_rect().end.x + 28.0 if stream_view != null else 330.0
	# free box in NDC: right of the stream strip, under the HUD title, over the subtitle
	var width := 2.0 * (viewport.x - strip - 24.0) / viewport.x
	var top := 1.0 - 2.0 * 96.0 / viewport.y
	var bottom := -1.0 + 2.0 * 150.0 / viewport.y
	var basis := Basis.from_euler(Vector3(-deg_to_rad(float(pose.pitch)), deg_to_rad(float(pose.yaw)), 0.0))
	var tan_half := tan(deg_to_rad(float(pose.fov)) * 0.5)
	var aspect := viewport.x / maxf(viewport.y, 1.0)
	var dist := 6.0
	for _pass in 2:
		var low := 0.6
		var high := 6.0
		for _step in 24:
			dist = (low + high) * 0.5
			var box := _ndc_box(points, pose.target, basis, dist, tan_half, aspect)
			if box.size.x <= width and box.size.y <= top - bottom: high = dist
			else: low = dist
		dist = high
		# slide the target along the camera's up axis so the content sits in the free band
		var fitted := _ndc_box(points, pose.target, basis, dist, tan_half, aspect)
		var shift := (fitted.get_center().y - (top + bottom) * 0.5) * dist * tan_half
		pose.target = pose.target + basis.y * shift
	pose.dist = dist
	return pose


static func _ndc_box(points: Array[Vector3], target: Vector3, basis: Basis, dist: float, tan_half: float, aspect: float) -> Rect2:
	var eye := target + basis * Vector3(0, 0, dist)
	var box := Rect2()
	for i in points.size():
		var q := basis.inverse() * (points[i] - eye)
		var depth := maxf(-q.z, 0.05)
		var p := Vector2(q.x / (depth * tan_half * aspect), q.y / (depth * tan_half))
		box = Rect2(p, Vector2.ZERO) if i == 0 else box.expand(p)
	return box


## "Pick a road · Y switch theme · T ask the storyteller", top centre, in the theme's colours.
## A centred line also covers the second before the first answer chunk arrives.
func _build_opening_hint() -> void:
	_hint_layer = CanvasLayer.new()
	_hint_layer.name = "OpeningHint"
	_hint_layer.layer = 5
	add_child(_hint_layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_meta("openui_theme_skip", true)
	_hint_layer.add_child(root)
	_hint = PanelContainer.new()
	_hint.name = "Hint"
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.anchor_left = 0.5
	_hint.anchor_right = 0.5
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.offset_top = 22.0
	root.add_child(_hint)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_child(row)
	for entry in [["", "Pick a road"], ["Y", "switch theme"], ["T", "recorded requests" if replay_mode else "ask the storyteller"]]:
		if row.get_child_count() > 0: row.add_child(_hint_label("·"))
		if not str(entry[0]).is_empty():
			var key := PanelContainer.new()
			key.add_child(_hint_label(entry[0]))
			row.add_child(key)
			_hint_keys.append(key)
		row.add_child(_hint_label(entry[1]))
	_waiting = PanelContainer.new()
	_waiting.name = "Waiting"
	_waiting.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_waiting.set_anchors_preset(Control.PRESET_CENTER)
	_waiting.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_waiting.grow_vertical = Control.GROW_DIRECTION_BOTH
	_waiting_label = Label.new()
	_waiting_label.text = "The storyteller is writing the first scene…"
	_waiting.add_child(_waiting_label)
	root.add_child(_waiting)


## Centred in the gap between the HUD title and the theme chip, whatever width each theme gives them.
func _place_hint() -> void:
	if _hint == null or not _hint.is_visible_in_tree(): return
	var left := _hud_title.get_global_rect().end.x + 30.0
	var right := get_viewport().get_visible_rect().size.x - 300.0
	var chip := view.get_node_or_null("OpenUIWorldThemePicker/ThemePicker") as Control
	if chip != null: right = chip.get_global_rect().position.x - 30.0
	var width := _hint.size.x
	_hint.offset_left = clampf((left + right - width) * 0.5, left, maxf(left, right - width)) - get_viewport().get_visible_rect().size.x * 0.5
	_hint.offset_right = _hint.offset_left + width


func _hint_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint_labels.append(label)
	return label


func _style_opening_hint(theme: OpenUIWorldTheme) -> void:
	if _hint == null: return
	var ink := theme.overlay_ink()
	var accent := theme.color("accent")
	var corner := int(theme.style("Inspector", "corner", 4))
	var panel := StyleBoxFlat.new()
	panel.bg_color = theme.hud_panel()
	panel.border_color = Color(theme.color("hud_border", accent), 0.85) if theme.palette.has("hud_border") else Color(accent, 0.55)
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(corner)
	panel.corner_detail = 1 if theme.style("Inspector", "chamfer", 0) else 8
	if panel.corner_detail == 1: panel.set_corner_radius_all(8)
	panel.content_margin_left = 16
	panel.content_margin_right = 16
	panel.content_margin_top = 6
	panel.content_margin_bottom = 7
	panel.shadow_color = Color(0, 0, 0, 0.35)
	panel.shadow_size = 6
	_hint.add_theme_stylebox_override("panel", panel)
	for label in _hint_labels:
		var key := label.get_parent() is PanelContainer
		_style_label(label, theme.bold_font() if key else theme.font(), 16, accent if key or label.text == "·" else ink, Color(0, 0, 0, 0))
	for key in _hint_keys:
		var cap := StyleBoxFlat.new()
		cap.bg_color = Color(accent, 0.12)
		cap.border_color = accent
		cap.set_border_width_all(1)
		cap.set_corner_radius_all(mini(corner, 3))
		cap.content_margin_left = 6
		cap.content_margin_right = 6
		cap.content_margin_top = 0
		cap.content_margin_bottom = 1
		key.add_theme_stylebox_override("panel", cap)
	var card := panel.duplicate() as StyleBoxFlat
	card.content_margin_left = 26
	card.content_margin_right = 26
	card.content_margin_top = 10
	card.content_margin_bottom = 12
	_waiting.add_theme_stylebox_override("panel", card)
	_style_label(_waiting_label, theme.font(true), 28, ink, Color(0, 0, 0, 0))


func _on_first_chunk(_text: String) -> void:
	if gm.client.chunk.is_connected(_on_first_chunk): gm.client.chunk.disconnect(_on_first_chunk)
	if _waiting != null: create_tween().tween_property(_waiting, "modulate:a", 0.0, 0.35)


## The first move (a card, a free prompt) ends the opening: the hint folds away and the
## story's own CameraFocus framing takes over again.
func _end_opening() -> void:
	if not opening_active: return
	opening_active = false
	if gm.client.chunk.is_connected(_on_first_chunk): gm.client.chunk.disconnect(_on_first_chunk)
	var fade := create_tween()
	fade.tween_property(_hint_layer.get_child(0), "modulate:a", 0.0, 0.4)
	fade.tween_callback(func() -> void: _hint_layer.visible = false)

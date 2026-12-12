extends Control

const WELCOME := """root = Col([eyebrow, title, body, hints], 3)
eyebrow = Badge("LIVE GENERATIVE UI", "info")
title = Title("What should this screen become?", "xl")
body = Text("Describe a useful interface below. There is no chat transcript; every answer becomes the canvas.", "md", "muted")
hints = Card([hintTitle, hintBody], "soft")
hintTitle = Title("Try one", "sm")
hintBody = Text("A blacksmith shop · A weekly workout plan · A sales summary", "sm")"""

@onready var view: OpenUIView = $Layout/CanvasPanel/CanvasMargin/OpenUIView
@onready var input: LineEdit = $Layout/PromptPanel/PromptMargin/PromptRow/Prompt
@onready var status: Label = $Layout/Header/StatusPill/Status
@onready var session: OpenUISession = $Session
@onready var client: OpenUILLMClient = $LLMClient

## Forces recorded answers even when an LLM is configured (also: pass `replay` after `--`).
@export var force_replay := false
## Replay mode's choices: the three recorded answers with the exact user prompts they were recorded
## with (`tools/record_stream.gd`, 9 Dec; the recorder did not log the model). The first plays on open.
const RECORDINGS: Array[Dictionary] = [
	{"prompt": "Create a compact offline blacksmith shop with exactly 3 items, prices, current gold, and working Buy buttons that use @ToAssistant. Do not use Image, URLs, Query, or tools. Fit one 1280x800 screen.",
		"path": "res://examples/live_2d/recordings/blacksmith.oui", "source": "recorded", "date": "2026-12-09"},
	{"prompt": "Create a compact offline weekly workout plan with seven short day cards in a 3-column Grid. Add exactly Timer($seconds, \"Workout timer\") and declare $seconds = 1800. The Timer already has its own controls; add no timer buttons. Do not use Query or tools. Fit one 1280x800 screen.",
		"path": "res://examples/live_2d/recordings/workout.oui", "source": "recorded", "date": "2026-12-09"},
	{"prompt": "Create a compact offline sales summary with 3 KPI cards, one chart, and one table. Use positional arguments only, with this exact structure: root = Col([title, kpis, chart, table], 2); kpis = Grid([kpi1, kpi2, kpi3], 3, 240, 12); each KPI is Card([Title(\"$37,000\", \"xl\"), Caption(\"Revenue\")], \"soft\", 2, 8); chart = Chart(\"bar\", salesData, \"month\", [\"sales\"], \"number\", false, 220); table = Table([\"Month\", \"Sales\", \"Orders\"], @Each(salesData, \"row\", [row.month, row.sales, row.orders])); salesData is a plain literal statement with no $. Do not use Query, named prop objects, quoted code, or variables in KPI text.",
		"path": "res://examples/live_2d/recordings/sales.oui", "source": "recorded", "date": "2026-12-09"},
]
const REPLAY_CHUNK := 24
## Replay mode: the recording (index into RECORDINGS) that plays on open.
@export var start_recording := 0

var _replay: OpenUIReplayTransport
var _xray: OpenUIXRay
## Replay mode only: the recorded prompts as cards (no free prompt) and the mode note.
var choices: ReplayChoices
var mode_note: Label


func _ready() -> void:
	_style_shell()
	_xray = OpenUIXRay.new()
	_xray.debug_chip = true # this demo is about the X-ray, so keep its hint visible
	_xray.attach(view, self)
	if OS.get_cmdline_user_args().has("xray"): _xray.set_active(true)
	input.text_submitted.connect(_submit)
	$Layout/PromptPanel/PromptMargin/PromptRow/Send.pressed.connect(_submit_input)
	session.status_changed.connect(_status_changed)
	session.failed.connect(_failed)
	view.set_program(WELCOME)
	if DemoMode.is_live(force_replay):
		status.text = session.model_name()
	else:
		_replay = OpenUIReplayTransport.new()
		_replay.chunk_size = REPLAY_CHUNK
		client.configuration = {"api_base": "http://replay", "api_key": "replay", "model": "recorded"}
		client.set_transport(_replay)
		_build_replay_mode()
		call_deferred("play_recording", start_recording)


func _unhandled_key_input(event: InputEvent) -> void:
	if choices != null and choices.handle_key(event): get_viewport().set_input_as_handled()


## Live mode: the typed prompt goes to the model.
func _submit(message: String) -> void:
	var prompt := message.strip_edges()
	if prompt.is_empty() or client.is_active() or _replay != null: return
	input.clear()
	input.editable = false
	session.ask(prompt)


func _submit_input() -> void:
	_submit(input.text)


## Replay mode: streams recording `index` as a fresh answer to its exact recorded prompt.
func play_recording(index: int) -> bool:
	if _replay == null or index < 0 or index >= RECORDINGS.size(): return false
	var entry: Dictionary = RECORDINGS[index]
	DemoMode.restart(session, client, view)
	_replay.program = FileAccess.get_file_as_string(str(entry.path))
	choices.set_current(index)
	return session.ask(str(entry.prompt))


## The prompt row becomes the recorded prompts: three cards with Replay, Next and speed.
func _build_replay_mode() -> void:
	var row := $Layout/PromptPanel/PromptMargin/PromptRow as Control
	row.visible = false
	choices = ReplayChoices.new()
	choices.columns = RECORDINGS.size()
	choices.max_prompt_lines = 2
	choices.set_entries(RECORDINGS)
	choices.set_style({"prompt_size": 13, "tag_size": 11, "button_size": 12, "ink": Color("d9e2ea"), "muted": Color("7f96a8"),
			"accent": Color("8fd3ef"), "card": Color("121a22"), "card_hover": Color("1c2833"), "card_active": Color("1c2f3d"),
			"border": Color("2b3a48"), "button": Color("1c2b35"), "corner": 10})
	$Layout/PromptPanel/PromptMargin.add_child(choices)
	choices.chosen.connect(play_recording)
	choices.replay_requested.connect(func() -> void: play_recording(maxi(choices.current, 0)))
	choices.next_requested.connect(func() -> void: play_recording(choices.next_index()))
	choices.speed_changed.connect(func(speed: float) -> void: DemoMode.apply_speed(_replay, speed, REPLAY_CHUNK))
	mode_note = Label.new()
	mode_note.name = "ReplayModeNote"
	mode_note.text = DemoMode.NOTE
	mode_note.add_theme_font_size_override("font_size", 12)
	mode_note.add_theme_color_override("font_color", Color("7f96a8"))
	mode_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choices.controls.add_child(spacer)
	choices.controls.add_child(mode_note)


func _status_changed(next: String) -> void:
	var source := session.model_name()
	if _replay != null:
		source = "REPLAY · " + DemoMode.tag(RECORDINGS[maxi(choices.current, 0)])
	status.text = ("streaming · " if next == "streaming" else "") + source
	if next != "streaming": input.editable = true


func _failed(message: String) -> void:
	status.text = "error · " + message
	input.editable = true


func _style_shell() -> void:
	$Layout/CanvasPanel.add_theme_stylebox_override("panel", _panel(Color("121a22"), Color("263442"), 18, 18))
	$Layout/PromptPanel.add_theme_stylebox_override("panel", _panel(Color("17212b"), Color("354657"), 14, 8))
	$Layout/Header/StatusPill.add_theme_stylebox_override("panel", _panel(Color("1c2b35"), Color("315467"), 99, 6))
	$Layout/Header/Brand.add_theme_color_override("font_color", Color("7f96a8"))
	status.add_theme_color_override("font_color", Color("8fd3ef"))


func _panel(color: Color, border: Color, radius: int, padding: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(padding)
	return box

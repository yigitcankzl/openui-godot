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
## The prompt sent automatically in replay mode.
@export var start_prompt := "A blacksmith shop with 3 items and gold"

var _replay: OpenUIReplayTransport
var _xray: OpenUIXRay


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
	if OpenUILLMClient.is_configured() and not force_replay and not OS.get_cmdline_user_args().has("replay"):
		status.text = session.model_name()
	else:
		_replay = OpenUIReplayTransport.new()
		client.configuration = {"api_base": "http://replay", "api_key": "replay", "model": "recorded"}
		client.set_transport(_replay)
		call_deferred("_submit", start_prompt)


func _submit(message: String) -> void:
	var prompt := message.strip_edges()
	if prompt.is_empty() or client.is_active(): return
	if _replay != null:
		_replay.program = FileAccess.get_file_as_string(_recording_for(prompt))
	input.clear()
	input.editable = false
	session.ask(prompt)


func _submit_input() -> void:
	_submit(input.text)


func _recording_for(prompt: String) -> String:
	var lower := prompt.to_lower()
	if lower.contains("workout") or lower.contains("timer"): return "res://examples/live_2d/recordings/workout.oui"
	if lower.contains("sales") or lower.contains("chart") or lower.contains("table"): return "res://examples/live_2d/recordings/sales.oui"
	return "res://examples/live_2d/recordings/blacksmith.oui"


func _status_changed(next: String) -> void:
	status.text = ("streaming · " if next == "streaming" else "") + session.model_name()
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

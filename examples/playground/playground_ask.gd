extends PanelContainer
## The Playground's Ask box. A question goes to a model and the answer (OpenUI Lang) streams through
## OpenUILLMClient, chunk by chunk, into the Playground's panel or 3D table: the same push() path,
## placeholders and library pick as a pasted answer. The Playground owns the views; this box owns the
## question, the client, the status line and the quota.
##
## Off by default. Live only when
##   - web: `window.OPENUI_ASK_PROXY` is set to the proxy's /api base (tools/live-proxy; the export
##     preset sets it to ""), or desktop: the OPENUI_ASK_PROXY environment variable is; the proxy
##     holds the key, adds the system prompt and enforces the limits, the client sends only the
##     question to <base>/<panel|world>/chat/completions;
##   - desktop only: a key in .env (OpenUILLMClient.is_configured()); the box then sends the same
##     system prompt the proxy bundles (system_prompt()).
## Otherwise, and whenever the proxy answers 429, it offers three real answers recorded through the
## proxy (tools/live-proxy/record_answers.mjs), replayed at their recorded chunk timing.

## {question, mode: "panel" | "world", source: "live" | "recorded", path, model, date, title}
signal requested(entry: Dictionary)
signal chunk(text: String)
signal finished(text: String)
signal failed(message: String)

const BODY := preload("res://addons/openui_world/themes/paper/fonts/Karla.ttf")
const INK := Color("1b1a17")
const INK_SOFT := Color("4d473e")
const VERMILION := Color("d9381e")
const SLIP := Color("e9dcc2")
const PAPER := Color("f2e8d5")

const PANEL_PROMPT := "res://addons/openui/library/intelligent_ui.prompt.txt"
const WORLD_PROMPT := "res://addons/openui/library/world.prompt.txt"
## Added to the world library prompt (then OpenUISession.RELIABILITY_TAIL), as the adventure adds its
## game master. The Playground's 3D target is the adventure's table, with the same anchors.
const WORLD_PERSONA := """You build one physical scene on a tabletop for a game developer's request.
Return exactly one concise world scene per answer. Start the root array with CameraFocus, then add
only the objects the request needs and one Say of at most two sentences. Use only the documented
world parts, registered asset keys and named anchors; anchors lay out cards, enemies, items and
loot automatically, so never write paths or coordinates."""
## The recorded answers (tools/live-proxy/record_answers.mjs): question, mode, model id as the API
## returned it, date and every streamed chunk with its time.
const RECORDINGS := [
	{"title": "Settings panel", "path": "res://examples/playground/ask/20261214_settings-panel.ouirec"},
	{"title": "Quest log", "path": "res://examples/playground/ask/20261214_quest-log.ouirec"},
	{"title": "Potion stall · 3D", "path": "res://examples/playground/ask/20261214_potion-stall.ouirec"},
]
const MAX_QUESTION := 500
const OFF_NOTE := "Live answers are off on this build"
const TARGETS := ["Auto", "2D panel", "3D world"]
## Words that make "Auto" pick the 3D table instead of a panel.
const WORLD_WORDS := ["3d", "scene", "world", "table", "tabletop", "dungeon", "tavern", "enemy", "enemies", "skeleton",
	"skeletons", "dragon", "monster", "monsters", "goblin", "goblins", "knight", "knights", "bridge", "forest", "camp",
	"campfire", "tower", "cave", "crossroads", "battle", "fight", "ambush", "stall", "counter", "shelf", "loot", "chest",
	"ruin", "ruins", "castle", "village", "map"]

## "proxy", "key" or "" (recorded answers only).
var live_mode := ""
var proxy_base := ""
var client: OpenUILLMClient
## The last /api/quota answer (proxy mode), {} until it arrives.
var quota: Dictionary = {}
## The entry being answered (see `requested`), {} when idle.
var current: Dictionary = {}
## "idle", "streaming", "done", "error" or "limit".
var status := "idle"
## Live answers go through this transport when set (tests, hosts with their own networking);
## null picks the browser's fetch() on the web and HTTPClient on desktop.
var live_transport: OpenUILLMTransport
var question_edit: LineEdit
var target_pick: OptionButton
var ask_button: Button
var live_row: HBoxContainer
var recorded_row: HBoxContainer
var recorded_title: Label
var status_label: Label
var note_label: Label

var _replay := OpenUIReplayTransport.new()
var _quota_request: HTTPRequest
var _model := ""
var _started_ms := 0
var _chunks := 0
var _headline := ""
var _warn := false


## The proxy base from the page (web) or the environment (desktop), without a trailing slash.
static func ask_proxy_url() -> String:
	var url := ""
	if OS.has_feature("web"):
		if Engine.has_singleton("JavaScriptBridge"):
			var value: Variant = JavaScriptBridge.eval("(typeof window.OPENUI_ASK_PROXY === 'string') ? window.OPENUI_ASK_PROXY : ''", true)
			url = str(value) if value != null else ""
	else:
		url = OS.get_environment("OPENUI_ASK_PROXY")
	return url.strip_edges().trim_suffix("/")


static func detect_live_mode() -> String:
	if OS.get_cmdline_user_args().has("replay"): return ""
	if not ask_proxy_url().is_empty(): return "proxy"
	if not OS.has_feature("web") and OpenUILLMClient.is_configured(): return "key"
	return ""


## The system prompt for a mode, the exact text the proxy bundles (tools/live-proxy/prompts/).
static func system_prompt(mode: String) -> String:
	if mode == "world": return OpenUISession.compose_system_prompt(WORLD_PROMPT, WORLD_PERSONA)
	return OpenUISession.compose_system_prompt(PANEL_PROMPT)


## "world" when the question names a place, a fight or a physical thing on the table, else "panel".
static func guess_mode(question: String) -> String:
	var words := RegEx.create_from_string("[a-z0-9]+")
	for found in words.search_all(question.to_lower()):
		if WORLD_WORDS.has(found.get_string()): return "world"
	return "panel"


## A recording's entry, read from its .ouirec: {title, path, question, mode, model, date, source}.
static func recording(index: int) -> Dictionary:
	var info: Dictionary = RECORDINGS[index]
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(str(info.path)))
	if not parsed is Dictionary: return {}
	return {"title": info.title, "path": info.path, "question": str(parsed.get("prompt", "")), "mode": str(parsed.get("mode", "panel")),
		"model": str(parsed.get("model", "")), "date": str(parsed.get("date", "")).left(10), "source": "recorded"}


## "Recorded · qwen3-next-80b-instruct · 2026-12-14": every distinct model and date the recordings carry.
static func recordings_label() -> String:
	var tags: Array[String] = []
	for index in RECORDINGS.size():
		var tag := DemoMode.tag(recording(index)).trim_prefix("recorded · ")
		if not tags.has(tag): tags.append(tag)
	return "Recorded · " + ", ".join(tags)


func _ready() -> void:
	name = "AskBox"
	client = OpenUILLMClient.new()
	client.name = "AskClient"
	add_child(client)
	client.chunk.connect(_on_chunk)
	client.done.connect(_on_done)
	client.failed.connect(_on_failed)
	_quota_request = HTTPRequest.new()
	_quota_request.timeout = 10.0
	add_child(_quota_request)
	_quota_request.request_completed.connect(_on_quota)
	_build()
	configure(detect_live_mode(), ask_proxy_url())


func _exit_tree() -> void:
	if client != null: client.cancel()


## Switches between live (with a question box) and recorded answers; tests call it directly.
func configure(mode: String, proxy := "") -> void:
	if client.is_active(): client.cancel()
	live_mode = mode
	proxy_base = proxy.strip_edges().trim_suffix("/")
	quota = {}
	status = "idle"
	current = {}
	_sync_buttons()
	live_row.visible = not live_mode.is_empty()
	recorded_row.visible = live_mode.is_empty()
	recorded_title.text = "Ask"
	note_label.text = OFF_NOTE if live_mode.is_empty() else ""
	note_label.visible = live_mode.is_empty()
	if live_mode == "proxy":
		_set_status("Live · asking the proxy for today's quota...")
		fetch_quota()
	elif live_mode == "key":
		_set_status("Live · %s · desktop key from .env" % client.model_name())
	else:
		_set_status(recordings_label() + " · pick one")


func is_busy() -> bool:
	return status == "streaming"


## Starts answering `entry` (the Playground calls this once its view is ready).
func start(entry: Dictionary) -> bool:
	cancel()
	current = entry.duplicate()
	_chunks = 0
	_started_ms = Time.get_ticks_msec()
	var question := str(entry.get("question", ""))
	var messages: Array[Dictionary] = []
	if str(entry.get("source", "")) == "recorded":
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(str(entry.get("path", ""))))
		if not parsed is Dictionary:
			_on_failed("Recording missing: " + str(entry.get("path", "")))
			return false
		_replay.load_recording(parsed)
		_model = str(entry.get("model", ""))
		client.configuration = {"api_base": "http://replay", "api_key": "replay", "model": _model}
		client.set_transport(_replay)
		messages.append({"role": "user", "content": question})
	elif live_mode == "proxy":
		_model = str(quota.get("model", ""))
		client.configuration = {"api_base": "%s/%s" % [proxy_base, entry.get("mode", "panel")], "api_key": "proxy", "model": "default"}
		client.set_transport(live_transport)
		messages.append({"role": "user", "content": question})
	elif live_mode == "key":
		_model = client.model_name()
		client.configuration = {}
		client.set_transport(live_transport)
		messages.append({"role": "system", "content": system_prompt(str(entry.get("mode", "panel")))})
		messages.append({"role": "user", "content": question})
	else:
		return false
	status = "streaming"
	_set_status("Streaming · " + _source_tag())
	_sync_buttons()
	return client.start(messages)


func cancel() -> void:
	if client != null and client.is_active(): client.cancel()
	if status == "streaming":
		status = "idle"
		_set_status("Stopped · %s" % _source_tag())
	_sync_buttons()


## Plays recording `index` (0-2): asks the Playground to get the view ready, which then calls start().
func play_recording(index: int) -> void:
	var entry := recording(index)
	if entry.is_empty():
		_set_status("Recording %d is missing" % (index + 1), true)
		return
	requested.emit(entry)


func submit() -> void:
	if live_mode.is_empty() or is_busy(): return
	var question := question_edit.text.strip_edges()
	if question.is_empty():
		_set_status("Type a question first", true)
		return
	if question.length() > MAX_QUESTION:
		_set_status("Questions are limited to %d characters (this one has %d)" % [MAX_QUESTION, question.length()], true)
		return
	var mode := guess_mode(question) if target_pick.selected == 0 else ("panel" if target_pick.selected == 1 else "world")
	requested.emit({"question": question, "mode": mode, "source": "live", "title": question})


## GET <proxy>/quota: remaining requests for this address this hour and for everyone today.
func fetch_quota() -> void:
	if live_mode != "proxy" or proxy_base.is_empty(): return
	if _quota_request.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED: _quota_request.cancel_request()
	_quota_request.request(proxy_base + "/quota")


func state() -> Dictionary:
	return {"live_mode": live_mode, "status": status, "status_text": status_label.text, "mode": str(current.get("mode", "")),
		"source": str(current.get("source", "")), "chunks": _chunks, "quota": quota, "recorded_visible": recorded_row.visible}


func _on_chunk(text: String) -> void:
	_chunks += 1
	chunk.emit(text)


func _on_done(text: String) -> void:
	status = "done"
	var seconds := (Time.get_ticks_msec() - _started_ms) / 1000.0
	_set_status("Done · %d chunks in %.1f s · %s" % [_chunks, seconds, _source_tag()])
	_sync_buttons()
	finished.emit(text)
	fetch_quota()


func _on_failed(message: String) -> void:
	var code := RegEx.create_from_string("HTTP (\\d+)").search(message)
	var http_status := int(code.get_string(1)) if code != null else 0
	if http_status == 429 and str(current.get("source", "")) == "live":
		status = "limit"
		recorded_row.visible = true
		recorded_title.text = "Or"
		_set_status("Live limit reached · checking when it resets...", true)
		fetch_quota()
	else:
		status = "error"
		_set_status("Error · " + _plain_error(message, http_status), true)
	_sync_buttons()
	failed.emit(message)


func _plain_error(message: String, http_status: int) -> String:
	match http_status:
		403: return "this page's address is not allowed by the proxy"
		413, 400: return "the proxy refused the question (too long or empty)"
		502, 504: return "the model endpoint did not answer; try again or pick a recorded answer"
		503: return "the proxy is busy or not configured; try again in a moment"
	return message


func _on_quota(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS and code == 200 else null
	if not parsed is Dictionary:
		if status == "limit": _set_status("Live limit reached · recorded ones below", true)
		elif status == "idle": _set_status("Live · quota unknown (the proxy answered %s)" % (str(code) if code > 0 else "nothing"), true)
		return
	quota = parsed
	if status == "limit": _set_status("Live limit: %s · recorded ones below" % quota_text(quota), true)
	elif status == "idle": _set_status("Live · %s" % str(quota.get("model", "model")))
	else: _refresh_status()


## "7 of 8 left this hour · 293 of 300 today", or when one is used up, when it comes back.
static func quota_text(snapshot: Dictionary) -> String:
	var ip: Dictionary = snapshot.get("ip", {})
	var day: Dictionary = snapshot.get("day", {})
	if int(day.get("remaining", 1)) <= 0: return "%d/day used · back in %s" % [int(day.get("limit", 0)), _duration(int(day.get("reset_in_s", 0)))]
	if int(ip.get("remaining", 1)) <= 0: return "%d/hour used · next in %s" % [int(ip.get("limit", 0)), _duration(int(ip.get("reset_in_s", 0)))]
	return "%d of %d left this hour · %d of %d today" % [int(ip.get("remaining", 0)), int(ip.get("limit", 0)), int(day.get("remaining", 0)), int(day.get("limit", 0))]


static func _duration(seconds: int) -> String:
	var minutes := maxi(1, ceili(seconds / 60.0))
	return "%d min" % minutes if minutes <= 60 else "%d h %02d min" % [minutes / 60, minutes % 60]


## Short: the Playground's note line under the samples menu carries the recording's model and date.
func _source_tag() -> String:
	if str(current.get("source", "")) == "recorded": return "recorded answer"
	return "live · " + (_model if not _model.is_empty() else "model")


## The status line: `text`, then the quota when the proxy has told it (not while streaming).
func _set_status(text: String, warn := false) -> void:
	_headline = text
	_warn = warn
	_refresh_status()


func _refresh_status() -> void:
	var text := _headline
	if live_mode == "proxy" and not quota.is_empty() and status != "streaming" and status != "limit": text += " · " + quota_text(quota)
	status_label.text = text
	status_label.tooltip_text = text
	status_label.add_theme_color_override("font_color", VERMILION if _warn else INK_SOFT)


func _sync_buttons() -> void:
	if ask_button != null:
		ask_button.disabled = is_busy()
		ask_button.text = "Asking..." if is_busy() else "Ask"


# ------------------------------------------------------------------ layout

func _build() -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = SLIP
	box.border_color = Color(INK, 0.85)
	box.border_width_left = 3
	box.content_margin_left = 10
	box.content_margin_right = 8
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	add_theme_stylebox_override("panel", box)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	add_child(column)
	live_row = HBoxContainer.new()
	live_row.name = "LiveRow"
	live_row.add_theme_constant_override("separation", 8)
	column.add_child(live_row)
	live_row.add_child(_label("Ask", 16, INK))
	question_edit = LineEdit.new()
	question_edit.name = "Question"
	question_edit.placeholder_text = "Ask for a UI or a 3D scene, e.g. a settings panel with volume sliders"
	question_edit.max_length = MAX_QUESTION
	question_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	question_edit.add_theme_font_size_override("font_size", 14)
	var field := StyleBoxFlat.new()
	field.bg_color = PAPER
	field.border_color = Color(INK, 0.6)
	field.border_width_bottom = 1
	field.set_content_margin_all(5)
	question_edit.add_theme_stylebox_override("normal", field)
	var focused := field.duplicate() as StyleBoxFlat
	focused.border_color = VERMILION
	focused.border_width_bottom = 2
	question_edit.add_theme_stylebox_override("focus", focused)
	question_edit.add_theme_color_override("font_color", INK)
	question_edit.add_theme_color_override("font_placeholder_color", Color(INK_SOFT, 0.8))
	question_edit.add_theme_color_override("caret_color", VERMILION)
	question_edit.text_submitted.connect(func(_text: String) -> void: submit())
	live_row.add_child(question_edit)
	target_pick = OptionButton.new()
	target_pick.name = "AskTarget"
	for item in TARGETS: target_pick.add_item(item)
	target_pick.tooltip_text = "Where the answer renders. Auto picks the 3D table when the question names a place, a fight or things on a table."
	live_row.add_child(target_pick)
	ask_button = Button.new()
	ask_button.name = "AskButton"
	ask_button.text = "Ask"
	ask_button.focus_mode = Control.FOCUS_CLICK
	ask_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	ask_button.pressed.connect(submit)
	live_row.add_child(ask_button)
	recorded_row = HBoxContainer.new()
	recorded_row.name = "RecordedRow"
	recorded_row.add_theme_constant_override("separation", 8)
	column.add_child(recorded_row)
	recorded_title = _label("Ask", 16, INK)
	recorded_row.add_child(recorded_title)
	for index in RECORDINGS.size():
		var entry := recording(index)
		var button := Button.new()
		button.name = "Recorded%d" % (index + 1)
		button.text = str(RECORDINGS[index].title)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.focus_mode = Control.FOCUS_CLICK
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.add_theme_font_size_override("font_size", 14)
		button.tooltip_text = "\"%s\"\n%s · %s" % [entry.get("question", ""), DemoMode.tag(entry), "3D world" if entry.get("mode", "") == "world" else "2D panel"]
		button.pressed.connect(play_recording.bind(index))
		recorded_row.add_child(button)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	column.add_child(foot)
	status_label = _label("", 13, INK_SOFT)
	status_label.name = "AskStatus"
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_label.clip_text = true
	status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status_label.mouse_filter = Control.MOUSE_FILTER_PASS
	foot.add_child(status_label)
	note_label = _label(OFF_NOTE, 12, Color(INK_SOFT, 0.85))
	note_label.name = "AskNote"
	column.add_child(note_label)


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", BODY)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label

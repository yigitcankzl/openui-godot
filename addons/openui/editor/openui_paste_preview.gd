@tool
class_name OpenUIPastePreview
extends VBoxContainer

## The editor dock's "Paste OpenUI Lang" mode: paste any OpenUI Lang answer and it renders in the
## dock as you type. The library (Intelligent UI, OpenUI default, game kit) is picked from the
## component names. **Stream** replays the text in small chunks through push(), placeholders and
## all, the way a model's answer arrives. No model, no key, no files outside addons/openui.

const LIBRARY_NAMES := {"intelligent_ui": "Intelligent UI", "default": "OpenUI default", "game": "Game kit"}
const SAMPLE := """root = Col([title, kpis, chart])
title = Title("Paste OpenUI Lang here", "lg")
kpis = Grid([Card([Text("Renders"), Title("as you type", "xl")]), Card([Text("Stream"), Title("replays it", "xl")])], 2)
chart = Chart("bar", [{day: "Mon", runs: 3}, {day: "Tue", runs: 5}, {day: "Wed", runs: 4}], "day", ["runs"])"""
## Characters per streamed chunk and seconds between chunks for **Stream**.
const STREAM_CHUNK := 6
const STREAM_INTERVAL := 0.03

var editor := TextEdit.new()
var view := OpenUIView.new()
var stream_button := Button.new()
var info := Label.new()
var library := ""
## True from stream() until the replay's end_stream().
var streaming := false
var _canvas := PanelContainer.new()
var _debounce := Timer.new()
var _stream_timer := Timer.new()
var _stream_text := ""
var _stream_at := 0
static var _spec_names: Dictionary = {}


func _ready() -> void:
	add_theme_constant_override("separation", 6)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	editor.custom_minimum_size = Vector2(0, 150)
	editor.placeholder_text = "Paste an OpenUI Lang answer"
	editor.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	editor.text = SAMPLE
	editor.text_changed.connect(func() -> void: _debounce.start())
	add_child(editor)
	var row := HBoxContainer.new()
	stream_button.text = "Stream"
	stream_button.tooltip_text = "Replay the text in small chunks, the way a model's answer streams in."
	stream_button.pressed.connect(stream)
	row.add_child(stream_button)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.clip_text = true
	info.add_theme_font_size_override("font_size", 12)
	row.add_child(info)
	add_child(row)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(_canvas)
	add_child(scroll)
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.add_child(view)
	_debounce.one_shot = true
	_debounce.wait_time = 0.25
	_debounce.timeout.connect(render)
	add_child(_debounce)
	_stream_timer.wait_time = STREAM_INTERVAL
	_stream_timer.timeout.connect(_stream_step)
	add_child(_stream_timer)
	render()


## Renders the editor text in one go.
func render() -> Dictionary:
	_stream_timer.stop()
	_debounce.stop()
	streaming = false
	_use_library(editor.text)
	var result := view.set_program(editor.text)
	_report(result)
	return result


## Replays the editor text through push() in STREAM_CHUNK-character chunks.
func stream() -> void:
	_debounce.stop() # a pending as-you-type render would cut the stream short
	_use_library(editor.text)
	view.reset()
	_stream_text = editor.text
	_stream_at = 0
	streaming = true
	_stream_timer.start()


func _stream_step() -> void:
	if _stream_at >= _stream_text.length():
		_stream_timer.stop()
		streaming = false
		_report(view.end_stream())
		return
	view.push(_stream_text.substr(_stream_at, STREAM_CHUNK))
	_stream_at += STREAM_CHUNK
	info.text = "streaming · %d%%" % int(100.0 * _stream_at / maxi(_stream_text.length(), 1))


func _use_library(text: String) -> void:
	var found := detect_library(text)
	if found.is_empty(): found = "intelligent_ui"
	if found == library: return
	library = found
	view.reset()
	view.library_preset = found


func _report(result: Dictionary) -> void:
	var errors: Array = result.get("errors", [])
	var counted := 0
	for error in errors: if str(error.get("severity", "error")) != "warning": counted += 1
	info.text = "%s · %d statements · %s" % [LIBRARY_NAMES.get(library, library), (result.get("statements", []) as Array).size(),
		"no errors" if counted == 0 else "%d error%s" % [counted, "" if counted == 1 else "s"]]
	info.add_theme_color_override("font_color", Color("8fd3ef") if counted == 0 else Color("e0827d"))


## The bundled panel library whose spec knows the most component names in `text` (string literals
## ignored); "" when none match. Ties go to intelligent_ui, then default, then game.
static func detect_library(text: String) -> String:
	if _spec_names.is_empty():
		for id in ["intelligent_ui", "default", "game"]:
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(OpenUIComponentRegistry.LIBRARIES[id]))
			var names := {}
			if parsed is Dictionary:
				for name in (parsed as Dictionary).get("schema", {}).get("properties", {}): names[name] = true
			_spec_names[id] = names
	var strings := RegEx.create_from_string("\"(?:[^\"\\\\]|\\\\.)*\"?")
	var calls := RegEx.create_from_string("\\b([A-Z][A-Za-z0-9_]*)\\s*\\(")
	var used := {}
	for found in calls.search_all(strings.sub(text, "\"\"", true)): used[found.get_string(1)] = true
	var best := ""
	var best_score := 0
	for id in ["intelligent_ui", "default", "game"]:
		var score := 0
		for name in used: if (_spec_names[id] as Dictionary).has(name): score += 1
		if score > best_score:
			best = id
			best_score = score
	return best

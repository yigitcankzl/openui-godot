extends Control

## OpenUI's default component library (Stack, Tabs, Table, charts, Form fields, card blocks, ...)
## rendered by OpenUIView with `library_preset = "default"`. The program is hand-authored, not a
## model answer; "Replay stream" pushes it in small chunks through the same streaming path a live
## answer takes.

const PROGRAM := "res://examples/default_library/showcase.oui"

@onready var background: ColorRect = $Background
@onready var layout: VBoxContainer = $Margin/Layout
@onready var toggle: Button = $Margin/Layout/Header/ThemeToggle
@onready var replay: Button = $Margin/Layout/Header/Replay
@onready var status: Label = $Margin/Layout/Header/Status

var view := OpenUIView.new()
var _source := ""
var _offset := -1


func _ready() -> void:
	view.library_preset = "default"
	view.scroll_overflow = true
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(view)
	_source = FileAccess.get_file_as_string(PROGRAM)
	view.action.connect(func(event: Dictionary) -> void: status.text = "Action: %s" % str(event.get("humanFriendlyMessage", event.get("type", ""))))
	toggle.pressed.connect(_toggle_theme)
	replay.pressed.connect(func() -> void: view.reset(); _offset = 0)
	var result := view.set_program(_source)
	status.text = "%d statements · %d errors" % [result.get("statements", []).size(), result.get("errors", []).size()]
	_apply_colors(view.theme_preset)


func _process(_delta: float) -> void:
	if _offset < 0: return
	var chunk := _source.substr(_offset, 24)
	_offset += chunk.length()
	view.push(chunk)
	if _offset >= _source.length():
		_offset = -1
		var result := view.end_stream()
		status.text = "Streamed %d statements" % result.get("statements", []).size()


func _toggle_theme() -> void:
	var next := "parchment" if view.theme_preset == "default_dark" else "default_dark"
	view.set_theme_preset(next)
	toggle.text = "Use dark" if next == "parchment" else "Use parchment"
	_apply_colors(next)


func _apply_colors(preset: String) -> void:
	var palette := OpenUITheme.preset(preset)
	background.color = palette.background
	theme = palette.build()

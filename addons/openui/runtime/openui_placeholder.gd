@tool
class_name OpenUIPlaceholder
extends Control

## A sized shimmer that holds the slot of a child the streamed answer references but has not
## defined yet: after `root = Col([title, chart])` and before `chart = ...` arrives, `chart` is
## drawn as one of these in its place. OpenUIView adds one per missing reference while a stream
## runs, keeps it in the child's position, and frees it when the real node takes the slot (or at
## end_stream()). Colours and corner radius come from the view's OpenUITheme.

const META := "openui_placeholder"
const SWEEP_SECONDS := 1.3

## Size guesses from the reference name (models name refs after what they hold). Checked in
## order; the first rule whose word the name contains wins. x is the width in a row or grid.
const HINTS := [
	[["chart", "graph", "plot", "trend", "spark"], Vector2(220, 180)],
	[["table", "list", "rows", "log", "feed", "history"], Vector2(220, 140)],
	[["image", "img", "photo", "hero", "map", "gallery", "carousel"], Vector2(200, 160)],
	[["form", "fields"], Vector2(220, 160)],
	[["card", "kpi", "stat", "metric", "tile", "summary", "panel", "block"], Vector2(150, 88)],
	[["btn", "button", "cta", "save", "buy", "submit", "confirm", "cancel"], Vector2(110, 40)],
	[["title", "heading", "header", "head"], Vector2(200, 34)],
	[["input", "field", "select", "search", "slider", "toggle", "switch", "picker"], Vector2(180, 40)],
	[["badge", "tag", "chip", "pill", "icon"], Vector2(72, 26)],
	[["text", "desc", "note", "caption", "label", "body", "para", "intro", "msg", "copy"], Vector2(200, 26)],
]
const DEFAULT_HINT := Vector2(150, 56)

## The reference this placeholder stands for (e.g. "chart").
var ref_name := ""
var ui_theme: OpenUITheme
var animated := true
var _time := 0.0


func _init() -> void:
	set_meta(META, true)
	mouse_filter = MOUSE_FILTER_IGNORE
	focus_mode = FOCUS_NONE
	clip_contents = true
	size_flags_horizontal = SIZE_EXPAND_FILL


## `horizontal`: the host lays children out side by side (Row, Grid), so the hint's width applies.
func configure(reference: String, theme_value: OpenUITheme, horizontal: bool, motion: bool) -> void:
	if reference != ref_name: name = ("Pending_" + reference).validate_node_name()
	ref_name = reference
	ui_theme = theme_value
	animated = motion
	var hint := size_hint(reference)
	custom_minimum_size = Vector2(hint.x if horizontal else 0.0, hint.y)
	set_process(animated and is_inside_tree())
	queue_redraw()


static func size_hint(reference: String) -> Vector2:
	var lowered := reference.to_lower()
	for rule in HINTS:
		for word in rule[0]:
			if lowered.contains(word): return rule[1]
	return DEFAULT_HINT


func _enter_tree() -> void:
	set_process(animated)


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var palette := ui_theme if ui_theme != null else OpenUITheme.new()
	var rect := Rect2(Vector2.ZERO, size)
	var box := StyleBoxFlat.new()
	box.bg_color = palette.surface.lerp(palette.ink, 0.07)
	box.border_color = Color(palette.ink, 0.08)
	box.set_border_width_all(1)
	box.set_corner_radius_all(int(minf(palette.radius, size.y * 0.5)))
	draw_style_box(box, rect)
	# skeleton lines: a heading bar on tall slots, so a pending card reads as a card
	var line := Color(palette.ink, 0.07)
	if size.y >= 70.0:
		draw_rect(Rect2(14, 14, minf(size.x * 0.45, 180.0), 10), line)
		draw_rect(Rect2(14, 34, minf(size.x * 0.7, 260.0), 8), line)
	if not animated: return
	# the shimmer: a soft band sweeping left to right
	var band := maxf(size.x * 0.3, 48.0)
	var x := lerpf(-band, size.x + band, fmod(_time / SWEEP_SECONDS, 1.0))
	var glow := Color(palette.ink, 0.09)
	var clear := Color(palette.ink, 0.0)
	draw_polygon(
		PackedVector2Array([Vector2(x - band, 0), Vector2(x, 0), Vector2(x, size.y), Vector2(x - band, size.y)]),
		PackedColorArray([clear, glow, glow, clear]))
	draw_polygon(
		PackedVector2Array([Vector2(x, 0), Vector2(x + band, 0), Vector2(x + band, size.y), Vector2(x, size.y)]),
		PackedColorArray([glow, clear, clear, glow]))

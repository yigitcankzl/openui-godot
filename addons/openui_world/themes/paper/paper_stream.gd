extends OpenUIStreamView

## Paper: the answer is inked line by line on a ruled proof slip pasted beside the book. A pen
## nib writes the statement being parsed; each finished part gets a vermilion seal with its
## number, and the same number is circled in ink on the table where the part just folded up.

const KIT := preload("res://addons/openui/world3d/themes/paper/paper_kit.gd")

var _edge_top := PackedFloat32Array()
var _edge_bottom := PackedFloat32Array()


func _setup_style() -> void:
	var t := world_theme
	code_font = KIT.FONT_BODY
	head_font = t.bold_font() if t != null else KIT.FONT_BODY
	font_size = 13
	head_size = 10
	line_gap = 5.0
	gutter = 24.0
	padding = Rect2(14, 14, 14, 16)
	strip = Rect2(24, 190, 300, 404)
	title = "OpenUI Lang"
	var ink := KIT.color(t, "ink", KIT.INK)
	var accent := KIT.color(t, "accent", KIT.VERMILION)
	var muted := KIT.color(t, "muted", Color("6e665a"))
	colors = {
		"panel": KIT.color(t, "surface", KIT.PAPER), "ink": ink, "plain": Color(ink, 0.88), "muted": muted,
		"id": ink, "component": accent, "hostile": accent, "string": Color("5a4b36"), "state": muted,
		"action": muted, "accent": accent, "wash": Color(KIT.color(t, "paper_shadow", KIT.SHADOW_PAPER), 0.75),
		"rule": Color(ink, 0.09), "done_alpha": 0.74,
	}
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 64:
		_edge_top.append(rng.randf_range(-1.6, 1.6))
		_edge_bottom.append(rng.randf_range(-2.2, 2.2))


## The slip slides in from under the title strips, as if pulled out from the book.
func _reveal_rect(r: Rect2, t: float) -> Rect2:
	var eased := 1.0 - pow(1.0 - clampf(t, 0.0, 1.0), 3.0)
	return Rect2(r.position - Vector2((r.end.x + 40.0) * (1.0 - eased), 0.0), r.size)


func _slip(rect: Rect2) -> PackedVector2Array:
	var points := PackedVector2Array()
	var steps := 48
	for i in steps + 1:
		points.append(Vector2(lerpf(rect.position.x, rect.end.x, float(i) / steps), rect.position.y + _edge_top[i % _edge_top.size()]))
	for i in range(steps, -1, -1):
		points.append(Vector2(lerpf(rect.position.x, rect.end.x, float(i) / steps), rect.end.y + _edge_bottom[i % _edge_bottom.size()]))
	return points


func _draw_backing(rect: Rect2, _t: float) -> void:
	# a hard offset shadow, like every piece pasted on this page
	var shadow := _slip(Rect2(rect.position + Vector2(5, 6), rect.size))
	draw_colored_polygon(shadow, Color(0.06, 0.04, 0.02, 0.45))
	draw_colored_polygon(_slip(rect), _c("panel"))
	# ruled like a ledger: faint ink lines on the row pitch, a vermilion margin rule
	var line_h := _line_height()
	var top := rect.position.y + padding.position.y + _head().get_height(head_size) + 12.0 + line_h
	var y := top
	while y < rect.end.y - 6.0:
		draw_line(Vector2(rect.position.x + 6, y - 1.0), Vector2(rect.end.x - 6, y - 1.0), _c("rule"), 1.0)
		y += line_h
	var margin_x := rect.position.x + padding.position.x + gutter - 5.0
	draw_line(Vector2(margin_x, top - line_h - 4.0), Vector2(margin_x, rect.end.y - 3.0), Color(_c("accent"), 0.5), 1.0)
	draw_line(Vector2(margin_x + 2.5, top - line_h - 4.0), Vector2(margin_x + 2.5, rect.end.y - 3.0), Color(_c("accent"), 0.28), 1.0)


func _draw_header(inner: Rect2) -> float:
	var display := world_theme.font(true) if world_theme != null else KIT.FONT_DISPLAY
	var y := inner.position.y + display.get_ascent(19)
	draw_string(display, Vector2(inner.position.x, y), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, _c("ink"))
	draw_string(_head(), Vector2(inner.position.x, y - 1.0), _counter_text().to_upper(), HORIZONTAL_ALIGNMENT_RIGHT, inner.size.x, head_size, _c("muted"))
	var rule_y := inner.position.y + display.get_height(19) + 3.0
	draw_line(Vector2(inner.position.x, rule_y), Vector2(inner.end.x, rule_y), _c("ink"), 2.0)
	draw_line(Vector2(inner.position.x, rule_y + 3.5), Vector2(inner.end.x, rule_y + 3.5), _c("ink"), 1.0)
	return rule_y + 9.0


func _counter_text() -> String:
	var done := 0
	for entry in statements():
		if entry.done: done += 1
	if _streaming: return "inking · %d of %d" % [done, statements().size()]
	return "%d lines · %d parts" % [statements().size(), _numbers.size()]


func _draw_open_wash(rect: Rect2) -> void:
	# a pencil wash under the line being written, ragged at the ends
	var r := Rect2(rect.position + Vector2(gutter - 3.0, 0.0), rect.size - Vector2(gutter - 6.0, 2.0))
	draw_rect(r, _c("wash"))


func _draw_gutter(rect: Rect2, entry: Dictionary) -> void:
	var number := part_number(str(entry.id))
	var center := rect.position + Vector2(8.0, rect.size.y * 0.5 - 1.5)
	if number > 0:
		_seal(center, 7.5, number, 1.0)
	elif entry.done:
		# a small ink tick: written and checked
		var c := Color(_c("ink"), 0.55)
		draw_polyline(PackedVector2Array([center + Vector2(-3.5, 0.0), center + Vector2(-1.0, 2.8), center + Vector2(3.8, -3.2)]), c, 1.3, true)


func _seal(center: Vector2, radius: float, number: int, alpha: float) -> void:
	draw_circle(center, radius, Color(_c("accent"), alpha))
	draw_arc(center, radius - 1.6, 0.0, TAU, 24, Color(_c("panel"), 0.55 * alpha), 0.8, true)
	var font := _head()
	var size := 10 if radius < 9.0 else 12
	var w := font.get_string_size(str(number), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(font, center + Vector2(-w * 0.5, font.get_ascent(size) * 0.5 - 1.0), str(number), HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(_c("panel"), alpha))


## A steel pen nib, point down-left, writing at the end of the line.
func _draw_caret(at: Vector2, height: float) -> void:
	var bob := sin(_clock * 18.0) * 0.8
	var tip := at + Vector2(2.0, height - 1.0 + bob)
	var axis := Vector2(0.55, -1.0).normalized()
	var side := Vector2(-axis.y, axis.x)
	var length := 15.0
	var shoulder := tip + axis * length * 0.62
	var top := tip + axis * length
	var body := PackedVector2Array([tip, shoulder + side * 3.6, top + side * 2.6, top - side * 2.6, shoulder - side * 3.6])
	draw_colored_polygon(body, Color("3a3631"))
	draw_polyline(body + PackedVector2Array([tip]), _c("ink"), 1.0, true)
	draw_line(tip + axis * 1.5, tip + axis * length * 0.55, Color(_c("panel"), 0.8), 0.9, true)
	draw_circle(tip + axis * length * 0.58, 1.2, Color(_c("panel"), 0.85))
	# a wet dot of ink where the nib touches the paper
	draw_circle(tip + Vector2(-0.5, 0.5), 1.4, _c("ink"))


## Pencil dashes from the slip to the part, an ink ring drawn on the page round its foot (the
## stroke draws itself as the part folds up), the part's seal at the ring's shoulder.
func _draw_link(link: Dictionary, from: Vector2, target: Rect2, age: float) -> void:
	var alpha := _link_alpha(age)
	var foot: Vector2 = link.get("foot", target.get_center())
	var rx := clampf(target.size.x * 0.48, 34.0, 96.0)
	var radius := Vector2(rx, rx * 0.3)
	var start := from + Vector2(6.0, 0.0)
	var entry := foot + Vector2(-radius.x, 0.0)
	_dashes(start, entry, Color(_c("ink"), 0.55 * alpha), 1.3)
	var sweep := clampf(age / 0.3, 0.0, 1.0) * TAU * 1.08
	var points := PackedVector2Array()
	var steps := 56
	for i in steps + 1:
		var a := PI + sweep * float(i) / steps
		var wobble := 1.0 + 0.03 * sin(a * 3.0 + float(link.number))
		points.append(foot + Vector2(cos(a) * radius.x, sin(a) * radius.y) * wobble)
	if points.size() > 1: draw_polyline(points, Color(_c("accent"), 0.92 * alpha), 2.4, true)
	_seal(foot + Vector2(-radius.x - 4.0, -radius.y - 6.0), 10.0, int(link.number), alpha)


func _dashes(a: Vector2, b: Vector2, color: Color, width: float) -> void:
	var length := a.distance_to(b)
	if length < 1.0: return
	var dir := (b - a) / length
	var t := 0.0
	while t < length:
		draw_line(a + dir * t, a + dir * minf(t + 6.0, length), color, width, true)
		t += 10.0

extends OpenUIStreamView

## Dungeon: the answer is copied onto a candlelit scroll that unrolls at the table's edge. Part
## names are rubricated in red like a scribe's ledger, the line being copied glows in the candle
## light, and each finished part is pinned with a numbered wax seal on a red thread.

const PARCHMENT := Color(0.74, 0.65, 0.5)
const PARCHMENT_DARK := Color(0.47, 0.38, 0.27)
const INK := Color(0.17, 0.11, 0.07)
const RUBRIC := Color(0.56, 0.13, 0.08)
const WAX := Color(0.5, 0.09, 0.07)
const ROLL := Color(0.36, 0.25, 0.16)
const ROLL_HEIGHT := 13.0


func _setup_style() -> void:
	var t := world_theme
	code_font = t.font() if t != null else null
	head_font = t.bold_font() if t != null else null
	font_size = 14
	head_size = 11
	line_gap = 2.0
	gutter = 24.0
	padding = Rect2(18, 12 + ROLL_HEIGHT, 16, 10 + ROLL_HEIGHT)
	strip = Rect2(22, 150, 304, 448)
	title = "OpenUI Lang"
	colors = {
		"panel": PARCHMENT, "ink": INK, "plain": Color(INK, 0.92), "muted": Color(0.36, 0.27, 0.18),
		"id": INK, "component": RUBRIC, "hostile": RUBRIC, "string": Color(0.33, 0.24, 0.15),
		"state": Color(0.3, 0.27, 0.22), "action": Color(0.3, 0.27, 0.22), "accent": RUBRIC,
		"wash": Color(1.0, 0.78, 0.38, 0.32), "rule": Color(INK, 0.4), "done_alpha": 0.72,
	}


## Unrolls downward from the top roll.
func _reveal_rect(r: Rect2, t: float) -> Rect2:
	var eased := 1.0 - pow(1.0 - clampf(t, 0.0, 1.0), 2.4)
	return Rect2(r.position, Vector2(r.size.x, maxf(r.size.y * eased, ROLL_HEIGHT * 2.0)))


func _draw_backing(rect: Rect2, _t: float) -> void:
	var body := Rect2(rect.position + Vector2(0, ROLL_HEIGHT * 0.5), rect.size - Vector2(0, ROLL_HEIGHT))
	# candle glow spilling past the scroll's right edge
	for i in 5:
		var k := float(i) / 5.0
		draw_circle(Vector2(body.end.x - 30.0, body.position.y + 70.0), lerpf(150.0, 40.0, k), Color(1.0, 0.62, 0.25, 0.018))
	draw_rect(Rect2(body.position + Vector2(6, 8), body.size), Color(0, 0, 0, 0.45))
	# parchment: candle-lit at the top right, burnt darker toward the foot and edges
	var top_light := PARCHMENT.lerp(Color(1.0, 0.86, 0.6), 0.22)
	var points := PackedVector2Array([body.position, Vector2(body.end.x, body.position.y), body.end, Vector2(body.position.x, body.end.y)])
	draw_polygon(points, PackedColorArray([PARCHMENT, top_light, PARCHMENT_DARK, PARCHMENT_DARK.darkened(0.12)]))
	for i in 4:
		var inset := 1.0 + i * 2.0
		draw_rect(body.grow(-inset), Color(0.3, 0.18, 0.08, 0.13 - i * 0.025), false, 2.0)
	# rubricated margin rule
	var margin_x := body.position.x + padding.position.x + gutter - 6.0
	draw_line(Vector2(margin_x, body.position.y + 8.0), Vector2(margin_x, body.end.y - 8.0), Color(RUBRIC, 0.35), 1.0)
	_roll(Rect2(rect.position.x - 7.0, rect.position.y, rect.size.x + 14.0, ROLL_HEIGHT))
	_roll(Rect2(rect.position.x - 7.0, rect.end.y - ROLL_HEIGHT, rect.size.x + 14.0, ROLL_HEIGHT))


## A rolled end of the scroll: a shaded cylinder with turned knobs.
func _roll(r: Rect2) -> void:
	var bands := 6
	for i in bands:
		var k := float(i) / (bands - 1)
		var shade := ROLL.lightened(0.28 * (1.0 - absf(k - 0.35) * 2.0)).darkened(0.25 * k)
		draw_rect(Rect2(r.position.x, r.position.y + r.size.y * float(i) / bands, r.size.x, r.size.y / bands + 0.5), shade)
	for x in [r.position.x - 4.0, r.end.x + 4.0]:
		draw_circle(Vector2(x, r.get_center().y), r.size.y * 0.55, ROLL.darkened(0.35))
		draw_circle(Vector2(x - 1.0, r.get_center().y - 1.5), r.size.y * 0.22, ROLL.lightened(0.25))


func _draw_header(inner: Rect2) -> float:
	var display := world_theme.font(true) if world_theme != null else _head()
	var y := inner.position.y + display.get_ascent(21) + 2.0
	draw_string(display, Vector2(inner.position.x, y), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, RUBRIC)
	draw_string(_head(), Vector2(inner.position.x, y - 2.0), _counter_text(), HORIZONTAL_ALIGNMENT_RIGHT, inner.size.x, head_size, _c("muted"))
	var rule_y := y + 7.0
	# a scribe's flourish: a rule with a lozenge in its middle
	var mid := inner.position.x + inner.size.x * 0.5
	draw_line(Vector2(inner.position.x, rule_y), Vector2(mid - 6.0, rule_y), Color(INK, 0.55), 1.0)
	draw_line(Vector2(mid + 6.0, rule_y), Vector2(inner.end.x, rule_y), Color(INK, 0.55), 1.0)
	draw_colored_polygon(PackedVector2Array([Vector2(mid - 4.0, rule_y), Vector2(mid, rule_y - 3.0), Vector2(mid + 4.0, rule_y), Vector2(mid, rule_y + 3.0)]), RUBRIC)
	return rule_y + 7.0


func _counter_text() -> String:
	var done := 0
	for entry in statements():
		if entry.done: done += 1
	if _streaming: return "copying %d of %d" % [done, statements().size()]
	return "%d lines, %d pieces" % [statements().size(), _numbers.size()]


func _draw_open_wash(rect: Rect2) -> void:
	var r := Rect2(rect.position + Vector2(gutter - 4.0, -1.0), rect.size - Vector2(gutter - 8.0, 0.0))
	var flicker := 0.85 + 0.15 * sin(_clock * 9.0) * sin(_clock * 23.0 + 1.3)
	draw_rect(r, Color(_c("wash"), _c("wash").a * flicker))


func _draw_gutter(rect: Rect2, entry: Dictionary) -> void:
	var number := part_number(str(entry.id))
	var center := rect.position + Vector2(8.0, rect.size.y * 0.5 - 1.0)
	if number > 0:
		_seal(center, 7.5, number, 1.0)
	elif entry.done:
		draw_colored_polygon(PackedVector2Array([center + Vector2(-2.5, 0), center + Vector2(0, -2.5), center + Vector2(2.5, 0), center + Vector2(0, 2.5)]), Color(INK, 0.5))


## A wax seal: an uneven red disc, a pressed ring, the number in parchment.
func _seal(center: Vector2, radius: float, number: int, alpha: float) -> void:
	var blob := PackedVector2Array()
	for i in 14:
		var a := TAU * i / 14.0
		blob.append(center + Vector2(cos(a), sin(a)) * radius * (1.0 + 0.09 * sin(a * 5.0 + number)))
	draw_colored_polygon(blob, Color(WAX, alpha))
	draw_arc(center, radius * 0.7, 0.0, TAU, 20, Color(0.3, 0.03, 0.02, 0.6 * alpha), 1.0, true)
	draw_circle(center + Vector2(-radius * 0.35, -radius * 0.4), radius * 0.18, Color(1, 0.6, 0.5, 0.35 * alpha))
	var font := _head()
	var size := 10 if radius < 9.0 else 12
	var w := font.get_string_size(str(number), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(font, center + Vector2(-w * 0.5, font.get_ascent(size) * 0.5 - 1.5), str(number), HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(PARCHMENT.lightened(0.2), alpha))


## A drop of ink where the quill is copying.
func _draw_caret(at: Vector2, height: float) -> void:
	var tip := at + Vector2(3.0, height * 0.55)
	var pulse := 0.75 + 0.25 * sin(_clock * 7.0)
	draw_colored_polygon(PackedVector2Array([tip + Vector2(0, -5.0), tip + Vector2(3.0, 0.5), tip + Vector2(0, 3.5), tip + Vector2(-3.0, 0.5)]), Color(RUBRIC, pulse))


## A red thread sagging from the scroll to the piece, a seal pinned at its shoulder, a warm halo.
func _draw_link(link: Dictionary, from: Vector2, target: Rect2, age: float) -> void:
	var alpha := _link_alpha(age)
	var center := target.get_center()
	var pin := Vector2(target.position.x + target.size.x * 0.2, target.position.y + 4.0)
	for i in 4:
		draw_circle(center, maxf(target.size.x, target.size.y) * (0.75 - i * 0.12), Color(1.0, 0.62, 0.25, 0.035 * alpha))
	var start := from + Vector2(9.0, 0.0)
	var sag := 26.0 + start.distance_to(pin) * 0.08
	var thread := PackedVector2Array()
	var reach := clampf(age / 0.2, 0.0, 1.0)
	for i in 25:
		var t := float(i) / 24.0 * reach
		var p := start.lerp(pin, t) + Vector2(0, sin(t * PI) * sag)
		thread.append(p)
	draw_polyline(thread, Color(WAX.lightened(0.15), 0.85 * alpha), 1.6, true)
	if reach >= 1.0: _seal(pin, 10.5, int(link.number), alpha)

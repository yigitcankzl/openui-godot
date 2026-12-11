extends OpenUIStreamView

## Sci-fi: the answer is an uplink feed on a pane of the holo-table's glass. Packets of OpenUI
## Lang scroll in under a segment bar (one segment per statement); the statement being parsed
## carries a lit edge and a block cursor; each finished part is locked on where it scans in:
## corner brackets close on it (amber for hostiles) and its number tags the lock.

const KIT := preload("res://addons/openui/world3d/themes/scifi/scifi_kit.gd")
const CHAMFER := 14.0

var _bar_y := 0.0


func _setup_style() -> void:
	var t := world_theme
	code_font = KIT.FONT_MONO
	head_font = KIT.FONT_DISPLAY
	font_size = 12
	head_size = 13
	line_gap = 5.0
	gutter = 26.0
	padding = Rect2(16, 14, 14, 14)
	strip = Rect2(22, 168, 304, 430)
	title = "UPLINK // OPENUI LANG"
	var ice := KIT.ice(t)
	var cyan := KIT.cyan(t)
	colors = {
		"panel": Color(0.008, 0.024, 0.055, 0.88), "ink": ice, "plain": Color(ice, 0.86), "muted": KIT.color(t, "muted", KIT.MUTED),
		"id": cyan, "component": Color(ice, 1.0), "hostile": KIT.amber(t), "string": KIT.color(t, "success", Color("7cf0c8")),
		"state": Color("8fb4ff"), "action": Color("8fb4ff"), "accent": cyan, "wash": Color(cyan, 0.09),
		"rule": Color(cyan, 0.75), "done_alpha": 0.62,
	}


## Powers on like the table's projections: a bright line that opens to full height.
func _reveal_rect(r: Rect2, t: float) -> Rect2:
	var k := clampf(t, 0.0, 1.0)
	var h := r.size.y * (1.0 - pow(1.0 - k, 3.0))
	var w := r.size.x * clampf(k * 4.0, 0.0, 1.0)
	return Rect2(Vector2(r.position.x, r.get_center().y - h * 0.5), Vector2(w, maxf(h, 2.0)))


func _pane(rect: Rect2, c: float) -> PackedVector2Array:
	var p := rect.position
	var e := rect.end
	return PackedVector2Array([p + Vector2(c, 0), Vector2(e.x, p.y), Vector2(e.x, e.y - c), e - Vector2(c, 0), Vector2(p.x, e.y), p + Vector2(0, c)])


func _draw_backing(rect: Rect2, t: float) -> void:
	var c := minf(CHAMFER, rect.size.y * 0.5)
	var outline := _pane(rect, c)
	draw_colored_polygon(outline, _c("panel"))
	# glass: faint scanlines and a lit top edge
	var y := rect.position.y + 2.0
	while y < rect.end.y - 1.0:
		draw_line(Vector2(rect.position.x + 1.0, y), Vector2(rect.end.x - 1.0, y), Color(_c("accent"), 0.028), 1.0)
		y += 3.0
	var closed := outline.duplicate()
	closed.append(outline[0])
	draw_polyline(closed, Color(_c("rule"), 0.55 + 0.45 * clampf(t, 0.0, 1.0)), 1.0, true)
	draw_line(rect.position + Vector2(c, 0.5), rect.position + Vector2(minf(rect.size.x * 0.42, rect.size.x - 4.0), 0.5), _c("accent"), 3.0)
	# a hazard tick at the foot, like the console strip
	draw_line(Vector2(rect.end.x - c - 46.0, rect.end.y - 0.5), Vector2(rect.end.x - c - 6.0, rect.end.y - 0.5), Color(_c("hostile"), 0.8), 2.0)


func _draw_header(inner: Rect2) -> float:
	var font := _head()
	var y := inner.position.y + font.get_ascent(head_size)
	draw_string(font, Vector2(inner.position.x, y), title, HORIZONTAL_ALIGNMENT_LEFT, -1, head_size, _c("accent"))
	var y2 := y + 15.0
	draw_string(_font(), Vector2(inner.position.x, y2), _feed_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, _c("muted"))
	if _streaming and fmod(_clock, 0.6) < 0.38:
		draw_string(_font(), Vector2(inner.position.x, y2), "RX ●", HORIZONTAL_ALIGNMENT_RIGHT, inner.size.x, 10, _c("hostile"))
	elif not _streaming:
		draw_string(_font(), Vector2(inner.position.x, y2), "EOT", HORIZONTAL_ALIGNMENT_RIGHT, inner.size.x, 10, _c("accent"))
	# one segment per statement: lit when parsed, the open one blinking
	var bar_y := y2 + 9.0
	var entries := statements()
	var n := maxi(entries.size(), 1)
	var gap := 2.0
	var seg := clampf((inner.size.x - gap * (n - 1)) / n, 3.0, 26.0)
	var x := inner.position.x
	for entry in entries:
		var color := Color(_c("accent"), 0.18)
		if entry.done: color = _c("hostile") if str(entry.type) == "Enemy" else Color(_c("accent"), 0.9 if entry.kind == "part" else 0.5)
		elif entry.open: color = Color(_c("ink"), 0.9 if fmod(_clock, 0.3) < 0.15 else 0.4)
		draw_rect(Rect2(x, bar_y, seg, 3.0), color)
		x += seg + gap
		if x > inner.end.x: break
	return bar_y + 13.0


func _feed_text() -> String:
	var done := 0
	for entry in statements():
		if entry.done: done += 1
	var size := _source.to_utf8_buffer().size()
	return "%s B · STMT %02d/%02d · OBJ %02d" % [_bytes(size), done, statements().size(), _numbers.size()]


func _bytes(size: int) -> String:
	return "%.1fK" % (size / 1024.0) if size >= 1024 else str(size)


func _draw_more(rect: Rect2, hidden: int) -> void:
	draw_string(_font(), Vector2(rect.position.x + gutter, rect.position.y + _font().get_ascent(font_size)), "▲ %d EARLIER" % hidden, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(_c("muted"), 0.8))


func _draw_open_wash(rect: Rect2) -> void:
	var r := Rect2(rect.position + Vector2(gutter - 6.0, 0.0), rect.size - Vector2(gutter - 10.0, 2.0))
	draw_rect(r, _c("wash"))
	draw_rect(Rect2(r.position, Vector2(2.0, r.size.y)), _c("accent"))


func _draw_gutter(rect: Rect2, entry: Dictionary) -> void:
	var number := part_number(str(entry.id))
	var mid := rect.position.y + rect.size.y * 0.5 - 1.0
	if number > 0:
		var hostile := str(entry.type) == "Enemy"
		var color := _c("hostile") if hostile else _c("accent")
		var box := Rect2(rect.position.x, mid - 7.0, 20.0, 13.0)
		draw_rect(box, Color(color, 0.16))
		draw_rect(box, color, false, 1.0)
		draw_string(_font(), Vector2(box.position.x + 2.5, box.position.y + 10.0), "%02d" % number, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, color)
	elif entry.done:
		draw_string(_font(), Vector2(rect.position.x + 6.0, mid + 4.0), "›", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(_c("muted"), 0.8))


func _draw_caret(at: Vector2, height: float) -> void:
	if fmod(_clock, 0.5) > 0.3: return
	draw_rect(Rect2(at + Vector2(1, 1), Vector2(7, height - 1)), _c("accent"))


## A lock-on: brackets close on the part as it scans in, a routed line back to its row.
func _draw_link(link: Dictionary, from: Vector2, target: Rect2, age: float) -> void:
	var alpha := _link_alpha(age)
	var part := link.part as Node3D
	var hostile := is_instance_valid(part) and str(part.get_meta("openui_type", "")) == "Enemy"
	var color := _c("hostile") if hostile else _c("accent")
	var close := 1.0 - pow(1.0 - clampf(age / 0.22, 0.0, 1.0), 2.0)
	var r := target.grow(lerpf(22.0, 6.0, close))
	var arm := clampf(minf(r.size.x, r.size.y) * 0.22, 8.0, 22.0)
	var c := Color(color, alpha)
	for corner in [[r.position, Vector2(1, 0), Vector2(0, 1)], [Vector2(r.end.x, r.position.y), Vector2(-1, 0), Vector2(0, 1)], [r.end, Vector2(-1, 0), Vector2(0, -1)], [Vector2(r.position.x, r.end.y), Vector2(1, 0), Vector2(0, -1)]]:
		var p: Vector2 = corner[0]
		draw_polyline(PackedVector2Array([p + corner[1] * arm, p, p + corner[2] * arm]), c, 2.0)
	# routed trace: out of the pane, then straight to the lock's near side
	var knee := Vector2(from.x + 16.0, from.y)
	var end := Vector2(r.position.x, clampf(from.y, r.position.y + arm, r.end.y - arm))
	draw_polyline(PackedVector2Array([from, knee, end]), Color(color, 0.55 * alpha), 1.0, true)
	draw_circle(from, 2.2, c)
	# the lock's tag
	var tag := "%02d %s" % [int(link.number), str(link.id).to_upper()]
	var font := _font()
	var w := font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 10.0
	var tag_rect := Rect2(r.position + Vector2(0, -17), Vector2(w, 14))
	draw_rect(tag_rect, Color(0.008, 0.024, 0.055, 0.85 * alpha))
	draw_rect(Rect2(tag_rect.position, Vector2(3, tag_rect.size.y)), c)
	draw_string(font, tag_rect.position + Vector2(7, 11), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(_c("ink"), alpha))

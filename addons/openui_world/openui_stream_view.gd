class_name OpenUIStreamView
extends Control

## The incoming OpenUI Lang, shown the way the active world theme would show it: a theme returns
## one of these (or a subclass) from `OpenUIWorldTheme.make_stream_view()`. It reads the view's
## real stream (`chunk_pushed`, `statement_completed`, `source_changed`, `stream_finished`), so
## nothing here is scripted: each line appears as the model writes it, the statement being parsed
## is highlighted, and every completed statement that spawned a world part flashes a numbered
## marker linked to that part on screen.
##
## The strip lives in a 1280x720 reference frame (`strip`) and scales with the viewport. A host
## that wants the strip never to cover the parts reads `occupied_rect()` and `room()` and moves
## its camera (the adventure does). Subclasses override the `_draw_*` hooks for their own look;
## the base class draws a plain panel from the theme palette, so any theme gets a usable strip.

signal linked(statement_id: String, part: Node3D)

const REFERENCE_HEIGHT := 720.0
## Statement types that never become a part the player sees on the table.
const DATA_TYPES := ["Query", "Mutation", "Action"]
const FRAME_TYPES := ["Area", "CameraFocus", "Say", "Counter", "Shelf", "Board", "Table"]

var view: Node
var world_theme: OpenUIWorldTheme
## Where the strip sits, in the 720p reference frame.
var strip := Rect2(22, 186, 304, 408)
## Inner padding of the strip (left, top, right, bottom).
var padding := Rect2(16, 12, 14, 12)
var code_font: Font
var head_font: Font
var font_size := 13
var head_size := 12
var line_gap := 4.0
var gutter := 22.0
## How long a completed part keeps its link on screen.
var link_seconds := 1.8
## Seconds the strip stays up after the answer finished, then it tucks away (0 = stays).
var linger_seconds := 7.0
## The strip grows with the answer: never shorter than this (reference pixels), never taller
## than `strip`.
var min_height := 120.0
var title := "OPENUI LANG"
## Token colours: plain, id, component, string, state, action, number; plus ink, muted, accent,
## hostile, wash (behind the statement being parsed) and panel.
var colors: Dictionary = {}

var _source := ""
var _completed: Dictionary = {}
var _numbers: Dictionary = {}       # statement id -> 1-based number of the part it spawned
var _links: Array[Dictionary] = []  # {id, part, number, born}
var _row_anchor: Dictionary = {}    # statement id -> Vector2 (reference frame), the row's right edge
var _streaming := false
var _shown := false
var _clock := 0.0
var _finished_at := -1.0
var _reveal := 0.0
var _chunk_times: Array[Vector2] = []  # (clock, source length after the chunk)
var _cache_source := ""
var _cache_valid := false
var _cache_statements: Array[Dictionary] = []
var _header_h := 40.0
var _height := 0.0


func _init() -> void:
	name = "OpenUIStreamView"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_meta("openui_theme_skip", true)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_setup_style()


## Connects to a world view (or any node with the same signals) and shows what it holds now.
func attach(target_view: Node) -> OpenUIStreamView:
	detach()
	view = target_view
	if view == null: return self
	view.chunk_pushed.connect(_on_chunk)
	view.statement_completed.connect(_on_statement_completed)
	view.source_changed.connect(_on_source_changed)
	if view.has_signal("stream_finished"): view.stream_finished.connect(_on_stream_finished)
	return self


func detach() -> void:
	if view == null or not is_instance_valid(view): return
	if view.chunk_pushed.is_connected(_on_chunk): view.chunk_pushed.disconnect(_on_chunk)
	if view.statement_completed.is_connected(_on_statement_completed): view.statement_completed.disconnect(_on_statement_completed)
	if view.source_changed.is_connected(_on_source_changed): view.source_changed.disconnect(_on_source_changed)
	if view.has_signal("stream_finished") and view.stream_finished.is_connected(_on_stream_finished): view.stream_finished.disconnect(_on_stream_finished)
	view = null


## Takes over another stream view's state (the host swaps views when the theme changes).
func adopt(other: OpenUIStreamView) -> void:
	if other == null: return
	_source = other._source
	_completed = other._completed.duplicate()
	_cache_valid = false
	_numbers = other._numbers.duplicate()
	_streaming = other._streaming
	_shown = other._shown
	_finished_at = other._finished_at - other._clock if other._finished_at >= 0.0 else -1.0
	_clock = 0.0
	_reveal = other._reveal
	_chunk_times.clear()
	queue_redraw()


# ------------------------------------------------------------------ public state

## True while the strip is on screen (streaming, or lingering after the answer).
func is_showing() -> bool:
	return _reveal > 0.01


## 0..1: how much room the host should make for the strip right now.
func room() -> float:
	return _reveal


## The strip's rect in viewport pixels, or an empty Rect2 when it is tucked away.
func occupied_rect() -> Rect2:
	if not is_showing(): return Rect2()
	var s := _scale()
	var r := _reveal_rect(_fitted(), _reveal)
	return Rect2(r.position * s, r.size * s)


## The strip's rect when fully shown at its current height, in viewport pixels.
func strip_rect() -> Rect2:
	var s := _scale()
	var r := _fitted()
	return Rect2(r.position * s, r.size * s)


## The strip at the height its content needs now (eased), in the reference frame.
func _fitted() -> Rect2:
	var h := _height if _height > 0.0 else _content_height()
	return Rect2(strip.position, Vector2(strip.size.x, h))


func _content_height() -> float:
	var area := Rect2(0, 0, strip.size.x - padding.position.x - padding.size.x, 10000.0)
	var rows := 0.0
	for row in _rows_layout(area): rows += float(row.height)
	return clampf(padding.position.y + _header_h + rows + padding.size.y + 4.0, min_height, strip.size.y)


func is_streaming() -> bool:
	return _streaming


## Statements of the program so far: [{id, type, text, done, open, kind}]. kind is "part"
## (a world part), "frame" (Area, CameraFocus, Say...), "data" (Query/Mutation/Action) or "value".
func statements() -> Array[Dictionary]:
	if _cache_valid and _cache_source == _source: return _cache_statements
	_cache_valid = true
	_cache_source = _source
	_cache_statements = split_statements(_source)
	var last_open := -1
	for i in _cache_statements.size():
		var entry := _cache_statements[i]
		entry.done = _completed.has(str(entry.id))
		if not entry.done: last_open = i
	for i in _cache_statements.size():
		_cache_statements[i].open = _streaming and i == last_open
	return _cache_statements


## Links on screen now: [{id, part, number, born}].
func active_links() -> Array[Dictionary]:
	return _links


## The number a part statement got when it completed (1-based), 0 if none.
func part_number(statement_id: String) -> int:
	return int(_numbers.get(statement_id, 0))


static func split_statements(source: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var head := RegEx.create_from_string("^\\s*([A-Za-z_$][A-Za-z0-9_$]*)\\s*=\\s*([A-Za-z_][A-Za-z0-9_]*)?\\s*(\\()?")
	for raw in source.split("\n"):
		var line := str(raw).strip_edges()
		if line.is_empty() or line.begins_with("#") or line.begins_with("//"): continue
		var match := head.search(line)
		if match != null:
			var type_name := match.get_string(2) if not match.get_string(3).is_empty() else ""
			out.append({"id": match.get_string(1), "type": type_name, "text": line, "kind": _kind_of(type_name)})
		elif not out.is_empty():
			out[-1].text = str(out[-1].text) + " " + line
	return out


static func _kind_of(type_name: String) -> String:
	if type_name.is_empty(): return "value"
	if DATA_TYPES.has(type_name): return "data"
	if FRAME_TYPES.has(type_name): return "frame"
	return "part"


## Screen rect (viewport pixels) of everything visible a part draws: its geometry and labels.
## Theme skins count; meshes a skin hid through render layers do not.
static func part_screen_rect(part: Node3D, camera: Camera3D) -> Rect2:
	if part == null or camera == null or not part.is_visible_in_tree(): return Rect2()
	# a Window lives on the screen, not in the scene
	if part.has_method("screen_rect"): return part.call("screen_rect")
	var have := false
	var lo := Vector2.ZERO
	var hi := Vector2.ZERO
	var nodes: Array[Node] = [part]
	nodes.append_array(part.find_children("*", "GeometryInstance3D", true, false))
	for node in nodes:
		var geometry := node as GeometryInstance3D
		if geometry == null or not geometry.is_visible_in_tree() or (geometry.layers & camera.cull_mask) == 0: continue
		# smoke and sparks have loose visibility boxes, not a shape the player reads as the part
		if geometry is GPUParticles3D or geometry is CPUParticles3D: continue
		var box := geometry.get_aabb()
		if box.size == Vector3.ZERO or box.size.length() > 6.0: continue
		var xf := geometry.global_transform
		var corners: Array[Vector3] = []
		if geometry is Label3D and (geometry as Label3D).billboard != BaseMaterial3D.BILLBOARD_DISABLED:
			# a billboard's AABB is padded into a cube so it culls from any side; measure the text
			# itself, facing the camera
			var label := geometry as Label3D
			var font := label.font if label.font != null else ThemeDB.fallback_font
			var half := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size) * label.pixel_size * 0.5 * xf.basis.get_scale().x
			var across := camera.global_basis.x * half.x
			var up := (camera.global_basis.y if label.billboard == BaseMaterial3D.BILLBOARD_ENABLED else Vector3.UP) * half.y
			var centre := xf.origin + xf.basis * (Vector3(label.offset.x, label.offset.y, 0.0) * label.pixel_size)
			corners = [centre - across - up, centre + across - up, centre - across + up, centre + across + up]
		else:
			for i in 8: corners.append(xf * box.get_endpoint(i))
		for corner in corners:
			if camera.is_position_behind(corner): continue
			var p := camera.unproject_position(corner)
			if not have:
				lo = p
				hi = p
				have = true
			else:
				lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
				hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	return Rect2(lo, hi - lo) if have else Rect2()


## Screen rects of every visible part a world view holds (frames like Area and Say excluded).
static func scene_part_rects(world_view: Node, camera: Camera3D) -> Dictionary:
	var out := {}
	if world_view == null or camera == null: return out
	var nodes: Variant = world_view.get("_nodes")
	if not nodes is Dictionary: return out
	for key in nodes:
		# a replaced scene's parts are freed while they fold away; casting a freed object errors
		if not is_instance_valid(nodes[key]): continue
		var part := nodes[key] as Node3D
		if part == null: continue
		if FRAME_TYPES.has(str(part.get_meta("openui_type", ""))) or part.has_method("screen_rect"): continue
		var rect := part_screen_rect(part, camera)
		if rect.size.x > 0.0 and rect.size.y > 0.0: out[str(key)] = rect
	return out


# ------------------------------------------------------------------ stream signals

func _on_source_changed(text: String) -> void:
	_cache_valid = false
	if text.is_empty():
		# push() starts a new stream with an empty source
		_source = ""
		_completed.clear()
		_numbers.clear()
		_links.clear()
		_chunk_times.clear()
		_streaming = true
		_shown = true
		_finished_at = -1.0
	else:
		# a whole program set at once (hand-authored, or edited): nothing is streaming
		_source = text
		_streaming = false
		_shown = false
	queue_redraw()


func _on_chunk(text: String) -> void:
	if not _streaming:
		_on_source_changed("")
	_source += text
	_chunk_times.append(Vector2(_clock, _source.length()))
	if _chunk_times.size() > 64: _chunk_times.pop_front()
	queue_redraw()


func _on_statement_completed(id: String) -> void:
	_completed[id] = true
	_cache_valid = false
	if not _shown: return
	var part: Node3D = view.call("statement_node", id) as Node3D if view != null and view.has_method("statement_node") else null
	# a Window is its own on-screen marker; a line across the scene to it would only add clutter
	if part != null and is_instance_valid(part) and not FRAME_TYPES.has(str(part.get_meta("openui_type", ""))) and not part.has_method("screen_rect"):
		if not _numbers.has(id): _numbers[id] = _numbers.size() + 1
		_links.append({"id": id, "part": part, "number": int(_numbers[id]), "born": _clock})
		linked.emit(id, part)
	queue_redraw()


func _on_stream_finished() -> void:
	_streaming = false
	_finished_at = _clock
	_cache_valid = false
	queue_redraw()


# ------------------------------------------------------------------ frame

func _process(delta: float) -> void:
	_clock += delta
	var want := 1.0 if _shown else 0.0
	if _shown and not _streaming and linger_seconds > 0.0 and _finished_at >= 0.0 and _clock - _finished_at > linger_seconds: want = 0.0
	var before := _reveal
	var target_h := _content_height()
	var before_h := _height
	_height = target_h if _height <= 0.0 or _reveal <= 0.0 else move_toward(_height, target_h, delta * 900.0)
	_reveal = move_toward(_reveal, want, delta / _reveal_time(want > _reveal))
	var keep: Array[Dictionary] = []
	for link in _links:
		if is_instance_valid(link.part) and _clock - float(link.born) < link_seconds: keep.append(link)
	var links_changed := keep.size() != _links.size()
	_links = keep
	if _reveal > 0.0 or before != _reveal or links_changed or before_h != _height: queue_redraw()


func _reveal_time(showing: bool) -> float:
	return 0.35 if showing else 0.5


func _scale() -> float:
	var height := get_viewport_rect().size.y if is_inside_tree() else REFERENCE_HEIGHT
	return maxf(height, 1.0) / REFERENCE_HEIGHT


func _draw() -> void:
	if _reveal <= 0.001: return
	var s := _scale()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(s, s))
	var rect := _reveal_rect(_fitted(), _reveal)
	_draw_backing(rect, _reveal)
	var inner := Rect2(rect.position + padding.position, rect.size - padding.position - padding.size)
	if inner.size.y < 4.0 or inner.size.x < 4.0:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	var y := _draw_header(inner)
	_header_h = y - inner.position.y
	_draw_rows(Rect2(inner.position.x, y, inner.size.x, inner.end.y - y))
	_draw_links(s)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Where the strip is drawn at reveal t (0 hidden, 1 shown). Default: it slides in from the left.
func _reveal_rect(r: Rect2, t: float) -> Rect2:
	var eased := 1.0 - pow(1.0 - clampf(t, 0.0, 1.0), 3.0)
	return Rect2(r.position - Vector2((r.end.x + 30.0) * (1.0 - eased), 0.0), r.size)


func _line_height() -> float:
	return _font().get_height(font_size) + line_gap


func _font() -> Font:
	return code_font if code_font != null else ThemeDB.fallback_font


func _head() -> Font:
	return head_font if head_font != null else _font()


func _c(key: String, fallback := Color.WHITE) -> Color:
	var value: Variant = colors.get(key)
	return value as Color if value is Color else fallback


func _rows_layout(area: Rect2) -> Array[Dictionary]:
	var line_h := _line_height()
	var text_w := area.size.x - gutter
	var rows: Array[Dictionary] = []
	for entry in statements():
		var tokens := OpenUIXRay.tokenize_source(str(entry.text))
		var lines: Array = _wrap(tokens, text_w) if entry.open else [_truncate(tokens, text_w)]
		if entry.open and lines.size() > 5: lines = lines.slice(lines.size() - 5)
		rows.append({"entry": entry, "lines": lines, "height": line_h * lines.size() + (4.0 if entry.open else 0.0)})
	return rows


func _draw_rows(area: Rect2) -> void:
	_row_anchor.clear()
	var rows := _rows_layout(area)
	var total := 0.0
	var first := rows.size()
	var room_h := area.size.y
	# newest rows win: drop the oldest when the answer is taller than the strip
	for i in range(rows.size() - 1, -1, -1):
		var h := float(rows[i].height)
		if total + h > room_h - (_line_height() if i > 0 else 0.0): break
		total += h
		first = i
	var y := area.position.y
	if first > 0:
		_draw_more(Rect2(area.position.x, y, area.size.x, _line_height()), first)
		y += _line_height()
	for i in range(first, rows.size()):
		var row := rows[i]
		var entry: Dictionary = row.entry
		var row_rect := Rect2(area.position.x, y, area.size.x, float(row.height))
		_draw_row(row_rect, entry, row.lines)
		_row_anchor[str(entry.id)] = Vector2(row_rect.end.x + padding.size.x, row_rect.position.y + _line_height() * 0.5)
		y += float(row.height)


func _draw_row(rect: Rect2, entry: Dictionary, lines: Array) -> void:
	if entry.open: _draw_open_wash(rect)
	_draw_gutter(Rect2(rect.position, Vector2(gutter, _line_height())), entry)
	var line_h := _line_height()
	var font := _font()
	var ascent := font.get_ascent(font_size)
	var x0 := rect.position.x + gutter
	var y := rect.position.y + (2.0 if entry.open else 0.0)
	var fresh := _fresh_chars() if entry.open else 0
	var remaining := 0
	if fresh > 0:
		for line in lines:
			for token in line: remaining += str(token.text).length()
	var caret := Vector2(x0, y)
	for line in lines:
		var x := x0
		for token in line:
			var text := str(token.text)
			var color := _token_color(token, entry)
			if fresh > 0 and remaining - text.length() < fresh:
				# the newest characters are still wet: draw them one by one, fading in
				for ch in text:
					var age := float(remaining) / float(maxi(fresh, 1))
					draw_string(font, Vector2(x, y + ascent), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(color, color.a * clampf(0.35 + 0.65 * age, 0.0, 1.0)) if remaining <= fresh else color)
					x += font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
					remaining -= 1
			else:
				draw_string(font, Vector2(x, y + ascent), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
				x += font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
				remaining -= text.length()
		caret = Vector2(x, y)
		y += line_h
	if entry.open: _draw_caret(caret, line_h - line_gap)


## Characters that arrived in the last quarter second (the open line inks them in).
func _fresh_chars() -> int:
	if _chunk_times.is_empty(): return 0
	var since := 0
	for i in range(_chunk_times.size() - 1, -1, -1):
		if _clock - _chunk_times[i].x > 0.25:
			since = int(_chunk_times[i].y)
			break
	return clampi(_source.length() - since, 0, 40)


func _token_color(token: Dictionary, entry: Dictionary) -> Color:
	var kind := str(token.kind)
	var color := _c("plain", _c("ink"))
	match kind:
		"id": color = _c("id", color)
		"component":
			color = _c("component", color)
			if str(token.text) == "Enemy": color = _c("hostile", color)
		"string": color = _c("string", color)
		"state": color = _c("state", color)
		"action": color = _c("action", color)
	if entry.done and not entry.open: color = Color(color, color.a * float(colors.get("done_alpha", 0.78)))
	return color


func _wrap(tokens: Array, width: float) -> Array:
	var font := _font()
	var lines: Array = [[]]
	var x := 0.0
	for token in tokens:
		var text := str(token.text)
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		if x + w <= width or (x == 0.0 and w <= width):
			lines[-1].append(token)
			x += w
			continue
		if text.strip_edges().is_empty():
			lines.append([])
			x = 0.0
			continue
		if w <= width:
			lines.append([token])
			x = w
			continue
		# a token longer than the line (a long string): break it by characters
		var piece := ""
		for ch in text:
			var cw := font.get_string_size(piece + ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			if x + cw > width and not piece.is_empty():
				var part: Dictionary = token.duplicate()
				part.text = piece
				lines[-1].append(part)
				lines.append([])
				x = 0.0
				piece = ch
			else:
				piece += ch
		if not piece.is_empty():
			var rest: Dictionary = token.duplicate()
			rest.text = piece
			lines[-1].append(rest)
			x += font.get_string_size(piece, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	return lines


func _truncate(tokens: Array, width: float) -> Array:
	var font := _font()
	var out: Array = []
	var x := 0.0
	var ellipsis := font.get_string_size("…", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	for token in tokens:
		var text := str(token.text)
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		if x + w <= width - ellipsis:
			out.append(token)
			x += w
			continue
		var piece := ""
		for ch in text:
			if x + font.get_string_size(piece + ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width - ellipsis: break
			piece += ch
		var cut: Dictionary = token.duplicate()
		cut.text = piece.rstrip(" ") + "…"
		out.append(cut)
		return out
	return out


func _draw_links(s: float) -> void:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null: return
	# parts hidden behind a docked Window get no link drawn over the window's cards
	var covers: Array[Rect2] = []
	for node in (view.get("_nodes") as Dictionary).values() if view != null and view.get("_nodes") is Dictionary else []:
		if is_instance_valid(node) and (node as Node).has_method("screen_rect"): covers.append((node as Node).call("screen_rect"))
	for link in _links:
		var part := link.part as Node3D
		var target := part_screen_rect(part, camera)
		if covers.any(func(r: Rect2) -> bool: return r.has_point(target.get_center())): continue
		if target.size == Vector2.ZERO:
			if not camera.is_position_behind(part.global_position): target = Rect2(camera.unproject_position(part.global_position), Vector2.ZERO)
			else: continue
		target = Rect2(target.position / s, target.size / s)
		link["foot"] = camera.unproject_position(part.global_position) / s if not camera.is_position_behind(part.global_position) else target.get_center()
		var from: Vector2 = _row_anchor.get(str(link.id), Vector2(strip.end.x, strip.position.y + 24.0))
		var age := clampf((_clock - float(link.born)) / link_seconds, 0.0, 1.0)
		_draw_link(link, from, target, age)


# ------------------------------------------------------------------ look (override these)

## Fonts, colours, strip rect and padding. Called once from _ready.
func _setup_style() -> void:
	var t := world_theme
	if t == null: return
	code_font = t.font()
	head_font = t.bold_font()
	var ink := t.overlay_ink()
	colors = {
		"panel": t.hud_panel(), "ink": ink, "plain": Color(ink, 0.9), "muted": t.color("muted"),
		"id": t.color("accent"), "component": ink, "string": t.color("success", ink), "state": t.color("muted"),
		"action": t.color("muted"), "hostile": t.color("danger"), "accent": t.color("accent"),
		"wash": Color(t.color("accent"), 0.14), "rule": t.palette.get("hud_border", t.color("outline")),
	}


func _draw_backing(rect: Rect2, _t: float) -> void:
	draw_rect(rect, _c("panel", Color(0, 0, 0, 0.8)))
	draw_rect(rect, _c("rule", Color(1, 1, 1, 0.3)), false, 1.0)


## Draws the title and counters; returns the y where rows start.
func _draw_header(inner: Rect2) -> float:
	var font := _head()
	var y := inner.position.y + font.get_ascent(head_size)
	draw_string(font, Vector2(inner.position.x, y), title, HORIZONTAL_ALIGNMENT_LEFT, -1, head_size, _c("accent"))
	draw_string(font, Vector2(inner.position.x, y), _counter_text(), HORIZONTAL_ALIGNMENT_RIGHT, inner.size.x, head_size, _c("muted"))
	var rule_y := inner.position.y + font.get_height(head_size) + 5.0
	draw_line(Vector2(inner.position.x, rule_y), Vector2(inner.end.x, rule_y), Color(_c("muted"), 0.5), 1.0)
	return rule_y + 7.0


func _counter_text() -> String:
	var done := 0
	var parts := 0
	for entry in statements():
		if entry.done: done += 1
	parts = _numbers.size()
	return "%d / %d  ·  %d parts" % [done, statements().size(), parts] if _streaming else "%d statements  ·  %d parts" % [statements().size(), parts]


func _draw_more(rect: Rect2, hidden: int) -> void:
	var font := _font()
	draw_string(font, Vector2(rect.position.x + gutter, rect.position.y + font.get_ascent(font_size)), "+ %d earlier" % hidden, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size - 1, Color(_c("muted"), 0.8))


func _draw_open_wash(rect: Rect2) -> void:
	draw_rect(Rect2(rect.position - Vector2(4, 1), rect.size + Vector2(8, 0)), _c("wash", Color(1, 1, 1, 0.08)))


## The mark left of a row: the part's number once it spawned, a dot for data and frames.
func _draw_gutter(rect: Rect2, entry: Dictionary) -> void:
	var number := part_number(str(entry.id))
	var center := rect.position + Vector2(7.0, rect.size.y * 0.5 - 1.0)
	if number > 0:
		draw_circle(center, 7.0, _c("accent"))
		draw_string(_head(), center + Vector2(-6.0, 4.0), str(number), HORIZONTAL_ALIGNMENT_CENTER, 12.0, 10, _c("panel", Color.BLACK))
	elif entry.done:
		draw_circle(center, 2.0, Color(_c("muted"), 0.8))


func _draw_caret(at: Vector2, height: float) -> void:
	if fmod(_clock, 0.84) > 0.42: return
	draw_rect(Rect2(at + Vector2(1, 1), Vector2(7, height - 2)), _c("accent"))


## One completed part: a line from its row to the part and a marker on it. age runs 0..1.
func _draw_link(link: Dictionary, from: Vector2, target: Rect2, age: float) -> void:
	var alpha := _link_alpha(age)
	var to := Vector2(target.position.x, target.get_center().y)
	draw_line(from, to, Color(_c("accent"), 0.7 * alpha), 1.5)
	draw_rect(target.grow(6.0), Color(_c("accent"), alpha), false, 1.5)
	_draw_number_badge(target.position + Vector2(-2, -2), int(link.number), alpha)


func _draw_number_badge(at: Vector2, number: int, alpha: float) -> void:
	draw_circle(at, 9.0, Color(_c("accent"), alpha))
	draw_string(_head(), at + Vector2(-8.0, 4.5), str(number), HORIZONTAL_ALIGNMENT_CENTER, 16.0, 12, Color(_c("panel", Color.BLACK), alpha))


func _link_alpha(age: float) -> float:
	return clampf(age / 0.08, 0.0, 1.0) * clampf((1.0 - age) / 0.3, 0.0, 1.0)

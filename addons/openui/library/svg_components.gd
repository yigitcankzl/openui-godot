class_name OpenUISvgComponents
extends RefCounted


class SvgControl:
	extends Control
	var props: Dictionary = {}
	var palette := OpenUITheme.new()
	func _init() -> void: custom_minimum_size = Vector2(240, 180); mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var box: Array[float] = OpenUISvgComponents._numbers(str(props.get("viewBox", "0 0 100 100"))); if box.size() < 4: box = [0.0, 0.0, 100.0, 100.0]
		var scale_value := minf(size.x / maxf(0.001, box[2]), size.y / maxf(0.001, box[3])); var offset := (size - Vector2(box[2], box[3]) * scale_value) * 0.5
		var transform := Transform2D(0, Vector2(scale_value, scale_value), 0, offset - Vector2(box[0], box[1]) * scale_value)
		for child in get_children():
			if child is SvgNode: _draw_node(child, transform, 1.0)
	func _draw_node(node: SvgNode, transform: Transform2D, inherited_opacity: float) -> void:
		var p := node.props; var opacity := inherited_opacity * float(p.get("opacity", 1.0)); var next: Transform2D = transform * OpenUISvgComponents._group_transform(str(p.get("transform", "")))
		if node.kind == "G":
			for child in node.get_children():
				if child is SvgNode: _draw_node(child, next, opacity)
			return
		draw_set_transform_matrix(next)
		var fill: Color = _paint(p.get("fill", ""), Color.TRANSPARENT); fill.a *= opacity; var stroke: Color = _paint(p.get("stroke", ""), Color.TRANSPARENT); stroke.a *= opacity; var width := float(p.get("strokeWidth", 1.0))
		match node.kind:
			"Circle": _ellipse(Vector2(float(p.get("cx", 0)), float(p.get("cy", 0))), Vector2(float(p.get("r", 0)), float(p.get("r", 0))), fill, stroke, width)
			"Ellipse": _ellipse(Vector2(float(p.get("cx", 0)), float(p.get("cy", 0))), Vector2(float(p.get("rx", 0)), float(p.get("ry", 0))), fill, stroke, width)
			"Rect":
				var rect := Rect2(float(p.get("x", 0)), float(p.get("y", 0)), float(p.get("width", 0)), float(p.get("height", 0)))
				var radius := int(p.get("rx", 0))
				if radius > 0:
					var box := StyleBoxFlat.new(); box.bg_color = fill; box.border_color = stroke; box.set_corner_radius_all(radius); box.set_border_width_all(int(width) if stroke.a > 0 else 0); draw_style_box(box, rect)
				else:
					if fill.a > 0: draw_rect(rect, fill)
					if stroke.a > 0: draw_rect(rect, stroke, false, width)
			"Line": if stroke.a > 0: draw_line(Vector2(float(p.get("x1", 0)), float(p.get("y1", 0))), Vector2(float(p.get("x2", 0)), float(p.get("y2", 0))), stroke, width, true)
			"Polygon", "Polyline":
				var points: PackedVector2Array = OpenUISvgComponents._points(str(p.get("points", "")))
				if node.kind == "Polygon" and fill.a > 0 and points.size() >= 3: draw_colored_polygon(points, fill)
				if stroke.a > 0 and points.size() >= 2:
					if node.kind == "Polygon": points.append(points[0])
					draw_polyline(points, stroke, width, true)
			"Path":
				for path in OpenUISvgComponents._path(str(p.get("d", ""))):
					if fill.a > 0 and path.size() >= 3: draw_colored_polygon(path, fill)
					if stroke.a > 0 and path.size() >= 2: draw_polyline(path, stroke, width, true)
			"SvgText":
				var font_size := int(p.get("size", 16)); var text := str(p.get("text", "")); var x := float(p.get("x", 0)); var anchor := str(p.get("anchor", "start")); var font: Font = ThemeDB.fallback_font; var text_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
				if anchor == "middle": x -= text_width / 2
				elif anchor == "end": x -= text_width
				var draw_color := fill if fill.a > 0 else Color.WHITE; var baseline := Vector2(x, float(p.get("y", 0))); draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, draw_color)
				if str(p.get("weight", "normal")) != "normal": draw_string(font, baseline + Vector2(0.7, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, draw_color)
		draw_set_transform_matrix(Transform2D.IDENTITY)
	func _ellipse(center: Vector2, radii: Vector2, fill: Color, stroke: Color, width: float) -> void:
		var points := PackedVector2Array(); for i in 49: var angle := TAU * i / 48.0; points.append(center + Vector2(cos(angle) * radii.x, sin(angle) * radii.y))
		if fill.a > 0: draw_colored_polygon(points, fill)
		if stroke.a > 0: draw_polyline(points, stroke, width, true)
	func _paint(value: Variant, fallback: Color) -> Color:
		var text := str(value)
		if text.is_empty() or text == "none": return fallback
		return palette.color(text, Color.from_string(text, fallback))


class SvgNode:
	extends Control
	var kind := ""
	var props: Dictionary = {}
	func changed() -> void:
		var current: Node = self
		while current != null and not current is SvgControl: current = current.get_parent()
		if current is SvgControl: current.queue_redraw()


static func supports(type_name: String) -> bool: return ["Svg", "G", "Rect", "Circle", "Ellipse", "Line", "Path", "Polygon", "Polyline", "SvgText"].has(type_name)
static func create(type_name: String) -> Control:
	if type_name == "Svg": return SvgControl.new()
	var node := SvgNode.new(); node.kind = type_name; node.mouse_filter = Control.MOUSE_FILTER_IGNORE; return node
static func update(control: Control, type_name: String, props: Dictionary, palette: OpenUITheme) -> void:
	if control is SvgControl:
		control.props = props; control.palette = palette; var width := _length(props.get("width", 240), 240, control.get_parent_area_size().x); var height := _length(props.get("height", 180), 180, control.get_parent_area_size().y); control.custom_minimum_size = Vector2(width, height); control.tooltip_text = str(props.get("label", "")); control.queue_redraw()
	else: (control as SvgNode).props = props; (control as SvgNode).changed()


static func _length(value: Variant, fallback: float, percentage_base := 0.0) -> float:
	if value is int or value is float: return float(value)
	var text := str(value).strip_edges(); if text.ends_with("%"): return percentage_base * float(text.trim_suffix("%")) / 100.0 if percentage_base > 0 else fallback
	text = text.trim_suffix("px"); return float(text) if text.is_valid_float() else fallback
static func _color(value: Variant, fallback: Color) -> Color:
	var text := str(value); return fallback if text.is_empty() or text == "none" else Color.from_string(text, fallback)
static func _numbers(text: String) -> Array[float]:
	var out: Array[float] = []; var regex := RegEx.new(); regex.compile("[-+]?(?:[0-9]*\\.)?[0-9]+(?:[eE][-+]?[0-9]+)?")
	for match in regex.search_all(text): out.append(float(match.get_string()))
	return out
static func _points(text: String) -> PackedVector2Array:
	var values := _numbers(text); var out := PackedVector2Array()
	for i in range(0, values.size() - 1, 2): out.append(Vector2(values[i], values[i + 1]))
	return out
static func _group_transform(source: String) -> Transform2D:
	var result := Transform2D.IDENTITY; var regex := RegEx.new(); regex.compile("(translate|scale|rotate)\\s*\\(([^)]*)\\)")
	for match in regex.search_all(source):
		var values := _numbers(match.get_string(2)); var next := Transform2D.IDENTITY
		if match.get_string(1) == "translate" and not values.is_empty(): next = Transform2D(0, Vector2(values[0], values[1] if values.size() > 1 else 0))
		elif match.get_string(1) == "scale" and not values.is_empty(): next = Transform2D(0, Vector2(values[0], values[1] if values.size() > 1 else values[0]), 0, Vector2.ZERO)
		elif match.get_string(1) == "rotate" and not values.is_empty():
			var pivot := Vector2(values[1], values[2]) if values.size() > 2 else Vector2.ZERO; next = Transform2D(0, pivot) * Transform2D(deg_to_rad(values[0]), Vector2.ZERO) * Transform2D(0, -pivot)
		result = result * next
	return result


static func _path(source: String) -> Array[PackedVector2Array]:
	var regex := RegEx.new(); regex.compile("[AaCcHhLlMmQqSsTtVvZz]|[-+]?(?:[0-9]*\\.)?[0-9]+(?:[eE][-+]?[0-9]+)?")
	var tokens: Array[String] = []; for match in regex.search_all(source): tokens.append(match.get_string())
	var paths: Array[PackedVector2Array] = []; var points := PackedVector2Array(); var i := 0; var command := ""; var current := Vector2.ZERO; var start := Vector2.ZERO; var cubic_control := Vector2.ZERO; var quad_control := Vector2.ZERO
	while i < tokens.size():
		if tokens[i].length() == 1 and tokens[i].to_lower() in ["a", "c", "h", "l", "m", "q", "s", "t", "v", "z"]: command = tokens[i]; i += 1
		if command.is_empty(): break
		var relative := command == command.to_lower()
		match command.to_upper():
			"M":
				if i + 1 >= tokens.size(): break
				var target := Vector2(float(tokens[i]), float(tokens[i + 1])); i += 2; if relative: target += current
				if not points.is_empty(): paths.append(points); points = PackedVector2Array()
				current = target; start = target; points.append(current); command = "l" if relative else "L"
			"L":
				if i + 1 >= tokens.size(): break
				var target := Vector2(float(tokens[i]), float(tokens[i + 1])); i += 2; if relative: target += current; current = target; points.append(current)
			"H": if i >= tokens.size(): break; var x := float(tokens[i]); i += 1; current.x = current.x + x if relative else x; points.append(current)
			"V": if i >= tokens.size(): break; var y := float(tokens[i]); i += 1; current.y = current.y + y if relative else y; points.append(current)
			"C":
				if i + 5 >= tokens.size(): break
				var c1 := Vector2(float(tokens[i]), float(tokens[i + 1])); var c2 := Vector2(float(tokens[i + 2]), float(tokens[i + 3])); var target := Vector2(float(tokens[i + 4]), float(tokens[i + 5])); i += 6; if relative: c1 += current; c2 += current; target += current
				_append_cubic(points, current, c1, c2, target); current = target; cubic_control = c2
			"S":
				if i + 3 >= tokens.size(): break
				var c1 := current * 2 - cubic_control; var c2 := Vector2(float(tokens[i]), float(tokens[i + 1])); var target := Vector2(float(tokens[i + 2]), float(tokens[i + 3])); i += 4; if relative: c2 += current; target += current
				_append_cubic(points, current, c1, c2, target); current = target; cubic_control = c2
			"Q":
				if i + 3 >= tokens.size(): break
				var control := Vector2(float(tokens[i]), float(tokens[i + 1])); var target := Vector2(float(tokens[i + 2]), float(tokens[i + 3])); i += 4; if relative: control += current; target += current
				_append_quad(points, current, control, target); current = target; quad_control = control
			"T":
				if i + 1 >= tokens.size(): break
				var control := current * 2 - quad_control; var target := Vector2(float(tokens[i]), float(tokens[i + 1])); i += 2; if relative: target += current
				_append_quad(points, current, control, target); current = target; quad_control = control
			"A":
				if i + 6 >= tokens.size(): break
				var rx := float(tokens[i]); var ry := float(tokens[i + 1]); var rotation := float(tokens[i + 2]); var large := float(tokens[i + 3]) != 0; var sweep := float(tokens[i + 4]) != 0; var target := Vector2(float(tokens[i + 5]), float(tokens[i + 6])); i += 7; if relative: target += current
				_append_arc(points, current, target, rx, ry, rotation, large, sweep); current = target
			"Z": current = start; if points.is_empty() or points[-1] != start: points.append(start); command = ""; if not points.is_empty(): paths.append(points); points = PackedVector2Array()
			_: break
	if not points.is_empty(): paths.append(points)
	return paths


static func _append_cubic(points: PackedVector2Array, a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> void:
	for step in range(1, 13): var t := step / 12.0; var u := 1.0 - t; points.append(u * u * u * a + 3 * u * u * t * b + 3 * u * t * t * c + t * t * t * d)
static func _append_quad(points: PackedVector2Array, a: Vector2, b: Vector2, c: Vector2) -> void:
	for step in range(1, 13): var t := step / 12.0; var u := 1.0 - t; points.append(u * u * a + 2 * u * t * b + t * t * c)
static func _append_arc(points: PackedVector2Array, from: Vector2, to: Vector2, rx_value: float, ry_value: float, rotation: float, large: bool, sweep: bool) -> void:
	var rx := absf(rx_value); var ry := absf(ry_value); if rx == 0 or ry == 0 or from == to: points.append(to); return
	var phi := deg_to_rad(fmod(rotation, 360)); var cosine := cos(phi); var sine := sin(phi); var delta := (from - to) * 0.5; var transformed := Vector2(cosine * delta.x + sine * delta.y, -sine * delta.x + cosine * delta.y); var lambda := transformed.x * transformed.x / (rx * rx) + transformed.y * transformed.y / (ry * ry)
	if lambda > 1: var scale_value := sqrt(lambda); rx *= scale_value; ry *= scale_value
	var numerator := maxf(0, rx * rx * ry * ry - rx * rx * transformed.y * transformed.y - ry * ry * transformed.x * transformed.x); var denominator := rx * rx * transformed.y * transformed.y + ry * ry * transformed.x * transformed.x; var factor := ( -1.0 if large == sweep else 1.0) * sqrt(numerator / maxf(0.000001, denominator)); var center_prime := Vector2(factor * rx * transformed.y / ry, -factor * ry * transformed.x / rx); var center := Vector2(cosine * center_prime.x - sine * center_prime.y, sine * center_prime.x + cosine * center_prime.y) + (from + to) * 0.5
	var start_vector := Vector2((transformed.x - center_prime.x) / rx, (transformed.y - center_prime.y) / ry); var end_vector := Vector2((-transformed.x - center_prime.x) / rx, (-transformed.y - center_prime.y) / ry); var start_angle := atan2(start_vector.y, start_vector.x); var delta_angle := atan2(start_vector.cross(end_vector), start_vector.dot(end_vector))
	if not sweep and delta_angle > 0: delta_angle -= TAU
	elif sweep and delta_angle < 0: delta_angle += TAU
	var steps := maxi(8, int(ceil(absf(delta_angle) / (PI / 12)))); for step in range(1, steps + 1): var angle := start_angle + delta_angle * step / steps; var local := Vector2(rx * cos(angle), ry * sin(angle)); points.append(center + Vector2(cosine * local.x - sine * local.y, sine * local.x + cosine * local.y))

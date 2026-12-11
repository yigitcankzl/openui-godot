class_name OpenUIMediaComponents
extends RefCounted


class ImageControl:
	extends PanelContainer
	static var cache: Dictionary = {}
	var image := TextureRect.new()
	var placeholder := Label.new()
	var request := HTTPRequest.new()
	var source := ""
	func _init() -> void:
		custom_minimum_size = Vector2(160, 100); image.name = "Image"; image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; add_child(image)
		placeholder.name = "Placeholder"; placeholder.text = "Image"; placeholder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; placeholder.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; add_child(placeholder)
		request.name = "HTTPRequest"; add_child(request); request.request_completed.connect(_loaded)
	func load_source(next: String) -> void:
		if next == source: return
		source = next; image.texture = null; placeholder.visible = true
		if cache.has(next): image.texture = cache[next]; placeholder.visible = false
		elif next.begins_with("res://"):
			var texture := load(next) as Texture2D if ResourceLoader.exists(next) else null
			if texture != null: cache[next] = texture; image.texture = texture; placeholder.visible = false
		elif next.begins_with("http://") or next.begins_with("https://"): request.request(next)
	func _loaded(result: int, response: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		if result != HTTPRequest.RESULT_SUCCESS or response < 200 or response >= 300: placeholder.text = "Image unavailable"; return
		var data := Image.new(); var error := data.load_png_from_buffer(body)
		if error != OK: error = data.load_jpg_from_buffer(body)
		if error != OK: error = data.load_webp_from_buffer(body)
		if error != OK: placeholder.text = "Image unavailable"; return
		var texture := ImageTexture.create_from_image(data); cache[source] = texture; image.texture = texture; placeholder.visible = false


class IconControl:
	extends CenterContainer
	var texture := TextureRect.new()
	var fallback := Label.new()
	func _init() -> void:
		texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; add_child(texture); fallback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; fallback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; add_child(fallback)


class TableControl:
	extends Tree
	var columns_data: Array = []
	var rows_data: Array = []
	var sort_column := -1
	var descending := false
	func _init() -> void:
		hide_root = true; column_titles_visible = true; custom_minimum_size.y = 170; column_title_clicked.connect(_sort)
	func populate(columns_value: Array, rows_value: Array) -> void:
		columns_data = columns_value; rows_data = rows_value.duplicate(true); columns = maxi(1, columns_data.size())
		for i in columns_data.size(): set_column_title(i, str(columns_data[i])); set_column_expand(i, true)
		clear(); var root := create_item()
		for row_index in rows_data.size():
			var item := create_item(root); var row: Variant = rows_data[row_index]
			for column in columns_data.size():
				var value: Variant = row[column] if row is Array and column < row.size() else row.get(str(columns_data[column]), "") if row is Dictionary else ""
				item.set_text(column, _cell_text(value)); if value is int or value is float: item.set_text_alignment(column, HORIZONTAL_ALIGNMENT_RIGHT); if row_index % 2 == 1: item.set_custom_bg_color(column, Color(1, 1, 1, 0.035))
	func _cell_text(value: Variant) -> String:
		if value == null: return ""  # a value still streaming in is omitted, never printed as "<null>"
		if value is Dictionary and value.has("props"): return str(value.props.get("text", value.props.get("label", value.props.get("value", ""))))
		return str(value)
	func _sort(column: int, _button: int) -> void:
		descending = not descending if sort_column == column else false; sort_column = column
		rows_data.sort_custom(func(a: Variant, b: Variant) -> bool:
			var av: Variant = a[column] if a is Array and column < a.size() else a.get(str(columns_data[column]), "") if a is Dictionary else ""
			var bv: Variant = b[column] if b is Array and column < b.size() else b.get(str(columns_data[column]), "") if b is Dictionary else ""
			return str(av).naturalnocasecmp_to(str(bv)) > 0 if descending else str(av).naturalnocasecmp_to(str(bv)) < 0)
		populate(columns_data, rows_data)


class ChartControl:
	extends Control
	var props: Dictionary = {}
	var palette := OpenUITheme.new()
	var animation := 1.0
	var hover := Vector2(-1, -1)
	func _init() -> void:
		custom_minimum_size = Vector2(240, 220); mouse_filter = Control.MOUSE_FILTER_STOP; gui_input.connect(_input)
	func set_data(next: Dictionary, colors: OpenUITheme) -> void:
		props = next; palette = colors; custom_minimum_size.y = _number(props.get("height"), 220.0); animation = 0.0; set_process(true); queue_redraw()
	func _process(delta: float) -> void:
		animation = minf(1.0, animation + delta * 3.5); queue_redraw(); if animation >= 1.0: set_process(false)
	func _input(event: InputEvent) -> void:
		if event is InputEventMouseMotion: hover = event.position; tooltip_text = _tooltip(event.position); queue_redraw()
		elif event is InputEventMouseButton and not event.pressed: tooltip_text = _tooltip(event.position)
	func _draw() -> void:
		var data: Array = props.get("data", []); if data.is_empty(): draw_string(ThemeDB.fallback_font, Vector2(12, 28), "No chart data", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, palette.muted); return
		var chart_type := str(props.get("type", "bar")); var series := _series(); var plot := Rect2(48, 14, maxf(40, size.x - 66), maxf(40, size.y - 66))
		if chart_type == "pie" or chart_type == "donut": _draw_polar(data, series, plot, chart_type == "donut"); return
		var axis: Color = palette.styles.get("chart_grid", palette.faint)
		draw_line(Vector2(plot.position.x, plot.end.y), plot.end, axis, 1); draw_line(plot.position, Vector2(plot.position.x, plot.end.y), axis, 1)
		var maximum := _maximum(data, series); var count := data.size(); var step := plot.size.x / maxf(1, count)
		_draw_axes(data, plot, maximum, step, chart_type != "scatter")
		for s in series.size():
			var points := PackedVector2Array(); var color := _chart_color(s)
			for i in count:
				var value := _number(data[i].get(series[s], 0), 0.0); var x_value := float(i)
				if chart_type == "scatter" and data[i].get(str(props.get("x", "")), null) is int or chart_type == "scatter" and data[i].get(str(props.get("x", "")), null) is float: x_value = _number(data[i].get(str(props.get("x", "")), i), float(i))
				var point := Vector2(plot.position.x + step * (i + 0.5) if chart_type != "scatter" else plot.position.x + (plot.size.x * x_value / maxf(1.0, _x_max(data, props))), plot.end.y - plot.size.y * value / maximum * animation); points.append(point)
				if chart_type == "bar":
					var width := step * 0.68 / series.size(); var base := 0.0
					if _boolean(props.get("stacked"), false): for prior in s: base += _number(data[i].get(series[prior], 0), 0.0)
					var top := plot.end.y - plot.size.y * (base + value) / maximum * animation; var bottom := plot.end.y - plot.size.y * base / maximum * animation; draw_rect(Rect2(point.x - step * 0.34 + s * width, top, width - 2, bottom - top), color)
				elif chart_type == "scatter": draw_circle(point, 4, color)
			if chart_type == "line" or chart_type == "area":
				if chart_type == "area" and points.size() > 1: var polygon := PackedVector2Array(points); polygon.append(Vector2(points[-1].x, plot.end.y)); polygon.append(Vector2(points[0].x, plot.end.y)); draw_colored_polygon(polygon, Color(color, 0.2))
				if points.size() > 1: draw_polyline(points, color, 2.5, true)
				for point in points: draw_circle(point, 3, color)
		var legend_x := plot.position.x
		if _themed() and series.size() < 2: return
		for s in series.size(): draw_rect(Rect2(legend_x, size.y - 22, 10, 10), _chart_color(s)); draw_string(_font(), Vector2(legend_x + 14, size.y - 12), str(series[s]), HORIZONTAL_ALIGNMENT_LEFT, -1, _size(12), _muted()); legend_x += 18 + str(series[s]).length() * 8
	## Category labels come from the declared x key (else the first non-series string field); light value axis with 3 gridlines.
	func _draw_axes(data: Array, plot: Rect2, maximum: float, step: float, categorical: bool) -> void:
		var font := _font()
		for tick in 4:
			var fraction := float(tick) / 3.0; var y := plot.end.y - plot.size.y * fraction
			if tick > 0: draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), Color(palette.styles.get("chart_grid", palette.faint), 0.35), 1)
			var text := _compact(maximum * fraction)
			draw_string(font, Vector2(plot.position.x - 6 - font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _size(11)).x, y + 4), text, HORIZONTAL_ALIGNMENT_LEFT, -1, _size(11), _muted())
		if not categorical: return
		var key := str(props.get("x", "")); var series := _series()
		if key.is_empty() and not data.is_empty(): for field in data[0]: if not series.has(field) and data[0][field] is String: key = field; break
		var every := maxi(1, ceili(24.0 / maxf(1.0, step)) if step < 40 else 1)
		for i in data.size():
			if i % every != 0: continue
			var label := str(data[i].get(key, i + 1)) if data[i].get(key) != null else ""
			label = label.left(10)
			var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, _size(12)).x
			draw_string(font, Vector2(plot.position.x + step * (i + 0.5) - width * 0.5, plot.end.y + 16 + (_size(12) - 12) * 0.8), label, HORIZONTAL_ALIGNMENT_LEFT, -1, _size(12), _muted())
	## A world theme's chart (palette.styles has "chart_ink") letters axes in the theme's body face.
	func _themed() -> bool: return palette.styles.has("chart_ink")
	func _font() -> Font: return palette.body_font if _themed() and palette.body_font != null else ThemeDB.fallback_font
	func _size(base: int) -> int: return palette.font_size(base) if _themed() else base
	func _muted() -> Color: return palette.styles.chart_ink if _themed() else palette.muted
	func _compact(value: float) -> String:
		if value >= 1000000.0: return "%sM" % String.num(value / 1000000.0, 1).trim_suffix(".0")
		if value >= 1000.0: return "%sk" % String.num(value / 1000.0, 1).trim_suffix(".0")
		return String.num(value, 1).trim_suffix(".0")
	func _draw_polar(data: Array, series: Array, plot: Rect2, donut: bool) -> void:
		var field := str(series[0]) if not series.is_empty() else "value"; var total := 0.0; for row in data: total += maxf(0, _number(row.get(field, 0), 0.0))
		if total <= 0: return
		var center := plot.get_center(); var radius := minf(plot.size.x, plot.size.y) * 0.42; var angle := -PI / 2
		for i in data.size():
			var next := angle + TAU * maxf(0, _number(data[i].get(field, 0), 0.0)) / total * animation; var points := PackedVector2Array([center]); for j in 25: var t := lerpf(angle, next, float(j) / 24.0); points.append(center + Vector2(cos(t), sin(t)) * radius)
			draw_colored_polygon(points, _chart_color(i)); angle = next
		if donut: draw_circle(center, radius * 0.52, palette.surface)
	func _series() -> Array:
		var selected: Array = props.get("series", []); if not selected.is_empty(): return selected
		var data: Array = props.get("data", []); if data.is_empty(): return []
		for key in data[0]: if key != str(props.get("x", "")) and (data[0][key] is int or data[0][key] is float): selected.append(key)
		return selected
	func _maximum(data: Array, series: Array) -> float:
		var maximum := 0.0
		for row in data:
			var total := 0.0
			for field in series: total += _number(row.get(field, 0), 0.0) if _boolean(props.get("stacked"), false) else 0.0; maximum = maxf(maximum, total)
			if not _boolean(props.get("stacked"), false): for field in series: maximum = maxf(maximum, _number(row.get(field, 0), 0.0))
		return maxf(1.0, maximum)
	func _x_max(data: Array, _unused: Dictionary) -> float:
		var maximum := 0.0; var x_key := str(props.get("x", "")); for i in data.size(): maximum = maxf(maximum, _number(data[i].get(x_key, i), float(i)))
		return maxf(1.0, maximum)
	func _number(value: Variant, fallback: float) -> float:
		return float(value) if value is int or value is float or (value is String and str(value).is_valid_float()) else fallback
	func _boolean(value: Variant, fallback: bool) -> bool:
		return value if value is bool else fallback
	func _chart_color(index: int) -> Color: return [palette.chart1, palette.chart2, palette.chart3, palette.chart4, palette.chart5, palette.chart6][index % 6]
	func _tooltip(position: Vector2) -> String:
		var data: Array = props.get("data", []); if data.is_empty(): return ""
		var index := clampi(int((position.x - 44) / maxf(1, size.x - 58) * data.size()), 0, data.size() - 1); var row: Dictionary = data[index]; var parts: Array[String] = []
		for key in row: parts.append("%s: %s" % [key, row[key]])
		return "\n".join(parts)


static func supports(type_name: String) -> bool: return ["Image", "Icon", "Table", "Chart"].has(type_name)


static func create(type_name: String) -> Control:
	match type_name:
		"Image": return ImageControl.new()
		"Icon": return IconControl.new()
		"Table": return TableControl.new()
		"Chart": return ChartControl.new()
	return Control.new()


static func update(control: Control, type_name: String, props: Dictionary, palette: OpenUITheme) -> void:
	if type_name == "Image":
		var picture := control as ImageControl; picture.placeholder.text = str(props.get("alt", "Image")); picture.image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED if str(props.get("fit", "cover")) == "cover" else TextureRect.STRETCH_KEEP_ASPECT_CENTERED; picture.custom_minimum_size.y = picture.custom_minimum_size.x / maxf(0.1, float(props.get("aspectRatio", 1.6))); picture.load_source(str(props.get("src", "")))
	elif type_name == "Icon":
		var icon := control as IconControl; var name := str(props.get("name", "circle-help")); var path := "res://addons/openui/icons/%s.svg" % name; var amount := {"sm": 16, "md": 24, "lg": 32, "xl": 48}.get(str(props.get("size", "md")), 24); icon.custom_minimum_size = Vector2(amount, amount); icon.texture.custom_minimum_size = Vector2(amount, amount); icon.texture.texture = load(path) as Texture2D if ResourceLoader.exists(path) else null; icon.texture.visible = icon.texture.texture != null; icon.texture.self_modulate = palette.color(props.get("color", "ink"), palette.ink) if palette.styles.get("tint_icons", false) else Color.WHITE; icon.fallback.visible = not icon.texture.visible; icon.fallback.text = "?"; icon.fallback.add_theme_color_override("font_color", palette.color(props.get("color", "ink"), palette.ink))
	elif type_name == "Table": (control as TableControl).populate(props.get("columns", []), props.get("rows", []))
	elif type_name == "Chart": (control as ChartControl).set_data(props, palette)

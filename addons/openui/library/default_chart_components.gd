class_name OpenUIDefaultCharts
extends RefCounted

## The nine charts of OpenUI's default library, drawn natively: column-oriented data
## (labels + Series), 1D charts (labels + values) and ScatterChart (ScatterSeries of Points).
## Series, Slice, ScatterSeries and Point carry data for their chart, like upstream.

const TYPES := ["BarChart", "LineChart", "AreaChart", "RadarChart", "HorizontalBarChart", "PieChart", "RadialChart", "SingleStackedBarChart", "ScatterChart", "Series", "Slice", "ScatterSeries", "Point"]
const DATA_TYPES := ["Series", "Slice", "ScatterSeries", "Point"]


class ChartView:
	extends Control
	var kind := "BarChart"
	var props: Dictionary = {}
	var palette := OpenUITheme.new()
	var labels: Array[String] = []
	var series: Array[Dictionary] = [] # {name, values: Array[float or null]}
	var values: Array[float] = []
	var datasets: Array[Dictionary] = [] # {name, points: Array[Vector3]}
	var progress := 1.0
	var hover := -1
	var holder := Control.new()

	func _init() -> void:
		custom_minimum_size = Vector2(260, 240); size_flags_horizontal = Control.SIZE_EXPAND_FILL; mouse_filter = Control.MOUSE_FILTER_PASS; clip_contents = true
		holder.name = "Data"; holder.visible = false; add_child(holder)
		mouse_exited.connect(func() -> void: hover = -1; queue_redraw())

	func apply(type_name: String, next: Dictionary, colors: OpenUITheme) -> void:
		var animate := type_name != kind or labels.is_empty() and series.is_empty() and values.is_empty() and datasets.is_empty()
		kind = type_name; props = next; palette = colors
		labels.clear(); series.clear(); values.clear(); datasets.clear()
		for label in _array(props.get("labels")): labels.append(OpenUIDefaultComponents.plain(label))
		for entry in _array(props.get("series")):
			var data := OpenUIDefaultComponents.component_props(entry)
			var row: Array = []
			for value in _array(data.get("values")): row.append(float(value) if value is float or value is int else null)
			series.append({"name": OpenUIDefaultComponents.plain(data.get("category", "")), "values": row})
		for value in _array(props.get("values")): values.append(float(value) if value is float or value is int else 0.0)
		for entry in _array(props.get("datasets")):
			var data := OpenUIDefaultComponents.component_props(entry)
			var points: Array[Vector3] = []
			for point in _array(data.get("points")):
				var p := OpenUIDefaultComponents.component_props(point)
				if (p.get("x") is float or p.get("x") is int) and (p.get("y") is float or p.get("y") is int):
					points.append(Vector3(float(p.x), float(p.y), float(p.z) if p.get("z") is float or p.get("z") is int else NAN))
			datasets.append({"name": OpenUIDefaultComponents.plain(data.get("name", "")), "points": points})
		var height := OpenUIDefaultComponents.number(props.get("height"), 0.0)
		var natural := 260.0
		match kind:
			"PieChart": natural = 200.0 if str(props.get("appearance", "")) == "semiCircular" else 260.0
			"RadialChart", "RadarChart": natural = 280.0
			"SingleStackedBarChart": natural = 64.0 + 26.0 * ceilf(values.size() / 3.0)
			"HorizontalBarChart": natural = maxf(160.0, 40.0 + labels.size() * maxf(26.0, 16.0 * series.size()) + 30.0)
		custom_minimum_size.y = height if height > 0.0 else natural
		if animate and is_inside_tree():
			progress = 0.0; set_process(true)
		queue_redraw()

	func _process(delta: float) -> void:
		progress = minf(1.0, progress + delta * 3.0); queue_redraw()
		if progress >= 1.0: set_process(false)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			var next := _hover_index(event.position)
			if next != hover: hover = next; tooltip_text = _tooltip(next); queue_redraw()

	# ---------------------------------------------------------------- drawing

	func _draw() -> void:
		var empty := false
		match kind:
			"PieChart", "RadialChart", "SingleStackedBarChart": empty = values.is_empty()
			"ScatterChart": empty = datasets.is_empty()
			_: empty = labels.is_empty() or series.is_empty()
		if empty:
			draw_string(_font(), Vector2(12, 28), "Waiting for chart data…", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, palette.muted); return
		var t_in := 1.0 - pow(1.0 - progress, 3.0)
		match kind:
			"BarChart", "LineChart", "AreaChart": _draw_cartesian(t_in)
			"HorizontalBarChart": _draw_horizontal(t_in)
			"RadarChart": _draw_radar(t_in)
			"PieChart": _draw_pie(t_in)
			"RadialChart": _draw_radial(t_in)
			"SingleStackedBarChart": _draw_stacked_bar(t_in)
			"ScatterChart": _draw_scatter(t_in)

	func _legend_names() -> Array[String]:
		var names: Array[String] = []
		match kind:
			"PieChart", "RadialChart", "SingleStackedBarChart": names = labels.duplicate()
			"ScatterChart": for d in datasets: names.append(str(d.name))
			_: for s in series: names.append(str(s.name))
		return names

	## Draws the legend along the bottom and returns its height.
	func _draw_legend(bottom: float, with_values := false) -> float:
		var names := _legend_names()
		if names.size() < 2 and not with_values: return 0.0
		var x := 8.0; var y := bottom - 8.0; var rows := 1
		var font := _font()
		var items: Array = []
		for i in names.size():
			var text := names[i]
			if with_values and i < values.size(): text += "  " + _compact(values[i]) + _share(i)
			var width := 18.0 + font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 14.0
			items.append([text, width])
		var line_x := 8.0
		for item in items:
			if line_x + item[1] > size.x - 8.0 and line_x > 8.0: rows += 1; line_x = 8.0
			line_x += item[1]
		var top := bottom - rows * 20.0
		x = 8.0; y = top
		for i in items.size():
			if x + items[i][1] > size.x - 8.0 and x > 8.0: x = 8.0; y += 20.0
			draw_rect(Rect2(x, y + 5, 10, 10), _color(i))
			draw_string(font, Vector2(x + 16, y + 14), items[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, palette.muted)
			x += items[i][1]
		return rows * 20.0 + 6.0

	func _share(index: int) -> String:
		var total := 0.0
		for v in values: total += maxf(0.0, v)
		return "  (%d%%)" % roundi(values[index] / total * 100.0) if total > 0.0 and kind != "RadialChart" else ""

	func _value_range() -> Vector2:
		var low := 0.0; var high := 0.0
		var stacked := str(props.get("variant", "")) == "stacked"
		for i in labels.size():
			var positive := 0.0; var negative := 0.0
			for s in series:
				var v: Variant = s.values[i] if i < s.values.size() else null
				if v == null: continue
				if stacked:
					if v >= 0.0: positive += v
					else: negative += v
				else:
					high = maxf(high, v); low = minf(low, v)
			if stacked: high = maxf(high, positive); low = minf(low, negative)
		if is_equal_approx(high, low): high = low + 1.0
		return Vector2(low, _nice(high))

	func _draw_cartesian(t_in: float) -> void:
		var font := _font()
		var legend := _draw_legend(size.y)
		var span := _value_range()
		var y_title := OpenUIDefaultComponents.plain(props.get("yLabel", ""))
		var x_title := OpenUIDefaultComponents.plain(props.get("xLabel", ""))
		var left := 14.0 + _tick_width(span) + (18.0 if not y_title.is_empty() else 0.0)
		var plot := Rect2(left, 12.0, maxf(40.0, size.x - left - 14.0), maxf(40.0, size.y - 12.0 - 26.0 - legend - (18.0 if not x_title.is_empty() else 0.0)))
		_draw_grid_y(plot, span)
		var step := plot.size.x / maxf(1.0, labels.size())
		_draw_category_labels(plot, step)
		if not x_title.is_empty(): draw_string(font, Vector2(plot.get_center().x - font.get_string_size(x_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x * 0.5, plot.end.y + 40), x_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, palette.muted)
		if not y_title.is_empty():
			draw_set_transform(Vector2(12, plot.get_center().y + font.get_string_size(y_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x * 0.5), -PI / 2.0)
			draw_string(font, Vector2.ZERO, y_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, palette.muted)
			draw_set_transform(Vector2.ZERO)
		var to_y := func(v: float) -> float: return plot.end.y - (v - span.x) / (span.y - span.x) * plot.size.y
		var zero: float = to_y.call(0.0)
		if hover >= 0: draw_rect(Rect2(plot.position.x + step * hover, plot.position.y, step, plot.size.y), Color(palette.ink, 0.05))
		if kind == "BarChart":
			var stacked := str(props.get("variant", "")) == "stacked"
			var group := step * 0.7; var width := group if stacked else group / maxf(1.0, series.size())
			for i in labels.size():
				var up := 0.0; var down := 0.0
				for s in series.size():
					var v: Variant = series[s].values[i] if i < series[s].values.size() else null
					if v == null: continue
					var amount: float = v * t_in
					var x := plot.position.x + step * i + (step - group) * 0.5 + (0.0 if stacked else width * s)
					var base := (up if amount >= 0.0 else down) if stacked else 0.0
					var top: float = to_y.call(base + amount); var bottom: float = to_y.call(base)
					if stacked:
						if amount >= 0.0: up += amount
						else: down += amount
					_bar(Rect2(x + 1.0, minf(top, bottom), maxf(1.0, width - 2.0), absf(bottom - top)), _color(s))
			return
		var curve := str(props.get("variant", "linear"))
		for s in series.size():
			var points := PackedVector2Array()
			for i in labels.size():
				var v: Variant = series[s].values[i] if i < series[s].values.size() else null
				if v == null: continue
				points.append(Vector2(plot.position.x + step * (i + 0.5), to_y.call(span.x + (v - span.x) * t_in if span.x < 0.0 else v * t_in)))
			var path := _shape(points, curve)
			if kind == "AreaChart" and path.size() > 1:
				var fill := PackedVector2Array(path); fill.append(Vector2(path[-1].x, zero)); fill.append(Vector2(path[0].x, zero))
				_polygon(fill, Color(_color(s), 0.22))
			if path.size() > 1: draw_polyline(path, _color(s), 2.5, true)
			for point in points: draw_circle(point, 3.5 if hover < 0 else 4.5, _color(s))

	func _draw_horizontal(t_in: float) -> void:
		var font := _font()
		var legend := _draw_legend(size.y)
		var span := _value_range()
		var label_width := 0.0
		for label in labels: label_width = maxf(label_width, font.get_string_size(label.left(22), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x)
		var x_title := OpenUIDefaultComponents.plain(props.get("xLabel", ""))
		var plot := Rect2(14.0 + label_width + 8.0, 8.0, maxf(40.0, size.x - label_width - 40.0), maxf(40.0, size.y - 34.0 - legend - (18.0 if not x_title.is_empty() else 0.0)))
		var to_x := func(v: float) -> float: return plot.position.x + (v - span.x) / (span.y - span.x) * plot.size.x
		for tick in 5:
			var value := span.x + (span.y - span.x) * tick / 4.0; var x: float = to_x.call(value)
			draw_line(Vector2(x, plot.position.y), Vector2(x, plot.end.y), Color(palette.faint, 0.3 if tick > 0 else 0.8), 1.0)
			var text := _compact(value); draw_string(font, Vector2(x - font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x * 0.5, plot.end.y + 16), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, palette.muted)
		if not x_title.is_empty(): draw_string(font, Vector2(plot.get_center().x - font.get_string_size(x_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x * 0.5, plot.end.y + 34), x_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, palette.muted)
		var step := plot.size.y / maxf(1.0, labels.size())
		var stacked := str(props.get("variant", "")) == "stacked"
		var group := step * 0.72; var thickness := group if stacked else group / maxf(1.0, series.size())
		for i in labels.size():
			if hover == i: draw_rect(Rect2(plot.position.x, plot.position.y + step * i, plot.size.x, step), Color(palette.ink, 0.05))
			var label := labels[i].left(22)
			draw_string(font, Vector2(plot.position.x - 8.0 - font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x, plot.position.y + step * (i + 0.5) + 4.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, palette.muted)
			var up := 0.0
			for s in series.size():
				var v: Variant = series[s].values[i] if i < series[s].values.size() else null
				if v == null: continue
				var amount: float = v * t_in
				var y := plot.position.y + step * i + (step - group) * 0.5 + (0.0 if stacked else thickness * s)
				var start: float = to_x.call(up if stacked else 0.0); var end: float = to_x.call((up if stacked else 0.0) + amount)
				if stacked: up += amount
				_bar(Rect2(minf(start, end), y + 1.0, absf(end - start), maxf(1.0, thickness - 2.0)), _color(s))

	func _draw_radar(t_in: float) -> void:
		var font := _font()
		var legend := _draw_legend(size.y)
		var center := Vector2(size.x * 0.5, (size.y - legend) * 0.5 + 4.0)
		var radius := maxf(20.0, minf(size.x * 0.5 - 70.0, (size.y - legend) * 0.5 - 24.0))
		var count := labels.size()
		if count < 3:
			_draw_cartesian(t_in); return
		var high := _value_range().y
		for ring in range(1, 5):
			var outline := PackedVector2Array()
			for i in count + 1: outline.append(center + _spoke(i % count, count) * radius * ring / 4.0)
			draw_polyline(outline, Color(palette.faint, 0.45), 1.0, true)
		for i in count:
			var tip := center + _spoke(i, count) * radius
			draw_line(center, tip, Color(palette.faint, 0.45), 1.0)
			var text := labels[i].left(16); var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			var anchor := center + _spoke(i, count) * (radius + 14.0)
			draw_string(font, anchor - Vector2(width * (0.5 - _spoke(i, count).x * 0.5), -4.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, palette.muted if hover != i else palette.ink)
		for s in series.size():
			var shape := PackedVector2Array()
			for i in count:
				var v: Variant = series[s].values[i] if i < series[s].values.size() else 0.0
				shape.append(center + _spoke(i, count) * radius * clampf(float(v if v != null else 0.0) / high, 0.0, 1.0) * t_in)
			_polygon(shape, Color(_color(s), 0.2))
			var loop := PackedVector2Array(shape); loop.append(shape[0])
			draw_polyline(loop, _color(s), 2.0, true)
			for point in shape: draw_circle(point, 3.0, _color(s))

	func _spoke(index: int, count: int) -> Vector2:
		var angle := -PI / 2.0 + TAU * index / count
		return Vector2(cos(angle), sin(angle))

	func _draw_pie(t_in: float) -> void:
		var legend := _draw_legend(size.y, true)
		var semi := str(props.get("appearance", "circular")) == "semiCircular"
		var donut := str(props.get("variant", "pie")) == "donut"
		var area := Rect2(0, 6, size.x, size.y - legend - 12)
		var radius := minf(area.size.x * 0.5 - 12.0, (area.size.y - 8.0) if semi else area.size.y * 0.5 - 4.0)
		radius = maxf(radius, 20.0)
		var center := Vector2(area.get_center().x, area.position.y + radius + 4.0 if semi else area.get_center().y)
		var total := 0.0
		for v in values: total += maxf(0.0, v)
		if total <= 0.0: return
		var start := PI if semi else -PI / 2.0
		var sweep_total := (PI if semi else TAU) * t_in
		var angle := start
		for i in values.size():
			var sweep := sweep_total * maxf(0.0, values[i]) / total
			if sweep <= 0.0: continue
			var grow := 6.0 if hover == i else 0.0
			var points := PackedVector2Array()
			var inner := radius * 0.58 if donut else 0.0
			var steps := maxi(3, int(sweep / TAU * 96.0))
			for j in steps + 1: points.append(center + Vector2.from_angle(angle + sweep * j / steps) * (radius + grow))
			if inner > 0.0:
				for j in range(steps, -1, -1): points.append(center + Vector2.from_angle(angle + sweep * j / steps) * inner)
			else: points.append(center)
			_polygon(points, _color(i))
			var edge := PackedVector2Array([center + Vector2.from_angle(angle) * inner, center + Vector2.from_angle(angle) * (radius + grow)])
			draw_polyline(edge, _card_color(), 2.0, true)
			angle += sweep
		if donut:
			var text := _compact(total); var font := _font()
			var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
			draw_string(font, center + Vector2(-width * 0.5, -4.0 if semi else 8.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, palette.ink)

	func _draw_radial(t_in: float) -> void:
		var legend := _draw_legend(size.y, true)
		var area := Rect2(0, 6, size.x, size.y - legend - 12)
		var center := area.get_center()
		var outer := maxf(30.0, minf(area.size.x, area.size.y) * 0.5 - 6.0)
		var high := 0.0
		for v in values: high = maxf(high, v)
		if high <= 0.0: high = 1.0
		var count := values.size()
		var band := minf(18.0, (outer * 0.62) / maxf(1.0, count))
		for i in count:
			var radius := outer - i * (band + 3.0) - band * 0.5
			if radius <= 4.0: break
			draw_arc(center, radius, -PI / 2.0, -PI / 2.0 + TAU, 96, Color(palette.faint, 0.22), band, true)
			var sweep := TAU * 0.75 * clampf(values[i] / high, 0.0, 1.0) * t_in
			if sweep > 0.01: draw_arc(center, radius, -PI / 2.0, -PI / 2.0 + sweep, 96, _color(i), band + (2.0 if hover == i else 0.0), true)

	func _draw_stacked_bar(t_in: float) -> void:
		var legend := _draw_legend(size.y, true)
		var total := 0.0
		for v in values: total += maxf(0.0, v)
		if total <= 0.0: return
		var bar := Rect2(8.0, 12.0, (size.x - 16.0) * t_in, minf(28.0, size.y - legend - 20.0))
		var x := bar.position.x
		for i in values.size():
			var width := bar.size.x * maxf(0.0, values[i]) / total
			if width <= 0.0: continue
			draw_rect(Rect2(x, bar.position.y - (2.0 if hover == i else 0.0), maxf(0.0, width - 2.0), bar.size.y + (4.0 if hover == i else 0.0)), _color(i))
			x += width

	func _draw_scatter(t_in: float) -> void:
		var font := _font()
		var legend := _draw_legend(size.y)
		var bounds := Rect2()
		var first := true
		var z_max := 0.0
		for d in datasets:
			for p in d.points:
				var v := Vector2(p.x, p.y)
				if first: bounds = Rect2(v, Vector2.ZERO); first = false
				else: bounds = bounds.expand(v)
				if not is_nan(p.z): z_max = maxf(z_max, p.z)
		if first: return
		var x_range := Vector2(minf(0.0, bounds.position.x), _nice(bounds.end.x * 1.08)); var y_range := Vector2(minf(0.0, bounds.position.y), _nice(bounds.end.y * 1.08))
		if is_equal_approx(x_range.x, x_range.y): x_range.y += 1.0
		if is_equal_approx(y_range.x, y_range.y): y_range.y += 1.0
		var x_title := OpenUIDefaultComponents.plain(props.get("xLabel", "")); var y_title := OpenUIDefaultComponents.plain(props.get("yLabel", ""))
		var left := 16.0 + _tick_width(y_range) + (18.0 if not y_title.is_empty() else 0.0)
		var plot := Rect2(left, 10.0, maxf(40.0, size.x - left - 16.0), maxf(40.0, size.y - 36.0 - legend - (16.0 if not x_title.is_empty() else 0.0)))
		_draw_grid_y(plot, y_range)
		for tick in 5:
			var value := x_range.x + (x_range.y - x_range.x) * tick / 4.0; var x := plot.position.x + plot.size.x * tick / 4.0
			var text := _compact(value); draw_string(font, Vector2(x - font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x * 0.5, plot.end.y + 16), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, palette.muted)
		if not x_title.is_empty(): draw_string(font, Vector2(plot.get_center().x - font.get_string_size(x_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x * 0.5, plot.end.y + 32), x_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, palette.muted)
		if not y_title.is_empty():
			draw_set_transform(Vector2(12, plot.get_center().y + font.get_string_size(y_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x * 0.5), -PI / 2.0)
			draw_string(font, Vector2.ZERO, y_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, palette.muted)
			draw_set_transform(Vector2.ZERO)
		for d in datasets.size():
			for p in datasets[d].points:
				var at := Vector2(plot.position.x + (p.x - x_range.x) / (x_range.y - x_range.x) * plot.size.x, plot.end.y - (p.y - y_range.x) / (y_range.y - y_range.x) * plot.size.y)
				var radius := 4.5 if is_nan(p.z) or z_max <= 0.0 else lerpf(4.0, 10.0, clampf(p.z / z_max, 0.0, 1.0))
				draw_circle(at, radius * t_in, Color(_color(d), 0.78 if hover < 0 or hover == d else 0.3))

	func _draw_grid_y(plot: Rect2, span: Vector2) -> void:
		var font := _font()
		for tick in 5:
			var value := span.x + (span.y - span.x) * tick / 4.0
			var y := plot.end.y - plot.size.y * tick / 4.0
			draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), Color(palette.faint, 0.28 if not is_zero_approx(value) else 0.8), 1.0)
			var text := _compact(value)
			draw_string(font, Vector2(plot.position.x - 6.0 - font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x, y + 4.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, palette.muted)

	func _tick_width(span: Vector2) -> float:
		var widest := 0.0
		for tick in 5: widest = maxf(widest, _font().get_string_size(_compact(span.x + (span.y - span.x) * tick / 4.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x)
		return widest

	func _draw_category_labels(plot: Rect2, step: float) -> void:
		var font := _font()
		var every := maxi(1, ceili(48.0 / maxf(1.0, step)))
		for i in labels.size():
			if i % every != 0: continue
			var text := labels[i].left(maxi(3, int(step * every / 7.0)))
			var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			draw_string(font, Vector2(plot.position.x + step * (i + 0.5) - width * 0.5, plot.end.y + 18.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, palette.ink if hover == i else palette.muted)

	## linear joins the points, step holds each value until the next one, natural is a smooth curve.
	func _shape(points: PackedVector2Array, curve: String) -> PackedVector2Array:
		if points.size() < 2 or curve == "linear": return points
		var out := PackedVector2Array()
		if curve == "step":
			for i in points.size():
				if i > 0: out.append(Vector2((points[i - 1].x + points[i].x) * 0.5, points[i - 1].y)); out.append(Vector2((points[i - 1].x + points[i].x) * 0.5, points[i].y))
				out.append(points[i])
			return out
		for i in points.size() - 1:
			var p0 := points[maxi(0, i - 1)]; var p1 := points[i]; var p2 := points[i + 1]; var p3 := points[mini(points.size() - 1, i + 2)]
			for j in 12:
				var t := j / 12.0
				var p := 0.5 * (2.0 * p1 + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t)
				p.y = clampf(p.y, minf(p1.y, p2.y) - 12.0, maxf(p1.y, p2.y) + 12.0)
				out.append(p)
		out.append(points[-1])
		return out

	func _bar(rect: Rect2, color: Color) -> void:
		if rect.size.x <= 0.0 or rect.size.y <= 0.0: return
		var box := StyleBoxFlat.new(); box.bg_color = color
		var r := int(minf(4.0, minf(rect.size.x, rect.size.y) * 0.5))
		box.set_corner_radius_all(r)
		draw_style_box(box, rect)

	func _polygon(points: PackedVector2Array, color: Color) -> void:
		if points.size() < 3: return
		if Geometry2D.triangulate_polygon(points).is_empty():
			draw_polyline(points, color, 1.0, true); return
		draw_colored_polygon(points, color)

	func _hover_index(at: Vector2) -> int:
		match kind:
			"BarChart", "LineChart", "AreaChart":
				if labels.is_empty(): return -1
				var left := 48.0
				return clampi(int((at.x - left) / maxf(1.0, size.x - left - 14.0) * labels.size()), 0, labels.size() - 1)
			"HorizontalBarChart":
				if labels.is_empty(): return -1
				return clampi(int((at.y - 8.0) / maxf(1.0, size.y - 60.0) * labels.size()), 0, labels.size() - 1)
			"RadarChart":
				if labels.is_empty(): return -1
				var angle := fposmod((at - size * 0.5).angle() + PI / 2.0 + PI / labels.size(), TAU)
				return int(angle / TAU * labels.size()) % labels.size()
			"PieChart", "RadialChart", "SingleStackedBarChart":
				if values.is_empty(): return -1
				var total := 0.0
				for v in values: total += maxf(0.0, v)
				var fraction := 0.0
				if kind == "SingleStackedBarChart": fraction = clampf((at.x - 8.0) / maxf(1.0, size.x - 16.0), 0.0, 0.999)
				elif kind == "PieChart":
					var semi := str(props.get("appearance", "")) == "semiCircular"
					var center := Vector2(size.x * 0.5, size.y * 0.5)
					fraction = fposmod((at - center).angle() + PI / 2.0, TAU) / TAU if not semi else clampf(fposmod((at - center).angle() - PI, TAU) / PI, 0.0, 0.999)
				else: return clampi(int((1.0 - clampf((at - size * 0.5).length() / maxf(1.0, minf(size.x, size.y) * 0.5), 0.0, 0.999)) * values.size()), 0, values.size() - 1)
				var running := 0.0
				for i in values.size():
					running += maxf(0.0, values[i]) / maxf(0.0001, total)
					if fraction < running: return i
				return values.size() - 1
			"ScatterChart": return -1
		return -1

	func _tooltip(index: int) -> String:
		if index < 0: return ""
		match kind:
			"PieChart", "RadialChart", "SingleStackedBarChart":
				if index < values.size(): return "%s: %s%s" % [labels[index] if index < labels.size() else "", _compact(values[index]), _share(index)]
			"ScatterChart": return ""
			_:
				if index >= labels.size(): return ""
				var lines: Array[String] = [labels[index]]
				for s in series:
					var v: Variant = s.values[index] if index < s.values.size() else null
					lines.append("%s: %s" % [s.name, "—" if v == null else _compact(v)])
				return "\n".join(lines)
		return ""

	func _compact(value: float) -> String:
		var magnitude := absf(value)
		if magnitude >= 1000000.0: return "%sM" % String.num(value / 1000000.0, 1).trim_suffix(".0")
		if magnitude >= 10000.0: return "%sk" % String.num(value / 1000.0, 1).trim_suffix(".0")
		if is_equal_approx(value, roundf(value)): return str(int(roundf(value)))
		return String.num(value, 2).rstrip("0").trim_suffix(".")

	func _nice(value: float) -> float:
		if value <= 0.0: return 1.0
		var power := pow(10.0, floorf(log(value) / log(10.0)))
		for factor in [1.0, 1.2, 1.5, 2.0, 2.5, 3.0, 4.0, 5.0, 6.0, 8.0, 10.0]:
			if factor * power >= value: return factor * power
		return value

	func _color(index: int) -> Color:
		return [palette.chart1, palette.chart2, palette.chart3, palette.chart4, palette.chart5, palette.chart6][index % 6]

	func _card_color() -> Color:
		return palette.surface

	func _font() -> Font:
		return palette.body_font if palette.body_font != null else ThemeDB.fallback_font

	func _array(value: Variant) -> Array:
		return value if value is Array else []


static func supports(type_name: String) -> bool:
	return TYPES.has(type_name)


static func create(type_name: String) -> Control:
	if DATA_TYPES.has(type_name): return OpenUIDefaultComponents.DataItemControl.new()
	return ChartView.new()


static func content(control: Control, type_name: String) -> Control:
	if control is ChartView: return (control as ChartView).holder
	return control


static func update(control: Control, type_name: String, props: Dictionary, palette: OpenUITheme) -> void:
	if control is ChartView: (control as ChartView).apply(type_name, props, palette)
	else: OpenUIDefaultComponents.update_data_item(control, type_name, props, palette)

class_name OpenUIFlexContainer
extends Container

## Small native Container implementation of the OpenUI flex subset.
## It keeps child Controls intact while handling the layout semantics that
## VBoxContainer/HBoxContainer cannot express (wrap and justify).
var vertical := true
var wrap := false
var justify := "start"
var align := "stretch"
var separation := 0.0
var padding := 0.0
var stylebox: StyleBox

func _notification(what: int) -> void:
	if what == NOTIFICATION_SORT_CHILDREN:
		_layout_children()
	elif what == NOTIFICATION_DRAW and stylebox != null:
		draw_style_box(stylebox, Rect2(Vector2.ZERO, size))

func _get_minimum_size() -> Vector2:
	var children := _visible_children()
	if children.is_empty(): return Vector2(padding * 2.0, padding * 2.0)
	var result := Vector2.ZERO
	if vertical:
		for child in children: result.x = maxf(result.x, child.get_combined_minimum_size().x); result.y += child.get_combined_minimum_size().y
		result.y += separation * maxi(0, children.size() - 1)
	else:
		for child in children: result.x += child.get_combined_minimum_size().x; result.y = maxf(result.y, child.get_combined_minimum_size().y)
		result.x += separation * maxi(0, children.size() - 1)
	return result + Vector2(padding * 2.0, padding * 2.0)

func _visible_children() -> Array[Control]:
	var result: Array[Control] = []
	for child in get_children():
		if child is Control and (child as Control).visible: result.append(child as Control)
	return result

func _layout_children() -> void:
	var children := _visible_children()
	if children.is_empty(): return
	var inner := Rect2(Vector2(padding, padding), size - Vector2(padding * 2.0, padding * 2.0))
	if vertical: _layout_vertical(children, inner)
	else: _layout_horizontal(children, inner)

func _layout_vertical(children: Array[Control], inner: Rect2) -> void:
	var y := inner.position.y
	var available := maxf(0.0, inner.size.y - separation * (children.size() - 1))
	var total_min := 0.0
	for child in children: total_min += child.get_combined_minimum_size().y
	var extra := maxf(0.0, available - total_min)
	var expand_count := 0
	for child in children:
		if child.size_flags_vertical & Control.SIZE_EXPAND: expand_count += 1
	var between := separation + (extra / maxi(1, children.size() - 1) if justify == "between" and expand_count == 0 and children.size() > 1 else 0.0)
	if justify == "center" and expand_count == 0: y += extra * 0.5
	elif justify == "end" and expand_count == 0: y += extra
	for child in children:
		var minimum: Vector2 = child.get_combined_minimum_size()
		var height: float = minimum.y + (extra / expand_count if expand_count > 0 and child.size_flags_vertical & Control.SIZE_EXPAND else 0.0)
		var width: float = inner.size.x if align == "stretch" or child.size_flags_horizontal & Control.SIZE_EXPAND else minimum.x
		var x := inner.position.x
		if align == "center": x += (inner.size.x - width) * 0.5
		elif align == "end": x += inner.size.x - width
		fit_child_in_rect(child, Rect2(x, y, width, height)); y += height + between

func _layout_horizontal(children: Array[Control], inner: Rect2) -> void:
	var lines: Array = []
	var line: Array[Control] = []
	var line_width := 0.0
	for child in children:
		var width := child.get_combined_minimum_size().x
		if wrap and not line.is_empty() and line_width + separation + width > inner.size.x:
			lines.append(line); line = []; line_width = 0.0
		line.append(child); line_width += width + (separation if line.size() > 1 else 0.0)
	if not line.is_empty(): lines.append(line)
	var y := inner.position.y
	for current in lines:
		var line_height := 0.0; var used := 0.0; var expand_count := 0
		for child in current:
			var minimum: Vector2 = child.get_combined_minimum_size(); used += minimum.x; line_height = maxf(line_height, minimum.y)
			if child.size_flags_horizontal & Control.SIZE_EXPAND: expand_count += 1
		used += separation * maxi(0, current.size() - 1)
		var free := maxf(0.0, inner.size.x - used)
		var x := inner.position.x
		var between := separation
		# free space goes to expanding children first; justify only spreads what is left
		if justify == "center" and expand_count == 0: x += free * 0.5
		elif justify == "end" and expand_count == 0: x += free
		elif justify == "between" and current.size() > 1 and expand_count == 0: between += free / float(current.size() - 1)
		for child in current:
			var minimum: Vector2 = child.get_combined_minimum_size()
			var width: float = minimum.x + (free / expand_count if expand_count > 0 and child.size_flags_horizontal & Control.SIZE_EXPAND else 0.0)
			var height: float = inner.size.y if align == "stretch" and not wrap else minimum.y
			if align == "stretch" and wrap: height = line_height
			var child_y := y
			if align == "center": child_y += (line_height - height) * 0.5
			elif align == "end": child_y += line_height - height
			fit_child_in_rect(child, Rect2(x, child_y, width, height)); x += width + between
		y += line_height + separation

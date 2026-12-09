class_name OpenUIXRayOutline
extends Control

## A lightweight outline rendered in the same viewport as the OpenUI controls.
## This is important for a view mounted in a SubViewport on a 3D quad.

var view: OpenUIView
var target: Control
var flash_id := ""
var flash_until := 0


func attach(target_view: OpenUIView) -> void:
	view = target_view
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 100
	if get_parent() != view:
		if get_parent() != null: get_parent().remove_child(self)
		view.add_child(self)
	queue_redraw()


func outline_node(node: Control, duration := 0.0) -> void:
	target = node
	if duration > 0.0:
		flash_until = Time.get_ticks_msec() + int(duration * 1000.0)
	queue_redraw()


func outline_id(statement_id: String, duration := 0.0) -> void:
	flash_id = statement_id
	outline_node(view.statement_node(statement_id), duration)


func clear_hover() -> void:
	flash_id = ""
	target = null
	queue_redraw()


func _process(_delta: float) -> void:
	if flash_until > 0 and Time.get_ticks_msec() >= flash_until:
		flash_until = 0
		if not flash_id.is_empty():
			flash_id = ""
			target = null
		queue_redraw()
	elif target != null:
		queue_redraw()


func _draw() -> void:
	if target == null or not is_instance_valid(target) or view == null: return
	if not target.is_visible_in_tree(): return
	var view_rect := view.get_global_rect()
	var node_rect := target.get_global_rect()
	var local := Rect2(node_rect.position - view_rect.position, node_rect.size)
	local = local.grow(4.0)
	draw_style_box(_box(Color("f6c453"), Color(1.0, 0.78, 0.27, 0.2), 2), local)


func _box(border: Color, fill: Color, width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(4)
	return style

extends Node3D

## Stage dressing for hosts that opt in (the adventure does): the host's room is hidden,
## an open pop-up book lies on a dark desk under one warm lamp, the host's anchors move
## onto the pages, and its 2D chrome becomes ink on paper strips. undress() reverts all
## of it, so a live theme switch is lossless.

const KIT := preload("res://addons/openui/world3d/themes/paper/paper_kit.gd")
const BOOK_SIZE := Vector2(2.6, 1.62)
const DESK_Y := 0.62
const BOOK_TOP := 0.705
const PAGE_CURL := 0.018

## Anchor name -> [position, uniform scale] on the open book.
const ANCHORS := {
	# the map lies on the near half of the spread; choice cards stand along the head of the
	# book behind it, so their hints never sit on top of the map's pop-up landmarks
	"table": [Vector3(0.0, BOOK_TOP, 0.56), 1.0],
	"card_row": [Vector3(0.0, BOOK_TOP, -0.27), 0.72],
	"enemy_floor": [Vector3(-0.18, BOOK_TOP, 0.2), 0.82],
	"dice_tray": [Vector3(0.8, BOOK_TOP, 0.52), 0.9],
	"loot_spot": [Vector3(-0.05, BOOK_TOP, 0.4), 1.15],
	"purse": [Vector3(0.95, BOOK_TOP, 0.88), 0.9],
	"board": [Vector3(0.42, BOOK_TOP, 0.32), 1.0],
	"counter": [Vector3(0.0, BOOK_TOP, 0.42), 1.0],
	"shelf": [Vector3(0.0, BOOK_TOP, 0.1), 0.9],
}

var host: Node
var theme: Resource
var dressed := false
var _hidden: Dictionary = {}       # node -> previous visible
var _anchor_saved: Dictionary = {} # name -> Transform3D
var _camera_env: Environment
var _env: Environment
var _set := Node3D.new()
var _overrides: Dictionary = {}    # control instance id -> {key: [had, value]}
var _controls: Dictionary = {}     # control instance id -> weakref
var _restyle_clock := 0.0


func dress(next_host: Node, next_theme: Resource) -> void:
	host = next_host
	theme = next_theme
	if dressed: return
	dressed = true
	_hide_room()
	_build_set()
	_move_anchors()
	_reposition_after_switch()
	_set_environment()
	_restyle_chrome()
	set_process(true)


func undress() -> void:
	if not dressed: return
	dressed = false
	set_process(false)
	for node in _hidden:
		if is_instance_valid(node): (node as Node3D).visible = bool(_hidden[node])
	_hidden.clear()
	for child in _set.get_children(): child.queue_free()
	_restore_anchors()
	_reposition_after_switch()
	var camera := _camera()
	if camera != null: camera.environment = _camera_env
	_restore_chrome()


func _process(delta: float) -> void:
	_restyle_clock += delta
	if _restyle_clock > 0.4:
		_restyle_clock = 0.0
		_restyle_chrome()


# ------------------------------------------------------------------ room

func _keep(node: Node) -> bool:
	if node == self or node is Camera3D or node is Marker3D or node is CanvasLayer or node is WorldEnvironment: return true
	if node is OpenUIWorldView: return true
	return not node is Node3D


func _hide_room() -> void:
	for child in host.get_children():
		if _keep(child): continue
		var n := child as Node3D
		_hidden[n] = n.visible
		n.visible = false
	if _set.get_parent() == null:
		_set.name = "PaperSet"
		add_child(_set)


func _build_set() -> void:
	# desk: dark, ink-stained board that falls off into the dark
	var desk := MeshInstance3D.new()
	var desk_plane := PlaneMesh.new()
	desk_plane.size = Vector2(14, 10)
	desk.mesh = desk_plane
	var desk_mat := StandardMaterial3D.new()
	desk_mat.albedo_color = _knob("desk", Color("2e2520"))
	desk_mat.albedo_texture = KIT.GRAIN
	desk_mat.uv1_scale = Vector3(6, 6, 6)
	desk_mat.roughness = 0.78
	desk_mat.normal_enabled = true
	desk_mat.normal_texture = KIT.GRAIN_NORMAL
	desk_mat.normal_scale = 0.6
	desk.material_override = desk_mat
	desk.position = Vector3(0, DESK_Y, 0.3)
	_set.add_child(desk)
	var center := Vector3(0.0, DESK_Y, 0.42)
	# cloth boards, a page block, then the printed spread
	_box(center + Vector3(0, 0.018, 0), Vector3(BOOK_SIZE.x + 0.1, 0.036, BOOK_SIZE.y + 0.08), _cloth())
	var block := StandardMaterial3D.new()
	block.albedo_color = KIT.color(theme, "paper_shadow", KIT.SHADOW_PAPER).darkened(0.08)
	block.roughness = 0.95
	block.albedo_texture = KIT.GRAIN
	block.uv1_scale = Vector3(1, 40, 1)
	_box(center + Vector3(0, 0.036 + 0.017, 0), Vector3(BOOK_SIZE.x, 0.034, BOOK_SIZE.y), block)
	var page := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = BOOK_SIZE
	plane.subdivide_width = 96
	plane.subdivide_depth = 2
	page.mesh = plane
	var page_mat := KIT.material(KIT.tex("page_spread"), BOOK_SIZE * 0.5, theme)
	page_mat.set_shader_parameter("page_curl", PAGE_CURL)
	page_mat.set_shader_parameter("page_width", BOOK_SIZE.x)
	page.material_override = page_mat
	page.position = center + Vector3(0, BOOK_TOP - DESK_Y - PAGE_CURL - 0.002, 0)
	_set.add_child(page)
	# one warm lamp from the upper left
	var lamp := SpotLight3D.new()
	lamp.name = "PaperLamp"
	lamp.light_color = _knob("lamp_color", Color("ffe3c2"))
	lamp.light_energy = float(_knob("lamp_energy", 5.2))
	lamp.spot_range = 7.0
	lamp.spot_angle = float(_knob("lamp_angle", 34.0))
	lamp.spot_angle_attenuation = float(_knob("lamp_falloff", 2.2))
	lamp.spot_attenuation = 0.4
	lamp.shadow_enabled = true
	lamp.shadow_blur = 1.6
	lamp.shadow_bias = 0.02
	lamp.position = Vector3(-1.25, 3.1, 2.3)
	_set.add_child(lamp)
	lamp.look_at_from_position(lamp.position, Vector3(0.05, DESK_Y, 0.35))


## Stage knobs from the theme's part_styles.Stage (desk, lamp_color, lamp_energy, lamp_angle,
## lamp_falloff, cloth), else the built-in look.
func _knob(key: String, fallback: Variant) -> Variant:
	if theme != null and theme.has_method("style"): return theme.call("style", "Stage", key, fallback)
	return fallback


func _cloth() -> StandardMaterial3D:
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = _knob("cloth", Color("2b2a33"))
	cloth.roughness = 0.9
	cloth.albedo_texture = KIT.GRAIN
	cloth.uv1_scale = Vector3(4, 4, 4)
	return cloth


func _box(at: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = mat
	mesh.position = at
	_set.add_child(mesh)
	return mesh


# ------------------------------------------------------------------ anchors + camera

func _view() -> Node:
	for child in host.get_children():
		if child is OpenUIWorldView: return child
	return null


func _move_anchors() -> void:
	var view := _view()
	if view == null: return
	var anchors: Dictionary = view.get("_anchors")
	if not anchors.has("counter"):
		# a shop needs a counter; on the book it is the middle of the spread
		var counter := Marker3D.new()
		counter.name = "PaperCounterAnchor"
		add_child(counter)
		view.call("register_anchor", "counter", counter)
	var last: Node3D
	var last_name := ""
	for anchor_name in ANCHORS:
		var marker := anchors.get(anchor_name) as Node3D
		if marker == null or not is_instance_valid(marker): continue
		_anchor_saved[anchor_name] = marker.global_transform
		var spec: Array = ANCHORS[anchor_name]
		marker.global_transform = Transform3D(Basis().scaled(Vector3.ONE * float(spec[1])), spec[0])
		last = marker
		last_name = anchor_name
	if last != null: view.call("register_anchor", last_name, last)


## Place the parts on the moved anchors right away (this runs inside theme_changed). An animated
## switch keeps each part at its old size until its own turn, then lands it at the new one.
func _reposition_after_switch() -> void:
	var view := _view()
	if is_instance_valid(view) and view.has_method("_reposition_anchors"): view.call("_reposition_anchors")


func _restore_anchors() -> void:
	var view := _view()
	if view == null: return
	var anchors: Dictionary = view.get("_anchors")
	var last: Node3D
	var last_name := ""
	for anchor_name in _anchor_saved:
		var marker := anchors.get(anchor_name) as Node3D
		if marker == null or not is_instance_valid(marker): continue
		marker.global_transform = _anchor_saved[anchor_name]
		last = marker
		last_name = anchor_name
	_anchor_saved.clear()
	if last != null: view.call("register_anchor", last_name, last)


func _camera() -> Camera3D:
	var camera: Variant = host.get("camera")
	if camera is Camera3D: return camera
	return get_viewport().get_camera_3d() if is_inside_tree() else null


func _set_environment() -> void:
	var camera := _camera()
	if camera == null: return
	_camera_env = camera.environment
	if _env == null:
		var source: Variant = theme.get("environment")
		_env = (source as Environment).duplicate() if source is Environment else Environment.new()
	camera.environment = _env


# ------------------------------------------------------------------ 2D chrome

func _layers() -> Array[Node]:
	var out: Array[Node] = []
	for child in host.get_children():
		if child is CanvasLayer: out.append(child)
	return out


func _restyle_chrome() -> void:
	for layer in _layers():
		_restyle(layer)
		_stack_strips(layer)


## Strips are taller than bare lettering: the top-left stack (title, HP, gold) is re-spaced so
## no strip overlaps the one above it.
func _stack_strips(layer: Node) -> void:
	var stack: Array[Label] = []
	for child in layer.get_children():
		if child is Label and (child as Label).visible and (child as Label).position.x < 200.0 and (child as Label).position.y < 240.0:
			stack.append(child as Label)
	if stack.size() < 2: return
	stack.sort_custom(func(a: Label, b: Label) -> bool: return a.position.y < b.position.y)
	for i in range(1, stack.size()):
		var above := stack[i - 1]
		var floor_y := above.position.y + above.get_combined_minimum_size().y + 5.0
		if stack[i].position.y < floor_y:
			_set_prop(stack[i], "position", Vector2(stack[i].position.x, floor_y))

func _restyle(node: Node) -> void:
	# The theme picker and the part inspector style themselves from the theme resource; the
	# stream x-ray is a dark code view with its own syntax colours and stays as it is.
	if node.name == "OpenUIWorldThemePicker" or node is OpenUIPartInspector or node is OpenUIXRay: return
	if node.get_meta("openui_theme_skip", false): return
	if node is TextureRect and (node as TextureRect).texture is GradientTexture2D:
		_set_prop(node as Control, "self_modulate", Color(1, 1, 1, 0))
	elif node is Button:
		_style_button(node as Button)
	elif node is LineEdit:
		_style_line_edit(node as LineEdit)
	elif node is Label:
		_style_label(node as Label)
	elif node is HSlider:
		_style_slider(node as HSlider)
	elif node is PanelContainer or node is Panel:
		_set_override(node as Control, "stylebox", "panel", _paper_box(0.0, 14, true))
	for child in node.get_children(): _restyle(child)


func _style_label(label: Label) -> void:
	var size := label.get_theme_font_size("font_size")
	var big := size >= 20
	_set_override(label, "font", "font", KIT.font(theme, big))
	_set_override(label, "color", "font_color", KIT.color(theme, "ink", KIT.INK))
	_set_override(label, "color", "font_shadow_color", Color(0, 0, 0, 0))
	# Lettering that sits over the 3D view gets a pasted paper strip behind it.
	var over_scene := label.get_parent() is CanvasLayer or label.get_parent().get_class() == "Control"
	if over_scene and label.text.strip_edges().length() > 1:
		var speaker := label.get_theme_font_size("font_size") <= 22 and label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER
		if speaker:
			_set_override(label, "color", "font_color", KIT.color(theme, "accent", KIT.VERMILION))
			_set_override(label, "font", "font", KIT.font(theme, false))
		else:
			var strip := _paper_box(-0.03 if big else 0.0, 10, false)
			strip.content_margin_top = 4 if size >= 30 else 1
			strip.content_margin_bottom = 4 if size >= 30 else 1
			strip.shadow_size = 4
			_set_override(label, "stylebox", "normal", strip)


func _style_button(button: Button) -> void:
	_set_override(button, "font", "font", KIT.font(theme, false))
	_set_override(button, "color", "font_color", KIT.color(theme, "ink", KIT.INK))
	_set_override(button, "color", "font_hover_color", KIT.color(theme, "accent", KIT.VERMILION))
	_set_override(button, "color", "font_pressed_color", KIT.color(theme, "accent", KIT.VERMILION))
	_set_override(button, "stylebox", "normal", _paper_box(0.0, 8, true, 2))
	_set_override(button, "stylebox", "hover", _paper_box(0.0, 8, true, 2, true))
	_set_override(button, "stylebox", "pressed", _paper_box(0.0, 8, true, 2, true))
	_set_override(button, "stylebox", "focus", StyleBoxEmpty.new())


func _style_slider(slider: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = KIT.color(theme, "paper_shadow", KIT.SHADOW_PAPER)
	track.border_color = KIT.color(theme, "ink", KIT.INK)
	track.set_border_width_all(1)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	var filled := StyleBoxFlat.new()
	filled.bg_color = KIT.color(theme, "ink", KIT.INK)
	filled.content_margin_top = 3
	filled.content_margin_bottom = 3
	_set_override(slider, "stylebox", "slider", track)
	_set_override(slider, "stylebox", "grabber_area", filled)
	_set_override(slider, "stylebox", "grabber_area_highlight", filled)
	_set_override(slider, "icon", "grabber", _grabber(false))
	_set_override(slider, "icon", "grabber_highlight", _grabber(true))


static var _grabbers: Dictionary = {}


## A small cut-paper tab: ink rim, vermilion when held.
func _grabber(hot: bool) -> Texture2D:
	if _grabbers.has(hot): return _grabbers[hot]
	var size := 18
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var rim := KIT.color(theme, "ink", KIT.INK)
	var fill := KIT.color(theme, "accent", KIT.VERMILION) if hot else KIT.color(theme, "surface", KIT.PAPER)
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5 - size * 0.5, y + 0.5 - size * 0.5).length()
			if d <= size * 0.5 - 0.5:
				image.set_pixel(x, y, rim if d > size * 0.5 - 2.5 else fill)
	var texture := ImageTexture.create_from_image(image)
	_grabbers[hot] = texture
	return texture


func _style_line_edit(edit: LineEdit) -> void:
	_set_override(edit, "font", "font", KIT.font(theme, false))
	_set_override(edit, "color", "font_color", KIT.color(theme, "ink", KIT.INK))
	_set_override(edit, "color", "font_placeholder_color", KIT.color(theme, "ink", KIT.INK).lerp(KIT.PAPER, 0.5))
	_set_override(edit, "color", "caret_color", KIT.color(theme, "accent", KIT.VERMILION))
	var box := StyleBoxFlat.new()
	box.bg_color = Color(1, 1, 1, 0.35)
	box.border_color = KIT.color(theme, "ink", KIT.INK)
	box.border_width_bottom = 2
	box.set_content_margin_all(6)
	_set_override(edit, "stylebox", "normal", box)
	_set_override(edit, "stylebox", "focus", box)


func _paper_box(skew: float, margin: int, border: bool, border_width := 1, hot := false) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = KIT.color(theme, "surface", KIT.PAPER)
	box.set_content_margin_all(margin)
	box.content_margin_left = margin + 4
	box.content_margin_right = margin + 4
	box.skew = Vector2(skew, 0)
	box.shadow_color = Color(0, 0, 0, 0.35)
	box.shadow_size = 6
	box.shadow_offset = Vector2(2, 3)
	if border:
		box.border_color = KIT.color(theme, "accent", KIT.VERMILION) if hot else KIT.color(theme, "ink", KIT.INK)
		box.set_border_width_all(border_width)
	box.anti_aliasing = true
	return box


func _set_override(control: Control, kind: String, item: String, value: Variant) -> void:
	var id := control.get_instance_id()
	if not _overrides.has(id):
		_overrides[id] = {}
		_controls[id] = weakref(control)
	var saved: Dictionary = _overrides[id]
	var key := kind + ":" + item
	if not saved.has(key):
		match kind:
			"font": saved[key] = [control.has_theme_font_override(item), control.get_theme_font(item) if control.has_theme_font_override(item) else null]
			"color": saved[key] = [control.has_theme_color_override(item), control.get_theme_color(item) if control.has_theme_color_override(item) else null]
			"stylebox": saved[key] = [control.has_theme_stylebox_override(item), control.get_theme_stylebox(item) if control.has_theme_stylebox_override(item) else null]
			"icon": saved[key] = [control.has_theme_icon_override(item), control.get_theme_icon(item) if control.has_theme_icon_override(item) else null]
	elif kind == "stylebox" or kind == "icon":
		return  # already styled; keep the same box so layouts don't jitter
	match kind:
		"font": control.add_theme_font_override(item, value)
		"color": control.add_theme_color_override(item, value)
		"stylebox": control.add_theme_stylebox_override(item, value)
		"icon": control.add_theme_icon_override(item, value)


func _set_prop(control: Control, prop: String, value: Variant) -> void:
	var id := control.get_instance_id()
	if not _overrides.has(id):
		_overrides[id] = {}
		_controls[id] = weakref(control)
	var saved: Dictionary = _overrides[id]
	if not saved.has("prop:" + prop): saved["prop:" + prop] = [true, control.get(prop)]
	control.set(prop, value)


func _restore_chrome() -> void:
	for id in _overrides:
		var control := (_controls[id] as WeakRef).get_ref() as Control
		if control == null: continue
		var saved: Dictionary = _overrides[id]
		for key in saved:
			var parts := (key as String).split(":")
			var kind := parts[0]
			var item := parts[1]
			var had: bool = saved[key][0]
			var value: Variant = saved[key][1]
			match kind:
				"prop": control.set(item, value)
				"font":
					if had: control.add_theme_font_override(item, value)
					else: control.remove_theme_font_override(item)
				"color":
					if had: control.add_theme_color_override(item, value)
					else: control.remove_theme_color_override(item)
				"stylebox":
					if had: control.add_theme_stylebox_override(item, value)
					else: control.remove_theme_stylebox_override(item)
				"icon":
					if had: control.add_theme_icon_override(item, value)
					else: control.remove_theme_icon_override(item)
	_overrides.clear()
	_controls.clear()

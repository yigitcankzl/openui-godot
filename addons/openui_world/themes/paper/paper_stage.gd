extends Node3D

## Stage dressing for hosts that opt in (the adventure does): the host's room is hidden,
## an open pop-up book lies on a dark desk under one warm lamp, the host's anchors move
## onto the pages, and its 2D chrome becomes ink on paper strips. undress() reverts all
## of it, so a live theme switch is lossless.

const KIT := preload("res://addons/openui_world/themes/paper/paper_kit.gd")
const DRESSING := preload("res://addons/openui_world/themes/paper/paper_dressing.gd")
const BOOK_SIZE := Vector2(2.6, 1.62)
const DESK_Y := 0.62
const BOOK_TOP := 0.705
const PAGE_CURL := 0.018
const BLOTTER_MARGIN := Vector2(0.62, 0.56)
const LAMP_AT := Vector3(-0.85, 3.7, 1.75)
## Compatibility-renderer grade (see _compat_grade): in-shader exposure and saturation.
const COMPAT_EXPOSURE := 0.18
const COMPAT_SATURATION := 0.78
const INSPECTOR_FOOT := 62.0  # px kept free under the part inspector for the mode badge

## Anchor name -> [position, uniform scale] on the open book.
const ANCHORS := {
	# the map lies on the near half of the spread; choice cards stand along the head of the
	# book behind it, so their hints never sit on top of the map's pop-up landmarks
	"table": [Vector3(0.0, BOOK_TOP, 0.56), 1.0],
	"card_row": [Vector3(0.0, BOOK_TOP, -0.27), 0.72],
	"enemy_floor": [Vector3(-0.18, BOOK_TOP, 0.34), 0.82],
	"dice_tray": [Vector3(0.8, BOOK_TOP, 0.58), 0.9],
	"loot_spot": [Vector3(-0.05, BOOK_TOP, 0.5), 1.15],
	"purse": [Vector3(0.95, BOOK_TOP, 0.88), 0.9],
	"board": [Vector3(0.42, BOOK_TOP, 0.32), 1.0],
	"counter": [Vector3(0.0, BOOK_TOP, 0.5), 0.8],
	"shelf": [Vector3(0.0, BOOK_TOP, 0.1), 0.9],
	"scenery": [Vector3(0.0, BOOK_TOP, 0.26), 0.38],
}
## Where scenery may stand on the spread (half width, half depth in metres round the scenery
## anchor): inside the pages, so no piece hangs off the book; stored on the anchor in prop units.
const SCENERY_EXTENT := Vector2(1.24, 0.6)
const EXTENT_META := "openui_scenery_extent"

var host: Node
var theme: Resource
var dressed := false
var _hidden: Dictionary = {}       # node -> previous visible
var _anchor_saved: Dictionary = {} # name -> Transform3D
var _extent_saved: Variant = null   # the host's own scenery extent meta, if it had one
var _camera_env: Environment
var _env: Environment
var _camera_attributes: CameraAttributes
var _set := Node3D.new()
var _overrides: Dictionary = {}    # control instance id -> {key: [had, value]}
var _controls: Dictionary = {}     # control instance id -> weakref
var _restyle_clock := 0.0
var _chips: Dictionary = {}        # "texture|slice|pad" -> StyleBoxTexture, shared by the chrome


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
	if camera != null:
		camera.environment = _camera_env
		camera.attributes = _camera_attributes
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
	# The far left corner of the spread sits under the title and readouts in the screen's top
	# left: scenery standing there would be hidden or would make the host pull the view back.
	var corner := Marker3D.new()
	corner.name = "HudCornerKeepout"
	corner.position = Vector3(-0.98, BOOK_TOP, -0.5)
	corner.set_meta("openui_keepout", Vector2(0.4, 0.36))
	corner.set_meta("openui_keepout_open", true)
	corner.add_to_group("openui_scenery_keepout")
	_set.add_child(corner)
	# the middle of the spread toward its head: the buy/take prompt floats over the centre ware
	# there, and a tall cut-out behind the action reaches the top of the frame; scenery frames
	# the action from the sides instead
	var middle := Marker3D.new()
	middle.name = "BackMiddleKeepout"
	middle.position = Vector3(0.0, BOOK_TOP, -0.2)
	middle.set_meta("openui_keepout", Vector2(0.5, 0.25))
	middle.set_meta("openui_keepout_open", true)
	middle.add_to_group("openui_scenery_keepout")
	_set.add_child(middle)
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
	block.albedo_texture = DRESSING.page_edges()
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
	DRESSING.dress_page(page_mat)
	page.material_override = page_mat
	page.position = center + Vector3(0, BOOK_TOP - DESK_Y - PAGE_CURL - 0.002, 0)
	_set.add_child(page)
	_blotter(center)
	# one warm lamp, high and a little to the front left: every shadow a standee, card or
	# landmark throws lands on the pages or the blotter, never on the dark desk beyond
	var lamp := SpotLight3D.new()
	lamp.name = "PaperLamp"
	lamp.light_color = _knob("lamp_color", Color("ffe3c2"))
	lamp.light_energy = float(_knob("lamp_energy", 5.2))
	lamp.spot_range = 8.0
	lamp.spot_angle = float(_knob("lamp_angle", 34.0))
	lamp.spot_angle_attenuation = float(_knob("lamp_falloff", 2.2))
	lamp.spot_attenuation = 0.4
	lamp.shadow_enabled = true
	lamp.shadow_blur = 1.6
	lamp.shadow_bias = 0.02
	lamp.position = LAMP_AT
	_set.add_child(lamp)
	lamp.look_at_from_position(lamp.position, Vector3(0.0, DESK_Y, 0.3))
	DRESSING.build(_set, theme, center, BOOK_SIZE, BOOK_TOP, DESK_Y)


## A leather desk blotter under the book: the surface that catches the shadows behind the
## pop-ups. Tooled with a thin gilt rule and held by four leather corners.
func _blotter(center: Vector3) -> void:
	var size := BOOK_SIZE + BLOTTER_MARGIN * 2.0
	var leather := StandardMaterial3D.new()
	leather.albedo_color = _knob("blotter", Color("27382f"))
	leather.albedo_texture = KIT.GRAIN
	leather.uv1_scale = Vector3(3, 3, 3)
	leather.roughness = 0.72
	leather.normal_enabled = true
	leather.normal_texture = KIT.GRAIN_NORMAL
	leather.normal_scale = 0.9
	_box(Vector3(center.x, DESK_Y + 0.003, center.z), Vector3(size.x, 0.006, size.y), leather)
	var gilt := StandardMaterial3D.new()
	gilt.albedo_color = _knob("gilt", Color("b48f4e"))
	gilt.metallic = 0.75
	gilt.roughness = 0.38
	var inset := 0.07
	var w := 0.006
	var inner := size - Vector2(inset, inset) * 2.0
	for side in [-1.0, 1.0]:
		_box(Vector3(center.x, DESK_Y + 0.0062, center.z + side * inner.y * 0.5), Vector3(inner.x, 0.0006, w), gilt)
		_box(Vector3(center.x + side * inner.x * 0.5, DESK_Y + 0.0062, center.z), Vector3(w, 0.0006, inner.y), gilt)
	# leather corner pockets, darker and a touch raised
	var corner := StandardMaterial3D.new()
	corner.albedo_color = (_knob("blotter", Color("27382f")) as Color).darkened(0.18)
	corner.albedo_texture = KIT.GRAIN
	corner.roughness = 0.6
	var leg := 0.3
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var tool := SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			tool.set_normal(Vector3.UP)
			tool.set_uv(Vector2(0, 0))
			tool.add_vertex(Vector3.ZERO)
			# wind every triangle clockwise seen from above, so it faces the lamp
			var a := Vector3(-sx * leg, 0, 0)
			var b := Vector3(0, 0, -sz * leg)
			if sx * sz < 0.0:
				var swap := a
				a = b
				b = swap
			tool.set_uv(Vector2(1, 0))
			tool.add_vertex(a)
			tool.set_uv(Vector2(0, 1))
			tool.add_vertex(b)
			var tri := MeshInstance3D.new()
			tri.mesh = tool.commit()
			tri.material_override = corner
			tri.position = Vector3(center.x + sx * size.x * 0.5, DESK_Y + 0.0068, center.z + sz * size.y * 0.5)
			_set.add_child(tri)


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
		if anchor_name == "scenery":
			_extent_saved = marker.get_meta(EXTENT_META) if marker.has_meta(EXTENT_META) else null
			marker.set_meta(EXTENT_META, SCENERY_EXTENT / float(spec[1]))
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
		if anchor_name == "scenery":
			if _extent_saved == null: marker.remove_meta(EXTENT_META)
			else: marker.set_meta(EXTENT_META, _extent_saved)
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
	_camera_attributes = camera.attributes
	if _env == null:
		var source: Variant = theme.get("environment")
		_env = (source as Environment).duplicate() if source is Environment else Environment.new()
		if _compat(): _compat_grade(_env)
	camera.environment = _env
	if _compat(): camera.attributes = _compat_attributes(camera.attributes)


## Compatibility (the web build) blends each shadowed light into an 8-bit buffer before the
## tonemapper runs, so the lamp-lit page clips to white and AgX turns it flat grey. Expose the
## whole scene down in-shader and tonemap linearly instead: the page stays cream, as in Forward+.
static func _compat() -> bool:
	return str(RenderingServer.get_current_rendering_method()) == "gl_compatibility"


static func _compat_grade(env: Environment) -> void:
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0
	env.adjustment_enabled = true
	env.adjustment_saturation = COMPAT_SATURATION


static func _compat_attributes(current: CameraAttributes) -> CameraAttributes:
	var attributes := (current.duplicate() if current is CameraAttributesPractical else CameraAttributesPractical.new()) as CameraAttributesPractical
	attributes.exposure_multiplier = COMPAT_EXPOSURE
	return attributes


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
	if node is OpenUIPartInspector:
		_fit_inspector(node)
		return
	if node.name == "OpenUIWorldThemePicker" or node is OpenUIXRay: return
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
	elif (node is PanelContainer or node is Panel) and node.get_parent() is CanvasLayer and (node as Control).is_visible_in_tree() and (node as Control).size.y > 8.0 and (node as Control).size.y < 60.0:
		# a small chip over the view (the replay / live badge) is a ticket stub too
		_set_override(node as Control, "stylebox", "panel", _chip("hud_ticket", Rect2(52, 17, 18, 19), Rect2(38, 3, 10, 4)))
	elif node is PanelContainer or node is Panel:
		_set_override(node as Control, "stylebox", "panel", _paper_box(0.0, 14, true))
	for child in node.get_children(): _restyle(child)


func _style_label(label: Label) -> void:
	var size := label.get_theme_font_size("font_size")
	var big := size >= 20
	_set_override(label, "font", "font", KIT.font(theme, big))
	_set_override(label, "color", "font_color", KIT.color(theme, "ink", KIT.INK))
	_set_override(label, "color", "font_shadow_color", Color(0, 0, 0, 0))
	# Lettering that sits over the 3D view is pasted on paper: a strip torn from a page for
	# titles and lines, a ticket stub for the small counters, a tab for the speaker's name.
	var over_scene := label.get_parent() is CanvasLayer or label.get_parent().get_class() == "Control"
	if not over_scene or label.text.strip_edges().length() <= 1: return
	# a spoken line stepped down to fit a narrow view (_fit_one_line) is still a line, not a name
	var speaker := size <= 22 and label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER and not label.has_meta("paper_one_line")
	if speaker:
		_set_override(label, "color", "font_color", KIT.color(theme, "accent", KIT.VERMILION))
		_set_override(label, "font", "font", KIT.font(theme, false))
		_speaker_tab(label)
		return
	var counter := size < 30 and label.position.x < 200.0 and label.position.y < 240.0 and label.horizontal_alignment != HORIZONTAL_ALIGNMENT_CENTER
	if counter:
		_set_override(label, "stylebox", "normal", _chip("hud_ticket", Rect2(52, 17, 18, 19), Rect2(40, 3, 12, 4)))
	elif size >= 30 and label.position.y < 240.0:
		_set_override(label, "stylebox", "normal", _chip("hud_title", Rect2(28, 20, 28, 28), Rect2(14, 2, 16, 14)))
	else:
		_set_override(label, "stylebox", "normal", _chip("hud_strip", Rect2(28, 20, 28, 24), Rect2(16, 6, 16, 8)))
	if label.autowrap_mode != TextServer.AUTOWRAP_OFF and label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
		_fit_one_line(label)


## The part inspector's sheet ends above the bottom-right badge instead of running under it.
func _fit_inspector(inspector: Node) -> void:
	var panel := inspector.get_node_or_null("PartInspector") as Control
	if panel != null and panel.offset_bottom > -INSPECTOR_FOOT: _set_prop(panel, "offset_bottom", -INSPECTOR_FOOT)


## A paper chip from one of the HUD textures (tools/paper_art: hud_*), tinted to the theme's
## paper. `slice` is the 9-slice margin in texture pixels (left, top, right, bottom as
## position/size), `pad` the content margin on screen.
func _chip(texture_name: String, slice: Rect2, pad: Rect2) -> StyleBox:
	var key := "%s|%s|%s" % [texture_name, slice, pad]
	if _chips.has(key): return _chips[key]
	var texture := KIT.tex(texture_name)
	if texture == null: return _paper_box(0.0, 10, false)
	var box := StyleBoxTexture.new()
	_chips[key] = box
	box.texture = texture
	box.modulate_color = KIT.color(theme, "surface", KIT.PAPER)
	box.texture_margin_left = slice.position.x
	box.texture_margin_top = slice.position.y
	box.texture_margin_right = slice.size.x
	box.texture_margin_bottom = slice.size.y
	# the texture has 14 px of air (and the baked shadow) round the paper: draw it outside
	# the control, so the paper itself lines up with the control's rect
	box.expand_margin_left = 14
	box.expand_margin_top = 14
	box.expand_margin_right = 14
	box.expand_margin_bottom = 14
	box.content_margin_left = pad.position.x
	box.content_margin_top = pad.position.y
	box.content_margin_right = pad.size.x
	box.content_margin_bottom = pad.size.y
	return box


## The speaker's name is a small tab pasted on the top edge of the line below it, sized to
## the name, so the book's gutter never runs through its letters.
func _speaker_tab(label: Label) -> void:
	_set_override(label, "stylebox", "normal", _chip("hud_strip", Rect2(24, 18, 24, 20), Rect2(12, 1, 12, 2)))
	var font := label.get_theme_font("font")
	var width := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x + 24.0
	_set_prop(label, "anchor_left", 0.5)
	_set_prop(label, "anchor_right", 0.5)
	_set_prop(label, "offset_left", -width * 0.5)
	_set_prop(label, "offset_right", width * 0.5)


## A spoken line stays on one line: when the strip narrows (the part inspector opens beside
## it) the lettering steps down a few sizes instead of wrapping.
func _fit_one_line(label: Label) -> void:
	label.set_meta("paper_one_line", true)
	var id := label.get_instance_id()
	if not _overrides.has(id) or not (_overrides[id] as Dictionary).has("size:font_size"):
		_set_override(label, "size", "font_size", label.get_theme_font_size("font_size"))
	var natural := int(_overrides[id]["size:font_size"][2])
	var box := label.get_theme_stylebox("normal")
	var room := label.size.x - (box.get_margin(SIDE_LEFT) + box.get_margin(SIDE_RIGHT) if box != null else 0.0) - 8.0
	var font := label.get_theme_font("font")
	var fit := natural
	while fit > 20 and font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fit).x > room: fit -= 1
	if label.get_theme_font_size("font_size") != fit: label.add_theme_font_size_override("font_size", fit)


func _style_button(button: Button) -> void:
	_set_override(button, "font", "font", KIT.font(theme, false))
	_set_override(button, "color", "font_color", KIT.color(theme, "ink", KIT.INK))
	_set_override(button, "color", "font_hover_color", KIT.color(theme, "accent", KIT.VERMILION))
	_set_override(button, "color", "font_pressed_color", KIT.color(theme, "accent", KIT.VERMILION))
	var over_scene := button.get_parent() is CanvasLayer
	if over_scene:
		# a hint over the view is a ticket stub, like the counters
		var ticket := _chip("hud_ticket", Rect2(52, 17, 18, 19), Rect2(40, 4, 12, 5))
		_set_override(button, "stylebox", "normal", ticket)
		_set_override(button, "stylebox", "hover", ticket)
		_set_override(button, "stylebox", "pressed", ticket)
	else:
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
			# [had an override, its value, the size the control would have without us]
			"size": saved[key] = [control.has_theme_font_size_override(item), control.get_theme_font_size(item) if control.has_theme_font_size_override(item) else null, value]
	elif kind == "stylebox" or kind == "icon" or kind == "size":
		return  # already styled; keep the same box so layouts don't jitter
	match kind:
		"font": control.add_theme_font_override(item, value)
		"color": control.add_theme_color_override(item, value)
		"stylebox": control.add_theme_stylebox_override(item, value)
		"icon": control.add_theme_icon_override(item, value)
		"size": control.add_theme_font_size_override(item, value)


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
				"size":
					if had: control.add_theme_font_size_override(item, value)
					else: control.remove_theme_font_size_override(item)
	_overrides.clear()
	_controls.clear()

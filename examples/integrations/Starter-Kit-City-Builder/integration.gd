extends Node3D

const SPEC := "res://addons/openui/library/game.spec.json"
const RECORDING := "res://examples/integrations/Starter-Kit-City-Builder/city_advisor.oui"
const THUMBS := "res://examples/integrations/Starter-Kit-City-Builder/thumbs/"
const SAMPLE_MAP := "res://sample map/map.res"
const DIRECTOR := "res://examples/integrations/demo_director.gd"
const FONT := "res://fonts/lilita_one_regular.ttf"
## Structure indices in the game's Builder.structures array, by model name.
const STRUCTURES := {"road-straight-lightposts": 1, "pavement-fountain": 6, "building-small-a": 7, "building-small-b": 8, "building-small-c": 9, "building-small-d": 10, "building-garage": 11, "grass-trees-tall": 14}

## Kenney's flat UI: white rounded cards with a darker bottom lip, chunky Lilita One type.
class KenneyTheme:
	extends OpenUITheme
	func panel(soft := false) -> StyleBoxFlat:
		var box := _box(Color("f4f5fb") if soft else Color.WHITE, radius, gap * 3)
		box.border_width_bottom = 5
		box.border_color = Color("d3d6e6")
		return box
	func _box(color_value: Color, radius_value: float, padding: int) -> StyleBoxFlat:
		var box := super._box(color_value, radius_value, padding)
		if color_value.a > 0.95:
			box.border_width_bottom = 4
			box.border_color = color_value.darkened(0.22)
		return box
	func _outlined_box(color_value: Color, border_color_value: Color, radius_value: float, padding: int, border := 1) -> StyleBoxFlat:
		var box := super._outlined_box(color_value, border_color_value, radius_value, padding, maxi(border, 3))
		box.border_width_bottom = maxi(border, 3) + 3
		return box

var builder: Node3D
var view: OpenUIView
var panel := PanelContainer.new()
var chip := Label.new()
var director
var font: Font
var built: Dictionary = {}

func _ready() -> void:
	await get_tree().process_frame
	font = load(FONT) as Font if ResourceLoader.exists(FONT) else null
	builder = $Game/Builder
	_load_sample_city()
	_stage_camera()
	_build_panel()
	var director_script := load(DIRECTOR) as Script
	if director_script != null and director_script.call("enabled"):
		director = director_script.new()
		add_child(director)
		_run_demo()
	else:
		await _stream_advisor()

## The game's own sample city (the map its "load resources" key restores), so the advisor has a town to plan.
func _load_sample_city() -> void:
	var sample := load(SAMPLE_MAP)
	if sample == null: return
	builder.gridmap.clear()
	builder.map = sample.duplicate(true)
	for cell in builder.map.structures:
		builder.gridmap.set_cell_item(Vector3i(cell.position.x, 0, cell.position.y), cell.structure, cell.orientation)
	builder.update_cash()

func _build_panel() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 30
	add_child(layer)
	var viewport_size := get_viewport().get_visible_rect().size
	panel.size = Vector2(452, viewport_size.y - 40.0)
	panel.position = Vector2(viewport_size.x - panel.size.x - 20.0, 20)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("e9ebf5")
	style.set_corner_radius_all(20)
	style.border_width_bottom = 7
	style.border_color = Color("c3c7db")
	style.shadow_color = Color(0.17, 0.19, 0.33, 0.18)
	style.shadow_size = 14
	style.shadow_offset = Vector2(0, 6)
	style.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)
	# Stop the builder's click-to-place while the pointer is over the panel, so a Build press is not also a map click.
	panel.mouse_entered.connect(func() -> void: builder.set_process(false))
	panel.mouse_exited.connect(func() -> void: builder.set_process(true))
	view = OpenUIView.new()
	view.library = OpenUIComponentRegistry.from_file(SPEC)
	view.reveal_pacing = true
	panel.add_child(view)
	_apply_kenney_theme()
	view.register_tool("get_city_state", func(_args: Dictionary) -> Variant: return _city_state())
	view.register_tool("build_structure", _build_structure)
	chip.text = "RECORDED REPLAY"
	chip.add_theme_font_size_override("font_size", 13)
	chip.add_theme_color_override("font_color", Color.WHITE)
	if font != null: chip.add_theme_font_override("font", font)
	var chip_box := StyleBoxFlat.new()
	chip_box.bg_color = Color("434968")
	chip_box.set_corner_radius_all(9)
	chip_box.content_margin_left = 9; chip_box.content_margin_right = 9; chip_box.content_margin_top = 2; chip_box.content_margin_bottom = 3
	chip.add_theme_stylebox_override("normal", chip_box)
	chip.position = panel.position + Vector2(panel.size.x - 150, -9)
	layer.add_child(chip)

func _apply_kenney_theme() -> void:
	var ui := KenneyTheme.new()
	ui.background = Color("b3b9cf")
	ui.surface = Color.WHITE
	ui.ink = Color("3b4163")
	ui.muted = Color("7d83a3")
	ui.faint = Color("a9aecb")
	ui.info = Color("5b8def")
	ui.success = Color("3fbf7f")
	ui.warning = Color("f5a524")
	ui.danger = Color("ec5f59")
	ui.purple = Color("8f6ae6")
	ui.chart1 = Color("ffc845")
	ui.radius = 12.0
	ui.gap = 4
	ui.text_scale = 1.0
	if font != null:
		ui.body_font = font
		ui.display_font = font
	view.library.ui_theme = ui
	view.theme = ui.build()
	view.theme.set_stylebox("panel", "PanelContainer", StyleBoxEmpty.new())
	view.theme.set_font_size("font_size", "Button", 18)

func _stream_advisor() -> void:
	view.reset()
	var program := FileAccess.get_file_as_string(RECORDING)
	var step := maxi(12, program.length() / 70)
	for offset in range(0, program.length(), step):
		view.push(program.substr(offset, step))
		await get_tree().create_timer(1.0 / 30.0).timeout
	view.end_stream()

func _city_state() -> Dictionary:
	var prices := {}
	var thumbs := {}
	for model_name in STRUCTURES:
		var index: int = STRUCTURES[model_name]
		var key := str(model_name).replace("-", "_")
		prices[key] = builder.structures[index].price
		thumbs[key] = THUMBS + str(model_name) + ".png"
	return {"cash": builder.map.cash, "prices": prices, "thumbs": thumbs, "built": built.keys()}

## Places a structure on a lot exactly like the game's own build action (GridMap cell + cash), with a pop-in.
func _build_structure(args: Dictionary) -> Variant:
	var model_name := str(args.get("structure", ""))
	if not STRUCTURES.has(model_name): return {"ok": false, "error": "unknown structure"}
	var index: int = STRUCTURES[model_name]
	var cell := Vector3i(int(args.get("x", 0)), 0, int(args.get("z", 0)))
	var price := int(builder.structures[index].price)
	if builder.map.cash < price: return {"ok": false, "error": "not enough cash"}
	var orientation: int = builder.gridmap.get_orthogonal_index_from_basis(Basis.IDENTITY.rotated(Vector3.UP, deg_to_rad(float(args.get("rotation", 0)))))
	var previous: int = builder.gridmap.get_cell_item(cell)
	builder.gridmap.set_cell_item(cell, -1)
	if previous != index:
		builder.map.cash -= price
		builder.update_cash()
	built[model_name + "@%d,%d" % [cell.x, cell.z]] = true
	_pop_in(index, cell, orientation)
	_float_cost(cell, price)
	_focus_camera(cell)
	return _city_state()

func _pop_in(index: int, cell: Vector3i, orientation: int) -> void:
	var model := builder.structures[index].model.instantiate() as Node3D
	add_child(model)
	model.global_transform = Transform3D(builder.gridmap.get_basis_with_orthogonal_index(orientation), Vector3(cell.x, 0, cell.z))
	model.scale = Vector3(0.2, 0.05, 0.2)
	var tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(model, "scale", Vector3.ONE, 0.45)
	tween.tween_callback(func() -> void:
		builder.gridmap.set_cell_item(cell, index, orientation)
		model.queue_free()
	)

func _float_cost(cell: Vector3i, price: int) -> void:
	var label := Label3D.new()
	label.text = "-$%d" % price
	label.font_size = 72
	label.outline_size = 18
	label.outline_modulate = Color("3b4163")
	label.pixel_size = 0.008
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.render_priority = 10
	if font != null: label.font = font
	add_child(label)
	label.position = Vector3(cell.x, 1.3, cell.z)
	var tween := label.create_tween().set_parallel(true)
	tween.tween_property(label, "position:y", 2.3, 1.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 0.5).set_delay(1.1)
	tween.tween_property(label, "outline_modulate:a", 0.0, 0.5).set_delay(1.1)
	tween.chain().tween_callback(label.queue_free)

## Glides the game's own camera rig toward the new lot (left of the panel), using its lerped targets.
func _focus_camera(cell: Vector3i) -> void:
	var view_node := $Game/View as Node3D
	if view_node == null: return
	var right := view_node.global_transform.basis.x
	right.y = 0.0
	view_node.set("camera_position", Vector3(cell.x, 0, cell.z) + right.normalized() * 3.6)
	view_node.set("zoom", 32.0)

func _stage_camera() -> void:
	var view_node := $Game/View as Node3D
	if view_node == null: return
	view_node.set("camera_position", Vector3(4.4, 0.0, 0.6))
	view_node.set("camera_rotation", Vector3(-35.0, 45.0, 0.0))
	view_node.set("zoom", 44.0)
	view_node.position = view_node.get("camera_position")
	view_node.rotation_degrees = view_node.get("camera_rotation")
	var camera := view_node.get_node_or_null("Camera") as Node3D
	if camera != null: camera.position = Vector3(0, 0, 44.0)

# --- demo staging (OPENUI_DEMO=1 only): stream, glide to the first Build button, click, hold ---

func _run_demo() -> void:
	builder.set_process(false)
	builder.selector.visible = false
	panel.modulate.a = 0.0
	chip.modulate.a = 0.0
	await director.lead_in()
	create_tween().tween_property(panel, "modulate:a", 1.0, 0.25)
	create_tween().tween_property(chip, "modulate:a", 1.0, 0.25)
	await director.wait(0.25)
	await _stream_advisor()
	await director.wait(0.5)
	await director.capture("OPENUI_SHOT_BEFORE")
	var button := _first_button("pickHouse")
	if button != null:
		var target := button.get_global_rect().get_center()
		director.show_pointer_at(target + Vector2(-260, 210))
		await director.glide_to(target, 0.65)
		await director.wait(0.15)
		await director.click(get_viewport(), target)
	await director.wait(0.5)
	director.hide_pointer(get_viewport())
	await director.wait(0.6)
	await director.capture("OPENUI_SHOT_AFTER")
	await director.wait(1.4)
	get_tree().quit()

func _first_button(statement_id: String) -> Button:
	var node := view.statement_node(statement_id)
	if node == null: return null
	var buttons := node.find_children("*", "Button", true, false)
	return buttons[0] as Button if not buttons.is_empty() else null

extends Node3D

const SPEC := "res://addons/openui/library/game.spec.json"
const RECORDING := "res://examples/integrations/Starter-Kit-City-Builder/city_advisor.oui"
const SHOT_OUTPUT_ENV := "OPENUI_SHOT_OUT"
const SHOT_DELAY_ENV := "OPENUI_SHOT_DELAY"
const SHOT_MODE_ENV := "OPENUI_CITY_SHOT"

var builder: Node3D
var view: OpenUIView
var status := Label.new()
var shot_mode := ""

func _ready() -> void:
	await get_tree().process_frame
	shot_mode = OS.get_environment(SHOT_MODE_ENV).strip_edges().to_lower()
	builder = $Game/Builder
	_seed_showcase_town()
	_build_panel()
	_stage_camera()
	if shot_mode != "":
		await _stream_advisor()
		if shot_mode == "after":
			_select_structure({"index": 11})
			view.refresh_queries()
	elif OS.get_environment("OPENUI_CITY_STATIC") == "1":
		view.set_program(FileAccess.get_file_as_string(RECORDING))
	else:
		await _stream_advisor()
	_schedule_shot_capture()

func _build_panel() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 30
	add_child(layer)
	var panel := PanelContainer.new()
	var viewport_size := get_viewport().get_visible_rect().size
	panel.position = Vector2(maxf(24.0, viewport_size.x - 454.0), 56)
	panel.size = Vector2(420, min(520.0, viewport_size.y - 110.0))
	var style := StyleBoxFlat.new()
	style.bg_color = Color("eef4ff", 0.95)
	style.border_color = Color("b5c5df")
	style.set_border_width_all(3)
	style.set_corner_radius_all(18)
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + side, 16)
	panel.add_child(margin)
	view = OpenUIView.new()
	view.library = OpenUIComponentRegistry.from_file(SPEC)
	view.theme_preset = "default_dark"
	view.reveal_pacing = true
	view.scroll_overflow = true
	view.scale = Vector2(0.92, 0.92)
	_apply_kenney_theme()
	margin.add_child(view)
	view.register_tool("get_city_state", func(_args: Dictionary) -> Variant: return _city_state())
	view.register_tool("select_structure", _select_structure)
	var heading := Label.new()
	heading.text = "CITY ADVISOR"
	heading.position = panel.position + Vector2(18, -36)
	heading.add_theme_color_override("font_color", Color("2f4f77"))
	heading.add_theme_font_size_override("font_size", 24)
	var kit_font := _kit_font()
	if kit_font != null:
		heading.add_theme_font_override("font", kit_font)
	layer.add_child(heading)
	status.position = panel.position + Vector2(24, panel.size.y + 10)
	status.add_theme_color_override("font_color", Color("294561"))
	status.add_theme_font_size_override("font_size", 15)
	if kit_font != null:
		status.add_theme_font_override("font", kit_font)
	status.text = "Planner linked to live Builder selection"
	layer.add_child(status)

func _stream_advisor() -> void:
	if view == null: return
	view.reset()
	var program := FileAccess.get_file_as_string(RECORDING)
	for offset in range(0, program.length(), 26):
		view.push(program.substr(offset, 26))
		await get_tree().create_timer(0.03).timeout
	view.end_stream()

func _city_state() -> Dictionary:
	var choices: Array[Dictionary] = []
	for i in range(builder.structures.size()):
		choices.append({"index": i, "price": builder.structures[i].price})
	return {"cash": builder.map.cash, "selected_index": builder.index, "structures": choices}

func _select_structure(args: Dictionary) -> Variant:
	var index := int(args.get("index", -1))
	if index < 0 or index >= builder.structures.size():
		return {"ok": false, "error": "unknown structure"}
	builder.index = index
	builder.update_structure()
	_move_selector_for_preview(Vector3i(1, 0, 2))
	status.text = "Selected structure %d · world preview is live" % index
	return _city_state()

func _seed_showcase_town() -> void:
	if builder == null: return
	builder.gridmap.clear()
	builder.map.cash = 10000
	builder.map.structures.clear()
	var layout: Array[Dictionary] = [
		{"index": 12, "pos": Vector3i(-2, 0, 0), "rot": 0.0},
		{"index": 12, "pos": Vector3i(-1, 0, 0), "rot": 0.0},
		{"index": 12, "pos": Vector3i(0, 0, 0), "rot": 0.0},
		{"index": 12, "pos": Vector3i(1, 0, 0), "rot": 0.0},
		{"index": 12, "pos": Vector3i(2, 0, 0), "rot": 0.0},
		{"index": 0, "pos": Vector3i(-1, 0, 1), "rot": 0.0},
		{"index": 4, "pos": Vector3i(0, 0, 1), "rot": 0.0},
		{"index": 0, "pos": Vector3i(1, 0, 1), "rot": 0.0},
		{"index": 2, "pos": Vector3i(-1, 0, 2), "rot": 90.0},
		{"index": 3, "pos": Vector3i(0, 0, 2), "rot": 0.0},
		{"index": 2, "pos": Vector3i(1, 0, 2), "rot": 270.0},
		{"index": 7, "pos": Vector3i(-2, 0, 1), "rot": 90.0},
		{"index": 8, "pos": Vector3i(2, 0, 1), "rot": 270.0},
		{"index": 9, "pos": Vector3i(-2, 0, 2), "rot": 0.0},
		{"index": 10, "pos": Vector3i(2, 0, 2), "rot": 180.0},
		{"index": 11, "pos": Vector3i(0, 0, 3), "rot": 0.0},
		{"index": 13, "pos": Vector3i(-1, 0, 3), "rot": 0.0},
		{"index": 13, "pos": Vector3i(1, 0, 3), "rot": 0.0},
	]
	var spent := 0
	for entry in layout:
		var index := int(entry.index)
		var position := entry.pos as Vector3i
		var orientation := _orientation_from_degrees(float(entry.rot))
		if builder.gridmap.get_cell_item(position) != index:
			spent += int(builder.structures[index].price)
		builder.gridmap.set_cell_item(position, index, orientation)
	builder.map.cash = maxi(0, 10000 - spent)
	builder.update_cash()
	builder.index = 7
	builder.update_structure()
	_move_selector_for_preview(Vector3i(1, 0, 2))

func _orientation_from_degrees(degrees: float) -> int:
	var basis := Basis.IDENTITY.rotated(Vector3.UP, deg_to_rad(degrees))
	return builder.gridmap.get_orthogonal_index_from_basis(basis)

func _move_selector_for_preview(cell: Vector3i) -> void:
	builder.selector.position = Vector3(cell.x, 0.0, cell.z)

func _stage_camera() -> void:
	var view_node := $Game/View as Node3D
	if view_node == null: return
	view_node.set("camera_position", Vector3(0.4, 0.0, 0.8))
	view_node.set("camera_rotation", Vector3(38.0, -40.0, 0.0))
	view_node.set("zoom", 19.0)
	view_node.position = view_node.get("camera_position")
	view_node.rotation_degrees = view_node.get("camera_rotation")

func _apply_kenney_theme() -> void:
	if view == null or view.library == null: return
	var ui := OpenUITheme.default_dark()
	ui.background = Color("dbe9f9")
	ui.surface = Color("f5f9ff")
	ui.ink = Color("28415d")
	ui.muted = Color("5f7692")
	ui.faint = Color("96aac2")
	ui.info = Color("4b79ad")
	ui.success = Color("53a87f")
	ui.warning = Color("d39d48")
	ui.danger = Color("cc6c64")
	ui.chart1 = Color("4b79ad")
	ui.radius = 12.0
	ui.gap = 3
	ui.text_scale = 0.95
	var font := _kit_font()
	if font != null:
		ui.body_font = font
		ui.display_font = font
	view.library.ui_theme = ui
	view.theme = ui.build()

func _kit_font() -> Font:
	var path := "res://fonts/lilita_one_regular.ttf"
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Font

func _schedule_shot_capture() -> void:
	var output := OS.get_environment(SHOT_OUTPUT_ENV).strip_edges()
	if output.is_empty(): return
	var delay := 5.0
	var delay_text := OS.get_environment(SHOT_DELAY_ENV).strip_edges()
	if not delay_text.is_empty():
		delay = maxf(0.5, float(delay_text))
	get_tree().create_timer(delay).timeout.connect(_capture_shot.bind(output), CONNECT_ONE_SHOT)

func _capture_shot(output_path: String) -> void:
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png(output_path)
	get_tree().quit()

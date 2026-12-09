extends Node3D

const SPEC := "res://addons/openui/library/game.spec.json"
const RECORDING := "res://examples/integrations/Starter-Kit-City-Builder/city_advisor.oui"

var builder: Node3D
var view: OpenUIView
var status := Label.new()

func _ready() -> void:
	await get_tree().process_frame
	builder = $Game/Builder
	_build_panel()
	if OS.get_environment("OPENUI_CITY_STATIC") == "1":
		view.set_program(FileAccess.get_file_as_string(RECORDING))
	else:
		_stream_advisor()

func _build_panel() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 30
	add_child(layer)
	var panel := PanelContainer.new()
	var viewport_size := get_viewport().get_visible_rect().size
	panel.position = Vector2(viewport_size.x - 580, 60)
	panel.size = Vector2(540, min(610.0, viewport_size.y - 110.0))
	var style := StyleBoxFlat.new()
	style.bg_color = Color("172434", 0.96)
	style.border_color = Color("d6a84f")
	style.set_border_width_all(3)
	style.set_corner_radius_all(10)
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + side, 20)
	panel.add_child(margin)
	view = OpenUIView.new()
	view.library = OpenUIComponentRegistry.from_file(SPEC)
	view.theme_preset = "default_dark"
	view.reveal_pacing = true
	view.scale = Vector2(0.82, 0.82)
	margin.add_child(view)
	view.register_tool("get_city_state", func(_args: Dictionary) -> Variant: return _city_state())
	view.register_tool("select_structure", _select_structure)
	var heading := Label.new()
	heading.text = "CITY ADVISOR  ·  OPENUI"
	heading.position = panel.position + Vector2(24, -42)
	heading.add_theme_color_override("font_color", Color("f5d27b"))
	heading.add_theme_font_size_override("font_size", 18)
	layer.add_child(heading)
	status.position = panel.position + Vector2(24, panel.size.y + 10)
	status.add_theme_color_override("font_color", Color("d7e3ed"))
	status.text = "Ask what to build next · choices update the builder"
	layer.add_child(status)

func _stream_advisor() -> void:
	var program := FileAccess.get_file_as_string(RECORDING)
	for offset in range(0, program.length(), 24):
		view.push(program.substr(offset, 24))
		await get_tree().create_timer(0.04).timeout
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
	status.text = "Selected structure %d · place it with left click" % index
	return _city_state()

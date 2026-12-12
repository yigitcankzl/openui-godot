extends Node3D

const SPEC := "res://addons/openui/library/game.spec.json"
const RECORDING := "res://examples/integrations/Starter-Kit-City-Builder/city_advisor.oui"
const THUMBS := "res://examples/integrations/Starter-Kit-City-Builder/thumbs/"
const SAMPLE_MAP := "res://sample map/map.res"
const DIRECTOR := "res://examples/integrations/demo_director.gd"
const CAPTION := "res://examples/integrations/stream_caption.gd"
## Hand-authored OpenUI Lang answer (not a model recording) that the city renders into its own grid.
const PLAN := "res://examples/integrations/Starter-Kit-City-Builder/east_end.oui"
const PLAN_REQUEST := "\"Extend Main Street east: homes, a garage, a park and a fountain square.\""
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
var scene: OpenUISceneRenderer
var caption: CanvasLayer
var planned: Dictionary = {} # cell -> [structure index, orientation, lit] placed by the plan
var instant := false
var spent_label: Label3D
var spent_total := 0
var spent_serial := 0

func _ready() -> void:
	await get_tree().process_frame
	font = load(FONT) as Font if ResourceLoader.exists(FONT) else null
	builder = $Game/Builder
	_load_sample_city()
	_stage_camera()
	_build_panel()
	_build_scene_renderer()
	if OS.get_environment("OPENUI_INGAME_TEST") == "1":
		_world_selftest()
		return
	var director_script := load(DIRECTOR) as Script
	if director_script != null and director_script.call("enabled"):
		director = director_script.new()
		add_child(director)
		if OS.get_environment("OPENUI_DEMO_BEAT") == "world": _run_world_demo()
		else: _run_demo()
	else:
		await _stream_advisor()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).physical_keycode == KEY_P:
		_play_plan()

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

# --- in-game plan: OpenUI Lang rendered into the city itself (P replays it) ---

## Building(kind, x, z, facing?), Road(from, to, lights?), Park(x, z, trees?), Plaza(x, z, fountain?):
## each statement places the game's own structures on its GridMap and pays for them from its cash.
func _build_scene_renderer() -> void:
	scene = OpenUISceneRenderer.new()
	scene.name = "OpenUICityPlan"
	add_child(scene)
	var kinds := {"house_a": 7, "house_b": 8, "house_c": 9, "house_d": 10, "garage": 11}
	scene.register("Building(kind: \"house_a\" | \"house_b\" | \"house_c\" | \"house_d\" | \"garage\", x: number, z: number, facing?: \"south\" | \"east\" | \"north\" | \"west\")",
		func(p: Dictionary) -> Variant: return _place_all([[Vector3i(int(p.x), 0, int(p.z)), kinds[p.kind], _facing(p)]]),
		Callable(), _clear_cells, "A house or garage on one lot, its door toward `facing`.")
	scene.register("Road(from: number[], to: number[], lights?: boolean)", _place_road, Callable(), _clear_cells,
		"Road cells from [x, z] to [x, z] (along x, then z); joins other roads with corners and junctions.")
	scene.register("Park(x: number, z: number, trees?: \"none\" | \"some\" | \"tall\")",
		func(p: Dictionary) -> Variant: return _place_all([[Vector3i(int(p.x), 0, int(p.z)), {"none": 12, "some": 13, "tall": 14}[p.get("trees", "some")], 0]]),
		Callable(), _clear_cells, "Grass with trees on one lot.")
	scene.register("Plaza(x: number, z: number, fountain?: boolean)",
		func(p: Dictionary) -> Variant: return _place_all([[Vector3i(int(p.x), 0, int(p.z)), 6 if p.get("fountain", false) else 5, 0]]),
		Callable(), _clear_cells, "Paved square on one lot, optionally with a fountain.")
	scene.node_created.connect(func(_key: String, type_name: String, cells: Variant, _props: Dictionary) -> void:
		if not instant and cells is Array and not (cells as Array).is_empty() and type_name != "Scene": _spend_label(cells[cells.size() / 2], _cost_of(cells)))

## One running "-$total" label for the plan: it glides to the newest lot and fades shortly after the last one.
func _spend_label(cell: Vector3i, cost: int) -> void:
	if spent_label == null or not is_instance_valid(spent_label):
		spent_label = Label3D.new()
		spent_label.font_size = 80
		spent_label.outline_size = 20
		spent_label.outline_modulate = Color("3b4163")
		spent_label.pixel_size = 0.008
		spent_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		spent_label.no_depth_test = true
		spent_label.render_priority = 10
		if font != null: spent_label.font = font
		add_child(spent_label)
		spent_label.position = Vector3(cell.x, 1.6, cell.z)
	spent_total += cost
	spent_serial += 1
	var serial := spent_serial
	spent_label.text = "-$%d" % spent_total
	spent_label.modulate.a = 1.0
	spent_label.outline_modulate.a = 1.0
	var glide := spent_label.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	glide.tween_property(spent_label, "position", Vector3(cell.x, 1.6, cell.z), 0.25)
	get_tree().create_timer(0.9).timeout.connect(func() -> void:
		if serial != spent_serial or not is_instance_valid(spent_label): return
		var label := spent_label
		spent_label = null
		var fade := label.create_tween().set_parallel(true)
		fade.tween_property(label, "modulate:a", 0.0, 0.35)
		fade.tween_property(label, "outline_modulate:a", 0.0, 0.35)
		fade.chain().tween_callback(label.queue_free))

func _facing(p: Dictionary) -> int:
	return {"south": 0, "east": 90, "north": 180, "west": 270}[p.get("facing", "south")]

func _orientation(degrees: int) -> int:
	return builder.gridmap.get_orthogonal_index_from_basis(Basis(Vector3.UP, deg_to_rad(degrees)))

## Places [cell, structure index, rotation degrees] entries like the game's build action and returns the cells.
func _place_all(entries: Array, lit := false) -> Array:
	var cells: Array = []
	for i in entries.size():
		var cell: Vector3i = entries[i][0]
		var index: int = entries[i][1]
		if _item(cell) != index:
			builder.map.cash -= int(builder.structures[index].price)
		planned[cell] = [index, _orientation(entries[i][2]), lit]
		cells.append(cell)
		_show_cell(cell, 0.06 * i)
	builder.update_cash()
	return cells

func _place_road(p: Dictionary) -> Variant:
	var start := Vector3i(int(p.from[0]), 0, int(p.from[1])) if (p.from as Array).size() >= 2 else Vector3i.ZERO
	var end := Vector3i(int(p.to[0]), 0, int(p.to[1])) if (p.to as Array).size() >= 2 else start
	var run: Array = []
	var cell := start
	while run.size() < 64: # a runaway answer cannot pave the whole map
		run.append(cell)
		if cell == end: break
		if cell.x != end.x: cell.x += signi(end.x - cell.x)
		else: cell.z += signi(end.z - cell.z)
	var entries: Array = []
	for c in run: entries.append([c, 1 if p.get("lights", false) else 0, 0])
	var cells := _place_all(entries, p.get("lights", false))
	for c in cells: _join_road(c, true)
	for c in cells:
		for d in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]:
			if not cells.has(c + d) and _is_road(c + d): _join_road(c + d, false)
	return cells

func _item(cell: Vector3i) -> int:
	return planned[cell][0] if planned.has(cell) else builder.gridmap.get_cell_item(cell)

func _is_road(cell: Vector3i) -> bool:
	var item := _item(cell)
	return item >= 0 and item <= 4

## Picks the game's straight / corner / split / intersection piece and rotation from the road neighbours.
## Pieces at rotation 0 open toward: straight N+S, corner S+W, split W+E+S; +90 degrees turns E->N->W->S->E.
func _join_road(cell: Vector3i, own: bool) -> void:
	var open: Array = []
	for entry in [["N", Vector3i(0, 0, -1)], ["E", Vector3i(1, 0, 0)], ["S", Vector3i(0, 0, 1)], ["W", Vector3i(-1, 0, 0)]]:
		if _is_road(cell + entry[1]): open.append(entry[0])
	var lit: bool = planned[cell][2] if planned.has(cell) else _item(cell) == 1
	var piece := 0
	var shape := ["N", "S"]
	var want := open.duplicate()
	if open.size() == 4: piece = 4
	elif open.size() == 3: piece = 3; shape = ["W", "E", "S"]
	elif open.size() == 2 and not (open.has("N") and open.has("S")) and not (open.has("E") and open.has("W")): piece = 2; shape = ["S", "W"]
	else:
		piece = 1 if lit else 0
		want = ["E", "W"] if open.has("E") or open.has("W") else ["N", "S"]
	want.sort()
	var turn := {"E": "N", "N": "W", "W": "S", "S": "E"}
	var rotation := 0
	for k in 4:
		var probe := shape.duplicate()
		probe.sort()
		if piece == 4 or probe == want:
			rotation = k * 90
			break
		for i in shape.size(): shape[i] = turn[shape[i]]
	var current := _item(cell)
	# Roads the town already had keep their piece unless the junction changed (a straight stays as built).
	if not own and (current == piece or (current <= 1 and piece <= 1)): return
	planned[cell] = [piece, _orientation(rotation), lit]
	if instant or builder.gridmap.get_cell_item(cell) != -1: builder.gridmap.set_cell_item(cell, piece, _orientation(rotation))

func _cost_of(cells: Array) -> int:
	var total := 0
	for cell in cells: total += int(builder.structures[_item(cell)].price)
	return total

## Pops the cell's model in with the game's placement sound, then writes the GridMap cell.
func _show_cell(cell: Vector3i, delay: float) -> void:
	if instant:
		builder.gridmap.set_cell_item(cell, planned[cell][0], planned[cell][1])
		return
	builder.gridmap.set_cell_item(cell, -1)
	var timer := get_tree().create_timer(delay)
	timer.timeout.connect(func() -> void:
		if not planned.has(cell): return
		var audio := get_node_or_null("/root/Audio")
		if audio != null: audio.call("play", "sounds/placement-a.ogg, sounds/placement-b.ogg, sounds/placement-c.ogg, sounds/placement-d.ogg", -20)
		var model := builder.structures[planned[cell][0]].model.instantiate() as Node3D
		add_child(model)
		model.global_transform = Transform3D(builder.gridmap.get_basis_with_orthogonal_index(planned[cell][1]), Vector3(cell.x, 0, cell.z))
		model.scale = Vector3(0.2, 0.05, 0.2)
		var tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(model, "scale", Vector3.ONE, 0.4)
		tween.tween_callback(func() -> void:
			if planned.has(cell): builder.gridmap.set_cell_item(cell, planned[cell][0], planned[cell][1])
			model.queue_free()))

func _clear_cells(cells: Variant) -> void:
	if not cells is Array: return
	for cell in cells:
		planned.erase(cell)
		builder.gridmap.set_cell_item(cell, -1)

## Streams the plan into the city: the sample town again, then the answer chunk by chunk.
func _play_plan(chunk := 7, interval := 1.0 / 30.0) -> void:
	panel.visible = false
	chip.visible = false
	scene.reset()
	planned.clear()
	spent_total = 0
	_load_sample_city()
	if caption == null: _build_caption()
	var text := FileAccess.get_file_as_string(PLAN)
	for offset in range(0, text.length(), chunk):
		scene.push(text.substr(offset, chunk))
		caption.call("show_source", text.substr(0, offset + chunk))
		await get_tree().create_timer(interval).timeout
	scene.end_stream()
	caption.call("show_source", text)

func _build_caption() -> void:
	caption = (load(CAPTION) as Script).new()
	add_child(caption)
	var size := get_viewport().get_visible_rect().size
	caption.call("setup", PLAN_REQUEST, "HAND-AUTHORED REPLAY · not a model call", Rect2(Vector2(20, size.y - 284), Vector2(540, 264)),
		{"bg": Color(0.17, 0.19, 0.33, 0.95), "ink": Color("f4f5fb"), "dim": Color(1, 1, 1, 0.4), "accent": Color("ffc845"), "font": font, "size": 15, "lines": 9, "radius": 14, "chip_bg": Color("ffc845"), "chip_ink": Color("3b4163")})

func _stage_plan_camera() -> void:
	var view_node := $Game/View as Node3D
	view_node.set("camera_position", Vector3(11.4, 0.0, 4.4))
	view_node.set("camera_rotation", Vector3(-40.0, 30.0, 0.0))
	view_node.set("zoom", 31.0)
	view_node.position = view_node.get("camera_position")
	view_node.rotation_degrees = view_node.get("camera_rotation")
	var camera := view_node.get_node_or_null("Camera") as Node3D
	if camera != null: camera.position = Vector3(0, 0, 31.0)
	# A slow push-in toward the new block while it builds (the rig lerps toward these targets).
	var push := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	push.tween_property(view_node, "zoom", 26.0, 4.0)
	push.parallel().tween_property(view_node, "camera_position", Vector3(12.1, 0.0, 4.9), 4.0)

func _run_world_demo() -> void:
	builder.set_process(false)
	builder.selector.visible = false
	panel.visible = false
	chip.visible = false
	var instructions := $Game.get_node_or_null("CanvasLayer/Bottom") as CanvasItem
	if instructions != null: instructions.visible = false
	_stage_plan_camera()
	await director.lead_in()
	await _play_plan()
	await director.wait(0.8)
	await director.capture("OPENUI_SHOT_AFTER")
	await director.wait(1.2)
	get_tree().quit()

## OPENUI_INGAME_TEST=1: the plan streamed in small chunks must leave the same city and cash as a one-shot parse.
func _world_selftest() -> void:
	instant = true
	builder.set_process(false)
	var text := FileAccess.get_file_as_string(PLAN)
	var expected := {}
	var failures: Array[String] = []
	for chunk in [0, 1, 4, 13]:
		scene.reset()
		planned.clear()
		_load_sample_city()
		var cash_before: int = builder.map.cash
		if chunk == 0:
			var result := scene.set_program(text)
			if not result.get("errors", []).is_empty(): failures.append("parse errors: %s" % [result.errors])
		else:
			await scene.play(text, chunk, 0.0)
		var snapshot := {"cash": builder.map.cash, "cells": _cells(), "objects": scene.rendered().size()}
		if chunk == 0:
			expected = snapshot
			if snapshot.objects != 15: failures.append("expected 15 objects, got %d" % snapshot.objects)
			if cash_before - int(snapshot.cash) < 500: failures.append("the plan did not spend cash (%d -> %d)" % [cash_before, snapshot.cash])
			for check in [[Vector3i(14, 0, 3), 3], [Vector3i(13, 0, 2), 14], [Vector3i(15, 0, 2), 11], [Vector3i(10, 0, 4), 6], [Vector3i(17, 0, 3), 1]]:
				if builder.gridmap.get_cell_item(check[0]) != check[1]: failures.append("cell %s is %d, wanted %d" % [check[0], builder.gridmap.get_cell_item(check[0]), check[1]])
		elif snapshot != expected:
			failures.append("chunk %d: streamed city differs from the one-shot parse" % chunk)
	print("OPENUI_INGAME_TEST %s %s" % ["PASS" if failures.is_empty() else "FAIL", "; ".join(failures) if not failures.is_empty() else "city plan: 15 objects, cash %d, streamed == one-shot at chunk 1/4/13" % expected.get("cash", 0)])
	get_tree().quit(0 if failures.is_empty() else 1)

func _cells() -> Dictionary:
	var out := {}
	for cell in builder.gridmap.get_used_cells(): out[cell] = [builder.gridmap.get_cell_item(cell), builder.gridmap.get_cell_item_orientation(cell)]
	return out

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

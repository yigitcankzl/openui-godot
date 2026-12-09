extends Node2D

const SPEC := "res://addons/openui/library/game.spec.json"
const RECORDING := "res://examples/integrations/godot-open-rpg/smith_shop.oui"
const SHOT_OUTPUT_ENV := "OPENUI_SHOT_OUT"
const SHOT_DELAY_ENV := "OPENUI_SHOT_DELAY"
const SHOT_MODE_ENV := "OPENUI_RPG_SHOT"

var inventory: Inventory
var view: OpenUIView
var status := Label.new()
var shot_mode := ""

func _enter_tree() -> void:
	var field := $Game.get_node_or_null("Field")
	if field != null:
		field.set("opening_cutscene", null)

func _ready() -> void:
	shot_mode = OS.get_environment(SHOT_MODE_ENV).strip_edges().to_lower()
	_disable_opening_cutscene()
	await get_tree().process_frame
	_disable_opening_cutscene()
	inventory = Inventory.restore()
	if inventory.get_item_count(Inventory.ItemTypes.COIN) == 0:
		inventory.add(Inventory.ItemTypes.COIN, 20)
		inventory.save()
	_build_panel()
	if shot_mode != "":
		await _stream_shop()
		if shot_mode == "after":
			_buy_item({"item_id": "red_wand"})
			view.refresh_queries()
	elif OS.get_environment("OPENUI_RPG_STATIC") == "1":
		view.set_program(FileAccess.get_file_as_string(RECORDING))
	else:
		await _stream_shop()
	_schedule_shot_capture()

func _build_panel() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 30
	add_child(layer)
	var panel := PanelContainer.new()
	var viewport_size := get_viewport().get_visible_rect().size
	panel.size = Vector2(760, minf(860.0, viewport_size.y - 56.0))
	var panel_scale := 1.22
	panel.scale = Vector2.ONE * panel_scale
	panel.position = Vector2(maxf(24.0, viewport_size.x - panel.size.x * panel_scale - 24.0), 24)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("12131a", 0.94)
	style.border_color = Color("dad3a5")
	style.set_border_width_all(4)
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
	view.scroll_overflow = true
	view.scale = Vector2.ONE
	_apply_pixel_theme()
	margin.add_child(view)
	view.register_tool("get_inventory", func(_args: Dictionary) -> Variant: return _inventory_data())
	view.register_tool("buy_item", _buy_item)
	var heading := Label.new()
	heading.text = "TOWN FORGE // SUPPLY COUNTER"
	heading.position = panel.position + Vector2(14, -34)
	heading.add_theme_color_override("font_color", Color("efe5b8"))
	heading.add_theme_font_size_override("font_size", 22)
	var pixel_font := _pixel_font()
	if pixel_font != null:
		heading.add_theme_font_override("font", pixel_font)
	layer.add_child(heading)
	status.position = panel.position + Vector2(16, panel.size.y - 44)
	status.add_theme_color_override("font_color", Color("f3e7bf"))
	status.add_theme_font_size_override("font_size", 18)
	if pixel_font != null:
		status.add_theme_font_override("font", pixel_font)
	_update_status("Shop bound to live Inventory.restore()")
	layer.add_child(status)

func _stream_shop() -> void:
	if view == null: return
	view.reset()
	var program := FileAccess.get_file_as_string(RECORDING)
	for offset in range(0, program.length(), 24):
		view.push(program.substr(offset, 24))
		await get_tree().create_timer(0.028).timeout
	view.end_stream()

func _inventory_data() -> Dictionary:
	return {"coins": inventory.get_item_count(Inventory.ItemTypes.COIN), "red_wand": inventory.get_item_count(Inventory.ItemTypes.RED_WAND), "blue_wand": inventory.get_item_count(Inventory.ItemTypes.BLUE_WAND), "green_wand": inventory.get_item_count(Inventory.ItemTypes.GREEN_WAND)}

func _buy_item(args: Dictionary) -> Variant:
	var id := str(args.get("item_id", ""))
	var prices := {"red_wand": {"type": Inventory.ItemTypes.RED_WAND, "price": 3, "name": "Ruby Wand"}, "blue_wand": {"type": Inventory.ItemTypes.BLUE_WAND, "price": 3, "name": "Azure Wand"}}
	if not prices.has(id): return {"ok": false, "error": "unknown item"}
	var item: Dictionary = prices[id]
	if inventory.get_item_count(Inventory.ItemTypes.COIN) < int(item.price): return {"ok": false, "error": "not enough coins"}
	inventory.remove(Inventory.ItemTypes.COIN, int(item.price))
	inventory.add(item.type, 1)
	inventory.save()
	_update_status("Bought %s · inventory + HUD updated" % item.name)
	return _inventory_data()

func _disable_opening_cutscene() -> void:
	var field := $Game.get_node_or_null("Field")
	if field == null: return
	field.set("opening_cutscene", null)
	var opening := field.get_node_or_null("OpeningCutscene")
	if opening != null:
		opening.queue_free()
	var player := field.get_node_or_null("Map/Player") as Node2D
	if player != null:
		player.position = Vector2(120.0, 96.0)
	field.show()
	var camera := get_tree().root.get_node_or_null("Camera")
	if camera != null and player != null:
		camera.set("gamepiece", player)
		if camera.has_method("reset_position"):
			camera.call("reset_position")

func _apply_pixel_theme() -> void:
	if view == null or view.library == null: return
	var pixel := OpenUITheme.default_dark()
	pixel.background = Color("16151f")
	pixel.surface = Color("2f2336")
	pixel.ink = Color("f5eccd")
	pixel.muted = Color("ccbfa3")
	pixel.faint = Color("8d7f77")
	pixel.info = Color("9dc6ff")
	pixel.success = Color("9fd38a")
	pixel.warning = Color("f0d58c")
	pixel.danger = Color("db7f71")
	pixel.chart1 = Color("d19a5f")
	pixel.radius = 4.0
	pixel.gap = 3
	pixel.text_scale = 1.6
	var font := _pixel_font()
	if font != null:
		pixel.body_font = font
		pixel.display_font = font
	view.library.ui_theme = pixel
	view.theme = pixel.build()

func _pixel_font() -> Font:
	var path := "res://assets/gui/font/Kenney Pixel.ttf"
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Font

func _update_status(detail: String) -> void:
	status.text = "%s\nCoins %d  ·  Ruby %d  ·  Azure %d" % [
		detail,
		inventory.get_item_count(Inventory.ItemTypes.COIN),
		inventory.get_item_count(Inventory.ItemTypes.RED_WAND),
		inventory.get_item_count(Inventory.ItemTypes.BLUE_WAND),
	]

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

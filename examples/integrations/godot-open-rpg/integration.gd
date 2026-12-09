extends Node2D

const SPEC := "res://addons/openui/library/game.spec.json"
const RECORDING := "res://examples/integrations/godot-open-rpg/smith_shop.oui"

var inventory: Inventory
var view: OpenUIView
var status := Label.new()

func _ready() -> void:
	await get_tree().process_frame
	inventory = Inventory.restore()
	if inventory.get_item_count(Inventory.ItemTypes.COIN) == 0:
		inventory.add(Inventory.ItemTypes.COIN, 20)
		inventory.save()
	_build_panel()
	if OS.get_environment("OPENUI_RPG_STATIC") == "1":
		view.set_program(FileAccess.get_file_as_string(RECORDING))
	else:
		_stream_shop()

func _build_panel() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 30
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(1110, 70)
	panel.size = Vector2(690, 820)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("17182b", 0.96)
	style.border_color = Color("7767a8")
	style.set_border_width_all(3)
	style.set_corner_radius_all(8)
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + side, 24)
	panel.add_child(margin)
	view = OpenUIView.new()
	view.library = OpenUIComponentRegistry.from_file(SPEC)
	view.theme_preset = "default_dark"
	view.reveal_pacing = true
	margin.add_child(view)
	view.register_tool("get_inventory", func(_args: Dictionary) -> Variant: return _inventory_data())
	view.register_tool("buy_item", _buy_item)
	var heading := Label.new()
	heading.text = "SMITH'S COUNTER  ·  OPENUI DIALOGUE"
	heading.position = Vector2(30, 18)
	heading.add_theme_color_override("font_color", Color("f0d58c"))
	heading.add_theme_font_size_override("font_size", 18)
	layer.add_child(heading)
	status.position = Vector2(30, 930)
	status.add_theme_color_override("font_color", Color("d4c9e8"))
	status.text = "Talk to the Smith: ask what the party can afford"
	layer.add_child(status)

func _stream_shop() -> void:
	var program := FileAccess.get_file_as_string(RECORDING)
	for offset in range(0, program.length(), 22):
		view.push(program.substr(offset, 22))
		await get_tree().create_timer(0.04).timeout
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
	status.text = "Bought %s · party inventory updated" % item.name
	return _inventory_data()

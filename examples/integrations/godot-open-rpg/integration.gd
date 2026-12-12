extends Node2D

const SPEC := "res://addons/openui/library/game.spec.json"
const RECORDING := "res://examples/integrations/godot-open-rpg/smith_shop.oui"
const DIRECTOR := "res://examples/integrations/demo_director.gd"
const CAPTION := "res://examples/integrations/stream_caption.gd"
## Hand-authored OpenUI Lang answer (not a model recording) placed on the town's gameboard with its own pieces.
const MARKET := "res://examples/integrations/godot-open-rpg/market_day.oui"
const MARKET_REQUEST := "\"Set up a market day in the square: a merchant, a guard, the elder, and a prize chest.\""
const GAMEPIECE := "res://src/field/gamepieces/gamepiece.tscn"
const INTERACTION := "res://src/field/cutscenes/Interaction.tscn"
const CONVERSATION := "res://src/field/cutscenes/templates/conversations/conversation_template.gd"
const POPUP := "res://src/field/cutscenes/popups/interaction_popup.tscn"
const CHEST := "res://src/field/cutscenes/templates/treasure_chests/treasure_chest.tscn"
const PICKUP := "res://src/field/cutscenes/templates/pickups/pickup.tscn"
const LOOKS := ["smith", "wizard", "monk", "thief", "knight", "ghost", "gobot"]
const ITEMS := {"coin": "COIN", "key": "KEY", "bomb": "BOMB", "red_wand": "RED_WAND", "blue_wand": "BLUE_WAND", "green_wand": "GREEN_WAND"}
const FONT := "res://assets/gui/font/Kenney Pixel.ttf"
## Endesga-style colours the town's own dialogue box uses (#262b44) plus its cream highlight.
const NAVY := Color("262b44")
const CREAM := Color("ead4aa")
const SHOP := {
	"red_wand": {"type": "RED_WAND", "price": 3, "name": "Ruby Wand"},
	"blue_wand": {"type": "BLUE_WAND", "price": 3, "name": "Azure Wand"},
	"green_wand": {"type": "GREEN_WAND", "price": 4, "name": "Verdant Wand"},
}

## Hard-edged pixel windows: square chamfered corners, thick borders, no anti-aliasing.
class PixelTheme:
	extends OpenUITheme
	func panel(soft := false) -> StyleBoxFlat:
		var box := _box(Color("3a4466") if soft else Color("2f3553"), 6.0, gap * 3)
		box.set_border_width_all(4)
		box.border_color = Color("181425")
		box.expand_margin_left = 0
		return box
	func _box(color_value: Color, _radius_value: float, padding: int) -> StyleBoxFlat:
		var box := super._box(color_value, 6.0, padding)
		box.corner_detail = 1
		box.anti_aliasing = false
		box.content_margin_left = padding + 6
		box.content_margin_right = padding + 6
		if color_value.a > 0.95:
			box.border_width_bottom = 6
			box.border_color = color_value.darkened(0.4)
		return box
	func _outlined_box(color_value: Color, border_color_value: Color, radius_value: float, padding: int, border := 1) -> StyleBoxFlat:
		var box := _box(color_value, radius_value, padding)
		box.set_border_width_all(maxi(border, 4))
		box.border_width_bottom = maxi(border, 4) + 4
		box.border_color = border_color_value
		return box

var inventory: Inventory
var view: OpenUIView
var panel := PanelContainer.new()
var chip := Label.new()
var font: Font
var director
var scene: OpenUISceneRenderer
var caption: CanvasLayer
var instant := false

func _enter_tree() -> void:
	var field := $Game.get_node_or_null("Field")
	if field != null:
		field.set("opening_cutscene", null)

func _ready() -> void:
	_disable_opening_cutscene()
	await get_tree().process_frame
	_disable_opening_cutscene()
	font = load(FONT) as Font if ResourceLoader.exists(FONT) else null
	inventory = Inventory.restore()
	var director_script := load(DIRECTOR) as Script
	var demo: bool = director_script != null and director_script.call("enabled")
	if demo: _reset_purse()
	elif inventory.get_item_count(Inventory.ItemTypes.COIN) == 0:
		inventory.add(Inventory.ItemTypes.COIN, 20)
		inventory.save()
	_build_panel()
	_build_scene_renderer()
	if OS.get_environment("OPENUI_INGAME_TEST") == "1":
		_world_selftest()
		return
	if demo:
		director = director_script.new()
		add_child(director)
		director.set_pointer_scale(1.6)
		if OS.get_environment("OPENUI_DEMO_BEAT") == "world": _run_world_demo()
		else: _run_demo()
	else:
		await _stream_shop()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).physical_keycode == KEY_P:
		_play_market()

func _build_panel() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 30
	add_child(layer)
	# 1920x1080 canvas (the project stretches canvas_items); the inventory bar stays visible at bottom centre.
	panel.position = Vector2(1188, 40)
	panel.size = Vector2(700, 846)
	var style := StyleBoxFlat.new()
	style.bg_color = NAVY
	style.set_border_width_all(8)
	style.border_color = CREAM
	style.set_corner_radius_all(10)
	style.corner_detail = 1
	style.anti_aliasing = false
	style.shadow_color = Color("181425")
	style.shadow_size = 0
	style.shadow_offset = Vector2(10, 10)
	style.set_content_margin_all(26)
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)
	view = OpenUIView.new()
	view.library = OpenUIComponentRegistry.from_file(SPEC)
	view.reveal_pacing = true
	panel.add_child(view)
	_apply_pixel_theme()
	view.register_tool("get_inventory", func(_args: Dictionary) -> Variant: return _inventory_data())
	view.register_tool("buy_item", _buy_item)
	chip.text = "RECORDED REPLAY"
	chip.add_theme_font_size_override("font_size", 36)
	chip.add_theme_color_override("font_color", NAVY)
	if font != null: chip.add_theme_font_override("font", font)
	var chip_box := StyleBoxFlat.new()
	chip_box.bg_color = CREAM
	chip_box.content_margin_left = 14; chip_box.content_margin_right = 14; chip_box.content_margin_top = -2; chip_box.content_margin_bottom = 2
	chip.add_theme_stylebox_override("normal", chip_box)
	chip.position = panel.position + Vector2(panel.size.x - 300, panel.size.y - 8)
	layer.add_child(chip)

func _apply_pixel_theme() -> void:
	var pixel := PixelTheme.new()
	pixel.background = NAVY
	pixel.surface = Color("2f3553")
	pixel.ink = Color("ffffff")
	pixel.muted = Color("c0cbdc")
	pixel.faint = Color("8b9bb4")
	pixel.info = Color("2ce8f5")
	pixel.success = Color("63c74d")
	pixel.warning = Color("feae34")
	pixel.danger = Color("e43b44")
	pixel.chart1 = Color("3e8948")
	pixel.radius = 6.0
	pixel.gap = 6
	pixel.text_scale = 3.0
	if font != null:
		pixel.body_font = font
		pixel.display_font = font
	view.library.ui_theme = pixel
	view.theme = pixel.build()
	view.theme.set_stylebox("panel", "PanelContainer", StyleBoxEmpty.new())
	view.theme.set_color("font_outline_color", "Label", Color("181425"))

func _stream_shop() -> void:
	view.reset()
	var program := FileAccess.get_file_as_string(RECORDING)
	var step := maxi(12, program.length() / 75)
	for offset in range(0, program.length(), step):
		view.push(program.substr(offset, step))
		await get_tree().create_timer(1.0 / 30.0).timeout
	view.end_stream()

func _item_type(id: String) -> int:
	return int(Inventory.ItemTypes[str(SHOP[id].type)])

func _inventory_data() -> Dictionary:
	var icons := {}
	var owned := {}
	for id in SHOP:
		var texture := Inventory.get_item_icon(_item_type(id))
		icons[id] = texture.resource_path if texture != null else ""
		owned[id] = inventory.get_item_count(_item_type(id))
	return {"coins": inventory.get_item_count(Inventory.ItemTypes.COIN), "owned": owned, "icons": icons}

## Spends coins and adds the wand through the game's own Inventory resource; its HUD bar reacts to item_changed.
func _buy_item(args: Dictionary) -> Variant:
	var id := str(args.get("item_id", ""))
	if not SHOP.has(id): return {"ok": false, "error": "unknown item"}
	var item: Dictionary = SHOP[id]
	if inventory.get_item_count(Inventory.ItemTypes.COIN) < int(item.price): return {"ok": false, "error": "not enough coins"}
	inventory.remove(Inventory.ItemTypes.COIN, int(item.price))
	inventory.add(_item_type(id), 1)
	inventory.save()
	_celebrate(id)
	return _inventory_data()

## The bought wand pops up over the player's head, in the town's own pixel art.
func _celebrate(id: String) -> void:
	var player := $Game.get_node_or_null("Field/Map/Player") as Node2D
	if player == null: return
	var holder := Node2D.new()
	holder.z_index = 50
	player.add_child(holder)
	holder.position = Vector2(0, -18)
	var sprite := Sprite2D.new()
	sprite.texture = Inventory.get_item_icon(_item_type(id))
	holder.add_child(sprite)
	holder.scale = Vector2(0.2, 0.2)
	var tween := holder.create_tween()
	tween.tween_property(holder, "scale", Vector2.ONE * 1.8, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(holder, "position:y", -30.0, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_interval(1.1)
	tween.tween_property(holder, "modulate:a", 0.0, 0.3)
	tween.tween_callback(holder.queue_free)

func _disable_opening_cutscene() -> void:
	var field := $Game.get_node_or_null("Field")
	if field == null: return
	field.set("opening_cutscene", null)
	var opening := field.get_node_or_null("OpeningCutscene")
	if opening != null:
		opening.queue_free()
	var player := field.get_node_or_null("Map/Player") as Node2D
	if player != null:
		player.position = Vector2(168.0, 120.0)
	field.show()
	var camera := get_tree().root.get_node_or_null("Camera")
	if camera != null and player != null:
		camera.set("gamepiece", player)
		if camera.has_method("reset_position"):
			camera.call("reset_position")

# --- in-game market: OpenUI Lang placed on the town's own gameboard (P replays it) ---

## NPC(name, look, cell, says), Chest(cell, item, amount?), Pickup(cell, item, amount?): the game's Gamepiece
## with a character sprite and a Dialogic conversation, its treasure chest, and its pickup trigger.
func _build_scene_renderer() -> void:
	scene = OpenUISceneRenderer.new()
	scene.name = "OpenUIMarket"
	scene.target = _town_pieces()
	add_child(scene)
	var looks := " | ".join(LOOKS.map(func(look: String) -> String: return "\"%s\"" % look))
	var items := " | ".join(ITEMS.keys().map(func(item: String) -> String: return "\"%s\"" % item))
	scene.register("NPC(name: string, look: %s, cell: number[], says: string)" % looks, _make_npc, Callable(), Callable(),
		"A townsperson on cell [x, y] who says `says` in the game's dialogue box when the player talks to them.")
	scene.register("Chest(cell: number[], item: %s, amount?: number)" % items, _make_chest, Callable(), Callable(),
		"A treasure chest that gives the item when opened.")
	scene.register("Pickup(cell: number[], item: %s, amount?: number)" % items, _make_pickup, Callable(), Callable(),
		"An item lying on cell [x, y]; walking over it collects it.")

func _town_pieces() -> Node2D:
	return $Game.get_node("Field/Map/Town/Gamepieces") as Node2D

func _cell_pixel(cell: Variant) -> Vector2:
	var at := Vector2i(int(cell[0]), int(cell[1])) if cell is Array and (cell as Array).size() >= 2 else Vector2i(10, 8)
	var board := get_node_or_null("/root/Gameboard")
	return board.call("cell_to_pixel", at) if board != null else Vector2(at * 16) + Vector2(8, 8)

func _make_npc(p: Dictionary) -> Node2D:
	var piece := (load(GAMEPIECE) as PackedScene).instantiate() as Node2D
	piece.name = "OpenUI" + str(p.name).to_pascal_case()
	piece.position = _cell_pixel(p.cell)
	piece.set("animation_scene", load("res://overworld/characters/%s_gfx.tscn" % p.look))
	var talk := (load(INTERACTION) as PackedScene).instantiate()
	talk.set_script(load(CONVERSATION))
	var timeline := DialogicTimeline.new()
	timeline.from_text("[color=#feae34]%s[/color]\\: %s\n[end_timeline]" % [str(p.name), str(p.says).replace(":", "\\:")])
	talk.set("timeline", timeline)
	talk.name = "Interaction"
	talk.add_child((load(POPUP) as PackedScene).instantiate())
	piece.add_child(talk)
	_town_pieces().add_child(piece)
	if not instant: _pop(piece)
	return piece

func _make_chest(p: Dictionary) -> Node2D:
	var chest := (load(CHEST) as PackedScene).instantiate() as Node2D
	chest.name = "OpenUIChest"
	chest.position = _cell_pixel(p.cell)
	chest.set("item_type", int(Inventory.ItemTypes[ITEMS[p.item]]))
	chest.set("amount", int(p.get("amount", 1)))
	_town_pieces().add_child(chest)
	if not instant: _pop(chest)
	return chest

func _make_pickup(p: Dictionary) -> Node2D:
	var pickup := (load(PICKUP) as PackedScene).instantiate() as Node2D
	pickup.name = "OpenUIPickup"
	pickup.position = _cell_pixel(p.cell)
	pickup.set("item_type", int(Inventory.ItemTypes[ITEMS[p.item]]))
	pickup.set("amount", int(p.get("amount", 1)))
	_town_pieces().add_child(pickup)
	if not instant: _pop(pickup)
	return pickup

## Drops the piece onto its cell with a little bounce (the sprite only; the gamepiece stays on its cell).
func _pop(node: Node2D) -> void:
	for child in node.get_children():
		if child is CanvasItem and not child is Control and child.name != "Interaction":
			var item := child as Node2D
			if item == null: continue
			var rest := item.position
			item.position = rest + Vector2(0, -14)
			item.modulate.a = 0.0
			var tween := item.create_tween().set_parallel(true)
			tween.tween_property(item, "position", rest, 0.28).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
			tween.tween_property(item, "modulate:a", 1.0, 0.12)

func _play_market(chunk := 7, interval := 1.0 / 30.0) -> void:
	panel.visible = false
	chip.visible = false
	if caption == null: _build_caption()
	scene.reset()
	await get_tree().process_frame
	var text := FileAccess.get_file_as_string(MARKET)
	for offset in range(0, text.length(), chunk):
		scene.push(text.substr(offset, chunk))
		caption.call("show_source", text.substr(0, offset + chunk))
		await get_tree().create_timer(interval).timeout
	scene.end_stream()
	caption.call("show_source", text)

func _build_caption() -> void:
	caption = (load(CAPTION) as Script).new()
	add_child(caption)
	caption.call("setup", MARKET_REQUEST, "HAND-AUTHORED REPLAY - not a model call", Rect2(Vector2(36, 32), Vector2(1240, 0)),
		{"bg": Color(NAVY, 0.94), "ink": Color.WHITE, "dim": Color(1, 1, 1, 0.42), "accent": Color("feae34"), "font": font, "size": 30, "lines": 7, "radius": 6, "border_width": 5, "border": CREAM, "chip_bg": CREAM, "chip_ink": NAVY, "margin": 18})

func _run_world_demo() -> void:
	panel.visible = false
	chip.visible = false
	await director.lead_in()
	await _play_market()
	await director.wait(0.6)
	# The merchant speaks the line the answer gave her, in the town's own dialogue box.
	var mira := scene.handle("mira") as Node
	var talk := mira.get_node_or_null("Interaction") if mira != null else null
	if talk != null: talk.call("run")
	await director.wait(1.6)
	await director.capture("OPENUI_SHOT_AFTER")
	await director.wait(0.8)
	get_tree().quit()

## OPENUI_INGAME_TEST=1: the market streamed in small chunks must place the same pieces as a one-shot parse.
func _world_selftest() -> void:
	instant = true
	var text := FileAccess.get_file_as_string(MARKET)
	var expected := {}
	var failures: Array[String] = []
	var board := get_node_or_null("/root/Gameboard")
	for chunk in [0, 1, 4, 13]:
		scene.reset()
		for _f in 2: await get_tree().process_frame
		if chunk == 0:
			var result := scene.set_program(text)
			if not result.get("errors", []).is_empty(): failures.append("parse errors: %s" % [result.errors])
		else:
			await scene.play(text, chunk, 0.0)
		for _f in 2: await get_tree().process_frame
		var snapshot := {}
		for key in scene.rendered():
			var node := scene.handle(key) as Node2D
			if node != null: snapshot[key] = [scene.rendered()[key].type, node.scene_file_path, node.position, node.get_parent().name]
		if chunk == 0:
			expected = snapshot
			if snapshot.size() != 6: failures.append("expected 6 pieces, got %d" % snapshot.size())
			var mira := scene.handle("mira") as Node
			if mira == null or not mira is Gamepiece: failures.append("mira is not a Gamepiece")
			elif not (mira.get_node("Interaction").get("timeline") as DialogicTimeline).as_text().contains("Fresh wands"): failures.append("mira's timeline lacks her line")
			if board != null and mira != null and board.call("get_cell_under_node", mira) != Vector2i(12, 8): failures.append("mira is not on cell (12, 8)")
			if scene.handle("chest") == null or int(scene.handle("chest").get("item_type")) != int(Inventory.ItemTypes.GREEN_WAND): failures.append("chest does not hold the green wand")
		elif snapshot != expected:
			failures.append("chunk %d: streamed market differs from the one-shot parse" % chunk)
	print("OPENUI_INGAME_TEST %s %s" % ["PASS" if failures.is_empty() else "FAIL", "; ".join(failures) if not failures.is_empty() else "market: 3 NPCs with dialogue, 1 chest, 2 pickups on the town board, streamed == one-shot at chunk 1/4/13"])
	get_tree().quit(0 if failures.is_empty() else 1)

# --- demo staging (OPENUI_DEMO=1 only) ---

## A known purse so every take starts the same: 20 coins, no wands.
func _reset_purse() -> void:
	for type in [Inventory.ItemTypes.RED_WAND, Inventory.ItemTypes.BLUE_WAND, Inventory.ItemTypes.GREEN_WAND]:
		inventory.remove(type, inventory.get_item_count(type))
	inventory.add(Inventory.ItemTypes.COIN, 20 - inventory.get_item_count(Inventory.ItemTypes.COIN))
	inventory.save()

func _run_demo() -> void:
	panel.modulate.a = 0.0
	chip.modulate.a = 0.0
	await director.lead_in()
	create_tween().tween_property(panel, "modulate:a", 1.0, 0.2)
	create_tween().tween_property(chip, "modulate:a", 1.0, 0.2)
	await director.wait(0.2)
	await _stream_shop()
	await director.wait(0.5)
	await director.capture("OPENUI_SHOT_BEFORE")
	var button := _first_button("ruby")
	if button != null:
		var target := button.get_global_rect().get_center()
		director.show_pointer_at(target + Vector2(-420, 300))
		await director.glide_to(target, 0.65)
		await director.wait(0.15)
		await director.click(get_viewport(), target)
	await director.wait(0.5)
	director.hide_pointer(get_viewport())
	await director.wait(0.5)
	await director.capture("OPENUI_SHOT_AFTER")
	await director.wait(1.5)
	get_tree().quit()

func _first_button(statement_id: String) -> Button:
	var node := view.statement_node(statement_id)
	if node == null: return null
	var buttons := node.find_children("*", "Button", true, false)
	return buttons[0] as Button if not buttons.is_empty() else null

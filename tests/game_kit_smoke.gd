extends SceneTree

## Headless checks for the OpenUI Game Kit: render in every preset, bindings, drag and drop, actions,
## cooldown, world-bound Waypoint/Highlight (mount, unmount, unknown target) and the tavern integration.

const SPEC := "res://addons/openui/library/game.spec.json"
const KIT := """root = Col([inv, dlg, cmp, qlog, loot, cd, wp, hl, slot])
$move = null
$take = ""
$hover = ""
$mood = 0
inv = InventoryGrid([{id: "sword", name: "Sword", icon: "sword", count: 1, rarity: "rare", slot: 0}, {id: "torch", name: "Torch", icon: "scroll", count: 3, slot: 1}], 4, $move, Action([@Run(mv)]), 8)
mv = Mutation("move_item", {from_slot: $move.from_slot, to_slot: $move.to_slot})
dlg = DialogueChoices("Mara", "Hello there", [{label: "Tell me more", action: @ToAssistant("more")}, {label: "Cheer up", action: Action([@Set($mood, 1)])}, {label: "Bye"}])
cmp = ItemCompare("Iron Sword", {ATK: 8, SPD: 1}, {ATK: 5, SPD: 2}, "Rusty Dagger", "rare")
qlog = QuestLog([{title: "Rats", status: "active", progress: 0.4, objective: "Clear it"}, {title: "Wolves", status: "done"}, {title: "Lord", status: "available"}])
loot = LootWindow([{id: "gem", name: "Gem", icon: "gem", rarity: "epic", count: 2}, {id: "key", name: "Key", icon: "key"}], $take, Action([@Run(tk)]))
tk = Mutation("take_loot", {item_id: $take})
cd = CooldownButton("Drink", Action([@Run(drink)]), 2, "radial")
drink = Mutation("quaff", {})
wp = Waypoint("hatch", "Cellar", "warning")
hl = Highlight($hover == "" ? "" : "hatch", "info")
slot = ItemSlot("sword", "Sword", 5, "+1", "sword", null, false, $hover)
"""

var _failure := ""
var _calls: Array = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition: _failure += message + "; "


func _make_view(preset: String) -> OpenUIView:
	var view := OpenUIView.new()
	view.library = OpenUIComponentRegistry.from_file(SPEC)
	view.theme_preset = preset
	view.reveal_pacing = false
	view.custom_minimum_size = Vector2(900, 900)
	root.add_child(view)
	view.register_tool("move_item", func(args: Dictionary) -> Variant:
		_calls.append(["move_item", args])
		return {"status": "moved"})
	view.register_tool("take_loot", func(args: Dictionary) -> Variant:
		_calls.append(["take_loot", args])
		return {"status": "ok"})
	view.register_tool("quaff", func(args: Dictionary) -> Variant:
		_calls.append(["quaff", args])
		return {"status": "ok"})
	return view


func _of(view: OpenUIView, type_name: String) -> Control:
	for node in view.find_children("*", "Control", true, false):
		if node.get_meta("openui_type", "") == type_name: return node
	return null


func _texts(node: Node) -> Array[String]:
	var result: Array[String] = []
	for label in node.find_children("*", "Label", true, false): result.append((label as Label).text)
	return result


func _run() -> void:
	var world := OpenUIWorld.new()
	root.add_child(world)
	var hatch := Node3D.new()
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	hatch.add_child(mesh)
	root.add_child(hatch)
	world.register("hatch", hatch, "Cellar hatch")
	var sprite := Node2D.new()
	root.add_child(sprite)
	world.register("sprite", sprite, "Sprite")

	# 1. Every component renders in the neutral theme and in each tavern preset.
	for preset in ["default_dark", "parchment", "tavern_board", "tavern_shop"]:
		var view := _make_view(preset)
		view.set_program(KIT)
		_check(view.last_result.get("errors", []).is_empty(), "%s errors: %s" % [preset, JSON.stringify(view.last_result.get("errors", []))])
		for type_name in OpenUIGameKit.TYPES + ["InventoryGrid", "ItemSlot"]:
			_check(_of(view, type_name) != null, "%s missing in %s" % [type_name, preset])
		view.free()
		await process_frame
	_check(world.waypoint_count() == 0 and world.highlight_count() == 0, "world not cleaned after views freed")

	var view := _make_view("tavern_shop")
	view.set_program(KIT)
	await process_frame
	await process_frame

	# 2. ItemCompare shows coloured deltas.
	var compare := _of(view, "ItemCompare")
	var compare_texts := _texts(compare)
	_check("+3 ATK" in compare_texts, "ItemCompare +3 ATK: %s" % str(compare_texts))
	_check("-1 SPD" in compare_texts, "ItemCompare -1 SPD: %s" % str(compare_texts))
	var delta_atk: Label
	var delta_spd: Label
	for label in compare.find_children("*", "Label", true, false):
		if (label as Label).text == "+3 ATK": delta_atk = label
		if (label as Label).text == "-1 SPD": delta_spd = label
	_check(delta_atk != null and delta_spd != null and delta_atk.get_theme_color("font_color").g > delta_atk.get_theme_color("font_color").r and delta_spd.get_theme_color("font_color").r > delta_spd.get_theme_color("font_color").g, "delta colours green/red")

	# 3. InventoryGrid: slots, stack counts, rarity, drag and drop emits a mutation.
	var grid := _of(view, "InventoryGrid") as OpenUIGameComponents.GridControl
	_check(grid.cells.size() == 8, "slots reserved: %d" % grid.cells.size())
	_check(grid.cells[1].find_child("Count", true, false) != null and (grid.cells[1].find_child("Count", true, false) as Label).text == "x3", "stack count badge")
	_check(grid.cells[0].rarity_color.a > 0.0 and grid.cells[1].rarity_color.a == 0.0, "rarity colour only for rare")
	var drag: Variant = grid.cells[0].drag_payload()
	_check(drag is Dictionary and drag.openui_slot == 0, "drag data")
	_check(grid.cells[1]._can_drop_data(Vector2.ZERO, drag) and not grid.cells[0]._can_drop_data(Vector2.ZERO, drag), "can_drop on other slot only")
	_check(grid.cells[5].drag_payload() == null, "empty slot is not draggable")
	_calls.clear()
	grid.cells[5]._drop_data(Vector2.ZERO, drag)
	await process_frame
	_check(_calls.size() == 1 and _calls[0][0] == "move_item" and int(_calls[0][1].from_slot) == 0 and int(_calls[0][1].to_slot) == 5, "drag-drop mutation args: %s" % JSON.stringify(_calls))
	_check(view.state_snapshot().get("$move", {}).get("item_id", "") == "sword", "move binding written")

	# 4. DialogueChoices: branching actions.
	var choices := _of(view, "DialogueChoices") as OpenUIGameKit.ChoicesControl
	_check(choices.buttons.size() == 3, "three choices")
	var events: Array = []
	view.action.connect(func(event: Dictionary) -> void: events.append(event))
	choices.buttons[0].pressed.emit()
	_check(events.size() == 1 and events[0].type == "continue_conversation" and events[0].humanFriendlyMessage == "more", "choice ToAssistant: %s" % JSON.stringify(events))
	choices.buttons[1].pressed.emit()
	await process_frame
	_check(int(view.state_snapshot().get("$mood", 0)) == 1, "choice @Set action")
	choices.buttons[2].pressed.emit()
	_check(events.size() == 2 and events[1].humanFriendlyMessage == "Bye", "choice without action sends label")

	# 5. LootWindow: Take and Take all write the binding, then run the mutation.
	var loot := _of(view, "LootWindow") as OpenUIGameKit.LootControl
	_calls.clear()
	loot.buttons[1].pressed.emit()
	await process_frame
	_check(_calls.size() == 1 and _calls[0][1].item_id == "gem", "Take gem: %s" % JSON.stringify(_calls))
	loot.take_all.pressed.emit()
	await process_frame
	_check(_calls.size() == 2 and _calls[1][1].item_id == "all", "Take all: %s" % JSON.stringify(_calls))

	# 6. CooldownButton locks while cooling and runs its action once.
	var cooldown := _of(view, "CooldownButton") as OpenUIGameKit.CooldownControl
	_calls.clear()
	cooldown.button.pressed.emit()
	await process_frame
	_check(cooldown.is_cooling() and cooldown.button.disabled and cooldown.fill.ratio > 0.9, "cooldown started")
	cooldown.button.pressed.emit()
	_check(_calls.size() == 1, "action ran once during cooldown")
	cooldown.remaining = 2.0
	cooldown._process(1.0)
	_check(is_equal_approx(cooldown.fill.ratio, 0.5), "cooldown half way: %f" % cooldown.fill.ratio)
	cooldown._process(5.0)
	_check(not cooldown.is_cooling() and not cooldown.button.disabled, "cooldown ready again")

	# 7. Waypoint and Highlight mount and unmount through the world.
	_check(world.waypoint_count() == 1, "waypoint mounted")
	_check(not world.is_highlighted("hatch"), "highlight idle with empty hover")
	var slot := _of(view, "ItemSlot") as OpenUIGameComponents.CardControl
	slot.bound_value.emit("sword")
	await process_frame
	_check(world.is_highlighted("hatch") and mesh.material_overlay != null, "highlight follows hover binding")
	slot.bound_value.emit("")
	await process_frame
	_check(not world.is_highlighted("hatch") and mesh.material_overlay == null, "highlight removed after hover ends")
	slot.bound_value.emit("sword")
	await process_frame
	view.set_program("root = Col([t])\nt = Title(\"gone\", \"md\")")
	await process_frame
	await process_frame
	_check(world.waypoint_count() == 0 and world.highlight_count() == 0 and mesh.material_overlay == null, "unmount clears world: wp %d hl %d" % [world.waypoint_count(), world.highlight_count()])

	# 8. Unknown targets fail soft: a warning chip, no world change, no crash.
	view.set_program("root = Col([a, b, c])\na = Waypoint(\"nowhere\", \"Nowhere\")\nb = Highlight(\"missing_prop\")\nc = Waypoint(\"sprite\", \"Sprite\", \"info\")")
	await create_timer(0.8).timeout
	_check(view.last_result.get("errors", []).is_empty(), "unknown target program errors")
	var chips: Array[String] = []
	for chip in view.find_children("*", "PanelContainer", true, false):
		if chip is OpenUIGameKit.WorldChip and chip.visible: chips.append((chip as OpenUIGameKit.WorldChip).label.text)
	_check(chips.size() == 3 and chips.filter(func(t: String) -> bool: return t.begins_with("Unknown target")).size() == 2 and "Waypoint: Sprite" in chips, "chips: %s" % str(chips))
	_check(world.waypoint_count() == 1 and world.highlight_count() == 0, "unknown targets leave the world alone")
	var plain := Node.new()
	root.add_child(plain)
	view.free()
	# No world at all.
	world.get_parent().remove_child(world)
	var lonely := _make_view("default_dark")
	lonely.set_program("root = Col([a])\na = Waypoint(\"hatch\")")
	await create_timer(0.8).timeout
	var lonely_chip := _of(lonely, "Waypoint") as OpenUIGameKit.WorldChip
	_check(lonely_chip != null and lonely_chip.label.text.begins_with("No OpenUIWorld"), "no world chip: %s" % (lonely_chip.label.text if lonely_chip != null else "null"))
	lonely.free()
	root.add_child(world)

	# 9. Streaming: the same program fed in tiny chunks ends in the same state and leaves no stray world effects.
	var streamed := _make_view("parchment")
	var pos := 0
	while pos < KIT.length():
		streamed.push(KIT.substr(pos, 7))
		pos += 7
		if pos % 70 == 0: await process_frame
	streamed.end_stream()
	await create_timer(0.8).timeout
	_check(streamed.last_result.get("errors", []).is_empty(), "streamed errors")
	_check(world.waypoint_count() == 1 and world.highlight_count() == 0, "streamed world effects: wp %d hl %d" % [world.waypoint_count(), world.highlight_count()])
	var stray := 0
	for chip in streamed.find_children("*", "PanelContainer", true, false):
		if chip is OpenUIGameKit.WorldChip and (chip as OpenUIGameKit.WorldChip).state == "unknown": stray += 1
	_check(stray == 0, "partial ids flashed warnings")
	streamed.free()
	await process_frame

	# 10. Host-side game state for the examples.
	var state := TavernGameState.new()
	state.reset()
	var taken := state.take_loot("torch")
	_check(taken.taken == 1 and state.inventory.size() == 2, "take_loot adds")
	var torch_slot := int(state.inventory[1].slot)
	_check(state.move_item(0, 7).status == "moved" and int(state.inventory[0].slot) == 7, "move to empty slot")
	_check(state.move_item(7, torch_slot).status == "swapped", "swap")
	state.take_loot("all")
	_check(state.inventory.size() == 4 and state.loot().is_empty(), "take all")
	state.loot_left.append({"id": "torch", "name": "Torch", "icon": "scroll", "rarity": "common", "count": 2})
	state.take_loot("torch")
	var count := 0
	for item in state.inventory:
		if item.id == "torch": count = int(item.count)
	_check(count == 5, "stacks merge: %d" % count)
	state.free()

	root.remove_child(world)
	world.free()
	# 11. Tavern integration (replay): rumor branch with Waypoint, weapon compare with prop Highlight, chest loot.
	var scene := (load("res://examples/tavern_3d/tavern.tscn") as PackedScene).instantiate()
	scene.force_replay = true
	scene.autoplay_recordings = false  # these checks ask from an empty board (tests/replay_mode_smoke.gd covers autoplay)
	root.add_child(scene)
	for i in 5: await process_frame
	var game := root.get_node("GameState") as TavernGameState
	_check(scene.world != null and scene.world.has_target("cellar_hatch") and scene.world.has_target("quest_board") and scene.world.has_target("shop_iron_sword") and scene.world.has_target("chest"), "tavern targets: %s" % str(scene.world.target_ids()))
	var board: TavernSurface = scene.mara.surface
	scene.talk_to(scene.mara, "Heard any rumors?")
	await _until_idle(board)
	await process_frame
	var tavern_choices := _of(board.view, "DialogueChoices") as OpenUIGameKit.ChoicesControl
	_check(tavern_choices != null and tavern_choices.buttons.size() == 3 and board.view.last_result.get("errors", []).is_empty(), "rumor screen")
	if tavern_choices != null: tavern_choices.buttons[0].pressed.emit()
	await _until_idle(board)
	for i in 4: await process_frame
	_check(scene.world.waypoint_count() == 1, "Mara waypoint on the cellar hatch: %d" % scene.world.waypoint_count())
	scene.talk_to(scene.mara, "Heard any rumors?")
	await _until_idle(board)
	for i in 4: await process_frame
	_check(scene.world.waypoint_count() == 0, "waypoint unmounts with the screen")
	var shop: TavernSurface = scene.brom.surface
	scene.talk_to(scene.brom, "Show me your best weapons.")
	await _until_idle(shop)
	for i in 3: await process_frame
	var tavern_slot: Control
	for node in shop.view.find_children("*", "Control", true, false):
		if node.get_meta("openui_type", "") == "ItemSlot" and node.get_meta("openui_props", {}).get("item_id", "") == "iron_sword": tavern_slot = node
	_check(tavern_slot != null and shop.view.last_result.get("errors", []).is_empty(), "weapons screen")
	if tavern_slot != null:
		tavern_slot.bound_value.emit("iron_sword")
		for i in 4: await process_frame
		_check(scene.world.is_highlighted("shop_iron_sword"), "iron sword prop highlighted on hover")
		var compare_text := _texts(_of(shop.view, "ItemCompare"))
		_check("+3 ATK" in compare_text and "-1 SPD" in compare_text, "tavern compare deltas: %s" % str(compare_text))
		tavern_slot.bound_value.emit("")
		for i in 4: await process_frame
		_check(not scene.world.is_highlighted("shop_iron_sword"), "prop highlight removed")
	scene.talk_to(scene.brom, "What is in the chest?")
	await _until_idle(shop)
	for i in 4: await process_frame
	_check(scene.world.is_highlighted("chest"), "chest highlighted")
	var tavern_loot := _of(shop.view, "LootWindow") as OpenUIGameKit.LootControl
	_check(tavern_loot != null and shop.view.last_result.get("errors", []).is_empty(), "chest screen")
	if tavern_loot != null:
		tavern_loot.take_all.pressed.emit()
		for i in 4: await process_frame
		_check(game.loot().is_empty() and game.inventory.size() == 4, "take all in tavern: inv %d" % game.inventory.size())
		var tavern_grid := _of(shop.view, "InventoryGrid") as OpenUIGameComponents.GridControl
		var from_slot := int(game.inventory[0].slot)
		var drag2: Variant = tavern_grid.cells[from_slot].drag_payload()
		tavern_grid.cells[8]._drop_data(Vector2.ZERO, drag2)
		for i in 4: await process_frame
		_check(int(game.inventory[0].slot) == 8, "drag-drop moved inventory item to slot 8")
	scene.talk_to(scene.mara, "Show me my quest log.")
	await _until_idle(board)
	for i in 3: await process_frame
	_check(_of(board.view, "QuestLog") != null and board.view.last_result.get("errors", []).is_empty(), "quest log screen")
	if _failure.is_empty():
		print("game kit: OK")
		quit()
	else:
		print("game kit: FAIL " + _failure)
		quit(1)


func _until_idle(surface: TavernSurface) -> void:
	var deadline := Time.get_ticks_msec() + 20000
	await process_frame
	while (surface.busy or surface.client.is_active()) and Time.get_ticks_msec() < deadline: await process_frame
	await process_frame

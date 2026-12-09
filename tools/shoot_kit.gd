# Usage: xvfb-run -a -s "-screen 0 1920x1080x24" $GODOT --path . --resolution 1920x1080 -s tools/shoot_kit.gd
# Drives the tavern in replay mode through every Game Kit component and saves 1280-wide shots to docs/shots/kit-*.png.
extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _snap(file: String) -> void:
	await process_frame
	await process_frame
	var image := root.get_texture().get_image()
	image.resize(1280, int(1280.0 * image.get_height() / image.get_width()), Image.INTERPOLATE_LANCZOS)
	image.save_png("res://docs/shots/" + file)
	print("shot: " + file)


func _until_idle(surface: TavernSurface) -> void:
	var deadline := Time.get_ticks_msec() + 150000
	await process_frame
	while (surface.busy or surface.client.is_active()) and Time.get_ticks_msec() < deadline: await process_frame
	await create_timer(0.6).timeout
	for child in root.get_children():
		if child.get("_xray") != null: child._xray.set_active(false)


func _control(view: OpenUIView, type_name: String, index := 0) -> Control:
	var found := 0
	for node in view.find_children("*", "Control", true, false):
		if node.get_meta("openui_type", "") == type_name:
			if found == index: return node
			found += 1
	return null


func _pixel_of(surface: TavernSurface, control: Control) -> Vector2:
	# Control centre in SubViewport pixels.
	return control.get_global_rect().get_center()


func _run() -> void:
	var scene := (load("res://examples/tavern_3d/tavern.tscn") as PackedScene).instantiate()
	scene.force_replay = true
	root.add_child(scene)
	await create_timer(0.6).timeout
	var player: TavernPlayer = scene.player
	player.release_mouse()
	# Mara: rumors with DialogueChoices and the radial cooldown button.
	player.position = Vector3(-2.7, 0, -1.8)
	player.look_at_point(Vector3(-2.9, 1.0, -3.65))
	scene.talk_to(scene.mara, "Heard any rumors?")
	await _until_idle(scene.board)
	await _snap("kit-dialogue.png")
	var cooldown := _control(scene.board.view, "CooldownButton") as OpenUIGameKit.CooldownControl
	cooldown.button.pressed.emit()
	await create_timer(0.9).timeout
	await _snap("kit-cooldown.png")
	# Branch: the first choice asks about the cellar and Mara marks the hatch (Waypoint).
	var choices := _control(scene.board.view, "DialogueChoices") as OpenUIGameKit.ChoicesControl
	choices.buttons[0].pressed.emit()
	await _until_idle(scene.board)
	await _snap("kit-waypoint-board.png")
	player.position = Vector3(-1.2, 0, 1.6)
	player.look_at_point(Vector3(-4.0, 0.9, -2.6))
	await create_timer(0.4).timeout
	await _snap("kit-waypoint-world.png")
	# Edge arrow: look away from the hatch.
	player.look_at_point(Vector3(3.0, 1.2, 1.0))
	await create_timer(0.4).timeout
	await _snap("kit-waypoint-edge.png")
	# Quest log.
	scene.state.accept("rats_cellar")
	player.position = Vector3(-2.0, 0, -1.6)
	player.look_at_point(Vector3(-2.9, 0.95, -3.65))
	scene.talk_to(scene.mara, "Show me my quest log.")
	await _until_idle(scene.board)
	await create_timer(1.2).timeout
	await _snap("kit-questlog.png")
	# Brom: ItemCompare plus Highlight on the counter prop while hovering a slot.
	player.position = Vector3(2.9, 0, -0.9)
	player.look_at_point(Vector3(2.95, 1.3, -2.45))
	scene.talk_to(scene.brom, "Show me your best weapons.")
	await _until_idle(scene.shop)
	var slot := _control(scene.shop.view, "ItemSlot", 0) as OpenUIGameComponents.CardControl
	var spot := slot.get_global_rect().position + Vector2(40, 30)
	scene.shop.hover(spot + Vector2(-6, 0))
	await process_frame
	scene.shop.hover(spot)
	var deadline := Time.get_ticks_msec() + 60000
	while str(scene.shop.view.state_snapshot().get("$hover", "")) != "iron_sword" and Time.get_ticks_msec() < deadline: await process_frame
	await create_timer(0.8).timeout
	await _snap("kit-compare.png")
	player.position = Vector3(2.3, 0, -0.2)
	player.look_at_point(Vector3(2.4, 1.2, -2.2))
	await create_timer(0.3).timeout
	await _snap("kit-highlight-prop.png")
	scene.shop.unhover()
	# Brom: chest with LootWindow, InventoryGrid and a real drag and drop through the 3D surface.
	scene.talk_to(scene.brom, "What is in the chest?")
	await _until_idle(scene.shop)
	player.position = Vector3(2.9, 0, -0.9)
	player.look_at_point(Vector3(2.95, 1.3, -2.45))
	await create_timer(0.3).timeout
	await _snap("kit-loot.png")
	player.position = Vector3(5.3, 0, -1.4)
	player.look_at_point(Vector3(4.7, 0.5, -4.2))
	await create_timer(0.3).timeout
	await _snap("kit-highlight-chest.png")
	player.position = Vector3(2.9, 0, -0.9)
	player.look_at_point(Vector3(2.95, 1.3, -2.45))
	await create_timer(0.3).timeout
	var loot := _control(scene.shop.view, "LootWindow") as OpenUIGameKit.LootControl
	if loot == null:
		print("DEBUG no loot window; program: ", scene.shop.view.program_text().substr(0, 200), " errors ", scene.shop.view.last_result.get("errors"))
		quit(1)
		return
	loot.take_all.pressed.emit()
	await create_timer(0.8).timeout
	var grid := _control(scene.shop.view, "InventoryGrid") as OpenUIGameComponents.GridControl
	var from_cell := grid.cells[1]
	var to_cell := grid.cells[7]
	var start := from_cell.get_global_rect().get_center()
	var finish := to_cell.get_global_rect().get_center()
	scene.shop.hover(start)
	await process_frame
	scene.shop.click(start, MOUSE_BUTTON_LEFT, true)
	for step in 8:
		scene.shop.hover(start.lerp(finish, float(step + 1) / 8.0))
		await process_frame
	await create_timer(0.2).timeout
	await _snap("kit-drag.png")
	scene.shop.click(finish, MOUSE_BUTTON_LEFT, false)
	await create_timer(0.8).timeout
	await _snap("kit-drop.png")
	quit()

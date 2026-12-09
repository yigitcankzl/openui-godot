# Usage: xvfb-run -a -s "-screen 0 1920x1080x24" $GODOT --path . --resolution 1920x1080 -s tools/shoot_kit_themes.gd
# Renders the same Game Kit program in the neutral theme and the tavern presets (screen-space components only).
extends SceneTree

const PROGRAM := """root = Col([title, row1, row2])
title = Title("OpenUI Game Kit", "lg")
row1 = Row([compare, dlg], 12, "start")
row2 = Row([inv, qlog, loot], 12, "start")
$move = null
$take = ""
$hover = ""
compare = ItemCompare("Iron Sword", {ATK: 8, SPD: 1}, {ATK: 5, SPD: 2}, "Rusty Dagger", "rare")
dlg = DialogueChoices("Mara", "What brings you down here?", [{label: "Looking for work."}, {label: "Just a drink."}])
inv = InventoryGrid([{id: "sword", name: "Sword", icon: "sword", rarity: "rare", slot: 0}, {id: "torch", name: "Torch", icon: "scroll", count: 3, slot: 1}, {id: "ruby", name: "Ruby", icon: "gem", rarity: "epic", count: 2, slot: 2}], 3, $move, null, 6)
qlog = QuestLog([{title: "Rats in the Cellar", status: "active", progress: 0.4}, {title: "Wolves at the Gate", status: "done"}, {title: "The Barrow Lord", status: "available"}], "Quests")
loot = LootWindow([{id: "gem", name: "Ruby", icon: "gem", rarity: "epic", count: 2}, {id: "ring", name: "Silver Ring", icon: "gem", rarity: "rare"}], $take, null, "Chest")
"""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for preset in ["default_dark", "parchment", "tavern_shop"]:
		var view := OpenUIView.new()
		view.library = OpenUIComponentRegistry.from_file("res://addons/openui/library/game.spec.json")
		view.theme_preset = preset
		view.reveal_pacing = false
		var holder := ColorRect.new()
		holder.color = OpenUITheme.preset(preset).background
		holder.custom_minimum_size = Vector2(1280, 720)
		holder.size = Vector2(1280, 720)
		root.add_child(holder)
		view.size = Vector2(1280, 720)
		holder.add_child(view)
		view.set_program(PROGRAM)
		await create_timer(0.8).timeout
		var image := root.get_texture().get_image()
		image.get_region(Rect2i(0, 0, 1280, 720)).save_png("res://docs/shots/kit-theme-%s.png" % preset)
		print("shot: " + preset)
		holder.queue_free()
		await process_frame
	quit()

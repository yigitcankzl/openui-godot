extends SceneTree

const OPENUI_VIEW := preload("res://addons/openui/runtime/openui_view.gd")
const SCENE_BAKER := preload("res://addons/openui/editor/openui_scene_baker.gd")


func _initialize() -> void:
	var out_path := "res://docs/shots/bake-preview.tscn"
	var args := OS.get_cmdline_user_args()
	if not args.is_empty(): out_path = args[0]
	var view := OPENUI_VIEW.new()
	view.reveal_pacing = false
	view.animate_changes = false
	view.reduced_motion = true
	root.add_child(view)
	view.set_program("""
$name = "Ada"
$sortMode = "Rarity"
root = Col([title, card, form, table], 2)
title = Title("Inventory Settings", "xl")
card = Card([cardTitle, actions], "soft", 1, 2)
cardTitle = Text("Quick Actions", "sm", "muted")
actions = Row([equip, split, inspect], 1)
equip = Button("Equip", Action([@ToAssistant("Equip selected item")]))
split = Button("Split", Action([@ToAssistant("Split stack")]), "outline")
inspect = Button("Inspect", Action([@ToAssistant("Inspect selected item")]), "soft")
form = Col([nameField, modeField], 1)
nameField = Input($name, "Name")
modeField = Input($sortMode, "Sort")
table = Grid([headerItem, headerQty, rowOneItem, rowOneQty, rowTwoItem, rowTwoQty], 2, 0, 1)
headerItem = Text("Item", "sm", "muted")
headerQty = Text("Qty", "sm", "muted")
rowOneItem = Text("Health Potion")
rowOneQty = Text("3")
rowTwoItem = Text("Iron Arrow")
rowTwoQty = Text("42")
""")
	await process_frame
	await process_frame
	var result := SCENE_BAKER.save_view_to_path(view, out_path)
	print("bake preview: %s" % str(result))
	quit(0 if result.status == "ok" else 1)

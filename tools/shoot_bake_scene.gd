extends SceneTree

const OPENUI_VIEW := preload("res://addons/openui/runtime/openui_view.gd")
const SCENE_BAKER := preload("res://addons/openui/editor/openui_scene_baker.gd")
const PROGRAM := """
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
"""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/shots"))
	var frame := MarginContainer.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.add_theme_constant_override("margin_left", 56)
	frame.add_theme_constant_override("margin_top", 56)
	frame.add_theme_constant_override("margin_right", 56)
	frame.add_theme_constant_override("margin_bottom", 56)
	root.add_child(frame)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 28)
	frame.add_child(row)
	var live_panel := _panel("Live OpenUI render")
	var baked_panel := _panel("Baked scene snapshot")
	row.add_child(live_panel["panel"])
	row.add_child(baked_panel["panel"])
	var live := OPENUI_VIEW.new()
	live.reveal_pacing = false
	live.animate_changes = false
	live.reduced_motion = true
	(live_panel["body"] as Control).add_child(live)
	live.set_program(PROGRAM)
	await process_frame
	await process_frame
	var baked_result := SCENE_BAKER.save_view_to_path(live, "user://bake-scene-shot.tscn")
	if baked_result.status != "ok":
		push_error("bake screenshot failed: %s" % str(baked_result))
		quit(1)
		return
	var baked_scene := load("user://bake-scene-shot.tscn") as PackedScene
	if baked_scene == null:
		push_error("bake screenshot scene missing")
		quit(1)
		return
	var baked := baked_scene.instantiate() as Control
	if baked == null:
		push_error("bake screenshot root invalid")
		quit(1)
		return
	(baked_panel["body"] as Control).add_child(baked)
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png("res://docs/shots/bake-scene.png")
	quit()


func _panel(title: String) -> Dictionary:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(box)
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", 20)
	box.add_child(label)
	var body := PanelContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(body)
	return {"panel": panel, "body": body}

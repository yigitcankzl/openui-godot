extends SceneTree

const SCENE_BAKER := preload("res://addons/openui/editor/openui_scene_baker.gd")
const LIVE_VIEW_SCRIPT := preload("res://addons/openui/runtime/openui_live_view.gd")
const VIEW_SIZE := Vector2i(1280, 720)
const RECT_EPSILON := 4.0
const SAMPLE_PROGRAM := """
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
var _failure := ""


func _initialize() -> void:
	root.size = VIEW_SIZE
	var host := Control.new()
	host.name = "BakeSceneHost"
	host.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	host.size = Vector2(VIEW_SIZE)
	host.custom_minimum_size = Vector2(VIEW_SIZE)
	root.add_child(host)
	var view := OpenUIView.new()
	view.reveal_pacing = false
	view.animate_changes = false
	view.reduced_motion = true
	host.add_child(view)
	view.set_program(SAMPLE_PROGRAM)
	await process_frame
	await process_frame
	_check(view.rendered_node_count() >= 12, "view did not render expected nodes")
	var baked_path := "user://bake_scene_smoke.tscn"
	var baked_result := SCENE_BAKER.save_view_to_path(view, baked_path)
	_check(baked_result.status == "ok", "snapshot bake failed: %s" % str(baked_result))
	var baked_scene := load(baked_path) as PackedScene
	_check(baked_scene != null, "snapshot scene missing")
	var baked_root := baked_scene.instantiate() as Control
	_check(baked_root != null, "snapshot root is not a Control")
	if baked_root != null:
		host.add_child(baked_root)
		await process_frame
		await process_frame
		var baked_rect := baked_root.get_global_rect()
		_check(_near(baked_rect.position.x, 0.0, 1.0) and _near(baked_rect.position.y, 0.0, 1.0), "snapshot root is not full-rect anchored")
		_check(_near(baked_rect.size.x, host.size.x, 1.0) and _near(baked_rect.size.y, host.size.y, 1.0), "snapshot root size mismatch viewport")
		var baked_ids := _statement_ids(baked_root)
		_check(baked_ids.size() == view.rendered_node_count(), "snapshot node count mismatch (%d vs %d)" % [baked_ids.size(), view.rendered_node_count()])
		for statement_id in ["root", "title", "card", "actions", "equip", "split", "inspect", "nameField", "modeField", "table", "headerItem", "rowOneItem"]:
			var source := view.statement_node(statement_id)
			var baked := _statement_node_in(baked_root, statement_id)
			_check(source != null and baked is Control, "snapshot node missing: %s" % statement_id)
			if source == null or not baked is Control: continue
			_check(_classes_match(source as Control, baked as Control), "snapshot type mismatch: %s" % statement_id)
			_check((source as Control).get_global_rect().size.length() > 2.0, "live node has no layout rect: %s" % statement_id)
			_check((baked as Control).get_global_rect().size.length() > 2.0, "snapshot node has no layout rect: %s" % statement_id)
			if _has_property(source, "text") and _has_property(baked, "text"):
				_check(str((baked as Object).get("text")) == str((source as Object).get("text")), "snapshot text mismatch: %s" % statement_id)
		var equip := _statement_node_in(baked_root, "equip")
		_check(equip != null and equip.has_meta("openui_baked_action"), "snapshot action metadata missing")
		var field := _statement_node_in(baked_root, "nameField")
		_check(field != null, "snapshot binding field missing")
		if field != null:
			var bindings: Array = field.get_meta("openui_baked_bindings", [])
			_check(bindings.has("$name"), "snapshot bindings metadata missing")
		var live_host := _render_host(view)
		var baked_host := _render_host(baked_root)
		var live_controls := _visible_controls(live_host)
		var baked_controls := _visible_controls(baked_host)
		_check(live_controls.size() == baked_controls.size(), "snapshot visible control count mismatch (%d vs %d)" % [baked_controls.size(), live_controls.size()])
		var compare_count := mini(live_controls.size(), baked_controls.size())
		for i in compare_count:
			var live_entry: Dictionary = live_controls[i]
			var baked_entry: Dictionary = baked_controls[i]
			_check(str(live_entry["path"]) == str(baked_entry["path"]), "snapshot structure mismatch at %d" % i)
			_check(_entry_classes_match(live_entry, baked_entry), "snapshot class mismatch at %s (%s vs %s)" % [str(live_entry["path"]), str(live_entry["class_name"]), str(baked_entry["class_name"])])
			_check(str(live_entry["text"]) == str(baked_entry["text"]), "snapshot visible text mismatch at %s" % str(live_entry["path"]))
			var live_rect: Rect2 = live_entry["rect"]
			var baked_rect_entry: Rect2 = baked_entry["rect"]
			_check(_rect_near(live_rect, baked_rect_entry, RECT_EPSILON), "snapshot rect mismatch at %s" % str(live_entry["path"]))
	var live_path := "user://bake_scene_live_smoke.tscn"
	var live_result := SCENE_BAKER.save_view_to_path(view, live_path, true)
	_check(live_result.status == "ok", "live bake failed: %s" % str(live_result))
	var live_scene := load(live_path) as PackedScene
	_check(live_scene != null, "live scene missing")
	var live_root := live_scene.instantiate()
	_check(live_root != null and live_root.get_script() == LIVE_VIEW_SCRIPT, "live bake did not use OpenUILiveView")
	if live_root != null:
		host.add_child(live_root)
		await process_frame
		await process_frame
		_check((live_root as OpenUIView).rendered_node_count() >= 12, "live scene did not render program text")
		live_root.queue_free()
	if baked_root != null and baked_root.is_inside_tree(): baked_root.queue_free()
	view.queue_free()
	host.queue_free()
	await process_frame
	print("bake scene: OK" if _failure.is_empty() else "bake scene: FAIL " + _failure)
	quit(0 if _failure.is_empty() else 1)


func _check(condition: bool, message: String) -> void:
	if not condition: _failure += message + "; "


func _statement_ids(root_node: Control) -> Array[String]:
	var ids: Array[String] = []
	for candidate in root_node.find_children("*", "Control", true, false):
		var statement_id := str((candidate as Node).get_meta("openui_statement_id", ""))
		if not statement_id.is_empty(): ids.append(statement_id)
	var root_id := str(root_node.get_meta("openui_statement_id", ""))
	if not root_id.is_empty(): ids.append(root_id)
	return ids


func _has_property(object: Object, name: String) -> bool:
	for entry: Dictionary in object.get_property_list():
		if str(entry.name) == name: return true
	return false


func _statement_node_in(root_node: Control, statement_id: String) -> Control:
	for candidate in root_node.find_children("*", "Control", true, false):
		if str((candidate as Node).get_meta("openui_statement_id", "")) == statement_id:
			return candidate as Control
	var root_id := str(root_node.get_meta("openui_statement_id", ""))
	return root_node if root_id == statement_id else null


func _render_host(root_node: Control) -> Control:
	if root_node.name == "OpenUIScroll" or root_node.name == "OpenUIContent": return root_node
	var scroll := root_node.find_child("OpenUIScroll", true, false)
	if scroll is Control: return scroll as Control
	var content := root_node.find_child("OpenUIContent", true, false)
	if content is Control: return content as Control
	return root_node


func _visible_controls(root_node: Control) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	_walk_controls(root_node, "0", out)
	return out


func _walk_controls(control: Control, path: String, out: Array[Dictionary]) -> void:
	if control.visible:
		out.append({
			"path": path,
			"class_name": control.get_class(),
			"openui_type": str(control.get_meta("openui_type", "")),
			"vertical": bool(control.get("vertical")) if _has_property(control, "vertical") else true,
			"text": _control_text(control),
			"rect": control.get_global_rect(),
		})
	var child_index := 0
	for child in control.get_children():
		if child is Control:
			_walk_controls(child as Control, "%s/%d" % [path, child_index], out)
			child_index += 1


func _control_text(control: Control) -> String:
	if _has_property(control, "text"): return str((control as Object).get("text"))
	return ""


func _rect_near(left: Rect2, right: Rect2, epsilon: float) -> bool:
	return _near(left.position.x, right.position.x, epsilon) \
		and _near(left.position.y, right.position.y, epsilon) \
		and _near(left.size.x, right.size.x, epsilon) \
		and _near(left.size.y, right.size.y, epsilon)


func _near(left: float, right: float, epsilon: float) -> bool:
	return absf(left - right) <= epsilon


func _classes_match(source: Control, baked: Control) -> bool:
	var expected := _expected_class(str(source.get_meta("openui_type", "")), bool(source.get("vertical")) if _has_property(source, "vertical") else true)
	if expected.is_empty(): return baked.get_class() == source.get_class()
	return baked.is_class(expected)


func _entry_classes_match(live_entry: Dictionary, baked_entry: Dictionary) -> bool:
	var expected := _expected_class(str(live_entry["openui_type"]), bool(live_entry["vertical"]))
	if expected.is_empty(): return str(live_entry["class_name"]) == str(baked_entry["class_name"])
	return str(baked_entry["class_name"]) == expected


func _expected_class(openui_type: String, vertical: bool) -> String:
	match openui_type:
		"Col", "Form", "Stack": return "VBoxContainer"
		"Row": return "HBoxContainer"
		"Box": return "VBoxContainer" if vertical else "HBoxContainer"
	return ""

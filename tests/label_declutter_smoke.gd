extends SceneTree

## Label declutter and scenery sight lines, headless. The skeleton-knights take that judges saw
## with stacked names: two figures side by side, a bridge, a ruined tower and a campfire. After a
## few frames no two names (scenery captions, nameplates) overlap on screen, a tower's name
## floats over its flag, and the tower does not stand between the camera and the bridge. The
## solver alone: the farther label moves, an up-only label never slides, a side-only label never
## rises, a label that cannot get fully clear still gets clearer, and one past the top drops back.

const DECLUTTER := preload("res://addons/openui_world/openui_label_declutter.gd")
const LAYOUT := preload("res://addons/openui_world/openui_scenery_layout.gd")
const PROGRAM := """root = Area([focus, bridge, tower, campfire, foe_a, foe_b])
focus = CameraFocus("enemy_floor")
bridge = Prop("bridge", "Stone Bridge", "scenery")
tower = Prop("tower", "Ruined Tower", "scenery")
campfire = Prop("campfire", "Smoldering Campfire", "scenery")
foe_a = Enemy("Fen Castellan", "skeleton_warrior", 8, 8, null, "enemy_floor")
foe_b = Enemy("Keep Skirmisher", "skeleton_minion", 8, 8, null, "enemy_floor")
"""

var _failure := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_solver()
	var view := _make_view()
	var result := view.set_program(PROGRAM)
	_check(result.get("errors", []).is_empty(), "program did not parse: %s" % JSON.stringify(result.get("errors", [])))
	for i in 90: await process_frame
	var camera := view.get_viewport().get_camera_3d()
	var labels: Array[Node3D] = []
	for node in get_nodes_in_group(DECLUTTER.GROUP):
		if view.is_ancestor_of(node) and (node as Node3D).is_visible_in_tree(): labels.append(node as Node3D)
	_check(labels.size() == 5, "expected 3 scenery names and 2 nameplates, got %d" % labels.size())
	var rects: Array[Rect2] = []
	for label in labels: rects.append(OpenUIStreamView.part_screen_rect(label, camera))
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			_check(not rects[i].intersects(rects[j]), "%s and %s overlap on screen (%s, %s)" % [_owner_name(labels[i]), _owner_name(labels[j]), rects[i], rects[j]])
	var tower := view.statement_node("tower")
	var caption := tower.get_node("Caption") as Label3D
	_check(caption.position.y > tower.call("_model_top"), "the tower's name sits inside the tower")
	var anchor := view._anchors.get("scenery") as Node3D
	var basis := anchor.global_basis.orthonormalized()
	var bridge_rect: Variant = LAYOUT.footprint(view.statement_node("bridge"), basis, anchor.global_position)
	var tower_at := basis.inverse() * (tower.global_position - anchor.global_position)
	var eye := basis.inverse() * (camera.global_position - anchor.global_position)
	if bridge_rect is Rect2:
		var b := bridge_rect as Rect2
		# where the tower lines up with the bridge's front edge, seen from the camera
		var seen := eye.x + (tower_at.x - eye.x) * (eye.z - b.end.y) / (eye.z - tower_at.z) if eye.z > tower_at.z else tower_at.x
		var in_front := tower_at.z > b.end.y and seen > b.position.x + b.size.x * 0.2 and seen < b.end.x - b.size.x * 0.2
		_check(not in_front, "the tower stands in front of the bridge (tower %s, bridge %s)" % [Vector2(tower_at.x, tower_at.z), b])
	else:
		_check(false, "bridge footprint missing")
	view.queue_free()
	print("label declutter smoke: %s (solver, five labels apart, name over the flag, tower clear of the bridge)" % ("OK" if _failure.is_empty() else "FAIL " + _failure))
	quit(0 if _failure.is_empty() else 1)


func _check_solver() -> void:
	var screen := Rect2(0, 0, 1280, 720)
	var near := Rect2(500, 300, 200, 40)
	var labels: Array[Rect2] = [near]
	var none: Array[Rect2] = []
	var far := Rect2(560, 310, 200, 40)
	var up := DECLUTTER._clear_of(far, labels, none, "up", Vector2.ZERO, screen)
	_check(up.x == 0.0 and up.y < 0.0 and not Rect2(far.position + up, far.size).intersects(near), "an up-only label did not rise clear: %s" % up)
	var side := DECLUTTER._clear_of(Rect2(640, 300, 200, 40), labels, none, "side", Vector2.ZERO, screen)
	_check(side.y == 0.0 and side.x > 0.0 and not Rect2(Vector2(640, 300) + side, Vector2(200, 40)).intersects(near), "a side-only label did not slide clear: %s" % side)
	var free := DECLUTTER._clear_of(Rect2(900, 300, 100, 40), labels, none, "both", Vector2.ZERO, screen)
	_check(free == Vector2.ZERO, "a label with room moved: %s" % free)
	# a figure wider than any allowed slide: the label still ends up less covered
	var figure := Rect2(450, 250, 190, 200)
	var bodies: Array[Rect2] = [figure]
	var stuck := Rect2(560, 300, 100, 30)
	var partial := DECLUTTER._clear_of(stuck, none, bodies, "side", Vector2.ZERO, screen)
	_check(Rect2(stuck.position + partial, stuck.size).intersection(figure).get_area() < stuck.intersection(figure).get_area(), "a covered label did not get clearer")
	var high := DECLUTTER._clear_of(Rect2(600, -20, 200, 40), none, none, "up", Vector2.ZERO, screen)
	_check(high.y > 0.0, "a label past the top did not drop back into view: %s" % high)


func _owner_name(label: Node3D) -> String:
	var node: Node = label
	while node != null and not node.has_meta("openui_type"): node = node.get_parent()
	return str(node.name) if node != null else str(label.name)


func _make_view() -> OpenUIWorldView:
	var view := OpenUIWorldView.new()
	view.interaction_enabled = false
	view.theme_switcher_enabled = false
	root.add_child(view)
	var camera := Camera3D.new()
	camera.position = Vector3(0.2, 1.75, 2.3)
	camera.current = true
	view.add_child(camera)
	camera.look_at(Vector3(0.1, 0.75, 0.3))
	for spec in [["enemy_floor", Vector3(0.2, 0.64, 0.3), 0.34], ["scenery", Vector3(0, 0.64, 0.5), 0.27]]:
		var marker := Marker3D.new()
		marker.position = spec[1]
		marker.scale = Vector3.ONE * float(spec[2])
		view.add_child(marker)
		view.register_anchor(str(spec[0]), marker)
	return view


func _check(condition: bool, message: String) -> void:
	if not condition and _failure.is_empty(): _failure = message

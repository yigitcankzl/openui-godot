class_name OpenUIWorld
extends Node

## Host interface for world-bound OpenUI components (Waypoint, Highlight).
## The game registers string ids for its Node3D / Node2D objects; components refer to them by id:
##   var world := OpenUIWorld.new(); add_child(world)
##   world.register("cellar_hatch", hatch_node, "Cellar hatch")
## Unknown ids never crash: the component shows a warning chip and the world stays untouched.

signal target_registered(id: String)
signal waypoint_changed
signal highlight_changed

const GROUP := "openui_world"

var _targets: Dictionary = {}
var _labels: Dictionary = {}
var _waypoints: Dictionary = {}
var _highlights: Dictionary = {}
var _hud: Control
var _time := 0.0


func _enter_tree() -> void:
	add_to_group(GROUP)


## The world node of the running game, or null when the host has none.
static func find(from: Node) -> OpenUIWorld:
	if from == null or not from.is_inside_tree(): return null
	return from.get_tree().get_first_node_in_group(GROUP) as OpenUIWorld


func register(id: String, node: Node, label := "") -> void:
	_targets[id] = node
	_labels[id] = label if not label.is_empty() else id.capitalize()
	target_registered.emit(id)


func unregister(id: String) -> void:
	_targets.erase(id)
	_labels.erase(id)


func has_target(id: String) -> bool:
	return _targets.has(id) and is_instance_valid(_targets[id])


func target_node(id: String) -> Node:
	return _targets.get(id) as Node if has_target(id) else null


func target_label(id: String) -> String:
	return str(_labels.get(id, id))


func target_ids() -> Array:
	return _targets.keys()


func world_position(id: String) -> Variant:
	var node := target_node(id)
	if node is Node3D: return (node as Node3D).global_position
	if node is Node2D: return (node as Node2D).global_position
	if node is Control: return (node as Control).global_position + (node as Control).size * 0.5
	return null


# ------------------------------------------------------------------ waypoints

## Shows a marker on the target for `owner_id` (the mounted component). Returns false for unknown targets.
func set_waypoint(owner_id: int, target: String, label: String, color: Color) -> bool:
	clear_waypoint(owner_id)
	if not has_target(target): return false
	_waypoints[owner_id] = {"target": target, "label": label, "color": color, "marker": _make_marker(target, label, color)}
	_ensure_hud()
	waypoint_changed.emit()
	return true


func clear_waypoint(owner_id: int) -> void:
	if not _waypoints.has(owner_id): return
	var marker: Variant = _waypoints[owner_id].marker
	if marker is Node and is_instance_valid(marker): (marker as Node).queue_free()
	_waypoints.erase(owner_id)
	waypoint_changed.emit()


func waypoint_count() -> int:
	return _waypoints.size()


func waypoint_marker(owner_id: int) -> Node:
	return _waypoints[owner_id].marker if _waypoints.has(owner_id) else null


func _make_marker(target: String, label_text: String, color: Color) -> Node:
	var node := target_node(target)
	var marker: Node
	if node is Node3D:
		var root := Node3D.new()
		root.name = "OpenUIWaypoint"
		var diamond := Node3D.new()
		diamond.name = "Diamond"
		diamond.position.y = 1.7
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = 1.4
		material.roughness = 0.35
		for flip in [false, true]:
			var half := MeshInstance3D.new()
			var cone := CylinderMesh.new()
			cone.top_radius = 0.0
			cone.bottom_radius = 0.17
			cone.height = 0.26
			cone.radial_segments = 4
			cone.rings = 1
			half.mesh = cone
			half.material_override = material
			half.position.y = 0.13 if not flip else -0.13
			half.rotation_degrees.x = 180.0 if flip else 0.0
			half.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			diamond.add_child(half)
		root.add_child(diamond)
		var label := Label3D.new()
		label.name = "Label"
		label.text = label_text
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.fixed_size = true
		label.pixel_size = 0.0011
		label.font_size = 40
		label.outline_size = 10
		label.modulate = color.lightened(0.35)
		label.no_depth_test = true
		label.position.y = 2.12
		root.add_child(label)
		marker = root
	else:
		var label2 := Label.new()
		label2.name = "OpenUIWaypoint"
		label2.text = "v " + label_text
		label2.add_theme_color_override("font_color", color)
		label2.add_theme_color_override("font_outline_color", Color.BLACK)
		label2.add_theme_constant_override("outline_size", 6)
		label2.position = Vector2(-20, -44)
		label2.z_index = 100
		marker = label2
	node.add_child(marker)
	return marker


func _process(delta: float) -> void:
	_time += delta
	for entry in _waypoints.values():
		var marker: Variant = entry.marker
		if marker is Node3D and is_instance_valid(marker):
			(marker as Node3D).get_node("Diamond").rotation.y += delta * 1.6
			(marker as Node3D).get_node("Diamond").position.y = 1.7 + sin(_time * 2.4) * 0.07
	if _hud != null and not _waypoints.is_empty(): _hud.queue_redraw()


func _ensure_hud() -> void:
	if _hud != null: return
	var layer := CanvasLayer.new()
	layer.name = "OpenUIWaypointHud"
	layer.layer = 4
	add_child(layer)
	_hud = Control.new()
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.draw.connect(_draw_edge_arrows)
	layer.add_child(_hud)


## Screen point of a target and whether it is visible on screen, or null when it cannot be projected.
func project(id: String) -> Variant:
	var node := target_node(id)
	if node == null: return null
	var viewport := get_viewport()
	var rect := Rect2(Vector2.ZERO, viewport.get_visible_rect().size)
	if node is Node3D:
		var camera := viewport.get_camera_3d()
		if camera == null: return null
		var point := (node as Node3D).global_position + Vector3(0, 1.0, 0)
		var behind := camera.is_position_behind(point)
		var screen := camera.unproject_position(point)
		return {"screen": screen, "on_screen": not behind and rect.grow(-28).has_point(screen), "behind": behind}
	if node is CanvasItem:
		var screen2 := (node as CanvasItem).get_global_transform_with_canvas().origin
		return {"screen": screen2, "on_screen": rect.grow(-28).has_point(screen2), "behind": false}
	return null


func _draw_edge_arrows() -> void:
	var size := _hud.size
	var center := size * 0.5
	var font := ThemeDB.fallback_font
	for entry in _waypoints.values():
		var info: Variant = project(str(entry.target))
		if info == null or info.on_screen: continue
		var direction: Vector2 = info.screen - center
		if info.behind: direction = -direction
		if direction.length() < 1.0: direction = Vector2.DOWN
		direction = direction.normalized()
		# Clamp to the screen border along the direction.
		var half := size * 0.5 - Vector2(70, 60)
		var scale := minf(half.x / maxf(absf(direction.x), 0.001), half.y / maxf(absf(direction.y), 0.001))
		var point := center + direction * scale
		var color: Color = entry.color
		var side := Vector2(-direction.y, direction.x)
		var tip := point + direction * 30.0
		var points := PackedVector2Array([tip, point - direction * 14.0 + side * 22.0, point - direction * 5.0, point - direction * 14.0 - side * 22.0])
		_hud.draw_colored_polygon(points, color)
		_hud.draw_polyline(PackedVector2Array([points[0], points[1], points[2], points[3], points[0]]), Color(0, 0, 0, 0.7), 2.0)
		var text: String = str(entry.label)
		var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20)
		var text_pos := point - direction * 52.0 - text_size * 0.5 + Vector2(0, 6)
		text_pos.x = clampf(text_pos.x, 8.0, size.x - text_size.x - 8.0)
		text_pos.y = clampf(text_pos.y, 20.0, size.y - 8.0)
		_hud.draw_string_outline(font, text_pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 7, Color.BLACK)
		_hud.draw_string(font, text_pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, color.lightened(0.3))


# ------------------------------------------------------------------ highlights

## Outlines the target while `owner_id` is mounted. Several owners can share one target.
func set_highlight(owner_id: int, target: String, color: Color) -> bool:
	clear_highlight(owner_id)
	if not has_target(target): return false
	var node := target_node(target)
	if not _highlights.has(node): _highlights[node] = {"owners": {}, "saved": {}, "tween": null}
	var entry: Dictionary = _highlights[node]
	entry.owners[owner_id] = color
	_apply_highlight(node, entry)
	highlight_changed.emit()
	return true


func clear_highlight(owner_id: int) -> void:
	for node in _highlights.keys().duplicate():
		var entry: Dictionary = _highlights[node]
		if not entry.owners.has(owner_id): continue
		entry.owners.erase(owner_id)
		if entry.owners.is_empty():
			_remove_highlight(node, entry)
			_highlights.erase(node)
		else:
			_apply_highlight(node, entry)
		highlight_changed.emit()


func is_highlighted(id: String) -> bool:
	var node := target_node(id)
	return node != null and _highlights.has(node)


func highlight_count() -> int:
	return _highlights.size()


func _apply_highlight(node: Node, entry: Dictionary) -> void:
	var color: Color = entry.owners.values().back()
	if node is Node3D:
		for mesh in _meshes(node):
			if not entry.saved.has(mesh): entry.saved[mesh] = mesh.material_overlay
			var material := _overlay_material_for(color)
			mesh.material_overlay = material
	elif node is CanvasItem:
		var item := node as CanvasItem
		if not entry.saved.has(item): entry.saved[item] = item.self_modulate
		if entry.tween is Tween and entry.tween.is_valid(): (entry.tween as Tween).kill()
		var bright := Color(1.0 + color.r, 1.0 + color.g, 1.0 + color.b, 1.0)
		var tween := item.create_tween().set_loops()
		tween.tween_property(item, "self_modulate", bright, 0.45).set_trans(Tween.TRANS_SINE)
		tween.tween_property(item, "self_modulate", entry.saved[item], 0.45).set_trans(Tween.TRANS_SINE)
		entry.tween = tween


func _remove_highlight(node: Node, entry: Dictionary) -> void:
	if entry.tween is Tween and entry.tween.is_valid(): (entry.tween as Tween).kill()
	for item in entry.saved:
		if not is_instance_valid(item): continue
		if item is GeometryInstance3D: (item as GeometryInstance3D).material_overlay = entry.saved[item]
		elif item is CanvasItem: (item as CanvasItem).self_modulate = entry.saved[item]


func _meshes(node: Node) -> Array[GeometryInstance3D]:
	var result: Array[GeometryInstance3D] = []
	if node is MeshInstance3D: result.append(node)
	for child in node.find_children("*", "MeshInstance3D", true, false):
		if not _inside_marker(child, node): result.append(child)
	return result


func _inside_marker(child: Node, boundary: Node) -> bool:
	var current := child.get_parent()
	while current != null and current != boundary:
		if current.name == &"OpenUIWaypoint": return true
		current = current.get_parent()
	return false


func _overlay_material_for(color: Color) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = "shader_type spatial;\nrender_mode unshaded, blend_add, depth_draw_never;\nuniform vec4 glow : source_color = vec4(1.0, 0.8, 0.3, 1.0);\nvoid fragment() {\n\tfloat rim = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 2.0);\n\tfloat pulse = 0.72 + 0.28 * sin(TIME * 4.2);\n\tALBEDO = glow.rgb * (0.12 + rim * 1.6) * pulse;\n\tALPHA = clamp(0.30 + rim, 0.0, 1.0);\n}\n"
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("glow", color)
	return material

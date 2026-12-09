extends Node3D

signal activated(event: Dictionary)
signal sfx(name: String)

const FONT_PATH := "res://assets/fonts/im_fell_english/IMFellEnglish-Regular.ttf"

var _props: Dictionary = {
	"nodes": [],
	"paths": [],
	"current": "",
	"action": "",
}

var _built := false
var _focused := false
var _structure_key := ""
var _hovered_node := ""
var _current_node := ""

var _table := Node3D.new()
var _map_root := Node3D.new()
var _map_mesh := MeshInstance3D.new()
var _path_root := Node3D.new()
var _node_root := Node3D.new()
var _figurine := Node3D.new()
var _hit := Area3D.new()
var _map_material := StandardMaterial3D.new()

var _node_points: Dictionary = {}
var _node_markers: Dictionary = {}


func _ready() -> void:
	_ensure_built()
	set_process_unhandled_input(true)


func configure(props: Dictionary) -> void:
	_ensure_built()
	_props = _props.duplicate(true)
	for key in props.keys():
		_props[key] = props[key]
	var next_key := JSON.stringify(_props.get("nodes", [])) + "|" + JSON.stringify(_props.get("paths", []))
	if next_key != _structure_key:
		_structure_key = next_key
		_rebuild_map()
	var next_current := str(_props.get("current", ""))
	if next_current != _current_node and not next_current.is_empty():
		var previous := _current_node
		_current_node = next_current
		_move_figurine(previous, _current_node)


func appear() -> void:
	_ensure_built()
	visible = true
	_map_root.scale = Vector3(0.04, 1.0, 1.0)
	_map_root.rotation.z = -0.12
	sfx.emit("map_unroll")
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(_map_root, "scale:x", 1.0, 0.38)
	tween.parallel().tween_property(_map_root, "rotation:z", 0.0, 0.38)


func disappear() -> void:
	var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(_map_root, "scale:x", 0.02, 0.22)
	tween.parallel().tween_property(self, "position:y", position.y - 0.1, 0.22)
	tween.chain().tween_callback(queue_free)


func set_focused(on: bool) -> void:
	_focused = on
	_map_material.emission_enabled = on
	_map_material.emission = Color("f7c173") if on else Color.BLACK
	_map_material.emission_energy_multiplier = 0.35 if on else 0.0


func _unhandled_input(event: InputEvent) -> void:
	if not _focused:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		var pick := _hovered_node if not _hovered_node.is_empty() else _current_node
		if not pick.is_empty():
			_emit_pick(pick)


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_build_table()
	_build_map_surface()
	_build_figurine()
	_build_root_interaction()
	_rebuild_map()


func _build_table() -> void:
	add_child(_table)
	var base := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.85
	cyl.bottom_radius = 0.8
	cyl.height = 0.24
	base.mesh = cyl
	base.position = Vector3(0, -0.12, 0)
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color("5a3a27")
	base_mat.roughness = 0.86
	base.material_override = base_mat
	_table.add_child(base)

	var top := MeshInstance3D.new()
	var top_mesh := CylinderMesh.new()
	top_mesh.top_radius = 0.88
	top_mesh.bottom_radius = 0.88
	top_mesh.height = 0.04
	top.mesh = top_mesh
	top.position = Vector3(0, 0.02, 0)
	var top_mat := StandardMaterial3D.new()
	top_mat.albedo_color = Color("6a4934")
	top_mat.roughness = 0.82
	top.material_override = top_mat
	_table.add_child(top)


func _build_map_surface() -> void:
	add_child(_map_root)
	var plane := PlaneMesh.new()
	plane.size = Vector2(1.42, 1.0)
	plane.subdivide_width = 3
	plane.subdivide_depth = 2
	_map_mesh.mesh = plane
	_map_mesh.position = Vector3(0, 0.055, 0)
	_map_material.albedo_color = Color("d6bb87")
	_map_material.roughness = 0.95
	_map_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_map_mesh.material_override = _map_material
	_map_root.add_child(_map_mesh)
	_map_root.add_child(_path_root)
	_map_root.add_child(_node_root)


func _build_figurine() -> void:
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.height = 0.14
	cap.radius = 0.03
	body.mesh = cap
	body.position = Vector3(0, 0.09, 0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("b02f3c")
	mat.roughness = 0.3
	body.material_override = mat
	_figurine.add_child(body)
	_map_root.add_child(_figurine)


func _build_root_interaction() -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.6, 0.4, 1.2)
	shape.shape = box
	shape.position = Vector3(0, 0.2, 0)
	_hit.add_child(shape)
	_hit.input_ray_pickable = true
	_hit.mouse_entered.connect(func() -> void:
		set_focused(true)
	)
	_hit.mouse_exited.connect(func() -> void:
		set_focused(false)
	)
	add_child(_hit)


func _rebuild_map() -> void:
	for child in _path_root.get_children():
		child.queue_free()
	for child in _node_root.get_children():
		child.queue_free()
	_node_points.clear()
	_node_markers.clear()
	var nodes := _props.get("nodes", [])
	if not nodes is Array or nodes.is_empty():
		return
	var min_x := 1e20
	var max_x := -1e20
	var min_y := 1e20
	var max_y := -1e20
	for node_data in nodes:
		if not node_data is Dictionary:
			continue
		var nx := float(node_data.get("x", 0.0))
		var ny := float(node_data.get("y", 0.0))
		min_x = mini(min_x, nx)
		max_x = maxi(max_x, nx)
		min_y = mini(min_y, ny)
		max_y = maxi(max_y, ny)
	var range_x := maxf(0.001, max_x - min_x)
	var range_y := maxf(0.001, max_y - min_y)
	for node_data in nodes:
		if not node_data is Dictionary:
			continue
		var id := str(node_data.get("id", ""))
		if id.is_empty():
			continue
		var px := ((float(node_data.get("x", 0.0)) - min_x) / range_x - 0.5) * 1.16
		var pz := ((float(node_data.get("y", 0.0)) - min_y) / range_y - 0.5) * 0.76
		var point := Vector3(px, 0.062, pz)
		_node_points[id] = point
		_make_node_marker(id, str(node_data.get("name", id)), str(node_data.get("kind", "road")), point)
	_rebuild_paths()
	var configured_current := str(_props.get("current", ""))
	if configured_current.is_empty():
		configured_current = str((_props.get("nodes", [{}]) as Array)[0].get("id", ""))
	_current_node = configured_current
	if _node_points.has(_current_node):
		_figurine.position = _node_points[_current_node] + Vector3(0, 0.035, 0)


func _make_node_marker(id: String, title: String, kind: String, point: Vector3) -> void:
	var marker := Node3D.new()
	marker.name = "Node_" + id
	marker.position = point
	_node_root.add_child(marker)
	_node_markers[id] = marker

	var landmark := _landmark(kind)
	marker.add_child(landmark)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.03
	torus.outer_radius = 0.04
	ring.mesh = torus
	ring.rotation.x = PI * 0.5
	ring.position = Vector3(0, 0.005, 0)
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color("caa25e")
	ring.material_override = ring_mat
	marker.add_child(ring)

	var label := Label3D.new()
	label.text = title.substr(0, 20)
	label.font = _load_serif_font()
	label.font_size = 22
	label.pixel_size = 0.0012
	label.modulate = Color("2f1f12")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0, 0.13, 0)
	marker.add_child(label)

	var area := Area3D.new()
	area.input_ray_pickable = true
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.085
	shape.shape = sphere
	area.add_child(shape)
	area.mouse_entered.connect(func() -> void:
		_hover_node(id, true)
	)
	area.mouse_exited.connect(func() -> void:
		_hover_node(id, false)
	)
	area.input_event.connect(func(_camera: Camera3D, event: InputEvent, _pos: Vector3, _normal: Vector3, _shape_idx: int) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_emit_pick(id)
	)
	marker.add_child(area)


func _landmark(kind: String) -> Node3D:
	var root := Node3D.new()
	root.scale = Vector3.ONE * 1.45
	match kind.to_lower():
		"tree", "forest":
			var trunk := MeshInstance3D.new()
			var trunk_mesh := CylinderMesh.new()
			trunk_mesh.top_radius = 0.012
			trunk_mesh.bottom_radius = 0.016
			trunk_mesh.height = 0.08
			trunk.mesh = trunk_mesh
			trunk.position.y = 0.04
			var trunk_mat := StandardMaterial3D.new()
			trunk_mat.albedo_color = Color("5d3a22")
			trunk.material_override = trunk_mat
			root.add_child(trunk)
			var leaves := MeshInstance3D.new()
			var cone := CylinderMesh.new()
			cone.top_radius = 0.0
			cone.bottom_radius = 0.05
			cone.height = 0.12
			leaves.mesh = cone
			leaves.position.y = 0.14
			var leaves_mat := StandardMaterial3D.new()
			leaves_mat.albedo_color = Color("3f7f42")
			leaves.material_override = leaves_mat
			root.add_child(leaves)
		"tower", "keep", "city":
			var tower := MeshInstance3D.new()
			var tower_mesh := CylinderMesh.new()
			tower_mesh.top_radius = 0.03
			tower_mesh.bottom_radius = 0.03
			tower_mesh.height = 0.14
			tower.mesh = tower_mesh
			tower.position.y = 0.07
			var tower_mat := StandardMaterial3D.new()
			tower_mat.albedo_color = Color("9ea0a2")
			tower.material_override = tower_mat
			root.add_child(tower)
			var roof := MeshInstance3D.new()
			var roof_mesh := CylinderMesh.new()
			roof_mesh.top_radius = 0.0
			roof_mesh.bottom_radius = 0.042
			roof_mesh.height = 0.08
			roof.mesh = roof_mesh
			roof.position.y = 0.18
			var roof_mat := StandardMaterial3D.new()
			roof_mat.albedo_color = Color("7a2f2f")
			roof.material_override = roof_mat
			root.add_child(roof)
		"cave", "dungeon":
			var cave := MeshInstance3D.new()
			var cave_mesh := SphereMesh.new()
			cave_mesh.radius = 0.06
			cave_mesh.height = 0.08
			cave.mesh = cave_mesh
			cave.position.y = 0.04
			cave.scale = Vector3(1.1, 0.6, 1.0)
			var cave_mat := StandardMaterial3D.new()
			cave_mat.albedo_color = Color("58565e")
			cave.material_override = cave_mat
			root.add_child(cave)
		_:
			var gem := MeshInstance3D.new()
			var gem_mesh := BoxMesh.new()
			gem_mesh.size = Vector3(0.065, 0.08, 0.065)
			gem.mesh = gem_mesh
			gem.position.y = 0.04
			var gem_mat := StandardMaterial3D.new()
			gem_mat.albedo_color = Color("5d6aa9")
			gem.material_override = gem_mat
			root.add_child(gem)
	return root


func _rebuild_paths() -> void:
	for edge in _props.get("paths", []):
		if not edge is Array or edge.size() < 2:
			continue
		var from := str(edge[0])
		var to := str(edge[1])
		if not _node_points.has(from) or not _node_points.has(to):
			continue
		var start: Vector3 = _node_points[from]
		var finish: Vector3 = _node_points[to]
		var segment := finish - start
		var steps := maxi(2, int(segment.length() / 0.08))
		for i in steps + 1:
			var t := float(i) / float(steps)
			var dot := MeshInstance3D.new()
			var dot_mesh := SphereMesh.new()
			dot_mesh.radius = 0.013
			dot_mesh.height = 0.026
			dot.mesh = dot_mesh
			dot.position = start.lerp(finish, t) + Vector3(0, 0.01, 0)
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color("7f5d3b")
			dot.material_override = mat
			_path_root.add_child(dot)


func _hover_node(id: String, on: bool) -> void:
	var marker := _node_markers.get(id) as Node3D
	if marker == null:
		return
	if on:
		_hovered_node = id
		sfx.emit("map_hover")
	else:
		if _hovered_node == id:
			_hovered_node = ""
	var target_y := (_node_points[id] as Vector3).y + (0.06 if on else 0.0)
	create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(marker, "position:y", target_y, 0.16)


func _emit_pick(id: String) -> void:
	sfx.emit("map_pick")
	activated.emit({
		"action": _props.get("action"),
		"node": id,
	})


func _move_figurine(from_id: String, to_id: String) -> void:
	if not _node_points.has(to_id):
		return
	if from_id.is_empty() or not _node_points.has(from_id):
		_figurine.position = _node_points[to_id] + Vector3(0, 0.035, 0)
		return
	var route := _find_route(from_id, to_id)
	if route.is_empty():
		route = [to_id]
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var current := _figurine.position
	for node_id in route:
		var next := (_node_points[node_id] as Vector3) + Vector3(0, 0.035, 0)
		var apex := current.lerp(next, 0.5) + Vector3(0, 0.09, 0)
		tween.tween_property(_figurine, "position", apex, 0.12)
		tween.tween_property(_figurine, "position", next, 0.14)
		current = next
	sfx.emit("map_hop")


func _find_route(start_id: String, end_id: String) -> Array[String]:
	if start_id == end_id:
		return [end_id]
	var graph := {}
	for edge in _props.get("paths", []):
		if not edge is Array or edge.size() < 2:
			continue
		var a := str(edge[0])
		var b := str(edge[1])
		if not graph.has(a):
			graph[a] = []
		if not graph.has(b):
			graph[b] = []
		(graph[a] as Array).append(b)
		(graph[b] as Array).append(a)
	var queue: Array[String] = [start_id]
	var visited := {start_id: true}
	var parent := {}
	while not queue.is_empty():
		var current := queue.pop_front()
		for next in graph.get(current, []):
			var node := str(next)
			if visited.has(node):
				continue
			visited[node] = true
			parent[node] = current
			if node == end_id:
				var route: Array[String] = [end_id]
				var cursor := end_id
				while parent.has(cursor):
					cursor = str(parent[cursor])
					if cursor == start_id:
						break
					route.push_front(cursor)
				return route
			queue.append(node)
	return [end_id]


func _load_serif_font() -> Font:
	if ResourceLoader.exists(FONT_PATH):
		return load(FONT_PATH) as Font
	return ThemeDB.fallback_font

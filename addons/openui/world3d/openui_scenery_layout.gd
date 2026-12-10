@tool
extends RefCounted

## Lays Prop parts out on a host's `scenery` anchor: behind and beside the action, never on top
## of it. The model never writes coordinates; it only names the scenery (Prop("bridge")) and the
## host decides where the table has room.
##
## The anchor's -Z points away from the reader (the same convention as every other anchor). Its
## uniform scale is the scale props are drawn at (a miniature table registers it small), and an
## optional `openui_scenery_extent` meta (Vector2, part units like the props, half width and half
## depth around the anchor) bounds where props may stand; the default suits a table about 2.9 x
## 1.2 of scaled space. The rest is read from the scene:
##   - the action centre is the middle of the "hero" parts (enemies, then items and coins, then the
##     map, then anything else), so scenery gathers around whatever the moment is about;
##   - every other visible part (cards, dice, map, figures) is an obstacle, measured from its meshes;
##   - a bridge spans the back of the action; a river runs left to right behind it, or flows under
##     the bridge when there is one; tall pieces take the slots furthest back, small ones the flanks;
##   - a slot is kept while it stays free, so props do not hop around while a scene streams in.

const PROP_SCRIPT := preload("res://addons/openui/world3d/parts/prop.gd")
## How strongly each kind of piece avoids standing in front of the action (toward the reader),
## where it would hide parts from the camera.
const FRONT_COST := {"tall": 8.0, "mid": 4.0, "low": 1.2}
## Cost of standing in front of another part (between it and the reader), by kind of piece.
const OCCLUDE_COST := {"tall": 30.0, "mid": 15.0, "low": 2.0}
## Mild cost of standing right behind a part, where the part hides the piece and the two
## silhouettes merge; gaps and flanks read better.
const HIDDEN_COST := 1.5
const NOT_OBSTACLES := ["Area", "Counter", "Shelf", "Board", "Table", "Say", "CameraFocus", "PriceTag", "Prop"]
const HEROES := [["Enemy"], ["Item", "CoinPile"], ["MapTable"], ["ChoiceCard", "Note", "Dice"]]
const SLOT_META := "openui_scenery_slot"
const DEFAULT_EXTENT := Vector2(4.25, 1.75)


static func layout(anchor: Node3D, props: Array, others: Array) -> void:
	if anchor == null or props.is_empty(): return
	var basis := anchor.global_basis.orthonormalized()
	var origin := anchor.global_position
	var s := maxf(anchor.global_basis.get_scale().x, 0.01)
	var extent: Vector2 = anchor.get_meta("openui_scenery_extent", DEFAULT_EXTENT) * s
	var obstacles: Array[Rect2] = []
	var parts_rects: Array[Rect2] = []
	var by_type := {}
	for part in others:
		if not is_instance_valid(part): continue
		var type_name := str((part as Node3D).get_meta("openui_type", ""))
		if type_name in NOT_OBSTACLES: continue
		var rect: Variant = footprint(part as Node3D, basis, origin)
		if rect == null: continue
		obstacles.append((rect as Rect2).grow(0.06 * s))
		parts_rects.append(rect as Rect2)
		if not by_type.has(type_name): by_type[type_name] = []
		by_type[type_name].append(rect)
	var hero: Array = []
	for group in HEROES:
		for type_name in group: hero.append_array(by_type.get(type_name, []))
		if not hero.is_empty(): break
	var centre := Vector2.ZERO
	var back := 0.0
	var hero_box := Rect2()
	if not hero.is_empty():
		hero_box = hero[0]
		for rect in hero: hero_box = hero_box.merge(rect)
		centre = hero_box.get_center()
		back = hero_box.position.y
	centre = _clamp(centre, extent, Vector2.ZERO)
	back = maxf(back, -extent.y)
	var ordered := props.duplicate()
	ordered.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		var ra := _rank(a)
		var rb := _rank(b)
		return ra < rb if ra != rb else props.find(a) < props.find(b))
	var placed: Array[Dictionary] = []
	var bridge_at: Variant = null
	for part in ordered:
		var node := part as Node3D
		var shape: Dictionary = node.call("prop_shape") if node.has_method("prop_shape") else PROP_SCRIPT.shape_of("")
		var kind := str(shape.get("kind", "mid"))
		var r := float(shape.get("r", 0.4)) * s
		var at := Vector2.ZERO
		var yaw := _jitter(node)
		var stretch := 1.0
		if kind == "span":
			# a bridge stands at the back corner of the action on the roomier side, half behind it,
			# so the figures read as holding it and the camera still sees the arch
			var depth := float(shape.get("width", 0.8)) * s
			var half_length := float(shape.get("length", 2.6)) * s * 0.5
			var side := -1.0 if centre.x - (-extent.x) >= extent.x - centre.x else 1.0
			var edge := (hero_box.position.x if side < 0.0 else hero_box.end.x) if hero_box.has_area() else centre.x
			at = _clamp(Vector2(edge + side * half_length * 0.35, back - depth * 0.5 - 0.15 * s), extent, Vector2(half_length, depth * 0.5))
			yaw *= 0.3
			bridge_at = at
			obstacles.append(Rect2(at - Vector2(half_length, depth * 0.5), Vector2(half_length * 2.0, depth)))
		elif kind == "flat":
			var length := float(shape.get("length", 5.6)) * s
			var width := float(shape.get("width", 0.7)) * s
			if bridge_at is Vector2:
				# the stream runs under the bridge toward the reader, beside the action, and fades out
				var b: Vector2 = bridge_at
				var front := minf(b.y + 1.6 * s, extent.y)
				var far := maxf(front - length, -extent.y)
				stretch = (front - far) / length
				at = Vector2(b.x, (front + far) * 0.5)
				yaw = PI * 0.5
				obstacles.append(Rect2(Vector2(at.x - width * 0.5, far), Vector2(width, front - far)))
			else:
				stretch = minf(1.0, extent.x * 2.0 / length)
				at = Vector2(clampf(centre.x, -extent.x + length * stretch * 0.5, extent.x - length * stretch * 0.5), back - width * 0.5 - 0.15 * s)
				at.y = maxf(at.y, -extent.y + width * 0.5)
				yaw = 0.0
				obstacles.append(Rect2(Vector2(at.x - length * stretch * 0.5, at.y - width * 0.5), Vector2(length * stretch, width)))
		else:
			at = _pick_spot(node, kind, r, s, hero_box if hero_box.has_area() else Rect2(centre, Vector2.ZERO), extent, obstacles, parts_rects, placed)
			placed.append({"at": at, "r": r})
			# side pieces turn a little toward the middle, as a set dresser would place them
			yaw += clampf(-(at.x - centre.x) / maxf(4.0 * s, 0.01), -0.35, 0.35)
		node.set_meta(SLOT_META, at)
		# absolute, so laying out again never accumulates turns; a river is stretched along its
		# length (local x) to the room there is
		var turned := anchor.global_basis * Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(stretch, 1.0, 1.0))
		node.global_transform = Transform3D(turned, origin + basis * Vector3(at.x, 0.0, at.y))


## A part's footprint on the anchor plane (x, z) from its visible meshes, or null when it has none.
static func footprint(part: Node3D, basis: Basis, origin: Vector3) -> Variant:
	var inverse := basis.inverse()
	var rect := Rect2()
	var first := true
	for mesh_node in part.find_children("*", "MeshInstance3D", true, false):
		var mesh := mesh_node as MeshInstance3D
		if mesh.mesh == null or mesh.layers == 0 or not _shown_below(mesh, part): continue
		# shadowless pieces of a plain part are overlays and effects (billboard HP plates, dust)
		# whose bounds swing with the camera; a theme skin's pieces are the part itself
		if mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and not _in_skin(mesh, part): continue
		var box := mesh.global_transform * mesh.get_aabb()
		if box.size.length() > 12.0: continue
		for i in 8:
			var corner := inverse * (box.get_endpoint(i) - origin)
			var p := Vector2(corner.x, corner.z)
			if first:
				rect = Rect2(p, Vector2.ZERO)
				first = false
			else:
				rect = rect.expand(p)
	return null if first else rect


static func _in_skin(node: Node, part: Node) -> bool:
	var current := node.get_parent()
	while current != null and current != part:
		if current.is_in_group("paper_skin") or current.is_in_group("scifi_skin"): return true
		current = current.get_parent()
	return false


## Visible within the part, ignoring the part's own visibility (a streaming part is hidden until
## its statement completes, but it already holds its place).
static func _shown_below(node: Node, part: Node) -> bool:
	var current := node
	while current != null and current != part:
		if current is Node3D and not (current as Node3D).visible: return false
		current = current.get_parent()
	return true


static func _rank(node: Node3D) -> int:
	var shape: Dictionary = node.call("prop_shape") if node.has_method("prop_shape") else {}
	match str(shape.get("kind", "mid")):
		"span": return 0
		"flat": return 1
		"tall": return 2
		"mid": return 3
	return 4


static func _jitter(node: Node3D) -> float:
	var seed := absi(hash(str(node.get_meta("openui_key", node.name))))
	return deg_to_rad(float(seed % 25) - 12.0)


static func _clamp(p: Vector2, extent: Vector2, half: Vector2) -> Vector2:
	return Vector2(clampf(p.x, -extent.x + half.x, extent.x - half.x), clampf(p.y, -extent.y + half.y, extent.y - half.y))


static func _pick_spot(node: Node3D, kind: String, r: float, s: float, hero: Rect2, extent: Vector2, obstacles: Array[Rect2], parts_rects: Array[Rect2], placed: Array[Dictionary]) -> Vector2:
	var previous: Variant = node.get_meta(SLOT_META) if node.has_meta(SLOT_META) else null
	if previous is Vector2 and _overlap(previous, r, obstacles, placed) <= 0.0 and _occludes(previous, r, parts_rects) <= 0.0: return previous
	var front_cost: float = FRONT_COST.get(kind, 4.0)
	var occlude_cost: float = OCCLUDE_COST.get(kind, 15.0)
	var balance := 0.0
	for other in placed: balance += signf(float((other.at as Vector2).x) - hero.get_center().x)
	var step := maxf(0.15 * s, 0.02)  # ponytail: brute-force grid, ~2k probes per prop; fine for 1-4 props
	var best := hero.get_center()
	var best_cost := INF
	var x := -extent.x + r
	while x <= extent.x - r + 0.0001:
		var z := -extent.y + r
		while z <= extent.y - r + 0.0001:
			var p := Vector2(x, z)
			var cost := _overlap(p, r, obstacles, placed) * 40.0
			var nearest := Vector2(clampf(p.x, hero.position.x, hero.end.x), clampf(p.y, hero.position.y, hero.end.y))
			cost += p.distance_to(nearest) / s
			cost += maxf(0.0, p.y - hero.get_center().y) / s * front_cost
			cost += _occludes(p, r, parts_rects) * occlude_cost
			cost += _hidden_behind(p, r, parts_rects) * HIDDEN_COST
			# lean to whichever side has fewer props so far
			if balance != 0.0: cost += 0.6 * maxf(0.0, signf(p.x - hero.get_center().x) * signf(balance))
			if cost < best_cost:
				best_cost = cost
				best = p
			z += step
		x += step
	return best


## How many parts a piece at p would stand in front of (nearer the reader, overlapping in x),
## where the camera would see the piece instead of the part.
static func _occludes(p: Vector2, r: float, parts_rects: Array[Rect2]) -> float:
	var count := 0.0
	for rect in parts_rects:
		if p.y - r * 0.5 <= rect.end.y: continue
		if p.x + r * 0.8 < rect.position.x or p.x - r * 0.8 > rect.end.x: continue
		count += 1.0
	return count


static func _hidden_behind(p: Vector2, r: float, parts_rects: Array[Rect2]) -> float:
	var count := 0.0
	for rect in parts_rects:
		if p.y + r * 0.5 >= rect.position.y: continue
		if p.x + r * 0.5 < rect.position.x or p.x - r * 0.5 > rect.end.x: continue
		count += 1.0
	return count


## How deep a circle of radius r at p sinks into obstacles and already placed props (0 = free).
static func _overlap(p: Vector2, r: float, obstacles: Array[Rect2], placed: Array[Dictionary]) -> float:
	var cost := 0.0
	for rect in obstacles:
		var nearest := Vector2(clampf(p.x, rect.position.x, rect.end.x), clampf(p.y, rect.position.y, rect.end.y))
		var gap := p.distance_to(nearest)
		if gap < r: cost += r - gap
	for other in placed:
		var gap := p.distance_to(other.at) - (r + float(other.r)) * 0.85
		if gap < 0.0: cost -= gap
	return cost

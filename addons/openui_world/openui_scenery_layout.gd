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
##   - a piece stays where it first showed: once on the table it is pinned (PIN_META) and later
##     arrivals find room around it; only a moved or rescaled scenery anchor (a theme that lays
##     the table out anew) lays pinned pieces out again. So that later arrivals never need a
##     pinned piece's spot, the host passes the table zones the action will fill (`zones`: the
##     figure row and the dice tray of a fight, see OpenUIWorldView._scenery_zones) and scenery
##     keeps off them and out of their sight lines from the first piece on;
##   - wares and loot keep a clear margin (WARES_CLEAR), so scenery frames a shop counter
##     instead of crowding it;
##   - a host's own set dressing that stands on or over the table (a dice tower, a holo readout)
##     joins the group KEEPOUT_GROUP with an `openui_keepout` meta (Vector2: half width and half
##     depth in metres around the node); scenery keeps off that area and off the strip in front of
##     it (`openui_keepout_reach`, metres toward the reader), where a tall piece would hide it.
##     With `openui_keepout_open` set the area is only kept clear (screen chrome or a prompt sits
##     over it, nothing on the table there needs to stay in sight);
##   - a part whose look grows or folds into place (a pop-up cut-out lying flat at first) can
##     declare its finished footprint as an `openui_footprint` meta (AABB in the part's space).

const PROP_SCRIPT := preload("res://addons/openui_world/parts/prop.gd")
## How strongly each kind of piece avoids standing in front of the action (toward the reader),
## where it would hide parts from the camera.
const FRONT_COST := {"tall": 8.0, "mid": 4.0, "low": 1.2}
## Cost of standing in front of another part (between it and the reader), by kind of piece.
const OCCLUDE_COST := {"tall": 30.0, "mid": 15.0, "low": 2.0}
## Cost of standing right behind a part, where the part hides the piece and the two silhouettes
## merge; gaps and flanks read better. Mild for tall pieces (they show over a figure), strong for
## low ones (a barrel behind a ware is simply lost).
const HIDDEN_COST := {"tall": 1.5, "mid": 3.0, "low": 5.0}
const NOT_OBSTACLES := ["Area", "Counter", "Shelf", "Board", "Table", "Say", "CameraFocus", "PriceTag", "Prop"]
const HEROES := [["Enemy"], ["Item", "CoinPile"], ["MapTable"], ["ChoiceCard", "Note", "Dice"]]
## Where a piece was put: {at, transform, frame, obstacle, placed}; honoured once it shows.
const PIN_META := "openui_scenery_pin"
const DEFAULT_EXTENT := Vector2(4.25, 1.75)
const KEEPOUT_GROUP := "openui_scenery_keepout"
## Clear margin (prop units) kept round wares and loot.
const WARES_CLEAR := 0.4
## Cost of a piece standing in the same line of sight as one already placed where one hides the
## other (a signpost behind a tower). A much shorter piece in front of a tall one is fine: the
## tall one still shows over it.
const STACKED_COST := 6.0
## Wares keep this much more room behind them than at the sides (prop units): a piece right behind
## a counter reads as stacked on the wares and catches the buy prompt.
const WARES_BACK := 0.4
## Cost of a piece whose name, floating over it, would stand behind a figure (by the share of the
## name the figure covers). Only pieces lower than a figure: a tower's name shows over the heads.
const LABEL_HIDDEN_COST := 6.0
const FIGURE_HEIGHT := 1.1
## Rough width of one letter of a scenery name, and the widest a name is drawn (part units).
const LETTER_WIDTH := 0.13
const LABEL_MAX_WIDTH := 2.2


## The camera's position on the anchor plane while a layout runs (null without a camera): what
## hides what is judged along its lines of sight, not straight down the table.
static var _eye: Variant = null


## `zones` are table areas the action will fill, given before its parts arrive: each a Dictionary
## {"corners": [Vector3, ...] (world points spanning it), "hero": bool (part of the action the
## scenery gathers round), "figure": bool (figures stand there, hiding names behind them)}.
static func layout(anchor: Node3D, props: Array, others: Array, zones: Array = []) -> void:
	if anchor == null or props.is_empty(): return
	var basis := anchor.global_basis.orthonormalized()
	var origin := anchor.global_position
	var camera := anchor.get_viewport().get_camera_3d() if anchor.is_inside_tree() else null
	_eye = null
	if camera != null:
		var eye := basis.inverse() * (camera.global_position - origin)
		if eye.z > 0.0: _eye = Vector2(eye.x, eye.z)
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
	# the zones the action will fill count as standing parts from the first piece on, so nothing
	# placed now ever stands where a figure or the dice tray lands later
	var hero: Array = []
	var figures: Array = by_type.get("Enemy", []).duplicate()
	for zone in zones:
		var rect := _plane_rect((zone as Dictionary).get("corners", []), basis, origin)
		if not rect.has_area(): continue
		obstacles.append(rect.grow(0.06 * s))
		parts_rects.append(rect)
		if zone.get("hero", false): hero.append(rect)
		if zone.get("figure", false): figures.append(rect)
	for group in HEROES:
		var found: Array = []
		for type_name in group: found.append_array(by_type.get(type_name, []))
		hero.append_array(found)
		if not found.is_empty(): break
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
	# a shop counter or a loot spot keeps a clear margin round the wares
	if not hero.is_empty() and not by_type.has("Enemy") and (by_type.has("Item") or by_type.has("CoinPile")):
		obstacles.append(hero_box.grow(WARES_CLEAR * s).grow_side(SIDE_TOP, WARES_BACK * s))
	# the host's dressing is kept clear, and kept in sight (nothing tall in front) unless open
	for rect in keepouts(anchor, basis, origin): obstacles.append(rect)
	parts_rects.append_array(keepouts(anchor, basis, origin, true))
	# a piece already on the table stays exactly where it showed; the new ones find room round it
	var frame := anchor.global_transform
	var placed: Array[Dictionary] = []
	var bridge_at: Variant = null
	var fresh: Array = []
	for part in props:
		var node := part as Node3D
		var pin: Variant = node.get_meta(PIN_META) if node.has_meta(PIN_META) else null
		if node.visible and pin is Dictionary and (pin.frame as Transform3D).is_equal_approx(frame):
			node.global_transform = pin.transform
			if pin.obstacle is Rect2: obstacles.append(pin.obstacle)
			if pin.placed is Dictionary: placed.append(pin.placed)
			if pin.span: bridge_at = pin.at
		else: fresh.append(node)
	fresh.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		var ra := _rank(a)
		var rb := _rank(b)
		return ra < rb if ra != rb else props.find(a) < props.find(b))
	var has_river := false
	for part in fresh:
		if (part as Node3D).has_method("prop_shape") and str((part as Node3D).call("prop_shape").get("kind", "")) == "flat": has_river = true
	for part in fresh:
		var node := part as Node3D
		var shape: Dictionary = node.call("prop_shape") if node.has_method("prop_shape") else PROP_SCRIPT.shape_of("")
		var kind := str(shape.get("kind", "mid"))
		var r := float(shape.get("r", 0.4)) * s
		var at := Vector2.ZERO
		var yaw := _jitter(node)
		var stretch := 1.0
		var obstacle: Variant = null
		var entry: Variant = null
		if kind == "span":
			# a bridge stands at the back corner of the action on the roomier side, half behind it,
			# so the figures read as holding it and the camera still sees the arch
			var depth := float(shape.get("width", 0.8)) * s
			var half_length := float(shape.get("length", 2.6)) * s * 0.5
			var half := Vector2(half_length, depth * 0.5)
			var roomier := -1.0 if centre.x - (-extent.x) >= extent.x - centre.x else 1.0
			var best_overlap := INF
			# the other corner when a piece already standing holds the roomier one
			for side in [roomier, -roomier]:
				var edge := (hero_box.position.x if side < 0.0 else hero_box.end.x) if hero_box.has_area() else centre.x
				# mostly beside the action: a standing figure in front of the arch hides it
				var spot := _clamp(Vector2(edge + side * half_length * 0.7, back - depth * 0.5 - 0.15 * s), extent, half)
				var overlap := _rect_overlap(Rect2(spot - half, half * 2.0), obstacles, placed)
				if overlap < best_overlap - 0.0001:
					best_overlap = overlap
					at = spot
			# a river under it needs a way toward the reader: when that side is blocked (a dice
			# tray in front), the crossing stands behind the widest gap between the figures and
			# the stream runs out between them
			if has_river:
				var river_width := float(PROP_SCRIPT.shape_of("river").get("width", 0.7)) * s
				var run := _free_run(at, river_width, parts_rects, extent)
				if run < 1.5 * s:
					var gap: Variant = _widest_gap(hero)
					if gap is Vector2 and (gap as Vector2).y >= river_width * 1.6:
						var through := _clamp(Vector2((gap as Vector2).x, at.y), extent, half)
						if _free_run(through, river_width, parts_rects, extent) > run: at = through
			yaw *= 0.3
			bridge_at = at
			obstacle = Rect2(at - half, half * 2.0)
			# a tall piece standing in front of the arch, seen from the camera, hides it; the spot
			# it holds is judged along its length
			entry = {"at": at, "r": half_length, "h": float(shape.get("h", 0.75)), "span": true}
		elif kind == "flat":
			var length := float(shape.get("length", 5.6)) * s
			var width := float(shape.get("width", 0.7)) * s
			if bridge_at is Vector2:
				# the stream runs under the bridge toward the reader, beside the action, and fades out
				var b: Vector2 = bridge_at
				var front := minf(b.y + 1.6 * s, extent.y)
				# ...until it reaches a part standing in its way (a dice tray, a figure)
				for rect in parts_rects:
					if rect.position.y > b.y and absf(b.x - clampf(b.x, rect.position.x, rect.end.x)) < width * 0.5:
						front = minf(front, rect.position.y - 0.05 * s)
				front = maxf(front, b.y + 0.4 * s)
				var far := maxf(front - length, -extent.y)
				stretch = (front - far) / length
				at = Vector2(b.x, (front + far) * 0.5)
				yaw = PI * 0.5
				# and keeps its mouth clear, so no piece stands in the water where it meets the reader
				obstacle = Rect2(Vector2(at.x - width * 0.5, far), Vector2(width, front - far + 0.6 * s))
			else:
				stretch = minf(1.0, extent.x * 2.0 / length)
				at = Vector2(clampf(centre.x, -extent.x + length * stretch * 0.5, extent.x - length * stretch * 0.5), back - width * 0.5 - 0.15 * s)
				at.y = maxf(at.y, -extent.y + width * 0.5)
				yaw = 0.0
				obstacle = Rect2(Vector2(at.x - length * stretch * 0.5, at.y - width * 0.5), Vector2(length * stretch, width))
		else:
			var h := float(shape.get("h", 1.0))
			# a theme that stands each name at its piece's foot (part_styles.Prop.name_at_foot)
			# loses it behind whatever stands in front, however tall the piece
			var theme: Variant = node.get("world_theme")
			var at_foot: bool = theme != null and bool((theme as Object).call("style", "Prop", "name_at_foot", false))
			var label_half := 0.0
			if (h < FIGURE_HEIGHT or at_foot) and node.has_method("prop_label"):
				var letters := str(node.call("prop_label")).length()
				label_half = minf(letters * LETTER_WIDTH, maxf(LABEL_MAX_WIDTH, float(shape.get("r", 0.4)) * 4.0)) * 0.5 * s
			at = _pick_spot(kind, r, h, s, hero_box if hero_box.has_area() else Rect2(centre, Vector2.ZERO), extent, obstacles, parts_rects, placed, figures, label_half, at_foot)
			entry = {"at": at, "r": r, "h": h, "at_foot": at_foot}
			# side pieces turn a little toward the middle, as a set dresser would place them
			yaw += clampf(-(at.x - centre.x) / maxf(4.0 * s, 0.01), -0.35, 0.35)
		if obstacle is Rect2: obstacles.append(obstacle)
		if entry is Dictionary: placed.append(entry)
		# absolute, so laying out again never accumulates turns; a river is stretched along its
		# length (local x) to the room there is
		var turned := anchor.global_basis * Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(stretch, 1.0, 1.0))
		node.global_transform = Transform3D(turned, origin + basis * Vector3(at.x, 0.0, at.y))
		# a piece still streaming in (hidden) is laid out afresh each time; the spot it shows at is
		# the one it keeps
		node.set_meta(PIN_META, {"at": at, "transform": node.global_transform, "frame": frame, "obstacle": obstacle, "placed": entry, "span": kind == "span"})


## The rect on the anchor plane spanned by world points.
static func _plane_rect(corners: Array, basis: Basis, origin: Vector3) -> Rect2:
	var inverse := basis.inverse()
	var rect := Rect2()
	for i in corners.size():
		var p := inverse * ((corners[i] as Vector3) - origin)
		rect = Rect2(Vector2(p.x, p.z), Vector2.ZERO) if i == 0 else rect.expand(Vector2(p.x, p.z))
	return rect


## How much a rect sinks into obstacles and placed pieces (area, 0 = free).
static func _rect_overlap(rect: Rect2, obstacles: Array[Rect2], placed: Array[Dictionary]) -> float:
	var area := 0.0
	for other in obstacles: area += rect.intersection(other).get_area()
	for other in placed:
		if other.get("span", false): continue
		var reach := float(other.r)
		area += rect.intersection(Rect2(other.at - Vector2(reach, reach), Vector2(reach, reach) * 2.0)).get_area()
	return area


## A part's footprint on the anchor plane (x, z) from its visible meshes, or null when it has none.
static func footprint(part: Node3D, basis: Basis, origin: Vector3) -> Variant:
	var inverse := basis.inverse()
	var rect := Rect2()
	var first := true
	if part.has_meta("openui_footprint"):
		var declared: AABB = part.global_transform * (part.get_meta("openui_footprint") as AABB)
		for i in 8:
			var corner := inverse * (declared.get_endpoint(i) - origin)
			rect = Rect2(Vector2(corner.x, corner.z), Vector2.ZERO) if i == 0 else rect.expand(Vector2(corner.x, corner.z))
		return rect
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


static func _pick_spot(kind: String, r: float, h: float, s: float, hero: Rect2, extent: Vector2, obstacles: Array[Rect2], parts_rects: Array[Rect2], placed: Array[Dictionary], figures: Array = [], label_half := 0.0, at_foot := false) -> Vector2:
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
			cost += _hidden_behind(p, r, parts_rects) * float(HIDDEN_COST.get(kind, 3.0))
			cost += _stacked(p, r, h, placed, at_foot) * STACKED_COST
			cost += _label_hidden(p, label_half, figures) * LABEL_HIDDEN_COST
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
		# judged where the piece lines up with the part from the camera
		var x := _seen_at(p, rect.end.y)
		if x + r * 0.8 < rect.position.x or x - r * 0.8 > rect.end.x: continue
		count += 1.0
	return count


## Share of a name of half width `half` floating over a piece at p that figures standing nearer
## the reader cover (summed over the figures).
static func _label_hidden(p: Vector2, half: float, figures: Array) -> float:
	if half <= 0.0: return 0.0
	var share := 0.0
	for rect in figures:
		var figure := rect as Rect2
		if figure.get_center().y <= p.y: continue
		var x := _seen_at(p, figure.end.y)
		var covered := minf(x + half, figure.end.x) - maxf(x - half, figure.position.x)
		if covered > 0.0: share += covered / (half * 2.0)
	return share


static func _hidden_behind(p: Vector2, r: float, parts_rects: Array[Rect2]) -> float:
	var count := 0.0
	for rect in parts_rects:
		if p.y + r * 0.5 >= rect.position.y: continue
		var x := _seen_at(p, rect.end.y)
		if x + r * 0.5 < rect.position.x or x - r * 0.5 > rect.end.x: continue
		count += 1.0
	return count


## Where a point at p lines up, seen from the camera, with things standing at depth z (a piece
## behind a card off to the side of the camera hides behind it even when their x differ).
static func _seen_at(p: Vector2, z: float) -> float:
	if not _eye is Vector2: return p.x
	var eye: Vector2 = _eye
	if eye.y - p.y <= 0.01: return p.x
	return eye.x + (p.x - eye.x) * (eye.y - z) / (eye.y - p.y)


## How much a piece at p (height h) and pieces already placed hide one another (one straight in
## front of the other), 0 when it stands clear to the side or is much shorter and in front.
static func _stacked(p: Vector2, r: float, h: float, placed: Array[Dictionary], at_foot := false) -> float:
	var cost := 0.0
	for other in placed:
		var o: Vector2 = other.at
		var reach := (r + float(other.r)) * 0.9
		var dx := absf(_seen_at(p, o.y) - o.x) if p.y < o.y else absf(p.x - _seen_at(o, p.y))
		if dx >= reach: continue
		var other_h := float(other.get("h", 1.0))
		var hides := (h <= other_h * 1.3) if p.y < o.y else (h >= other_h * 0.7)
		# a name standing at the foot is lost behind any piece in front of it
		if at_foot and not other.get("span", false): hides = true
		cost += (1.0 - dx / reach) * (1.0 if hides else 0.15)
	return cost


## How far a stream starting at p can run toward the reader before it meets a part.
static func _free_run(p: Vector2, width: float, parts_rects: Array[Rect2], extent: Vector2) -> float:
	var run := extent.y - p.y
	for rect in parts_rects:
		if rect.position.y <= p.y: continue
		if absf(p.x - clampf(p.x, rect.position.x, rect.end.x)) >= width * 0.5: continue
		run = minf(run, rect.position.y - p.y)
	return run


## The widest gap between the action's parts (x centre, width), or null when they stand together.
static func _widest_gap(rects: Array) -> Variant:
	if rects.size() < 2: return null
	var sorted := rects.duplicate()
	sorted.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.position.x < b.position.x)
	var best: Variant = null
	var reach := (sorted[0] as Rect2).end.x
	for i in range(1, sorted.size()):
		var rect := sorted[i] as Rect2
		var width := rect.position.x - reach
		if width > 0.0 and (best == null or width > (best as Vector2).y): best = Vector2(reach + width * 0.5, width)
		reach = maxf(reach, rect.end.x)
	return best


## Areas the host's own dressing needs to stay seen, as rects on the anchor plane (see the header).
static func keepouts(anchor: Node3D, basis: Basis, origin: Vector3, kept_in_sight := false) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if not anchor.is_inside_tree(): return out
	var inverse := basis.inverse()
	for node in anchor.get_tree().get_nodes_in_group(KEEPOUT_GROUP):
		var marker := node as Node3D
		if marker == null or marker.is_queued_for_deletion() or not marker.is_visible_in_tree() or not marker.has_meta("openui_keepout"): continue
		if kept_in_sight and marker.get_meta("openui_keepout_open", false): continue
		var half: Vector2 = marker.get_meta("openui_keepout")
		var reach := float(marker.get_meta("openui_keepout_reach", 0.0))
		var at := inverse * (marker.global_position - origin)
		out.append(Rect2(Vector2(at.x - half.x, at.z - half.y), Vector2(half.x * 2.0, half.y * 2.0 + reach)))
	return out


## How deep a circle of radius r at p sinks into obstacles and already placed props (0 = free).
static func _overlap(p: Vector2, r: float, obstacles: Array[Rect2], placed: Array[Dictionary]) -> float:
	var cost := 0.0
	for rect in obstacles:
		var nearest := Vector2(clampf(p.x, rect.position.x, rect.end.x), clampf(p.y, rect.position.y, rect.end.y))
		var gap := p.distance_to(nearest)
		if gap < r: cost += r - gap
	for other in placed:
		# a span already keeps its own rect among the obstacles
		if other.get("span", false): continue
		var gap := p.distance_to(other.at) - (r + float(other.r)) * 0.85
		if gap < 0.0: cost -= gap
	return cost

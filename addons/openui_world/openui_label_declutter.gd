class_name OpenUILabelDeclutter
extends Node

## Keeps the names over the table readable. Scenery captions and nameplates are drawn in the
## world, so two pieces standing on one line of sight print their names over each other (a
## campfire in front of a bridge, two skeletons side by side). Every frame each registered label
## is measured on screen at its own resting place; labels are settled one by one (nameplates
## before scenery names, then nearest first), and a label that would overlap one already settled
## is nudged just far enough to clear it: up, or sideways when that is the shorter move and the
## label allows it. A figure standing nearer the reader counts too, so a scenery name behind a
## skeleton slides clear of it when a short move does it (a long one would part the name from its
## piece, so it stays). Nudges ease in and out, so nothing jumps, and a label goes back to rest as
## soon as it has room. The owner keeps setting the label's position as before; a changed position is
## taken as the new rest.
##
## A part (or a theme skin) joins a label with OpenUILabelDeclutter.register(node, axes, rank):
## axes "up", "side" or "both"; a lower rank keeps its place against a higher one.

const GROUP := "openui_screen_label"
const AXES_META := "openui_label_axes"
const RANK_META := "openui_label_rank"
const REST_META := "openui_label_rest"
const APPLIED_META := "openui_label_applied"
const LIFT_META := "openui_label_lift"
const TARGET_META := "openui_label_target"
## Gap kept between two labels, in pixels.
const MARGIN := 4.0
## Parts whose figures a label behind them slides clear of (a river lying on the table hides nothing).
const FIGURE_TYPES := ["Enemy", "Prop"]
## Overlap weights (per pixel of overlap) against moving a label (per pixel of travel): clearing
## a label beats clearing a figure, and both beat staying put.
const LABEL_WEIGHT := 4.0
const FIGURE_WEIGHT := 2.4
## Travel away from last frame's choice costs a little extra, so a label does not flip sides.
const STAY_WEIGHT := 0.3
## Furthest a label moves, in its own height (up) and width (sideways): beyond that it would
## no longer read as the name of its piece.
const MAX_UP := 2.6
const MAX_SIDE := 0.55
## A bridge's name may slide further along it: the piece is much wider than its name.
const SPAN_SIDE := 1.2
const EASE := 9.0

var view: Node3D


static func register(node: Node3D, axes := "up", rank := 1) -> void:
	node.add_to_group(GROUP)
	node.set_meta(AXES_META, axes)
	node.set_meta(RANK_META, rank)


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null or view == null or not is_instance_valid(view): return
	var entries: Array[Dictionary] = []
	for node in get_tree().get_nodes_in_group(GROUP):
		var label := node as Node3D
		if label == null or label.is_queued_for_deletion() or not view.is_ancestor_of(label): continue
		var rest := _rest(label)
		label.position = rest
		var rect := OpenUIStreamView.part_screen_rect(label, camera) if label.is_visible_in_tree() else Rect2()
		if rect.size.x <= 0.0 or rect.size.y <= 0.0 or camera.is_position_behind(label.global_position):
			label.set_meta(LIFT_META, Vector2.ZERO)
			label.set_meta(APPLIED_META, rest)
			continue
		var depth := -(camera.global_transform.affine_inverse() * label.global_position).z
		entries.append({"label": label, "rest": rest, "rect": rect, "depth": depth, "rank": int(label.get_meta(RANK_META, 1))})
	var figures := _figures(camera)
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.rank < b.rank if a.rank != b.rank else a.depth < b.depth)
	var settled: Array[Rect2] = []
	var screen := get_viewport().get_visible_rect()
	var k := 1.0 - exp(-EASE * delta)
	for entry in entries:
		var label := entry.label as Node3D
		var rect := entry.rect as Rect2
		# scenery names also keep clear of figures whose front stands nearer the reader; nameplates
		# stay with their own figure
		var bodies: Array[Rect2] = []
		if entry.rank > 0:
			for figure in figures:
				if figure.depth < entry.depth and not (figure.part as Node).is_ancestor_of(label): bodies.append(figure.rect)
		var before: Vector2 = label.get_meta(TARGET_META, Vector2.ZERO)
		var reach := SPAN_SIDE if _owner_kind(label) == "span" else MAX_SIDE
		var target := _clear_of(rect, settled, bodies, str(label.get_meta(AXES_META, "up")), before, screen, reach)
		label.set_meta(TARGET_META, target)
		settled.append(Rect2(rect.position + target, rect.size))
		var lift: Vector2 = (label.get_meta(LIFT_META, Vector2.ZERO) as Vector2).lerp(target, k)
		if lift.length() < 0.25: lift = Vector2.ZERO
		label.set_meta(LIFT_META, lift)
		_apply(label, entry.rest, lift, camera)


## Screen rects of the figures on the table (their meshes, without their labels, effects or
## shadowless overlays), with the depth of their nearest point from the camera.
func _figures(camera: Camera3D) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var nodes: Variant = view.get("_nodes")
	if not nodes is Dictionary: return out
	for key in nodes:
		if not is_instance_valid(nodes[key]): continue
		var part := nodes[key] as Node3D
		if part == null or not part.is_visible_in_tree() or not FIGURE_TYPES.has(str(part.get_meta("openui_type", ""))): continue
		if part.has_method("prop_shape") and str(part.call("prop_shape").get("kind", "")) == "flat": continue
		var have := false
		var depth := INF
		var to_camera := camera.global_transform.affine_inverse()
		var lo := Vector2.ZERO
		var hi := Vector2.ZERO
		for node in part.find_children("*", "MeshInstance3D", true, false):
			var mesh := node as MeshInstance3D
			if mesh.mesh == null or not mesh.is_visible_in_tree() or (mesh.layers & camera.cull_mask) == 0: continue
			if _in_label(mesh, part): continue
			if mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and not _in_skin(mesh, part): continue
			var box := mesh.get_aabb()
			if box.size == Vector3.ZERO or box.size.length() > 6.0: continue
			# printed ground and shadows lying flat on the table hide nothing
			var world_box := mesh.global_transform * box
			if world_box.size.y < 0.01: continue
			for i in 8:
				var corner := world_box.get_endpoint(i)
				if camera.is_position_behind(corner): continue
				depth = minf(depth, -(to_camera * corner).z)
				var p := camera.unproject_position(corner)
				lo = p if not have else Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
				hi = p if not have else Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
				have = true
		if not have: continue
		out.append({"part": part, "rect": Rect2(lo, hi - lo), "depth": depth})
	return out


## The layout kind of the scenery piece a label belongs to ("span" for a bridge), or "".
static func _owner_kind(label: Node) -> String:
	var node := label.get_parent()
	while node != null and not node.has_meta("openui_type"): node = node.get_parent()
	if node == null or not node.has_method("prop_shape"): return ""
	return str(node.call("prop_shape").get("kind", ""))


static func _in_label(node: Node, part: Node) -> bool:
	var current := node
	while current != null and current != part:
		if current.is_in_group(GROUP): return true
		current = current.get_parent()
	return false


static func _in_skin(node: Node, part: Node) -> bool:
	var current := node.get_parent()
	while current != null and current != part:
		if current.is_in_group("paper_skin") or current.is_in_group("scifi_skin"): return true
		current = current.get_parent()
	return false


## The nudge (screen pixels, y down) that leaves rect clearest of the settled labels and the
## figures for the least travel. Candidates line the label up with each obstacle's edges (and the
## travel limits), so a label that cannot get fully clear still gets as clear as it may. A label
## cut by the screen's edge counts as covered there, and one past the top may drop back into view.
static func _clear_of(rect: Rect2, labels: Array[Rect2], bodies: Array[Rect2], axes: String, before: Vector2, screen: Rect2, reach := MAX_SIDE) -> Vector2:
	var max_x := rect.size.x * reach if axes != "up" else 0.0
	var max_up := rect.size.y * MAX_UP if axes != "side" else 0.0
	var xs: Array[float] = [0.0, -max_x, max_x]
	var ys: Array[float] = [0.0, -max_up]
	var inside := screen.grow(-MARGIN)
	var drop := inside.position.y - rect.position.y
	if axes != "side" and drop > 0.0: ys.append(minf(drop, rect.size.y * MAX_UP))
	if max_x > 0.0:
		xs.append(clampf(inside.position.x - rect.position.x, -max_x, max_x))
		xs.append(clampf(inside.end.x - rect.end.x, -max_x, max_x))
	var obstacles: Array[Rect2] = labels.duplicate()
	obstacles.append_array(bodies)
	for other in obstacles:
		if not rect.grow(max_x + max_up).intersects(other): continue
		xs.append(other.position.x - MARGIN - rect.end.x)
		xs.append(other.end.x + MARGIN - rect.position.x)
		ys.append(other.position.y - MARGIN - rect.end.y)
	var best := Vector2.ZERO
	var best_cost := INF
	for x in xs:
		if absf(x) > max_x + 0.01: continue
		for y in ys:
			if absf(y) > rect.size.y * MAX_UP + 0.01 or (y < 0.0 and -y > max_up + 0.01) or (y > 0.0 and y > maxf(drop, 0.0) + 0.01): continue
			var shift := Vector2(x, y)
			var at := Rect2(rect.position + shift, rect.size)
			var cost := (absf(x) + absf(y) + shift.distance_to(before) * STAY_WEIGHT) * rect.size.y
			for other in labels: cost += at.intersection(other.grow(MARGIN)).get_area() * LABEL_WEIGHT
			for other in bodies: cost += at.intersection(other).get_area() * FIGURE_WEIGHT
			cost += (at.get_area() - at.intersection(inside).get_area()) * LABEL_WEIGHT
			if cost < best_cost:
				best_cost = cost
				best = shift
	return best


## Where the owner wants the label: its position, unless that is the nudged one set here.
static func _rest(label: Node3D) -> Vector3:
	if label.has_meta(APPLIED_META) and label.has_meta(REST_META) and label.position.is_equal_approx(label.get_meta(APPLIED_META)):
		return label.get_meta(REST_META)
	label.set_meta(REST_META, label.position)
	return label.position


static func _apply(label: Node3D, rest: Vector3, lift: Vector2, camera: Camera3D) -> void:
	var position := rest
	if lift != Vector2.ZERO:
		# pixels to world along the camera's right and up, measured at the label's depth
		var at := label.global_position
		var probe := maxf(0.01, camera.global_position.distance_to(at) * 0.02)
		var base := camera.unproject_position(at)
		var right_px := camera.unproject_position(at + camera.global_basis.x * probe).distance_to(base) / probe
		var up_px := camera.unproject_position(at + camera.global_basis.y * probe).distance_to(base) / probe
		var world := Vector3.ZERO
		if right_px > 0.001: world += camera.global_basis.x * (lift.x / right_px)
		if up_px > 0.001: world += camera.global_basis.y * (-lift.y / up_px)
		var parent := label.get_parent() as Node3D
		position = rest + (parent.global_basis.inverse() * world if parent != null else world)
	label.position = position
	label.set_meta(APPLIED_META, position)

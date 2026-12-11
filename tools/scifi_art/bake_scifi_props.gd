extends SceneTree

## Bakes the sci-fi theme's scenery (Prop parts) into single-surface hologram meshes:
##   props/prop_<key>.res - ArrayMesh in part units, standing on y = 0
##   props/land_<kind>.res - the map chart's landmark holograms, a few centimetres tall
## Every piece is a CC0 model read straight from asset-staging (Quaternius Ultimate Space Kit,
## Sci-Fi Essentials and Modular Sci-Fi MegaKit, KayKit Space Base Bits, Kenney Space Kit; see
## themes/scifi/assets/CREDITS.md), merged, centred and scaled to the key's size in parts/prop.gd.
## Only geometry is kept: the hologram shader draws it, so no texture ships for scenery. The river
## is drawn by the skin, not baked. glTF/glb load through GLTFDocument, OBJ through a small reader
## here; a rigged model is posed in its idle clip first. Run from the repo root:
##   $GODOT --headless --path . -s tools/scifi_art/bake_scifi_props.gd -- [staging=/path/to/asset-staging]

const PROP := preload("res://addons/openui/world3d/parts/prop.gd")
const OUT := "res://addons/openui/world3d/themes/scifi/props/"
const PP := "quaternius/poly-pizza-scifi/"
const ESS := "quaternius/sci-fi-essentials-kit/glTF/"
const MEGA := "quaternius/modular-sci-fi-megakit/Modular SciFi MegaKit[Standard]/glTF/"
const USK := "quaternius/ultimate-space-kit/glb/"
const KAY := "scifi/kaykit-space-base-bits/KayKit-Space-Base-Bits-1.0-main/addons/kaykit_space_base_bits/Assets/gltf/"
const KEN := "scifi/kenney-space-kit/Models/"

## key -> [model under asset-staging, yaw degrees, fit ("size" = height and footprint, "span" = length)]
const SOURCES := {
	"bridge": ["res://addons/openui/world3d/themes/dungeon/scenery/bridge.tscn", 0.0, "keep"],
	"tree": [PP + "Tree_Blob__QHYRrAnKzW.glb", 0.0, "size"],
	"pine": [PP + "Tree_Spiral__poFJzEWCk8.glb", 0.0, "size"],
	"rock": [PP + "Rock_Large__li0YBlBEMz.glb", 30.0, "size"],
	"tower": [PP + "Structure__ilWoURnbZW.glb", -30.0, "size"],
	"gate": [MEGA + "Platforms/Door_Frame_A.gltf", 0.0, "size"],
	"wall_ruin": [MEGA + "Walls/WallAstra_Straight_Broken.gltf", 90.0, "size"],
	"house": [PP + "House_Pod__w8v6HfZzpE.glb", -20.0, "size"],
	"tent": [PP + "Dome_Building__UyH95ZAeJ2.glb", 0.0, "size"],
	"campfire": [ESS + "Prop_Barrel2_Open.gltf", 0.0, "size"],
	"statue": [USK + "Astronaut_1.glb", 0.0, "size"],
	"well": [PP + "Water_Tank__xgsh3kWbAM.glb", 90.0, "size"],
	"crystal": [PP + "Crystal__pf5lzmgr2J.glb", 0.0, "size"],
	"portal": [KEN + "portal.obj", 0.0, "size"],
	"cart": [KAY + "spacetruck.gltf", -90.0, "size"],
	"barrel": [ESS + "Prop_Barrel1.gltf", 0.0, "size"],
	"crate": [PP + "Scifi_Pod__bPeXlVjwCH.glb", -15.0, "size"],
	"banner": [PP + "Banner__dQjx8fBjIl.glb", -20.0, "size"],
	"signpost": [MEGA + "Props/Prop_Computer.gltf", -20.0, "size"],
}

## Map landmark kind (scifi_models.gd landmark_kind) -> [model, yaw, fit, shape]; baked to
## props/land_<kind>.res at the chart's scale (the map projection reveals up to 0.36 m).
const LANDMARKS := {
	"tower": [PP + "Structure__ilWoURnbZW.glb", -30.0, "size", {"h": 0.34, "r": 0.075}],
	"flora": [PP + "Tree_Lava__tj2fePl8Eu.glb", 0.0, "size", {"h": 0.26, "r": 0.09}],
	"bunker": [PP + "Dome_Building__UyH95ZAeJ2.glb", 20.0, "size", {"h": 0.15, "r": 0.075}],
	"city": [PP + "Structure__oUkHO0kbQt.glb", -20.0, "size", {"h": 0.3, "r": 0.09}],
	"bridge": ["res://addons/openui/world3d/themes/dungeon/scenery/bridge.tscn", 0.0, "span", {"h": 0.14, "length": 0.3, "width": 0.08}],
	"ridge": [PP + "Rock_Large__R2UjZAX3By.glb", 0.0, "size", {"h": 0.26, "r": 0.09}],
	"beacon": [PP + "Roof_Radar__Fbdg52kqJ6.glb", 0.0, "size", {"h": 0.28, "r": 0.06}],
}

## Ground dressing of a dungeon piece that a projector replaces.
const SKIP := ["Base", "Yard", "Ash", "Threshold", "Step", "Water", "Rift"]

var staging := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("staging="): staging = arg.substr(8)
	if staging.is_empty():
		# the repo checkout sits next to asset-staging (or one folder deeper, in a worktree)
		var root := ProjectSettings.globalize_path("res://").trim_suffix("/")
		for up in ["/..", "/../.."]:
			if DirAccess.dir_exists_absolute(root + up + "/asset-staging"): staging = (root + up + "/asset-staging").simplify_path()
	_bake.call_deferred()


func _bake() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var failed := 0
	var jobs := []
	for key in PROP.KEYS:
		if PROP.shape_of(key).kind != "flat": jobs.append(["prop_" + key, SOURCES[key], PROP.shape_of(key)])
	for kind in LANDMARKS: jobs.append(["land_" + kind, LANDMARKS[kind], LANDMARKS[kind][3]])
	for job in jobs:
		var key := str(job[0])
		var spec: Array = job[1]
		var source := str(spec[0])
		var root := _load(source if source.begins_with("res://") else staging.path_join(source))
		if root == null:
			failed += 1
			push_error("prop %s: cannot read %s" % [key, spec[0]])
			continue
		get_root().add_child(root)
		_pose(root)
		await process_frame
		await process_frame
		root.rotation.y = deg_to_rad(float(spec[1]))
		var mesh := _merge(root, str(spec[2]), job[2])
		root.free()
		if mesh == null or ResourceSaver.save(mesh, OUT + key + ".res") != OK:
			failed += 1
			push_error("%s failed" % key)
		else:
			print("%-15s %s  %d verts" % [key, mesh.get_aabb().size, mesh.surface_get_array_len(0)])
	print("baked sci-fi scenery, failures: %d" % failed)
	quit(1 if failed > 0 else 0)


func _load(path: String) -> Node3D:
	if path.ends_with(".obj"): return _load_obj(path)
	if path.begins_with("res://"):
		# a dungeon miniature: its earth base and water go, the projector stands in for them
		var scene := (load(path) as PackedScene).instantiate() as Node3D
		for node in scene.find_children("*", "", true, false):
			if SKIP.has(str(node.name)) or str(node.name).begins_with("Pebble") or str(node.name).begins_with("BankStone"):
				(node as Node3D).visible = false
		return scene
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	state.handle_binary_image = GLTFState.HANDLE_BINARY_DISCARD_TEXTURES
	if doc.append_from_file(path, state) != OK: return null
	return doc.generate_scene(state) as Node3D


## A rigged model stands in its idle clip, not its bind pose.
func _pose(root: Node3D) -> void:
	var player := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player == null: return
	for clip in player.get_animation_list():
		if str(clip).to_lower().ends_with("idle"):
			player.play(clip)
			player.seek(0.4, true)
			return


## Positions and normals of an OBJ (Kenney exports: v / vn / f with v//vn or v/vt/vn).
func _load_obj(path: String) -> Node3D:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty(): return null
	var positions: Array[Vector3] = []
	var normals: Array[Vector3] = []
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for line in text.split("\n"):
		var parts := line.strip_edges().split(" ", false)
		if parts.is_empty(): continue
		match parts[0]:
			"v": positions.append(Vector3(float(parts[1]), float(parts[2]), float(parts[3])))
			"vn": normals.append(Vector3(float(parts[1]), float(parts[2]), float(parts[3])))
			"f":
				var corners := []
				for i in range(1, parts.size()):
					var idx := parts[i].split("/")
					corners.append([int(idx[0]) - 1, int(idx[2]) - 1 if idx.size() > 2 and not idx[2].is_empty() else -1])
				for i in range(1, corners.size() - 1):
					for c in [corners[0], corners[i], corners[i + 1]]:
						if c[1] >= 0: st.set_normal(normals[c[1]])
						st.add_vertex(positions[c[0]])
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	var root := Node3D.new()
	root.add_child(node)
	return root


func _merge(root: Node3D, fit: String, shape: Dictionary) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any := false
	var to_root := root.global_transform.affine_inverse() * Transform3D(Basis(Vector3.UP, root.rotation.y), Vector3.ZERO)
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree(): continue
		var skeleton := mi.get_node_or_null(mi.skeleton) as Skeleton3D if mi.skin != null else null
		var poses: Array[Transform3D] = []
		if skeleton != null:
			for b in mi.skin.get_bind_count():
				var bone := mi.skin.get_bind_bone(b)
				if bone < 0: bone = skeleton.find_bone(mi.skin.get_bind_name(b))
				poses.append(skeleton.global_transform * skeleton.get_bone_global_pose(bone) * mi.skin.get_bind_pose(b))
		var xf := to_root * mi.global_transform
		for surface in mi.mesh.get_surface_count():
			if mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES: continue
			var arrays := mi.mesh.surface_get_arrays(surface)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES] if arrays[Mesh.ARRAY_BONES] != null else PackedInt32Array()
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS] if arrays[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
			var per := bones.size() / maxi(verts.size(), 1)
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var order := indices if not indices.is_empty() else PackedInt32Array(range(verts.size()))
			for i in order:
				var p := verts[i]
				var n := normals[i] if not normals.is_empty() else Vector3.UP
				if skeleton != null and per > 0:
					var sp := Vector3.ZERO
					var sn := Vector3.ZERO
					for k in per:
						var w := weights[i * per + k]
						if w <= 0.0: continue
						var t := poses[bones[i * per + k]]
						sp += (t * p) * w
						sn += (t.basis * n) * w
					p = to_root * sp
					n = (to_root.basis * sn).normalized()
				else:
					p = xf * p
					n = (xf.basis * n).normalized()
				st.set_normal(n)
				st.add_vertex(p)
			any = true
	if not any: return null
	var mesh := st.commit()
	var box := mesh.get_aabb()
	var height := float(shape.get("h", 1.0))
	var radius := float(shape.get("r", 0.4))
	var shift := Vector3(-box.get_center().x, -box.position.y, -box.get_center().z)
	var s: Vector3
	if fit == "keep":
		s = Vector3.ONE
		shift = Vector3.ZERO
	elif fit == "span":
		# a walkway as long as the span, its rails no taller than the piece
		var along := float(shape.get("length", 2.6)) * 0.92 / maxf(box.size.x, 0.001)
		s = Vector3(along, minf(along, height / maxf(box.size.y, 0.001)), minf(along, float(shape.get("width", 0.8)) / maxf(box.size.z, 0.001)))
	else:
		# as tall as the piece may be, and no wider than its footprint
		s = Vector3.ONE * minf(height / maxf(box.size.y, 0.001), radius * 2.3 / maxf(maxf(box.size.x, box.size.z), 0.001))
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in verts.size(): verts[i] = (verts[i] + shift) * s
	for i in normals.size(): normals[i] = (normals[i] / s).normalized()
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = null
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out

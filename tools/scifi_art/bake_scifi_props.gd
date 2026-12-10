extends SceneTree

## Bakes the sci-fi theme's scenery (Prop parts) into single-surface hologram meshes:
##   props/prop_<key>.res - ArrayMesh in part units, standing on y = 0
## Most pieces reuse the dungeon scenery geometry (its earth bases dropped: the projector
## stands in for them); a few take a space-base model instead (CC0 KayKit Space Base Bits, in
## themes/scifi/scenery_models/ with its license). The river is drawn by the skin, not baked.
## Run from the repo root:  $GODOT --headless --path . -s tools/scifi_art/bake_scifi_props.gd

const PROP := preload("res://addons/openui/world3d/parts/prop.gd")
const OUT := "res://addons/openui/world3d/themes/scifi/props/"
const DUNGEON := "res://addons/openui/world3d/themes/dungeon/scenery/%s.tscn"
const SPACE := "res://addons/openui/world3d/themes/scifi/scenery_models/%s.gltf"
## Space-base stand-ins: key -> [model, yaw degrees]
const SPACE_MODELS := {
	"house": ["basemodule_E", 0.0],
	"tower": ["structure_tall", 0.0],
	"rock": ["rocks_B", 20.0],
	"crate": ["cargo_A_stacked", -15.0],
	"barrel": ["cargo_B_packed", 0.0],
	"cart": ["spacetruck", -90.0],
}
## Ground dressing of the dungeon pieces that a projector replaces.
const SKIP := ["Base", "Yard", "Ash", "Threshold", "Step", "Water", "Rift"]


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var failed := 0
	for key in PROP.KEYS:
		if PROP.shape_of(key).kind == "flat": continue
		var root: Node3D
		var fit := false
		if SPACE_MODELS.has(key):
			root = (load(SPACE % SPACE_MODELS[key][0]) as PackedScene).instantiate() as Node3D
			root.rotation.y = deg_to_rad(float(SPACE_MODELS[key][1]))
			fit = true
		else:
			root = (load(DUNGEON % key) as PackedScene).instantiate() as Node3D
		var mesh := _merge(root, fit, float(PROP.shape_of(key).h), float(PROP.shape_of(key).r))
		root.free()
		if mesh == null or ResourceSaver.save(mesh, OUT + "prop_%s.res" % key) != OK:
			failed += 1
			push_error("prop %s failed" % key)
		else:
			print("prop %-10s %s" % [key, mesh.get_aabb().size])
	print("baked sci-fi scenery, failures: %d" % failed)
	quit(1 if failed > 0 else 0)


func _merge(root: Node3D, fit: bool, height: float, radius: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any := false
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or _skipped(mi, root): continue
		var xf := _to_root(mi, root)
		for surface in mi.mesh.get_surface_count():
			if mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES: continue
			var arrays := mi.mesh.surface_get_arrays(surface)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var order := indices if not indices.is_empty() else PackedInt32Array(range(verts.size()))
			for i in order:
				st.set_normal((xf.basis * normals[i]).normalized() if not normals.is_empty() else Vector3.UP)
				st.add_vertex(xf * verts[i])
			any = true
	if not any: return null
	var mesh := st.commit()
	if fit:
		var box := mesh.get_aabb()
		# as tall as the piece may be, and no wider than its footprint
		var s := minf(height / maxf(box.size.y, 0.001), radius * 2.3 / maxf(maxf(box.size.x, box.size.z), 0.001))
		var shift := Vector3(-box.get_center().x, -box.position.y, -box.get_center().z)
		var arrays := mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in verts.size(): verts[i] = (verts[i] + shift) * s
		arrays[Mesh.ARRAY_VERTEX] = verts
		mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _skipped(node: Node, root: Node) -> bool:
	var current := node
	while current != null and current != root:
		if SKIP.has(str(current.name)) or str(current.name).begins_with("Pebble") or str(current.name).begins_with("BankStone"): return true
		current = current.get_parent()
	return false


func _to_root(node: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != root:
		if current is Node3D: xf = (current as Node3D).transform * xf
		current = current.get_parent()
	return root.transform * xf

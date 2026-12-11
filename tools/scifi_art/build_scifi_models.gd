extends SceneTree

## Builds the sci-fi theme's model scenes from the CC0 models in themes/scifi/models/ (copied
## there by tools/scifi_art/import_scifi_models.py):
##   props/enemy_<key>.tscn - an animated creature, projected by the skin as a hologram
##   props/item_<key>.tscn  - a textured ware, shown solid on its projector pad
## Each scene is a plain Node3D wrapping one model instance, scaled to the theme's part units,
## turned to face the reader and standing on y = 0 (a drone hovers). Enemy scenes carry the
## idle clip to loop in their "idle" meta. theme.tres lists them in part_visuals, so a
## contributor can swap one file. Run from the repo root (after an import pass):
##   $GODOT --headless --path . -s tools/scifi_art/build_scifi_models.gd

const SRC := "res://addons/openui/world3d/themes/scifi/models/"
const OUT := "res://addons/openui/world3d/themes/scifi/props/"

## key -> [model, height (m, part units), max footprint width, yaw degrees, lift, idle clip,
## projection colour: each kind its own shade of the hostile amber]
const ENEMIES := {
	"skeleton_warrior": ["Mech_3.glb", 0.95, 0.95, 0.0, 0.0, "RobotArmature|Idle", Color(1.0, 0.5, 0.16)],
	"skeleton_minion": ["Enemy_EyeDrone.gltf", 0.42, 0.5, 0.0, 0.26, "Idle", Color(1.0, 0.76, 0.3)],
	"skeleton_rogue": ["Enemy_QuadShell.gltf", 0.62, 0.95, 0.0, 0.0, "Idle", Color(1.0, 0.62, 0.18)],
	"skeleton_mage": ["Alien_Scolitex.gltf", 0.95, 1.0, 0.0, 0.0, "Alien_Idle", Color(1.0, 0.44, 0.3)],
}

## key -> [model, longest side (m), rotation degrees (x, y, z), glow {material name or "*": Color},
## finish {"roughness", "metallic"} for every surface (optional)]
const ITEMS := {
	"sword": ["laserSabel.obj", 0.6, Vector3(0, 0, 0), {"alienPlant": Color(0.35, 0.95, 1.0)}],
	"axe": ["Gun_Rifle.gltf", 0.62, Vector3(0, 0, 0), {}],
	"bow": ["Gun_Sniper.gltf", 0.72, Vector3(0, 0, 0), {}],
	"staff": ["Gun_Revolver.gltf", 0.46, Vector3(0, 0, 0), {}],
	"shield": ["Prop_Mine.gltf", 0.4, Vector3(0, 30, 0), {}],
	"potion": ["Prop_HealthPack_Tube.gltf", 0.34, Vector3.ZERO, {}],
	"helmet": ["Enemy_EyeDrone.gltf", 0.32, Vector3(0, 0, 0), {}, {"roughness": 0.55, "metallic": 0.35}],
	"chest": ["Prop_Chest.gltf", 0.46, Vector3(0, 0, 0), {}],
	"coin_purse": ["Prop_Ammo_Small.gltf", 0.32, Vector3(0, 20, 0), {}],
	"lantern": ["PickupJar.glb", 0.32, Vector3.ZERO, {"Atlas": Color(1.0, 0.62, 0.25)}],
	"scroll": ["Prop_AccessPoint.gltf", 0.6, Vector3(0, 0, 0), {}],
	"relic": ["Crystal.glb", 0.28, Vector3.ZERO, {"*": Color(0.72, 0.5, 1.0)}],
	"crate": ["Prop_Crate.gltf", 0.36, Vector3(0, 15, 0), {}],
}


func _initialize() -> void:
	_build.call_deferred()


func _build() -> void:
	var failed := 0
	for key in ENEMIES:
		var spec: Array = ENEMIES[key]
		if not _save_enemy(key, spec): failed += 1
	for key in ITEMS:
		if not _save_item(key, ITEMS[key]): failed += 1
	print("built sci-fi models, failures: %d" % failed)
	quit(1 if failed > 0 else 0)


func _save_enemy(key: String, spec: Array) -> bool:
	var root := Node3D.new()
	root.name = "Enemy_" + key
	var source := (load(SRC + str(spec[0])) as PackedScene).instantiate() as Node3D
	source.name = "Model"
	root.add_child(source)
	source.owner = root
	get_root().add_child(root)
	var idle := str(spec[5])
	var player := source.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player == null or not player.has_animation(idle):
		push_error("%s: no %s clip" % [key, idle])
		root.free()
		return false
	player.play(idle)
	player.seek(0.0, true)
	source.rotation.y = deg_to_rad(float(spec[3]))
	_fit(root, source, float(spec[1]), float(spec[2]), float(spec[4]))
	root.set_meta("idle", idle)
	root.set_meta("projection", spec[6])
	root.set_meta("height", _posed_aabb(source, root).end.y)
	root.set_meta("source", str(spec[0]))
	player.stop()
	get_root().remove_child(root)
	return _pack(root, OUT + "enemy_%s.tscn" % key)


func _save_item(key: String, spec: Array) -> bool:
	var root := Node3D.new()
	root.name = "Item_" + key
	var path := SRC + str(spec[0])
	var source: Node3D
	var res := load(path)
	if res is PackedScene:
		source = (res as PackedScene).instantiate() as Node3D
	else:
		source = MeshInstance3D.new()
		(source as MeshInstance3D).mesh = res as Mesh
	source.name = "Model"
	root.add_child(source)
	source.owner = root
	get_root().add_child(root)
	source.rotation_degrees = spec[2]
	var finish: Dictionary = spec[4] if spec.size() > 4 else {}
	if (not (spec[3] as Dictionary).is_empty() or not finish.is_empty()) and source.scene_file_path != "":
		root.set_editable_instance(source, true)
	_glow(source, spec[3], finish)
	_fit(root, source, float(spec[1]), float(spec[1]), 0.0, true)
	root.set_meta("source", str(spec[0]))
	get_root().remove_child(root)
	return _pack(root, OUT + "item_%s.tscn" % key)


## Self-lit parts (a saber blade, a lamp's band): the named surface material gets an emission.
func _glow(source: Node3D, glow: Dictionary, finish: Dictionary) -> void:
	if glow.is_empty() and finish.is_empty(): return
	for node in source.find_children("*", "MeshInstance3D", true, false) + ([source] if source is MeshInstance3D else []):
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s) as StandardMaterial3D
			if mat == null: continue
			var lit := mat.duplicate() as StandardMaterial3D
			if finish.has("roughness"):
				lit.roughness = float(finish.roughness)
				lit.roughness_texture = null
			if finish.has("metallic"):
				lit.metallic = float(finish.metallic)
				lit.metallic_texture = null
			mi.set_surface_override_material(s, lit)
			var key := mat.resource_name if glow.has(mat.resource_name) else ("*" if glow.has("*") else "")
			if key.is_empty(): continue
			var c: Color = glow[key]
			lit.emission_enabled = true
			if lit.albedo_texture != null:
				lit.emission_texture = lit.albedo_texture
				lit.emission = c
				lit.emission_energy_multiplier = 1.2 if key != "*" else 0.3
			else:
				lit.albedo_color = c
				lit.emission = c
				lit.emission_energy_multiplier = 2.6 if key != "*" else 0.25
			mi.set_surface_override_material(s, lit)


## Scale the model so it is `height` tall (and no wider than `width`), centred over the origin,
## its lowest point at `lift`. Items fit their longest side instead.
func _fit(root: Node3D, source: Node3D, height: float, width: float, lift: float, longest := false) -> void:
	var box := _posed_aabb(source, root)
	var s: float
	if longest: s = height / maxf(maxf(box.size.x, box.size.y), maxf(box.size.z, 0.001))
	else: s = minf(height / maxf(box.size.y, 0.001), width / maxf(maxf(box.size.x, box.size.z), 0.001))
	source.scale *= s
	box = _posed_aabb(source, root)
	source.position += Vector3(-box.get_center().x, lift - box.position.y, -box.get_center().z)
	print("%-16s %s" % [root.name, _posed_aabb(source, root).size])


## Bounds of the model as posed (CPU skinning of the current skeleton pose), in root space.
func _posed_aabb(source: Node3D, root: Node3D) -> AABB:
	var box: Variant = null
	for node in source.find_children("*", "MeshInstance3D", true, false) + ([source] if source is MeshInstance3D else []):
		var mi := node as MeshInstance3D
		if mi.mesh == null: continue
		var skeleton := mi.get_node_or_null(mi.skeleton) as Skeleton3D
		var to_root := root.global_transform.affine_inverse()
		var points := PackedVector3Array()
		if mi.skin != null and skeleton != null:
			var poses: Array[Transform3D] = []
			for b in mi.skin.get_bind_count():
				var bone := mi.skin.get_bind_bone(b)
				if bone < 0: bone = skeleton.find_bone(mi.skin.get_bind_name(b))
				poses.append(skeleton.global_transform * skeleton.get_bone_global_pose(bone) * mi.skin.get_bind_pose(b))
			for surface in mi.mesh.get_surface_count():
				var arrays := mi.mesh.surface_get_arrays(surface)
				var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
				var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
				var per := bones.size() / maxi(verts.size(), 1)
				for v in range(0, verts.size(), 3):
					var p := Vector3.ZERO
					for k in per:
						var w := weights[v * per + k]
						if w > 0.0: p += (poses[bones[v * per + k]] * verts[v]) * w
					points.append(to_root * p)
		else:
			var xf := to_root * mi.global_transform
			for surface in mi.mesh.get_surface_count():
				var verts: PackedVector3Array = mi.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
				for v in verts: points.append(xf * v)
		for p in points:
			if box == null: box = AABB(p, Vector3.ZERO)
			else: box = (box as AABB).expand(p)
	return box if box != null else AABB()


func _pack(root: Node3D, path: String) -> bool:
	var packed := PackedScene.new()
	var ok := packed.pack(root) == OK and ResourceSaver.save(packed, path) == OK
	if not ok: push_error("could not save " + path)
	root.free()
	return ok

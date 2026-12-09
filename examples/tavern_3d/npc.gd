class_name TavernNPC
extends Node3D

## A stylized NPC built only from primitives: hooded robe, tunic, belt, apron or shawl, hands, shaded face.
## Idle: breathing, sway, and a head that turns toward the player when close.

var npc_name := ""
var title := ""
var surface: TavernSurface
var _rig := Node3D.new()
var _torso := Node3D.new()
var _head := Node3D.new()
var _arms: Array[Node3D] = []
var _time := randf() * 6.0
var _head_yaw := 0.0


static func make(display_name: String, role: String, kind: String) -> TavernNPC:
	var npc := TavernNPC.new()
	npc.npc_name = display_name
	npc.title = role
	npc.name = display_name
	npc._build(kind)
	return npc


func _build(kind: String) -> void:
	var mara := kind == "mara"
	var skin := Color("e2b08c") if mara else Color("c58b66")
	var cloth := Color("5e2234") if mara else Color("2f3d4c")
	var trim := Color("b8955a")
	var leather := Color("4a3220")
	var bulk := 1.0 if mara else 1.28
	add_child(_rig)
	# Robe: a long tapered skirt, then a tunic over the chest.
	_part(_rig, CylinderMesh.new(), Vector3(0, 0.46, 0), cloth.darkened(0.15), Vector3(1, 1, 0.9), {"top_radius": 0.2 * bulk, "bottom_radius": 0.37 * bulk, "height": 0.92, "radial_segments": 20})
	_part(_rig, CylinderMesh.new(), Vector3(0, 0.02, 0), trim.darkened(0.2), Vector3(1, 1, 0.9), {"top_radius": 0.375 * bulk, "bottom_radius": 0.375 * bulk, "height": 0.05, "radial_segments": 20})
	_rig.add_child(_torso)
	_torso.position = Vector3(0, 0.9, 0)
	_part(_torso, CylinderMesh.new(), Vector3(0, 0.22, 0), cloth, Vector3(1, 1, 0.82), {"top_radius": 0.2 * bulk, "bottom_radius": 0.22 * bulk, "height": 0.5, "radial_segments": 20})
	_part(_torso, SphereMesh.new(), Vector3(0, 0.46, 0), cloth, Vector3(1.0, 0.45, 0.72), {"radius": 0.25 * bulk, "height": 0.5})
	# Belt with buckle.
	_part(_rig, CylinderMesh.new(), Vector3(0, 0.93, 0), leather, Vector3(1, 1, 0.82), {"top_radius": 0.222 * bulk, "bottom_radius": 0.222 * bulk, "height": 0.07, "radial_segments": 20})
	_part(_rig, BoxMesh.new(), Vector3(0, 0.93, -0.2 * bulk), trim, Vector3.ONE, {"size": Vector3(0.07, 0.07, 0.03)})
	if mara:
		# Shawl over the shoulders with a point down the chest, and a hanging braid.
		_part(_torso, CylinderMesh.new(), Vector3(0, 0.44, -0.01), Color("8c7650"), Vector3(1, 1, 0.82), {"top_radius": 0.17, "bottom_radius": 0.3, "height": 0.17, "radial_segments": 20})
		var point := _part(_torso, PrismMesh.new(), Vector3(0, 0.22, -0.18), Color("8c7650"), Vector3.ONE, {"size": Vector3(0.3, 0.3, 0.03)})
		point.rotation.x = -0.12
		point.rotation.z = PI
		_part(_torso, CylinderMesh.new(), Vector3(0, 0.355, -0.185), trim, Vector3(1, 1, 0.3), {"top_radius": 0.3, "bottom_radius": 0.3, "height": 0.012, "radial_segments": 20})
	else:
		# Leather smith's apron with a chest bib and straps.
		_part(_rig, BoxMesh.new(), Vector3(0, 0.5, -0.255 * bulk), leather, Vector3.ONE, {"size": Vector3(0.46 * bulk, 0.8, 0.04)})
		_part(_torso, BoxMesh.new(), Vector3(0, 0.3, -0.225 * bulk), leather, Vector3.ONE, {"size": Vector3(0.32 * bulk, 0.42, 0.04)})
		for side in [-1.0, 1.0]:
			var strap := _part(_torso, BoxMesh.new(), Vector3(0.12 * side, 0.46, -0.04), leather.lightened(0.08), Vector3.ONE, {"size": Vector3(0.05, 0.05, 0.46)})
			strap.rotation.x = 0.0
		_part(_rig, BoxMesh.new(), Vector3(0.0, 0.62, -0.285 * bulk), leather.lightened(0.12), Vector3.ONE, {"size": Vector3(0.2, 0.14, 0.03)})
	# Arms: sleeves with cuffs and simple hands.
	for side in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(0.27 * bulk * side, 1.28, -0.01)
		arm.rotation.z = -0.16 * side
		arm.rotation.x = -0.18
		_rig.add_child(arm)
		_part(arm, CylinderMesh.new(), Vector3(0, -0.28, 0), cloth.darkened(0.05), Vector3.ONE, {"top_radius": 0.075 * bulk, "bottom_radius": 0.095 * bulk, "height": 0.58})
		_part(arm, CylinderMesh.new(), Vector3(0, -0.57, 0), trim.darkened(0.25), Vector3.ONE, {"top_radius": 0.1 * bulk, "bottom_radius": 0.1 * bulk, "height": 0.05})
		_part(arm, SphereMesh.new(), Vector3(0, -0.65, 0), skin, Vector3(1, 1.1, 0.85), {"radius": 0.062 * bulk, "height": 0.124 * bulk})
		_arms.append(arm)
	# Head with hood, shaded face and brow shadow.
	_rig.add_child(_head)
	_head.position = Vector3(0, 1.62, 0)
	_part(_head, SphereMesh.new(), Vector3(0, -0.02, -0.07), skin, Vector3(1, 1.05, 1), {"radius": 0.14, "height": 0.28})
	_part(_head, SphereMesh.new(), Vector3(0, -0.03, -0.205), skin.darkened(0.1), Vector3.ONE, {"radius": 0.028, "height": 0.056})
	for side in [-1.0, 1.0]:
		_part(_head, SphereMesh.new(), Vector3(0.055 * side, 0.01, -0.195), Color("120c08"), Vector3(1, 0.7, 0.4), {"radius": 0.02, "height": 0.04})
	var hood := cloth.darkened(0.05)
	_part(_head, SphereMesh.new(), Vector3(0, 0.05, 0.045), hood, Vector3(1, 1.05, 1.0), {"radius": 0.215, "height": 0.43})
	var peak := _part(_head, CylinderMesh.new(), Vector3(0, 0.21, 0.13), hood, Vector3.ONE, {"top_radius": 0.0, "bottom_radius": 0.12, "height": 0.2})
	peak.rotation.x = -0.9
	# Hood rim framing the face and a dark band for the brow shadow.
	var rim := _part(_head, TorusMesh.new(), Vector3(0, 0.03, -0.155), hood.lightened(0.05), Vector3(1, 1.08, 1), {"inner_radius": 0.115, "outer_radius": 0.16})
	rim.rotation.x = PI * 0.5 - 0.22
	_part(_head, SphereMesh.new(), Vector3(0, 0.075, -0.15), Color("24150f"), Vector3(1.0, 0.35, 0.5), {"radius": 0.11, "height": 0.22})
	if mara:
		_part(_head, SphereMesh.new(), Vector3(0.14, -0.1, -0.1), Color("4a2c1b"), Vector3(0.7, 1.7, 0.7), {"radius": 0.045, "height": 0.09})
		_part(_head, SphereMesh.new(), Vector3(0.15, -0.28, -0.1), Color("4a2c1b"), Vector3(0.7, 1.5, 0.7), {"radius": 0.04, "height": 0.08})
	else:
		_part(_head, SphereMesh.new(), Vector3(0, -0.1, -0.15), Color("55341f"), Vector3(1.15, 0.9, 0.8), {"radius": 0.115, "height": 0.23})
		_part(_head, SphereMesh.new(), Vector3(0, -0.2, -0.13), Color("55341f"), Vector3(0.8, 1.1, 0.6), {"radius": 0.07, "height": 0.14})
		_part(_head, BoxMesh.new(), Vector3(0, -0.045, -0.2), Color("55341f"), Vector3.ONE, {"size": Vector3(0.13, 0.03, 0.04)})
	# Warm fill that reads as a rim from the room's lanterns.
	var rim_light := OmniLight3D.new()
	rim_light.light_color = Color("ffa24d")
	rim_light.light_energy = 0.35
	rim_light.omni_range = 2.2
	rim_light.position = Vector3(0.7, 1.9, 0.6)
	rim_light.shadow_enabled = false
	add_child(rim_light)
	var back_light := OmniLight3D.new()
	back_light.light_color = Color("ff8a3a")
	back_light.light_energy = 0.4
	back_light.omni_range = 1.8
	back_light.position = Vector3(-0.2, 1.6, 0.9)
	add_child(back_light)
	_nameplate(npc_name, 0.0026, 48, Color("ffe9b8"), 2.12)
	_nameplate(title, 0.0017, 44, Color("d9b57a"), 2.0)


func _nameplate(text: String, pixel_size_value: float, size: int, color: Color, height: float) -> void:
	var label := Label3D.new()
	label.text = text
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = pixel_size_value
	label.font_size = size
	label.outline_size = 12
	label.outline_modulate = Color(0.05, 0.03, 0.02, 0.9)
	label.modulate = color
	label.position = Vector3(0, height, 0)
	label.no_depth_test = false
	add_child(label)


func _part(parent: Node3D, mesh: Mesh, position_value: Vector3, color: Color, scale_value: Vector3, params: Dictionary) -> MeshInstance3D:
	for key in params: mesh.set(key, params[key])
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = position_value
	instance.scale = scale_value
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.88
	material.rim_enabled = true
	material.rim = 0.3
	material.rim_tint = 0.5
	instance.material_override = material
	parent.add_child(instance)
	return instance


func face(point: Vector3, weight: float) -> void:
	var direction := point - global_position
	var target := atan2(-direction.x, -direction.z)
	rotation.y = lerp_angle(rotation.y, target, clampf(weight, 0.0, 1.0))


func _process(delta: float) -> void:
	_time += delta
	var breath := sin(_time * 1.9)
	_torso.scale = Vector3(1.0 + breath * 0.012, 1.0 + breath * 0.02, 1.0 + breath * 0.012)
	_rig.position.y = 0.0
	_rig.rotation.z = sin(_time * 0.7) * 0.012
	for i in _arms.size(): _arms[i].rotation.x = -0.18 + sin(_time * 1.9 + 0.4 + i * 0.5) * 0.035
	# Head turns toward the player (limited) when close, otherwise drifts back to a slow idle look.
	var camera := get_viewport().get_camera_3d()
	var target := sin(_time * 0.4) * 0.12
	if camera != null and camera.global_position.distance_to(global_position) < 5.0:
		var local := global_transform.affine_inverse() * camera.global_position
		target = clampf(atan2(local.x, -local.z), -0.9, 0.9)
	_head_yaw = lerp_angle(_head_yaw, -target, clampf(delta * 4.0, 0.0, 1.0))
	_head.rotation.y = _head_yaw

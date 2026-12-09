class_name TavernNPC
extends Node3D

## A stylized NPC built from primitives: capsule body, sphere head, hat or beard, apron, nameplate, idle bob.

var npc_name := ""
var title := ""
var surface: TavernSurface
var _rig := Node3D.new()
var _arms: Array[Node3D] = []
var _time := randf() * 6.0


static func make(display_name: String, role: String, kind: String) -> TavernNPC:
	var npc := TavernNPC.new()
	npc.npc_name = display_name
	npc.title = role
	npc.name = display_name
	npc._build(kind)
	return npc


func _build(kind: String) -> void:
	add_child(_rig)
	var skin := Color("e0ac86") if kind == "mara" else Color("c98d68")
	var cloth := Color("8e3b46") if kind == "mara" else Color("3d4f5e")
	var apron := Color("e9dcc0") if kind == "mara" else Color("4a3322")
	var bulk := 1.0 if kind == "mara" else 1.22
	_part(_rig, CapsuleMesh.new(), Vector3(0, 0.72, 0), cloth, Vector3(bulk, 1, bulk * 0.9), {"radius": 0.3, "height": 1.44})
	_part(_rig, BoxMesh.new(), Vector3(0, 0.82, -0.28 * bulk), apron, Vector3.ONE, {"size": Vector3(0.44 * bulk, 0.72, 0.04)})
	var head := _part(_rig, SphereMesh.new(), Vector3(0, 1.66, 0), skin, Vector3.ONE, {"radius": 0.2, "height": 0.4})
	for side in [-1.0, 1.0]:
		_part(head, SphereMesh.new(), Vector3(0.075 * side, 0.03, -0.17), Color("1c1410"), Vector3.ONE, {"radius": 0.025, "height": 0.05})
		_part(head, SphereMesh.new(), Vector3(0.0, -0.01, -0.2), skin.darkened(0.08), Vector3.ONE, {"radius": 0.03, "height": 0.06})
		var arm := Node3D.new()
		arm.position = Vector3(0.36 * bulk * side, 1.28, 0)
		arm.rotation.z = -0.2 * side
		_rig.add_child(arm)
		_part(arm, CapsuleMesh.new(), Vector3(0, -0.28, 0), cloth.darkened(0.1), Vector3.ONE, {"radius": 0.07 * bulk, "height": 0.62})
		_part(arm, SphereMesh.new(), Vector3(0, -0.6, 0), skin, Vector3.ONE, {"radius": 0.065, "height": 0.13})
		_arms.append(arm)
	if kind == "mara":
		_part(head, CylinderMesh.new(), Vector3(0, 0.17, 0), Color("c9b27c"), Vector3.ONE, {"top_radius": 0.0, "bottom_radius": 0.24, "height": 0.26})
		_part(head, CylinderMesh.new(), Vector3(0, 0.06, 0), Color("a68b55"), Vector3.ONE, {"top_radius": 0.27, "bottom_radius": 0.27, "height": 0.03})
		_part(head, SphereMesh.new(), Vector3(0, 0.02, 0.2), Color("4a2c1b"), Vector3.ONE, {"radius": 0.1, "height": 0.2})
	else:
		_part(head, SphereMesh.new(), Vector3(0, -0.12, -0.1), Color("5a3a24"), Vector3(1.1, 0.8, 0.8), {"radius": 0.17, "height": 0.34})
		_part(head, BoxMesh.new(), Vector3(0, 0.08, -0.17), Color("5a3a24"), Vector3.ONE, {"size": Vector3(0.3, 0.04, 0.05)})
		_part(head, CylinderMesh.new(), Vector3(0, 0.11, 0), Color("7a2a22"), Vector3.ONE, {"top_radius": 0.205, "bottom_radius": 0.205, "height": 0.05})
	var label := Label3D.new()
	label.text = "%s\n%s" % [npc_name, title]
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.0035
	label.font_size = 56
	label.outline_size = 18
	label.modulate = Color("ffe9b8")
	label.position = Vector3(0, 2.18, 0)
	add_child(label)


func _part(parent: Node3D, mesh: Mesh, position_value: Vector3, color: Color, scale_value: Vector3, params: Dictionary) -> MeshInstance3D:
	for key in params: mesh.set(key, params[key])
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = position_value
	instance.scale = scale_value
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.85
	instance.material_override = material
	parent.add_child(instance)
	return instance


func face(point: Vector3, weight: float) -> void:
	var direction := point - global_position
	var target := atan2(-direction.x, -direction.z)
	rotation.y = lerp_angle(rotation.y, target, clampf(weight, 0.0, 1.0))


func _process(delta: float) -> void:
	_time += delta
	_rig.position.y = sin(_time * 2.0) * 0.012
	for i in _arms.size(): _arms[i].rotation.x = sin(_time * 1.6 + i * 1.7) * 0.05

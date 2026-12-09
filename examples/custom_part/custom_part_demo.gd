extends Node3D

const RECORDING := "res://examples/custom_part/recordings/campfire.oui"
const CAMPFIRE_SCRIPT := preload("res://examples/custom_part/campfire_part.gd")

var _world := OpenUIWorldView.new()
var _intensity := 1.35


func _ready() -> void:
	_build_room()
	_world.name = "WorldView"
	add_child(_world)
	_world.register_anchor("table", _anchor("TableAnchor", Vector3(0, 0.02, 0.1)))
	_world.register_anchor("hearth", _anchor("HearthAnchor", Vector3(0, 0.02, -0.25)))
	_world.register_anchor("storyteller", _anchor("StoryAnchor", Vector3(0, 1.25, -0.45)))
	_world.register_part("Campfire", CAMPFIRE_SCRIPT, {
		"signature": "Campfire(intensity?: number, action?: ActionExpression, anchor?: string)",
		"description": "A small fire with particles and warm light. Press E while looking at it to stoke it.",
		"properties": {
			"intensity": {"type": "number"},
			"action": {},
			"anchor": {"type": "string"},
		},
		"required": [],
		"additionalProperties": false,
	})
	_world.register_tool("stoke_fire", _on_stoke_fire)
	_play_recording.call_deferred()


func _on_stoke_fire(args: Dictionary) -> Dictionary:
	_intensity = clampf(_intensity + float(args.get("delta", 0.2)), 0.2, 3.0)
	_world.apply_patch("fire = Campfire(%s, stokeAction, \"hearth\")" % str(_intensity))
	return {"intensity": _intensity}


func _play_recording() -> void:
	var source := FileAccess.get_file_as_string(RECORDING)
	for offset in range(0, source.length(), 20):
		_world.push(source.substr(offset, 20))
		await get_tree().create_timer(0.02).timeout
	_world.end_stream()


func _anchor(name: String, position: Vector3) -> Marker3D:
	var marker := Marker3D.new()
	marker.name = name
	marker.position = position
	add_child(marker)
	return marker


func _build_room() -> void:
	var camera := Camera3D.new()
	camera.position = Vector3(0.0, 1.55, 2.8)
	add_child(camera)
	camera.look_at(Vector3(0.0, 0.45, 0.0), Vector3.UP)
	var key := DirectionalLight3D.new()
	key.light_energy = 1.35
	key.rotation_degrees = Vector3(-43, -26, 0)
	add_child(key)
	var fill := OmniLight3D.new()
	fill.light_energy = 0.35
	fill.position = Vector3(0.0, 1.35, 1.2)
	add_child(fill)
	add_child(_box("Floor", Vector3(0, -0.04, 0), Vector3(4.0, 0.08, 4.0), Color("2b2a2f")))
	add_child(_box("BackWall", Vector3(0, 1.2, -1.95), Vector3(4.0, 2.4, 0.08), Color("373640")))
	add_child(_box("LeftWall", Vector3(-1.95, 1.2, 0), Vector3(0.08, 2.4, 4.0), Color("31303a")))


func _box(name: String, position: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.name = name
	node.mesh = mesh
	node.position = position
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.95
	node.material_override = material
	return node

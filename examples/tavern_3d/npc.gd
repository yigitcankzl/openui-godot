class_name TavernNPC
extends Node3D

## KayKit's rigged low-poly characters keep the tavern's two named NPCs on the
## same visual language as the furniture and shop props. The public API stays
## intentionally small: tavern.gd still calls make(), face(), and reads surface.

const CHARACTER_ROOT := "res://assets/kaykit_adventurers/characters/"

var npc_name := ""
var title := ""
var surface: TavernSurface
var character: Node3D
var animator: AnimationPlayer
var _time := randf() * 6.0
var _head: Node3D
var _last_animation := ""


static func make(display_name: String, role: String, kind: String) -> TavernNPC:
	var npc := TavernNPC.new()
	npc.npc_name = display_name
	npc.title = role
	npc.name = display_name
	npc._build(kind)
	return npc


func _build(kind: String) -> void:
	var asset := "Rogue_Hooded.glb" if kind == "mara" else "Barbarian.glb"
	var packed := load(CHARACTER_ROOT + asset) as PackedScene
	if packed == null:
		push_error("Tavern character missing: " + asset)
		return
	character = packed.instantiate() as Node3D
	character.name = "KayKitCharacter"
	character.scale = Vector3.ONE * 1.08
	add_child(character)
	animator = character.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_head = character.find_child("head", true, false) as Node3D
	_set_animation("Idle")
	_nameplate(npc_name, 0.0026, 48, Color("ffe9b8"), 2.28)
	_nameplate(title, 0.0017, 44, Color("d9b57a"), 2.08)


func _set_animation(animation_name: String) -> void:
	if animator == null or not animator.has_animation(animation_name): return
	if _last_animation == animation_name and animator.is_playing(): return
	var animation := animator.get_animation(animation_name)
	if animation != null: animation.loop_mode = Animation.LOOP_LINEAR
	animator.play(animation_name)
	_last_animation = animation_name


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
	add_child(label)


func face(point: Vector3, weight: float) -> void:
	var direction := point - global_position
	# KayKit's characters face +Z in their authored rest pose; the old
	# primitive NPCs faced -Z, so keep the public face() behavior but compensate
	# for the imported rig's forward axis.
	var target := atan2(-direction.x, -direction.z) + PI
	rotation.y = lerp_angle(rotation.y, target, clampf(weight, 0.0, 1.0))


func _process(delta: float) -> void:
	_time += delta
	var talking := surface != null and surface.busy
	_set_animation("Interact" if talking else "Idle")
	# The imported rigs carry the body animation. Add a restrained head turn so
	# the NPC still acknowledges the player between interaction clips.
	if _head != null:
		var camera := get_viewport().get_camera_3d()
		var target := sin(_time * 0.4) * 0.12
		if camera != null and camera.global_position.distance_to(global_position) < 5.0:
			var local := global_transform.affine_inverse() * camera.global_position
			target = clampf(atan2(local.x, -local.z), -0.9, 0.9)
		_head.rotation.y = lerp_angle(_head.rotation.y, -target, clampf(delta * 3.0, 0.0, 1.0))

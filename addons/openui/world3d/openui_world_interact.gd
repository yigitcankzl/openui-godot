class_name OpenUIWorldInteract
extends Node3D

signal focused(part: Node3D)

@export var max_distance := 4.5

var _focused: Node3D
var _prompt := Label3D.new()
var _prompt_lift := 0.7


func set_world_theme(theme: OpenUIWorldTheme) -> void:
	if theme == null: return
	_prompt.font = theme.font()
	_prompt.modulate = theme.color("accent", Color("d79a3d"))
	_prompt.outline_modulate = theme.color("bg", Color("10151b"))


func _ready() -> void:
	_prompt.name = "InteractionPrompt"
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt.no_depth_test = true
	_prompt.pixel_size = 0.0012
	_prompt.font = load("res://assets/fonts/im_fell_english/IMFellEnglish-Regular.ttf") as Font
	_prompt.font_size = 44
	_prompt.outline_size = 10
	_prompt.outline_modulate = Color(0.04, 0.025, 0.01, 0.95)
	_prompt.modulate = Color("ffe39a")
	_prompt.visible = false
	add_child(_prompt)


func _physics_process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		focus_part(null)
		return
	var query := PhysicsRayQueryParameters3D.create(camera.global_position, camera.global_position - camera.global_basis.z * max_distance, 8)
	query.collide_with_areas = false
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var part: Node3D
	if not hit.is_empty():
		var collider: Variant = hit.get("collider")
		if is_instance_valid(collider) and collider.has_meta("openui_part"):
			part = collider.get_meta("openui_part") as Node3D
	focus_part(part)


func focus_part(part: Node3D) -> void:
	if part == _focused and is_instance_valid(part):
		_prompt.text = str(part.call("interaction_label")) if part.has_method("interaction_label") else "[E] Interact"
		_prompt.visible = not _prompt.text.is_empty()
		_place_prompt()
		return
	if is_instance_valid(_focused) and _focused.has_method("set_focused"): _focused.call("set_focused", false)
	_focused = part if is_instance_valid(part) else null
	_prompt_lift = _lift_above(_focused)
	if _focused != null and _focused.has_method("set_focused"):
		_focused.call("set_focused", true)
		_prompt.text = str(_focused.call("interaction_label")) if _focused.has_method("interaction_label") else "[E] Interact"
		_prompt.visible = not _prompt.text.is_empty()
		_place_prompt()
	else:
		_prompt.visible = false
	focused.emit(_focused)


func focused_part() -> Node3D:
	return _focused if is_instance_valid(_focused) else null


func activate_focused() -> void:
	if is_instance_valid(_focused) and _focused.has_method("activate"): _focused.call("activate")


func _place_prompt() -> void:
	if not is_instance_valid(_focused): return
	_prompt.global_position = _focused.global_position + Vector3(0, _prompt_lift, 0)


## Height of the part's visible top above its origin, plus a margin, so the prompt floats clear of the object.
func _lift_above(part: Node3D) -> float:
	if part == null: return 0.7
	var top := 0.0
	for mesh in part.find_children("*", "MeshInstance3D", true, false):
		var instance := mesh as MeshInstance3D
		if instance.mesh == null or not instance.is_visible_in_tree() or instance.get_parent() is Label3D: continue
		var box := instance.global_transform * instance.get_aabb()
		top = maxf(top, box.end.y - part.global_position.y)
	return clampf(top, 0.3, 1.6) + 0.14


func _input(event: InputEvent) -> void:
	if not is_instance_valid(_focused) or not event.is_pressed(): return
	var activate: bool = event is InputEventKey and event.keycode == KEY_E
	activate = activate or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT)
	if not activate: return
	activate_focused()
	get_viewport().set_input_as_handled()

class_name OpenUIWorldInteract
extends Node3D

signal focused(part: Node3D)

@export var max_distance := 4.5

var _focused: Node3D
var _prompt := Label3D.new()
var _prompt_lift := 0.7
var _plate: MeshInstance3D
var _plate_style: Dictionary = {}
var _min_lift := 0.3
var _gap := 0.14


func set_world_theme(theme: OpenUIWorldTheme) -> void:
	if theme == null: return
	_prompt.font = theme.font()
	_prompt.modulate = theme.color("accent", Color("d79a3d"))
	_prompt.outline_modulate = theme.color("bg", Color("10151b"))
	# Optional: theme.part_styles.Prompt = {plate: Color, ink: Color, rule: Color} sets the
	# prompt on a printed strip (paper) instead of outlined lettering.
	# Optional: theme.part_styles.Prompt.scale sizes the prompt for the theme's camera distance.
	_prompt.pixel_size = 0.0012 * float(theme.style("Prompt", "scale", 1.0))
	# ... and min_lift / gap (metres) how far above the part it floats.
	_min_lift = float(theme.style("Prompt", "min_lift", 0.3))
	_gap = float(theme.style("Prompt", "gap", 0.14))
	_plate_style = {}
	var plate: Variant = theme.style("Prompt", "plate", null)
	if plate is Color:
		_plate_style = {"plate": plate, "rule": theme.style("Prompt", "rule", theme.color("outline"))}
		_prompt.modulate = theme.style("Prompt", "ink", theme.color("ink"))
		_prompt.font = theme.bold_font()
		_prompt.outline_size = 0
	else:
		_prompt.outline_size = 10
	_update_plate()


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
	_update_plate()


## The printed strip behind the prompt: a billboard card sized to the lettering, drawn
## just under it (same no-depth pass), with a thin rule as its border.
func _update_plate() -> void:
	if _plate_style.is_empty():
		if _plate != null: _plate.visible = false
		return
	if _plate == null:
		_plate = MeshInstance3D.new()
		_plate.name = "PromptPlate"
		_plate.mesh = QuadMesh.new()
		_plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		material.no_depth_test = true
		material.render_priority = -1
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_plate.material_override = material
		var rule := MeshInstance3D.new()
		rule.name = "Rule"
		rule.mesh = QuadMesh.new()
		rule.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var rule_material := material.duplicate() as StandardMaterial3D
		rule_material.render_priority = -2
		rule.material_override = rule_material
		_plate.add_child(rule)
		_prompt.add_child(_plate)
	var font := _prompt.font if _prompt.font != null else ThemeDB.fallback_font
	var text_size := font.get_string_size(_prompt.text, HORIZONTAL_ALIGNMENT_CENTER, -1, _prompt.font_size) * _prompt.pixel_size
	var size := text_size + Vector2(0.09, 0.035)
	(_plate.mesh as QuadMesh).size = size
	(_plate.material_override as StandardMaterial3D).albedo_color = _plate_style.plate
	var rule := _plate.get_node("Rule") as MeshInstance3D
	(rule.mesh as QuadMesh).size = size + Vector2(0.006, 0.006)
	(rule.material_override as StandardMaterial3D).albedo_color = _plate_style.rule
	_plate.visible = _prompt.visible and not _prompt.text.is_empty()


## Height of the part's visible top above its origin, plus a margin, so the prompt floats clear of the object.
func _lift_above(part: Node3D) -> float:
	if part == null: return 0.7
	var top := 0.0
	for mesh in part.find_children("*", "MeshInstance3D", true, false):
		var instance := mesh as MeshInstance3D
		if instance.mesh == null or not instance.is_visible_in_tree() or instance.get_parent() is Label3D or instance.layers == 0: continue
		if instance.name == "PromptPlate" or instance.name == "Rule": continue
		var box := instance.global_transform * instance.get_aabb()
		top = maxf(top, box.end.y - part.global_position.y)
	return clampf(top, _min_lift, 1.6) + _gap


func _input(event: InputEvent) -> void:
	if not is_instance_valid(_focused) or not event.is_pressed(): return
	var activate: bool = event is InputEventKey and event.keycode == KEY_E
	activate = activate or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT)
	if not activate: return
	# E typed into a text field (the free prompt, the inspector's Ask line) and clicks on a button or
	# panel over the view belong to that UI, not to the part in focus behind it.
	var focus := get_viewport().gui_get_focus_owner()
	if event is InputEventKey and (focus is LineEdit or focus is TextEdit): return
	var hovered := get_viewport().gui_get_hovered_control()
	if event is InputEventMouseButton and hovered != null and hovered.mouse_filter == Control.MOUSE_FILTER_STOP: return
	activate_focused()
	get_viewport().set_input_as_handled()

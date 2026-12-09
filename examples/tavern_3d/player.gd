class_name TavernPlayer
extends CharacterBody3D

## First-person controller: WASD + mouse look. Esc frees the mouse, a click captures it again.

signal pointer_button(button_index: int, pressed: bool)
signal interact_pressed

@export var speed := 3.2
@export var sensitivity := 0.0025

var frozen := false
var camera := Camera3D.new()
var _pitch := 0.0
var _ignore_motion_until := 0


func _ready() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.7
	shape.shape = capsule
	shape.position.y = 0.85
	add_child(shape)
	camera.position.y = 1.62
	camera.fov = 72.0
	camera.near = 0.05
	camera.current = true
	add_child(camera)


func capture_mouse() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# Browsers can deliver one bogus, huge relative motion when pointer lock engages.
	_ignore_motion_until = Time.get_ticks_msec() + 200


func release_mouse() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func is_captured() -> bool:
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


func look_at_point(point: Vector3) -> void:
	var direction := point - camera.global_position
	rotation.y = atan2(-direction.x, -direction.z)
	_pitch = atan2(direction.y, Vector2(direction.x, direction.z).length())
	camera.rotation.x = _pitch


func ray() -> Dictionary:
	return {"origin": camera.global_position, "direction": -camera.global_basis.z}


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and is_captured() and not frozen:
		if Time.get_ticks_msec() < _ignore_motion_until or (OS.has_feature("web") and event.relative.length() > 300.0): return
		rotation.y -= event.relative.x * sensitivity
		_pitch = clampf(_pitch - event.relative.y * sensitivity, -1.35, 1.35)
		camera.rotation.x = _pitch
	elif event is InputEventMouseButton and (event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		if is_captured(): pointer_button.emit(event.button_index, event.pressed)
		elif event.pressed and not frozen: capture_mouse()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE and is_captured(): release_mouse()
		elif event.keycode == KEY_E and not frozen: interact_pressed.emit()


func _physics_process(delta: float) -> void:
	var direction := Vector3.ZERO
	if not frozen and is_captured():
		var forward := float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))
		var strafe := float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
		direction = (global_basis * Vector3(strafe, 0.0, -forward)).normalized()
	velocity.x = move_toward(velocity.x, direction.x * speed, speed * 10.0 * delta)
	velocity.z = move_toward(velocity.z, direction.z * speed, speed * 10.0 * delta)
	velocity.y = 0.0 if is_on_floor() else velocity.y - 18.0 * delta
	move_and_slide()

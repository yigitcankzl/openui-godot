extends CanvasLayer
## Demo staging shared by the game integrations (shots and Movie Maker clips only).
## Draws a pointer, glides it to a control and clicks it through the real GUI input path
## (Viewport.push_input), saves still frames, and quits when the take is over.
## Nothing here runs during normal play: integrations create it only when OPENUI_DEMO=1.

const DEMO_ENV := "OPENUI_DEMO"
const BEFORE_ENV := "OPENUI_SHOT_BEFORE"
const AFTER_ENV := "OPENUI_SHOT_AFTER"
const LEAD_ENV := "OPENUI_DEMO_LEAD"


class Pointer:
	extends Node2D
	var press := 0.0
	var ring := 0.0
	func _draw() -> void:
		if ring > 0.0:
			draw_arc(Vector2.ZERO, 10.0 + 34.0 * ring, 0.0, TAU, 48, Color(1, 1, 1, 0.9 * (1.0 - ring)), 4.0)
		var points := PackedVector2Array([Vector2(0, 0), Vector2(0, 30), Vector2(8, 23), Vector2(14, 36), Vector2(20, 33), Vector2(14, 21), Vector2(24, 21)])
		var s := 1.0 - 0.15 * press
		for i in points.size(): points[i] *= s
		draw_colored_polygon(points, Color.WHITE)
		var outline := points.duplicate()
		outline.append(points[0])
		draw_polyline(outline, Color("161616"), 2.5, true)


var pointer := Pointer.new()


static func enabled() -> bool:
	return OS.get_environment(DEMO_ENV).strip_edges() == "1"


func _init() -> void:
	layer = 120
	pointer.visible = false
	add_child(pointer)


## The pointer is drawn in this layer's canvas; scale adapts it to canvas_items stretch (1920 base).
func set_pointer_scale(value: float) -> void:
	pointer.scale = Vector2.ONE * value


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## The game on its own before the panel appears: 0.4 s, or OPENUI_DEMO_LEAD seconds when longer.
func lead_in() -> void:
	await wait(maxf(0.4, OS.get_environment(LEAD_ENV).to_float()))


func show_pointer_at(position: Vector2) -> void:
	pointer.position = position
	pointer.visible = true
	pointer.modulate.a = 0.0
	create_tween().tween_property(pointer, "modulate:a", 1.0, 0.15)


func glide_to(position: Vector2, seconds: float) -> void:
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(pointer, "position", position, seconds)
	await tween.finished


## Press and release at `local_position` in `target` (the root viewport or a SubViewport).
func click(target: Viewport, local_position: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = local_position
	motion.global_position = local_position
	target.push_input(motion, true)
	await wait(0.05)
	_press_animation()
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.button_mask = MOUSE_BUTTON_MASK_LEFT
	down.position = local_position
	down.global_position = local_position
	target.push_input(down, true)
	await wait(0.12)
	var up := down.duplicate() as InputEventMouseButton
	up.pressed = false
	up.button_mask = 0
	target.push_input(up, true)


func _press_animation() -> void:
	var tween := create_tween().set_parallel(true)
	tween.tween_method(func(v: float) -> void: pointer.press = v; pointer.queue_redraw(), 0.0, 1.0, 0.08)
	tween.tween_method(func(v: float) -> void: pointer.ring = v; pointer.queue_redraw(), 0.0, 1.0, 0.45)
	tween.chain().tween_method(func(v: float) -> void: pointer.press = v; pointer.queue_redraw(), 1.0, 0.0, 0.1)


## Fades the pointer and moves the GUI mouse off the panel so the clicked button drops its hover look.
func hide_pointer(target: Viewport = null) -> void:
	create_tween().tween_property(pointer, "modulate:a", 0.0, 0.2)
	if target == null: return
	var away := InputEventMouseMotion.new()
	away.position = Vector2(-200, -200)
	away.global_position = away.position
	target.push_input(away, true)


## Saves the current frame when the matching env var names an output path.
func capture(env_name: String) -> void:
	var output := OS.get_environment(env_name).strip_edges()
	if output.is_empty(): return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(output)

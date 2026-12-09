# Usage (Movie Maker, no network, replay recordings only):
#   xvfb-run -a -s "-screen 0 1920x1080x24" $GODOT --path . --rendering-method gl_compatibility \
#     --write-movie /tmp/tour_a.avi --fixed-fps 30 --resolution 1920x1080 -s tools/demo_tour.gd -- part=a
# part=a: tavern tour + live_2d segment. part=b: end card. No argument runs both back to back.
extends SceneTree

const TAVERN := "res://examples/tavern_3d/tavern.tscn"
const LIVE_2D := "res://examples/live_2d/main.tscn"
const END_LINES: Array[String] = [
	"OpenUI for Godot",
	"pure GDScript  ·  L1 59/59  ·  L2 12/12  ·  50 Intelligent UI components",
	"MIT license  ·  Godot 4.7",
]

var _layer := CanvasLayer.new()
var _caption := Label.new()
var _caption_panel := PanelContainer.new()
var _cursor := Control.new()
var _fade := ColorRect.new()
var _scene: Node
var _player: TavernPlayer
var _bob := 0.0
var _walking := false


func _initialize() -> void:
	# Render 3D at 1920x1080 (needs override.cfg, see docs/VIDEO.md) but lay 2D UI out at 1152x648 and scale it up.
	root.content_scale_factor = 1920.0 / 1152.0
	call_deferred("_run")


func _run() -> void:
	var part := "all"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("part="): part = arg.substr(5)
	_build_overlay()
	if part == "a" or part == "all":
		await _tavern_tour()
		await _live_2d()
	if part == "b" or part == "all":
		await _end_card()
	quit()


# ---------------------------------------------------------------- overlay

func _build_overlay() -> void:
	_layer.layer = 20
	root.add_child(_layer)
	_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cursor.visible = false
	_cursor.draw.connect(func() -> void:
		var arrow := PackedVector2Array([Vector2(0, 0), Vector2(0, 30), Vector2(8, 23), Vector2(14, 36), Vector2(20, 33), Vector2(14, 21), Vector2(24, 21)])
		_cursor.draw_colored_polygon(arrow + PackedVector2Array([Vector2(3, 3), Vector2(3, 3), Vector2(3, 3), Vector2(3, 3), Vector2(3, 3), Vector2(3, 3), Vector2(3, 3)]), Color(0, 0, 0, 0.35))
		_cursor.draw_colored_polygon(arrow, Color.WHITE)
		_cursor.draw_polyline(arrow + PackedVector2Array([arrow[0]]), Color("1a1208"), 2.0))
	_layer.add_child(_cursor)
	var box := StyleBoxFlat.new()
	box.bg_color = Color("1c140c", 0.82)
	box.border_color = Color("b88a45")
	box.set_border_width_all(1)
	box.set_corner_radius_all(99)
	box.content_margin_left = 26
	box.content_margin_right = 26
	box.content_margin_top = 9
	box.content_margin_bottom = 9
	_caption_panel.add_theme_stylebox_override("panel", box)
	_caption.add_theme_font_size_override("font_size", 28)
	_caption.add_theme_color_override("font_color", Color("f6e7c4"))
	_caption_panel.add_child(_caption)
	_caption_panel.modulate.a = 0.0
	_caption_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var wrap := CenterContainer.new()
	wrap.anchor_right = 1.0
	wrap.position.y = 26
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(_caption_panel)
	_layer.add_child(wrap)
	_fade.color = Color.BLACK
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_fade)


func _say(text: String, hold := 0.0) -> void:
	if text.is_empty():
		create_tween().tween_property(_caption_panel, "modulate:a", 0.0, 0.3)
		return
	_caption.text = text
	_caption_panel.reset_size()
	create_tween().tween_property(_caption_panel, "modulate:a", 1.0, 0.35)
	if hold > 0.0: await create_timer(hold).timeout


func _fade_to(alpha: float, seconds: float) -> void:
	var tween := create_tween()
	tween.tween_property(_fade, "color:a", alpha, seconds)
	await tween.finished


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


# ---------------------------------------------------------------- camera

## Smoothly moves the player and the point it looks at, with a light walking bob.
func _move(to_position: Vector3, to_look: Vector3, seconds: float, walk := true) -> void:
	var from_position := _player.position
	var from_look := _player.camera.global_position - _player.camera.global_basis.z * 3.0
	_walking = walk
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(func(t: float) -> void:
		_player.position = from_position.lerp(to_position, t)
		_player.look_at_point(from_look.lerp(to_look, t)), 0.0, 1.0, seconds)
	await tween.finished
	_walking = false


func _tick(delta: float) -> void:
	if _player == null: return
	_bob += delta * 8.0 if _walking else 0.0
	var target := 1.62 + (sin(_bob) * 0.03 if _walking else 0.0)
	_player.camera.position.y = lerpf(_player.camera.position.y, target, clampf(delta * 10.0, 0.0, 1.0))



# ---------------------------------------------------------------- tavern

func _type_and_ask(npc: TavernNPC, message: String) -> void:
	var tavern := _scene
	tavern.begin_talk(npc)
	_player.frozen = true
	for i in message.length():
		tavern._talk_input.text = message.substr(0, i + 1)
		tavern._talk_input.caret_column = i + 1
		await create_timer(0.055).timeout
	await _wait(0.6)
	tavern.say(message)
	_player.frozen = true
	_player.release_mouse()


func _pointer_to(surface: TavernSurface, button: Button, seconds: float) -> Vector2:
	## Moves the visible cursor (and the surface's hover) onto a button and returns its pixel.
	var target := button.get_global_rect().get_center()
	var start := target + Vector2(-surface.pixels.x * 0.22, surface.pixels.y * 0.2)
	start = start.clamp(Vector2(30, 30), Vector2(surface.pixels) - Vector2(30, 30))
	_cursor.visible = true
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(func(t: float) -> void: _place_cursor(surface, start.lerp(target, t)), 0.0, 1.0, seconds)
	await tween.finished
	return target


func _place_cursor(surface: TavernSurface, pixel: Vector2) -> void:
	var local := Vector3((pixel.x / surface.pixels.x - 0.5) * surface.size_m.x, (0.5 - pixel.y / surface.pixels.y) * surface.size_m.y, 0.0)
	_cursor.position = _player.camera.unproject_position(surface.quad.global_transform * local) * (1152.0 / float(root.size.x))
	surface.hover(pixel)


func _click(surface: TavernSurface, pixel: Vector2) -> void:
	_place_cursor(surface, pixel)
	_cursor.scale = Vector2(0.85, 0.85)
	surface.click(pixel, MOUSE_BUTTON_LEFT, true)
	await _wait(0.12)
	surface.click(pixel, MOUSE_BUTTON_LEFT, false)
	_cursor.scale = Vector2.ONE
	await _wait(0.25)


func _button(surface: TavernSurface, label: String) -> Button:
	for node in surface.view.find_children("*", "Button", true, false):
		if (node as Button).text == label: return node as Button
	return null


func _wait_for_stream(surface: TavernSurface, minimum := 1.5) -> void:
	await _wait(minimum)
	var guard := 0
	while surface.busy and guard < 600:
		await _wait(0.1)
		guard += 1


func _tavern_tour() -> void:
	_scene = (load(TAVERN) as PackedScene).instantiate()
	_scene.force_replay = true
	root.add_child(_scene)
	_player = _scene.player
	_player.frozen = true
	_player.release_mouse()
	_scene._crosshair.visible = false
	_scene._hint.visible = false
	_player.position = Vector3(3.5, 0.0, 4.2)
	_player.look_at_point(Vector3(0.6, 1.5, -1.0))
	process_frame.connect(func() -> void: _tick(1.0 / 30.0))
	# Title: arrive at the door.
	_scene.state.reset()
	await _wait(0.3)
	var title := Label.new()
	title.text = "OpenUI for Godot"
	title.add_theme_font_size_override("font_size", 96)
	title.add_theme_color_override("font_color", Color("fff0cf"))
	title.add_theme_color_override("font_outline_color", Color("1a0f08"))
	title.add_theme_constant_override("outline_size", 14)
	title.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	title.grow_horizontal = Control.GROW_DIRECTION_BOTH
	title.position.y -= 40
	_layer.add_child(title)
	var sub := Label.new()
	sub.text = "Generative UI that lives inside your game world"
	sub.add_theme_font_size_override("font_size", 38)
	sub.add_theme_color_override("font_color", Color("e6c98c"))
	sub.add_theme_color_override("font_outline_color", Color("1a0f08"))
	sub.add_theme_constant_override("outline_size", 10)
	sub.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	sub.grow_horizontal = Control.GROW_DIRECTION_BOTH
	sub.position.y += 70
	_layer.add_child(sub)
	_fade_to(0.0, 1.2)
	_move(Vector3(1.6, 0.0, 2.6), Vector3(-0.8, 1.5, -2.0), 5.5)
	await _wait(3.6)
	create_tween().tween_property(title, "modulate:a", 0.0, 0.8)
	create_tween().tween_property(sub, "modulate:a", 0.0, 0.8)
	await _wait(1.9)
	# Walk to Mara.
	_say("Walk up to Mara, the innkeeper")
	await _move(Vector3(-1.9, 0.0, -1.6), Vector3(-2.4, 1.3, -3.5), 4.0)
	_say("")
	# Ask: the question is typed in the prompt.
	_say("Ask her a question")
	await _type_and_ask(_scene.mara, "What work do you have for me?")
	await _wait(0.4)
	_say("The board is an OpenUI Lang stream, rendered live in a SubViewport")
	await _move(Vector3(-2.0, 0.0, -1.95), Vector3(-2.85, 1.1, -3.6), 2.2, false)
	await _wait_for_stream(_scene.board, 2.0)
	await _wait(1.0)
	_say("Click Accept")
	var accept := _button(_scene.board, "Accept")
	var pixel := await _pointer_to(_scene.board, accept, 1.6)
	await _wait(0.3)
	await _click(_scene.board, pixel)
	await _wait(0.8)
	# Marker at the cellar hatch.
	_cursor.visible = false
	_scene.board.unhover()
	_say("The tool call updates game state: a marker appears at the cellar hatch")
	await _move(Vector3(-0.2, 0.0, 1.4), Vector3(-4.0, 1.0, -2.6), 3.2, false)
	await _wait(2.4)
	_say("")
	# Walk to Brom.
	_say("Next, Brom the blacksmith")
	await _move(Vector3(1.1, 0.0, -1.0), Vector3(2.9, 1.3, -3.0), 4.5)
	await _type_and_ask(_scene.brom, "What do you have for sale?")
	_say("The shop streams onto the counter sign")
	await _move(Vector3(3.0, 0.0, -0.95), Vector3(3.0, 1.45, -2.45), 1.8, false)
	await _wait_for_stream(_scene.shop, 2.0)
	await _wait(1.0)
	_say("Buy the Iron Sword")
	var buy := _button(_scene.shop, "Buy")
	pixel = await _pointer_to(_scene.shop, buy, 1.4)
	await _wait(0.3)
	await _click(_scene.shop, pixel)
	_say("Gold drops, the slot flips to Owned")
	await _wait(2.8)
	_cursor.visible = false
	_scene.shop.unhover()
	_say("")
	await _fade_to(1.0, 0.6)
	_scene.queue_free()
	_player = null


# ---------------------------------------------------------------- live 2d

func _live_2d() -> void:
	var live := (load(LIVE_2D) as PackedScene).instantiate()
	live.force_replay = true
	live.start_prompt = "A weekly workout plan with a timer"
	root.add_child(live)
	await _fade_to(0.0, 0.5)
	_say("The same renderer in a plain 2D app")
	await _wait(6.5)
	_say("")
	await _fade_to(1.0, 0.5)
	live.queue_free()


# ---------------------------------------------------------------- end card

func _end_card() -> void:
	var tavern := (load(TAVERN) as PackedScene).instantiate()
	tavern.force_replay = true
	root.add_child(tavern)
	var player: TavernPlayer = tavern.player
	player.frozen = true
	player.release_mouse()
	tavern._crosshair.visible = false
	player.position = Vector3(0.4, 0.0, 3.8)
	player.look_at_point(Vector3(0.0, 1.4, -3.0))
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.025, 0.015, 0.0)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(dim)
	_layer.move_child(dim, 0)
	_fade.color.a = 1.0
	await _fade_to(0.0, 0.5)
	create_tween().tween_property(dim, "color:a", 0.78, 1.2)
	var drift := create_tween()
	drift.tween_method(func(t: float) -> void: player.position = Vector3(0.4 - t * 0.8, 0.0, 3.8); player.look_at_point(Vector3(0.0, 1.4, -3.0)), 0.0, 1.0, 6.0)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.add_theme_constant_override("separation", 22)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	_layer.add_child(box)
	var sizes := [84, 28, 24]
	var colors := [Color("fff0cf"), Color("f2d9a0"), Color("c9a86a")]
	for i in END_LINES.size():
		var line := Label.new()
		line.text = END_LINES[i]
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.add_theme_font_size_override("font_size", sizes[i])
		line.add_theme_color_override("font_color", colors[i])
		line.modulate.a = 0.0
		box.add_child(line)
		create_tween().tween_property(line, "modulate:a", 1.0, 0.8).set_delay(0.6 + i * 0.7)
	await _wait(6.0)

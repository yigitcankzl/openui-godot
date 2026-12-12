extends Node
## Autoload "Nav": Esc returns to the launcher from any demo.
## The first Esc in a mouse-captured demo only releases the mouse; the next one goes back.
## Unhandled input, so an open panel that closes on Esc (the part inspector, a talk panel) takes it first.

const LAUNCHER := "res://examples/launcher/launcher.tscn"

var _was_captured := false
var _web_first_frame := OS.has_feature("web")


func _ready() -> void:
	# Web: the browser canvas can be any size and density (a 1080p window, a Retina laptop). The demos
	# are laid out for 1280x720, so stretch the 2D UI from that base and let it grow with the canvas
	# instead of drawing at one physical pixel per unit (tiny text at 2x, empty space at 1080p).
	# 3D keeps rendering at the canvas's full resolution. Desktop keeps its native-pixel layout.
	if OS.has_feature("web"):
		var root := get_tree().root
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
		root.content_scale_size = Vector2i(1280, 720)


func _process(_delta: float) -> void:
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	# Web: tell the page shell when the first frame is drawn (load-time measurement).
	if _web_first_frame and Engine.get_frames_drawn() > 0:
		_web_first_frame = false
		JavaScriptBridge.eval("window.OPENUI_BOOT && (window.OPENUI_BOOT.first_frame = performance.now())", true)


## A text field keeps every key it gets, Esc included: let go of it first so Esc still leaves the
## demo (fields that close their own panel on Esc set the "openui_esc_closes" meta).
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE): return
	var focused := get_viewport().gui_get_focus_owner()
	if (focused is LineEdit or focused is TextEdit) and not focused.has_meta("openui_esc_closes"): focused.release_focus()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE): return
	var scene := get_tree().current_scene
	if scene == null or scene.scene_file_path == LAUNCHER or _was_captured: return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_viewport().set_input_as_handled()
	get_tree().change_scene_to_file.call_deferred(LAUNCHER)

extends Node
## Autoload "Nav": Esc returns to the launcher from any demo.
## The first Esc in a mouse-captured demo only releases the mouse; the next one goes back.

const LAUNCHER := "res://examples/launcher/launcher.tscn"

var _was_captured := false
var _web_first_frame := OS.has_feature("web")


func _process(_delta: float) -> void:
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	# Web: tell the page shell when the first frame is drawn (load-time measurement).
	if _web_first_frame and Engine.get_frames_drawn() > 0:
		_web_first_frame = false
		JavaScriptBridge.eval("window.OPENUI_BOOT && (window.OPENUI_BOOT.first_frame = performance.now())", true)


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE): return
	var scene := get_tree().current_scene
	if scene == null or scene.scene_file_path == LAUNCHER or _was_captured: return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_viewport().set_input_as_handled()
	get_tree().change_scene_to_file.call_deferred(LAUNCHER)

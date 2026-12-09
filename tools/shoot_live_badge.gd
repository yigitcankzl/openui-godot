extends SceneTree

var scene: AdventureScene
var captured := false
var finished := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not OpenUILLMClient.is_configured():
		print("live badge: no LLM configuration (no key printed)")
		quit(2)
		return
	scene = (load("res://examples/adventure/adventure.tscn") as PackedScene).instantiate() as AdventureScene
	scene.auto_begin = false
	scene.record_live = true
	root.add_child(scene)
	scene._xray.set_active(true)
	scene.view.statement_completed.connect(_maybe_capture)
	scene.gm.model_turn_finished.connect(func(_number: int, _program: String) -> void: finished = true)
	scene.gm.free_prompt("Two skeleton sentries rise from a flooded bridge with one die to escape.")
	var deadline := Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < deadline and (not finished or not captured): await process_frame
	print("live badge: OK" if captured and finished else "live badge: FAIL")
	quit(0 if captured and finished else 1)


func _maybe_capture(id: String) -> void:
	if captured: return
	var node := scene.view.statement_node(id)
	if node == null or str(node.get_meta("openui_type", "")) != "Enemy": return
	captured = true
	await process_frame
	await create_timer(0.12).timeout
	var image := root.get_texture().get_image()
	if image.get_width() != 1280: image.resize(1280, roundi(1280.0 * image.get_height() / image.get_width()), Image.INTERPOLATE_LANCZOS)
	image.save_png("res://docs/shots/badge-live.png")
	print("shot: badge-live.png")

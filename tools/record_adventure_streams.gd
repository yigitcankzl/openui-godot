extends SceneTree
## Records one genuine five-turn adventure plus two off-script requests. The GM
## writes raw chunks and timing; this driver never edits the resulting .ouirec files.
## `-- free="A moss dragon guards the bridge."` records only that request (one call).

const OPENING := "First answer only: offer Old Keep, River Road, and Mire Cave as three pickable destinations. I will choose Old Keep. Then make a clear two-roll skeleton ambush, physical loot, and a quest note. Keep each answer to one scene and use state, travel, attack, take_loot, and accept_quest."
const FREE_REQUESTS := [
	"A merchant on the bridge sells poisoned wine.",
	"A moss dragon guards the bridge.",
]

var scene: AdventureScene
var turns := 0
var failure := ""
var capture_badge := false
var badge_captured := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not OpenUILLMClient.is_configured():
		print("record adventure streams: no LLM configuration (no key printed)")
		quit(2)
		return
	scene = (load("res://examples/adventure/adventure.tscn") as PackedScene).instantiate() as AdventureScene
	scene.force_replay = false
	scene.auto_begin = false
	scene.record_live = true
	root.add_child(scene)
	capture_badge = OS.get_cmdline_user_args().has("shots")
	if capture_badge:
		scene._xray.set_active(true)
		scene.view.statement_completed.connect(_maybe_capture_badge)
	scene.gm.model_turn_finished.connect(func(_number: int, _program: String) -> void: turns += 1)
	scene.gm.failed.connect(func(message: String) -> void: failure = message)
	# `-- free=<request>` (repeatable) records only those off-script requests, one call each.
	var only_free: Array[String] = []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("free="): only_free.append(arg.substr(5))
	if not only_free.is_empty():
		for request in only_free:
			if not scene.gm.free_prompt(request): _finish(1); return
			if not await _wait_turn(turns + 1): _finish(1); return
		print("record adventure streams: OK (%d off-script, %d calls)" % [only_free.size(), turns])
		quit(0)
		return
	scene.gm.begin(OPENING)
	if not await _wait_turn(1): _finish(1); return
	if not _activate_named("ChoiceCard", "old keep"): _finish(1); return
	if not await _wait_turn(2): _finish(1); return
	for expected in [3, 4]:
		if not _activate_named("Dice"): _finish(1); return
		if not await _wait_turn(expected): _finish(1); return
	if not _activate_named("Item"): _finish(1); return
	if not await _wait_turn(5): _finish(1); return
	for request in FREE_REQUESTS:
		if not scene.gm.free_prompt(request): _finish(1); return
		if not await _wait_turn(turns + 1): _finish(1); return
	_finish(0)


func _activate_named(type_name: String, label := "") -> bool:
	for key in scene.view._nodes:
		var node := scene.view.statement_node(str(key))
		if node == null or str(node.get_meta("openui_type", "")) != type_name: continue
		var props: Dictionary = node.get_meta("openui_props", {})
		if not label.is_empty() and not (str(props.get("label", "")) + " " + str(props.get("name", ""))).to_lower().contains(label): continue
		scene.view.activate(str(key))
		return true
	failure = "missing %s %s" % [type_name, label]
	return false


func _wait_turn(expected: int) -> bool:
	var deadline := Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < deadline:
		if not failure.is_empty(): return false
		if turns >= expected and not scene.gm.client.is_active(): return true
		await process_frame
	failure = "timeout waiting for turn %d" % expected
	return false


func _finish(code: int) -> void:
	if code == 0: print("record adventure streams: OK (5 beats + 2 off-script, 7 calls)")
	else: print("record adventure streams: FAIL after %d calls: %s" % [turns, failure])
	quit(code)


func _maybe_capture_badge(id: String) -> void:
	if badge_captured: return
	var node := scene.view.statement_node(id)
	if node == null or str(node.get_meta("openui_type", "")) != "Enemy": return
	badge_captured = true
	call_deferred("_capture_badge")


func _capture_badge() -> void:
	await process_frame
	await create_timer(0.12).timeout
	var image := root.get_texture().get_image()
	if image.get_width() != 1280: image.resize(1280, roundi(1280.0 * image.get_height() / image.get_width()), Image.INTERPOLATE_LANCZOS)
	image.save_png("res://docs/shots/badge-live.png")
	print("shot: badge-live.png")

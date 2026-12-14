extends SceneTree

## The Playground's Ask box, as shot for docs/WEB.md (never calls a model):
##   xvfb-run -a -s "-screen 0 1280x720x24" nice -n 10 $GODOT --audio-driver Dummy \
##     --rendering-method gl_compatibility --resolution 1280x720 --path . -s tools/shoot_ask_box.gd -- /tmp/ask-shots
## ask-1-off.png: recorded mode on open; ask-2-panel.png and ask-3-world.png: a recorded panel and the
## recorded 3D answer streamed in; ask-4-live.png: live mode with quota; ask-5-limit.png: after a 429.

const Ask := preload("res://examples/playground/playground_ask.gd")

var out := "/tmp/ask-shots"


class Refused extends OpenUILLMTransport:
	var _active := false

	func start(_url: String, _headers: PackedStringArray, _body: PackedByteArray) -> void:
		_active = true

	func poll() -> void:
		if not _active: return
		_active = false
		response.emit(429, PackedStringArray())

	func is_active() -> bool:
		return _active


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty(): out = args[0]
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	var pg := (load("res://examples/playground/playground.tscn") as PackedScene).instantiate()
	root.add_child(pg)
	var ask: Node = pg.get("ask_box")
	ask.call("configure", "")
	await _frames(20)
	_shoot("ask-1-off")
	for pair in [[0, "ask-2-panel"], [2, "ask-3-world"]]:
		ask.call("play_recording", pair[0])
		await _frames(2)
		while pg.get("_asking") or pg.get("_world_loading") or (pg.get("_pending_action") as Callable).is_valid() or ask.get("status") == "streaming": await process_frame
		await create_timer(1.5).timeout
		_shoot(pair[1])
	ask.call("configure", "proxy", "")
	var quota := {"live": true, "model": "qwen3-next-80b-instruct", "ip": {"limit": 8, "used": 1, "remaining": 7, "reset_in_s": 3400}, "day": {"limit": 300, "used": 9, "remaining": 291, "reset_in_s": 50000}}
	ask.call("_on_quota", HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), JSON.stringify(quota).to_utf8_buffer())
	(ask.get("question_edit") as LineEdit).text = "A crafting screen with a recipe list and an ingredients table"
	await _frames(5)
	_shoot("ask-4-live")
	ask.set("live_transport", Refused.new())
	ask.call("submit")
	await _frames(10)
	quota.ip.remaining = 0
	quota.ip.used = 8
	quota.ip.reset_in_s = 2220
	ask.call("_on_quota", HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), JSON.stringify(quota).to_utf8_buffer())
	await _frames(5)
	_shoot("ask-5-limit")
	quit()


func _frames(count: int) -> void:
	for i in count: await process_frame


func _shoot(name: String) -> void:
	var path := "%s/%s.png" % [out, name]
	root.get_texture().get_image().save_png(path)
	print("shot " + path)

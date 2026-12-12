extends SceneTree

## Replay mode in every launcher demo, as a visitor with no key sees it (docs/WEB.md):
##   xvfb-run -a -s "-screen 0 1280x720x24" nice -n 10 $GODOT --audio-driver Dummy \
##     --rendering-method forward_plus --resolution 1280x720 --path . -s tools/shoot_replay_mode.gd -- /tmp/replay-shots
## Shoots the adventure opening, its recorded-requests dialog and one request, the tavern with its
## auto-played board and counter plus both talk panels, and the Panels & 2D cards. Never calls a model.

var out := "/tmp/replay-shots"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty(): out = args[0]
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	var adventure := _open("res://examples/adventure/adventure.tscn") as AdventureScene
	adventure.start_theme = "paper"
	root.add_child(adventure)
	await _wait(14.0)
	_snap("adventure-1-opening")
	adventure._open_free_prompt()
	await _wait(1.0)
	_snap("adventure-2-recorded-requests")
	adventure.play_scene(0)
	await _wait(2.5)
	_snap("adventure-3-request-streaming")
	while adventure.gm.client.is_active(): await process_frame
	await _wait(2.5)
	_snap("adventure-4-request-done")
	adventure.queue_free()
	await _wait(0.5)

	var tavern := _open("res://examples/tavern_3d/tavern.tscn")
	root.add_child(tavern)
	await _wait(7.0)
	_snap("tavern-1-autoplay")
	tavern.begin_talk(tavern.mara)
	await _wait(0.6)
	_snap("tavern-2-talk-mara")
	tavern.play_choice(tavern.mara, 1)
	await _wait(5.0)
	_snap("tavern-3-mara-dangerous")
	tavern.begin_talk(tavern.brom)
	await _wait(0.6)
	_snap("tavern-4-talk-brom")
	tavern.end_talk()
	tavern.queue_free()
	await _wait(0.5)

	var panels := _open("res://examples/live_2d/main.tscn")
	root.add_child(panels)
	await _wait(4.0)
	_snap("panels-1-autoplay")
	panels.play_recording(2)
	await _wait(0.5)
	_snap("panels-2-streaming")
	await _wait(4.0)
	_snap("panels-3-sales")
	quit()


func _open(path: String) -> Node:
	return (load(path) as PackedScene).instantiate()


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout
	await process_frame


func _snap(name: String) -> void:
	var path := out.path_join(name + ".png")
	root.get_texture().get_image().save_png(path)
	print("wrote ", path)

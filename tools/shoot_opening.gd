extends SceneTree

## The adventure's first seconds, exactly as a player sees them (replay, auto_begin), in one theme:
##   xvfb-run -a -s "-screen 0 1280x720x24" nice -n 10 $GODOT --rendering-method forward_plus \
##     --fixed-fps 30 --resolution 1280x720 --path . -s tools/shoot_opening.gd -- theme=paper [at=1,3,6]
## Writes docs/shots/adv-opening-<theme>.png at the last moment in at= (seconds after launch) and
## adv-opening-<theme>-<s>s.png for the others. SHOT_OUT=/tmp/x/ writes elsewhere.

var out := OS.get_environment("SHOT_OUT") if OS.get_environment("SHOT_OUT") != "" else "res://docs/shots/"
var theme_id := "paper"
var moments: Array[float] = [6.0]


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("theme="): theme_id = arg.substr(6)
		elif arg.begins_with("at="):
			moments.clear()
			for part in arg.substr(3).split(","): moments.append(float(part))
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var scene := (load("res://examples/adventure/adventure.tscn") as PackedScene).instantiate() as AdventureScene
	scene.force_replay = true
	scene.start_theme = theme_id
	root.add_child(scene)
	var clock := 0.0
	for i in moments.size():
		await create_timer(maxf(moments[i] - clock, 0.0)).timeout
		clock = moments[i]
		await process_frame
		var last := i == moments.size() - 1
		var name := "adv-opening-%s.png" % theme_id if last else "adv-opening-%s-%ss.png" % [theme_id, str(moments[i])]
		var image := root.get_texture().get_image()
		if image.get_width() > 1280: image.resize(1280, int(image.get_height() * 1280.0 / image.get_width()), Image.INTERPOLATE_LANCZOS)
		image.save_png(out.path_join(name))
		print("wrote ", out.path_join(name))
	quit()

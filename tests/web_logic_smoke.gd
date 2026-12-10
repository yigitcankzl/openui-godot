extends SceneTree

func _initialize() -> void:
	var entries: Array[Dictionary] = [{"match": [], "file": "default"}, {"match": ["danger", "pays"], "file": "hard"}, {"match": ["easy"], "file": "easy"}]
	var failure := ""
	if TavernSurface.pick_recording(entries, "anything dangerous that pays well") != "hard": failure += "score pick; "
	if TavernSurface.pick_recording(entries, "something easy") != "easy": failure += "easy pick; "
	if TavernSurface.pick_recording(entries, "hello there") != "default": failure += "default pick; "
	if TavernIntro.mode_text(false, "") != "replay": failure += "desktop replay chip; "
	if TavernIntro.mode_text(true, "gpt-x") != "live · gpt-x": failure += "desktop live chip; "
	if TavernIntro.wanted(): failure += "intro must not show headless; "
	var replay := OpenUIReplayTransport.new()
	replay.program = "x".repeat(500)
	replay.chunk_size = 14
	replay.start("", PackedStringArray(), PackedByteArray())
	var got := [0]
	replay.data.connect(func(bytes: PackedByteArray) -> void: got[0] += bytes.size())
	for i in 400: replay.poll()
	if got[0] == 0: failure += "replay emitted nothing; "
	# Exported builds (web) list the adventure's recorded live answers from res://, not a globalized path.
	var gm := AdventureGM.new()
	var closest: String = gm._closest_recording("a merchant on the bridge sells poisoned wine")
	if not closest.begins_with("res://") or not closest.ends_with(".ouirec"): failure += "res:// recording pick (%s); " % closest
	gm.free()
	# Paper theme under Compatibility: linear tonemap plus in-shader exposure instead of AgX on a clipped page.
	var paper_stage := load("res://addons/openui/world3d/themes/paper/paper_stage.gd")
	var env := Environment.new()
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	paper_stage._compat_grade(env)
	if env.tonemap_mode != Environment.TONE_MAPPER_LINEAR: failure += "paper compat tonemap; "
	var attributes: CameraAttributes = paper_stage._compat_attributes(null)
	if not is_equal_approx(attributes.exposure_multiplier, paper_stage.COMPAT_EXPOSURE): failure += "paper compat exposure; "
	print("web logic: ", "OK" if failure.is_empty() else "FAIL " + failure)
	quit(0 if failure.is_empty() else 1)

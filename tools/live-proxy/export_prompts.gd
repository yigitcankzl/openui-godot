extends SceneTree
## Writes the Ask box's system prompts into tools/live-proxy/prompts/ (the proxy bundles them):
## panel.txt and world.txt, built by playground_ask.gd's system_prompt() from the addon's library
## prompts, the world persona and OpenUISession.RELIABILITY_TAIL. Run after changing any of them:
##   $GODOT --headless --path . -s tools/live-proxy/export_prompts.gd            (write)
##   $GODOT --headless --path . -s tools/live-proxy/export_prompts.gd -- check   (exit 1 on drift)

const Ask := preload("res://examples/playground/playground_ask.gd")
const OUT := "res://tools/live-proxy/prompts/"


func _initialize() -> void:
	var check := OS.get_cmdline_user_args().has("check")
	var stale: Array[String] = []
	for mode in ["panel", "world"]:
		var path: String = OUT + mode + ".txt"
		var text: String = Ask.system_prompt(mode)
		if check:
			if FileAccess.get_file_as_string(path) != text: stale.append(path)
			continue
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		print("wrote %s (%d bytes)" % [path, text.to_utf8_buffer().size()])
	if check: print("prompts %s" % ("up to date" if stale.is_empty() else "STALE: " + ", ".join(stale)))
	quit(1 if not stale.is_empty() else 0)

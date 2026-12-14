extends SceneTree

## Runs the guide's "60-second quick start" block (docs/GUIDE.md, linked from the README) verbatim: the GDScript after the
## marker comment is compiled, attached to a Control, and must stream to a root with no errors.

const MARKER := "<!-- tests/readme_streaming_smoke.gd runs this block verbatim -->"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var problem: String = await _run_readme_block()
	print("README streaming snippet: %s" % ("OK" if problem.is_empty() else "FAIL (%s)" % problem))
	quit(0 if problem.is_empty() else 1)


func _run_readme_block() -> String:
	var readme := FileAccess.get_file_as_string("res://docs/GUIDE.md")
	var at := readme.find(MARKER)
	var open := readme.find("```gdscript\n", at)
	var close := readme.find("\n```", open + 1)
	if at < 0 or open < 0 or close < 0: return "quick start block not found in docs/GUIDE.md"
	var script := GDScript.new()
	script.source_code = readme.substr(open + 12, close - open - 12)
	if script.reload() != OK: return "quick start block does not compile"
	var host := Control.new()
	host.set_script(script)
	root.add_child(host)
	await process_frame
	var view := host.get_child(0) as OpenUIView if host.get_child_count() > 0 else null
	if view == null: return "quick start did not add an OpenUIView"
	var errors: Array = view.last_result.get("errors", [])
	if not errors.is_empty(): return JSON.stringify(errors)
	var card := view.statement_node("root")
	if card == null: return "no root node rendered"
	for node in card.find_children("*", "", true, false):
		if "text" in node and str(node.get("text")).contains("Streaming inventory"): return ""
	return "card text missing"

# Usage: xvfb-run -a -s "-screen 0 1600x900x24" $GODOT --path . --audio-driver Dummy --resolution 1600x900 -s tools/shoot_placeholders.gd
# Screenshots of pending-reference placeholders in the Playground, taken mid-stream:
# docs/shots/placeholders/panel-dark.png, panel-parchment.png (same moment, Y pressed),
# intelligent-ui.png, world.png, multi-slot.png (Form, Tabs, Carousel, card items mid-stream) and
# window.png (an in-game Window's children held over the 3D counter). The stream is advanced by a fixed number of chunks, so the
# shots are the same every run.
extends SceneTree

const OUT := "res://docs/shots/placeholders/"
var pg: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	pg = (load("res://examples/playground/playground.tscn") as PackedScene).instantiate()
	root.add_child(pg)
	for i in 4: await process_frame
	# upstream KPI and product cards (default library), 16-character chunks
	await _stream_to(0, 4, 0.42)
	await _snap("panel-dark.png")
	pg.call("cycle_theme")
	await _snap("panel-parchment.png")
	# recorded Intelligent UI sales answer
	pg.call("cycle_theme") # back toward the default look for the next sample
	await _stream_to(4, 4, 0.30)
	await _snap("intelligent-ui.png")
	# live-recorded 3D answer on the adventure table
	await _stream_to(6, 3, 0.55)
	await create_timer(0.4).timeout
	await _snap("world.png")
	# every default-library slot kind (sample 9), and an in-game Window (sample 10)
	await _stream_to(9, 6, 0.62)
	await _snap("multi-slot.png")
	await _stream_to(10, 4, 0.74)
	await create_timer(0.6).timeout
	await _snap("window.png")
	quit()


## Loads sample `index`, streams it with chunk-size step `chunk_step`, and stops after `share` of
## its chunks have been pushed.
func _stream_to(index: int, chunk_step: int, share: float) -> void:
	pg.call("_load_sample", index, true)
	await process_frame
	pg.get("chunk_slider").value = chunk_step
	pg.get("rate_slider").value = 0
	pg.call("_start_stream")
	var waited := 0.0
	while not pg.get("_streaming") and waited < 30.0:
		await create_timer(0.25).timeout
		waited += 0.25
	var chunks: PackedStringArray = pg.get("_chunks")
	var target := int(chunks.size() * share)
	for frame in 400:
		if int(pg.get("_chunk_index")) >= target: break
		pg.set("_budget", float(target - int(pg.get("_chunk_index"))))
		await process_frame
	pg.set("_streaming", false) # hold this moment: no more pushes, no end_stream()
	print("SHOT_STREAM sample %d: %d / %d chunks, %d placeholders" % [index, pg.get("_chunk_index"), chunks.size(), _placeholders()])


func _placeholders() -> int:
	var view: Variant = pg.call("_active_view")
	return view.placeholder_count() if view != null else -1


func _snap(file: String) -> void:
	for i in 3: await process_frame
	var image := root.get_texture().get_image()
	if image.get_width() > 1280: image.resize(1280, roundi(1280.0 * image.get_height() / image.get_width()), Image.INTERPOLATE_LANCZOS)
	image.save_png(OUT + file)
	print("shot: " + OUT + file)

extends SceneTree
## Replays the exact OpenUI programs captured during the live adventure eval so
## the visual review is deterministic and does not spend another model call.

const LIVE_OUT := "res://tests/evals/out/adventure_live"
const SHOTS := [
	{"name": "adv-live-1-map.png", "match": ["MapTable", "ChoiceCard"]},
	{"name": "adv-live-2-ambush.png", "match": ["Enemy", "Dice", "Mutation(\"attack\""]},
	{"name": "adv-live-3-loot.png", "match": ["Item", "CoinPile"]},
	{"name": "adv-live-4-flee.png", "match": ["Dice", "Mutation(\"flee\""]},
]

var _files: Array[String] = []
var _index := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for file in DirAccess.get_files_at(ProjectSettings.globalize_path(LIVE_OUT)):
		if str(file).ends_with(".oui"): _files.append(str(file))
	_files.sort()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/shots"))
	for target in SHOTS:
		var source := _find_program(target.match)
		if source.is_empty():
			print("missing live screenshot source: " + str(target.name))
			quit(1)
			return
		await _capture(str(target.name), source)
	quit(0)


func _find_program(needles: Array) -> String:
	for file in _files:
		var path := LIVE_OUT.path_join(file)
		var text := FileAccess.get_file_as_string(path)
		var found := true
		for needle in needles:
			if not text.contains(str(needle)): found = false
		if found: return text
	return ""


func _capture(name: String, program: String) -> void:
	var scene := (load("res://examples/adventure/adventure.tscn") as PackedScene).instantiate() as AdventureScene
	scene.force_replay = true
	scene.auto_begin = false
	root.add_child(scene)
	await process_frame
	scene.view.set_program(program)
	await create_timer(2.4).timeout
	await process_frame
	var image := root.get_texture().get_image()
	if image.get_width() != 1280: image.resize(1280, roundi(1280.0 * image.get_height() / image.get_width()), Image.INTERPOLATE_LANCZOS)
	image.save_png("res://docs/shots/" + name)
	scene.queue_free()
	await process_frame
	print("shot: " + name)

extends SceneTree

## In-game Windows in every theme. Streams the adventure's hand-authored window scenes
## (examples/adventure/recordings/window-shop.oui and window-character.oui) through the normal
## session, stream parser and world view, the way the B and C keys do, and takes shots. The
## program text is byte for byte the same in every theme; the mode chip says PREVIEW.
##   xvfb-run -a -s "-screen 0 1920x1080x24" nice -n 10 $GODOT --audio-driver Dummy --rendering-method forward_plus \
##     --fixed-fps 30 --resolution 1280x720 --path . -s tools/shoot_gameui.gd -- theme=paper [shop mid buy character]
## Writes docs/shots/gameui-<theme>-<shot>.png (SHOT_OUT=<dir>/ writes elsewhere). Shots:
##   shop       the shop scene after the answer finished
##   mid        the shop scene while the answer is still streaming (cards arriving)
##   buy        after pressing the window's Buy button on the Fen Blade (gold spent, blade lifted)
##   character  the character sheet and quest log at the quest board
##   switch     the shop in the theme before, then Y: frames mid-switch and after

const SWITCH_FROM := {"paper": "dungeon", "scifi": "paper", "dungeon": "scifi"}

var scene: AdventureScene
var out := OS.get_environment("SHOT_OUT") if OS.get_environment("SHOT_OUT") != "" else "res://docs/shots/"
var theme_id := "paper"
var wanted: Array[String] = []
var _finished := false


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("theme="): theme_id = arg.substr(6)
		else: wanted.append(arg)
	if wanted.is_empty(): wanted.assign(["shop", "mid", "buy", "character"])
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	scene = (load("res://examples/adventure/adventure.tscn") as PackedScene).instantiate() as AdventureScene
	scene.force_replay = true
	scene.auto_begin = false
	scene.start_theme = theme_id
	root.add_child(scene)
	scene.view.stream_finished.connect(func() -> void: _finished = true)
	await _settle(0.8)
	scene.view.set_theme(theme_id, false)
	scene.view.interactor.set_physics_process(false)
	await _settle(0.4)
	var prefix := "gameui-%s-" % theme_id
	if wanted.has("mid"):
		_finished = false
		scene.open_window_preview("shop")
		while not (scene.view.is_streaming() and scene.view.is_statement_complete("helmCard")) and not _finished: await process_frame
		await _settle(0.12)
		await _snap(prefix + "mid.png")
		await _until_finished()
	if wanted.has("shop") or wanted.has("buy"):
		await _play("shop")
		await _settle(2.6)
		if wanted.has("shop"): await _snap(prefix + "shop.png")
	if wanted.has("buy"):
		var window := scene.view.statement_node("shop")
		var button := _button(window, "bladeCard")
		if button != null:
			button.pressed.emit()
		await _settle(1.4)
		await _snap(prefix + "buy.png")
	if wanted.has("character"):
		await _play("character")
		await _settle(2.6)
		await _snap(prefix + "character.png")
	if wanted.has("switch"):
		scene.view.set_theme(str(SWITCH_FROM.get(theme_id, "dungeon")), false)
		await _play("shop")
		await _settle(2.4)
		scene.view.set_theme(theme_id, true)
		await _settle(0.3)
		await _snap(prefix + "switch-mid.png")
		await _settle(scene.view.theme_transition_length() + 1.6)
		await _snap(prefix + "switch-after.png")
	quit()


func _play(which: String) -> void:
	_finished = false
	scene.open_window_preview(which)
	await _until_finished()


func _until_finished() -> void:
	while not _finished: await process_frame
	await _settle(0.2)


func _button(window: Node3D, card_id: String) -> Button:
	if window == null: return null
	var card: Control = window.get("body").statement_node(card_id)
	if card == null: return null
	for node in card.find_children("*", "Button", true, false): return node as Button
	return null


func _settle(seconds: float) -> void:
	await create_timer(seconds).timeout
	await process_frame


func _snap(file_name: String) -> void:
	await process_frame
	await process_frame
	var image := root.get_texture().get_image()
	image.save_png(out + file_name)
	print("shot: " + file_name)

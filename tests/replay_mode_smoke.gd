extends SceneTree

## Replay mode (DemoMode): with no model configured, the adventure, the tavern and Panels & 2D show
## no free-text prompt, list their recorded prompts with source tags, and play the first recording
## on open. With a (fake, never called) configuration they keep the free prompt and list nothing.

const FAKE := {"OPENUI_LLM_API_BASE": "http://127.0.0.1:9/v1", "OPENUI_LLM_API_KEY": "test-not-a-key", "OPENUI_LLM_MODEL": "test-model"}

var _failure := ""


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition: _failure += message + "; "


func _run() -> void:
	root.size = Vector2i(1280, 720)
	OS.set_environment("OPENUI_LLM_IGNORE_DOTENV", "1")  # a developer .env must not turn this test live
	for name in FAKE: OS.unset_environment(name)
	_check(not DemoMode.is_live(), "replay expected with no configuration")
	await _panels_replay()
	await _tavern_replay()
	await _adventure_replay()
	for name in FAKE: OS.set_environment(name, FAKE[name])
	_check(DemoMode.is_live(), "live expected with a configuration")
	_check(not DemoMode.is_live(true), "force_replay must win over a configuration")
	await _panels_live()
	await _tavern_live()
	await _adventure_live()
	for name in FAKE: OS.unset_environment(name)
	if _failure.is_empty():
		print("replay mode smoke: OK")
		quit(0)
	else:
		print("replay mode smoke: FAIL " + _failure)
		quit(1)


func _panels_replay() -> void:
	var scene := _scene("res://examples/live_2d/main.tscn")
	root.add_child(scene)
	await process_frame
	await process_frame
	_check(not (scene.input as LineEdit).is_visible_in_tree(), "panels: prompt LineEdit visible in replay mode")
	_check(scene.choices != null and scene.choices.entries.size() == 3, "panels: three recorded prompts expected")
	_check(scene.choices.current == 0 and scene.client.is_active(), "panels: the first recording did not auto-play")
	_check(scene.mode_note != null and scene.mode_note.is_visible_in_tree() and scene.mode_note.text.contains("no model calls"), "panels: mode note missing")
	await _idle(scene.client)
	_check(scene.view.program_text().contains("Blacksmith"), "panels: blacksmith recording not rendered")
	var tags := ""
	for card in scene.choices.find_children("Tag", "Label", true, false): tags += (card as Label).text + "|"
	_check(tags.count("recorded · 2026-12-09") == 3, "panels: tags " + tags)
	# a choice streams its own recording as a fresh answer, not an edit of the last one
	scene.choices.choose(2)
	_check(scene.choices.current == 2, "panels: choice not marked")
	await _idle(scene.client)
	_check(scene.view.program_text().contains("salesData") and not scene.view.program_text().contains("Blacksmith"), "panels: sales recording did not replace the shop")
	_check(scene.status.text.begins_with("REPLAY"), "panels: status " + scene.status.text)
	# keys: 2 plays the second card
	var key := InputEventKey.new()
	key.keycode = KEY_2
	key.pressed = true
	_check(scene.choices.handle_key(key) and scene.choices.current == 1, "panels: key 2 did not pick the second recording")
	await _idle(scene.client)
	_check(scene.view.program_text().contains("Timer"), "panels: workout recording not rendered")
	scene.queue_free()
	await process_frame


func _tavern_replay() -> void:
	var scene := _scene("res://examples/tavern_3d/tavern.tscn")
	root.add_child(scene)
	for i in 3: await process_frame
	_check(scene.replay_mode, "tavern: replay mode expected")
	_check(scene.board.busy or not scene.board.session.current_program.is_empty(), "tavern: Mara's board did not auto-play")
	_check(scene.world_shop.busy or not scene.world_shop.session.current_program.is_empty(), "tavern: Brom's counter did not auto-play")
	scene.begin_talk(scene.mara)
	_check(not (scene._talk_input as LineEdit).is_visible_in_tree(), "tavern: talk LineEdit visible in replay mode")
	_check(scene.talk_choices.is_visible_in_tree() and scene.talk_choices.entries.size() == 4, "tavern: Mara's recorded questions missing")
	var tags := ""
	for label in scene.talk_choices.find_children("Tag", "Label", true, false): tags += (label as Label).text + "|"
	_check(tags.count("recorded") == 3 and tags.count("hand-authored") == 1, "tavern: Mara tags " + tags)
	scene.end_talk()
	scene.begin_talk(scene.brom)
	_check(scene.talk_choices.entries.size() == 2 and str(scene.talk_choices.entries[0].source) == "hand-authored", "tavern: Brom's 3D counter entries must be hand-authored")
	scene.end_talk()
	await _idle(scene.board.client)
	_check(scene.play_choice(scene.mara, 1), "tavern: play_choice refused")
	await _idle(scene.board.client)
	_check(scene.board.session.current_program.contains("Dangerous"), "tavern: Mara's dangerous recording not shown")
	scene.queue_free()
	await process_frame


func _adventure_replay() -> void:
	var scene := _scene("res://examples/adventure/adventure.tscn") as AdventureScene
	scene.start_theme = "dungeon"
	root.add_child(scene)
	await process_frame
	_check(scene.replay_mode and scene.gm.client.is_active(), "adventure: the opening did not auto-play")
	_check(str(scene.gm.current_recording_metadata.get("path", "")).ends_with("_beat-1.ouirec"), "adventure: opening is not the recorded beat 1")
	_check(scene._quill.text.contains("Recorded requests"), "adventure: quill " + scene._quill.text)
	_check(scene.replay_scenes.size() >= 6, "adventure: expected the recorded requests, got %d" % scene.replay_scenes.size())
	_check(not scene._edit_overlay.inspector.ask_enabled, "adventure: the part inspector still offers Ask the model")
	scene._open_free_prompt()
	_check(not scene._prompt_input.is_visible_in_tree(), "adventure: free prompt LineEdit visible in replay mode")
	_check(scene.scene_choices.is_visible_in_tree() and scene.scene_choices.entries.size() == scene.replay_scenes.size(), "adventure: recorded requests not listed")
	var first: Dictionary = scene.replay_scenes[0]
	_check(DemoMode.tag(first).begins_with("recorded · ") and str(first.date).length() == 10, "adventure: tag " + DemoMode.tag(first))
	_check(scene.play_scene(0), "adventure: play_scene refused")
	_check(not scene._prompt_panel.visible, "adventure: dialog stayed open")
	_check(str(scene.gm.current_recording_metadata.get("prompt", "")) == str(first.prompt), "adventure: played prompt differs from the listed one")
	_check(scene.replay_last() and str(scene.gm.current_recording_metadata.get("path", "")) == str(first.path), "adventure: R did not replay the last request")
	scene.queue_free()
	await process_frame


func _panels_live() -> void:
	var scene := _scene("res://examples/live_2d/main.tscn")
	root.add_child(scene)
	await process_frame
	await process_frame
	_check((scene.input as LineEdit).is_visible_in_tree(), "panels live: prompt LineEdit hidden")
	_check(scene.choices == null and scene.mode_note == null, "panels live: replay choices shown")
	_check(not scene.client.is_active(), "panels live: started a request on open")
	scene.queue_free()
	await process_frame


func _tavern_live() -> void:
	var scene := _scene("res://examples/tavern_3d/tavern.tscn")
	root.add_child(scene)
	for i in 3: await process_frame
	_check(not scene.replay_mode and scene.talk_choices == null, "tavern live: replay choices built")
	scene.begin_talk(scene.mara)
	_check((scene._talk_input as LineEdit).is_visible_in_tree(), "tavern live: talk LineEdit hidden")
	_check(not scene.board.client.is_active() and not scene.world_shop.client.is_active(), "tavern live: started a request on open")
	scene.end_talk()
	scene.queue_free()
	await process_frame


func _adventure_live() -> void:
	var scene := _scene("res://examples/adventure/adventure.tscn") as AdventureScene
	scene.auto_begin = false  # no request: the configuration is fake
	scene.record_live = false
	root.add_child(scene)
	await process_frame
	_check(not scene.replay_mode and scene.scene_choices == null, "adventure live: replay choices built")
	_check(scene._quill.text.contains("Ask the storyteller"), "adventure live: quill " + scene._quill.text)
	_check(scene._edit_overlay.inspector.ask_enabled, "adventure live: the part inspector lost Ask the model")
	scene._open_free_prompt()
	_check(scene._prompt_input.is_visible_in_tree(), "adventure live: free prompt LineEdit hidden")
	_check(not scene.gm.client.is_active(), "adventure live: started a request")
	scene._prompt_panel.hide()
	scene.queue_free()
	await process_frame


func _scene(path: String) -> Node:
	return (load(path) as PackedScene).instantiate()


func _idle(client: OpenUILLMClient) -> void:
	await process_frame
	var deadline := Time.get_ticks_msec() + 30000
	while client.is_active() and Time.get_ticks_msec() < deadline: await process_frame
	await process_frame

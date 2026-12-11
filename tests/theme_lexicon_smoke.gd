extends SceneTree

## The theme owns the HUD's words (currency, HP label, buy prompt, speaker), never the program's:
## the same OpenUI Lang reads "25 gold" on paper and "25 CR" on the holo-table. Also checks the
## honest mode chip and that an animated switch leaves no part standing in the outgoing look.

const SHOP := """
root = Area([tonic, voice])
tonic = Item("Lamp Tonic", "potion", 25, "Restores 4 HP", "", false, "counter")
voice = Say("Brom", "Steel, a tonic, a helm. Coin first.", "storyteller")
"""
const AMBUSH := """
root = Area([bailiff, cutter, die, voice])
bailiff = Enemy("Drowned Bailiff", "skeleton_mage", 12, 16, "", "enemy_floor", 1, 3)
cutter = Enemy("Reed Cutter", "skeleton_rogue", 7, 9, "", "enemy_floor", 1, 2)
die = Dice("d20", 1, "", 42, "dice_tray")
voice = Say("Storyteller", "Two of the drowned. They want the toll.", "storyteller")
"""

var _failure := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var scene := (load("res://examples/adventure/adventure.tscn") as PackedScene).instantiate() as AdventureScene
	scene.force_replay = true
	scene.auto_begin = false
	scene.start_theme = "paper"  # the shipped default is dungeon; this test checks the paper words first
	root.add_child(scene)
	await process_frame
	await process_frame
	_check(scene.view.current_theme().id == "paper", "adventure did not open in the requested paper theme, got %s" % scene.view.current_theme().id)
	_check(scene._gold_label.text == "Gold  0" and scene._hp_label.text.begins_with("Health"), "paper HUD words: %s / %s" % [scene._hp_label.text, scene._gold_label.text])
	scene.view.set_program(SHOP)
	await process_frame
	var tonic := scene.view.statement_node("tonic")
	_check(tonic != null and str(tonic.call("interaction_label")) == "[E] Buy Lamp Tonic · 25 gold", "paper buy prompt: %s" % (tonic.call("interaction_label") if tonic != null else "no tonic"))
	scene.view.set_theme("scifi", false)
	await process_frame
	_check(scene._gold_label.text == "CREDITS  0" and scene._hp_label.text.begins_with("VITALS"), "sci-fi HUD words: %s / %s" % [scene._hp_label.text, scene._gold_label.text])
	_check(str(tonic.call("interaction_label")) == "[E] Buy Lamp Tonic · 25 CR", "sci-fi buy prompt: %s" % tonic.call("interaction_label"))
	_check(not scene._gold_label.text.contains("GOLD") and not str(tonic.call("interaction_label")).contains("g"+"old"), "sci-fi still says gold")
	_check(scene.view.current_theme().speaker_text("Brom") == "COMMS // BROM", "sci-fi speaker: %s" % scene.view.current_theme().speaker_text("Brom"))
	# The program text itself never changes with the theme.
	_check(str(tonic.get_meta("openui_props", {}).get("name", "")) == "Lamp Tonic" and int(tonic.get_meta("openui_props", {}).get("price", 0)) == 25, "theme changed the program's props")
	scene.view.set_theme("dungeon", false)
	await process_frame
	_check(scene._gold_label.text == "GOLD  0" and str(tonic.call("interaction_label")) == "[E] Buy Lamp Tonic · 25 gold", "dungeon words: %s / %s" % [scene._gold_label.text, tonic.call("interaction_label")])
	# A theme without a lexicon keeps the old defaults.
	var plain := OpenUIWorldTheme.new()
	_check(plain.price_text(25) == "25g" and plain.item_prompt("Rope", 5) == "[E] Buy Rope · 5g" and plain.word("hp") == "HP", "lexicon defaults changed")
	# Honest mode chip: hand-written programs are a preview, never "recorded".
	var preview := AdventureScene.program_source_text("preview")
	_check(preview.begins_with("PREVIEW") and not preview.to_upper().contains("RECORDED"), "preview chip: %s" % preview)
	var replay := AdventureScene.program_source_text("replay", {"model": "qwen3-next-80b-instruct", "date": "2026-12-09T21:32:18"})
	_check(replay == "REPLAY · qwen3-next-80b-instruct · 2026-12-09", "replay chip: %s" % replay)
	_check(AdventureScene.program_source_text("live", {"model": "m"}) == "LIVE · m", "live chip")
	scene.set_program_source("preview")
	_check((scene._mode_chip.get_child(0) as Label).text.begins_with("PREVIEW"), "chip text not set")
	# Animated fold switch: once the first part lands in paper, no other part may still stand at
	# full height in the dungeon look (each leaves at once, then waits flat or out of sight).
	scene.view.set_program(AMBUSH)
	await process_frame
	var ids := ["bailiff", "cutter", "die"]
	var heights := {}
	for id in ids: heights[id] = scene.view.statement_node(id).scale.y
	scene.view.set_theme("paper", true)
	var landed := false
	var started := Time.get_ticks_msec()
	while not landed and Time.get_ticks_msec() - started < 5000:
		await process_frame
		for id in ids:
			if scene.view.statement_node(id).get_node_or_null("PaperSkin") != null: landed = true
	_check(landed, "no part landed in paper")
	for id in ids:
		var part := scene.view.statement_node(id)
		var gone := not part.visible or part.get_node_or_null("PaperSkin") != null or part.scale.y < float(heights[id]) * 0.9
		_check(gone, "%s still stands in the dungeon look while paper lands" % id)
	await create_timer(scene.view.theme_transition_length() + 0.5).timeout
	for id in ids:
		var part := scene.view.statement_node(id)
		_check(part != null and part.visible and part.get_node_or_null("PaperSkin") != null, "%s did not land in paper" % id)
	print("theme lexicon smoke: %s" % ("OK (paper start, gold/credits HUD and prompts, honest chip, clean fold handoff)" if _failure.is_empty() else "FAIL " + _failure))
	quit(0 if _failure.is_empty() else 1)


func _check(condition: bool, message: String) -> void:
	if not condition and _failure.is_empty(): _failure = message

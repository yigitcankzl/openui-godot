extends SceneTree

## Sci-fi theme proof shots for docs/shots/. Run under Xvfb with Forward+ (Vulkan):
##   xvfb-run -a -s "-screen 0 1280x720x24" $GODOT --rendering-method forward_plus \
##     --fixed-fps 30 --resolution 1280x720 --path . -s tools/shoot_theme_scifi.gd [-- map ambush dead loot shop edit switch]
## SHOT_OUT=/tmp/x/ writes somewhere else; SWITCH_AT=<seconds> picks the mid-transition frame,
## GLITCH_AT=<seconds> adds a review frame of the death glitch (theme-scifi-glitch.png).

const MAP := """
root = Area([map, north, east, south, voice])
map = MapTable([{id: "gate", name: "Relay Spire", x: 0, y: 0.6, kind: "tower"}, {id: "hydro", name: "Hydro Deck", x: 1.3, y: 0.0, kind: "tree"}, {id: "vault", name: "Cold Vault", x: 2.4, y: 1.0, kind: "cave"}, {id: "dock", name: "Dock Nine", x: 1.1, y: 1.5, kind: "city"}], [["gate", "hydro"], ["hydro", "vault"], ["gate", "dock"], ["dock", "vault"]], "hydro", {kind: "travel", node: "vault"}, "table")
north = ChoiceCard("Relay Spire", "Long climb. Clear comms at the top.", "star", {kind: "travel", node: "gate"}, "card_row")
east = ChoiceCard("Dock Nine", "Warm, loud, and someone left the lights on.", "sun", {kind: "travel", node: "dock"}, "card_row")
south = ChoiceCard("Cold Vault", "Shortest route. Nobody came back.", "eye", {kind: "travel", node: "vault"}, "card_row")
voice = Say("Storyteller", "Three decks between us and the vault. Pick a route.", "storyteller")
"""
const AMBUSH := """
root = Area([warden, crawler, die, voice])
warden = Enemy("Marsh Warden", "skeleton_mage", 12, 16, "", "enemy_floor", 1, 3)
crawler = Enemy("Hull Crawler", "skeleton_rogue", 7, 9, "", "enemy_floor", 1, 2)
die = Dice("d20", 1, "", 42, "dice_tray")
voice = Say("Storyteller", "Two contacts on the deck. They saw us first.", "storyteller")
"""
const SWITCH := """
root = Area([warden, dragon, die, voice])
warden = Enemy("Marsh Warden", "skeleton_mage", 12, 16, "", "enemy_floor", 1, 3)
dragon = Enemy("Moss Dragon", "moss_dragon", 7, 9, "", "enemy_floor", 1, 2)
die = Dice("d20", 1, "", 42, "dice_tray")
voice = Say("Storyteller", "Two contacts on the deck, and something the scanner cannot name.", "storyteller")
"""
const LOOT := """
root = Area([relic, coins, voice])
relic = Item("Xeno Shard", "relic", 0, "Still warm from the reactor", "", false, "loot_spot", "", "relic")
coins = CoinPile(48, "loot_spot")
voice = Say("Storyteller", "Vault open. Take the shard and the chits.", "storyteller")
"""
const SHOP := """
root = Area([blade, stim, helm, voice])
blade = Item("Arc Blade", "sword", 60, "Cuts bulkhead", "", false, "counter", "", "rare")
stim = Item("Stim Canister", "potion", 25, "Restores 4 HP", "", false, "counter")
helm = Item("Vac Helm", "helmet", 70, "Rated for vacuum", "", false, "counter", "", "fine")
voice = Say("Quartermaster", "Requisition is open. Credits only.", "storyteller")
"""

var scene: AdventureScene
var out := OS.get_environment("SHOT_OUT") if OS.get_environment("SHOT_OUT") != "" else "res://docs/shots/"
var wanted: Array[String] = []


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args(): wanted.append(arg)
	call_deferred("_run")


func _want(name: String) -> bool:
	return wanted.is_empty() or wanted.has(name)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	scene = (load("res://examples/adventure/adventure.tscn") as PackedScene).instantiate() as AdventureScene
	scene.force_replay = true
	scene.auto_begin = false
	root.add_child(scene)
	await create_timer(0.8).timeout
	scene.view.set_theme("scifi", false)
	await _settle(0.3)
	if _want("map"):
		await _stage(MAP, "table", 1.0, 1.8)
		await _snap("theme-scifi-map.png")
	if _want("ambush"):
		await _stage(AMBUSH, "enemy_floor", 1.0, 1.2)
		await _roll("die")
		await _snap("theme-scifi-ambush.png")
	if _want("dead"):
		if not _want("ambush"):
			await _stage(AMBUSH, "enemy_floor", 1.0, 1.2)
			await _roll("die")
		# a hit on the warden, and the crawler's projection glitches out
		scene.view.set_program(AMBUSH.replace("12, 16", "9, 16").replace("7, 9", "0, 9"))
		if OS.get_environment("GLITCH_AT").is_valid_float():
			await _settle(float(OS.get_environment("GLITCH_AT")))
			await _snap("theme-scifi-glitch.png")
		await _settle(1.4)
		await _snap("theme-scifi-dead.png")
	if _want("loot"):
		await _stage(LOOT, "loot_spot", 1.0, 1.4)
		await _snap("theme-scifi-loot.png")
	if _want("shop"):
		await _stage(SHOP, "counter", 1.0, 1.4)
		# the buy prompt is part of the look: aim at the stim
		var stim := scene.view.statement_node("stim")
		if stim != null: scene.view.interactor.focus_part(stim)
		await _settle(0.5)
		await _snap("theme-scifi-shop.png")
		scene.view.interactor.focus_part(null)
	if _want("edit"):
		await _stage(AMBUSH, "enemy_floor", 1.0, 1.4)
		scene.cam_target += scene.camera.global_basis.x * 0.42
		_open_editor("warden")
		await _settle(1.2)
		scene._edit_overlay.inspector._set_param("hp", 9)
		await _settle(0.8)
		await _snap("theme-scifi-edit.png")
		scene._edit_overlay.close_inspector()
	if wanted.has("chrome"):
		# review frame only (never written by a plain run): the free prompt and the stream x-ray
		await _stage(AMBUSH, "enemy_floor", 1.0, 1.2)
		scene._xray.set_active(true)
		scene._open_free_prompt()
		await _settle(0.8)
		await _snap("theme-scifi-chrome.png")
		scene._prompt_panel.hide()
		scene._xray.set_active(false)
	if wanted.has("deck"):
		# review frame only: pulled back so the command deck behind the table is in view
		await _stage(AMBUSH, "table", 1.0, 1.6)
		scene.cam_dist = 6.5
		scene.cam_pitch = 20.0
		await _settle(1.2)
		await _snap("theme-scifi-deck.png")
	if _want("switch"):
		# live switch: an ambush rendered in the dungeon, then the holo-table projects over it
		scene.view.set_theme("dungeon", false)
		await _stage(SWITCH, "enemy_floor", 1.0, 2.0)
		scene.view.set_theme("scifi", true)
		await _settle(float(OS.get_environment("SWITCH_AT")) if OS.get_environment("SWITCH_AT").is_valid_float() else 0.62)
		await _snap("theme-switch-scifi.png")
		if wanted.has("switch"):
			# review frames only: the landed look, and the way back to the dungeon
			await _settle(1.6)
			await _snap("theme-scifi-after-switch.png")
			scene.view.set_theme("dungeon", true)
			await _settle(0.3)
			await _snap("theme-scifi-to-dungeon.png")
	quit()


func _stage(program: String, pose: String, zoom: float, wait: float) -> void:
	scene.view.reset()
	scene.view.set_program(program)
	scene.view.interactor.set_physics_process(false)
	scene.view.interactor.focus_part(null)
	scene.focus_on(pose, {"zoom": zoom})
	await _settle(wait)


func _roll(statement_id: String) -> void:
	var die := scene.view.statement_node(statement_id)
	if die != null and die.has_method("_activate"):
		die.call("_activate")
		await _settle(3.6)


func _open_editor(statement_id: String) -> void:
	var part := scene.view.statement_node(statement_id)
	if part == null: return
	scene.view.interactor.set_physics_process(false)
	scene.view.interactor.focus_part(part)
	scene._edit_overlay.open_focused()


func _settle(seconds: float) -> void:
	await create_timer(seconds).timeout
	await process_frame


func _snap(file_name: String) -> void:
	await process_frame
	await process_frame
	var image := root.get_texture().get_image()
	if image.get_width() != 1280:
		image.resize(1280, roundi(1280.0 * image.get_height() / image.get_width()), Image.INTERPOLATE_LANCZOS)
	image.save_png(out + file_name)
	print("shot: " + file_name)

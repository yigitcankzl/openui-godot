extends SceneTree

var scene: AdventureScene
var out := OS.get_environment("SHOT_OUT") if OS.get_environment("SHOT_OUT") != "" else "res://docs/shots/"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	scene = (load("res://examples/adventure/adventure.tscn") as PackedScene).instantiate() as AdventureScene
	scene.force_replay = true
	scene.auto_begin = false
	root.add_child(scene)
	await create_timer(1.0).timeout
	scene.view.set_theme("scifi", false)
	await _settle(0.3)
	var map_program := """
root = Area([map, voice])
map = MapTable([{id: "gate", name: "Relay Spire", x: 0, y: 0.5, kind: "tower"}, {id: "hydro", name: "Hydro Deck", x: 1.3, y: 0.1, kind: "tree"}, {id: "vault", name: "Cold Vault", x: 2.3, y: 1.0, kind: "cave"}], [["gate", "hydro"], ["hydro", "vault"]], "hydro", "", "table")
voice = Say("Storyteller", "Three decks between us and the vault. Pick a route.", "storyteller")
"""
	scene.view.set_program(map_program)
	scene.focus_on("table", {"zoom": 1.15})
	await _settle(1.2)
	await _snap("theme-scifi-map.png")

	scene.view.set_program(map_program.replace("voice]", "north, east, south, voice]") + """
north = ChoiceCard("Relay Spire", "Long climb. Clear comms at the top.", "star", {kind: "travel", node: "gate"}, "card_row")
east = ChoiceCard("Hydro Deck", "Warm, wet, and someone left the lights on.", "sun", {kind: "travel", node: "hydro"}, "card_row")
south = ChoiceCard("Cold Vault", "Shortest route. Nobody came back.", "eye", {kind: "travel", node: "vault"}, "card_row")
""")
	scene.focus_on("card_row", {"zoom": 1.15})
	await _settle(1.4)
	await _snap("theme-scifi-cards.png")

	scene.view.set_program("""
root = Area([brief, comms])
brief = Note("Keep the Lights On", "Reroute power through the hydro deck before the next shift. Do not open the cold vault.", "40 credits", "Hard", {kind: "accept_quest", id: "lights"}, "table")
comms = Say("Quartermaster", "Sign for it and the credits are yours.", "")
""")
	scene.focus_on("table", {"zoom": 1.15})
	await _settle(1.4)
	await _snap("theme-scifi-note.png")

	scene.view.set_program("""
root = Area([warden, scout, die, voice])
warden = Enemy("Marsh Warden", "skeleton_mage", 12, 16, "", "enemy_floor")
scout = Enemy("Hull Crawler", "skeleton_rogue", 7, 9, "", "enemy_floor")
die = Dice("d20", 1, "", 42, "dice_tray")
voice = Say("Storyteller", "Two contacts on the deck. They saw us first.", "storyteller")
""")
	scene.focus_on("enemy_floor", {"zoom": 1.2})
	await _settle(1.1)
	var die := scene.view.statement_node("die")
	if die != null and die.has_method("_activate"):
		die.call("_activate")
		await _settle(3.6)
	await _snap("theme-scifi-ambush.png")
	# a hit, then the scout's projection glitches out
	scene.view.set_program("""
root = Area([warden, scout, die, voice])
warden = Enemy("Marsh Warden", "skeleton_mage", 9, 16, "", "enemy_floor")
scout = Enemy("Hull Crawler", "skeleton_rogue", 0, 9, "", "enemy_floor")
die = Dice("d20", 1, "", 42, "dice_tray")
voice = Say("Storyteller", "Two contacts on the deck. They saw us first.", "storyteller")
""")
	await _settle(float(OS.get_environment("GLITCH_AT")) if OS.get_environment("GLITCH_AT") != "" else 0.2)
	await _snap("theme-scifi-glitch.png")
	await _settle(1.2)
	await _snap("theme-scifi-dead.png")

	scene.view.set_program("""
root = Area([relic, coins, voice])
relic = Item("Xeno Shard", "relic", 0, "Still warm from the reactor", "", false, "loot_spot")
coins = CoinPile(48, "loot_spot")
voice = Say("Storyteller", "Vault open. Take the shard and the chits.", "storyteller")
""")
	scene.focus_on("loot_spot", {"zoom": 1.15})
	await _settle(1.1)
	await _snap("theme-scifi-loot.png")

	scene.view.set_program("""
root = Area([blade, potion, helmet, tag, voice])
tag = PriceTag("Quartermaster", 0)
blade = Item("Arc Blade", "sword", 60, "Cuts bulkhead", "", false, "counter")
potion = Item("Stim Canister", "potion", 25, "Restores 4 HP", "", false, "counter")
helmet = Item("Vac Helm", "helmet", 70, "Rated for vacuum", "", false, "counter")
voice = Say("Quartermaster", "Requisition is open. Credits only.", "storyteller")
""")
	scene.focus_on("table", {"zoom": 1.2})
	await _settle(1.1)
	await _snap("theme-scifi-shop.png")

	scene.view.set_program("root = Area([warden])\nwarden = Enemy(\"Marsh Warden\", \"skeleton_mage\", 12, 16, \"\", \"enemy_floor\")")
	scene.focus_on("enemy_floor", {"zoom": 1.2})
	await _settle(0.8)
	var warden := scene.view.statement_node("warden")
	if warden != null:
		scene.view.interactor.focus_part(warden)
		scene._edit_overlay.open_focused()
		await _settle(0.8)
	await _snap("theme-scifi-edit.png")
	scene._edit_overlay.close_inspector()

	# live switch: an ambush rendered in the dungeon, then the holo-table projects over it
	scene.view.set_theme("dungeon", false)
	scene.view.set_program("""
root = Area([warden, scout, die, voice])
warden = Enemy("Marsh Warden", "skeleton_mage", 12, 16, "", "enemy_floor")
scout = Enemy("Moss Dragon", "moss_dragon", 7, 9, "", "enemy_floor")
die = Dice("d20", 1, "", 42, "dice_tray")
voice = Say("Storyteller", "Two contacts on the deck. They saw us first.", "storyteller")
""")
	scene.focus_on("enemy_floor", {"zoom": 1.2})
	await _settle(1.6)
	scene.view.set_theme("scifi", true)
	await _settle(float(OS.get_environment("SWITCH_AT")) if OS.get_environment("SWITCH_AT") != "" else 0.3)
	await _snap("theme-switch-scifi.png")
	await _settle(1.4)
	await _snap("theme-scifi-after-switch.png")
	# and back: the projections scan out while the room returns
	scene.view.set_theme("dungeon", true)
	await _settle(0.12)
	await _snap("theme-scifi-to-dungeon.png")
	await _settle(1.4)
	await _snap("theme-scifi-back-in-dungeon.png")
	quit()


func _settle(seconds: float) -> void:
	await create_timer(seconds).timeout
	await process_frame


func _snap(file_name: String) -> void:
	await process_frame
	var image := root.get_texture().get_image()
	if image.get_width() != 1280:
		image.resize(1280, roundi(1280.0 * image.get_height() / image.get_width()), Image.INTERPOLATE_LANCZOS)
	image.save_png(out + file_name)
	print("shot: " + file_name)

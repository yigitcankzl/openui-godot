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
	scene.view.set_theme("paper", false)
	await _settle(0.3)
	var map_program := """
root = Area([map, voice])
map = MapTable([{id: "gate", name: "Ash Gate", x: 0, y: 0.5, kind: "tower"}, {id: "marsh", name: "Blackfen", x: 1.3, y: 0.1, kind: "tree"}, {id: "vault", name: "Salt Vault", x: 2.3, y: 1.0, kind: "cave"}], [["gate", "marsh"], ["marsh", "vault"]], "marsh", "", "table")
voice = Say("Storyteller", "The road narrows where the lanterns go dark.", "storyteller")
"""
	scene.view.set_program(map_program)
	scene.focus_on("table", {"zoom": 1.15})
	await _settle(1.2)
	await _snap("theme-paper-map.png")

	scene.view.set_program("""
root = Area([warden, scout, die, voice])
warden = Enemy("Marsh Warden", "skeleton_mage", 12, 16, "", "enemy_floor")
scout = Enemy("Fen Scout", "skeleton_rogue", 7, 9, "", "enemy_floor")
die = Dice("d20", 1, "", 42, "dice_tray")
voice = Say("Storyteller", "Bone in the reeds. The ambush has already begun.", "storyteller")
""")
	scene.focus_on("enemy_floor", {"zoom": 1.2})
	await _settle(1.1)
	await _snap("theme-paper-ambush.png")

	scene.view.set_program("""
root = Area([relic, coins, voice])
relic = Item("Moonlit Relic", "relic", 0, "A cold key from the drowned vault", "", false, "loot_spot")
coins = CoinPile(48, "loot_spot")
voice = Say("Storyteller", "The vault is open. Take what the dark kept safe.", "storyteller")
""")
	scene.focus_on("loot_spot", {"zoom": 1.15})
	await _settle(1.1)
	await _snap("theme-paper-loot.png")

	scene.view.set_program("""
root = Area([blade, potion, helmet, tag, voice])
tag = PriceTag("Roadside stock", 0)
blade = Item("Ash Blade", "sword", 60, "Balanced steel", "", false, "counter")
potion = Item("Cinder Tonic", "potion", 25, "Restores 4 HP", "", false, "counter")
helmet = Item("Steel Helmet", "helmet", 70, "A proper helm", "", false, "counter")
voice = Say("Brom", "Good steel, clearly labeled. Pick your upgrade.", "storyteller")
""")
	scene.focus_on("table", {"zoom": 1.2})
	await _settle(1.1)
	await _snap("theme-paper-shop.png")

	scene.view.set_program("root = Area([warden])\nwarden = Enemy(\"Marsh Warden\", \"skeleton_mage\", 12, 16, \"\", \"enemy_floor\")")
	scene.focus_on("enemy_floor", {"zoom": 1.2})
	await _settle(0.8)
	var warden := scene.view.statement_node("warden")
	if warden != null:
		scene.view.interactor.focus_part(warden)
		scene._edit_overlay.open_focused()
		await _settle(0.8)
	await _snap("theme-paper-edit.png")
	scene._edit_overlay.close_inspector()

	# live switch: an ambush rendered in the dungeon, then the book folds up over it
	scene.view.set_theme("dungeon", false)
	scene.view.set_program("""
root = Area([warden, scout, die, voice])
warden = Enemy("Marsh Warden", "skeleton_mage", 12, 16, "", "enemy_floor")
scout = Enemy("Moss Dragon", "moss_dragon", 7, 9, "", "enemy_floor")
die = Dice("d20", 1, "", 42, "dice_tray")
voice = Say("Storyteller", "Bone in the reeds. The ambush has already begun.", "storyteller")
""")
	scene.focus_on("enemy_floor", {"zoom": 1.2})
	await _settle(1.6)
	scene.view.set_theme("paper", true)
	await _settle(float(OS.get_environment("SWITCH_AT")) if OS.get_environment("SWITCH_AT") != "" else 0.14)
	await _snap("theme-switch-paper.png")
	await _settle(1.4)
	await _snap("theme-paper-after-switch.png")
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

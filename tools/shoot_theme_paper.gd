extends SceneTree

## Paper theme proof shots for docs/shots/. Run under Xvfb with Forward+ (Vulkan):
##   xvfb-run -a -s "-screen 0 1280x720x24" $GODOT --rendering-method forward_plus \
##     --fixed-fps 30 --resolution 1280x720 --path . -s tools/shoot_theme_paper.gd [-- map ambush loot shop edit switch]
## SHOT_OUT=/tmp/x/ writes somewhere else; SWITCH_AT=<seconds> picks the mid-transition frame.

const MAP := """
root = Area([map, old_keep, river, mist_cave, voice])
map = MapTable([{id: "tavern", name: "Gilded Mug", x: 0, y: 0.9, kind: "city"}, {id: "pine_road", name: "Pine Road", x: 1.0, y: 0.1, kind: "tree"}, {id: "old_keep", name: "Old Keep", x: 2.2, y: 0.8, kind: "tower"}, {id: "mist_cave", name: "Mist Cave", x: 3.4, y: 0.0, kind: "cave"}, {id: "standing_stones", name: "Standing Stones", x: 3.8, y: 1.3, kind: "stone"}, {id: "millbrook", name: "Millbrook", x: 1.4, y: 1.6, kind: "city"}], [["tavern", "pine_road"], ["pine_road", "old_keep"], ["old_keep", "mist_cave"], ["old_keep", "standing_stones"], ["tavern", "millbrook"], ["millbrook", "old_keep"]], "tavern", {kind: "travel", node: "old_keep"}, "table")
old_keep = ChoiceCard("Old Keep", "A ruined road. Something waits inside.", "moon", {kind: "travel", node: "old_keep"}, "card_row")
river = ChoiceCard("River Road", "Safe water, slow miles, quiet campfires.", "sun", {kind: "travel", node: "river"}, "card_row")
mist_cave = ChoiceCard("Mist Cave", "A shortcut through the dark.", "eye", {kind: "travel", node: "mist_cave"}, "card_row")
voice = Say("Storyteller", "Three roads wait beneath your hand. Which one calls?", "storyteller")
"""
const AMBUSH := """
root = Area([bailiff, cutter, die, voice])
bailiff = Enemy("Drowned Bailiff", "skeleton_mage", 12, 16, "", "enemy_floor", 1, 3)
cutter = Enemy("Reed Cutter", "skeleton_rogue", 7, 9, "", "enemy_floor", 1, 2)
die = Dice("d20", 1, "", 42, "dice_tray")
voice = Say("Storyteller", "Two of the drowned. They want the toll.", "storyteller")
"""
const SWITCH := """
root = Area([bailiff, dragon, die, voice])
bailiff = Enemy("Drowned Bailiff", "skeleton_mage", 12, 16, "", "enemy_floor", 1, 3)
dragon = Enemy("Moss Dragon", "moss_dragon", 7, 9, "", "enemy_floor", 1, 2)
die = Dice("d20", 1, "", 42, "dice_tray")
voice = Say("Storyteller", "Two of the drowned, and something older in the reeds.", "storyteller")
"""
const LOOT := """
root = Area([relic, coins, voice])
relic = Item("Bell Clapper", "relic", 0, "Brass from the drowned bell", "", false, "loot_spot")
coins = CoinPile(48, "loot_spot")
voice = Say("Storyteller", "The vault gives up its bell. Take it.", "storyteller")
"""
const SHOP := """
root = Area([blade, tonic, helm, voice])
blade = Item("Fen Blade", "sword", 60, "Balanced steel", "", false, "counter", "", "rare")
tonic = Item("Lamp Tonic", "potion", 25, "Restores 4 HP", "", false, "counter")
helm = Item("Bailiff's Helm", "helmet", 70, "Dented, honest", "", false, "counter", "", "fine")
voice = Say("Brom", "Steel, a tonic, a helm. Coin first.", "storyteller")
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
	scene.view.set_theme("paper", false)
	await _settle(0.3)
	if _want("map"):
		await _stage(MAP, "table", 1.0, 1.6)
		await _snap("theme-paper-map.png")
	if _want("ambush"):
		await _stage(AMBUSH, "enemy_floor", 1.0, 1.6)
		await _snap("theme-paper-ambush.png")
	if _want("loot"):
		await _stage(LOOT, "loot_spot", 1.0, 1.4)
		await _snap("theme-paper-loot.png")
	if _want("shop"):
		await _stage(SHOP, "counter", 1.0, 1.4)
		# the buy prompt is part of the look: aim at the tonic
		var tonic := scene.view.statement_node("tonic")
		if tonic != null: scene.view.interactor.focus_part(tonic)
		await _settle(0.4)
		await _snap("theme-paper-shop.png")
		scene.view.interactor.focus_part(null)
	if _want("edit"):
		await _stage(AMBUSH, "enemy_floor", 1.0, 1.4)
		scene.cam_target += scene.camera.global_basis.x * 0.42
		_open_editor("bailiff")
		await _settle(0.9)
		scene._edit_overlay.inspector._set_param("hp", 9)
		await _settle(0.8)
		await _snap("theme-paper-edit.png")
		scene._edit_overlay.close_inspector()
	if wanted.has("chrome"):
		# review frame only (never written by a plain run): the free prompt and the stream x-ray
		await _stage(AMBUSH, "enemy_floor", 1.0, 1.2)
		scene._xray.set_active(true)
		scene._open_free_prompt()
		await _settle(0.8)
		await _snap("theme-paper-chrome.png")
		scene._prompt_panel.hide()
		scene._xray.set_active(false)
	if _want("switch"):
		# live switch: an ambush rendered in the dungeon, then the parts fold into the book
		scene.view.set_theme("dungeon", false)
		await _stage(SWITCH, "enemy_floor", 1.0, 2.0)
		scene.view.set_theme("paper", true)
		await _settle(float(OS.get_environment("SWITCH_AT")) if OS.get_environment("SWITCH_AT").is_valid_float() else 0.33)
		await _snap("theme-switch-paper.png")
		await _settle(1.6)
		await _snap("theme-paper-after-switch.png")
	quit()


func _stage(program: String, pose: String, zoom: float, wait: float) -> void:
	scene.view.reset()
	scene.view.set_program(program)
	scene.view.interactor.set_physics_process(false)
	scene.view.interactor.focus_part(null)
	scene.focus_on(pose, {"zoom": zoom})
	await _settle(wait)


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

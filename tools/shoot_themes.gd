extends SceneTree

## One OpenUI Lang program, every theme. The model writes WHAT (the programs below, byte for
## byte the same in every theme); the theme decides HOW. Run once per theme under Xvfb with
## Forward+ (Vulkan):
##   xvfb-run -a -s "-screen 0 1280x720x24" nice -n 10 $GODOT --rendering-method forward_plus \
##     --fixed-fps 30 --resolution 1280x720 --path . -s tools/shoot_themes.gd -- theme=paper [map ambush loot shop edit switch]
## Writes docs/shots/theme-<id>-<shot>.png. "switch" animates into <id> from the theme before it
## in SWITCH_FROM on the ambush program: theme-switch-<id>-mid.png (MID_AT=<seconds> overrides the
## default moment) and theme-switch-<id>-after.png once it has settled. Extra shots, only when
## asked for: "dead" (theme-<id>-dead.png: a hit on the bailiff, the cutter falls) and "sweep"
## (switch frames every 0.1 s, for picking the mid-switch moment). SHOT_OUT=/tmp/x/ writes elsewhere.
##
## These programs are hand-authored (no model wrote them), so the mode chip says PREVIEW.

const MAP := """
root = Area([map, keep, sign, old_keep, river, mist_cave, voice])
map = MapTable([{id: "tavern", name: "Gilded Mug", x: 0, y: 0.9, kind: "city"}, {id: "pine_road", name: "Pine Road", x: 1.0, y: 0.1, kind: "tree"}, {id: "old_keep", name: "Old Keep", x: 2.2, y: 0.8, kind: "tower"}, {id: "mist_cave", name: "Mist Cave", x: 3.4, y: 0.0, kind: "cave"}, {id: "standing_stones", name: "Standing Stones", x: 3.8, y: 1.3, kind: "stone"}, {id: "millbrook", name: "Millbrook", x: 1.4, y: 1.6, kind: "city"}], [["tavern", "pine_road"], ["pine_road", "old_keep"], ["old_keep", "mist_cave"], ["old_keep", "standing_stones"], ["tavern", "millbrook"], ["millbrook", "old_keep"]], "tavern", {kind: "travel", node: "old_keep"}, "table")
keep = Prop("tower", "Old Keep")
sign = Prop("signpost")
old_keep = ChoiceCard("Old Keep", "A ruined road. Something waits inside.", "moon", {kind: "travel", node: "old_keep"}, "card_row")
river = ChoiceCard("River Road", "Safe water, slow miles, quiet campfires.", "sun", {kind: "travel", node: "river"}, "card_row")
mist_cave = ChoiceCard("Mist Cave", "A shortcut through the dark.", "eye", {kind: "travel", node: "mist_cave"}, "card_row")
voice = Say("Storyteller", "Three roads wait beneath your hand. Which one calls?", "storyteller")
"""
const AMBUSH := """
root = Area([bridge, river, reeds, rock, bailiff, cutter, die, voice])
bridge = Prop("bridge", "Toll Bridge")
river = Prop("river")
reeds = Prop("tree")
rock = Prop("rock")
bailiff = Enemy("Drowned Bailiff", "skeleton_mage", 12, 16, "", "enemy_floor", 1, 3)
cutter = Enemy("Reed Cutter", "skeleton_rogue", 7, 9, "", "enemy_floor", 1, 2)
die = Dice("d20", 1, "", 42, "dice_tray")
voice = Say("Storyteller", "Two of the drowned. They want the toll.", "storyteller")
"""
const LOOT := """
root = Area([ruin, statue, relic, coins, voice])
ruin = Prop("wall_ruin")
statue = Prop("statue", "Drowned King")
relic = Item("Bell Clapper", "relic", 0, "Brass from the drowned bell", "", false, "loot_spot")
coins = CoinPile(48, "loot_spot")
voice = Say("Storyteller", "The vault gives up its bell. Take it.", "storyteller")
"""
const SHOP := """
root = Area([stall, barrels, crates, blade, tonic, helm, voice])
stall = Prop("tent", "Brom's Stall")
barrels = Prop("barrel")
crates = Prop("crate")
blade = Item("Fen Blade", "sword", 60, "Balanced steel", "", false, "counter", "", "rare")
tonic = Item("Lamp Tonic", "potion", 25, "Restores 4 HP", "", false, "counter")
helm = Item("Bailiff's Helm", "helmet", 70, "Dented, honest", "", false, "counter", "", "fine")
voice = Say("Brom", "Steel, a tonic, a helm. Coin first.", "storyteller")
"""

## Each theme is switched into from the one before it: dungeon → paper → sci-fi → dungeon.
const SWITCH_FROM := {"paper": "dungeon", "scifi": "paper", "dungeon": "scifi"}
## Seconds after the switch where the transition reads as a transition (picked from sweeps:
## a sweep frame lands later than its name says, each snapshot costs a few frames).
const MID_AT := {"paper": 0.5, "scifi": 0.65, "dungeon": 0.5}

var scene: AdventureScene
var out := OS.get_environment("SHOT_OUT") if OS.get_environment("SHOT_OUT") != "" else "res://docs/shots/"
var theme_id := "paper"
var wanted: Array[String] = []


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("theme="): theme_id = arg.substr(6)
		else: wanted.append(arg)
	call_deferred("_run")


func _want(name: String) -> bool:
	return wanted.has(name) if name in ["dead", "sweep"] else (wanted.is_empty() or wanted.has(name))


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	scene = (load("res://examples/adventure/adventure.tscn") as PackedScene).instantiate() as AdventureScene
	scene.force_replay = true
	scene.auto_begin = false
	scene.start_theme = theme_id
	root.add_child(scene)
	await create_timer(0.8).timeout
	scene.set_program_source("preview")
	scene.view.set_theme(theme_id, false)
	await _settle(0.4)
	var prefix := "theme-%s-" % theme_id
	if _want("map"):
		await _stage(MAP, "table", 1.8, 1.25)
		await _snap(prefix + "map.png")
	if _want("ambush"):
		await _stage(AMBUSH, "enemy_floor", 1.4, 1.15)
		await _roll("die")
		await _snap(prefix + "ambush.png")
	if _want("dead"):
		await _stage(AMBUSH, "enemy_floor", 1.4)
		await _roll("die")
		scene.view.set_program(AMBUSH.replace("12, 16", "9, 16").replace("7, 9", "0, 9"))
		await _settle(1.6)
		await _snap(prefix + "dead.png")
	if _want("loot"):
		await _stage(LOOT, "loot_spot", 1.6)
		await _snap(prefix + "loot.png")
	if _want("shop"):
		await _stage(SHOP, "counter", 1.6)
		# the buy prompt is part of the look (and of the theme's lexicon): aim at the tonic
		var tonic := scene.view.statement_node("tonic")
		if tonic != null: scene.view.interactor.focus_part(tonic)
		await _settle(0.5)
		await _snap(prefix + "shop.png")
		scene.view.interactor.focus_part(null)
	if _want("edit"):
		await _stage(AMBUSH, "enemy_floor", 1.4)
		# make room for the panel: the dungeon's free camera sits closer than the locked themed ones
		scene.cam_target += scene.camera.global_basis.x * (0.3 if theme_id == "dungeon" else 0.42)
		var part := scene.view.statement_node("bailiff")
		if part != null:
			scene.view.interactor.focus_part(part)
			scene._edit_overlay.open_focused()
		await _settle(1.2)
		scene._edit_overlay.inspector._set_param("hp", 9)
		await _settle(0.8)
		await _snap(prefix + "edit.png")
		scene._edit_overlay.close_inspector()
	if _want("switch") or _want("sweep"):
		await _switch(str(SWITCH_FROM.get(theme_id, "dungeon")))
	quit()


## The ambush in `from`, then an animated switch into this run's theme.
func _switch(from: String) -> void:
	scene.view.set_theme(from, false)
	await _settle(0.4)
	await _stage(AMBUSH, "enemy_floor", 2.0)
	scene.view.set_theme(theme_id, true)
	var length := scene.view.theme_transition_length()
	var name := "theme-switch-%s-" % theme_id
	if _want("sweep"):
		var t := 0.0
		while t < length + 0.6:
			await _settle(0.1)
			t += 0.1
			await _snap(name + "sweep-%02d.png" % roundi(t * 10.0))
	else:
		var env := OS.get_environment("MID_AT")
		var mid := float(env) if env.is_valid_float() else float(MID_AT.get(theme_id, 0.5))
		await _settle(mid)
		await _snap(name + "mid.png")
		await _settle(maxf(length - mid, 0.0) + 1.6)
	await _snap(name + "after.png")


## zoom only reaches the dungeon's free camera; paper and sci-fi lock their own framing.
func _stage(program: String, pose: String, wait: float, zoom := 1.0) -> void:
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

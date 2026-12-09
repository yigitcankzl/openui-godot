extends SceneTree

## Theme proof shots for docs/shots/. Run under Xvfb with Forward+ (Vulkan):
##   xvfb-run -a -s "-screen 0 1280x720x24" $GODOT --rendering-method forward_plus \
##     --fixed-fps 30 --resolution 1280x720 --path . -s tools/shoot_theme_dungeon.gd [-- map ambush loot shop switch edit item]
## Optional: -- theme=<id> to switch target for the midway shot (default: first other installed theme).

const MAP := """
root = Area([map, voice])
map = MapTable([{id: "gate", name: "Ash Gate", x: 0, y: 0.55, kind: "tower"}, {id: "fen", name: "Blackfen", x: 1.25, y: 0.05, kind: "tree"}, {id: "vault", name: "Salt Vault", x: 2.3, y: 0.95, kind: "cave"}], [["gate", "fen"], ["fen", "vault"]], "fen", "", "table")
voice = Say("Storyteller", "Past the toll gate the lanterns stop.", "storyteller")
"""
const AMBUSH := """
root = Area([bailiff, cutter, die, voice])
bailiff = Enemy("Drowned Bailiff", "skeleton_mage", 12, 16, "", "enemy_floor", 1, 3)
cutter = Enemy("Reed Cutter", "skeleton_rogue", 7, 9, "", "enemy_floor", 1, 2)
die = Dice("d20", 1, "", 42, "dice_tray")
voice = Say("Storyteller", "Two of the drowned. They want the toll.", "storyteller")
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
var out := "res://docs/shots/"
var wanted: Array[String] = []
var switch_target := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("theme="): switch_target = arg.substr(6)
		else: wanted.append(arg)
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
	if _want("map"):
		await _stage(MAP, "table", 1.0, 1.6)
		await _snap("theme-dungeon-map.png")
	if _want("ambush"):
		await _stage(AMBUSH, "enemy_floor", 1.0, 2.2)
		await _snap("theme-dungeon-ambush.png")
	if _want("loot"):
		await _stage(LOOT, "loot_spot", 1.0, 1.8)
		await _snap("theme-dungeon-loot.png")
	if _want("shop"):
		await _stage(SHOP, "counter", 1.0, 1.8)
		await _snap("theme-dungeon-shop.png")
	if _want("edit"):
		await _stage(AMBUSH, "enemy_floor", 1.15, 2.0)
		_make_room_for_panel(0.3)
		_open_editor("bailiff")
		await _settle(0.9)
		scene._edit_overlay.inspector._set_param("hp", 9)  # show a live edit: bar drops, argument lights up
		await _settle(0.8)
		await _snap("edit-panel-dungeon.png")
		scene._edit_overlay.close_inspector()
	if _want("item"):
		await _stage(SHOP, "counter", 1.35, 1.8)
		_make_room_for_panel(0.3)
		_open_editor("blade")
		await _settle(0.9)
		scene._edit_overlay.inspector._set_param("price", 75)
		await _settle(0.8)
		await _snap("edit-panel-item.png")
		scene._edit_overlay.close_inspector()
	if _want("switch"):
		await _stage(AMBUSH, "enemy_floor", 1.0, 2.2)
		var target := switch_target
		if target.is_empty():
			for id in scene.view.available_themes():
				if id != scene.view.current_theme().id:
					target = id
					break
		if target.is_empty():
			push_warning("no second theme installed; midway shot skipped")
		else:
			# Run with --fixed-fps so shader-compile hitches cannot skip the tween ahead.
			scene.view.set_theme(target, true)
			await _settle(float(OS.get_environment("MIDWAY_AT")) if OS.get_environment("MIDWAY_AT").is_valid_float() else 0.45)
			await _snap("theme-switch-midway.png")
			await _settle(1.4)
			# Kept out of docs/: a reference frame for the review, not a deliverable.
			root.get_texture().get_image().save_png("/tmp/theme-switch-after.png")
	quit()


func _stage(program: String, pose: String, zoom: float, wait: float) -> void:
	scene.view.reset()
	scene.view.set_program(program)
	scene.view.interactor.set_physics_process(false)
	scene.view.interactor.focus_part(null)
	scene.focus_on(pose, {"zoom": zoom})
	await _settle(wait)


## Slides the framing so the subject sits left of the inspector panel.
func _make_room_for_panel(amount: float) -> void:
	scene.cam_target += scene.camera.global_basis.x * amount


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

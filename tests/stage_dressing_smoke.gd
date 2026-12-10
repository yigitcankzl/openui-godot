extends SceneTree

## Stage dressing (dungeon tavern corner, paper desk and pop-ups, sci-fi bezel and deck) on the
## adventure host: every theme brings its own set, a switch leaves nothing of the old one
## behind (ember, a data-only theme, gets none), dressing never stands between the camera and
## a gameplay anchor, and a bake keeps only the active theme's set as a script-free "Stage".

const WORLD_BAKER := preload("res://addons/openui/world3d/openui_world_baker.gd")
const AMBUSH := """
root = Area([bailiff, cutter, die, voice])
bailiff = Enemy("Drowned Bailiff", "skeleton_mage", 12, 16, "", "enemy_floor", 1, 3)
cutter = Enemy("Reed Cutter", "skeleton_rogue", 7, 9, "", "enemy_floor", 1, 2)
die = Dice("d20", 1, "", 42, "dice_tray")
voice = Say("Storyteller", "Two of the drowned. They want the toll.", "storyteller")
"""
## Set node -> pieces that must be in it while its theme is active.
const SETS := {
	"dungeon": ["DungeonStage/DungeonSet", ["GameMasterCorner", "DiceTower", "MatMarks", "CandleBench", "HangingLantern"]],
	"paper": ["PaperStage/PaperSet", ["PopUpScenery", "DeskThings", "Ribbon", "SpineHead"]],
	"scifi": ["ScifiStage/ScifiSet", ["ConsoleBezel", "HoloEmitterLeft", "RimReadout", "DeckSilhouettes"]],
}
const ANCHORS := ["card_row", "enemy_floor", "dice_tray", "loot_spot", "counter"]

var _failure := ""
var _sightlines := 0
var scene: AdventureScene


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	scene = (load("res://examples/adventure/adventure.tscn") as PackedScene).instantiate() as AdventureScene
	scene.force_replay = true
	scene.auto_begin = false
	scene.start_theme = "dungeon"
	root.add_child(scene)
	await process_frame
	await process_frame
	scene.view.set_program(AMBUSH)
	var first_count := -1
	for id in ["dungeon", "paper", "scifi", "ember", "dungeon", "scifi", "paper", "dungeon"]:
		scene.view.set_theme(id, false)
		await process_frame
		await process_frame
		for other in SETS:
			var count := _live_children(str(SETS[other][0]))
			if other == id:
				_check(count > 0, "%s: its set is empty" % id)
				for piece in SETS[other][1]:
					_check(_set_node(str(SETS[other][0])).find_child(str(piece), true, false) != null, "%s: no %s in the set" % [id, piece])
			else:
				_check(count == 0, "%s: %d pieces of the %s set left behind" % [id, count, other])
		if id == "dungeon":
			var now := _live_children(str(SETS.dungeon[0]))
			if first_count < 0: first_count = now
			_check(now == first_count, "dungeon set grew on re-dress: %d -> %d" % [first_count, now])
		if SETS.has(id):
			await _check_clear_view(id)
	for id in ["dungeon", "scifi"]:
		scene.view.set_theme(id, false)
		await process_frame
		await process_frame
		_check_bake(id)
	_check(_sightlines > 100, "only %d sight lines checked" % _sightlines)
	print("stage dressing smoke: %s" % ("OK (dungeon, paper and sci-fi sets come and go with their theme, ember bare, %d sight lines to anchors clear, bake keeps the active set)" % _sightlines if _failure.is_empty() else "FAIL " + _failure))
	scene.queue_free()
	await process_frame
	quit(0 if _failure.is_empty() else 1)


func _set_node(path: String) -> Node:
	return scene.get_node_or_null(path)


func _live_children(path: String) -> int:
	var node := _set_node(path)
	if node == null: return 0
	var count := 0
	for child in node.get_children():
		if not child.is_queued_for_deletion(): count += 1
	return count


## From the camera pose the theme uses for each anchor, the line of sight to points standing
## above the anchor must not pass through any piece of the dressing.
func _check_clear_view(id: String) -> void:
	var set := _set_node(str(SETS[id][0]))
	var boxes: Array[AABB] = []
	for mesh in set.find_children("*", "MeshInstance3D", true, false):
		var m := mesh as MeshInstance3D
		if m.mesh == null or m.is_queued_for_deletion() or not m.is_visible_in_tree(): continue
		boxes.append(m.global_transform * m.get_aabb())
	for anchor_name in ANCHORS:
		var anchor := scene.view._anchors.get(anchor_name) as Node3D
		if anchor == null: continue
		scene.focus_on(anchor_name, {"glide": 0.01})
		await create_timer(0.05).timeout
		await process_frame
		scene._apply_pose({"target": scene.cam_target, "dist": scene.cam_dist, "pitch": scene.cam_pitch, "yaw": scene.cam_yaw, "fov": scene.cam_fov})
		var eye := scene.camera.global_position
		for lift in [0.06, 0.2, 0.34]:
			for side in [-0.1, 0.0, 0.1]:
				var target := anchor.global_position + Vector3(side, lift, 0.0)
				_sightlines += 1
				for box in boxes:
					var hit: Variant = box.intersects_segment(eye, target)
					if hit != null and (hit as Vector3).distance_to(target) > 0.02:
						_check(false, "%s: dressing at %s blocks the view of %s" % [id, box.get_center(), anchor_name])
						break


func _check_bake(id: String) -> void:
	var path := "res://baked/stage_dressing_smoke_%s.tscn" % id
	var result := WORLD_BAKER.save_view_to_path(scene.view, path, scene.bake_context())
	_check(str(result.get("status", "")) == "ok", "%s bake failed: %s" % [id, JSON.stringify(result)])
	if str(result.get("status", "")) != "ok": return
	var baked := (load(str(result.path)) as PackedScene).instantiate()
	var stage := baked.get_node_or_null("Scenery/Stage")
	_check(stage != null, "%s bake has no Scenery/Stage" % id)
	if stage != null:
		_check(stage.get_script() == null, "%s bake kept the stage script" % id)
		var set_name := str(SETS[id][0]).get_file()
		_check(stage.get_node_or_null(set_name) != null and stage.get_node(set_name).get_child_count() > 0, "%s bake lost its %s" % [id, set_name])
	for other in SETS:
		if other == id: continue
		var stale_stage := str(SETS[other][0]).get_slice("/", 0)
		var stale_set := str(SETS[other][0]).get_file()
		_check(baked.find_child(stale_stage, true, false) == null and baked.find_child(stale_set, true, false) == null, "%s bake kept the %s stage" % [id, other])
	var bad := []
	for node in baked.find_children("*", "", true, true):
		if node.owner != baked: continue
		if str(node.name).begins_with("@") or str(node.name).begins_with("_"): bad.append(str(baked.get_path_to(node)))
	_check(bad.is_empty(), "%s bake has generated names: %s" % [id, str(bad.slice(0, 4))])
	baked.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(str(result.path)))


func _check(condition: bool, message: String) -> void:
	if not condition and not _failure.contains(message): _failure += message + "; "

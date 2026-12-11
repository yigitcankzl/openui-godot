@tool
extends OpenUIWorldTheme

## Dungeon theme: the base data contract (palette, fonts, part_styles, KayKit visuals) plus the
## optional host hooks paper and sci-fi offer. Unlike them it keeps the host's own table and
## room and only dresses them:
##   dress_stage(host)    - a game master's corner of a tavern: books, scrolls, a dice tower,
##                          candles, a lantern, shelves and barrels against the back wall
##   undress_stage(host)  - takes every piece and light off again
##   camera_pose(target)  - a closer look at the fight, the loot and the wares; other targets
##                          keep the host's own poses (returns null)
## Hosts that never call the hooks still get the plain dungeon table.

const STAGE := preload("res://addons/openui/world3d/themes/dungeon/dungeon_stage.gd")

## Closer than the host's free camera, so the miniatures fill most of the frame.
const POSES := {
	"enemy_floor": {"target": Vector3(0.5, 0.8, 0.44), "dist": 1.72, "pitch": 21.0, "yaw": -10.0, "fov": 40.0},
	"loot_spot": {"target": Vector3(0.02, 0.72, 0.6), "dist": 1.04, "pitch": 27.0, "yaw": 0.0, "fov": 40.0},
	"dice_tray": {"target": Vector3(0.9, 0.7, 0.66), "dist": 1.1, "pitch": 34.0, "yaw": -8.0, "fov": 40.0},
}


func dress_stage(host: Node) -> void:
	if host == null: return
	var stage: Node = host.get_node_or_null("DungeonStage")
	if stage == null:
		stage = STAGE.new()
		stage.name = "DungeonStage"
		host.add_child(stage)
	stage.call("dress", host, self)


func undress_stage(host: Node) -> void:
	if host == null: return
	var stage: Node = host.get_node_or_null("DungeonStage")
	if stage != null: stage.call("undress")


func camera_pose(target: String) -> Variant:
	if not POSES.has(target): return null
	return (POSES[target] as Dictionary).duplicate()


## In-game Windows (shops, quest logs, character sheets) in this world's look: dungeon_window.gd.
func make_window_frame() -> Control:
	var script: Variant = style("Window", "script", preload("res://addons/openui/world3d/themes/dungeon/dungeon_window.gd"))
	var frame: Object = (script as Script).new()
	frame.call("setup", self)
	return frame as Control

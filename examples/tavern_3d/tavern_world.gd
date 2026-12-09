class_name TavernWorld
extends RefCounted

## Registers the tavern's objects as OpenUI world targets, so Waypoint and Highlight components can refer to them by id.
## This is the whole host side of the Game Kit: one OpenUIWorld node plus one register() call per object.

const TARGETS := {
	"cellar_hatch": {"at": Vector3(-4.0, 0.02, -2.6), "label": "Cellar hatch"},
	"front_door": {"at": Vector3(3.5, 1.1, 4.98), "label": "Front door"},
	"chest": {"at": Vector3(4.7, 0.0, -4.2), "label": "Barrow chest"},
}


static func install(tavern: Node3D) -> OpenUIWorld:
	var world := OpenUIWorld.new()
	world.name = "OpenUIWorld"
	tavern.add_child(world)
	for id in TARGETS:
		var node: Node3D = _node_at(tavern, TARGETS[id].at)
		if node != null: world.register(id, node, TARGETS[id].label)
	world.register("quest_board", tavern.board, "Quest board")
	for item_id in ["iron_sword", "oak_shield", "healing_potion", "steel_helm"]:
		var prop: Node = tavern.feedback.find_child("ShopProp_" + item_id, true, false)
		if prop != null: world.register("shop_" + item_id, prop, item_id.capitalize().replace("_", " "))
	return world


static func _node_at(tavern: Node3D, point: Vector3) -> Node3D:
	for child in tavern.get_children():
		if child is Node3D and not child is Light3D and (child as Node3D).position.distance_to(point) < 0.05: return child
	return null

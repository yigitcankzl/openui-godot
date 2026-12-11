class_name AdventureState
extends RefCounted

## The authoritative rules for the storyteller demo. The model may describe an
## outcome, but only these mutations can produce one.

signal changed

var hp := 20
var max_hp := 20
var gold := 0
var inventory: Array[Dictionary] = []
var location := "tavern"
var note_count := 0
var last_roll := 0
var last_damage := 0
var loot_available := true
## Prices the host charges; the program only names the item. Unknown ids keep the old rule
## (a sword 60, anything else 25).
const CATALOGUE := {"fen_blade": 60, "lamp_tonic": 25, "bailiffs_helm": 70}
var enemies: Dictionary = {
	"skeleton_a": {"id": "skeleton_a", "name": "Fen Castellan", "hp": 8, "max_hp": 8},
	"skeleton_b": {"id": "skeleton_b", "name": "Keep Skirmisher", "hp": 8, "max_hp": 8},
}


func snapshot() -> Dictionary:
	return {
		"hp": hp,
		"max_hp": max_hp,
		"gold": gold,
		"inventory": inventory.duplicate(true),
		"location": location,
		"note_count": note_count,
		"last_roll": last_roll,
		"enemies": [enemies["skeleton_a"].duplicate(true), enemies["skeleton_b"].duplicate(true)],
		"owned": owned(),
	}


## {item_id: true/false} for every catalogue item and anything else in the pack.
func owned() -> Dictionary:
	var out := {}
	for id in CATALOGUE: out[id] = false
	for entry in inventory: out[str(entry.get("id", ""))] = true
	return out


func travel(node: String) -> Dictionary:
	var destination := node.to_lower().strip_edges().replace(" ", "_")
	var aliases := {
		"river_road": "river_road",
		"river": "river_road",
		"mist_cave": "mire_cave",
		"mire_cave": "mire_cave",
		"cave": "mire_cave",
		"old_keep": "old_keep",
		"keep": "old_keep",
		"pine_road": "pine_road",
		"standing_stones": "standing_stones",
		"millbrook": "millbrook",
	}
	if not aliases.has(destination): return {"ok": false, "reason": "unknown destination", "location": location}
	location = aliases[destination]
	changed.emit()
	return {"ok": true, "location": location}


func attack(target: String, roll: int) -> Dictionary:
	var enemy: Dictionary = enemies.get(target, {})
	if enemy.is_empty() or int(enemy.hp) <= 0:
		return {"ok": false, "reason": "no living target", "target": target}
	last_roll = maxi(1, roll)
	# A deterministic table rule: every roll contributes a bounded, repeatable hit.
	# The storyteller never supplies damage; it only supplies the die result.
	# Two hits always finish an 8 hp skeleton, one never does.
	last_damage = 4 + posmod(last_roll, 3)
	enemy.hp = maxi(0, int(enemy.hp) - last_damage)
	enemies[target] = enemy
	# Flying bone shards splinter the other skeleton too, so the fight reads as a melee.
	for other_id in enemies:
		var other: Dictionary = enemies[other_id]
		if other_id != target and int(other.hp) > 3: other.hp = int(other.hp) - 2
	changed.emit()
	return {"ok": true, "target": target, "roll": last_roll, "damage": last_damage, "hp": enemy.hp}


func flee(roll: int) -> Dictionary:
	last_roll = maxi(1, roll)
	var escaped := last_roll >= 10
	if escaped: location = "tavern"
	changed.emit()
	return {"ok": escaped, "roll": last_roll, "location": location}


func take_loot(id: String) -> Dictionary:
	if id.is_empty() or not loot_available:
		return {"ok": false, "reason": "loot unavailable", "gold": gold}
	loot_available = false
	gold += 35
	inventory.append({"id": id, "name": "Brass Wayfinder"})
	changed.emit()
	return {"ok": true, "id": id, "gold": gold, "inventory": inventory.duplicate(true)}


func accept_quest(id: String) -> Dictionary:
	if id.is_empty(): return {"ok": false, "reason": "unknown quest", "notes": note_count}
	note_count += 1
	changed.emit()
	return {"ok": true, "id": id, "notes": note_count}


func buy_item(item_id: String) -> Dictionary:
	var price := int(CATALOGUE.get(item_id, 60 if item_id.to_lower().contains("sword") else 25))
	if owned().get(item_id, false): return {"ok": false, "reason": "already owned", "gold": gold, "item_id": item_id}
	if item_id.is_empty() or gold < price:
		return {"ok": false, "reason": "not enough gold", "gold": gold, "item_id": item_id}
	gold -= price
	inventory.append({"id": item_id, "name": item_id.replace("_", " ").capitalize()})
	changed.emit()
	return {"ok": true, "item_id": item_id, "price": price, "gold": gold, "inventory": inventory.duplicate(true)}

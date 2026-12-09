class_name TavernGameState
extends Node

## Autoload "GameState": the tavern's single source of truth for gold, items and quests.

signal changed
signal item_bought(item: Dictionary)
signal quest_accepted(quest: Dictionary)

const START_GOLD := 120

const SHOP_STOCK: Array[Dictionary] = [
	{"id": "iron_sword", "name": "Iron Sword", "price": 60, "stat": "+8 ATK", "icon": "sword"},
	{"id": "oak_shield", "name": "Oak Shield", "price": 45, "stat": "+5 DEF", "icon": "shield"},
	{"id": "healing_potion", "name": "Healing Potion", "price": 25, "stat": "+40 HP", "icon": "potion"},
	{"id": "steel_helm", "name": "Steel Helm", "price": 70, "stat": "+6 DEF", "icon": "helmet"},
	{"id": "lockpick_set", "name": "Lockpick Set", "price": 30, "stat": "+3 STEALTH", "icon": "key"},
]

const QUEST_POOL: Array[Dictionary] = [
	{"id": "rats_cellar", "title": "Rats in the Cellar", "giver": "Mara", "reward": 35, "difficulty": "easy", "description": "Something is gnawing through the ale casks. Clear out the cellar.", "location": "cellar"},
	{"id": "wolves_gate", "title": "Wolves at the Gate", "giver": "Mara", "reward": 80, "difficulty": "medium", "description": "A pack circles the road at dusk. Drive it off before the merchants arrive.", "location": "door"},
	{"id": "iron_delivery", "title": "Iron for Brom", "giver": "Brom", "reward": 55, "difficulty": "medium", "description": "Fetch a crate of ore from the cart waiting outside the door.", "location": "door"},
	{"id": "barrow_lord", "title": "The Barrow Lord", "giver": "Mara", "reward": 250, "difficulty": "hard", "description": "Whatever sleeps beneath the cellar hatch has begun to stir. Put it back to rest.", "location": "cellar"},
]

var gold := START_GOLD
var hp := 72
var max_hp := 100
var inventory: Array[Dictionary] = [{"id": "rusty_dagger", "name": "Rusty Dagger", "icon": "sword"}]
var active_quests: Array[Dictionary] = []


func reset() -> void:
	gold = START_GOLD
	hp = 72
	inventory = [{"id": "rusty_dagger", "name": "Rusty Dagger", "icon": "sword"}]
	active_quests.clear()
	changed.emit()


func owns(item_id: String) -> bool:
	for item in inventory:
		if item.id == item_id: return true
	return false


func is_quest_active(quest_id: String) -> bool:
	for quest in active_quests:
		if quest.id == quest_id: return true
	return false


func is_quest_active_title(title: String) -> bool:
	for quest in active_quests:
		if quest.title == title: return true
	return false


func player_data() -> Dictionary:
	return {"gold": gold, "hp": hp, "max_hp": max_hp, "inventory": inventory.duplicate(true)}


func shop_stock() -> Array:
	var result: Array = []
	for item in SHOP_STOCK:
		var entry := item.duplicate()
		entry.owned = owns(str(item.id))
		result.append(entry)
	return result


func quests() -> Array:
	var result: Array = []
	for quest in QUEST_POOL:
		var entry := quest.duplicate()
		entry.accepted = is_quest_active(str(quest.id))
		result.append(entry)
	return result


func buy(item_id: String) -> Dictionary:
	for item in SHOP_STOCK:
		if item.id != item_id: continue
		if owns(item_id): return {"status": "already_owned", "gold": gold}
		if gold < int(item.price): return {"status": "not_enough_gold", "gold": gold, "price": item.price}
		gold -= int(item.price)
		inventory.append({"id": item.id, "name": item.name, "icon": item.icon})
		item_bought.emit(item)
		changed.emit()
		return {"status": "ok", "gold": gold, "item": item.name}
	return {"status": "unknown_item"}


func accept(quest_id: String) -> Dictionary:
	for quest in QUEST_POOL:
		if quest.id != quest_id: continue
		if is_quest_active(quest_id): return {"status": "already_accepted"}
		active_quests.append(quest.duplicate())
		quest_accepted.emit(quest)
		changed.emit()
		return {"status": "ok", "quest": quest.title, "location": quest.location}
	return {"status": "unknown_quest"}

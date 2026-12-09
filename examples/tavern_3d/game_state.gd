class_name TavernGameState
extends Node

## Autoload "GameState": the tavern's single source of truth for gold, items and quests.

signal changed
signal item_bought(item: Dictionary)
signal quest_accepted(quest: Dictionary)

const START_GOLD := 120

const SHOP_STOCK: Array[Dictionary] = [
	{"id": "iron_sword", "name": "Iron Sword", "price": 60, "stat": "+8 ATK", "icon": "sword", "rarity": "uncommon", "stats": {"ATK": 8, "SPD": 1}},
	{"id": "oak_shield", "name": "Oak Shield", "price": 45, "stat": "+5 DEF", "icon": "shield", "rarity": "common", "stats": {"DEF": 5, "SPD": -1}},
	{"id": "healing_potion", "name": "Healing Potion", "price": 25, "stat": "+40 HP", "icon": "potion", "rarity": "common", "stats": {"HP": 40}},
	{"id": "steel_helm", "name": "Steel Helm", "price": 70, "stat": "+6 DEF", "icon": "helmet", "rarity": "rare", "stats": {"DEF": 6, "STEALTH": -2}},
	{"id": "lockpick_set", "name": "Lockpick Set", "price": 30, "stat": "+3 STEALTH", "icon": "key", "rarity": "uncommon", "stats": {"STEALTH": 3}},
]

const QUEST_POOL: Array[Dictionary] = [
	{"id": "rats_cellar", "title": "Rats in the Cellar", "giver": "Mara", "reward": 35, "difficulty": "easy", "description": "Something is gnawing through the ale casks. Clear out the cellar.", "location": "cellar"},
	{"id": "wolves_gate", "title": "Wolves at the Gate", "giver": "Mara", "reward": 80, "difficulty": "medium", "description": "A pack circles the road at dusk. Drive it off before the merchants arrive.", "location": "door"},
	{"id": "iron_delivery", "title": "Iron for Brom", "giver": "Brom", "reward": 55, "difficulty": "medium", "description": "Fetch a crate of ore from the cart waiting outside the door.", "location": "door"},
	{"id": "barrow_lord", "title": "The Barrow Lord", "giver": "Mara", "reward": 250, "difficulty": "hard", "description": "Whatever sleeps beneath the cellar hatch has begun to stir. Put it back to rest.", "location": "cellar"},
]

## Contents of the barrow chest next to Brom's counter (Game Kit LootWindow example).
const LOOT_POOL: Array[Dictionary] = [
	{"id": "torch", "name": "Torch", "icon": "scroll", "rarity": "common", "count": 3},
	{"id": "silver_ring", "name": "Silver Ring", "icon": "gem", "rarity": "rare", "count": 1},
	{"id": "ruby", "name": "Ruby", "icon": "gem", "rarity": "epic", "count": 2},
]
const EQUIPPED := {"name": "Rusty Dagger", "stats": {"ATK": 5, "SPD": 2}}
## Sample quest progress for the quest log example (the tavern has no real combat).
const QUEST_PROGRESS := {"rats_cellar": 0.4, "wolves_gate": 0.15, "iron_delivery": 0.0, "barrow_lord": 0.0}
const INVENTORY_SLOTS := 12

var gold := START_GOLD
var hp := 72
var max_hp := 100
var inventory: Array[Dictionary] = [{"id": "rusty_dagger", "name": "Rusty Dagger", "icon": "dagger", "slot": 0, "count": 1, "rarity": "common"}]
var loot_left: Array[Dictionary] = []
var active_quests: Array[Dictionary] = []


func reset() -> void:
	gold = START_GOLD
	hp = 72
	inventory = [{"id": "rusty_dagger", "name": "Rusty Dagger", "icon": "dagger", "slot": 0, "count": 1, "rarity": "common"}]
	loot_left.clear()
	for entry in LOOT_POOL: loot_left.append(entry.duplicate())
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
		inventory.append({"id": item.id, "name": item.name, "icon": item.icon, "slot": _free_slot(), "count": 1, "rarity": item.get("rarity", "common")})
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


# ---------------------------------------------------------------- game kit examples

func _free_slot() -> int:
	var used := {}
	for item in inventory: used[int(item.get("slot", -1))] = true
	var slot := 0
	while used.has(slot): slot += 1
	return slot


func _slot_item(slot: int) -> int:
	for i in inventory.size():
		if int(inventory[i].get("slot", -1)) == slot: return i
	return -1


## Drag and drop: moves a stack to another slot, merges equal stackable items, swaps otherwise.
func move_item(from_slot: int, to_slot: int) -> Dictionary:
	var from_index := _slot_item(from_slot)
	if from_index < 0 or to_slot < 0 or to_slot >= INVENTORY_SLOTS or from_slot == to_slot: return {"status": "invalid"}
	var to_index := _slot_item(to_slot)
	var status := "moved"
	if to_index < 0:
		inventory[from_index].slot = to_slot
	elif inventory[to_index].id == inventory[from_index].id and bool(inventory[to_index].get("stackable", false)):
		inventory[to_index].count = int(inventory[to_index].count) + int(inventory[from_index].count)
		inventory.remove_at(from_index)
		status = "merged"
	else:
		inventory[to_index].slot = from_slot
		inventory[from_index].slot = to_slot
		status = "swapped"
	changed.emit()
	return {"status": status}


func item_info(item_id: String) -> Dictionary:
	for item in SHOP_STOCK:
		if item.id == item_id: return item.duplicate(true)
	return {"id": "", "name": "", "stats": {}, "rarity": "common"}


func equipped() -> Dictionary:
	return EQUIPPED.duplicate(true)


func loot() -> Array:
	return loot_left.duplicate(true)


## Takes one drop (or everything with "all") into the inventory; equal drops stack.
func take_loot(item_id: String) -> Dictionary:
	var taken := 0
	for entry in loot_left.duplicate():
		if item_id != "all" and entry.id != item_id: continue
		var existing := -1
		for i in inventory.size():
			if inventory[i].id == entry.id: existing = i
		if existing >= 0: inventory[existing].count = int(inventory[existing].count) + int(entry.count)
		else:
			var stack: Dictionary = entry.duplicate()
			stack.slot = _free_slot()
			stack.stackable = true
			inventory.append(stack)
		loot_left.erase(entry)
		taken += 1
	if taken > 0: changed.emit()
	return {"status": "ok" if taken > 0 else "nothing_to_take", "taken": taken}


func quaff() -> Dictionary:
	hp = mini(max_hp, hp + 8)
	changed.emit()
	return {"status": "ok", "hp": hp}


func quest_log() -> Array:
	var result: Array = []
	for quest in QUEST_POOL:
		var active := is_quest_active(str(quest.id))
		result.append({"id": quest.id, "title": quest.title, "status": "active" if active else "available", "objective": quest.description, "progress": QUEST_PROGRESS.get(quest.id, 0.0) if active else 0.0})
	return result

extends SceneTree

var _failure := ""


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failure += message + "; "


func _run() -> void:
	await _test_note()
	await _test_choice_card()
	await _test_enemy()
	await _test_map_table()
	await _test_dice()
	if _failure.is_empty():
		print("parts_smoke: OK")
		quit(0)
	else:
		print("parts_smoke: FAIL " + _failure)
		quit(1)


func _test_note() -> void:
	var note: Node = load("res://addons/openui/world3d/parts/note.gd").new()
	root.add_child(note)
	note.configure({
		"title": "Market Debt",
		"body": "Collect three ledgers from the docks.",
		"reward": "12 gold",
		"difficulty": "Medium",
		"action": {"kind": "accept_quest", "id": "market_debt"},
	})
	var activations: Array = []
	note.activated.connect(func(event: Dictionary) -> void:
		activations.append(event)
	)
	note.appear()
	await _frames(8)
	note.set_focused(true)
	note.call("_activate")
	await _frames(40)
	_check(activations.size() == 1, "note activation missing")


func _test_choice_card() -> void:
	var card: Node = load("res://addons/openui/world3d/parts/choice_card.gd").new()
	root.add_child(card)
	card.configure({
		"label": "Enter the crypt",
		"hint": "High risk, high reward",
		"action": {"kind": "pick_choice", "id": "crypt"},
	})
	var activations: Array = []
	card.activated.connect(func(event: Dictionary) -> void:
		activations.append(event)
	)
	card.appear()
	await _frames(8)
	card.set_focused(true)
	card.call("_activate")
	await _frames(40)
	_check(activations.size() == 1, "choice card activation missing")


func _test_enemy() -> void:
	var enemy: Node = load("res://addons/openui/world3d/parts/enemy.gd").new()
	root.add_child(enemy)
	enemy.configure({
		"name": "Feral Mage",
		"model": "res://assets/kaykit_adventurers/characters/Barbarian.glb",
		"hp": 16,
		"max_hp": 16,
		"action": {"kind": "target_enemy", "id": "feral_mage"},
	})
	enemy.appear()
	await _frames(16)
	enemy.configure({"name": "Feral Mage", "hp": 9, "max_hp": 16})
	await _frames(8)
	var activations: Array = []
	enemy.activated.connect(func(event: Dictionary) -> void:
		activations.append(event)
	)
	enemy.call("_activate")
	await _frames(2)
	_check(activations.size() == 1, "enemy activation missing")
	enemy.configure({"name": "Feral Mage", "hp": 0, "max_hp": 16})
	await _frames(18)
	enemy.disappear()
	await _frames(12)


func _test_map_table() -> void:
	var table: Node = load("res://addons/openui/world3d/parts/map_table.gd").new()
	root.add_child(table)
	var nodes := [
		{"id": "a", "name": "Start", "x": 0.0, "y": 0.0, "kind": "city"},
		{"id": "b", "name": "Crossing", "x": 1.0, "y": 0.4, "kind": "tree"},
		{"id": "c", "name": "Ruins", "x": 2.0, "y": 0.2, "kind": "tower"},
	]
	var paths := [["a", "b"], ["b", "c"]]
	table.configure({
		"nodes": nodes,
		"paths": paths,
		"current": "a",
		"action": {"kind": "travel"},
	})
	table.appear()
	await _frames(14)
	table.configure({
		"nodes": nodes,
		"paths": paths,
		"current": "c",
		"action": {"kind": "travel"},
	})
	await _frames(22)
	var activations: Array = []
	table.activated.connect(func(event: Dictionary) -> void:
		activations.append(event)
	)
	table.call("_emit_pick", "c")
	await _frames(2)
	_check(activations.size() == 1 and activations[0].get("node", "") == "c", "map table pick missing")
	table.disappear()
	await _frames(14)


func _test_dice() -> void:
	var first := await _roll_with_seed(90210)
	var second := await _roll_with_seed(90210)
	_check(first.has("rolls") and second.has("rolls"), "dice roll event missing")
	_check(JSON.stringify(first.get("rolls", [])) == JSON.stringify(second.get("rolls", [])), "dice seed not deterministic")


func _roll_with_seed(seed: int) -> Dictionary:
	var dice: Node = load("res://addons/openui/world3d/parts/dice.gd").new()
	root.add_child(dice)
	dice.configure({
		"sides": "d6",
		"count": 3,
		"action": {"kind": "roll"},
		"seed": seed,
	})
	var events: Array[Dictionary] = []
	dice.activated.connect(func(payload: Dictionary) -> void:
		events.append(payload)
	)
	dice.appear()
	await _frames(8)
	dice.call("_activate")
	var deadline := Time.get_ticks_msec() + 7000
	while events.is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(not events.is_empty(), "dice activation timeout")
	dice.disappear()
	await _frames(14)
	return events[0] if not events.is_empty() else {}


func _frames(count: int) -> void:
	for i in count:
		await process_frame

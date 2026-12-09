extends Node3D

const PreviewStage := preload("res://examples/parts_preview/preview_stage.gd")
const ChoiceCardPart := preload("res://addons/openui/world3d/parts/choice_card.gd")

var _cards: Array[Node3D] = []


func _ready() -> void:
	var stage := PreviewStage.build(self)
	var camera := stage.camera as Camera3D
	PreviewStage.frame(camera, Vector3(0.0, stage.table_height + 0.36, 0.1), 2.05, 20.0, 0.0, 40.0)
	var entries := [
		{"x": -0.5, "yaw": 0.2, "props": {"label": "Take the northern pass", "hint": "Fast route. High ambush risk.", "icon": "moon", "action": {"kind": "pick_route", "id": "north_pass"}}},
		{"x": 0.0, "yaw": 0.0, "props": {"label": "Follow the river", "hint": "Slow and safe. Merchants camp here.", "icon": "sun", "action": {"kind": "pick_route", "id": "river"}}},
		{"x": 0.5, "yaw": -0.2, "props": {"label": "Bribe the guard", "hint": "Costs 20 gold. Skips the toll.", "icon": "key", "action": {"kind": "pick_route", "id": "bribe"}}},
	]
	for entry in entries:
		var card := ChoiceCardPart.new()
		add_child(card)
		card.position = Vector3(entry.x, stage.table_height, 0.1 + absf(entry.x) * 0.12)
		card.rotation.y = entry.yaw
		card.configure(entry.props)
		card.sfx.connect(func(name: String) -> void:
			print("card sfx: ", name)
		)
		card.activated.connect(func(event: Dictionary) -> void:
			print("card activated: ", JSON.stringify(event))
		)
		card.appear()
		_cards.append(card)
	if not has_meta("shoot"):
		_demo()


func shot_delay(_i: int) -> float:
	return 0.5


func shot_state(i: int) -> void:
	if i == 2 and is_instance_valid(_cards[1]):
		_cards[1].set_focused(true)


func _demo() -> void:
	await get_tree().create_timer(0.8).timeout
	if is_instance_valid(_cards[1]):
		_cards[1].set_focused(true)
	await get_tree().create_timer(0.65).timeout
	if is_instance_valid(_cards[1]):
		_cards[1].call("_activate")

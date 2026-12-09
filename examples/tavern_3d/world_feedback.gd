class_name TavernWorldFeedback
extends Node3D

## Turns game-state mutations into visible tavern, first-person, and HUD feedback.

var _tavern: Node3D
var _state: TavernGameState
var _player: TavernPlayer
var _board: TavernSurface
var _props: Dictionary = {}
var _view_item: Node3D
var _gold_label := Label.new()
var _items := HBoxContainer.new()
var _journal := PanelContainer.new()
var _quest_list := VBoxContainer.new()
var _time := 0.0
var _shown_gold := 0


func setup(tavern: Node3D, state: TavernGameState, player: TavernPlayer, board: TavernSurface) -> void:
	_tavern = tavern
	_state = state
	_player = player
	_board = board
	_shown_gold = state.gold
	_build_shop_props()
	_build_hud()
	state.item_bought.connect(_on_item_bought)
	state.quest_accepted.connect(_on_quest_accepted)


func _process(delta: float) -> void:
	_time += delta
	if is_instance_valid(_view_item):
		_view_item.position.y = -0.43 + sin(_time * 2.6) * 0.012
		_view_item.rotation.z = -0.22 + sin(_time * 1.7) * 0.012
	if _tavern == null: return
	for marker in _tavern.markers:
		if not is_instance_valid(marker): continue
		var pulse := 1.0 + sin(_time * 4.0) * 0.09
		(marker.get_node("Beam") as MeshInstance3D).scale = Vector3(pulse, 1.0, pulse)
		(marker.get_node("Light") as OmniLight3D).light_energy = 2.8 + sin(_time * 4.0) * 0.8


func _build_shop_props() -> void:
	var positions := {
		"iron_sword": Vector3(1.55, 1.18, -2.12),
		"oak_shield": Vector3(1.95, 1.18, -2.12),
		"healing_potion": Vector3(4.05, 1.14, -2.12),
		"steel_helm": Vector3(4.45, 1.17, -2.12),
	}
	for item_id in positions:
		var prop := _make_item(item_id)
		prop.name = "ShopProp_" + str(item_id)
		prop.position = positions[item_id]
		add_child(prop)
		_props[item_id] = prop


func _make_item(item_id: String) -> Node3D:
	var item := Node3D.new()
	var steel := _material(Color("aeb6bd"), 0.55)
	var dark := _material(Color("382b20"), 0.9)
	match item_id:
		"iron_sword", "rusty_dagger":
			_add_mesh(item, BoxMesh.new(), Vector3(0, 0.16, 0), Vector3(0.055, 0.55, 0.035), steel)
			_add_mesh(item, BoxMesh.new(), Vector3(0, -0.16, 0), Vector3(0.18, 0.035, 0.045), dark)
			_add_mesh(item, CylinderMesh.new(), Vector3(0, -0.28, 0), Vector3(0.04, 0.12, 0.04), dark)
		"oak_shield":
			_add_mesh(item, CylinderMesh.new(), Vector3.ZERO, Vector3(0.2, 0.045, 0.28), _material(Color("744b2c"), 0.85), Vector3(PI * 0.5, 0, 0))
			_add_mesh(item, BoxMesh.new(), Vector3.ZERO, Vector3(0.035, 0.065, 0.58), steel)
		"healing_potion":
			_add_mesh(item, SphereMesh.new(), Vector3(0, 0.02, 0), Vector3(0.13, 0.16, 0.13), _material(Color("9d2639"), 0.25, true))
			_add_mesh(item, CylinderMesh.new(), Vector3(0, 0.18, 0), Vector3(0.07, 0.08, 0.07), dark)
		"steel_helm":
			_add_mesh(item, SphereMesh.new(), Vector3.ZERO, Vector3(0.19, 0.16, 0.17), steel)
			_add_mesh(item, BoxMesh.new(), Vector3(0, -0.11, 0.12), Vector3(0.055, 0.2, 0.14), steel)
		_:
			_add_mesh(item, BoxMesh.new(), Vector3.ZERO, Vector3.ONE * 0.16, steel)
	return item


func _add_mesh(parent: Node3D, primitive: PrimitiveMesh, at: Vector3, size: Vector3, material: Material, rotation := Vector3.ZERO) -> void:
	if primitive is BoxMesh: (primitive as BoxMesh).size = Vector3.ONE
	elif primitive is CylinderMesh:
		(primitive as CylinderMesh).top_radius = 0.5
		(primitive as CylinderMesh).bottom_radius = 0.5
		(primitive as CylinderMesh).height = 1.0
	elif primitive is SphereMesh:
		(primitive as SphereMesh).radius = 0.5
		(primitive as SphereMesh).height = 1.0
	var mesh := MeshInstance3D.new()
	mesh.mesh = primitive
	mesh.position = at
	mesh.scale = size
	mesh.rotation = rotation
	mesh.material_override = material
	parent.add_child(mesh)


func _material(color: Color, roughness: float, transparent := false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = 0.55 if roughness < 0.7 else 0.0
	material.roughness = roughness
	if transparent: material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 3
	add_child(layer)
	var status := PanelContainer.new()
	status.name = "PlayerStatus"
	status.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	status.position = Vector2(-268, 18)
	status.custom_minimum_size = Vector2(250, 0)
	status.add_theme_stylebox_override("panel", _panel(Color("17120d", 0.88), Color("b88a45")))
	var status_col := VBoxContainer.new()
	status_col.add_theme_constant_override("separation", 7)
	status.add_child(status_col)
	var gold_row := HBoxContainer.new()
	var coin := Panel.new()
	coin.custom_minimum_size = Vector2(20, 20)
	coin.add_theme_stylebox_override("panel", _coin_style())
	gold_row.add_child(coin)
	_gold_label.text = str(_state.gold) + " GOLD"
	_gold_label.add_theme_font_size_override("font_size", 20)
	_gold_label.add_theme_color_override("font_color", Color("f5ce68"))
	gold_row.add_child(_gold_label)
	status_col.add_child(gold_row)
	var owned_title := Label.new()
	owned_title.text = "OWNED"
	owned_title.add_theme_font_size_override("font_size", 11)
	owned_title.add_theme_color_override("font_color", Color("bda980"))
	status_col.add_child(owned_title)
	_items.add_theme_constant_override("separation", 5)
	status_col.add_child(_items)
	layer.add_child(status)
	_journal.name = "QuestJournal"
	_journal.position = Vector2(-340, 60)
	_journal.custom_minimum_size = Vector2(300, 0)
	_journal.modulate.a = 0.0
	_journal.add_theme_stylebox_override("panel", _panel(Color("2b2116", 0.94), Color("c89b54")))
	var journal_col := VBoxContainer.new()
	journal_col.add_theme_constant_override("separation", 7)
	_journal.add_child(journal_col)
	var journal_title := Label.new()
	journal_title.text = "JOURNAL  ·  ACTIVE QUESTS"
	journal_title.add_theme_font_size_override("font_size", 13)
	journal_title.add_theme_color_override("font_color", Color("e8bd6f"))
	journal_col.add_child(journal_title)
	journal_col.add_child(_quest_list)
	layer.add_child(_journal)
	_refresh_owned()


func _panel(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(7)
	style.set_content_margin_all(12)
	return style


func _coin_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("d7a52e")
	style.border_color = Color("ffe28a")
	style.set_border_width_all(2)
	style.set_corner_radius_all(99)
	return style


func _on_item_bought(item: Dictionary) -> void:
	var prop := _props.get(str(item.id)) as Node3D
	if prop != null:
		var tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tween.set_parallel(true)
		tween.tween_property(prop, "scale", Vector3.ONE * 0.05, 0.24)
		tween.tween_property(prop, "position:y", prop.position.y + 0.22, 0.24)
		tween.chain().tween_callback(prop.queue_free)
	_spawn_coins()
	_show_view_item(str(item.id))
	_animate_gold(_state.gold)
	_refresh_owned()


func _show_view_item(item_id: String) -> void:
	if is_instance_valid(_view_item): _view_item.queue_free()
	_view_item = _make_item(item_id)
	_view_item.name = "HeldItem"
	_player.camera.add_child(_view_item)
	_view_item.position = Vector3(0.56, -0.43, -1.0)
	_view_item.rotation = Vector3(0.05, -0.35, -0.22)
	_view_item.scale = Vector3.ONE * 1.15


func _spawn_coins() -> void:
	var start := Vector3(3.0, 1.35, -2.05)
	var target := _player.camera.global_position - _player.camera.global_basis.z * 0.45
	for i in 7:
		var coin := MeshInstance3D.new()
		coin.name = "CoinBurst"
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.055
		mesh.bottom_radius = 0.055
		mesh.height = 0.018
		coin.mesh = mesh
		coin.material_override = _material(Color("e0ad31"), 0.35)
		coin.position = start + Vector3((i - 3) * 0.035, (i % 3) * 0.035, 0)
		coin.rotation = Vector3(PI * 0.5, i * 0.6, 0)
		add_child(coin)
		var arc := target + _player.camera.global_basis.x * ((i - 3) * 0.035) + _player.camera.global_basis.y * (0.08 + (i % 2) * 0.05)
		var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_property(coin, "global_position", arc, 0.42).set_delay(i * 0.025)
		tween.parallel().tween_property(coin, "scale", Vector3.ONE * 0.15, 0.42).set_delay(i * 0.025)
		tween.tween_callback(coin.queue_free)


func _animate_gold(next: int) -> void:
	var from := _shown_gold
	_shown_gold = next
	create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT).tween_method(func(value: float) -> void:
		_gold_label.text = str(roundi(value)) + " GOLD", float(from), float(next), 0.5)
	_gold_label.modulate = Color("fff1a8")
	create_tween().tween_property(_gold_label, "modulate", Color.WHITE, 0.55)


func _refresh_owned() -> void:
	for child in _items.get_children(): child.queue_free()
	var glyphs := {"sword": "†", "shield": "◆", "potion": "+", "helmet": "◒", "key": "⌁"}
	for item in _state.inventory:
		var icon := Label.new()
		icon.text = str(glyphs.get(str(item.icon), "•"))
		icon.tooltip_text = str(item.name)
		icon.custom_minimum_size = Vector2(30, 27)
		icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon.add_theme_font_size_override("font_size", 19)
		icon.add_theme_color_override("font_color", Color("f0dfbd"))
		icon.add_theme_stylebox_override("normal", _panel(Color("4b3823", 0.8), Color("765936")))
		_items.add_child(icon)


func _on_quest_accepted(quest: Dictionary) -> void:
	_fly_quest(quest)
	_refresh_quests()
	var tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_parallel(true)
	tween.tween_property(_journal, "position:x", 18.0, 0.42).set_delay(0.2)
	tween.tween_property(_journal, "modulate:a", 1.0, 0.3).set_delay(0.2)


func _refresh_quests() -> void:
	for child in _quest_list.get_children(): child.queue_free()
	for quest in _state.active_quests:
		var label := Label.new()
		label.text = "◆  " + str(quest.title)
		label.add_theme_font_size_override("font_size", 16)
		label.add_theme_color_override("font_color", Color("f3e2bc"))
		_quest_list.add_child(label)


func _fly_quest(quest: Dictionary) -> void:
	var paper := Node3D.new()
	paper.name = "QuestTear"
	var quad := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.46, 0.25)
	quad.mesh = mesh
	var material := _material(Color("e1c992"), 0.92)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	quad.material_override = material
	paper.add_child(quad)
	var title := Label3D.new()
	title.text = str(quest.title)
	title.font_size = 32
	title.pixel_size = 0.0015
	title.modulate = Color("3a2818")
	title.outline_size = 0
	title.no_depth_test = true
	title.position.z = 0.005
	paper.add_child(title)
	add_child(paper)
	paper.global_position = _board.global_position + Vector3(0, 0.1, 0)
	paper.look_at(_player.camera.global_position, Vector3.UP, true)
	var target := _player.camera.global_position - _player.camera.global_basis.z * 0.7 - _player.camera.global_basis.x * 0.38 + _player.camera.global_basis.y * 0.25
	var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN).set_parallel(true)
	tween.tween_property(paper, "global_position", target, 0.48)
	tween.tween_property(paper, "scale", Vector3.ONE * 0.15, 0.48)
	tween.tween_property(paper, "rotation:z", paper.rotation.z - 0.35, 0.48)
	tween.chain().tween_callback(paper.queue_free)

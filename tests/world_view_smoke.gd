extends SceneTree

## Small contract check for the world surface: streamed parts are incremental and stable,
## while actions still use the normal Query/Mutation runtime.

const RECORDING := "res://examples/tavern_3d/recordings/brom_world_weapons.oui"
const PATCH := "res://examples/tavern_3d/recordings/brom_world_afford_patch.oui"

var _gold := 120
var _inventory: Array[Dictionary] = [{"id": "rusty_dagger", "name": "Rusty Dagger", "icon": "dagger"}]
var _stock: Array[Dictionary] = [
	{"id": "iron_sword", "name": "Iron Sword", "price": 60, "stat": "+8 ATK", "icon": "sword", "owned": false},
	{"id": "oak_shield", "name": "Oak Shield", "price": 45, "stat": "+5 DEF", "icon": "shield", "owned": false},
	{"id": "healing_potion", "name": "Healing Potion", "price": 25, "stat": "+40 HP", "icon": "potion", "owned": false},
	{"id": "steel_helm", "name": "Steel Helm", "price": 70, "stat": "+6 DEF", "icon": "helmet", "owned": false},
]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var source := FileAccess.get_file_as_string(RECORDING)
	var streamed := _make_view()
	streamed.statement_completed.connect(_on_statement_completed.bind(streamed))
	var identities: Dictionary = {}
	var previous_count := 0
	for offset in range(0, source.length(), 17):
		streamed.push(source.substr(offset, 17))
		var count := streamed.rendered_node_count()
		assert(count >= previous_count, "world object count regressed during stream")
		previous_count = count
		for id in ["root", "counter", "shelf", "speech", "sword", "shield", "potion", "coins", "helm"]:
			var node := streamed.statement_node(id)
			if node == null: continue
			if identities.has(id): assert(identities[id] == node, "%s lost identity" % id)
			else: identities[id] = node
	streamed.end_stream()
	assert(streamed.last_result.get("errors", []).is_empty(), "stream ended with errors: %s" % JSON.stringify(streamed.last_result.get("errors", [])))
	assert(streamed.rendered_node_count() >= 9, "world parts did not all appear")
	var sword := streamed.statement_node("sword")
	var shield := streamed.statement_node("shield")
	var potion := streamed.statement_node("potion")
	assert(sword.position.z > 0.0 and shield.position.z > 0.0, "counter items were not brought toward the player")
	assert(sword.position.x < shield.position.x and shield.position.x < potion.position.x, "counter items lost their spaced arc")
	var tag_props: Dictionary = sword.get_node("PriceTag").props
	assert(str(tag_props.get("text", "")) == "Iron Sword" and int(tag_props.get("price", 0)) == 60, "price tag data was not readable item data")

	var fresh := _make_view()
	fresh.set_program(source)
	assert(_signature(streamed) == _signature(fresh), "streamed tree differs from set_program tree")
	fresh.apply_patch(FileAccess.get_file_as_string(PATCH))
	assert(fresh.last_result.get("errors", []).is_empty(), "follow-up patch has errors")
	assert(fresh.statement_node("sword") == null and fresh.statement_node("helm") == null, "patch left removed items mounted")
	assert(fresh.statement_node("shield") != null and fresh.statement_node("potion") != null, "patch did not mount affordable items")

	var before_gold := _gold
	streamed.activate("sword")
	assert(_gold == before_gold - 60, "buy action did not update gold")
	assert(bool(_stock[0].owned), "buy action did not update stock ownership")
	assert(_inventory.size() == 2, "buy action did not add inventory item")
	assert(str(streamed.statement_node("sword").get_meta("openui_props", {}).get("owned", false)) == "true", "item did not become owned")
	assert(bool(sword.call("is_lifted")), "owned item did not lift toward the player's hand")
	print("world view smoke: OK (parts %d, gold %d)" % [streamed.rendered_node_count(), _gold])
	quit(0)


func _on_statement_completed(id: String, view: OpenUIWorldView) -> void:
	if not ["root", "counter", "shelf", "speech", "sword", "shield", "potion", "coins", "helm"].has(id): return
	assert(view.statement_node(id) != null, "completed component %s was not mounted" % id)


func _make_view() -> OpenUIWorldView:
	var view := OpenUIWorldView.new()
	view.interaction_enabled = false
	root.add_child(view)
	var hand := Marker3D.new()
	hand.name = "TestHandAnchor"
	hand.position = Vector3(0.2, 0.2, 0.4)
	root.add_child(hand)
	view.register_anchor("hand", hand)
	view.register_tool("get_player", func(_args: Dictionary) -> Variant:
		return {"gold": _gold, "hp": 72, "max_hp": 100, "inventory": _inventory.duplicate(true)})
	view.register_tool("get_shop_stock", func(_args: Dictionary) -> Variant:
		return _stock.duplicate(true))
	view.register_tool("buy_item", func(args: Dictionary) -> Variant:
		var id := str(args.get("item_id", ""))
		for item in _stock:
			if str(item.id) != id: continue
			if bool(item.owned): return {"status": "already_owned", "gold": _gold}
			_gold -= int(item.price)
			item.owned = true
			_inventory.append({"id": id, "name": item.name, "icon": item.icon})
			return {"status": "ok", "gold": _gold}
		return {"status": "unknown_item"})
	return view


func _signature(view: OpenUIWorldView) -> Array:
	var result: Array = []
	for child in view.get_node("OpenUIWorldContent").get_children():
		if not child.has_meta("openui_managed"): continue
		result.append(_node_signature(child))
	return result


func _node_signature(node: Node3D) -> Dictionary:
	var children: Array = []
	for child in node.get_children():
		if child is Node3D and child.has_meta("openui_managed"):
			children.append(_node_signature(child))
	return {"type": node.get_meta("openui_type", ""), "props": node.get_meta("openui_props", {}), "children": children}

extends SceneTree

## Contract check for the model-facing world vocabulary: keys resolve through the
## host registry and registered anchors, not model-authored coordinates.

var _failure := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var registry := OpenUIWorldAssets.new()
	var legacy := registry.resolve("res://assets/kaykit_dungeon/chest.gltf.glb")
	var fallback := registry.resolve("not_registered", "crate")
	_check(registry.has_asset("skeleton_warrior"), "default enemy key was not registered")
	_check(bool(legacy.get("legacy", false)) and legacy.get("resource") != null, "legacy resource path did not resolve")
	_check(str(fallback.get("key", "")) == "crate" and fallback.get("resource") != null, "unknown key did not use fallback")
	var host := Node3D.new()
	root.add_child(host)
	var view := OpenUIWorldView.new()
	view.interaction_enabled = false
	host.add_child(view)
	var card_anchor := Marker3D.new()
	card_anchor.position = Vector3(-1, 0, 0)
	host.add_child(card_anchor)
	var enemy_anchor := Marker3D.new()
	enemy_anchor.position = Vector3(1, 0, 0)
	host.add_child(enemy_anchor)
	var loot_anchor := Marker3D.new()
	loot_anchor.position = Vector3(0, 0, 1)
	host.add_child(loot_anchor)
	view.register_anchor("card_row", card_anchor)
	view.register_anchor("enemy_floor", enemy_anchor)
	view.register_anchor("loot_spot", loot_anchor)
	view.register_asset("host_prop", load("res://assets/kaykit_dungeon/chest.gltf.glb"))
	view.set_program('''root = Area([first, second, warden, scout, loot])
first = ChoiceCard("North", "A narrow way.", "sun", {}, "card_row")
second = ChoiceCard("South", "A broad way.", "moon", {}, "card_row")
warden = Enemy("Warden", "skeleton_warrior", 4, 4, {}, "enemy_floor")
scout = Enemy("Scout", "skeleton_rogue", 4, 4, {}, "enemy_floor")
loot = Item("Host Chest", "host_prop", 0, "Registered by the host.", {}, false, "loot_spot")''')
	await process_frame
	var first := view.statement_node("first")
	var second := view.statement_node("second")
	var warden := view.statement_node("warden")
	var scout := view.statement_node("scout")
	var loot := view.statement_node("loot")
	_check(first != null and second != null, "registered card row did not render")
	_check(first.position.x < second.position.x, "card row did not auto-layout")
	_check(warden != null and scout != null and not is_zero_approx(warden.position.x - scout.position.x), "enemy floor did not spread enemies")
	_check(loot != null and loot.global_position.distance_to(loot_anchor.global_position) < 0.01, "loot was not centred on its anchor")
	_check(view.last_result.get("errors", []).is_empty(), "key vocabulary produced parse errors")
	if _failure.is_empty():
		print("world vocab smoke: OK")
		quit(0)
	else:
		print("world vocab smoke: FAIL " + _failure)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition: _failure += message + "; "

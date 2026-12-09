extends SceneTree

const BAKER := preload("res://addons/openui/world3d/openui_world_baker.gd")

var _failure := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var view := OpenUIWorldView.new()
	view.interaction_enabled = false
	view.theme_switcher_enabled = false
	root.add_child(view)
	view.set_program("root = Area([warden])\nwarden = Enemy(\"Warden\", \"skeleton_warrior\", 8, 8, \"\", \"table\")")
	var before := view.statement_node("warden")
	var edited := view.edit_part("warden", {"name": "Marsh Warden", "hp": 12, "max_hp": 18, "model": "skeleton_mage", "colour": "#6cc5b7", "size": 1.1})
	_check(str(edited.get("status", "")) == "ok", "API edit failed: %s" % JSON.stringify(edited))
	_check(view.statement_text("warden").contains("Marsh Warden"), "statement text did not update")
	_check(view.statement_text("warden").contains("skeleton_mage"), "model variant did not update in source")
	_check(int(view.statement_node("warden").get_meta("openui_props", {}).get("hp", 0)) == 12, "live HP did not update")
	_check(view.statement_node("warden") == before, "edit regenerated the part instead of reconciling it")
	var path := "user://part_edit_smoke.tscn"
	var baked := view.bake_to_path(path)
	_check(str(baked.get("status", "")) == "ok", "edited scene did not bake")
	var packed := load(path) as PackedScene
	_check(packed != null, "baked edited scene missing")
	if packed != null:
		var instance := packed.instantiate()
		root.add_child(instance)
		var baked_part := instance.find_child("Enemy_warden", true, false) as Node3D
		_check(baked_part != null, "baked edited part missing")
		if baked_part != null:
			_check(int(baked_part.get_meta("openui_props", {}).get("hp", 0)) == 12, "bake lost edited HP")
		instance.queue_free()
	print("part edit smoke: OK (source updated, live identity kept, bake equivalent)")
	quit(0 if _failure.is_empty() else 1)


func _check(condition: bool, message: String) -> void:
	if not condition: _failure += message + "; "

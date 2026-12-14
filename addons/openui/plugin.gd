@tool
extends EditorPlugin

const EDITOR_DOCK := "res://addons/openui/editor/openui_editor_dock.gd"
## Present only when the optional addons/openui_world addon (3D world view, themes) is installed.
const WORLD_VIEW := "res://addons/openui_world/openui_world_view.gd"

var _dock
## The EditorDock holding the panel (Godot 4.6+), or the panel itself on older editors.
var _holder: Control
var _world_menu := false


func _enter_tree() -> void:
	var filesystem := EditorInterface.get_resource_filesystem()
	if filesystem != null and not filesystem.filesystem_changed.is_connected(_install_dock_when_ready):
		filesystem.filesystem_changed.connect(_install_dock_when_ready)
	call_deferred("_install_dock_when_ready")


func _install_dock_when_ready() -> void:
	if _holder != null: return
	var filesystem := EditorInterface.get_resource_filesystem()
	if filesystem != null and filesystem.is_scanning(): return
	if filesystem != null and filesystem.filesystem_changed.is_connected(_install_dock_when_ready):
		filesystem.filesystem_changed.disconnect(_install_dock_when_ready)
	_dock = (load(EDITOR_DOCK) as GDScript).new()
	_dock.name = "OpenUI"
	_dock.setup(self)
	# EditorDock and add_dock() arrived in Godot 4.6; they are looked up by name so the addon still parses on 4.4/4.5.
	if ClassDB.class_exists("EditorDock"):
		_holder = ClassDB.instantiate("EditorDock")
		_holder.set("title", "OpenUI")
		_holder.set("default_slot", ClassDB.class_get_integer_constant("EditorDock", "DOCK_SLOT_RIGHT_UL"))
		_holder.add_child(_dock)
		call("add_dock", _holder)
	else:
		_holder = _dock
		add_control_to_dock(DOCK_SLOT_RIGHT_UL, _holder)
	if ResourceLoader.exists(WORLD_VIEW):
		add_tool_menu_item("OpenUI → Bake current world view", _bake_current_world_view)
		_world_menu = true
	if OS.get_environment("OPENUI_EDITOR_DEMO") == "1": _demo()
	if OS.get_environment("OPENUI_WORLD_EDIT_DEMO") == "1": _world_edit_demo()


func _exit_tree() -> void:
	var filesystem := EditorInterface.get_resource_filesystem()
	if filesystem != null and filesystem.filesystem_changed.is_connected(_install_dock_when_ready):
		filesystem.filesystem_changed.disconnect(_install_dock_when_ready)
	if _holder == null: return
	if _world_menu:
		remove_tool_menu_item("OpenUI → Bake current world view")
		_world_menu = false
	if _holder == _dock: remove_control_from_docks(_holder)
	else: call("remove_dock", _holder)
	_holder.free()
	_holder = null
	_dock = null


## The editor menu writes the current world as a static themed snapshot, then opens it.
func _bake_current_world_view() -> void:
	if _dock != null: _dock.bake_current_world_view()


## OPENUI_EDITOR_DEMO=1 (used for screenshots): select every demo enemy and send the demo prompt.
func _demo() -> void:
	await get_tree().create_timer(4.0).timeout
	var root := EditorInterface.get_edited_scene_root()
	if root == null: return
	EditorInterface.set_main_screen_editor("2D")
	if _holder.has_method("make_visible"): _holder.call("make_visible")
	var selection := EditorInterface.get_selection()
	selection.clear()
	for child in root.get_children(): selection.add_node(child)
	_dock.ask("make a panel to tune these enemies' speed and HP")


## OPENUI_WORLD_EDIT_DEMO=1: select the first Enemy in the static baked snapshot.
func _world_edit_demo() -> void:
	var demo_scene := OS.get_environment("OPENUI_WORLD_EDIT_SCENE")
	if not demo_scene.is_empty():
		await get_tree().create_timer(3.0).timeout
		var current_root := EditorInterface.get_edited_scene_root()
		var current_path := ""
		if current_root != null:
			current_path = current_root.scene_file_path
		if current_path != demo_scene:
			EditorInterface.open_scene_from_path(demo_scene)
	await get_tree().create_timer(5.0).timeout
	var root := EditorInterface.get_edited_scene_root()
	if root == null:
		return
	EditorInterface.set_main_screen_editor("3D")
	var selected: Node
	for candidate in root.find_children("*", "Node3D", true, false):
		if str((candidate as Node).get_meta("openui_type", "")) == "Enemy":
			selected = candidate
			break
	if selected == null:
		selected = root
	var selection := EditorInterface.get_selection()
	selection.clear()
	selection.add_node(selected)

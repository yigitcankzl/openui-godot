@tool
extends EditorPlugin

var _dock: OpenUIEditorDock
var _holder: EditorDock


func _enter_tree() -> void:
	_dock = OpenUIEditorDock.new()
	_dock.name = "OpenUI"
	_dock.setup(self)
	_holder = EditorDock.new()
	_holder.title = "OpenUI"
	_holder.default_slot = EditorDock.DOCK_SLOT_RIGHT_UL
	_holder.add_child(_dock)
	add_dock(_holder)
	if OS.get_environment("OPENUI_EDITOR_DEMO") == "1": _demo()


func _exit_tree() -> void:
	if _holder == null: return
	remove_dock(_holder)
	_holder.queue_free()
	_holder = null
	_dock = null


## OPENUI_EDITOR_DEMO=1 (used for screenshots): select every demo enemy and send the demo prompt.
func _demo() -> void:
	await get_tree().create_timer(4.0).timeout
	var root := EditorInterface.get_edited_scene_root()
	if root == null: return
	EditorInterface.set_main_screen_editor("2D")
	_holder.make_visible()
	var selection := EditorInterface.get_selection()
	selection.clear()
	for child in root.get_children(): selection.add_node(child)
	_dock.ask("make a panel to tune these enemies' speed and HP")

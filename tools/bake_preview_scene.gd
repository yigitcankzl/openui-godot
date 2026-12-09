extends SceneTree

const OPENUI_VIEW := preload("res://addons/openui/runtime/openui_view.gd")
const SCENE_BAKER := preload("res://addons/openui/editor/openui_scene_baker.gd")


func _initialize() -> void:
	var out_path := "res://docs/shots/bake-preview.tscn"
	var args := OS.get_cmdline_user_args()
	if not args.is_empty(): out_path = args[0]
	var view := OPENUI_VIEW.new()
	view.reveal_pacing = false
	root.add_child(view)
	view.set_program("""
$name = "Ada"
root = Col([title, nameField, apply], 1)
title = Text("Bake Preview", "lg")
nameField = Input($name, "Name")
apply = Button("Apply", Action([@ToAssistant("Apply profile")]))
""")
	await process_frame
	await process_frame
	var result := SCENE_BAKER.save_view_to_path(view, out_path)
	print("bake preview: %s" % str(result))
	quit(0 if result.status == "ok" else 1)

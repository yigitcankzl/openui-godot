@tool
extends EditorPlugin

## OpenUI World adds no dock of its own: the OpenUI dock (core addon) shows its "World scene"
## mode and the "Bake current world view" tool menu as soon as this addon is present.

const CORE_VIEW := "res://addons/openui/runtime/openui_view.gd"


func _enter_tree() -> void:
	if not ResourceLoader.exists(CORE_VIEW):
		push_warning("OpenUI World needs the OpenUI core addon: copy addons/openui into this project and enable it.")

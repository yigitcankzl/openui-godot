class_name OpenUILiveView
extends OpenUIView

@export_multiline var openui_program := "":
	set(value):
		openui_program = value
		if is_node_ready(): set_program(openui_program)


func _ready() -> void:
	super._ready()
	if not openui_program.is_empty(): set_program(openui_program)

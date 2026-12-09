extends SceneTree

var _failure := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var table := Marker3D.new()
	table.position = Vector3(2.0, 1.0, -3.0)
	host.add_child(table)
	var view := OpenUIWorldView.new()
	host.add_child(view)
	view.register_anchor("table", table)
	var unknown: Array[String] = []
	view.unknown_component.connect(func(name: String, _props: Dictionary) -> void: unknown.append(name))
	view.set_program('root = Area([mystery, note, focus])\nmystery = NotAWorldPart("ignored")\nnote = Note("A note", "No anchor was supplied.", "5 gold", "Easy")\nfocus = CameraFocus("missing_anchor")')
	await process_frame
	_check(view.last_result.get("root") != null, "world root was dropped")
	_check(view.statement_node("note") != null, "known part vanished beside unknown part")
	_check(view.statement_node("note").global_position.distance_to(table.global_position) < 0.01, "missing anchor did not use table fallback")
	_check(view.find_children("*", "Panel", true, false).is_empty(), "world leniency created a Control panel")
	if _failure.is_empty():
		print("adventure world leniency: OK (unknown=%s)" % ",".join(unknown))
		quit(0)
	else:
		print("adventure world leniency: FAIL " + _failure)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition: _failure += message + "; "

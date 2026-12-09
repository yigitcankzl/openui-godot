extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var view := OpenUIView.new()
	view.reveal_pacing = false
	view.animate_changes = true
	root.add_child(view)
	view.set_program('root = Col([kept, gone])\nkept = Text("Keep")\ngone = Text("Remove")')
	var kept := view.statement_node("kept")
	var gone := view.statement_node("gone")
	view.apply_patch('root = Col([kept, added])\nadded = Text("New")')
	var ok := view.statement_node("kept") == kept and view.statement_node("gone") == null and view.statement_node("added") != null
	await create_timer(0.25).timeout
	ok = ok and not is_instance_valid(gone)
	print("apply_patch identity: " + ("OK" if ok else "FAIL"))
	quit(0 if ok else 1)

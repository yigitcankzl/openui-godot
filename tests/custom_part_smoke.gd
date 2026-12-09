extends SceneTree

const CAMPFIRE_SCRIPT := "res://examples/custom_part/campfire_part.gd"
const RECORDING := "res://examples/custom_part/recordings/campfire.oui"

var _stokes := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var view := OpenUIWorldView.new()
	view.interaction_enabled = false
	root.add_child(view)
	view.register_anchor("hearth", _anchor(view, "HearthAnchor", Vector3(0, 0, 0)))
	view.register_anchor("storyteller", _anchor(view, "StoryAnchor", Vector3(0, 1.1, 0)))
	var ok := view.register_part("Campfire", load(CAMPFIRE_SCRIPT), {
		"signature": "Campfire(intensity?: number, action?: ActionExpression, anchor?: string)",
		"description": "A tiny flame and light source that can be stoked with E.",
		"properties": {
			"intensity": {"type": "number"},
			"action": {},
			"anchor": {"type": "string"},
		},
		"required": [],
		"additionalProperties": false,
	})
	assert(ok, "register_part should return true")
	assert(view.library_prompt().contains("Campfire("), "library prompt did not include Campfire")
	view.register_tool("stoke_fire", func(args: Dictionary) -> Dictionary:
		_stokes += 1
		return {"status": "ok", "delta": float(args.get("delta", 0.0))}
	)
	var source := FileAccess.get_file_as_string(RECORDING)
	for offset in range(0, source.length(), 11):
		view.push(source.substr(offset, 11))
	view.end_stream()
	assert(view.last_result.get("errors", []).is_empty(), "recording parse has errors")
	var fire := view.statement_node("fire")
	assert(fire != null, "Campfire part did not render")
	var first_id := fire.get_instance_id()
	view.activate("fire")
	await _frames(3)
	assert(_stokes == 1, "activation did not call stoke_fire mutation")
	view.apply_patch('fire = Campfire(2.0, stokeAction, "hearth")')
	var updated := view.statement_node("fire")
	assert(updated != null and updated.get_instance_id() == first_id, "campfire node identity changed after patch")
	var props: Dictionary = updated.get_meta("openui_props", {})
	assert(absf(float(props.get("intensity", 0.0)) - 2.0) < 0.001, "campfire intensity patch did not apply")
	view.queue_free()
	await process_frame
	print("custom part smoke: OK")
	quit(0)


func _anchor(parent: Node, name: String, position: Vector3) -> Marker3D:
	var marker := Marker3D.new()
	marker.name = name
	marker.position = position
	parent.add_child(marker)
	return marker


func _frames(count: int) -> void:
	for _i in count:
		await process_frame

extends Node3D
## Invisible director part: asks the host camera rig to glance toward a registered anchor.
## The host opts in by joining the "openui_camera" group and implementing focus_on(target, props).

var _last := ""


func configure(props: Dictionary) -> void:
	var key := "%s|%s" % [str(props.get("target", "")), str(props.get("zoom", 1.0))]
	if key == _last or not is_inside_tree(): return
	_last = key
	get_tree().call_group("openui_camera", "focus_on", str(props.get("target", "")), props)


func appear() -> void:
	pass


func disappear() -> void:
	queue_free()

@tool
extends Node3D
## Invisible director part: asks the host camera rig to glance toward a registered anchor.
## The host opts in by joining the "openui_camera" group and implementing focus_on(target, props).

var _last := ""
var _props: Dictionary = {"target": "", "zoom": 1.0}

@export var target: String = "":
	set(value):
		target = value
		_editor_reconfigure()
@export var zoom: float = 1.0:
	set(value):
		zoom = value
		_editor_reconfigure()
var _syncing_exports := false


func configure(props: Dictionary) -> void:
	_props = _props.duplicate(true)
	for key_name in props.keys():
		_props[key_name] = props[key_name]
	_sync_exports_from_props()
	var key := "%s|%s" % [str(_props.get("target", "")), str(_props.get("zoom", 1.0))]
	if key == _last or not is_inside_tree(): return
	_last = key
	get_tree().call_group("openui_camera", "focus_on", str(_props.get("target", "")), _props)


func appear() -> void:
	pass


func disappear() -> void:
	queue_free()


func _editor_reconfigure() -> void:
	if not Engine.is_editor_hint() or _syncing_exports:
		return
	configure(_props_from_exports())


func _sync_exports_from_props() -> void:
	_syncing_exports = true
	target = str(_props.get("target", target))
	zoom = float(_props.get("zoom", zoom))
	_syncing_exports = false


func _props_from_exports() -> Dictionary:
	return {"target": target, "zoom": zoom}

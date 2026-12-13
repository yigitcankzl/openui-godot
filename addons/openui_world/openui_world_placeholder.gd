class_name OpenUIWorldPlaceholder
extends Node3D

## A translucent, pulsing ghost that holds a spot in the 3D world while an answer streams:
## - over a part whose statement is still arriving (parts stay hidden until their line completes),
##   sized to the part's own meshes, so the part appears exactly inside its ghost;
## - as a small token for a child the answer references but has not defined yet, in a row at its
##   parent's anchor.
## OpenUIWorldView adds and frees them; the colour is the world theme's accent.

const PULSE_SPEED := 3.6
## Used when a part has no meshes yet and for references that have not arrived.
const TOKEN_SIZE := Vector3(0.1, 0.12, 0.1)

var ref_name := ""
var _box := MeshInstance3D.new()
var _base := MeshInstance3D.new()
var _material := StandardMaterial3D.new()
var _base_material := StandardMaterial3D.new()
var _color := Color("d7ad58")
var _time := 0.0


func _init() -> void:
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.no_depth_test = false
	_base_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_base_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for mesh_instance in [_box, _base]:
		(mesh_instance as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mesh_instance)
	_box.mesh = BoxMesh.new()
	_box.material_override = _material
	_base.mesh = CylinderMesh.new()
	_base.material_override = _base_material
	set_meta("openui_placeholder", true)


## Places the ghost: `bounds` is a world-space box (its bottom centre is where it stands).
func configure(reference: String, bounds: AABB, color: Color) -> void:
	if reference != ref_name: name = ("Pending_" + reference).validate_node_name()
	ref_name = reference
	_color = color
	# a scenery piece can carry a wide ground decal; the ghost keeps to a figure-sized footprint
	var size := bounds.size.clamp(Vector3(0.05, 0.05, 0.05), Vector3(0.7, 1.2, 0.7))
	(_box.mesh as BoxMesh).size = size
	_box.position = Vector3(0, size.y * 0.5, 0)
	var base := _base.mesh as CylinderMesh
	base.top_radius = maxf(size.x, size.z) * 0.62
	base.bottom_radius = base.top_radius
	base.height = 0.008
	base.radial_segments = 32
	if is_inside_tree():
		global_position = bounds.get_center() - Vector3(0, bounds.size.y * 0.5, 0)
		global_basis = Basis()
	_paint()


## World-space bounds of a part's meshes (labels and nameplates are left out).
static func bounds_of(part: Node3D) -> AABB:
	var merged := AABB()
	var found := false
	for node in part.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null: continue
		var box := mesh_instance.global_transform * mesh_instance.get_aabb()
		merged = box if not found else merged.merge(box)
		found = true
	if found: return merged
	return AABB(part.global_position - Vector3(TOKEN_SIZE.x * 0.5, 0, TOKEN_SIZE.z * 0.5), TOKEN_SIZE)


func _process(delta: float) -> void:
	_time += delta
	_paint()


func _paint() -> void:
	var pulse := 0.5 + 0.5 * sin(_time * PULSE_SPEED)
	_material.albedo_color = Color(_color, lerpf(0.05, 0.14, pulse))
	_base_material.albedo_color = Color(_color, lerpf(0.18, 0.38, pulse))

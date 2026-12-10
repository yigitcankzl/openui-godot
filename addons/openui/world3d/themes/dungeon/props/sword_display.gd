extends Node3D

## The dungeon's sword ware. On a tabletop display (the item part lays weapons across the base
## with a -90 degree pitch) it stands upright in a stone socket on the plinth instead, so it
## reads as merchandise on its stand rather than a blade lying off the edge. Anywhere else it is
## the plain KayKit sword at the usual size.

const TABLETOP_OFFSET := Vector3(-0.1527, 0.033, 0.0)  # cancels the tabletop pose's (0.1, 0.12) shift
const SWORD_SCALE := 0.42
const STAND_SCALE := 0.3  # the KayKit sword is 1.78 units long; this keeps it the height of the other wares


func _ready() -> void:
	var tabletop := absf(rotation.x + PI * 0.5) < 0.1
	var offset := $Offset as Node3D
	var upright := $Offset/Upright as Node3D
	var sword := $Offset/Upright/Sword as Node3D
	offset.position = TABLETOP_OFFSET if tabletop else Vector3.ZERO
	upright.rotation.x = PI * 0.5 if tabletop else 0.0
	for stand in [$Offset/Upright/Block, $Offset/Upright/Cap]: (stand as Node3D).visible = tabletop
	if tabletop:
		# point down, the tip buried in the socket
		sword.transform = Transform3D(Basis(Vector3.BACK, PI).scaled(Vector3.ONE * STAND_SCALE), Vector3(0, 0.4, 0))
	else:
		sword.transform = Transform3D(Basis().scaled(Vector3.ONE * SWORD_SCALE), Vector3.ZERO)

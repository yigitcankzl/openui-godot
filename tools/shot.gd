# Usage: godot --path . -s tools/shot.gd -- <scene.tscn> <seconds> <out.png>
extends SceneTree
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var scene: PackedScene = load(a[0])
	root.add_child(scene.instantiate())
	await create_timer(float(a[1])).timeout
	await process_frame
	root.get_texture().get_image().save_png(a[2])
	quit()

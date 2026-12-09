extends SceneTree

## Bakes the sci-fi theme's code-built models into theme resources, so theme.tres can list
## them in part_visuals like any other theme (and a contributor can swap one file):
##   props/enemy_<key>.res  - hologram figure meshes (ArrayMesh)
##   props/item_<key>.res   - solid low-poly wares (ArrayMesh, one surface per paint)
## Run from the repo root:  $GODOT --headless --path . -s tools/scifi_art/bake_scifi_models.gd

const MODELS := preload("res://addons/openui/world3d/themes/scifi/scifi_models.gd")
const OUT := "res://addons/openui/world3d/themes/scifi/props/"


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var failed := 0
	for key in MODELS.FIGURES:
		var mesh := MODELS.figure(str(MODELS.FIGURES[key]))
		if ResourceSaver.save(mesh, OUT + "enemy_%s.res" % key) != OK: failed += 1
	for key in MODELS.WARES:
		if ResourceSaver.save(MODELS.ware(key, null), OUT + "item_%s.res" % key) != OK: failed += 1
	print("baked sci-fi models, failures: %d" % failed)
	quit(1 if failed > 0 else 0)

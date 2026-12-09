class_name OpenUIWorldAssetBundle
extends RefCounted

const BUNDLE_ROOT := "res://addons/openui/world3d/assets"
const LEGACY_ROOT := "res://assets"
const SENTINELS := [
	"fonts/im_fell_english/IMFellEnglish-Regular.ttf",
	"kaykit_skeletons/Skeleton_Warrior.glb",
]

static var _ensured := false


static func addon_path(relative_path: String) -> String:
	return BUNDLE_ROOT.path_join(relative_path)


static func resolve_path(relative_path: String) -> String:
	var addon := addon_path(relative_path)
	if ResourceLoader.exists(addon):
		return addon
	return LEGACY_ROOT.path_join(relative_path)


static func ensure_legacy_assets() -> void:
	if _ensured:
		return
	_ensured = true
	if _legacy_ready():
		return
	var source_root := ProjectSettings.globalize_path(BUNDLE_ROOT)
	if not DirAccess.dir_exists_absolute(source_root):
		return
	var target_root := ProjectSettings.globalize_path(LEGACY_ROOT)
	var status := _copy_missing_recursive(source_root, target_root)
	if status != OK and status != ERR_ALREADY_EXISTS:
		push_warning("OpenUI world assets could not mirror into res://assets (error %d)" % status)


static func _legacy_ready() -> bool:
	for relative in SENTINELS:
		if not ResourceLoader.exists(LEGACY_ROOT.path_join(relative)):
			return false
	return true


static func _copy_missing_recursive(source_path: String, target_path: String) -> int:
	var make_dir_error := DirAccess.make_dir_recursive_absolute(target_path)
	if make_dir_error != OK and make_dir_error != ERR_ALREADY_EXISTS:
		return make_dir_error
	var source := DirAccess.open(source_path)
	if source == null:
		return ERR_CANT_OPEN
	source.list_dir_begin()
	var name := source.get_next()
	while not name.is_empty():
		if name.begins_with("."):
			name = source.get_next()
			continue
		var from := source_path.path_join(name)
		var to := target_path.path_join(name)
		var error := OK
		if source.current_is_dir():
			error = _copy_missing_recursive(from, to)
		elif not FileAccess.file_exists(to):
			error = _copy_file(from, to)
		if error != OK and error != ERR_ALREADY_EXISTS:
			source.list_dir_end()
			return error
		name = source.get_next()
	source.list_dir_end()
	return OK


static func _copy_file(source_path: String, target_path: String) -> int:
	var source := FileAccess.open(source_path, FileAccess.READ)
	if source == null:
		return ERR_CANT_OPEN
	var bytes := source.get_buffer(source.get_length())
	source.close()
	var target := FileAccess.open(target_path, FileAccess.WRITE)
	if target == null:
		return ERR_CANT_OPEN
	target.store_buffer(bytes)
	target.close()
	return OK

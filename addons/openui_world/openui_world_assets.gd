class_name OpenUIWorldAssets
extends RefCounted

## The model-facing world vocabulary. Values are PackedScenes, not paths in the
## language sent to a model. A host can replace or extend this table with
## register_asset().
const WORLD_ASSET_BUNDLE := preload("res://addons/openui/world3d/openui_world_asset_bundle.gd")

const DEFAULT_RELATIVE := {
	"skeleton_warrior": "kaykit_skeletons/Skeleton_Warrior.glb",
	"skeleton_minion": "kaykit_skeletons/Skeleton_Minion.glb",
	"skeleton_rogue": "kaykit_skeletons/Skeleton_Rogue.glb",
	"skeleton_mage": "kaykit_skeletons/Skeleton_Mage.glb",
	"sword": "kaykit_adventurers/items/sword_1handed.gltf",
	"axe": "kaykit_adventurers/items/axe_1handed.gltf",
	"shield": "kaykit_adventurers/items/shield_round_color.gltf",
	"potion": "kaykit_dungeon/bottle_A_labeled_green.gltf.glb",
	"helmet": "kaykit_adventurers/characters/Barbarian.glb",
	"bow": "kaykit_adventurers/items/crossbow_1handed.gltf",
	"staff": "kaykit_adventurers/items/staff.gltf",
	"chest": "kaykit_dungeon/chest.gltf.glb",
	"coin_purse": "kaykit_dungeon/coin.gltf.glb",
	"lantern": "kaykit_dungeon/candle_lit.gltf.glb",
	"scroll": "kaykit_adventurers/items/spellbook_closed.gltf",
	# The dungeon chest is a tangible CC0 loot prop and reads better than a
	# recoloured bottle when a host asks for a relic.
	"relic": "kaykit_dungeon/chest.gltf.glb",
	"crate": "kaykit_dungeon/box_small.gltf.glb",
}

var _assets: Dictionary = {}
var _warned: Dictionary = {}


func _init() -> void:
	for key in DEFAULT_RELATIVE:
		var path := WORLD_ASSET_BUNDLE.resolve_path(str(DEFAULT_RELATIVE[key]))
		if ResourceLoader.exists(path):
			_assets[key] = load(path)


func register_asset(key: String, resource: Resource) -> void:
	var normalized := key.strip_edges().to_lower()
	if normalized.is_empty() or resource == null:
		push_warning("OpenUI world asset registration ignored: empty key or resource")
		return
	_assets[normalized] = resource


func resolve(requested: String, fallback_key := "crate") -> Dictionary:
	var key := requested.strip_edges().to_lower()
	if key.begins_with("res://"):
		var mapped := key
		if key.begins_with("res://assets/"):
			var relative := key.trim_prefix("res://assets/")
			mapped = WORLD_ASSET_BUNDLE.resolve_path(relative)
		var legacy := load(mapped) if ResourceLoader.exists(mapped) else null
		if legacy != null:
			return {"key": key, "resource": legacy, "legacy": true}
		_warn_unknown(key, fallback_key)
	elif _assets.has(key):
		return {"key": key, "resource": _assets[key], "legacy": false}
	else:
		_warn_unknown(key, fallback_key)
	var fallback: Variant = _assets.get(fallback_key.to_lower())
	return {"key": fallback_key.to_lower(), "resource": fallback, "legacy": false}


func has_asset(key: String) -> bool:
	return _assets.has(key.strip_edges().to_lower())


func _warn_unknown(key: String, fallback_key: String) -> void:
	if key.is_empty() or _warned.has(key) or _looks_like_stream_prefix(key): return
	_warned[key] = true
	push_warning("Unknown OpenUI world asset '%s'; using '%s'." % [key, fallback_key])


func _looks_like_stream_prefix(key: String) -> bool:
	for known in _assets:
		if str(known).begins_with(key): return true
	return false

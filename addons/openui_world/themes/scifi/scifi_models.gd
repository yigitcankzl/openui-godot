extends RefCounted

## The sci-fi theme's names for the model vocabulary, and its map landmarks. The hostile
## figures and the wares themselves are CC0 models (props/enemy_<key>.tscn, props/item_<key>.tscn,
## listed in theme.tres); the map landmarks are baked CC0 models too (props/land_<kind>.res).

const KIT := preload("res://addons/openui_world/themes/scifi/scifi_kit.gd")


# ------------------------------------------------------------------ hostile figures

## Model vocabulary key -> figure id. Unknown keys return "" and get the honest fallback.
const FIGURES := {
	"skeleton_warrior": "sentinel",
	"skeleton_minion": "drone",
	"skeleton_rogue": "stalker",
	"skeleton_mage": "oracle",
}

## Readable class names shown under the enemy's own name.
const CLASS_NAMES := {
	"sentinel": "SKELETON WARRIOR",
	"drone": "SKELETON MINION",
	"stalker": "SKELETON ROGUE",
	"oracle": "SKELETON MAGE",
}


# ------------------------------------------------------------------ map landmarks (holograms)

static func landmark_kind(map_kind: String) -> String:
	match map_kind:
		"tree", "forest", "wood", "woods", "marsh", "swamp", "garden", "farm": return "flora"
		"tower", "keep", "castle", "fort", "spire", "station": return "tower"
		"cave", "dungeon", "mine", "vault", "crypt", "bunker": return "bunker"
		"city", "town", "village", "camp", "inn", "port", "market": return "city"
		"river", "bridge", "ferry", "lake", "sea", "water": return "bridge"
		"mountain", "hill", "peak", "pass", "ridge": return "ridge"
	return "beacon"


## A CC0 model baked small (props/land_<kind>.res, tools/scifi_art/bake_scifi_props.gd); the
## faceted primitives below stand in only when that file is missing.
static func landmark(kind: String) -> ArrayMesh:
	var baked := "res://addons/openui_world/themes/scifi/props/land_%s.res" % kind
	if ResourceLoader.exists(baked): return load(baked) as ArrayMesh
	return KIT.cached("land_" + kind, func() -> ArrayMesh: return _landmark(kind))


static func _landmark(kind: String) -> ArrayMesh:
	var p := []
	match kind:
		"tower":
			p.append([KIT.cyl(0.032, 0.05, 0.28, 6), KIT.xf(Vector3(0, 0.14, 0))])
			p.append([KIT.cyl(0.075, 0.075, 0.018, 6), KIT.xf(Vector3(0, 0.22, 0))])
			p.append([KIT.cyl(0.0, 0.014, 0.12, 4), KIT.xf(Vector3(0, 0.34, 0))])
			p.append([KIT.cyl(0.07, 0.08, 0.02, 6), KIT.xf(Vector3(0, 0.01, 0))])
		"flora":
			for t in [[Vector3(-0.05, 0, 0.02), 0.17], [Vector3(0.045, 0, -0.03), 0.22], [Vector3(0.02, 0, 0.06), 0.13]]:
				var at: Vector3 = t[0]
				var h: float = t[1]
				p.append([KIT.cyl(0.0, 0.05, h, 5), KIT.xf(at + Vector3(0, h * 0.5 + 0.03, 0))])
				p.append([KIT.cyl(0.008, 0.008, 0.04, 4), KIT.xf(at + Vector3(0, 0.02, 0))])
		"bunker":
			var dome := SphereMesh.new()
			dome.radius = 0.11
			dome.height = 0.11
			dome.is_hemisphere = true
			dome.radial_segments = 8
			dome.rings = 2
			p.append([dome, KIT.xf(Vector3.ZERO)])
			p.append([KIT.box(Vector3(0.06, 0.06, 0.06)), KIT.xf(Vector3(0, 0.03, 0.09))])
			p.append([KIT.cyl(0.13, 0.14, 0.012, 8), KIT.xf(Vector3(0, 0.006, 0))])
		"city":
			for b in [[Vector3(-0.06, 0, -0.03), Vector3(0.06, 0.2, 0.06)], [Vector3(0.03, 0, -0.05), Vector3(0.07, 0.28, 0.06)], [Vector3(0.07, 0, 0.05), Vector3(0.06, 0.12, 0.07)], [Vector3(-0.03, 0, 0.06), Vector3(0.07, 0.09, 0.06)]]:
				var at: Vector3 = b[0]
				var sz: Vector3 = b[1]
				p.append([KIT.box(sz), KIT.xf(at + Vector3(0, sz.y * 0.5, 0))])
			p.append([KIT.cyl(0.003, 0.003, 0.1, 3), KIT.xf(Vector3(0.03, 0.33, -0.05))])
		"bridge":
			for s in [-1.0, 1.0]:
				p.append([KIT.box(Vector3(0.03, 0.12, 0.05)), KIT.xf(Vector3(0.09 * s, 0.06, 0))])
			p.append([KIT.box(Vector3(0.26, 0.018, 0.06)), KIT.xf(Vector3(0, 0.12, 0))])
			p.append([KIT.box(Vector3(0.26, 0.006, 0.004)), KIT.xf(Vector3(0, 0.16, 0.028))])
			p.append([KIT.box(Vector3(0.26, 0.006, 0.004)), KIT.xf(Vector3(0, 0.16, -0.028))])
		"ridge":
			p.append([KIT.cyl(0.0, 0.11, 0.22, 4), KIT.xf(Vector3(-0.03, 0.11, 0), Vector3(0, 45, 0))])
			p.append([KIT.cyl(0.0, 0.08, 0.15, 4), KIT.xf(Vector3(0.08, 0.075, 0.03), Vector3(0, 20, 0))])
		_:
			p.append([KIT.cyl(0.006, 0.006, 0.2, 4), KIT.xf(Vector3(0, 0.1, 0))])
			p.append([KIT.ball(0.035, 4, 2), KIT.xf(Vector3(0, 0.23, 0), Vector3.ZERO, Vector3(1, 1.5, 1))])
			p.append([KIT.cyl(0.05, 0.05, 0.01, 8), KIT.xf(Vector3(0, 0.005, 0))])
	return KIT.merge(p)


# ------------------------------------------------------------------ wares

## Built-in item vocabulary. Unknown keys get the supply crate and an UNCATALOGUED plate.
const WARES := ["sword", "axe", "shield", "potion", "helmet", "bow", "staff", "chest", "coin_purse", "lantern", "scroll", "relic", "crate"]

const WARE_NAMES := {
	"sword": "ARC BLADE", "axe": "BREACH RIFLE", "shield": "SHIELD PYLON", "potion": "STIM CANISTER",
	"helmet": "VISOR HELM", "bow": "RAIL RIFLE", "staff": "ARC PISTOL", "chest": "CARGO CASE",
	"coin_purse": "CREDIT CELLS", "lantern": "FIELD LAMP", "scroll": "DATA SLATE", "relic": "XENO CORE", "crate": "SUPPLY CRATE",
}

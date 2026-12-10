extends RefCounted

## The sci-fi theme's low-poly models, built from faceted primitives so the theme owns every
## silhouette: four hostile hologram figures (one per model vocabulary key), map landmarks,
## and the solid wares. Meshes are cached per key; nothing here depends on a scene file.

const KIT := preload("res://addons/openui/world3d/themes/scifi/scifi_kit.gd")


# ------------------------------------------------------------------ hostile figures (holograms)

## Model vocabulary key -> figure id. Unknown keys return "" and get the honest fallback.
const FIGURES := {
	"skeleton_warrior": "sentinel",
	"skeleton_minion": "drone",
	"skeleton_rogue": "stalker",
	"skeleton_mage": "oracle",
}

## Readable class names shown under the enemy's own name.
const CLASS_NAMES := {
	"sentinel": "SENTINEL FRAME",
	"drone": "PICKET DRONE",
	"stalker": "STALKER UNIT",
	"oracle": "ORACLE NODE",
}


static func figure(id: String) -> ArrayMesh:
	match id:
		"sentinel": return KIT.cached("fig_sentinel", _sentinel)
		"drone": return KIT.cached("fig_drone", _drone)
		"stalker": return KIT.cached("fig_stalker", _stalker)
		"oracle": return KIT.cached("fig_oracle", _oracle)
	return null


## Figure height in metres before the part's own scale.
static func figure_height(id: String) -> float:
	match id:
		"drone": return 0.66
		"stalker": return 0.74
		"oracle": return 1.1
	return 1.02


static func _sentinel() -> ArrayMesh:
	var p := []
	for s in [-1.0, 1.0]:
		p.append([KIT.box(Vector3(0.1, 0.04, 0.17)), KIT.xf(Vector3(0.085 * s, 0.02, 0.025))])
		p.append([KIT.box(Vector3(0.08, 0.25, 0.09)), KIT.xf(Vector3(0.085 * s, 0.165, 0.0), Vector3(-4, 0, 0))])
		p.append([KIT.box(Vector3(0.105, 0.2, 0.115)), KIT.xf(Vector3(0.09 * s, 0.38, 0.0), Vector3(6, 0, 3 * s))])
		p.append([KIT.box(Vector3(0.15, 0.075, 0.17)), KIT.xf(Vector3(0.25 * s, 0.83, 0.0), Vector3(0, 0, -16 * s))])
		p.append([KIT.box(Vector3(0.07, 0.2, 0.08)), KIT.xf(Vector3(0.275 * s, 0.69, 0.0), Vector3(0, 0, 6 * s))])
		p.append([KIT.box(Vector3(0.075, 0.19, 0.085)), KIT.xf(Vector3(0.3 * s, 0.51, 0.04), Vector3(-18, 0, 4 * s))])
	p.append([KIT.box(Vector3(0.25, 0.08, 0.15)), KIT.xf(Vector3(0, 0.49, 0))])
	p.append([KIT.prism(Vector3(0.44, 0.34, 0.21)), KIT.xf(Vector3(0, 0.68, 0), Vector3(0, 0, 180))])
	p.append([KIT.box(Vector3(0.2, 0.1, 0.06)), KIT.xf(Vector3(0, 0.76, 0.09), Vector3(-10, 0, 0))])
	p.append([KIT.cyl(0.03, 0.035, 0.05, 6), KIT.xf(Vector3(0, 0.87, 0))])
	p.append([KIT.ball(0.078, 4, 2), KIT.xf(Vector3(0, 0.955, 0), Vector3(0, 45, 0), Vector3(1.0, 1.3, 1.0))])
	p.append([KIT.box(Vector3(0.13, 0.022, 0.05)), KIT.xf(Vector3(0, 0.955, 0.055))])
	# a long cutter blade held low in the right hand, a hex buckler on the left
	p.append([KIT.box(Vector3(0.024, 0.58, 0.075)), KIT.xf(Vector3(0.33, 0.3, 0.13), Vector3(24, 0, -4))])
	p.append([KIT.box(Vector3(0.08, 0.03, 0.06)), KIT.xf(Vector3(0.315, 0.42, 0.08))])
	p.append([KIT.cyl(0.13, 0.13, 0.03, 6), KIT.xf(Vector3(-0.35, 0.53, 0.07), Vector3(90, 0, 12))])
	return KIT.merge(p)


static func _drone() -> ArrayMesh:
	var p := []
	var y := 0.44
	p.append([KIT.ball(0.17, 6, 3), KIT.xf(Vector3(0, y, 0), Vector3.ZERO, Vector3(1.0, 0.72, 1.0))])
	p.append([KIT.ring(0.07, 0.105, 8, 3), KIT.xf(Vector3(0, y, 0.12), Vector3(90, 0, 0))])
	p.append([KIT.ball(0.048, 6, 2), KIT.xf(Vector3(0, y, 0.13))])
	for i in 3:
		var a := deg_to_rad(90.0 + 120.0 * i)
		var at := Vector3(cos(a) * 0.17, y, sin(a) * 0.17 - 0.02)
		p.append([KIT.prism(Vector3(0.04, 0.2, 0.13)), KIT.xf(at, Vector3(0, -rad_to_deg(a) + 90.0, 90.0 if i == 0 else (-60.0 if i == 1 else 60.0)))])
	p.append([KIT.cyl(0.006, 0.008, 0.16, 4), KIT.xf(Vector3(0.04, y + 0.18, -0.03), Vector3(0, 0, -12))])
	p.append([KIT.ball(0.016, 4, 2), KIT.xf(Vector3(0.058, y + 0.265, -0.03))])
	p.append([KIT.cyl(0.045, 0.075, 0.06, 6), KIT.xf(Vector3(0, y - 0.13, 0))])
	return KIT.merge(p)


static func _stalker() -> ArrayMesh:
	var p := []
	p.append([KIT.box(Vector3(0.17, 0.14, 0.32)), KIT.xf(Vector3(0, 0.44, 0.02), Vector3(-14, 0, 0))])
	p.append([KIT.ball(0.13, 5, 3), KIT.xf(Vector3(0, 0.42, -0.24), Vector3(12, 0, 0), Vector3(0.9, 0.75, 1.45))])
	p.append([KIT.prism(Vector3(0.15, 0.2, 0.1)), KIT.xf(Vector3(0, 0.52, 0.24), Vector3(-80, 0, 0))])
	p.append([KIT.box(Vector3(0.11, 0.02, 0.03)), KIT.xf(Vector3(0, 0.55, 0.3))])
	for s in [-1.0, 1.0]:
		for z in [0.1, -0.12]:
			p.append([KIT.box(Vector3(0.035, 0.22, 0.035)), KIT.xf(Vector3(0.15 * s, 0.46, z), Vector3(0, 0, -55 * s))])
			p.append([KIT.box(Vector3(0.03, 0.34, 0.03)), KIT.xf(Vector3(0.29 * s, 0.25, z * 1.2), Vector3(0, 0, 12 * s))])
		# scythe forelimbs raised to strike
		p.append([KIT.box(Vector3(0.035, 0.26, 0.04)), KIT.xf(Vector3(0.1 * s, 0.62, 0.2), Vector3(-30, 0, -10 * s))])
		p.append([KIT.prism(Vector3(0.03, 0.34, 0.09), 0.1), KIT.xf(Vector3(0.13 * s, 0.66, 0.38), Vector3(-118, 0, -6 * s))])
	for i in 3:
		p.append([KIT.prism(Vector3(0.02, 0.07, 0.06)), KIT.xf(Vector3(0, 0.54 - i * 0.02, 0.06 - i * 0.12), Vector3(-10, 0, 0))])
	return KIT.merge(p)


static func _oracle() -> ArrayMesh:
	var p := []
	p.append([KIT.cyl(0.075, 0.23, 0.64, 6), KIT.xf(Vector3(0, 0.32, 0))])
	p.append([KIT.cyl(0.245, 0.25, 0.03, 6), KIT.xf(Vector3(0, 0.015, 0))])
	p.append([KIT.prism(Vector3(0.38, 0.15, 0.17)), KIT.xf(Vector3(0, 0.68, 0))])
	p.append([KIT.cyl(0.05, 0.1, 0.09, 6), KIT.xf(Vector3(0, 0.77, 0))])
	p.append([KIT.ball(0.085, 5, 3), KIT.xf(Vector3(0, 0.89, 0.0), Vector3.ZERO, Vector3(1, 1.15, 1))])
	p.append([KIT.ring(0.15, 0.17, 14, 3), KIT.xf(Vector3(0, 0.9, -0.07), Vector3(90, 0, 0))])
	p.append([KIT.cyl(0.012, 0.012, 1.02, 4), KIT.xf(Vector3(0.25, 0.51, 0.05))])
	p.append([KIT.ball(0.055, 4, 2), KIT.xf(Vector3(0.25, 1.06, 0.05), Vector3(0, 45, 0), Vector3(1, 1.7, 1))])
	p.append([KIT.box(Vector3(0.08, 0.2, 0.06)), KIT.xf(Vector3(0.2, 0.55, 0.04), Vector3(0, 0, 20))])
	return KIT.merge(p)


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


static func landmark(kind: String) -> ArrayMesh:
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


# ------------------------------------------------------------------ wares (solid low-poly)

## Built-in item vocabulary. Unknown keys get a crate stencilled with the requested name.
const WARES := ["sword", "axe", "shield", "potion", "helmet", "bow", "staff", "chest", "coin_purse", "lantern", "scroll", "relic", "crate"]

const WARE_NAMES := {
	"sword": "ARC BLADE", "axe": "BREACH CUTTER", "shield": "HEX SHIELD", "potion": "STIM CANISTER",
	"helmet": "VAC HELM", "bow": "RAIL CARBINE", "staff": "ARC ROD", "chest": "CARGO CASE",
	"coin_purse": "CREDIT CHITS", "lantern": "FIELD LAMP", "scroll": "DATA SLATE", "relic": "XENO SHARD", "crate": "SUPPLY CRATE",
}


## A ware mesh whose origin sits at its foot, roughly 0.3–0.45 m tall.
static func ware(key: String, theme: Resource) -> ArrayMesh:
	var hull := KIT.solid(KIT.color(theme, "hull", KIT.HULL), 0.55)
	var dark := KIT.solid(KIT.color(theme, "outline", KIT.STEEL).darkened(0.25), 0.45, 0.35)
	var glow := KIT.emissive(KIT.cyan(theme), 1.7)
	var soft := KIT.emissive(KIT.cyan(theme), 0.9)
	var parts := {hull: [], dark: [], glow: [], soft: []}
	match key:
		"sword":
			parts[dark].append([KIT.box(Vector3(0.036, 0.13, 0.036)), KIT.xf(Vector3(0, 0.065, 0))])
			parts[hull].append([KIT.box(Vector3(0.13, 0.026, 0.055)), KIT.xf(Vector3(0, 0.14, 0))])
			parts[hull].append([KIT.cyl(0.024, 0.02, 0.05, 6), KIT.xf(Vector3(0, 0.177, 0))])
			parts[glow].append([KIT.box(Vector3(0.022, 0.42, 0.05)), KIT.xf(Vector3(0, 0.41, 0))])
			parts[dark].append([KIT.cyl(0.026, 0.026, 0.02, 6), KIT.xf(Vector3(0, 0.0, 0))])
		"axe":
			parts[dark].append([KIT.box(Vector3(0.032, 0.46, 0.032)), KIT.xf(Vector3(0, 0.23, 0))])
			parts[hull].append([KIT.prism(Vector3(0.15, 0.17, 0.035), 0.0), KIT.xf(Vector3(0.075, 0.38, 0), Vector3(0, 0, -90))])
			parts[glow].append([KIT.box(Vector3(0.012, 0.17, 0.04)), KIT.xf(Vector3(0.156, 0.38, 0))])
			parts[hull].append([KIT.box(Vector3(0.05, 0.05, 0.05)), KIT.xf(Vector3(0, 0.44, 0))])
		"shield":
			parts[hull].append([KIT.cyl(0.2, 0.2, 0.04, 6), KIT.xf(Vector3(0, 0.22, 0), Vector3(90, 0, 0))])
			parts[dark].append([KIT.cyl(0.15, 0.15, 0.046, 6), KIT.xf(Vector3(0, 0.22, 0), Vector3(90, 0, 0))])
			parts[glow].append([KIT.cyl(0.045, 0.045, 0.06, 6), KIT.xf(Vector3(0, 0.22, 0), Vector3(90, 0, 0))])
			parts[glow].append([KIT.box(Vector3(0.012, 0.2, 0.05)), KIT.xf(Vector3(0, 0.22, 0))])
		"potion":
			parts[soft].append([KIT.cyl(0.055, 0.055, 0.17, 8), KIT.xf(Vector3(0, 0.14, 0))])
			parts[hull].append([KIT.cyl(0.068, 0.068, 0.04, 8), KIT.xf(Vector3(0, 0.035, 0))])
			parts[hull].append([KIT.cyl(0.05, 0.068, 0.04, 8), KIT.xf(Vector3(0, 0.245, 0))])
			parts[dark].append([KIT.cyl(0.02, 0.02, 0.05, 6), KIT.xf(Vector3(0, 0.29, 0))])
			parts[dark].append([KIT.box(Vector3(0.014, 0.17, 0.126)), KIT.xf(Vector3(0, 0.14, 0))])
		"helmet":
			var dome := SphereMesh.new()
			dome.radius = 0.15
			dome.height = 0.15
			dome.is_hemisphere = true
			dome.radial_segments = 8
			dome.rings = 3
			parts[hull].append([dome, KIT.xf(Vector3(0, 0.12, 0))])
			parts[dark].append([KIT.cyl(0.15, 0.13, 0.12, 8), KIT.xf(Vector3(0, 0.06, 0))])
			parts[glow].append([KIT.box(Vector3(0.2, 0.05, 0.05)), KIT.xf(Vector3(0, 0.13, 0.12))])
			for s in [-1.0, 1.0]:
				parts[hull].append([KIT.cyl(0.04, 0.04, 0.03, 6), KIT.xf(Vector3(0.15 * s, 0.11, 0), Vector3(0, 0, 90))])
		"bow":
			parts[hull].append([KIT.box(Vector3(0.06, 0.075, 0.34)), KIT.xf(Vector3(0, 0.2, 0))])
			parts[dark].append([KIT.box(Vector3(0.05, 0.1, 0.12)), KIT.xf(Vector3(0, 0.17, -0.2), Vector3(-12, 0, 0))])
			parts[dark].append([KIT.cyl(0.016, 0.016, 0.3, 6), KIT.xf(Vector3(0, 0.21, 0.3), Vector3(90, 0, 0))])
			parts[glow].append([KIT.box(Vector3(0.012, 0.012, 0.42)), KIT.xf(Vector3(0.034, 0.22, 0.1))])
			parts[glow].append([KIT.box(Vector3(0.012, 0.012, 0.42)), KIT.xf(Vector3(-0.034, 0.22, 0.1))])
			parts[dark].append([KIT.box(Vector3(0.035, 0.09, 0.04)), KIT.xf(Vector3(0, 0.13, -0.04), Vector3(15, 0, 0))])
		"staff":
			parts[dark].append([KIT.cyl(0.014, 0.014, 0.56, 6), KIT.xf(Vector3(0, 0.28, 0))])
			parts[hull].append([KIT.cyl(0.03, 0.022, 0.05, 6), KIT.xf(Vector3(0, 0.55, 0))])
			parts[glow].append([KIT.ball(0.045, 4, 2), KIT.xf(Vector3(0, 0.64, 0), Vector3(0, 45, 0), Vector3(1, 1.8, 1))])
			parts[hull].append([KIT.ring(0.06, 0.07, 10, 3), KIT.xf(Vector3(0, 0.64, 0), Vector3(90, 0, 0))])
		"chest":
			parts[hull].append([KIT.box(Vector3(0.42, 0.2, 0.26)), KIT.xf(Vector3(0, 0.1, 0))])
			parts[dark].append([KIT.box(Vector3(0.43, 0.014, 0.27)), KIT.xf(Vector3(0, 0.15, 0))])
			parts[glow].append([KIT.box(Vector3(0.06, 0.035, 0.012)), KIT.xf(Vector3(0, 0.12, 0.133))])
			for s in [-1.0, 1.0]:
				parts[dark].append([KIT.box(Vector3(0.03, 0.21, 0.27)), KIT.xf(Vector3(0.2 * s, 0.105, 0))])
		"coin_purse":
			for i in 5:
				parts[hull if i % 2 == 0 else dark].append([KIT.cyl(0.07, 0.07, 0.018, 6), KIT.xf(Vector3(0.005 * (i % 2), 0.009 + i * 0.019, 0), Vector3(0, i * 9, 0))])
			parts[glow].append([KIT.cyl(0.03, 0.03, 0.004, 6), KIT.xf(Vector3(0, 0.097, 0))])
		"lantern":
			parts[dark].append([KIT.cyl(0.07, 0.08, 0.045, 6), KIT.xf(Vector3(0, 0.022, 0))])
			parts[glow].append([KIT.cyl(0.048, 0.048, 0.13, 6), KIT.xf(Vector3(0, 0.11, 0))])
			parts[dark].append([KIT.cyl(0.04, 0.065, 0.04, 6), KIT.xf(Vector3(0, 0.195, 0))])
			parts[hull].append([KIT.ring(0.045, 0.055, 10, 3), KIT.xf(Vector3(0, 0.25, 0), Vector3(0, 0, 90))])
		"scroll":
			parts[dark].append([KIT.box(Vector3(0.24, 0.3, 0.018)), KIT.xf(Vector3(0, 0.16, 0), Vector3(-14, 0, 0))])
			parts[soft].append([KIT.box(Vector3(0.2, 0.24, 0.006)), KIT.xf(Vector3(0, 0.165, 0.012), Vector3(-14, 0, 0))])
			parts[hull].append([KIT.box(Vector3(0.26, 0.03, 0.06)), KIT.xf(Vector3(0, 0.015, -0.02))])
		"relic":
			parts[glow].append([KIT.ball(0.075, 4, 2), KIT.xf(Vector3(0, 0.27, 0), Vector3(0, 45, 0), Vector3(1, 2.0, 1))])
			parts[hull].append([KIT.ring(0.13, 0.145, 16, 3), KIT.xf(Vector3(0, 0.27, 0), Vector3(70, 0, 15))])
			parts[dark].append([KIT.cyl(0.05, 0.09, 0.05, 6), KIT.xf(Vector3(0, 0.025, 0))])
		_:
			# crate, and the stand-in for anything not in the catalogue
			parts[hull].append([KIT.box(Vector3(0.3, 0.28, 0.3)), KIT.xf(Vector3(0, 0.14, 0))])
			for s in [-1.0, 1.0]:
				for t in [-1.0, 1.0]:
					parts[dark].append([KIT.box(Vector3(0.04, 0.29, 0.04)), KIT.xf(Vector3(0.14 * s, 0.145, 0.14 * t))])
			parts[dark].append([KIT.box(Vector3(0.31, 0.03, 0.31)), KIT.xf(Vector3(0, 0.27, 0))])
			parts[glow].append([KIT.box(Vector3(0.12, 0.016, 0.006)), KIT.xf(Vector3(0, 0.2, 0.152))])
	# one mesh, one surface per paint, so a ware is a single resource in part_visuals
	var out := ArrayMesh.new()
	for mat in parts:
		if (parts[mat] as Array).is_empty(): continue
		var merged := KIT.merge(parts[mat])
		if merged.get_surface_count() == 0: continue
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, merged.surface_get_arrays(0))
		out.surface_set_material(out.get_surface_count() - 1, mat)
	return out


## A ware ready to place: the theme's baked mesh when it has one, else built here.
static func ware_node(mesh: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = "Ware"
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return node

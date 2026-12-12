@tool
class_name OpenUIWorldComponents
extends RefCounted

const PARTS := "res://addons/openui_world/parts/"
const WORLD_ASSETS := preload("res://addons/openui_world/openui_world_assets.gd")
const WORLD_PART_EXTENSIONS := preload("res://addons/openui_world/openui_world_part_extensions.gd")
const ITEMS := "res://assets/kaykit_adventurers/items/"
const DUNGEON := "res://assets/kaykit_dungeon/"
const CHARACTERS := "res://assets/kaykit_adventurers/characters/"

const BUILT_INS := {
	"Counter": CounterPart,
	"Shelf": ShelfPart,
	"Board": BoardPart,
	"Table": TablePart,
	"Area": AreaPart,
	"Item": ItemPart,
	"PriceTag": PriceTagPart,
	"Say": SayPart,
	"CoinPile": CoinPilePart,
}

var assets: RefCounted = WORLD_ASSETS.new()
# Keep this typed as RefCounted: the extension script is intentionally loaded by
# preload, and relying on its global class_name makes first-run/headless imports
# sensitive to Godot's script-class cache order.
var part_extensions: RefCounted = WORLD_PART_EXTENSIONS.new()


func create(type_name: String) -> Node3D:
	if BUILT_INS.has(type_name):
		var built_in: Node3D = BUILT_INS[type_name].new()
		_configure_assets(built_in)
		return built_in
	if part_extensions.supports(type_name):
		var custom: Variant = part_extensions.create(type_name)
		if custom is Node3D:
			_configure_assets(custom as Node3D)
			return custom as Node3D
	var path := PARTS + type_name.to_snake_case() + ".gd"
	if ResourceLoader.exists(path):
		var script := load(path) as GDScript
		if script != null:
			var part: Variant = script.new()
			if part is Node3D:
				_configure_assets(part as Node3D)
				return part
	return null


func register_asset(key: String, resource: Resource) -> void:
	assets.register_asset(key, resource)


func register_part(name: String, script_or_scene: Variant, schema: Dictionary) -> bool:
	return part_extensions.register_part(name, script_or_scene, schema)


func extend_spec(base_spec: Dictionary) -> Dictionary:
	return part_extensions.extend_spec(base_spec)


func prompt_addendum() -> String:
	return part_extensions.prompt_addendum()


func _configure_assets(part: Node3D) -> void:
	if part.has_method("set_asset_registry"):
		part.call("set_asset_registry", assets)


func supports(type_name: String) -> bool:
	return BUILT_INS.has(type_name) \
		or part_extensions.supports(type_name) \
		or ResourceLoader.exists(PARTS + type_name.to_snake_case() + ".gd")


class WorldPart extends Node3D:
	signal activated(event: Dictionary)

	var props: Dictionary = {}
	var world_theme: OpenUIWorldTheme
	var _outline := StandardMaterial3D.new()

	func _init() -> void:
		_outline.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_outline.albedo_color = Color("ffd66b")
		_outline.emission_enabled = true
		_outline.emission = Color("ffb52e")
		_outline.emission_energy_multiplier = 2.5
		_outline.cull_mode = BaseMaterial3D.CULL_FRONT
		_outline.grow = true
		_outline.grow_amount = 0.018

	func configure(next: Dictionary) -> void:
		props = next

	func set_world_theme(next: OpenUIWorldTheme) -> void:
		world_theme = next

	func appear() -> void:
		if not is_inside_tree(): return
		if Engine.is_editor_hint():
			scale = Vector3.ONE
			return
		var target := scale
		scale = target * 0.01
		create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(self, "scale", target, 0.22)

	func disappear() -> void:
		if Engine.is_editor_hint():
			queue_free()
			return
		if not is_inside_tree():
			queue_free()
			return
		var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_property(self, "scale", scale * 0.05, 0.16)
		tween.parallel().tween_property(self, "position:z", position.z + 0.62, 0.22)
		tween.parallel().tween_property(self, "rotation:y", rotation.y + 0.34, 0.22)
		tween.tween_callback(queue_free)

	func set_focused(on: bool) -> void:
		for mesh in find_children("*", "MeshInstance3D", true, false):
			(mesh as MeshInstance3D).material_overlay = _outline if on else null

	func interaction_label() -> String:
		return ""

	func activate() -> void:
		activated.emit({"action": props.get("action"), "label": props.get("name", props.get("label", ""))})


class ContainerPart extends WorldPart:
	@export var spacing := 0.72:
		set(value):
			spacing = value
			if Engine.is_editor_hint() and not _syncing_exports:
				configure({"spacing": spacing})
	var _kind := "Area"
	var _syncing_exports := false

	func configure(next: Dictionary) -> void:
		super.configure(next)
		_syncing_exports = true
		spacing = float(next.get("spacing", 0.72))
		_syncing_exports = false

	func appear() -> void:
		pass

	func layout(parts: Array[Node3D], keys: Array[String]) -> void:
		var count := parts.size()
		for i in count:
			var part := parts[i]
			var target := Vector3((i - (count - 1) * 0.5) * spacing, 0, 0)
			if _kind == "Shelf": target = Vector3((i % 3 - min(count, 3) * 0.5 + 0.5) * spacing, (i / 3) * 0.65, 0)
			elif _kind == "Board": target = Vector3((i % 3 - 1) * spacing, 1.25 - (i / 3) * 0.62, 0)
			elif _kind == "Area": target = part.position
			part.position = target
			if _kind != "Area":
				var seed := hash(keys[i])
				part.rotation.y = deg_to_rad(float(posmod(seed, 13) - 6))
				part.rotation.z = deg_to_rad(float(posmod(seed / 13, 7) - 3))


class CounterPart extends ContainerPart:
	func _init() -> void: _kind = "Counter"

	func layout(parts: Array[Node3D], keys: Array[String]) -> void:
		var merchandise := 0
		for part in parts:
			if part.has_method("shop_slot_position"): merchandise += 1
		var slot := 0
		var derived_spacing := maxf(0.5, minf(spacing, 1.9 / maxi(merchandise, 1)))
		for i in parts.size():
			var part := parts[i]
			if part.has_method("shop_slot_position"):
				part.call("shop_slot_position", slot, merchandise, derived_spacing)
				slot += 1
			elif part.has_method("shop_coin_position"):
				part.call("shop_coin_position", merchandise)
			else:
				part.position = Vector3((i - (parts.size() - 1) * 0.5) * spacing, 0, 0)


class ShelfPart extends ContainerPart:
	func _init() -> void: _kind = "Shelf"


class BoardPart extends ContainerPart:
	func _init() -> void: _kind = "Board"


class TablePart extends ContainerPart:
	func _init() -> void: _kind = "Table"


class AreaPart extends ContainerPart:
	func _init() -> void: _kind = "Area"


class ItemPart extends WorldPart:
	var _visual := Node3D.new()
	var _tag: PriceTagPart
	var _display_mode := ""
	var _rarity := ""
	var _plinth: Node3D
	var _plinth_top := StandardMaterial3D.new()
	var _plinth_rim := StandardMaterial3D.new()
	var asset_registry: RefCounted
	var _asset_key := ""
	var _tint_key := "#ffffff"
	var _lifted := false
	var _syncing_exports := false

	@export var title: String = "Item":
		set(value):
			title = value
			_editor_reconfigure()
	@export_enum("sword", "axe", "shield", "potion", "helmet", "bow", "staff", "chest", "coin_purse", "scroll", "relic", "crate") var model: String = "sword":
		set(value):
			model = value
			_editor_reconfigure()
	@export var price: int = 0:
		set(value):
			price = max(0, value)
			_editor_reconfigure()
	@export var desc: String = "":
		set(value):
			desc = value
			_editor_reconfigure()
	@export var owned: bool = false:
		set(value):
			owned = value
			_editor_reconfigure()
	@export var tint: String = "#ffffff":
		set(value):
			tint = value
			_editor_reconfigure()
	@export var action: Dictionary = {}:
		set(value):
			action = value
			_editor_reconfigure()

	func _ready() -> void:
		_visual.name = "Model"
		add_child(_visual)
		_tag = PriceTagPart.new()
		_tag.name = "PriceTag"
		add_child(_tag)
		_tag.lay_flat(true)
		_tag.position = Vector3(0.0, 0.1, 0.14)
		var body := StaticBody3D.new()
		body.collision_layer = 8
		body.collision_mask = 0
		body.set_meta("openui_part", self)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.52, 0.5, 0.5)
		shape.shape = box
		shape.position.y = 0.26
		body.add_child(shape)
		add_child(body)
		configure(props)

	func set_asset_registry(registry: RefCounted) -> void:
		asset_registry = registry

	func set_world_theme(next: OpenUIWorldTheme) -> void:
		world_theme = next
		if _tag != null: _tag.set_world_theme(next)
		_style_plinth()
		if is_node_ready() and not _asset_key.is_empty():
			_build_model(_asset_key)
			_apply_tint(_tint_key if not _tint_key.is_empty() else "#ffffff")

	## "tabletop": the ware stands on a small round base with a folded tent card in front
	## (hosts opt in per anchor with anchor.set_meta("openui_item_display", "tabletop")).
	## "" keeps the counter look: tag hanging from the counter lip.
	func set_display_mode(mode: String) -> void:
		if mode == _display_mode: return
		_display_mode = mode
		if mode == "tabletop":
			if _plinth == null: _build_plinth()
			var plinth: Variant = world_theme.style("Item", "plinth", true) if world_theme != null else true
			_plinth.visible = plinth if plinth is bool else true
			if _tag != null:
				_tag.stand_up()
				_tag.position = Vector3(0.0, 0.0, 0.3)
				_tag.scale = Vector3.ONE * 0.9
				_tag.rotation = Vector3.ZERO
			rotation = Vector3.ZERO
		elif _plinth != null:
			_plinth.visible = false
		if is_node_ready() and not _asset_key.is_empty():
			_build_model(_asset_key)
			_apply_tint(_tint_key if not _tint_key.is_empty() else "#ffffff")

	func _build_plinth() -> void:
		_plinth = Node3D.new()
		_plinth.name = "Plinth"
		add_child(_plinth)
		var top := MeshInstance3D.new()
		var top_mesh := CylinderMesh.new()
		top_mesh.top_radius = 0.17
		top_mesh.bottom_radius = 0.185
		top_mesh.height = 0.035
		top_mesh.radial_segments = 36
		top.mesh = top_mesh
		top.position.y = 0.0175
		top.material_override = _plinth_top
		_plinth.add_child(top)
		var rim := MeshInstance3D.new()
		var rim_mesh := CylinderMesh.new()
		rim_mesh.top_radius = 0.19
		rim_mesh.bottom_radius = 0.19
		rim_mesh.height = 0.012
		rim_mesh.radial_segments = 36
		rim.mesh = rim_mesh
		rim.position.y = 0.006
		rim.material_override = _plinth_rim
		_plinth.add_child(rim)
		_style_plinth()

	func _style_plinth() -> void:
		var base: Variant = world_theme.style("Item", "display_base", null) if world_theme != null else null
		_plinth_top.albedo_color = base if base is Color else Color("2a2420")
		_plinth_top.roughness = 0.6
		_plinth_rim.albedo_color = rarity_color(_rarity, world_theme)
		# A named rarity glows faintly so it still reads in a dark room.
		_plinth_rim.emission_enabled = not _rarity.is_empty() and _rarity != "common"
		_plinth_rim.emission = _plinth_rim.albedo_color
		_plinth_rim.emission_energy_multiplier = 0.6
		_plinth_rim.roughness = 0.4
		_plinth_rim.metallic = 0.3

	func configure(next: Dictionary) -> void:
		super.configure(next)
		_sync_exports_from_props()
		var key := str(next.get("model", next.get("name", ""))).to_lower()
		var next_tint := str(next.get("tint", "#ffffff"))
		var rebuilt := false
		if key != _asset_key and is_node_ready():
			_asset_key = key
			_tint_key = ""
			_build_model(key)
			rebuilt = true
		if is_node_ready() and _tint_key != next_tint:
			if not rebuilt and key == _asset_key: _build_model(key)
			_tint_key = next_tint
			_apply_tint(next_tint)
		var next_rarity := str(next.get("rarity", "")).to_lower()
		if next_rarity != _rarity:
			_rarity = next_rarity
			if _plinth != null: _style_plinth()
		if _tag != null:
			_tag.configure({
				"text": str(next.get("name", "Item")),
				"price": 0 if bool(next.get("owned", false)) else next.get("price", 0),
				"owned": bool(next.get("owned", false)),
			})

	## Plinth rim colour for a rarity: a theme may set Item styles "rarity_<name>"; the defaults
	## climb from muted through success and blue to the accent.
	static func rarity_color(rarity: String, theme_res: OpenUIWorldTheme) -> Color:
		var accent := theme_res.color("accent", Color("e8913a")) if theme_res != null else Color("e8913a")
		if rarity.is_empty(): return accent
		var themed: Variant = theme_res.style("Item", "rarity_" + rarity, null) if theme_res != null else null
		if themed is Color: return themed
		match rarity:
			"common": return theme_res.color("muted", Color("8a7a66")) if theme_res != null else Color("8a7a66")
			"fine": return theme_res.color("success", Color("7f9a55")) if theme_res != null else Color("7f9a55")
			"rare": return Color("5b7fa6")
		return accent

	func shop_slot_position(index: int, count: int, slot_spacing: float) -> void:
		if _lifted: return
		var spread := minf(slot_spacing, 0.78)
		var x := (index - (count - 1) * 0.5) * spread
		var arc := [0.04, 0.1, 0.1, 0.04]
		var z := float(arc[mini(index, arc.size() - 1)]) if count > 2 else 0.04
		position = Vector3(x, 0.0, z)
		if _display_mode == "tabletop":
			rotation = Vector3.ZERO  # the plinth and tent card keep their own pose on every relayout
			return
		if _tag != null:
			_tag.lay_flat(false)
			_tag.position = Vector3(0.0, -0.085, 0.34 - z)
		rotation = Vector3(0, deg_to_rad(float(index - (count - 1) * 0.5) * -5.0), 0)

	func shop_coin_position(count: int) -> void:
		position = Vector3(1.28, 0.0, 0.12)

	func is_lifted() -> bool:
		return _lifted

	func lift_to_hand(hand: Node3D) -> void:
		if _lifted or hand == null: return
		_lifted = true
		if Engine.is_editor_hint():
			_visual.global_position = hand.global_position
			_visual.scale = Vector3.ONE * 0.55
			_visual.visible = false
			return
		# Shop wares leave the counter and the tag stays behind with its SOLD stamp; loot takes its tag along.
		if _tag != null and _is_loot():
			var tag_tween := _tag.create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tag_tween.tween_property(_tag, "scale", Vector3.ONE * 0.05, 0.3)
			tag_tween.chain().tween_callback(func() -> void: _tag.visible = false)
		var start := _visual.global_position
		var finish := hand.global_position
		var control := start.lerp(finish, 0.45) + Vector3(0, 0.55, 0)
		var tween := create_tween()
		tween.tween_method(func(t: float) -> void:
			var a := start.lerp(control, t)
			var b := control.lerp(finish, t)
			_visual.global_position = a.lerp(b, t)
			_visual.scale = Vector3.ONE * lerpf(1.0, 0.55, t)
			_visual.rotation.y = t * 2.4, 0.0, 1.0, 0.52).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tween.tween_callback(func() -> void: _visual.visible = false)

	func appear() -> void:
		if not is_inside_tree(): return
		if Engine.is_editor_hint():
			_visual.position.y = 0.0
			return
		_visual.position.y = 0.42 # a short drop that stays inside the camera frame
		_visual.rotation.y += 0.35
		var tween := create_tween().set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tween.tween_property(_visual, "position:y", 0.0, 0.48)
		tween.parallel().tween_property(_visual, "rotation:y", _visual.rotation.y - 0.35, 0.48)
		tween.tween_callback(_dust)

	func _is_loot() -> bool:
		var plan: Variant = props.get("action")
		return plan is Dictionary and str(plan.get("kind", "")) == "take_loot"

	func interaction_label() -> String:
		if _lifted or bool(props.get("owned", false)): return ""
		var plan: Variant = props.get("action")
		var lexicon := world_theme if world_theme != null else OpenUIWorldTheme.new()
		var shown := str(props.get("name", "Item"))
		if plan is Dictionary and str(plan.get("kind", "")) == "take_loot": return lexicon.item_prompt(shown, 0, true)
		var item_name := shown.to_lower()
		if item_name.contains("relic") or item_name.contains("sigil") or item_name.contains("loot"):
			return lexicon.item_prompt(shown, 0, true)
		return lexicon.item_prompt(shown, int(props.get("price", 0)))

	func activate() -> void:
		if bool(props.get("owned", false)): return
		super.activate()

	func purchase_juice() -> void:
		# The HUD coins and the SOLD stamp carry the moment; the tag just gets a nudge.
		if _tag != null and _tag.has_method("nudge"): _tag.call("nudge")

	func _editor_reconfigure() -> void:
		if not Engine.is_editor_hint() or _syncing_exports:
			return
		configure(_props_from_exports())

	func _sync_exports_from_props() -> void:
		_syncing_exports = true
		title = str(props.get("name", title))
		model = str(props.get("model", model))
		price = max(0, int(props.get("price", price)))
		desc = str(props.get("desc", desc))
		owned = bool(props.get("owned", owned))
		tint = str(props.get("tint", tint))
		action = props.get("action", action) if props.get("action", action) is Dictionary else {}
		_syncing_exports = false

	func _props_from_exports() -> Dictionary:
		return {
			"name": title,
			"model": model,
			"price": price,
			"desc": desc,
			"owned": owned,
			"tint": tint,
			"action": action,
		}

	func _build_model(key: String) -> void:
		for child in _visual.get_children():
			# out of the tree now, so _apply_tint below only tints the new model
			_visual.remove_child(child)
			_drop_tints(child)
			child.queue_free()
		var resolved: Dictionary
		if world_theme != null:
			var themed := world_theme.visual("Item", key)
			resolved = {"resource": themed, "key": key} if themed != null else {"resource": null, "key": key, "unknown": true}
		else:
			resolved = asset_registry.call("resolve", key, "crate") if asset_registry != null else _legacy_model(key)
		var config: Dictionary = resolved
		var packed := config.get("resource") as PackedScene
		if packed == null:
			_build_item_fallback(key)
			return
		var model := packed.instantiate() as Node3D
		model.scale = Vector3.ONE * _item_model_scale(key)
		model.position = _item_model_offset(key)
		model.rotation = _item_model_rotation(key)
		if bool(config.get("helmet", false)):
			for mesh in model.find_children("*", "MeshInstance3D", true, false):
				(mesh as MeshInstance3D).visible = mesh.name == "Barbarian_Hat"
		if _display_mode == "tabletop": _tabletop_pose(model, key)
		_visual.add_child(model)
		if (key == "relic" or key == "sigil") and world_theme == null: _make_relic_glow(model)
		elif key == "relic" or key == "sigil": _slow_turn(model)

	## On a tabletop base weapons lie across the base, everything else stands on it.
	func _tabletop_pose(model: Node3D, key: String) -> void:
		var lift := 0.035 if _plinth != null and _plinth.visible else 0.0
		match key:
			"sword", "axe", "staff", "bow":
				model.rotation = Vector3(deg_to_rad(-90.0), deg_to_rad(-38.0), 0.0)
				model.position = Vector3(0.1, lift + 0.025, 0.12)
				model.scale = Vector3.ONE * 0.5
			"shield":
				model.rotation = Vector3(deg_to_rad(-62.0), 0.0, 0.0)
				model.position = Vector3(0.0, lift + 0.12, -0.02)
			_:
				model.position.y += lift
		if world_theme != null and world_theme.has_visual("Item", key):
			var themed_scale: Variant = world_theme.style("Item", "scale_" + key, null)
			if themed_scale != null: model.scale = Vector3.ONE * float(themed_scale)

	func _slow_turn(model: Node3D) -> void:
		if Engine.is_editor_hint() or not is_inside_tree(): return
		model.create_tween().set_loops().tween_property(model, "rotation:y", TAU, 14.0).as_relative()

	func _build_item_fallback(key: String) -> void:
		var accent := world_theme.color("accent", Color("d79a3d")) if world_theme != null else Color("d79a3d")
		var ink := world_theme.color("ink", Color("f2e9d4")) if world_theme != null else Color("f2e9d4")
		var stand := MeshInstance3D.new()
		var stand_mesh := BoxMesh.new()
		stand_mesh.size = Vector3(0.34, 0.42, 0.12)
		stand.mesh = stand_mesh
		stand.position = Vector3(0, 0.21, 0)
		var material := StandardMaterial3D.new()
		material.albedo_color = accent.darkened(0.28)
		material.roughness = 0.6
		stand.material_override = material
		_visual.add_child(stand)
		var mark := MeshInstance3D.new()
		var mark_mesh := CylinderMesh.new()
		mark_mesh.top_radius = 0.075
		mark_mesh.bottom_radius = 0.075
		mark_mesh.height = 0.012
		mark.mesh = mark_mesh
		mark.position = Vector3(0, 0.43, 0)
		var mark_mat := StandardMaterial3D.new()
		mark_mat.albedo_color = ink
		mark_mat.emission_enabled = true
		mark_mat.emission = accent
		mark_mat.emission_energy_multiplier = 0.4
		mark.material_override = mark_mat
		_visual.add_child(mark)

	func _notification(what: int) -> void:
		# leaving for good (a new answer replaced the shop): release the tinted copies first too
		if what == NOTIFICATION_PREDELETE and is_instance_valid(_visual): _drop_tints(_visual)

	## Releases the tinted copies while their mesh instance still exists: a copy freed together
	## with its instance leaves the renderer a stale material (Compatibility, the web build, logs
	## 'Parameter "material" is null').
	func _drop_tints(model: Node) -> void:
		for mesh in model.find_children("*", "MeshInstance3D", true, false) + ([model] if model is MeshInstance3D else []):
			var instance := mesh as MeshInstance3D
			for i in instance.get_surface_override_material_count(): instance.set_surface_override_material(i, null)

	func _apply_tint(value: String) -> void:
		var tint_color := Color.from_string(value, Color(1, 1, 1, 1))
		for mesh in _visual.find_children("*", "MeshInstance3D", true, false):
			var instance := mesh as MeshInstance3D
			if instance.mesh == null: continue
			for i in instance.mesh.get_surface_count():
				var active := instance.get_active_material(i) as StandardMaterial3D
				if active == null: continue
				var material := active.duplicate() as StandardMaterial3D
				material.albedo_color = material.albedo_color * tint_color
				instance.set_surface_override_material(i, material)

	## A moonlit relic: cool emissive glass, a soft light and a slow float so it pops against warm coins.
	func _make_relic_glow(model: Node3D) -> void:
		for mesh in model.find_children("*", "MeshInstance3D", true, false):
			var instance := mesh as MeshInstance3D
			for i in instance.mesh.get_surface_count():
				var base := instance.get_active_material(i) as StandardMaterial3D
				if base == null: continue
				var glow := base.duplicate() as StandardMaterial3D
				glow.albedo_color = Color("7fa8e8")
				glow.emission_enabled = true
				glow.emission = Color("7fb2ff")
				glow.emission_energy_multiplier = 0.55
				instance.set_surface_override_material(i, glow)
		var light := OmniLight3D.new()
		light.light_color = Color("9cc4ff")
		light.light_energy = 1.4
		light.omni_range = 1.5
		light.position = Vector3(0, 0.3, 0.05)
		_visual.add_child(light)
		model.position.y = 0.1
		var bob := model.create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		bob.tween_property(model, "position:y", 0.13, 1.3)
		bob.tween_property(model, "position:y", 0.08, 1.3)
		model.create_tween().set_loops().tween_property(model, "rotation:y", TAU, 9.0).as_relative()

	func _legacy_model(key: String) -> Dictionary:
		var path := DUNGEON + "box_small.gltf.glb"
		if key.contains("shield"): path = ITEMS + "shield_round_color.gltf"
		elif key.contains("potion") or key.contains("heal"): path = DUNGEON + "bottle_A_labeled_green.gltf.glb"
		elif key.contains("helm"): path = CHARACTERS + "Barbarian.glb"
		elif key.contains("sword") or key.contains("blade") or key.contains("dagger"): path = ITEMS + "sword_1handed.gltf"
		return {"resource": load(path) if ResourceLoader.exists(path) else null}

	func _item_model_scale(key: String) -> float:
		if world_theme != null and world_theme.has_visual("Item", key):
			var themed: Variant = world_theme.style("Item", "scale_" + key, null)
			if themed != null: return float(themed)
		if key == "helmet": return 1.3
		if key == "potion": return 0.5
		if key == "shield": return 0.4
		if key == "relic" or key == "chest": return 0.46
		return 0.42

	func _item_model_offset(key: String) -> Vector3:
		if key == "helmet": return Vector3(0, 0.1, 0) if world_theme == null else Vector3.ZERO
		if key == "shield": return Vector3(0, 0.22, 0)
		if key == "sword" or key == "axe" or key == "bow" or key == "staff": return Vector3(0, 0.26, 0)
		return Vector3.ZERO

	func _item_model_rotation(key: String) -> Vector3:
		if key == "shield": return Vector3(deg_to_rad(-12.0), 0, 0)
		if key == "sword" or key == "axe" or key == "bow" or key == "staff": return Vector3(0, 0, deg_to_rad(-38.0))
		return Vector3.ZERO

	func _dust() -> void:
		for i in 5:
			var mote := MeshInstance3D.new()
			var sphere := SphereMesh.new()
			sphere.radius = 0.018
			sphere.height = 0.036
			mote.mesh = sphere
			mote.material_override = _material(Color("b9956b", 0.65), 1.0, 0.65)
			mote.position = Vector3.ZERO
			add_child(mote)
			var target := Vector3((i - 2) * 0.08, 0.08 + (i % 2) * 0.04, (i % 3 - 1) * 0.06)
			var tween := create_tween().set_parallel(true)
			tween.tween_property(mote, "position", target, 0.28)
			tween.tween_property(mote, "scale", Vector3.ONE * 0.05, 0.28)
			tween.chain().tween_callback(mote.queue_free)

	func _material(color: Color, roughness: float, alpha: float) -> StandardMaterial3D:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(color, alpha)
		material.roughness = roughness
		if alpha < 1.0: material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		return material


class PriceTagPart extends WorldPart:
	const FONT := "res://assets/fonts/im_fell_english/IMFellEnglish-Regular.ttf"
	const FONT_SC := "res://assets/fonts/im_fell_english_sc/IMFellEnglishSC-Regular.ttf"
	const CARD := Vector2(0.37, 0.205)

	static var _tag_shader: Shader
	static var _blotch: NoiseTexture2D
	static var _fiber: NoiseTexture2D

	var _pivot := Node3D.new()
	var _name_label := Label3D.new()
	var _price_label := Label3D.new()
	var _stamp := Node3D.new()
	var _paper: MeshInstance3D
	var _owned := false
	var _ready_done := false
	var _stamped := false
	var _fittings: Array[Node3D] = []
	var _syncing_exports := false

	@export var text: String = "Item":
		set(value):
			text = value
			_editor_reconfigure()
	@export var price: int = 0:
		set(value):
			price = max(0, value)
			_editor_reconfigure()
	@export var owned: bool = false:
		set(value):
			owned = value
			_editor_reconfigure()

	func _ready() -> void:
		_build()
		_ready_done = true
		configure(props)

	func _build() -> void:
		var cord_mat := StandardMaterial3D.new()
		cord_mat.albedo_color = Color("2a1a10")
		cord_mat.roughness = 1.0
		var brass := StandardMaterial3D.new()
		brass.albedo_color = Color("c8993f")
		brass.metallic = 0.8
		brass.roughness = 0.35
		# The tag hangs from a brass hook under the counter lip, so it never hides the ware above it.
		_pivot.rotation.x = deg_to_rad(-7.0)
		add_child(_pivot)
		var hook := MeshInstance3D.new()
		var hook_mesh := SphereMesh.new()
		hook_mesh.radius = 0.014
		hook_mesh.height = 0.028
		hook.mesh = hook_mesh
		hook.material_override = brass
		hook.position = Vector3(0, 0.0, 0.0)
		_pivot.add_child(hook)
		_fittings.append(hook)
		for x in [-0.09, 0.09]:
			var cord := MeshInstance3D.new()
			var cord_mesh := CylinderMesh.new()
			cord_mesh.top_radius = 0.0035
			cord_mesh.bottom_radius = 0.0035
			cord_mesh.height = 0.07
			cord_mesh.radial_segments = 5
			cord.mesh = cord_mesh
			cord.material_override = cord_mat
			cord.position = Vector3(x * 0.5, -0.03, 0.0)
			cord.rotation.z = -x * 2.2
			cord.scale = Vector3(1, 1.02, 1)
			_pivot.add_child(cord)
			_fittings.append(cord)
		_paper = MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.orientation = PlaneMesh.FACE_Z
		plane.size = CARD
		plane.subdivide_width = 12
		plane.subdivide_depth = 8
		_paper.mesh = plane
		_paper.position = Vector3(0, -0.058 - CARD.y * 0.5, 0.0)
		_paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_paper.material_override = _paper_material()
		_pivot.add_child(_paper)
		for label in [_name_label, _price_label]:
			label.font = load(FONT) as Font
			label.shaded = false
			label.double_sided = false
			label.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
			label.render_priority = 2
			label.modulate = Color("2a1709")
			label.outline_size = 0
			label.pixel_size = 0.0006
			_paper.add_child(label)
		_name_label.position = Vector3(0, 0.03, 0.004)
		_price_label.font = load(FONT_SC) as Font
		_price_label.position = Vector3(0, -0.048, 0.004)
		_price_label.modulate = Color("7a2418")
		_name_label.set_meta("openui_font_role", "bold")
		_price_label.set_meta("openui_font_role", "display")
		for label in [_name_label, _price_label]: label.set_meta("openui_theme_keep_color", true)
		_build_stamp()
		_style_from_theme()

	func set_world_theme(next: OpenUIWorldTheme) -> void:
		world_theme = next
		if _ready_done: _style_from_theme()

	## Paper tone, ink, price colour and glow come from part_styles.PriceTag (or palette).
	func _style_from_theme() -> void:
		if _paper == null: return
		var material := _paper.material_override as ShaderMaterial
		var glow: Variant = world_theme.style("PriceTag", "glow", null) if world_theme != null else null
		material.set_shader_parameter("glow", float(glow) if glow != null else 0.9)
		if world_theme == null: return
		var ink: Variant = world_theme.style("PriceTag", "ink", null)
		var price: Variant = world_theme.style("PriceTag", "price", null)
		if ink is Color: _name_label.modulate = ink
		if price is Color: _price_label.modulate = price
		_name_label.font = world_theme.bold_font()
		_price_label.font = world_theme.font(true)
		configure(props)

	## A folded tent card standing on the table in front of a ware (no hook, no cords).
	func stand_up() -> void:
		for fitting in _fittings: fitting.visible = false
		if _paper != null: _paper.position.y = CARD.y * 0.5
		_pivot.rotation.x = deg_to_rad(-16.0)

	func _box(at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
		var instance := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = size
		instance.mesh = mesh
		instance.material_override = material
		instance.position = at
		add_child(instance)
		return instance

	func _paper_material() -> ShaderMaterial:
		if _tag_shader == null:
			var note: GDScript = load("res://addons/openui_world/parts/note.gd")
			var code: String = str(note.get("PAPER_SHADER"))
			# Same parchment look as the quest note; drop the note's ink rules and folds.
			code = code.replace("col *= 1.0 - crease_h - crease_v;", "")
			code = code.replace("col = mix(col, vec3(0.2, 0.12, 0.06), max(rule1, rule2) * 0.85);", "")
			code = code.replace("float edge = 1.0 - smoothstep(0.0, 0.065, d + (n_mid - 0.5) * 0.04);", "float edge = 1.0 - smoothstep(0.0, 0.02, d + (n_mid - 0.5) * 0.012);")
			code = code.replace("col = mix(col, burn_color, edge * 0.85);", "col = mix(col, burn_color, edge * 0.55);")
			_tag_shader = Shader.new()
			_tag_shader.code = code
			_blotch = _noise(311, 0.012)
			_fiber = _noise(97, 0.04)
		var material := ShaderMaterial.new()
		material.shader = _tag_shader
		material.set_shader_parameter("paper_size", CARD)
		material.set_shader_parameter("curl", 0.008)
		material.set_shader_parameter("glow", 0.9)
		material.set_shader_parameter("blotch", _blotch)
		material.set_shader_parameter("fiber", _fiber)
		return material

	static func _noise(seed_value: int, freq: float) -> NoiseTexture2D:
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		noise.fractal_octaves = 4
		noise.frequency = freq
		noise.seed = seed_value
		var texture := NoiseTexture2D.new()
		texture.noise = noise
		texture.width = 128
		texture.height = 128
		texture.seamless = true
		return texture

	func _build_stamp() -> void:
		_stamp.visible = false
		_stamp.position = Vector3(0.0, -0.04, 0.006)
		_stamp.rotation.z = deg_to_rad(-11.0)
		_paper.add_child(_stamp)
		var ink := StandardMaterial3D.new()
		ink.albedo_color = Color("b3261e")
		ink.roughness = 0.6
		ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var w := 0.23
		var h := 0.085
		var t := 0.008
		for edge in [Vector3(0, h * 0.5, 0), Vector3(0, -h * 0.5, 0)]:
			_ink_quad(Vector2(w, t), edge, ink)
		for edge in [Vector3(w * 0.5, 0, 0), Vector3(-w * 0.5, 0, 0)]:
			_ink_quad(Vector2(t, h), edge, ink)
		var word := Label3D.new()
		word.text = "SOLD"
		word.font = load(FONT_SC) as Font
		word.font_size = 74
		word.pixel_size = 0.0011
		word.shaded = false
		word.modulate = Color("b3261e")
		word.outline_size = 0
		word.render_priority = 3
		word.position = Vector3(0, -0.002, 0.001)
		_stamp.add_child(word)

	func _ink_quad(size: Vector2, at: Vector3, material: Material) -> void:
		var quad := MeshInstance3D.new()
		var mesh := QuadMesh.new()
		mesh.size = size
		quad.mesh = mesh
		quad.material_override = material
		quad.position = at
		quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_stamp.add_child(quad)

	func configure(next: Dictionary) -> void:
		super.configure(next)
		_sync_exports_from_props()
		if not _ready_done: return
		var text := str(next.get("text", ""))
		var price := int(next.get("price", 0))
		var owned := bool(next.get("owned", false))
		_set_text(_name_label, text, 0.32, 92)
		_set_text(_price_label, world_theme.price_text(price) if world_theme != null else "%d gold" % price, 0.30, 100)
		# Loot and gifts carry a name card only: a "0 gold" price would read as a bug.
		_price_label.visible = not owned and price > 0
		_name_label.position.y = 0.03 if _price_label.visible else 0.0
		if owned and not _owned:
			_owned = true
			slam_stamp(is_inside_tree() and visible)
		elif not owned:
			_owned = false
			_stamped = false
			_stamp.visible = false

	func _set_text(label: Label3D, text: String, max_width: float, size: int) -> void:
		label.text = text
		var font := label.font
		var fit := size
		while fit > 40 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fit).x * label.pixel_size > max_width: fit -= 4
		label.font_size = fit

	func set_focused(on: bool) -> void:
		if _paper == null: return
		var rest: Variant = world_theme.style("PriceTag", "glow", null) if world_theme != null else null
		var base := float(rest) if rest != null else 0.9
		(_paper.material_override as ShaderMaterial).set_shader_parameter("glow", base * 2.6 if on else base)

	## Counter tags hang from a hook; loot on a table lies propped up in front of the object instead.
	func lay_flat(on: bool) -> void:
		for fitting in _fittings: fitting.visible = not on
		if _paper != null: _paper.position.y = -CARD.y * 0.5 if on else -0.058 - CARD.y * 0.5
		_pivot.rotation.x = deg_to_rad(-62.0 if on else -7.0)

	func nudge() -> void:
		if Engine.is_editor_hint():
			_pivot.rotation.x = deg_to_rad(-7.0)
			return
		var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tween.tween_property(_pivot, "rotation:x", deg_to_rad(-2.0), 0.07)
		tween.tween_property(_pivot, "rotation:x", deg_to_rad(-7.0), 0.2)

	func is_stamped() -> bool:
		return _stamped

	func slam_stamp(animate := true) -> void:
		if _stamped: return
		_stamped = true
		_stamp.visible = true
		if Engine.is_editor_hint():
			_stamp.scale = Vector3.ONE
			return
		if not animate:
			_stamp.scale = Vector3.ONE
			return
		_stamp.scale = Vector3.ONE * 2.6
		_stamp.position.z = 0.34
		var tween := create_tween()
		tween.tween_interval(0.12)
		tween.tween_property(_stamp, "scale", Vector3.ONE, 0.11).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
		tween.parallel().tween_property(_stamp, "position:z", 0.006, 0.11).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
		tween.tween_callback(_stamp_impact)

	func _stamp_impact() -> void:
		var tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(_pivot, "rotation:x", deg_to_rad(4.0), 0.05)
		tween.tween_property(_pivot, "rotation:x", deg_to_rad(-7.0), 0.32)
		for i in 7:
			var fleck := MeshInstance3D.new()
			var sphere := SphereMesh.new()
			sphere.radius = 0.006
			sphere.height = 0.012
			fleck.mesh = sphere
			var material := StandardMaterial3D.new()
			material.albedo_color = Color("b3261e")
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			fleck.material_override = material
			fleck.position = Vector3(0, -0.01, 0.01)
			_paper.add_child(fleck)
			var angle := float(i) / 7.0 * TAU + 0.4
			var target := Vector3(cos(angle) * 0.16, sin(angle) * 0.08 - 0.01, 0.03)
			var fly := create_tween().set_parallel(true)
			fly.tween_property(fleck, "position", target, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			fly.tween_property(fleck, "scale", Vector3.ONE * 0.1, 0.22)
			fly.chain().tween_callback(fleck.queue_free)

	func _editor_reconfigure() -> void:
		if not Engine.is_editor_hint() or _syncing_exports:
			return
		configure(_props_from_exports())

	func _sync_exports_from_props() -> void:
		_syncing_exports = true
		text = str(props.get("text", text))
		price = max(0, int(props.get("price", price)))
		owned = bool(props.get("owned", owned))
		_syncing_exports = false

	func _props_from_exports() -> Dictionary:
		return {"text": text, "price": price, "owned": owned}


class SayPart extends WorldPart:
	const FONT := "res://assets/fonts/im_fell_english/IMFellEnglish-Regular.ttf"
	const FONT_SC := "res://assets/fonts/im_fell_english_sc/IMFellEnglishSC-Regular.ttf"
	const BUBBLE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never;

uniform vec2 box = vec2(1.3, 0.5);
uniform float tail = 0.16;
uniform vec3 paper_light : source_color = vec3(0.96, 0.89, 0.7);
uniform vec3 paper_dark : source_color = vec3(0.86, 0.73, 0.5);
uniform vec3 ink : source_color = vec3(0.23, 0.12, 0.06);

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

float rbox(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 size = box + vec2(0.0, tail);
	vec2 p = (UV - 0.5) * size;
	p.y = -p.y;
	vec2 c = p - vec2(0.0, tail * 0.5);
	float d = rbox(c, box * 0.5, 0.07);
	// speech tail below the bubble, leaning toward the speaker
	vec2 t = p - vec2(box.x * 0.3, -box.y * 0.5 - tail * 0.2 + tail * 0.5);
	float tw = 0.075 * clamp((tail * 0.5 + t.y) / tail + 0.5, 0.0, 1.0);
	float tail_d = max(abs(t.x + (t.y + tail * 0.5) * 0.7) - tw, abs(t.y) - tail * 0.5 + 0.004);
	d = min(d, tail_d);
	if (d > 0.0) discard;
	float shade = clamp(-d / 0.12, 0.0, 1.0);
	vec3 col = mix(paper_dark, paper_light, smoothstep(0.0, 0.5, shade + 0.25 * (0.5 - UV.y)));
	float rim = smoothstep(0.016, 0.006, -d);
	col = mix(col, ink, rim);
	ALBEDO = col;
	ALPHA = 0.97;
}
"""

	var _rig := Node3D.new()
	var _bubble := MeshInstance3D.new()
	var _name_label := Label3D.new()
	var _label := Label3D.new()
	var _extent := Vector2(1.3, 0.6)
	var _material := ShaderMaterial.new()
	var _ready_done := false
	var offset_right := 0.95
	var offset_up := 0.42
	var head_height := 1.75
	var _syncing_exports := false

	@export var speaker: String = "":
		set(value):
			speaker = value
			_editor_reconfigure()
	@export_multiline var text: String = "":
		set(value):
			text = value
			_editor_reconfigure()

	func _ready() -> void:
		_rig.name = "SpeechRig"
		add_child(_rig)
		_bubble.name = "SpeechBubble"
		var shader := Shader.new()
		shader.code = BUBBLE_SHADER
		_material.shader = shader
		_material.render_priority = 1
		_bubble.mesh = QuadMesh.new()
		_bubble.material_override = _material
		_bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_rig.add_child(_bubble)
		for label in [_name_label, _label]:
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.no_depth_test = true
			label.shaded = false
			label.outline_size = 0
			label.pixel_size = 0.0011
			label.render_priority = 2
			label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_rig.add_child(label)
		_name_label.font = load(FONT_SC) as Font
		_name_label.font_size = 62
		_name_label.modulate = Color("8c2a1c")
		_label.font = load(FONT) as Font
		_label.font_size = 76
		_label.modulate = Color("2a1709")
		_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_label.width = 880.0
		_label.line_spacing = -6.0
		_ready_done = true
		configure(props)

	func configure(next: Dictionary) -> void:
		super.configure(next)
		_sync_exports_from_props()
		if not _ready_done: return
		var speaker := str(next.get("speaker", "")).to_upper()
		var text := str(next.get("text", ""))
		_name_label.text = speaker
		_label.text = text
		var font := _label.font
		var body := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, _label.width, _label.font_size)
		var text_w := minf(body.x, _label.width) * _label.pixel_size
		var text_h := body.y * _label.pixel_size
		var head_h := 0.085 if not speaker.is_empty() else 0.0
		var box := Vector2(maxf(text_w + 0.26, 0.7), text_h + head_h + 0.17)
		_material.set_shader_parameter("box", box)
		var quad := _bubble.mesh as QuadMesh
		quad.size = box + Vector2(0.0, 0.16)
		_extent = quad.size
		# Bubble centre sits at local origin; text is laid out inside the rounded box.
		_bubble.position = Vector3.ZERO
		var box_center_y := 0.08
		_label.position = Vector3(0.0, box_center_y - head_h * 0.5, 0.0)
		_name_label.position = Vector3(0.0, box_center_y + box.y * 0.5 - 0.075, 0.0)
		_name_label.visible = not speaker.is_empty()
		_place()

	func _process(_delta: float) -> void:
		_place()

	func _place() -> void:
		if not _ready_done or not is_inside_tree(): return
		var camera := get_viewport().get_camera_3d()
		var head := global_position + Vector3(0, head_height, 0)
		var spot := head + Vector3(-offset_right, offset_up, 0.0)
		if camera != null:
			var right := camera.global_basis.x
			right.y = 0.0
			right = right.normalized()
			spot = head - right * offset_right + Vector3(0, offset_up, 0)
			spot = _keep_in_view(camera, spot)
		_rig.global_position = spot

	## Slides the bubble along the camera plane until its whole box is inside the frame (some camera poses push it off the top).
	func _keep_in_view(camera: Camera3D, spot: Vector3) -> Vector3:
		if camera.is_position_behind(spot): return spot
		var size := get_viewport().get_visible_rect().size
		var margin := 14.0
		for _i in 2:
			var centre := camera.unproject_position(spot)
			var px_up := absf(centre.y - camera.unproject_position(spot + camera.global_basis.y).y)
			var px_right := absf(camera.unproject_position(spot + camera.global_basis.x).x - centre.x)
			if px_up < 1.0 or px_right < 1.0: return spot
			var half := Vector2(_extent.x * 0.5 * px_right, _extent.y * 0.5 * px_up)
			var dx := maxf(margin + half.x - centre.x, 0.0) - maxf(centre.x + half.x - (size.x - margin), 0.0)
			var dy := maxf(margin + half.y - centre.y, 0.0) - maxf(centre.y + half.y - (size.y - margin), 0.0)
			spot += camera.global_basis.x * (dx / px_right) - camera.global_basis.y * (dy / px_up)
		return spot

	func _editor_reconfigure() -> void:
		if not Engine.is_editor_hint() or _syncing_exports:
			return
		configure(_props_from_exports())

	func _sync_exports_from_props() -> void:
		_syncing_exports = true
		speaker = str(props.get("speaker", speaker))
		text = str(props.get("text", text))
		_syncing_exports = false

	func _props_from_exports() -> Dictionary:
		return {"speaker": speaker, "text": text}


class CoinPilePart extends WorldPart:
	var _label := Label3D.new()
	var _built := false
	var _gold := StandardMaterial3D.new()
	var _glint := OmniLight3D.new()
	var _syncing_exports := false

	@export var amount: int = 0:
		set(value):
			amount = max(0, value)
			_editor_reconfigure()

	func _ready() -> void:
		_build()
		configure(props)

	func configure(next: Dictionary) -> void:
		super.configure(next)
		_sync_exports_from_props()
		if _label != null: _label.text = world_theme.price_text(int(next.get("amount", 0))) if world_theme != null else "%dg" % int(next.get("amount", 0))

	func _build() -> void:
		if _built: return
		_built = true
		var themed: Variant = world_theme.style("CoinPile", "scene", null) if world_theme != null else null
		if themed is PackedScene:
			# A theme can hand over a whole authored pile (e.g. coin stacks) instead of loose coins.
			var pile := (themed as PackedScene).instantiate() as Node3D
			pile.name = "ThemedPile"
			add_child(pile)
			var tint: Variant = world_theme.style("CoinPile", "scene_tint", null)
			if tint is Color:
				for mesh_node in pile.find_children("*", "MeshInstance3D", true, false):
					var mesh := mesh_node as MeshInstance3D
					for i in mesh.mesh.get_surface_count():
						var active := mesh.get_active_material(i) as StandardMaterial3D
						if active == null: continue
						var tinted := active.duplicate() as StandardMaterial3D
						tinted.albedo_color = active.albedo_color * (tint as Color)
						tinted.roughness = float(world_theme.style("CoinPile", "scene_roughness", maxf(tinted.roughness, 0.45)))
						tinted.metallic = float(world_theme.style("CoinPile", "scene_metallic", tinted.metallic))
						mesh.set_surface_override_material(i, tinted)
			_label.visible = false
			add_child(_label)
			# The authored pile lights itself; free the unused glint so it never leaks as an orphan.
			if _glint != null and _glint.get_parent() == null: _glint.free()
			_glint = null
			return
		var packed := load(DUNGEON + "coin.gltf.glb") as PackedScene
		var gold := _gold
		gold.albedo_color = Color("f0c640")
		gold.metallic = 0.55
		gold.roughness = 0.32
		gold.emission_enabled = true
		gold.emission = Color("ffc93a")
		gold.emission_energy_multiplier = 0.12
		for i in 12:
			if packed == null: break
			var coin := packed.instantiate() as Node3D
			var layer := i / 5
			coin.scale = Vector3.ONE * 0.28
			coin.position = Vector3((i % 5 - 2) * 0.072 + (layer % 2) * 0.036, layer * 0.03, ((i * 7) % 3 - 1) * 0.055)
			coin.rotation = Vector3(PI * 0.5 + (0.0 if i % 3 == 0 else 0.32 * (1 if i % 2 == 0 else -1)), i * 0.9, 0)
			for mesh in coin.find_children("*", "MeshInstance3D", true, false): (mesh as MeshInstance3D).material_override = gold
			add_child(coin)
		var glint := _glint
		glint.light_color = Color("ffc860")
		glint.light_energy = 0.45
		glint.omni_range = 0.9
		glint.position = Vector3(0, 0.22, 0.12)
		add_child(glint)
		for i in 4: _sparkle(i)
		_style_from_theme()
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.pixel_size = 0.0011
		_label.font_size = 28
		_label.outline_size = 8
		_label.modulate = Color("ffd66b")
		_label.position = Vector3(0, 0.3, 0)
		_label.visible = false # the HUD already shows the purse; a floating number would sit on Brom's face
		add_child(_label)

	func set_world_theme(next: OpenUIWorldTheme) -> void:
		var previous := world_theme
		world_theme = next
		if not _built: return
		var old_scene: Variant = previous.style("CoinPile", "scene", null) if previous != null else null
		var new_scene: Variant = next.style("CoinPile", "scene", null) if next != null else null
		if old_scene != new_scene:
			# Different pile construction: rebuild children in place (the node itself survives).
			for child in get_children():
				if child != _label: child.queue_free()
			if _label.get_parent() == self: remove_child(_label)
			_glint = OmniLight3D.new()
			_built = false
			_build()
			return
		_style_from_theme()

	## Gold tone, warmth and glint strength come from part_styles.CoinPile.
	func _style_from_theme() -> void:
		if world_theme == null: return
		var gold: Variant = world_theme.style("CoinPile", "gold", null)
		if gold is Color:
			_gold.albedo_color = gold
			_gold.emission = (gold as Color).lightened(0.1)
		var emission: Variant = world_theme.style("CoinPile", "emission", null)
		if emission != null: _gold.emission_energy_multiplier = float(emission)
		var glint: Variant = world_theme.style("CoinPile", "glint", null)
		if glint != null and is_instance_valid(_glint): _glint.light_energy = float(glint)

	func _sparkle(index: int) -> void:
		var star := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(0.1, 0.1)
		star.mesh = quad
		var gradient := Gradient.new()
		gradient.colors = PackedColorArray([Color(1.0, 0.95, 0.7, 1.0), Color(1.0, 0.75, 0.3, 0.0)])
		var tex := GradientTexture2D.new()
		tex.gradient = gradient
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 64
		tex.height = 64
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_texture = tex
		mat.albedo_color = Color(2.2, 1.7, 0.8, 1.0)
		mat.no_depth_test = false
		star.material_override = mat
		star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		star.position = Vector3((index - 1.5) * 0.1, 0.07 + (index % 2) * 0.05, 0.03 * (index - 1))
		star.scale = Vector3.ONE * 0.05
		add_child(star)
		if Engine.is_editor_hint():
			return
		var twinkle := star.create_tween().set_loops()
		twinkle.tween_interval(0.35 * index)
		twinkle.tween_property(star, "scale", Vector3.ONE * (0.85 + 0.15 * (index % 2)), 0.45).set_trans(Tween.TRANS_SINE)
		twinkle.tween_property(star, "scale", Vector3.ONE * 0.05, 0.6).set_trans(Tween.TRANS_SINE)
		twinkle.tween_interval(0.8)

	func _editor_reconfigure() -> void:
		if not Engine.is_editor_hint() or _syncing_exports:
			return
		configure(_props_from_exports())

	func _sync_exports_from_props() -> void:
		_syncing_exports = true
		amount = max(0, int(props.get("amount", amount)))
		_syncing_exports = false

	func _props_from_exports() -> Dictionary:
		return {"amount": amount}

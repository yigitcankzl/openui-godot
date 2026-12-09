class_name OpenUIWorldComponents
extends RefCounted

const PARTS := "res://addons/openui/world3d/parts/"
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


func create(type_name: String) -> Node3D:
	if BUILT_INS.has(type_name): return BUILT_INS[type_name].new()
	var path := PARTS + type_name.to_snake_case() + ".gd"
	if ResourceLoader.exists(path):
		var script := load(path) as GDScript
		if script != null:
			var part: Variant = script.new()
			if part is Node3D: return part
	return null


func supports(type_name: String) -> bool:
	return BUILT_INS.has(type_name) or ResourceLoader.exists(PARTS + type_name.to_snake_case() + ".gd")


class WorldPart extends Node3D:
	signal activated(event: Dictionary)

	var props: Dictionary = {}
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

	func appear() -> void:
		if not is_inside_tree(): return
		var target := scale
		scale = target * 0.01
		create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(self, "scale", target, 0.22)

	func disappear() -> void:
		if not is_inside_tree():
			queue_free()
			return
		var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_property(self, "scale", scale * 0.05, 0.16)
		tween.tween_callback(queue_free)

	func set_focused(on: bool) -> void:
		for mesh in find_children("*", "MeshInstance3D", true, false):
			(mesh as MeshInstance3D).material_overlay = _outline if on else null

	func interaction_label() -> String:
		return ""

	func activate() -> void:
		activated.emit({"action": props.get("action"), "label": props.get("name", props.get("label", ""))})


class ContainerPart extends WorldPart:
	var spacing := 0.72
	var _kind := "Area"

	func configure(next: Dictionary) -> void:
		super.configure(next)
		spacing = float(next.get("spacing", 0.72))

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
	var _asset_key := ""

	func _ready() -> void:
		_visual.name = "Model"
		add_child(_visual)
		_tag = PriceTagPart.new()
		_tag.name = "PriceTag"
		_tag.position = Vector3(0.25, 0.28, 0.16)
		add_child(_tag)
		var body := StaticBody3D.new()
		body.collision_layer = 8
		body.collision_mask = 0
		body.set_meta("openui_part", self)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.56, 0.72, 0.56)
		shape.shape = box
		shape.position.y = 0.32
		body.add_child(shape)
		add_child(body)
		configure(props)

	func configure(next: Dictionary) -> void:
		super.configure(next)
		var key := str(next.get("model", next.get("name", ""))).to_lower()
		if key != _asset_key and is_node_ready():
			_asset_key = key
			_build_model(key)
		if _tag != null:
			_tag.configure({
				"text": "OWNED" if bool(next.get("owned", false)) else str(next.get("name", "Item")),
				"price": 0 if bool(next.get("owned", false)) else next.get("price", 0),
			})

	func appear() -> void:
		if not is_inside_tree(): return
		_visual.position.y = 1.0
		_visual.rotation.y += 0.35
		var tween := create_tween().set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tween.tween_property(_visual, "position:y", 0.0, 0.48)
		tween.parallel().tween_property(_visual, "rotation:y", _visual.rotation.y - 0.35, 0.48)
		tween.tween_callback(_dust)

	func interaction_label() -> String:
		if bool(props.get("owned", false)): return "Owned · " + str(props.get("name", "Item"))
		return "[E] Buy %s · %dg" % [str(props.get("name", "Item")), int(props.get("price", 0))]

	func activate() -> void:
		if bool(props.get("owned", false)): return
		super.activate()

	func purchase_juice() -> void:
		for i in 6:
			var coin := MeshInstance3D.new()
			coin.name = "PurchaseCoin"
			var mesh := CylinderMesh.new()
			mesh.top_radius = 0.055
			mesh.bottom_radius = 0.055
			mesh.height = 0.018
			coin.mesh = mesh
			coin.material_override = _material(Color("e7b43f"), 0.35, 0.7)
			coin.position = Vector3((i - 2.5) * 0.045, 0.16 + (i % 2) * 0.04, 0)
			add_child(coin)
			var target := Vector3((i - 2.5) * 0.07, 0.9 + (i % 3) * 0.08, 0.35)
			var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tween.tween_property(coin, "position", target, 0.38).set_delay(i * 0.025)
			tween.parallel().tween_property(coin, "scale", Vector3.ONE * 0.1, 0.38).set_delay(i * 0.025)
			tween.tween_callback(coin.queue_free)

	func _build_model(key: String) -> void:
		for child in _visual.get_children(): child.queue_free()
		var config := _model_config(key)
		var packed := load(str(config.path)) as PackedScene
		if packed == null: return
		var model := packed.instantiate() as Node3D
		model.scale = Vector3.ONE * float(config.scale)
		model.position = config.offset
		model.rotation = config.rotation
		if bool(config.get("helmet", false)):
			for mesh in model.find_children("*", "MeshInstance3D", true, false):
				(mesh as MeshInstance3D).visible = mesh.name == "Barbarian_Hat"
		_visual.add_child(model)

	func _model_config(key: String) -> Dictionary:
		if key.contains("shield"):
			return {"path": ITEMS + "shield_round_color.gltf", "scale": 0.42, "offset": Vector3(0, 0.22, 0), "rotation": Vector3(PI * 0.5, 0, 0)}
		if key.contains("potion") or key.contains("heal"):
			return {"path": DUNGEON + "bottle_A_labeled_green.gltf.glb", "scale": 0.42, "offset": Vector3(0, 0.12, 0), "rotation": Vector3.ZERO}
		if key.contains("helm"):
			return {"path": CHARACTERS + "Barbarian.glb", "scale": 1.05, "offset": Vector3(0, 0.1, 0), "rotation": Vector3.ZERO, "helmet": true}
		if key.contains("sword") or key.contains("blade") or key.contains("dagger"):
			return {"path": ITEMS + "sword_1handed.gltf", "scale": 0.46, "offset": Vector3(0, 0.3, 0), "rotation": Vector3(0, 0, deg_to_rad(-42.0))}
		return {"path": DUNGEON + "box_small.gltf.glb", "scale": 0.34, "offset": Vector3(0, 0.14, 0), "rotation": Vector3.ZERO}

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
	var _label := Label3D.new()

	func _ready() -> void:
		var paper := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.5, 0.26, 0.018)
		paper.mesh = mesh
		var material := StandardMaterial3D.new()
		material.albedo_color = Color("ddc38b")
		material.roughness = 0.92
		paper.material_override = material
		add_child(paper)
		_label.position.z = 0.012
		_label.pixel_size = 0.00165
		_label.font_size = 32
		_label.modulate = Color("39291d")
		_label.outline_size = 0
		add_child(_label)
		configure(props)

	func configure(next: Dictionary) -> void:
		super.configure(next)
		if _label == null: return
		var price := int(next.get("price", 0))
		_label.text = "%s\n%s" % [str(next.get("text", "")), ("%dg" % price) if price > 0 else ""]


class SayPart extends WorldPart:
	var _label := Label3D.new()

	func _ready() -> void:
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.no_depth_test = true
		_label.pixel_size = 0.0020
		_label.font_size = 42
		_label.outline_size = 14
		_label.outline_modulate = Color(0.08, 0.04, 0.02, 0.92)
		_label.modulate = Color("fff0c9")
		_label.position.y = 2.45
		add_child(_label)
		configure(props)

	func configure(next: Dictionary) -> void:
		super.configure(next)
		if _label != null: _label.text = "%s: “%s”" % [str(next.get("speaker", "")), str(next.get("text", ""))]


class CoinPilePart extends WorldPart:
	var _label := Label3D.new()
	var _built := false

	func _ready() -> void:
		_build()
		configure(props)

	func configure(next: Dictionary) -> void:
		super.configure(next)
		if _label != null: _label.text = "%dg" % int(next.get("amount", 0))

	func _build() -> void:
		if _built: return
		_built = true
		var packed := load(DUNGEON + "coin.gltf.glb") as PackedScene
		for i in 7:
			if packed == null: break
			var coin := packed.instantiate() as Node3D
			coin.scale = Vector3.ONE * 0.19
			coin.position = Vector3((i % 3 - 1) * 0.075, (i / 3) * 0.026, (i % 2) * 0.055)
			coin.rotation = Vector3(PI * 0.5, i * 0.7, 0)
			add_child(coin)
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.pixel_size = 0.0011
		_label.font_size = 28
		_label.outline_size = 8
		_label.modulate = Color("ffd66b")
		_label.position = Vector3(0, 0.3, 0)
		add_child(_label)

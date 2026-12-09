extends Node3D

const SPEC := "res://addons/openui/library/game.spec.json"
const RECORDING := "res://examples/integrations/tps-demo/upgrade_faster.oui"

var weapon := {"credits": 100, "fire_rate": 0.22, "damage": 10, "ammo": 30, "equipped": "Standard SMG"}
var player: Node
var view: OpenUIView
var viewport := SubViewport.new()
var quad := MeshInstance3D.new()
var prompt := LineEdit.new()
var status := Label.new()
var streaming := false

func _enter_tree() -> void:
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

func _ready() -> void:
	await get_tree().process_frame
	player = $Level/SpawnedNodes.get_node_or_null("1")
	if player == null: return
	_apply_weapon()
	_build_terminal()
	_build_hud()
	if OS.get_environment("OPENUI_TPS_STATIC") == "1":
		view.set_program(FileAccess.get_file_as_string(RECORDING))
	else:
		_stream_upgrade()

func _build_terminal() -> void:
	viewport.name = "UpgradeViewport"
	viewport.size = Vector2i(700, 520)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.transparent_bg = false
	add_child(viewport)
	var backdrop := ColorRect.new()
	backdrop.color = Color("071018")
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(backdrop)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_bottom", 20)
	viewport.add_child(margin)
	view = OpenUIView.new()
	view.library = OpenUIComponentRegistry.from_file(SPEC)
	view.theme_preset = "default_dark"
	view.reveal_pacing = true
	margin.add_child(view)
	view.register_tool("get_weapon", func(_args: Dictionary) -> Variant: return weapon.duplicate(true))
	view.register_tool("buy_upgrade", _buy_upgrade)
	var material := StandardMaterial3D.new()
	material.albedo_texture = viewport.get_texture()
	material.emission_enabled = true
	material.emission_texture = viewport.get_texture()
	material.emission_energy_multiplier = 0.8
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mesh := QuadMesh.new()
	mesh.size = Vector2(3.4, 2.5)
	quad.mesh = mesh
	quad.material_override = material
	quad.position = Vector3(62.1, 1.5, 75.7)
	$Level.add_child(quad)
	var frame := MeshInstance3D.new()
	var frame_mesh := BoxMesh.new()
	frame_mesh.size = Vector3(3.65, 2.75, 0.16)
	frame.mesh = frame_mesh
	frame.position = quad.position + Vector3(0, 0, -0.1)
	var frame_material := StandardMaterial3D.new()
	frame_material.albedo_color = Color("172632")
	frame_material.emission_enabled = true
	frame_material.emission = Color("1a7ca3")
	frame_material.emission_energy_multiplier = 0.35
	frame.material_override = frame_material
	$Level.add_child(frame)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(32, 32)
	panel.size = Vector2(410, 126)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("071018", 0.92)
	style.border_color = Color("2b9ac2")
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	panel.add_child(column)
	var title := Label.new()
	title.text = "OPENUI // ARMORY TERMINAL"
	title.add_theme_color_override("font_color", Color("64d6ff"))
	title.add_theme_font_size_override("font_size", 19)
	column.add_child(title)
	status.add_theme_color_override("font_color", Color("d9edf5"))
	status.add_theme_font_size_override("font_size", 15)
	column.add_child(status)
	prompt.placeholder_text = "Ask: I want to shoot faster"
	prompt.position = Vector2(32, 172)
	prompt.size = Vector2(410, 38)
	prompt.add_theme_font_size_override("font_size", 16)
	prompt.text_submitted.connect(func(_text: String) -> void: _stream_upgrade())
	layer.add_child(prompt)
	var help := Label.new()
	help.text = "WASD move  ·  RMB aim  ·  LMB fire  ·  terminal near spawn"
	help.position = Vector2(32, 220)
	help.add_theme_color_override("font_color", Color("9eb4bf"))
	help.add_theme_font_size_override("font_size", 13)
	layer.add_child(help)
	_update_status()

func _stream_upgrade() -> void:
	if streaming or view == null: return
	streaming = true
	view.reset()
	var program := FileAccess.get_file_as_string(RECORDING)
	for offset in range(0, program.length(), 18):
		view.push(program.substr(offset, 18))
		await get_tree().create_timer(0.025).timeout
	view.end_stream()
	streaming = false

func _buy_upgrade(args: Dictionary) -> Variant:
	var id := str(args.get("upgrade_id", ""))
	var upgrades := {"rapid": {"cost": 35, "fire_rate": 0.11, "damage": 10, "ammo": 45, "name": "Rapid Coil"}, "impact": {"cost": 45, "fire_rate": 0.22, "damage": 18, "ammo": 30, "name": "Impact Rounds"}, "reserve": {"cost": 25, "fire_rate": 0.22, "damage": 10, "ammo": 75, "name": "Reserve Magazine"}}
	if not upgrades.has(id): return {"ok": false, "error": "unknown upgrade"}
	var upgrade: Dictionary = upgrades[id]
	if int(weapon.credits) < int(upgrade.cost): return {"ok": false, "error": "not enough credits"}
	weapon.credits = int(weapon.credits) - int(upgrade.cost)
	weapon.fire_rate = float(upgrade.fire_rate)
	weapon.damage = int(upgrade.damage)
	weapon.ammo = int(upgrade.ammo)
	weapon.equipped = str(upgrade.name)
	_apply_weapon()
	_update_status()
	return weapon.duplicate(true)

func _apply_weapon() -> void:
	if player == null: return
	var timer := player.get_node_or_null("FireCooldown") as Timer
	if timer != null: timer.wait_time = float(weapon.fire_rate)
	player.set_meta("openui_ammo", int(weapon.ammo))
	player.set_meta("openui_damage", int(weapon.damage))

func _update_status() -> void:
	status.text = "%s   ·   %d credits\nFire %.2fs   Damage %d   Ammo %d" % [weapon.equipped, weapon.credits, weapon.fire_rate, weapon.damage, weapon.ammo]

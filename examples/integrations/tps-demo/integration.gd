extends Node3D

const SPEC := "res://addons/openui/library/game.spec.json"
const RECORDING := "res://examples/integrations/tps-demo/upgrade_faster.oui"
const SHOT_OUTPUT_ENV := "OPENUI_SHOT_OUT"
const SHOT_DELAY_ENV := "OPENUI_SHOT_DELAY"
const SHOT_MODE_ENV := "OPENUI_TPS_SHOT"

var base_weapon := {"credits": 100, "fire_rate": 0.22, "damage": 10, "ammo": 30, "equipped": "Standard SMG"}
var weapon := base_weapon.duplicate(true)
var player: Node
var view: OpenUIView
var viewport := SubViewport.new()
var quad := MeshInstance3D.new()
var prompt := LineEdit.new()
var status := Label.new()
var streaming := false
var shot_mode := ""
var showcase_note := ""

func _enter_tree() -> void:
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

func _ready() -> void:
	await get_tree().process_frame
	shot_mode = OS.get_environment(SHOT_MODE_ENV).strip_edges().to_lower()
	player = $Level/SpawnedNodes.get_node_or_null("1")
	if player == null: return
	_hide_debug_overlay()
	_apply_weapon()
	_build_terminal()
	_build_hud()
	_stage_camera()
	if shot_mode != "":
		view.set_program(FileAccess.get_file_as_string(RECORDING))
		if shot_mode == "after":
			_buy_upgrade({"upgrade_id": "rapid"})
			_simulate_burst(6)
	elif OS.get_environment("OPENUI_TPS_STATIC") == "1":
		view.set_program(FileAccess.get_file_as_string(RECORDING))
	else:
		await _stream_upgrade()
	_schedule_shot_capture()

func _build_terminal() -> void:
	viewport.name = "UpgradeViewport"
	viewport.size = Vector2i(860, 620)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.transparent_bg = false
	add_child(viewport)
	var backdrop := ColorRect.new()
	backdrop.color = Color("050d16")
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(backdrop)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_bottom", 24)
	viewport.add_child(margin)
	view = OpenUIView.new()
	view.library = OpenUIComponentRegistry.from_file(SPEC)
	view.theme_preset = "default_dark"
	view.reveal_pacing = true
	view.scroll_overflow = true
	_apply_holo_theme()
	margin.add_child(view)
	view.register_tool("get_weapon", func(_args: Dictionary) -> Variant: return weapon.duplicate(true))
	view.register_tool("buy_upgrade", _buy_upgrade)
	var material := StandardMaterial3D.new()
	material.albedo_texture = viewport.get_texture()
	material.emission_enabled = true
	material.emission_texture = viewport.get_texture()
	material.emission_energy_multiplier = 1.1
	material.cull_mode = BaseMaterial3D.CULL_BACK
	var mesh := QuadMesh.new()
	mesh.size = Vector2(4.0, 2.95)
	quad.mesh = mesh
	quad.material_override = material
	quad.position = Vector3(62.1, 1.55, 75.7)
	quad.rotation_degrees = Vector3(0, 62, 0)
	$Level.add_child(quad)
	var frame := MeshInstance3D.new()
	var frame_mesh := BoxMesh.new()
	frame_mesh.size = Vector3(4.22, 3.2, 0.05)
	frame.mesh = frame_mesh
	frame.position = quad.position + quad.transform.basis.z * -0.25
	frame.rotation = quad.rotation
	var frame_material := StandardMaterial3D.new()
	frame_material.albedo_color = Color("0f1b28")
	frame_material.emission_enabled = true
	frame_material.emission = Color("23b8ea")
	frame_material.emission_energy_multiplier = 0.5
	frame.material_override = frame_material
	$Level.add_child(frame)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(32, 32)
	panel.size = Vector2(460, 154)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("07111b", 0.92)
	style.border_color = Color("36cfff")
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	panel.add_child(column)
	var title := Label.new()
	title.text = "OPENUI // ARMORY TERMINAL"
	title.add_theme_color_override("font_color", Color("7fe7ff"))
	title.add_theme_font_size_override("font_size", 19)
	column.add_child(title)
	status.add_theme_color_override("font_color", Color("e6f4ff"))
	status.add_theme_font_size_override("font_size", 14)
	column.add_child(status)
	prompt.placeholder_text = "Ask: I want to shoot faster"
	prompt.position = Vector2(32, 202)
	prompt.size = Vector2(460, 38)
	prompt.add_theme_font_size_override("font_size", 16)
	prompt.text_submitted.connect(func(_text: String) -> void: _stream_upgrade.call_deferred())
	layer.add_child(prompt)
	var help := Label.new()
	help.text = "WASD move  ·  RMB aim  ·  LMB fire  ·  terminal near spawn"
	help.position = Vector2(32, 250)
	help.add_theme_color_override("font_color", Color("9eb4bf"))
	help.add_theme_font_size_override("font_size", 13)
	layer.add_child(help)
	_update_status()

func _stream_upgrade() -> void:
	if streaming or view == null: return
	streaming = true
	view.reset()
	var program := FileAccess.get_file_as_string(RECORDING)
	for offset in range(0, program.length(), 20):
		view.push(program.substr(offset, 20))
		await get_tree().create_timer(0.022).timeout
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
	showcase_note = ""
	_update_status()
	return weapon.duplicate(true)

func _apply_weapon() -> void:
	if player == null: return
	var timer := player.get_node_or_null("FireCooldown") as Timer
	if timer != null: timer.wait_time = float(weapon.fire_rate)
	player.set_meta("openui_ammo", int(weapon.ammo))
	player.set_meta("openui_damage", int(weapon.damage))

func _update_status() -> void:
	var lines := PackedStringArray([
		"%s   ·   %d credits" % [weapon.equipped, weapon.credits],
		"Baseline 0.22s/10/30  ->  Current %.2fs/%d/%d" % [weapon.fire_rate, weapon.damage, weapon.ammo],
	])
	if not showcase_note.is_empty():
		lines.append(showcase_note)
	status.text = "\n".join(lines)

func _simulate_burst(rounds: int) -> void:
	if rounds <= 0: return
	var before := int(weapon.ammo)
	weapon.ammo = maxi(0, before - rounds)
	if player != null:
		player.set_meta("openui_ammo", int(weapon.ammo))
	showcase_note = "Burst test: %d rounds in %.2fs (%d -> %d ammo)" % [rounds, float(rounds) * float(weapon.fire_rate), before, int(weapon.ammo)]
	_update_status()

func _apply_holo_theme() -> void:
	if view == null or view.library == null: return
	var holo := OpenUITheme.default_dark()
	holo.background = Color("050e17")
	holo.surface = Color("0d1f2d")
	holo.ink = Color("dff7ff")
	holo.muted = Color("89bdcf")
	holo.faint = Color("37697f")
	holo.info = Color("61d8ff")
	holo.success = Color("53ddba")
	holo.warning = Color("ffad66")
	holo.chart1 = Color("f98b3f")
	holo.radius = 7.0
	holo.gap = 5
	view.library.ui_theme = holo
	view.theme = holo.build()

func _stage_camera() -> void:
	player.global_position = Vector3(64.95, -1.05, 79.05)
	player.rotation.y = deg_to_rad(-150.0)
	var level_camera := $Level.get_node_or_null("Camera3D") as Camera3D
	if level_camera != null:
		level_camera.current = true
		level_camera.global_position = Vector3(65.35, 0.92, 79.2)
		level_camera.look_at(Vector3(62.2, 1.55, 75.7), Vector3.UP)
	var crosshair := player.get_node_or_null("Crosshair") as CanvasItem
	if crosshair != null and shot_mode != "":
		crosshair.visible = false

func _hide_debug_overlay() -> void:
	var debug := $Level.get_node_or_null("Debug") as CanvasItem
	if debug != null:
		debug.visible = false
		if debug is Label:
			(debug as Label).set_process(false)

func _schedule_shot_capture() -> void:
	var output := OS.get_environment(SHOT_OUTPUT_ENV).strip_edges()
	if output.is_empty(): return
	var delay := 5.0
	var delay_text := OS.get_environment(SHOT_DELAY_ENV).strip_edges()
	if not delay_text.is_empty():
		delay = maxf(0.5, float(delay_text))
	get_tree().create_timer(delay).timeout.connect(_capture_shot.bind(output), CONNECT_ONE_SHOT)

func _capture_shot(output_path: String) -> void:
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png(output_path)
	get_tree().quit()

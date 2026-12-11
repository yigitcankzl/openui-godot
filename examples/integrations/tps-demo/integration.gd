extends Node3D

const SPEC := "res://addons/openui/library/game.spec.json"
const RECORDING := "res://examples/integrations/tps-demo/upgrade_faster.oui"
const DIRECTOR := "res://examples/integrations/demo_director.gd"
const FONT := "res://menu/font/PT_Sans-Web-Bold.ttf"
const CYAN := Color("60dcff")
const TERMINAL_SIZE := Vector2i(1024, 672)
const QUAD_SIZE := Vector2(3.2, 2.1)
const UPGRADES := {
	"rapid": {"cost": 35, "fire_rate": 0.11, "damage": 10, "ammo": 45, "name": "Rapid Coil"},
	"impact": {"cost": 45, "fire_rate": 0.22, "damage": 18, "ammo": 30, "name": "Impact Rounds"},
	"reserve": {"cost": 25, "fire_rate": 0.22, "damage": 10, "ammo": 75, "name": "Reserve Magazine"},
}

## The TPS demo's menu language: skewed translucent boxes, white hairlines, cyan focus, PT Sans Bold.
class HoloTheme:
	extends OpenUITheme
	func panel(_soft := false) -> StyleBoxFlat:
		var box := super._box(Color(1, 1, 1, 0.045), 4.0, gap * 3)
		box.set_border_width_all(2)
		box.border_color = Color(1, 1, 1, 0.2)
		box.border_width_left = 5
		box.border_color = Color(1, 1, 1, 0.2)
		return box
	func _box(color_value: Color, radius_value: float, padding: int) -> StyleBoxFlat:
		var box := super._box(color_value, minf(radius_value, 4.0), padding)
		box.skew = Vector2(0.35, 0)
		box.content_margin_left = padding + 10
		box.content_margin_right = padding + 10
		return box
	func _outlined_box(color_value: Color, border_color_value: Color, radius_value: float, padding: int, border := 1) -> StyleBoxFlat:
		var box := _box(Color(color_value, 0.3) if color_value.a > 0.9 else color_value, radius_value, padding)
		box.set_border_width_all(maxi(border, 3))
		box.border_color = border_color_value
		return box

var base_weapon := {"credits": 100, "fire_rate": 0.22, "damage": 10, "ammo": 30, "equipped": "Standard SMG"}
var weapon := base_weapon.duplicate(true)
var player: Node
var view: OpenUIView
var viewport := SubViewport.new()
var quad := MeshInstance3D.new()
var font: Font
var director
var hud_name := Label.new()
var hud_rows: Dictionary = {}
var ammo_label := Label.new()
var streaming := false

func _enter_tree() -> void:
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

func _ready() -> void:
	await get_tree().process_frame
	font = load(FONT) as Font if ResourceLoader.exists(FONT) else null
	player = $Level/SpawnedNodes.get_node_or_null("1")
	if player == null: return
	_hide_debug_overlay()
	_apply_weapon()
	_build_terminal()
	_build_hud()
	var director_script := load(DIRECTOR) as Script
	if director_script != null and director_script.call("enabled"):
		director = director_script.new()
		add_child(director)
		director.set_pointer_scale(1.5)
		_run_demo()
	else:
		await _stream_upgrade()

func _build_terminal() -> void:
	viewport.name = "UpgradeViewport"
	viewport.size = TERMINAL_SIZE
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.transparent_bg = false
	add_child(viewport)
	var backdrop := ColorRect.new()
	backdrop.color = Color("060c14")
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(backdrop)
	var scan := ColorRect.new()
	scan.color = Color(CYAN, 0.9)
	scan.position = Vector2(0, 0)
	scan.size = Vector2(TERMINAL_SIZE.x, 6)
	viewport.add_child(scan)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]: margin.add_theme_constant_override("margin_" + side, 34)
	margin.add_theme_constant_override("margin_top", 30)
	margin.add_theme_constant_override("margin_bottom", 22)
	viewport.add_child(margin)
	view = OpenUIView.new()
	view.library = OpenUIComponentRegistry.from_file(SPEC)
	view.reveal_pacing = true
	margin.add_child(view)
	_apply_holo_theme()
	view.register_tool("get_weapon", func(_args: Dictionary) -> Variant: return weapon.duplicate(true))
	view.register_tool("buy_upgrade", _buy_upgrade)
	var chip := _label("RECORDED REPLAY", 21, Color("06121c"))
	var chip_box := StyleBoxFlat.new()
	chip_box.bg_color = CYAN
	chip_box.skew = Vector2(0.35, 0)
	chip_box.content_margin_left = 14; chip_box.content_margin_right = 14; chip_box.content_margin_top = 1; chip_box.content_margin_bottom = 2
	chip.add_theme_stylebox_override("normal", chip_box)
	chip.position = Vector2(TERMINAL_SIZE.x - 250, TERMINAL_SIZE.y - 44)
	viewport.add_child(chip)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = viewport.get_texture()
	material.albedo_color = Color(1.25, 1.25, 1.25)
	material.cull_mode = BaseMaterial3D.CULL_BACK
	var mesh := QuadMesh.new()
	mesh.size = QUAD_SIZE
	quad.mesh = mesh
	quad.material_override = material
	quad.position = Vector3(62.3, 1.45, 75.9)
	quad.rotation_degrees = Vector3(0, 52, 0)
	$Level.add_child(quad)
	var frame := MeshInstance3D.new()
	var frame_mesh := BoxMesh.new()
	frame_mesh.size = Vector3(QUAD_SIZE.x + 0.14, QUAD_SIZE.y + 0.14, 0.06)
	frame.mesh = frame_mesh
	var frame_material := StandardMaterial3D.new()
	frame_material.albedo_color = Color("0c141d")
	frame_material.emission_enabled = true
	frame_material.emission = Color("23b8ea")
	frame_material.emission_energy_multiplier = 0.35
	frame.material_override = frame_material
	$Level.add_child(frame)
	frame.global_transform = quad.global_transform.translated_local(Vector3(0, 0, -0.04))

func _apply_holo_theme() -> void:
	var holo := HoloTheme.new()
	holo.background = Color("060c14")
	holo.surface = Color("0b1622")
	holo.ink = Color("eef8ff")
	holo.muted = Color("8fb3c4")
	holo.faint = Color("3d5a6b")
	holo.info = CYAN
	holo.success = Color("7cf2c0")
	holo.warning = Color("ffb35c")
	holo.danger = Color("ff6b5e")
	holo.chart1 = Color("0d6f9c")
	holo.radius = 4.0
	holo.gap = 5
	holo.text_scale = 1.5
	if font != null:
		holo.body_font = font
		holo.display_font = font
	view.library.ui_theme = holo
	view.theme = holo.build()
	view.theme.set_stylebox("panel", "PanelContainer", StyleBoxEmpty.new())

func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	if font != null: label.add_theme_font_override("font", font)
	return label

## Weapon readout in the canvas_items-stretched 1920x1080 HUD space, styled like the TPS demo menu.
func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	var panel := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.02, 0.05, 0.08, 0.78)
	box.skew = Vector2(0.18, 0)
	box.border_width_left = 6
	box.border_color = CYAN
	box.set_corner_radius_all(6)
	box.content_margin_left = 34; box.content_margin_right = 40; box.content_margin_top = 18; box.content_margin_bottom = 22
	panel.add_theme_stylebox_override("panel", box)
	panel.position = Vector2(64, 720)
	layer.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var caption := _label("WEAPON", 22, Color(CYAN, 0.85))
	column.add_child(caption)
	hud_name.add_theme_font_size_override("font_size", 40)
	hud_name.add_theme_color_override("font_color", Color.WHITE)
	if font != null: hud_name.add_theme_font_override("font", font)
	column.add_child(hud_name)
	for key in ["fire", "damage", "ammo"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		var name_label := _label({"fire": "ROUNDS/S", "damage": "DAMAGE", "ammo": "MAGAZINE"}[key], 24, Color("a9c3cf"))
		name_label.custom_minimum_size.x = 150
		row.add_child(name_label)
		var track := Panel.new()
		track.custom_minimum_size = Vector2(300, 16)
		track.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var track_box := StyleBoxFlat.new()
		track_box.bg_color = Color(1, 1, 1, 0.12)
		track_box.skew = Vector2(0.5, 0)
		track.add_theme_stylebox_override("panel", track_box)
		row.add_child(track)
		var fill := Panel.new()
		var fill_box := StyleBoxFlat.new()
		fill_box.bg_color = Color.WHITE
		fill_box.skew = Vector2(0.5, 0)
		fill.add_theme_stylebox_override("panel", fill_box)
		fill.size = Vector2(0, 16)
		track.add_child(fill)
		var value := _label("", 28, Color.WHITE)
		value.custom_minimum_size.x = 90
		row.add_child(value)
		var delta := _label("", 26, CYAN)
		row.add_child(delta)
		column.add_child(row)
		hud_rows[key] = {"fill": fill, "fill_box": fill_box, "value": value, "delta": delta}
	ammo_label.add_theme_font_size_override("font_size", 84)
	ammo_label.add_theme_color_override("font_color", Color.WHITE)
	ammo_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	ammo_label.add_theme_constant_override("shadow_offset_y", 4)
	if font != null: ammo_label.add_theme_font_override("font", font)
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_label.position = Vector2(1500, 930)
	ammo_label.size = Vector2(340, 100)
	layer.add_child(ammo_label)
	_update_hud(false)

func _hud_values() -> Dictionary:
	return {"fire": 1.0 / float(weapon.fire_rate), "damage": float(weapon.damage), "ammo": float(weapon.ammo)}

func _update_hud(animate: bool) -> void:
	hud_name.text = str(weapon.equipped).to_upper()
	var now := _hud_values()
	var base := {"fire": 1.0 / float(base_weapon.fire_rate), "damage": float(base_weapon.damage), "ammo": float(base_weapon.ammo)}
	var limits := {"fire": 10.0, "damage": 20.0, "ammo": 80.0}
	for key in hud_rows:
		var row: Dictionary = hud_rows[key]
		var fill := row.fill as Panel
		var width := 300.0 * clampf(float(now[key]) / float(limits[key]), 0.04, 1.0)
		(row.value as Label).text = ("%.1f" % now[key]) if key == "fire" else str(int(now[key]))
		var change := float(now[key]) / float(base[key]) - 1.0
		(row.delta as Label).text = "" if absf(change) < 0.01 else "+%d%%" % roundi(change * 100.0)
		(row.fill_box as StyleBoxFlat).bg_color = CYAN if absf(change) >= 0.01 else Color.WHITE
		if animate:
			fill.create_tween().tween_property(fill, "size:x", width, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			if absf(change) >= 0.01:
				var label := row.value as Label
				label.modulate = Color(CYAN, 1.0) * 1.6
				label.create_tween().tween_property(label, "modulate", Color.WHITE, 0.8)
		else:
			fill.size.x = width
	ammo_label.text = "%d / %d" % [int(player.get_meta("openui_ammo", weapon.ammo)) if player != null else int(weapon.ammo), int(weapon.ammo)]

func _stream_upgrade() -> void:
	if streaming or view == null: return
	streaming = true
	view.reset()
	var program := FileAccess.get_file_as_string(RECORDING)
	var step := maxi(12, program.length() / 75)
	for offset in range(0, program.length(), step):
		view.push(program.substr(offset, step))
		await get_tree().create_timer(1.0 / 30.0).timeout
	view.end_stream()
	streaming = false

func _buy_upgrade(args: Dictionary) -> Variant:
	var id := str(args.get("upgrade_id", ""))
	if not UPGRADES.has(id): return {"ok": false, "error": "unknown upgrade"}
	var upgrade: Dictionary = UPGRADES[id]
	if int(weapon.credits) < int(upgrade.cost): return {"ok": false, "error": "not enough credits"}
	weapon.credits = int(weapon.credits) - int(upgrade.cost)
	weapon.fire_rate = float(upgrade.fire_rate)
	weapon.damage = int(upgrade.damage)
	weapon.ammo = int(upgrade.ammo)
	weapon.equipped = "SMG + " + str(upgrade.name)
	_apply_weapon()
	_update_hud(true)
	return weapon.duplicate(true)

func _apply_weapon() -> void:
	if player == null: return
	var timer := player.get_node_or_null("FireCooldown") as Timer
	if timer != null: timer.wait_time = float(weapon.fire_rate)
	player.set_meta("openui_ammo", int(weapon.ammo))
	player.set_meta("openui_damage", int(weapon.damage))

func _hide_debug_overlay() -> void:
	var debug := $Level.get_node_or_null("Debug") as CanvasItem
	if debug != null:
		debug.visible = false
		if debug is Label:
			(debug as Label).set_process(false)

# --- demo staging (OPENUI_DEMO=1 only) ---

func _stage_camera() -> void:
	player.global_position = Vector3(65.6, -1.05, 79.6)
	player.rotation.y = deg_to_rad(-140.0)
	var level_camera := $Level.get_node_or_null("Camera3D") as Camera3D
	if level_camera != null:
		level_camera.current = true
		level_camera.fov = 60.0
		var target := quad.global_position
		level_camera.global_position = target + quad.global_transform.basis.z * 3.25 + quad.global_transform.basis.x * -1.6 + Vector3(0, -0.05, 0)
		level_camera.look_at(target + quad.global_transform.basis.x * -0.8 + Vector3(0, -0.5, 0), Vector3.UP)
	var crosshair := player.get_node_or_null("Crosshair") as CanvasItem
	if crosshair != null: crosshair.visible = false

func _run_demo() -> void:
	_stage_camera()
	await director.lead_in()
	await _stream_upgrade()
	await director.wait(0.5)
	await director.capture("OPENUI_SHOT_BEFORE")
	var button := _first_button("rapid")
	if button != null:
		var local := button.get_global_rect().get_center()
		var screen := _terminal_to_screen(local)
		director.show_pointer_at(screen + Vector2(-420, 260))
		await director.glide_to(screen, 0.65)
		await director.wait(0.15)
		await director.click(viewport, local)
	await director.wait(0.5)
	director.hide_pointer(viewport)
	await director.wait(0.7)
	await director.capture("OPENUI_SHOT_AFTER")
	await director.wait(1.3)
	get_tree().quit()

## Maps a pixel on the terminal SubViewport to the 1920x1080 canvas the pointer layer draws in.
func _terminal_to_screen(local: Vector2) -> Vector2:
	var uv := local / Vector2(TERMINAL_SIZE)
	var point := quad.global_transform * Vector3((uv.x - 0.5) * QUAD_SIZE.x, (0.5 - uv.y) * QUAD_SIZE.y, 0.0)
	var on_window := get_viewport().get_camera_3d().unproject_position(point)
	return on_window

func _first_button(statement_id: String) -> Button:
	var node := view.statement_node(statement_id)
	if node == null: return null
	var buttons := node.find_children("*", "Button", true, false)
	return buttons[0] as Button if not buttons.is_empty() else null

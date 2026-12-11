extends SceneTree

const THEME := preload("res://addons/openui/world3d/openui_world_theme.gd")

var _failure := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var view := OpenUIWorldView.new()
	view.interaction_enabled = false
	view.theme_switcher_enabled = false
	root.add_child(view)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 3, 4)
	camera.current = true
	root.add_child(camera)
	camera.look_at(Vector3(0, 0.5, 0))
	view.set_program("""
$hp = 9
root = Area([warden, relic])
warden = Enemy("Marsh Warden", "moss_dragon", $hp, 14, "", "table", 1, 14)
relic = Item("Blue Relic", "relic", 0, "A cold stone", "", false, "table")
""")
	await process_frame
	var warden := view.statement_node("warden")
	var relic := view.statement_node("relic")
	_check(warden != null and relic != null, "live scene did not reconcile parts")
	var warden_identity := warden
	var relic_identity := relic
	var before_state := view.state_snapshot()
	_check(str(warden.get_meta("openui_props", {}).get("model", "")) == "moss_dragon", "unknown key was not retained in props")
	var fallback_label := ""
	for candidate in warden.find_children("*", "Label3D", true, false):
		fallback_label += " " + str((candidate as Label3D).text)
	_check(fallback_label.contains("unknown"), "unknown enemy did not show named themed fallback: %s" % fallback_label)
	var custom := THEME.new()
	custom.id = "paper-test"
	custom.display_name = "Paper Test"
	custom.palette["accent"] = Color("e58a57")
	_check(view.set_theme(custom, false), "custom theme did not apply")
	_check(view.statement_node("warden") == warden_identity and view.statement_node("relic") == relic_identity, "theme switch rebuilt parts")
	_check(view.state_snapshot() == before_state, "theme switch changed program state")
	_check(str(view.current_theme().id) == "paper-test", "active theme id was not updated")
	await _check_paper(view, warden_identity, relic_identity, before_state)
	await _check_scifi(view, warden_identity, relic_identity, before_state)
	await _check_ember(view, warden_identity, relic_identity, before_state)
	print("theme switch smoke: %s (parts preserved, state preserved, paper/sci-fi skins and ember folder theme round-trip, direct switches between every pair)" % ("OK" if _failure.is_empty() else "FAIL " + _failure))
	quit(0 if _failure.is_empty() else 1)


## The bundled paper theme: parts get a pop-up skin, unknown keys are lettered on a standee,
## the part's own meshes are hidden only while paper is active and come back on the way out.
func _check_paper(view: OpenUIWorldView, warden: Node3D, relic: Node3D, before_state: Dictionary) -> void:
	_check(view.set_theme("paper", false), "paper theme did not load by id")
	await process_frame
	await process_frame
	_check(view.statement_node("warden") == warden and view.statement_node("relic") == relic, "paper switch rebuilt parts")
	_check(view.state_snapshot() == before_state, "paper switch changed program state")
	var skin := warden.get_node_or_null("PaperSkin")
	_check(skin != null and relic.get_node_or_null("PaperSkin") != null, "paper skins missing")
	var lettering := ""
	if skin != null:
		for label in skin.find_children("*", "Label3D", true, false): lettering += " " + (label as Label3D).text
	_check(lettering.contains("Moss Dragon"), "unknown enemy key was not lettered on the standee: %s" % lettering)
	var theme := view.current_theme()
	_check(theme.has_visual("Enemy", "skeleton_mage") and not theme.has_visual("Enemy", "moss_dragon"), "paper vocabulary mismatch")
	var hidden := 0
	for mesh in warden.find_children("*", "MeshInstance3D", true, false):
		if not skin.is_ancestor_of(mesh) and (mesh as MeshInstance3D).layers == 0: hidden += 1
	_check(hidden > 0, "paper did not hide the part's own meshes")
	# A direct (non-animated) switch back must take the paper off in the same call: no skin,
	# no paper pieces riding the part's own nodes, every mesh visible again.
	view.set_theme("dungeon", false)
	_check(_paper_left(warden) == 0 and _paper_left(relic) == 0, "direct switch to dungeon left paper on the parts")
	_check(_hidden_meshes(warden) == 0, "%d meshes stayed hidden after leaving paper" % _hidden_meshes(warden))
	_check(view.state_snapshot() == before_state, "round trip changed program state")
	# Animated round trip: paper folds in (part_transition = "fold"), then folds back out.
	_check(str(view.current_theme().part_transition) == "flip" and (load("res://addons/openui/world3d/themes/paper/theme.tres") as OpenUIWorldTheme).part_transition == "fold", "paper should fold, dungeon should flip")
	view.set_theme("paper", true)
	await create_timer(view.theme_transition_length() + 0.6).timeout
	_check(warden.get_node_or_null("PaperSkin") != null and relic.get_node_or_null("PaperSkin") != null, "animated switch did not dress the parts in paper")
	_check(warden.scale.is_equal_approx(Vector3.ONE) and not warden.has_meta("openui_flip_home"), "fold did not land the part at rest: %s" % warden.scale)
	view.set_theme("dungeon", true)
	await create_timer(view.theme_transition_length() + 0.6).timeout
	_check(_paper_left(warden) == 0 and _paper_left(relic) == 0, "animated switch to dungeon left paper on the parts")
	_check(_hidden_meshes(warden) == 0, "meshes stayed hidden after the animated switch")
	_check(warden.scale.is_equal_approx(Vector3.ONE), "fold out did not restore the part's size: %s" % warden.scale)
	_check(view.state_snapshot() == before_state, "animated round trip changed program state")


## Paper nodes still attached to a part (its skin and pieces parented to the part's own nodes).
func _paper_left(part: Node3D) -> int:
	var count := 0
	for node in part.find_children("*", "", true, false):
		if node.is_in_group("paper_skin") and not node.is_queued_for_deletion(): count += 1
	return count


func _hidden_meshes(part: Node3D) -> int:
	var count := 0
	for mesh in part.find_children("*", "MeshInstance3D", true, false):
		if (mesh as MeshInstance3D).layers == 0: count += 1
	return count


## The bundled sci-fi theme: parts get a holo-table skin, an unknown key is projected as a
## "no match" standee carrying the requested name, the theme fills the shared API (fonts by role,
## HUD palette, part_styles, a glass UI theme, inspector thumbnails), and leaving it, animated
## (part_transition = "scan") or not, leaves no sci-fi pieces or hidden meshes behind.
func _check_scifi(view: OpenUIWorldView, warden: Node3D, relic: Node3D, before_state: Dictionary) -> void:
	_check(view.set_theme("scifi", false), "scifi theme did not load by id")
	await process_frame
	await process_frame
	_check(view.statement_node("warden") == warden and view.statement_node("relic") == relic, "scifi switch rebuilt parts")
	_check(view.state_snapshot() == before_state, "scifi switch changed program state")
	var skin := warden.get_node_or_null("ScifiSkin")
	_check(skin != null and relic.get_node_or_null("ScifiSkin") != null, "scifi skins missing")
	var lettering := ""
	if skin != null:
		for label in skin.find_children("*", "Label3D", true, false): lettering += " " + (label as Label3D).text
	_check(lettering.contains("MOSS DRAGON") and lettering.contains("NO MATCH"), "unknown enemy key was not projected by name: %s" % lettering)
	_check(lettering.contains("LV 14"), "enemy level was not shown on the plate: %s" % lettering)
	var theme := view.current_theme()
	_check(theme.has_visual("Enemy", "skeleton_mage") and theme.has_visual("Item", "relic") and not theme.has_visual("Enemy", "moss_dragon"), "scifi vocabulary mismatch")
	_check(theme.font(true) != null and theme.font(false) != null and theme.font(true) != theme.font(false) and theme.bold_font() != theme.font(false), "scifi fonts missing a role")
	for key in ["hud_ink", "hud_panel", "hud_border", "table", "mat", "mat_line", "trim"]:
		_check(theme.palette.get(key) is Color, "scifi palette lacks %s" % key)
	for type in ["Enemy", "Item", "MapTable", "Dice", "Stage", "Inspector", "Prompt"]:
		_check(theme.part_styles.get(type) is Dictionary, "scifi part_styles lacks %s" % type)
	_check(theme.style("Prompt", "plate", null) is Color and int(theme.style("Inspector", "chamfer", 0)) > 0, "scifi prompt plate / inspector chamfer missing")
	var ui := theme.make_ui_theme(15)
	var pane := ui.get_stylebox("panel", "PanelContainer") as StyleBoxFlat
	_check(pane != null and pane.corner_detail == 1 and pane.corner_radius_top_left > 0, "scifi UI theme is not a chamfered glass pane")
	var thumb: Variant = theme.call("thumbnail_subject", "Enemy", "skeleton_rogue") if theme.has_method("thumbnail_subject") else null
	_check(thumb is Node3D and not (thumb as Node3D).find_children("*", "MeshInstance3D", true, false).is_empty(), "scifi has no inspector thumbnail for its figures")
	if thumb is Node: (thumb as Node).free()
	_check(theme.part_transition == "scan", "scifi should scan in, not %s" % theme.part_transition)
	var hidden := 0
	for mesh in warden.find_children("*", "MeshInstance3D", true, false):
		if not skin.is_ancestor_of(mesh) and (mesh as MeshInstance3D).layers == 0: hidden += 1
	_check(hidden > 0, "scifi did not hide the part's own meshes")
	# Every direct (non-animated) switch between two bundled themes hands the parts over in the
	# same call: only the new theme's skin is left, and leaving for the dungeon shows every mesh.
	var ids := ["dungeon", "paper", "scifi", "ember"]
	for from in ids:
		for to in ids:
			if from == to: continue
			view.set_theme(from, false)
			await process_frame
			view.set_theme(to, false)
			for part in [warden, relic]:
				_check(to == "paper" or _skin_left(part, "paper_skin") == 0, "%s -> %s: paper pieces left on %s" % [from, to, part.name])
				_check(to == "scifi" or _skin_left(part, "scifi_skin") == 0, "%s -> %s: sci-fi pieces left on %s" % [from, to, part.name])
				var expected := {"paper": "PaperSkin", "scifi": "ScifiSkin"}
				_check(not expected.has(to) or part.get_node_or_null(str(expected[to])) != null, "%s -> %s: no %s skin on %s" % [from, to, to, part.name])
				if to == "dungeon": _check(_hidden_meshes(part) == 0, "%s -> dungeon: %d meshes stayed hidden on %s" % [from, _hidden_meshes(part), part.name])
			_check(view.state_snapshot() == before_state, "%s -> %s changed program state" % [from, to])
	# Animated round trip: the parts scan in, then collapse and power on in the dungeon again.
	view.set_theme("dungeon", false)
	await process_frame
	var dungeon_plate_scale := _nameplate_scale(warden)
	view.set_theme("scifi", true)
	await create_timer(view.theme_transition_length() + 0.6).timeout
	_check(warden.get_node_or_null("ScifiSkin") != null and relic.get_node_or_null("ScifiSkin") != null, "animated switch did not project the parts")
	_check(warden.scale.is_equal_approx(Vector3.ONE) and not warden.has_meta("openui_flip_home"), "scan did not land the part at rest: %s" % warden.scale)
	var switch_time := view.theme_transition_length() + 0.6
	view.set_theme("dungeon", true)
	var deadline := Time.get_ticks_msec() + int(switch_time * 1000.0)
	var largest_plate_ratio := 0.0
	while Time.get_ticks_msec() < deadline:
		await process_frame
		var scale := _nameplate_scale(warden)
		if scale != Vector3.ZERO:
			largest_plate_ratio = maxf(largest_plate_ratio, scale.y / dungeon_plate_scale.y)
	_check(largest_plate_ratio <= 1.12, "sci-fi -> dungeon enlarged the nameplate %.2fx" % largest_plate_ratio)
	_check(_skin_left(warden, "scifi_skin") == 0 and _skin_left(relic, "scifi_skin") == 0, "animated switch to dungeon left sci-fi pieces")
	_check(_hidden_meshes(warden) == 0 and _hidden_meshes(relic) == 0, "meshes stayed hidden after the animated switch from sci-fi")
	_check(warden.scale.is_equal_approx(Vector3.ONE), "scan out did not restore the part's size: %s" % warden.scale)
	_check(view.state_snapshot() == before_state, "scifi round trip changed program state")


func _check_ember(view: OpenUIWorldView, warden: Node3D, relic: Node3D, before_state: Dictionary) -> void:
	_check(view.set_theme("ember", false), "ember theme did not load by id")
	_check(view.current_theme().id == "ember", "ember theme id was not active")
	_check(view.current_theme().has_visual("Enemy", "skeleton_warrior") and view.current_theme().has_visual("Item", "sword"), "ember swapped visuals missing")
	_check(view.current_theme().font(true) != null and view.current_theme().font(false) != null, "ember fonts missing")
	_check(warden.get_node_or_null("PaperSkin") == null and warden.get_node_or_null("ScifiSkin") == null, "ember retained a skin-level theme")
	_check(view.statement_node("warden") == warden and view.statement_node("relic") == relic, "ember rebuilt parts")
	_check(view.state_snapshot() == before_state, "ember switch changed program state")
	view._theme_paths = view.available_themes()
	for expected in ["paper", "scifi", "dungeon", "paper"]:
		view._cycle_theme(true)
		_check(view.current_theme().id == expected, "showcase cycle reached %s instead of %s" % [view.current_theme().id, expected])
	view.set_theme("dungeon", false)
	view._cycle_theme(false)
	_check(view.current_theme().id == "ember", "theme chip cycle could not reach ember")


## Skin nodes of one theme group still attached to a part (its skin and pieces on its own nodes).
func _skin_left(part: Node3D, group: String) -> int:
	var count := 0
	for node in part.find_children("*", "", true, false):
		if node.is_in_group(group) and not node.is_queued_for_deletion() and node.get_parent() != null: count += 1
	return count


func _nameplate_scale(enemy: Node3D) -> Vector3:
	for label in enemy.find_children("*", "Label3D", true, false):
		if (label as Label3D).text.begins_with("Marsh Warden") and (label as Label3D).layers != 0:
			return (label.get_parent() as Node3D).global_basis.get_scale()
	return Vector3.ZERO


func _check(condition: bool, message: String) -> void:
	if not condition: _failure += message + "; "

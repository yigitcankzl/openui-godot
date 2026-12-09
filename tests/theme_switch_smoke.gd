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
	view.set_program("""
$hp = 9
root = Area([warden, relic])
warden = Enemy("Marsh Warden", "moss_dragon", $hp, 14, "", "table")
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
	print("theme switch smoke: %s (parts preserved, state preserved, named fallback, paper and sci-fi skins round-trip)" % ("OK" if _failure.is_empty() else "FAIL " + _failure))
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
## "no match" standee carrying the requested name, and a switch straight to paper and back to
## the dungeon leaves no sci-fi pieces or hidden meshes behind.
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
	var theme := view.current_theme()
	_check(theme.has_visual("Enemy", "skeleton_mage") and theme.has_visual("Item", "relic") and not theme.has_visual("Enemy", "moss_dragon"), "scifi vocabulary mismatch")
	_check(theme.font(true) != null and theme.font(false) != null and theme.font(true) != theme.font(false), "scifi fonts missing")
	var hidden := 0
	for mesh in warden.find_children("*", "MeshInstance3D", true, false):
		if not skin.is_ancestor_of(mesh) and (mesh as MeshInstance3D).layers == 0: hidden += 1
	_check(hidden > 0, "scifi did not hide the part's own meshes")
	var mid_state := view.state_snapshot()
	view.set_theme("paper", false)
	await create_timer(0.5).timeout
	_check(warden.get_node_or_null("ScifiSkin") == null and warden.get_node_or_null("PaperSkin") != null, "scifi to paper switch left the wrong skin")
	view.set_theme("dungeon", false)
	await create_timer(0.5).timeout
	_check(warden.get_node_or_null("ScifiSkin") == null and warden.get_node_or_null("PaperSkin") == null, "a skin stayed after switching back to the dungeon")
	var still_hidden := 0
	for mesh in warden.find_children("*", "MeshInstance3D", true, false):
		if (mesh as MeshInstance3D).layers == 0: still_hidden += 1
	for mesh in relic.find_children("*", "MeshInstance3D", true, false):
		if (mesh as MeshInstance3D).layers == 0: still_hidden += 1
	_check(still_hidden == 0, "%d meshes stayed hidden after leaving scifi" % still_hidden)
	_check(view.state_snapshot() == mid_state and mid_state == before_state, "scifi round trip changed program state")


func _check(condition: bool, message: String) -> void:
	if not condition: _failure += message + "; "

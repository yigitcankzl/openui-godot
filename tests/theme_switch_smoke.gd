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
	print("theme switch smoke: %s (parts preserved, state preserved, named fallback)" % ("OK" if _failure.is_empty() else "FAIL " + _failure))
	quit(0 if _failure.is_empty() else 1)


func _check(condition: bool, message: String) -> void:
	if not condition: _failure += message + "; "

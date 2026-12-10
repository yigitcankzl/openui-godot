extends SceneTree
## Six bounded live adventure runs. The harness only chooses world parts; every
## transition is sent through the same ChoiceCard/MapTable, Dice, Item, and Note
## activation path as a player click.

const OUT_ROOT := "res://tests/evals/out/adventure_live"
const TURN_TIMEOUT_MS := 50000
const DEMO_COPY_MARKERS := [
	"ashbone", "graveguard", "moonlit relic", "the watcher's oath", "iron sword",
	"camp", "lantern marsh", "copper ferry", "lantern trail", "marsh warden",
	"reed scout", "riverglass relic", "the ferryman's debt", "copper lantern",
	"bone rises from the dark. roll before it reaches you.",
	"three roads wait beneath your hand. choose one.",
	"the dust settles around something worth keeping.",
	"a new promise waits on the wall. tear it free to accept.",
	"a road merchant opens a worn case of steel.",
]
const SCENARIOS: Array[Dictionary] = [
	{"id": "old_keep_victory", "choice": "old keep", "steps": ["dice", "dice", "loot", "quest"], "prompt": "First answer only: offer Old Keep, River Road, and Mire Cave as three pickable destinations; do not advance until I click one. I will choose Old Keep. After that make a clear two-roll skeleton ambush, then physical loot and a quest note. Use the declared state, travel, attack, take_loot, and accept_quest tools."},
	{"id": "river_merchant", "choice": "river", "steps": ["item", "quest"], "prompt": "First answer only: show a travel map with Old Keep, River Road, and Mire Cave; do not show the next scene yet. I will choose River Road. After travel, show a road merchant with a physical Copper Lantern Item plus PriceTag and let me buy or accept one concrete quest using declared host tools."},
	{"id": "mire_riddle", "choice": "mire", "steps": ["choice", "quest"], "prompt": "First answer only: show a travel map with Old Keep, River Road, and Mire Cave; do not show the next scene yet. I will choose Mire Cave. Then make the next moment a physical riddle using ChoiceCard, followed by a quest note. Use a declared Mutation for each outcome."},
	{"id": "old_keep_failed_roll", "choice": "old keep", "steps": ["dice", "flee", "quest"], "prompt": "First answer only: show a travel map with Old Keep, River Road, and Mire Cave; do not show the next scene yet. I will choose Old Keep. Then create a dangerous trap or ambush with a Dice flee check. A failed roll must be a valid host-resolved outcome before the final quest note; do not decide the result in prose."},
	{"id": "river_camp", "choice": "river", "steps": ["item", "quest"], "prompt": "First answer only: show a travel map with Old Keep, River Road, and Mire Cave; do not show the next scene yet. I choose River Road. Then give me a physical merchant Copper Lantern Item with a buy Mutation, followed by a compact quest Note on the board. Keep each answer to one scene."},
	{"id": "mire_escape", "choice": "mire", "steps": ["dice", "flee", "quest"], "prompt": "First answer only: show a travel map with Old Keep, River Road, and Mire Cave; do not show the next scene yet. I choose Mire Cave. Then show a physical Dice trap and let me flee with a declared Mutation, including either a failed or successful host outcome, then show a quest Note."},
]

var _rows: Array[Dictionary] = []
var _scenario_results: Array[Dictionary] = []
var _current: Dictionary = {}
var _expected_tools: Array[String] = []
var _unknown: Array[String] = []
var _current_scene: AdventureScene
var _turn_waiting := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not OpenUILLMClient.is_configured():
		print("live adventure eval: no LLM configuration (no key printed)")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_ROOT))
	var args := OS.get_cmdline_user_args()
	var only := str(args[1]).strip_edges() if args.size() > 1 else ""
	for scenario in SCENARIOS:
		if not only.is_empty() and str(scenario.id) != only: continue
		await _play_scenario(scenario)
	_write_report()
	var usable := 0
	for row in _rows: if bool(row.get("usable_turn", false)): usable += 1
	var first_times: Array[int] = []
	for row in _rows:
		if int(row.get("time_to_first_part_ms", -1)) >= 0: first_times.append(int(row.time_to_first_part_ms))
	var copied_turns := 0
	for row in _rows:
		if not row.get("demo_copy_matches", []).is_empty(): copied_turns += 1
	print("live adventure eval: %d turns, %d usable (%.1f%%), median first part %d ms, demo-copy turns %d" % [_rows.size(), usable, 100.0 * usable / maxi(1, _rows.size()), _median(first_times), copied_turns])
	quit(0)


func _play_scenario(scenario: Dictionary) -> void:
	_current_scene = (load("res://examples/adventure/adventure.tscn") as PackedScene).instantiate() as AdventureScene
	_current_scene.name = str(scenario.id)
	_current_scene.force_replay = false
	_current_scene.auto_begin = false
	_current_scene.record_live = false
	root.add_child(_current_scene)
	_current_scene.gm.model_turn_started.connect(_on_turn_started)
	_current_scene.gm.model_turn_finished.connect(_on_turn_finished)
	_current_scene.gm.failed.connect(_on_turn_failed)
	_current_scene.view.unknown_component.connect(_on_unknown_component)
	_current_scene.view.chunk_pushed.connect(_on_chunk)
	_expected_tools = ["state", "travel"]
	_current_scene.gm.begin(str(scenario.prompt))
	await _wait_for_turn()
	var completed: Array[String] = []
	if await _activate_choice(str(scenario.choice)): completed.append("choice:" + str(scenario.choice))
	await _wait_for_turn(true)
	for step in scenario.steps:
		if _current_scene == null: break
		_expected_tools = _tools_for_step(str(step))
		if not await _activate_step(str(step)):
			# A trap Dice can resolve fleeing in the same activation; in that case
			# the next response is already the consequence scene.
			if str(step) == "flee" and _current_scene.state.last_roll > 0:
				completed.append("flee:same_dice")
				continue
			# Still log the model turn; a missing player target is a harness-visible failure.
			break
		completed.append(str(step))
		await _wait_for_turn(true)
	_scenario_results.append({
		"id": str(scenario.id),
		"completed_actions": completed,
		"expected_actions": scenario.steps,
		"full_playthrough": completed.size() == scenario.steps.size() + 1,
		"final_state": _current_scene.state.snapshot(),
	})
	_current_scene.queue_free()
	await process_frame


func _on_turn_started(number: int, message: String) -> void:
	_current = {
		"number": number,
		"message": message,
		"started_ms": Time.get_ticks_msec(),
		"baseline_parts": _current_scene.view.rendered_node_count() if _current_scene != null else 0,
		"first_part_ms": -1,
		"chunks": 0,
		"raw": "",
		"error": "",
	}
	_unknown.clear()
	_turn_waiting = true


func _on_turn_finished(number: int, program: String) -> void:
	if _current.is_empty() or int(_current.get("number", -1)) != number: return
	_current.raw = program
	_finalize_turn()


func _on_turn_failed(message: String) -> void:
	if _current.is_empty(): return
	_current.error = message
	_finalize_turn()


func _on_unknown_component(name: String, _props: Dictionary) -> void:
	if not _unknown.has(name): _unknown.append(name)


func _on_chunk(_text: String) -> void:
	if not _current.is_empty(): _current.chunks = int(_current.get("chunks", 0)) + 1


func _finalize_turn() -> void:
	if _current.is_empty(): return
	var elapsed := Time.get_ticks_msec() - int(_current.started_ms)
	var errors: Array = _current_scene.view.last_result.get("errors", []) if _current_scene != null else []
	var fatal: Array = []
	for error in errors:
		if str(error.get("severity", "error")) != "warning": fatal.append(error)
	var raw := str(_current.get("raw", ""))
	var demo_copy_matches := _demo_copy_matches(raw)
	var missing_tools: Array[String] = []
	for tool in _required_tools_for_raw(raw):
		if not raw.contains('Query("' + tool + '"') and not raw.contains('Mutation("' + tool + '"'):
			missing_tools.append(tool)
	var empty := _current_scene == null or _current_scene.view.rendered_node_count() <= 0 or _current_scene.view.last_result.get("root") == null
	var usable := str(_current.get("error", "")).is_empty() and fatal.is_empty() and not empty
	var scenario_id := "unknown"
	if _current_scene != null: scenario_id = _current_scene.name
	var id := "%02d" % _rows.size()
	var base := OUT_ROOT + "/turn_" + id
	var raw_path := base + ".oui"
	var raw_file := FileAccess.open(raw_path, FileAccess.WRITE)
	if raw_file != null: raw_file.store_string(raw)
	var row := {
		"id": id,
		"scenario": scenario_id,
		"turn": _current.number,
		"message": _current.message,
		"usable_turn": usable,
		"error": _current.error,
		"parse_errors": errors,
		"fatal_parse_errors": fatal,
		"unknown_components": _unknown.duplicate(),
		"missing_tools": missing_tools,
		"empty_render": empty,
		"chunks": _current.chunks,
		"time_to_first_part_ms": _current.first_part_ms,
		"total_time_ms": elapsed,
		"raw": raw_path,
		"demo_copy_matches": demo_copy_matches,
	}
	var json_file := FileAccess.open(base + ".json", FileAccess.WRITE)
	if json_file != null: json_file.store_string(JSON.stringify(row, "  "))
	_rows.append(row)
	_current.clear()
	_turn_waiting = false


func _wait_for_turn(expect_new := false) -> void:
	var deadline := Time.get_ticks_msec() + TURN_TIMEOUT_MS
	var new_turn_deadline := Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < deadline:
		if _current.is_empty():
			if expect_new and Time.get_ticks_msec() < new_turn_deadline:
				await process_frame
				continue
			# response_done can precede OpenUILLMClient's final transport cleanup by
			# one frame; the GM already owns the completed scene at this point.
			var cleanup_deadline := Time.get_ticks_msec() + 5000
			while _current_scene != null and _current_scene.gm.client.is_active() and Time.get_ticks_msec() < cleanup_deadline:
				await process_frame
			return
		if not _current.is_empty() and _current_scene != null:
			if _current.first_part_ms < 0 and _current_scene.view.rendered_node_count() > int(_current.baseline_parts):
				_current.first_part_ms = Time.get_ticks_msec() - int(_current.started_ms)
		if not _turn_waiting:
			return
		await process_frame
	if not _current.is_empty():
		_current.error = "timeout"
		_finalize_turn()


func _activate_choice(wanted: String) -> bool:
	var wanted_lower := wanted.to_lower()
	for key in _current_scene.view._nodes:
		var raw_node: Variant = _current_scene.view._nodes[key]
		if not is_instance_valid(raw_node): continue
		var node := raw_node as Node3D
		if not is_instance_valid(node) or str(node.get_meta("openui_type", "")) != "ChoiceCard": continue
		var props: Dictionary = node.get_meta("openui_props", {})
		if str(props.get("label", "")).to_lower().contains(wanted_lower) or wanted_lower.contains(str(props.get("label", "")).to_lower()):
			_current_scene.view.activate(str(key))
			return true
	# A model may provide only a MapTable. Invoke the same map-node pick callback.
	for key in _current_scene.view._nodes:
		var raw_map: Variant = _current_scene.view._nodes[key]
		if not is_instance_valid(raw_map): continue
		var map := raw_map as Node3D
		if is_instance_valid(map) and str(map.get_meta("openui_type", "")) == "MapTable" and map.has_method("_emit_pick"):
			map.call("_emit_pick", "river" if wanted_lower.contains("river") else ("mire_cave" if wanted_lower.contains("mire") else "old_keep"))
			return true
	return false


func _activate_step(step: String) -> bool:
	var wanted_type := ""
	match step:
		"dice": wanted_type = "Dice"
		"item", "loot": wanted_type = "Item"
		"quest": wanted_type = "Note"
		"choice": wanted_type = "ChoiceCard"
		"flee": wanted_type = "Dice"
	for key in _current_scene.view._nodes:
		var raw_node: Variant = _current_scene.view._nodes[key]
		if not is_instance_valid(raw_node): continue
		var node := raw_node as Node3D
		if not is_instance_valid(node) or str(node.get_meta("openui_type", "")) != wanted_type: continue
		_current_scene.view.activate(str(key))
		return true
	return false


func _write_report() -> void:
	var file := FileAccess.open(OUT_ROOT + "/report.json", FileAccess.WRITE)
	var copied_turns := 0
	var matches: Array[String] = []
	for row in _rows:
		var row_matches: Array = row.get("demo_copy_matches", [])
		if not row_matches.is_empty(): copied_turns += 1
		for match in row_matches:
			if not matches.has(str(match)): matches.append(str(match))
	var copy_check := {"turns_checked": _rows.size(), "turns_with_demo_copy": copied_turns, "matches": matches, "clean": copied_turns == 0}
	if file != null: file.store_string(JSON.stringify({"turns": _rows.size(), "rows": _rows, "scenarios": _scenario_results, "copy_check": copy_check}, "  "))


func _demo_copy_matches(raw: String) -> Array[String]:
	var lowered := raw.to_lower()
	var matches: Array[String] = []
	for marker in DEMO_COPY_MARKERS:
		if lowered.contains(str(marker)):
			matches.append(str(marker))
	return matches


func _tools_for_step(step: String) -> Array[String]:
	match step:
		"dice": return ["state", "attack"]
		"flee": return ["state", "flee"]
		"item": return ["state", "buy_item"]
		"loot": return ["state", "take_loot"]
		"quest", "choice": return ["accept_quest"]
	return ["state"]


func _required_tools_for_raw(raw: String) -> Array[String]:
	var required: Array[String] = []
	if raw.contains("MapTable") or raw.contains("ChoiceCard") and raw.contains('Mutation("travel"'): required.append("travel")
	if raw.contains("Dice"):
		if raw.contains('Mutation("flee"'): required.append("flee")
		elif raw.contains('Mutation("attack"'): required.append("attack")
		else: required.append("attack")
	if raw.contains("Item"):
		if raw.contains('Mutation("take_loot"'): required.append("take_loot")
		elif raw.contains('Mutation("buy_item"'): required.append("buy_item")
		else: required.append("buy_item")
	if raw.contains("Note") or raw.contains("ChoiceCard") and raw.contains('Mutation("accept_quest"'): required.append("accept_quest")
	return required


func _median(values: Array[int]) -> int:
	if values.is_empty(): return -1
	values.sort()
	return values[values.size() / 2]

## Bounded live-model reliability evaluation.
## Usage: xvfb-run -a -s "-screen 0 1920x1080x24" $GODOT --headless --audio-driver Dummy --path . -s tools/live_eval.gd -- baseline
## The optional label is used for the raw-output directory and report metadata.
extends SceneTree

const TIMEOUT_SECONDS := 45.0
const STREAM_IDLE_SECONDS := 8.0
const USAGE_IDLE_SECONDS := 0.75
const MAX_CALLS := 120
const OUT_ROOT := "res://tests/evals/out"
const TAVERN_SPEC := "res://addons/openui/library/game.spec.json"
const TAVERN_PROMPT := "res://addons/openui/library/game.prompt.txt"
const UI_SPEC := "res://addons/openui/library/intelligent_ui.spec.json"
const UI_PROMPT := "res://addons/openui/library/intelligent_ui.prompt.txt"

const MARA_REQUESTS: Array[Dictionary] = [
	{"id": "quests", "prompt": "What work do you have for me?", "tools": ["get_quests", "accept_quest"], "components": ["QuestCard"]},
	{"id": "dangerous", "prompt": "Anything dangerous that pays well?", "tools": ["get_quests", "accept_quest"], "components": ["QuestCard"]},
	{"id": "easy", "prompt": "Something easy and quick?", "tools": ["get_quests", "accept_quest"], "components": ["QuestCard"]},
	{"id": "road", "prompt": "Do you have a job near the front door?", "tools": ["get_quests", "accept_quest"], "components": ["QuestCard", "Waypoint"]},
	{"id": "cellar", "prompt": "Tell me about the cellar trouble.", "tools": ["get_quests", "accept_quest"], "components": ["QuestCard", "Waypoint"]},
	{"id": "best_reward", "prompt": "Which quest has the best reward?", "tools": ["get_quests", "accept_quest"], "components": ["QuestCard"]},
	{"id": "rumors", "prompt": "Any rumors or gossip in the tavern?", "tools": ["get_quest_log"], "components": ["DialogueChoices"]},
	{"id": "rumor_choices", "prompt": "I want to ask about the road, the cellar, and Brom.", "tools": ["get_quest_log"], "components": ["DialogueChoices"]},
	{"id": "quest_log", "prompt": "Show me my quest log and current progress.", "tools": ["get_quest_log"], "components": ["QuestLog"]},
	{"id": "active_log", "prompt": "Which of my quests are active?", "tools": ["get_quest_log"], "components": ["QuestLog"]},
	{"id": "accept_cellar", "prompt": "Put the cellar quest on the board so I can accept it.", "tools": ["get_quests", "accept_quest"], "components": ["QuestCard"]},
	{"id": "accept_wolves", "prompt": "Show me the gate job and let me accept it.", "tools": ["get_quests", "accept_quest"], "components": ["QuestCard", "Waypoint"]},
	{"id": "heal", "prompt": "I need a short drink before choosing work.", "tools": ["get_quests", "quaff"], "components": ["QuestCard"]},
	{"id": "patch_waypoint", "prompt": "Now add a Waypoint for the cellar hatch to this board, keeping the existing quests intact.", "tools": ["get_quests", "accept_quest"], "components": ["Waypoint"], "follow_up": true},
	{"id": "patch_rumor", "prompt": "Keep this board and add one compact DialogueChoices block with two questions for Mara.", "tools": ["get_quests", "accept_quest"], "components": ["DialogueChoices"], "follow_up": true},
]

const BROM_REQUESTS: Array[Dictionary] = [
	{"id": "shop", "prompt": "What do you have for sale?", "tools": ["get_player", "get_shop_stock", "buy_item"], "components": ["ItemSlot", "Coin"]},
	{"id": "weapons", "prompt": "Show me your best weapons.", "tools": ["get_player", "get_shop_stock", "buy_item"], "components": ["ItemSlot", "Coin"]},
	{"id": "budget", "prompt": "What can I afford with my gold?", "tools": ["get_player", "get_shop_stock", "buy_item"], "components": ["ItemSlot", "Coin"]},
	{"id": "defense", "prompt": "I need something defensive for the next fight.", "tools": ["get_player", "get_shop_stock", "buy_item"], "components": ["ItemSlot", "StatBar"]},
	{"id": "healing", "prompt": "Show me the healing option and its price.", "tools": ["get_player", "get_shop_stock", "buy_item"], "components": ["ItemSlot"]},
	{"id": "compare", "prompt": "Compare the Iron Sword with my equipped gear.", "tools": ["get_player", "get_shop_stock", "get_item", "get_equipped", "buy_item"], "components": ["ItemSlot", "ItemCompare"]},
	{"id": "compare_shield", "prompt": "Compare the Oak Shield with what I have equipped.", "tools": ["get_player", "get_shop_stock", "get_item", "get_equipped", "buy_item"], "components": ["ItemSlot", "ItemCompare"]},
	{"id": "chest", "prompt": "Show the barrow chest loot and my inventory.", "tools": ["get_player", "get_loot", "take_loot", "move_item"], "components": ["LootWindow", "InventoryGrid"]},
	{"id": "loot_take", "prompt": "I want to take something from the chest.", "tools": ["get_player", "get_loot", "take_loot", "move_item"], "components": ["LootWindow", "InventoryGrid"]},
	{"id": "inventory", "prompt": "Let me inspect and rearrange my inventory.", "tools": ["get_player", "move_item"], "components": ["InventoryGrid"]},
	{"id": "helm", "prompt": "Do you have a helm, and what does it improve?", "tools": ["get_player", "get_shop_stock", "buy_item"], "components": ["ItemSlot"]},
	{"id": "lockpick", "prompt": "Is there anything useful for opening locks?", "tools": ["get_player", "get_shop_stock", "buy_item"], "components": ["ItemSlot"]},
	{"id": "buy_patch", "prompt": "Keep this shop and add a compact note that buying refreshes gold and stock.", "tools": ["get_player", "get_shop_stock", "buy_item"], "components": ["Text"], "follow_up": true},
	{"id": "compare_patch", "prompt": "Keep the shop and add the item comparison beside the existing list.", "tools": ["get_player", "get_shop_stock", "get_item", "get_equipped", "buy_item"], "components": ["ItemCompare"], "follow_up": true},
	{"id": "chest_patch", "prompt": "Keep this screen and add the chest loot window plus a 12-slot inventory grid.", "tools": ["get_player", "get_loot", "take_loot", "move_item"], "components": ["LootWindow", "InventoryGrid"], "follow_up": true},
]

const LIVE_2D_REQUESTS: Array[Dictionary] = [
	{"id": "blacksmith", "prompt": "A compact blacksmith shop with three item cards, prices, current gold, and working Buy buttons.", "components": ["Grid", "Card", "Button"]},
	{"id": "bookshop", "prompt": "A small bookshop with a search field, genre selector, three book cards, and a clear empty-state action.", "components": ["Input", "Select", "Card", "Button"]},
	{"id": "sales", "prompt": "A sales dashboard with three KPI cards, a monthly bar chart, and a sales table.", "components": ["Card", "Chart", "Table"]},
	{"id": "operations", "prompt": "An operations dashboard with a status badge, four KPI cards, a line chart, and a recent-events table.", "components": ["Badge", "Card", "Chart", "Table"]},
	{"id": "registration", "prompt": "A polished account registration form with name, email, password, plan select, validation, and a submit button.", "components": ["Form", "Input", "Select", "Button"]},
	{"id": "feedback", "prompt": "A customer feedback form with a rating selector, comment text area, contact checkbox, and submit button.", "components": ["Form", "Select", "TextArea", "Checkbox", "Button"]},
	{"id": "workout", "prompt": "A compact weekly workout plan with seven day cards, a three-column grid, and a 30-minute Timer with its own controls.", "components": ["Grid", "Card", "Timer"]},
	{"id": "recipes", "prompt": "A recipe planner with a featured recipe, ingredients list, preparation steps, servings control, and save button.", "components": ["Card", "List", "Slider", "Button"]},
	{"id": "meal_form", "prompt": "A meal-planning form with dietary preference select, servings number input, date picker, and generate button.", "components": ["Form", "Select", "Input", "DatePicker", "Button"]},
	{"id": "budget", "prompt": "A personal budget dashboard with income and expense KPI cards, a donut chart, and a category table.", "components": ["Card", "Chart", "Table"]},
	{"id": "kanban", "prompt": "A compact project board with three columns of task cards, priority badges, and an Add task button.", "components": ["Grid", "Card", "Badge", "Button"]},
	{"id": "travel", "prompt": "A travel packing checklist with destination selector, progress text, grouped checklist items, and a reset button.", "components": ["Select", "Checkbox", "Button"]},
	{"id": "survey", "prompt": "A short product survey with a title, radio choice cards, optional comment area, and a send button.", "components": ["RadioGroup", "TextArea", "Button"]},
	{"id": "timer", "prompt": "A focused study screen with a 25-minute Timer, session title, three short tips, and a reset action.", "components": ["Timer", "Card", "Button"]},
	{"id": "inventory_form", "prompt": "A pantry inventory form with item name, quantity, unit selector, expiry date, and Add item button beside a compact list.", "components": ["Form", "Input", "Select", "DatePicker", "List", "Button"]},
]

const EDITOR_REQUESTS: Array[Dictionary] = [
	{"id": "sliders", "prompt": "Make a compact tuning panel for the selected enemies with speed and HP sliders and Apply buttons.", "components": ["Slider", "Button"]},
	{"id": "colors", "prompt": "Build a panel to tune the selected enemies' tint and visibility, with a color picker, checkbox, and Apply button.", "components": ["ColorField", "Checkbox", "Button"]},
	{"id": "combat", "prompt": "Create a combat tuning panel for the selected enemies with HP, speed, and aggressive controls, each with one Apply action.", "components": ["Slider", "Checkbox", "Button"]},
	{"id": "selection", "prompt": "Show a concise inspector card for each selected enemy with its current properties and Select buttons.", "components": ["Card", "Button"]},
	{"id": "mixed", "prompt": "Make a dark editor panel for the selected enemies with numeric sliders, a tint picker, a visibility checkbox, and undoable Apply buttons.", "components": ["Slider", "ColorField", "Checkbox", "Button"]},
]

var _label := "live"
var _only: Dictionary = {}
var _calls := 0
var _rows: Array[Dictionary] = []
var _failure := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not OpenUILLMClient.is_configured():
		print("live eval: no LLM configuration (no key printed)")
		quit(2)
		return
	var args := OS.get_cmdline_user_args()
	if not args.is_empty(): _label = str(args[0]).strip_edges().replace("/", "_")
	if args.size() > 1:
		for value in str(args[1]).split(","): _only[str(value).strip_edges()] = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_ROOT + "/" + _label))
	await _run_tavern_suite("tavern_mara", MARA_REQUESTS, TavernTools.MARA_PERSONA)
	await _run_tavern_suite("tavern_brom", BROM_REQUESTS, TavernTools.BROM_PERSONA)
	await _run_ui_suite("live_2d", LIVE_2D_REQUESTS)
	await _run_editor_suite()
	_write_report()
	print("live eval: %d calls, %d usable renders, %d clean" % [_calls, _usable_count(), _clean_count()])
	quit(0 if _failure.is_empty() else 1)


func _run_tavern_suite(suite: String, requests: Array[Dictionary], persona: String) -> void:
	for request in requests:
		if not _selected(request): continue
		if _calls >= MAX_CALLS: _failure = "call budget exceeded"; return
		var state := root.get_node_or_null("GameState") as TavernGameState
		if state == null:
			state = TavernGameState.new()
			root.add_child(state)
		state.reset()
		var harness := Node.new()
		harness.name = "Eval_" + suite + "_" + str(request.id)
		root.add_child(harness)
		var view := OpenUIView.new()
		view.name = "View"
		view.library = OpenUIComponentRegistry.from_file(TAVERN_SPEC)
		view.theme_preset = "tavern_board" if suite.ends_with("mara") else "tavern_shop"
		view.reveal_pacing = false
		view.custom_minimum_size = Vector2(960, 720)
		harness.add_child(view)
		var client := OpenUILLMClient.new()
		client.name = "Client"
		client.timeout_seconds = TIMEOUT_SECONDS
		harness.add_child(client)
		var session := OpenUISession.new()
		session.name = "Session"
		session.prompt_path = TAVERN_PROMPT
		session.persona = TavernTools.QUERY_NOTE + "\n\n" + persona + "\n\n" + TavernTools.FINAL_RULES
		session.view_path = NodePath("../" + view.name)
		session.client_path = NodePath("../" + client.name)
		harness.add_child(session)
		session.bind(view, client)
		TavernTools.register(session, state)
		var result := await _ask_and_measure(suite, request, session, view, client, harness, false)
		_rows.append(result)
		if bool(request.get("follow_up", false)) and not _failure.begins_with("call budget"):
			var follow := request.duplicate(true)
			follow.id = str(request.id) + "_patch"
			follow.prompt = str(request.prompt)
			var patch_result := await _ask_and_measure(suite, follow, session, view, client, harness, true)
			_rows.append(patch_result)
		harness.queue_free()
		await process_frame


func _run_ui_suite(suite: String, requests: Array[Dictionary]) -> void:
	for request in requests:
		if not _selected(request): continue
		if _calls >= MAX_CALLS: _failure = "call budget exceeded"; return
		var harness := Node.new()
		harness.name = "Eval_" + suite + "_" + str(request.id)
		root.add_child(harness)
		var view := OpenUIView.new()
		view.name = "View"
		view.library = OpenUIComponentRegistry.from_file(UI_SPEC)
		view.reveal_pacing = false
		view.custom_minimum_size = Vector2(1280, 800)
		harness.add_child(view)
		var client := OpenUILLMClient.new()
		client.name = "Client"
		client.timeout_seconds = TIMEOUT_SECONDS
		harness.add_child(client)
		var session := OpenUISession.new()
		session.name = "Session"
		session.view_path = NodePath("../" + view.name)
		session.client_path = NodePath("../" + client.name)
		harness.add_child(session)
		session.bind(view, client)
		var result := await _ask_and_measure(suite, request, session, view, client, harness, false)
		_rows.append(result)
		harness.queue_free()
		await process_frame


func _run_editor_suite() -> void:
	var packed := load("res://examples/editor_demo/editor_demo.tscn") as PackedScene
	var scene := packed.instantiate() if packed != null else Node.new()
	root.add_child(scene)
	var selected: Array = []
	for name in ["Goblin", "Orc"]:
		var node := scene.get_node_or_null(name)
		if node != null: selected.append(node)
	var context := {
		"Editor selection": OpenUIEditorTools.get_selection(scene, selected),
		"Scene tree": OpenUIEditorTools.get_scene_tree(scene),
	}
	for request in EDITOR_REQUESTS:
		if not _selected(request): continue
		if _calls >= MAX_CALLS: _failure = "call budget exceeded"; break
		var harness := Node.new()
		harness.name = "Eval_editor_" + str(request.id)
		root.add_child(harness)
		var view := OpenUIView.new()
		view.name = "View"
		view.library = OpenUIEditorTools.make_registry()
		view.reveal_pacing = false
		harness.add_child(view)
		var client := OpenUILLMClient.new()
		client.name = "Client"
		client.timeout_seconds = TIMEOUT_SECONDS
		harness.add_child(client)
		var session := OpenUISession.new()
		session.name = "Session"
		session.persona = OpenUIEditorDock.PERSONA
		session.view_path = NodePath("../" + view.name)
		session.client_path = NodePath("../" + client.name)
		harness.add_child(session)
		session.bind(view, client)
		OpenUIEditorTools.register(session, {"root": func() -> Node: return scene, "selected": func() -> Array: return selected})
		var result := await _ask_and_measure("editor", request, session, view, client, harness, false, context)
		_rows.append(result)
		harness.queue_free()
		await process_frame
	scene.queue_free()


func _ask_and_measure(suite: String, request: Dictionary, session: OpenUISession, view: OpenUIView, client: OpenUILLMClient, harness: Node, patch: bool, context: Variant = null) -> Dictionary:
	_calls += 1
	var call_id := "%s_%02d_%s%s" % [suite, _calls, str(request.id), "_patch" if patch else ""]
	var output := ""
	var error := ""
	var done := false
	var chunks := 0
	var first_render_ms := -1
	var unknown: Array[String] = []
	var started := Time.get_ticks_msec()
	var last_activity := started
	var usage_seen := false
	var result := {}
	var on_chunk := func(text: String) -> void:
		chunks += 1
		output += text
		last_activity = Time.get_ticks_msec()
		if first_render_ms < 0 and view.rendered_node_count() > 0: first_render_ms = Time.get_ticks_msec() - started
	var on_view_chunk := func(_text: String) -> void:
		last_activity = Time.get_ticks_msec()
		if first_render_ms < 0 and view.rendered_node_count() > 0: first_render_ms = Time.get_ticks_msec() - started
	var on_usage := func(_usage: Dictionary) -> void:
		usage_seen = true
		last_activity = Time.get_ticks_msec()
	var on_unknown := func(name: String, _props: Dictionary) -> void:
		if not unknown.has(name): unknown.append(name)
	var on_done := func(text: String) -> void:
		output = text
		done = true
	var on_failed := func(message: String) -> void:
		error = message
		done = true
	client.chunk.connect(on_chunk)
	view.chunk_pushed.connect(on_view_chunk)
	client.usage_updated.connect(on_usage)
	view.unknown_component.connect(on_unknown)
	client.done.connect(on_done)
	client.failed.connect(on_failed)
	var prompt := str(request.prompt)
	if patch: prompt += " Return only changed statements; preserve the existing root and all existing data wiring."
	var accepted := session.ask(prompt, context)
	if not accepted and not done: error = "session rejected request"; done = true
	var deadline := started + int(TIMEOUT_SECONDS * 1000.0)
	while not done and Time.get_ticks_msec() < deadline:
		if first_render_ms < 0 and view.rendered_node_count() > 0: first_render_ms = Time.get_ticks_msec() - started
		var idle_limit := USAGE_IDLE_SECONDS if usage_seen else STREAM_IDLE_SECONDS
		if first_render_ms >= 0 and Time.get_ticks_msec() - last_activity >= int(idle_limit * 1000.0):
			# A few OpenAI-compatible gateways omit [DONE]. The rendered stream is still
			# complete after an idle gap, so finalize it exactly as a normal response.
			client.cancel()
			view.end_stream()
			done = true
			break
		await process_frame
	if not done: error = "timeout"; client.cancel()
	if first_render_ms < 0 and view.rendered_node_count() > 0: first_render_ms = Time.get_ticks_msec() - started
	await process_frame
	if output.is_empty(): output = view.program_text()
	var elapsed := Time.get_ticks_msec() - started
	var fatal_errors: Array = []
	for item in view.last_result.get("errors", []):
		if not item is Dictionary or str(item.get("severity", "error")) != "warning": fatal_errors.append(item)
	var unresolved: Array = view.last_result.get("unresolved", [])
	var missing_tools: Array[String] = []
	for tool in request.get("tools", []):
		if not _contains_call(output, str(tool)) and not (patch and _contains_call(view.program_text(), str(tool))): missing_tools.append(str(tool))
	var missing_components: Array[String] = []
	for component in request.get("components", []):
		if not output.contains(str(component)) and not (patch and view.program_text().contains(str(component))): missing_components.append(str(component))
	var empty_render := view.rendered_node_count() <= 0 or view.last_result.get("root") == null
	var usable_render := error.is_empty() and fatal_errors.is_empty() and not empty_render
	var clean := error.is_empty() and fatal_errors.is_empty() and unresolved.is_empty() and unknown.is_empty() and missing_tools.is_empty() and missing_components.is_empty() and not empty_render
	var raw_path := OUT_ROOT + "/" + _label + "/" + call_id + ".oui"
	var raw_file := FileAccess.open(raw_path, FileAccess.WRITE)
	if raw_file != null: raw_file.store_string(output)
	var row := {
		"id": call_id,
		"suite": suite,
		"prompt_id": str(request.id),
		"patch": patch,
		"usable_render": usable_render,
		"clean": clean,
		"error": error,
		"fatal_errors": fatal_errors,
		"parse_errors": fatal_errors,
		"unresolved": unresolved,
		"unknown_components": unknown,
		"missing_tools": missing_tools,
		"missing_components": missing_components,
		"empty_render": empty_render,
		"chunks": chunks,
		"time_to_first_render_ms": first_render_ms,
		"total_time_ms": elapsed,
		"tokens": client.last_usage,
		"raw": raw_path,
	}
	var json_file := FileAccess.open(OUT_ROOT + "/" + _label + "/" + call_id + ".json", FileAccess.WRITE)
	if json_file != null: json_file.store_string(JSON.stringify(row, "  "))
	return row


func _contains_call(text: String, name: String) -> bool:
	return text.contains("Query(\"" + name + "\"") or text.contains("Mutation(\"" + name + "\"")


func _selected(request: Dictionary) -> bool:
	return _only.is_empty() or _only.has(str(request.id))


func _clean_count() -> int:
	var count := 0
	for row in _rows:
		if bool(row.get("clean", false)): count += 1
	return count


func _usable_count() -> int:
	var count := 0
	for row in _rows:
		if bool(row.get("usable_render", false)): count += 1
	return count


func _write_report() -> void:
	var file := FileAccess.open(OUT_ROOT + "/" + _label + ".json", FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"label": _label, "calls": _calls, "usable_renders": _usable_count(), "clean": _clean_count(), "rows": _rows}, "  "))

# Usage: godot --headless --path . -s tools/record_tavern.gd [-- mara_quests brom_shop ...]
# Records real model streams for the tavern through the normal session path (needs an LLM configuration).
extends SceneTree

const REQUESTS: Array[Dictionary] = [
	{"file": "mara_quests", "npc": "mara", "prompt": "What work do you have for me?", "needs": ["get_quests", "accept_quest", "QuestCard"]},
	{"file": "mara_dangerous", "npc": "mara", "prompt": "Anything dangerous that pays well?", "needs": ["get_quests", "accept_quest", "QuestCard"]},
	{"file": "mara_easy", "npc": "mara", "prompt": "Something easy and quick?", "needs": ["get_quests", "accept_quest", "QuestCard"]},
	{"file": "brom_shop", "npc": "brom", "prompt": "What do you have for sale?", "needs": ["get_shop_stock", "get_player", "buy_item", "ItemSlot", "Coin"]},
	{"file": "brom_weapons", "npc": "brom", "prompt": "Show me your best weapons.", "needs": ["get_shop_stock", "get_player", "buy_item", "ItemSlot", "Coin"]},
	{"file": "brom_budget", "npc": "brom", "prompt": "What can I afford with my gold?", "needs": ["get_shop_stock", "get_player", "buy_item", "ItemSlot", "Coin"]},
]

var _answer := ""
var _error := ""
var _finished := false
var _spec: Dictionary


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not OpenUILLMClient.is_configured():
		print("record: no LLM configuration")
		quit(1)
		return
	_spec = JSON.parse_string(FileAccess.get_file_as_string(TavernSurface.GAME_SPEC))
	var state := root.get_node("GameState") as TavernGameState
	var selected := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://examples/tavern_3d/recordings"))
	for request in REQUESTS:
		if not selected.is_empty() and not selected.has(str(request.file)): continue
		var hint := ""
		var valid := false
		for attempt in 5:
			state.reset()
			var surface := TavernSurface.new()
			root.add_child(surface)
			surface.setup(Vector2(1, 1), Vector2i(640, 940), TavernTools.MARA_PERSONA if request.npc == "mara" else TavernTools.BROM_PERSONA, state, false, "tavern_board" if request.npc == "mara" else "tavern_shop")
			surface.client.done.connect(func(text: String) -> void: _answer = text; _finished = true)
			surface.client.failed.connect(func(message: String) -> void: _error = message; _finished = true)
			_finished = false
			_answer = ""
			_error = ""
			var message := str(request.prompt)
			if attempt > 0: message += " (Your previous answer was rejected: " + hint + ". Return one complete strict openui-lang program that uses the host tools exactly as described.)"
			surface.session.ask(message)
			var deadline := Time.get_ticks_msec() + 120000
			while not _finished and Time.get_ticks_msec() < deadline: await process_frame
			surface.queue_free()
			hint = _validate(_answer, request.needs) if _error.is_empty() else _error
			if hint.is_empty():
				valid = true
				break
		if not valid:
			if OS.get_environment("RECORD_DEBUG") != "": FileAccess.open("/tmp/last_recording.oui", FileAccess.WRITE).store_string(_answer)
			print("record: failed %s (%s)" % [request.file, hint])
			quit(1)
			return
		var file := FileAccess.open("res://examples/tavern_3d/recordings/%s.oui" % request.file, FileAccess.WRITE)
		file.store_string(_answer)
		print("record: %s (%d bytes)" % [request.file, _answer.length()])
	quit()


func _validate(text: String, needs: Array) -> String:
	var program := OpenUIProgram.new(_spec, OpenUIFunctions.all())
	var result := program.parse(text)
	if not result.get("errors", []).is_empty() or not result.get("unresolved", []).is_empty():
		return JSON.stringify({"errors": result.get("errors", []), "unresolved": result.get("unresolved", [])}).left(500)
	for need in needs:
		if not text.contains(str(need)): return "missing " + str(need)
	if text.contains("```"): return "markdown fences"
	return ""

extends SceneTree

const REQUESTS: Array[Dictionary] = [
	{"file": "blacksmith.oui", "prompt": "Create a compact offline blacksmith shop with exactly 3 items, prices, current gold, and working Buy buttons that use @ToAssistant. Do not use Image, URLs, Query, or tools. Fit one 1280x800 screen."},
	{"file": "workout.oui", "prompt": "Create a compact offline weekly workout plan with seven short day cards in a 3-column Grid. Add exactly Timer($seconds, \"Workout timer\") and declare $seconds = 1800. The Timer already has its own controls; add no timer buttons. Do not use Query or tools. Fit one 1280x800 screen."},
	{"file": "sales.oui", "prompt": "Create a compact offline sales summary with 3 KPI cards, one chart, and one table. Use positional arguments only, with this exact structure: root = Col([title, kpis, chart, table], 2); kpis = Grid([kpi1, kpi2, kpi3], 3, 240, 12); each KPI is Card([Title(\"$37,000\", \"xl\"), Caption(\"Revenue\")], \"soft\", 2, 8); chart = Chart(\"bar\", salesData, \"month\", [\"sales\"], \"number\", false, 220); table = Table([\"Month\", \"Sales\", \"Orders\"], @Each(salesData, \"row\", [row.month, row.sales, row.orders])); salesData is a plain literal statement with no $. Do not use Query, named prop objects, quoted code, or variables in KPI text."},
]

var _finished := false
var _answer := ""
var _error := ""
var _chunks := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not OpenUILLMClient.is_configured():
		print("record: no LLM configuration")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://examples/live_2d/recordings"))
	var prompt := FileAccess.get_file_as_string("res://addons/openui/library/intelligent_ui.prompt.txt")
	var selected := OS.get_cmdline_user_args()
	for request in REQUESTS:
		if not selected.is_empty() and not selected.has(str(request.file).get_basename()): continue
		var valid := false
		var validation_hint := ""
		for attempt in 5:
			var client := OpenUILLMClient.new()
			root.add_child(client)
			client.chunk.connect(_on_chunk)
			client.done.connect(_on_done)
			client.failed.connect(_on_failed)
			_finished = false
			_answer = ""
			_error = ""
			_chunks = 0
			var user_prompt := str(request.prompt)
			if attempt > 0: user_prompt += " Your previous response failed validation: " + validation_hint + ". Return only a complete, strict openui-lang program using exact signatures."
			client.start([{"role": "system", "content": prompt}, {"role": "user", "content": user_prompt}])
			while not _finished: await process_frame
			client.queue_free()
			validation_hint = _validation_hint(_answer)
			valid = _error.is_empty() and validation_hint.is_empty()
			if valid: break
		if not valid:
			print("record: failed " + str(request.file) + (" (" + _error + ")" if not _error.is_empty() else " (" + validation_hint + ")"))
			quit(1)
			return
		var file := FileAccess.open("res://examples/live_2d/recordings/" + str(request.file), FileAccess.WRITE)
		file.store_string(_answer)
		print("record: %s (%d chunks)" % [request.file, _chunks])
	quit()


func _on_chunk(_text: String) -> void:
	_chunks += 1


func _on_done(text: String) -> void:
	_answer = text
	_finished = true


func _on_failed(message: String) -> void:
	_error = message
	_finished = true


func _validation_hint(text: String) -> String:
	var spec: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://addons/openui/library/intelligent_ui.spec.json"))
	if not spec is Dictionary: return "library spec unavailable"
	var program := OpenUIProgram.new(spec, OpenUIFunctions.all())
	var result := program.parse(text)
	if result.get("errors", []).is_empty() and result.get("unresolved", []).is_empty(): return ""
	return JSON.stringify({"errors": result.get("errors", []), "unresolved": result.get("unresolved", [])})

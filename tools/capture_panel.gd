extends SceneTree

## The README panel GIF (tools/record_panel_gif.sh): the classic 2D path. The Live 2D example
## (examples/live_2d) streams its recorded model answer sales.oui (written by a live model through
## tools/record_stream.gd: KPI Cards in a Grid, a bar Chart, a Table) into ordinary Control nodes,
## statement by statement, with the X-ray stream view open beside the canvas.
## sales.oui is stored untimed, so this capture replays it as token-sized chunks at a fixed rate
## on the game clock (deterministic under Movie Maker); the pacing is the only staged part.
## Timeline (seconds of movie): 0-0.6 welcome screen and prompt, 0.6-~4.2 streaming, end ~7.3;
## the GIF starts at START, as the first chunk lands.

const PROMPT := "A sales summary with KPI cards, a chart and a table"
const RECORDING := "res://examples/live_2d/recordings/sales.oui"
const FIRST_CHUNK_MS := 600
const CHUNK_MS := 17
const END_HOLD := 3.0
const XRAY_WIDTH := 452.0

var scene: Control


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	scene = (load("res://examples/live_2d/main.tscn") as PackedScene).instantiate() as Control
	scene.force_replay = true
	scene.start_prompt = PROMPT
	root.add_child(scene)
	var replay: OpenUIReplayTransport = scene._replay
	replay.game_clock = true
	replay.load_recording({"chunks": _timed_chunks(FileAccess.get_file_as_string(RECORDING))})
	_stage_xray(scene._xray)
	# main.gd submits start_prompt on the next idle frame and clears the field; show what was asked
	await process_frame
	await process_frame
	var input: LineEdit = scene.input
	input.text = PROMPT
	while scene.client.is_active(): await process_frame
	print("PANEL_STATEMENTS ", scene.view.program_text().count("\n") + 1)
	await create_timer(END_HOLD).timeout
	quit()


## Token-sized pieces (a word with its leading space, or a run of punctuation), like a model's stream.
func _timed_chunks(program: String) -> Array:
	var tokens := RegEx.create_from_string("\\s*[A-Za-z0-9_$.,]+|\\s*[^A-Za-z0-9_$.,\\s]+|\\s+")
	var chunks: Array = []
	var t := FIRST_CHUNK_MS
	for found in tokens.search_all(program):
		chunks.append({"t_ms": t, "text": found.get_string()})
		t += CHUNK_MS
	return chunks


## The X-ray opens on the left as a full-height column and the canvas moves right beside it,
## so the raw stream and the native Controls it becomes are both fully visible. The [X] hint
## chip is debug UI and stays hidden. Captured at 1600x900 so the three KPI cards, the chart and
## the table all fit beside the X-ray.
func _stage_xray(xray: OpenUIXRay) -> void:
	xray.debug_chip = false
	xray.set_active(true)
	(xray._chip as Control).visible = false
	var panel: PanelContainer = xray._panel
	panel.anchor_bottom = 1.0
	panel.offset_left = 20.0
	panel.offset_top = 20.0
	panel.offset_right = XRAY_WIDTH
	panel.offset_bottom = -24.0
	var layout := scene.get_node("Layout") as Control
	layout.offset_left = XRAY_WIDTH + 20.0

class_name DemoMode
extends RefCounted
## Replay mode for the launcher's demos. With no live model configured (no key in `.env` on
## desktop, no `window.OPENUI_WEB_PROXY` on the web) a demo never offers a free-text prompt that
## would be answered by some unrelated recording. It lists the prompts it has answers for, worded
## exactly as they were recorded and tagged with where the answer came from, and plays the picked
## one through the real streaming parser and renderer. Live mode keeps the free prompt.
##
## A choice entry is a Dictionary: {"prompt": String, "path": String, "source": "recorded" or
## "hand-authored", "model": String (optional), "date": "YYYY-MM-DD" (optional), "patch": String
## (optional follow-up recording)}.

const NOTE := "Replay mode — recorded answers, no model calls. Add a key (desktop .env) or a proxy (web) for live."
const ADVENTURE_LIVE := "res://examples/adventure/recordings/live/"
const SPEEDS: Array[float] = [1.0, 2.0, 4.0]


## True when answers come from a model: a key (desktop) or a proxy (web) is configured and the
## scene was not forced into replay (`force_replay`, or `-- replay` on the command line).
static func is_live(force_replay := false) -> bool:
	return not force_replay and not OS.get_cmdline_user_args().has("replay") and OpenUILLMClient.is_configured()


## The small source tag under a choice: "recorded · qwen3-next-80b-instruct · 2026-12-11",
## "recorded · 2026-12-09" when the recorder did not log the model, or "hand-authored".
static func tag(entry: Dictionary) -> String:
	if str(entry.get("source", "recorded")) == "hand-authored": return "hand-authored"
	var parts: Array[String] = ["recorded"]
	var model := str(entry.get("model", ""))
	if not model.is_empty(): parts.append(model)
	var date := str(entry.get("date", ""))
	if not date.is_empty(): parts.append(date.left(10))
	return " · ".join(parts)


## The adventure's recorded free prompts (`*_free-*.ouirec`): the newest take of each distinct
## prompt, newest first, with the model and date the recording carries.
static func adventure_scenes() -> Array[Dictionary]:
	var scenes: Array[Dictionary] = []
	if not DirAccess.dir_exists_absolute(ADVENTURE_LIVE): return scenes
	var files: Array[String] = []
	for file in DirAccess.get_files_at(ADVENTURE_LIVE):
		if str(file).ends_with(".ouirec") and str(file).contains("_free-"): files.append(str(file))
	files.sort()
	files.reverse()
	var seen := {}
	for file in files:
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ADVENTURE_LIVE + file))
		if not parsed is Dictionary: continue
		var prompt := str(parsed.get("prompt", "")).strip_edges()
		if prompt.is_empty() or seen.has(prompt): continue
		seen[prompt] = true
		scenes.append({"prompt": prompt, "path": ADVENTURE_LIVE + file, "source": "recorded",
				"model": str(parsed.get("model", "")), "date": str(parsed.get("date", "")).left(10)})
	return scenes


## Applies a replay speed: timed recordings play their chunk timings faster, untimed ones send
## bigger chunks per frame.
static func apply_speed(transport: OpenUIReplayTransport, speed: float, base_chunk: int) -> void:
	if transport == null: return
	transport.timing_scale = 1.0 / maxf(speed, 0.01)
	transport.chunk_size = maxi(1, roundi(base_chunk * speed))


## Clears the way for the next replay: a stream cut off halfway is closed first (so the next
## answer starts a new program instead of appending to it), then the session forgets the old
## answer so the recording streams in as a fresh one, not as an edit.
static func restart(session: OpenUISession, client: OpenUILLMClient, view: Node) -> void:
	if client.is_active():
		client.cancel()
		if bool(view.get("_streaming")): view.call("end_stream")
	session.current_program = ""
	session.history.clear()

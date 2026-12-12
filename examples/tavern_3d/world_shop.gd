class_name TavernWorldShop
extends Node3D

signal answered
signal failed(message: String)

const WORLD_PROMPT := "res://addons/openui/library/world.prompt.txt"

var view := OpenUIWorldView.new()
var client := OpenUILLMClient.new()
var session := OpenUISession.new()
var replay: OpenUIReplayTransport
var recordings: Array[Dictionary] = []
var busy := false


func setup(persona: String, state: TavernGameState, force_replay := false) -> void:
	view.name = "WorldView"
	add_child(view)
	client.name = "Client"
	add_child(client)
	session.name = "Session"
	session.prompt_path = WORLD_PROMPT
	session.persona = TavernTools.QUERY_NOTE + "\n\n" + persona
	add_child(session)
	session.bind(view, client)
	TavernTools.register(session, state)
	state.changed.connect(view.refresh_queries.call_deferred)
	session.status_changed.connect(func(status: String) -> void: busy = status == "streaming")
	session.response_done.connect(func(_program: String) -> void: answered.emit())
	session.failed.connect(func(message: String) -> void: failed.emit(message))
	if force_replay or not OpenUILLMClient.is_configured():
		replay = OpenUIReplayTransport.new()
		replay.chunk_size = 14
		client.configuration = {"api_base": "http://replay", "api_key": "replay", "model": "recorded-world"}
		client.set_transport(replay)
		var session_action := Callable(session, "_on_action")
		if view.is_connected("action", session_action): view.disconnect("action", session_action)
		view.action.connect(func(event: Dictionary) -> void:
			_pick_for_action(event)
			session.call("_on_action", event))


func ask(message: String) -> bool:
	if replay != null: _pick(message)
	return session.ask(message)


func show_program(text: String) -> void:
	view.set_program(text)


func is_replay() -> bool:
	return replay != null


## Replay mode: streams one listed recording (a DemoMode entry) as the answer to its exact
## prompt. A "follow_up" entry edits the finished answer on screen (refused while there is none
## or it is still streaming); any other entry replaces it.
func play_entry(entry: Dictionary) -> bool:
	if replay == null: return false
	if bool(entry.get("follow_up", false)):
		if session.current_program.is_empty() or client.is_active(): return false
	else: DemoMode.restart(session, client, view)
	replay.program = FileAccess.get_file_as_string(str(entry.path))
	return session.ask(str(entry.prompt))


func _pick_for_action(event: Dictionary) -> void:
	if str(event.get("type", "")) == "continue_conversation": _pick(str(event.get("humanFriendlyMessage", "")))


func _pick(message: String) -> void:
	if recordings.is_empty(): return
	var path := TavernSurface.pick_recording(recordings, message, not session.current_program.is_empty())
	replay.program = FileAccess.get_file_as_string(path)

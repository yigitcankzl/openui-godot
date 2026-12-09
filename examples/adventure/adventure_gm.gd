class_name AdventureGM
extends Node

signal beat_rendered(number: int)
signal failed(message: String)

const WORLD_PROMPT := "res://addons/openui/library/world.prompt.txt"
const RECORDINGS := "res://examples/adventure/recordings/"

var view: OpenUIWorldView
var state: AdventureState
var client := OpenUILLMClient.new()
var session := OpenUISession.new()
var replay: OpenUIReplayTransport
var beat := 0
var _request_count := 0
var _flying := false


func setup(world_view: OpenUIWorldView, adventure_state: AdventureState, force_replay := false) -> void:
	view = world_view
	state = adventure_state
	client.name = "AdventureLLMClient"
	session.name = "AdventureSession"
	session.prompt_path = WORLD_PROMPT
	session.persona = """You are the quiet game master at a candlelit tavern table.
Return one concise OpenUI Lang world scene, never a panel or chat transcript. Use only
the physical world parts documented by the world library. Keep Say to at most two
sentences. The host owns all outcomes: use the declared tools for rules, and let dice
activated events provide rolls. Never calculate damage in prose."""
	add_child(client)
	add_child(session)
	session.bind(view, client)
	_register_tools()
	state.changed.connect(view.refresh_queries.call_deferred)
	session.response_done.connect(_on_response_done)
	session.failed.connect(func(message: String) -> void: failed.emit(message))
	# The default session handler has no knowledge of world-event payloads. Keep the
	# same follow-up path, but route through the adventure state first.
	var session_action := Callable(session, "_on_action")
	if view.action.is_connected(session_action): view.action.disconnect(session_action)
	view.action.connect(_on_world_action)
	if force_replay or not OpenUILLMClient.is_configured():
		replay = OpenUIReplayTransport.new()
		replay.chunk_size = 18
		client.configuration = {"api_base": "http://replay", "api_key": "replay", "model": "recorded-adventure"}
		client.set_transport(replay)


func begin() -> bool:
	beat = 1
	return _ask_beat("The table is ready. Unroll the map and offer three destinations.")


func is_replay() -> bool:
	return replay != null


func _register_tools() -> void:
	session.register_tool("state", func(_args: Dictionary) -> Variant: return state.snapshot())
	session.register_tool("travel", func(args: Dictionary) -> Variant: return state.travel(str(args.get("node", ""))))
	session.register_tool("attack", func(args: Dictionary) -> Variant: return state.attack(str(args.get("target", "")), int(args.get("roll", 0))))
	session.register_tool("flee", func(args: Dictionary) -> Variant: return state.flee(int(args.get("roll", 0))))
	session.register_tool("take_loot", func(args: Dictionary) -> Variant: return state.take_loot(str(args.get("id", ""))))
	session.register_tool("accept_quest", func(args: Dictionary) -> Variant: return state.accept_quest(str(args.get("id", ""))))


func _on_response_done(_program: String) -> void:
	beat_rendered.emit(beat)


func _on_world_action(event: Dictionary) -> void:
	if str(event.get("type", "")) != "continue_conversation": return
	var world_event: Dictionary = event.get("world_event", {})
	var action: Variant = world_event.get("action")
	if not action is Dictionary: return
	var kind := str(action.get("kind", ""))
	var message := str(event.get("humanFriendlyMessage", kind))
	var advanced := false
	match kind:
		"travel":
			if beat == 1:
				state.travel(str(world_event.get("node", action.get("node", ""))))
				beat = 2
				advanced = true
				message = "I choose the Old Keep."
		"attack":
			var roll := int(world_event.get("roll", 0))
			if roll <= 0: return
			if beat == 2:
				state.attack(str(action.get("target", "skeleton_a")), roll)
				beat = 3
				advanced = true
				message = "The die lands; I strike the first skeleton."
			elif beat == 3:
				state.attack(str(action.get("target", "skeleton_a")), roll)
				beat = 4
				advanced = true
				message = "I roll again and finish the wounded skeleton."
		"take_loot":
			if beat == 4:
				if _flying: return
				await _fly_loot()
				state.take_loot(str(action.get("id", "keep_relic")))
				beat = 5
				advanced = true
				message = "I take the relic and the coins."
		"accept_quest":
			if beat == 5: state.accept_quest(str(action.get("id", "skeleton_watch")))
		"flee":
			state.flee(int(world_event.get("roll", 0)))
	if advanced:
		_ask_beat(message)


func _ask_beat(message: String) -> bool:
	if replay != null:
		var path := RECORDINGS + "beat-%d.oui" % beat
		if not FileAccess.file_exists(path):
			failed.emit("missing adventure recording: " + path)
			return false
		replay.program = FileAccess.get_file_as_string(path)
	_request_count += 1
	return session.ask(message, {"beat": beat, "state": state.snapshot()})


## The relic and the purse fly into the corner HUD before the next beat is asked for.
func _fly_loot() -> void:
	_flying = true
	var hand := view._anchors.get("hand") as Node3D
	var relic := view.statement_node("relic")
	var coins := view.statement_node("coins")
	if hand == null or not is_inside_tree():
		_flying = false
		return
	if relic != null and relic.has_method("lift_to_hand"): relic.call("lift_to_hand", hand)
	if coins != null:
		var start := coins.global_position
		var tween := coins.create_tween().set_parallel(true)
		tween.tween_method(func(t: float) -> void:
			coins.global_position = start.lerp(hand.global_position, t * t) + Vector3(0, sin(t * PI) * 0.45, 0)
		, 0.0, 1.0, 0.7)
		tween.tween_property(coins, "scale", coins.scale * 0.25, 0.7)
	await get_tree().create_timer(0.75).timeout
	_flying = false

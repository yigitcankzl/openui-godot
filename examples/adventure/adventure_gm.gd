class_name AdventureGM
extends Node

signal beat_rendered(number: int)
signal failed(message: String)
signal model_turn_started(number: int, message: String)
signal model_turn_finished(number: int, program: String)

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
var _prefer_flee := false
var _prefer_riddle := false


func setup(world_view: OpenUIWorldView, adventure_state: AdventureState, force_replay := false) -> void:
	view = world_view
	state = adventure_state
	client.name = "AdventureLLMClient"
	session.name = "AdventureSession"
	session.action_handling_enabled = false
	session.prompt_path = WORLD_PROMPT
	session.persona = """You are the quiet game master at a candlelit tavern table.
	Return exactly one concise physical world scene per answer. Start the root array with
	CameraFocus, then add only the objects for this moment and one Say of at most two
	sentences. Use only the documented world parts, registered asset keys, and named anchors;
	anchors lay out cards, enemies, items, and loot automatically, so never write paths or
	coordinates. The host owns every outcome: declare
the relevant Query and Mutation, put @Run(Mutation) and a final @ToAssistant in the
activated Action, and let Dice events provide roll values. Never calculate damage,
gold, travel, fleeing, loot, or quest completion in prose. Preserve no old scene when
the player has moved on; render the next moment only."""
	add_child(client)
	add_child(session)
	session.bind(view, client)
	_register_tools()
	state.changed.connect(view.refresh_queries.call_deferred)
	session.response_done.connect(_on_response_done)
	session.failed.connect(func(message: String) -> void: failed.emit(message))
	# The default session handler has no knowledge of world-event payloads. Keep the
	# same follow-up path, but route through the adventure state first.
	# OpenUISession.bind() installs its generic action handler. Remove every
	# connection owned by this session, not just the common Callable spelling:
	# otherwise one click starts both a generic follow-up and the adventure turn,
	# and the two streams cancel each other on live HTTP transports.
	for connection in view.get_signal_connection_list("action"):
		var callback: Callable = connection.get("callable", Callable())
		if callback.is_valid() and callback.get_object() == session: view.action.disconnect(callback)
	if not view.action.is_connected(_on_world_action): view.action.connect(_on_world_action)
	if force_replay or not OpenUILLMClient.is_configured():
		replay = OpenUIReplayTransport.new()
		replay.chunk_size = 18
		client.configuration = {"api_base": "http://replay", "api_key": "replay", "model": "recorded-adventure"}
		client.set_transport(replay)


func begin(message := "The table is ready. Unroll the map and offer three destinations.") -> bool:
	beat = 1
	_prefer_flee = message.to_lower().contains("flee") or message.to_lower().contains("failed roll")
	_prefer_riddle = message.to_lower().contains("riddle")
	return _ask_beat(message)


func is_replay() -> bool:
	return replay != null


func _register_tools() -> void:
	session.register_tool("state", func(_args: Dictionary) -> Variant: return state.snapshot())
	session.register_tool("travel", func(args: Dictionary) -> Variant: return state.travel(str(args.get("node", ""))))
	session.register_tool("attack", func(args: Dictionary) -> Variant: return state.attack(str(args.get("target", "")), int(args.get("roll", 0))))
	session.register_tool("flee", func(args: Dictionary) -> Variant: return state.flee(int(args.get("roll", 0))))
	session.register_tool("take_loot", func(args: Dictionary) -> Variant: return state.take_loot(str(args.get("id", ""))))
	session.register_tool("accept_quest", func(args: Dictionary) -> Variant: return state.accept_quest(str(args.get("id", ""))))
	session.register_tool("buy_item", func(args: Dictionary) -> Variant: return state.buy_item(str(args.get("item_id", ""))))


func _on_response_done(_program: String) -> void:
	beat_rendered.emit(beat)
	model_turn_finished.emit(_request_count, _program)


func _on_world_action(event: Dictionary) -> void:
	if str(event.get("type", "")) != "continue_conversation": return
	if replay == null:
		_on_live_world_action(event)
		return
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


func _on_live_world_action(event: Dictionary) -> void:
	var world_event: Dictionary = event.get("world_event", {})
	var tool_name := str(world_event.get("tool", ""))
	var tool_args: Dictionary = world_event.get("tool_args", {}) if world_event.get("tool_args", {}) is Dictionary else {}
	var action: Variant = world_event.get("action")
	var kind := tool_name
	if kind.is_empty() and action is Dictionary: kind = str(action.get("kind", ""))
	if kind.is_empty(): return
	var via_tool := bool(world_event.get("via_tool", false))
	var message := str(event.get("humanFriendlyMessage", kind))
	match kind:
		"travel":
			var node := str(tool_args.get("node", action.get("node", "")) if action is Dictionary else tool_args.get("node", ""))
			var clicked_label := str(world_event.get("label", "")).to_lower()
			# A card's printed label is the player's intent even if the model reused
			# one Action definition for several cards.
			if clicked_label.contains("river"): node = "river"
			elif clicked_label.contains("mire") or clicked_label.contains("cave"): node = "mire_cave"
			elif clicked_label.contains("keep"): node = "old_keep"
			if not via_tool: state.travel(node)
			elif via_tool: state.travel(node)
			beat += 1
			var travel_message := "I choose %s. Show me what waits there." % node.replace("_", " ").capitalize()
			if state.location == "river_road": travel_message = "I am on River Road. Render exactly one merchant scene now with Item, PriceTag, Say, and a buy_item Mutation on the Item. No map."
			elif state.location == "mire_cave": travel_message = "I enter Mire Cave. Render exactly one %s scene now with %s and its declared Mutation. No map." % ["riddle" if _prefer_riddle else "trap", "ChoiceCard" if _prefer_riddle else "Dice"]
			elif state.location == "old_keep": travel_message = "I enter the Old Keep. Render exactly one ambush scene now with two Enemies, one Dice, and an attack Mutation. No map."
			_queue_live_beat(travel_message)
		"attack":
			var roll := int(world_event.get("roll", state.last_roll))
			var target := str(tool_args.get("target", action.get("target", "skeleton_a")) if action is Dictionary else tool_args.get("target", "skeleton_a"))
			if not via_tool: state.attack(target, roll)
			beat += 1
			var enemy: Dictionary = state.enemies.get(target, {})
			var next_message := "The die shows %d. Resolve the strike and show the next physical moment." % roll
			if _prefer_flee:
				next_message = "The strike buys one breath. Show exactly one Dice scene with a flee Mutation; the physical roll may fail."
			elif not enemy.is_empty() and int(enemy.get("hp", 1)) <= 0:
				next_message = "The target falls. Show one tangible loot scene now: an Item and CoinPile with a take_loot Mutation."
			_queue_live_beat(next_message)
		"flee":
			var flee_roll := int(world_event.get("roll", state.last_roll))
			if not via_tool: state.flee(flee_roll)
			beat += 1
			_queue_live_beat("I try to flee; the die shows %d. Now show exactly one quest Note on the board." % flee_roll)
		"take_loot":
			if not via_tool: state.take_loot(str(tool_args.get("id", action.get("id", "keep_relic")) if action is Dictionary else tool_args.get("id", "keep_relic")))
			beat += 1
			await _fly_loot()
			_queue_live_beat("I take the loot. Show a single quest Note on the board now with an accept_quest Mutation.")
		"accept_quest":
			if not via_tool: state.accept_quest(str(tool_args.get("id", action.get("id", "skeleton_watch")) if action is Dictionary else tool_args.get("id", "skeleton_watch")))
			beat += 1
			# The note is an end point for the bounded evaluator, but live play can continue.
			_queue_live_beat("I answer the riddle. Show exactly one quest Note on the board now." if _prefer_riddle else "I accept the note. Offer the next lead when you are ready.")
		"buy_item":
			if not via_tool: state.buy_item(str(tool_args.get("item_id", action.get("item_id", "iron_sword")) if action is Dictionary else tool_args.get("item_id", "iron_sword")))
			beat += 1
			_queue_live_beat("The purchase is resolved. Show one quest Note on the board now.")


func _queue_live_beat(message: String) -> void:
	# World actions can complete synchronously (a local Mutation) while the input
	# event is still being dispatched. Starting the next HTTP stream on the next
	# frame avoids reusing the transport before its previous DONE event unwinds.
	call_deferred("_deferred_live_beat", message)


func _deferred_live_beat(message: String) -> void:
	await get_tree().process_frame
	_ask_beat(message)


func _ask_beat(message: String) -> bool:
	if replay != null:
		var path := RECORDINGS + "beat-%d.oui" % beat
		if not FileAccess.file_exists(path):
			failed.emit("missing adventure recording: " + path)
			return false
		replay.program = FileAccess.get_file_as_string(path)
	else:
		# Each live turn is a complete physical scene. OpenUISession normally enters
		# patch mode after its first answer, which would make the model echo the old
		# scene instead of replacing it with the next moment.
		session.current_program = ""
		# State is sent as structured context below; stale assistant programs make
		# compatible gateways over-prefer repeating the previous physical scene.
		session.history.clear()
		if _request_count > 0:
			# Recreate the transport between live turns. Some OpenAI-compatible
			# gateways close a streaming HTTP connection one frame after DONE.
			client.cancel()
			client.set_transport(null)
	_request_count += 1
	model_turn_started.emit(_request_count, message)
	var accepted := session.ask(message, {"beat": beat, "state": state.snapshot()})
	if not accepted: failed.emit("live turn rejected by OpenUISession")
	return accepted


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

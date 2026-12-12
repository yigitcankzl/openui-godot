class_name AdventureGM
extends Node

signal beat_rendered(number: int)
signal failed(message: String)
signal model_turn_started(number: int, message: String)
signal model_turn_finished(number: int, program: String)
signal recording_loaded(metadata: Dictionary)

const WORLD_PROMPT := "res://addons/openui/library/world.prompt.txt"
const RECORDINGS := "res://examples/adventure/recordings/"
const LIVE_RECORDINGS := RECORDINGS + "live/"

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
var current_recording_metadata: Dictionary = {}
var _record_live := true
var _record_started_ms := 0
var _record_prompt := ""
var _record_label := ""
var _record_chunks: Array[Dictionary] = []
## Hand-authored programs (play_program) stream through this transport, never a model.
var _preview_transport: OpenUIReplayTransport


func setup(world_view: OpenUIWorldView, adventure_state: AdventureState, force_replay := false, record_live_session := true) -> void:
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
	client.chunk.connect(_on_record_chunk)
	_record_live = record_live_session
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


func free_prompt(message: String) -> bool:
	var clean := message.strip_edges()
	if clean.is_empty(): return false
	if replay != null:
		var path := _closest_recording(clean)
		if path.is_empty():
			failed.emit("No close recorded scene found — a live model is needed for that request.")
			return false
		if not _load_replay(path): return false
	else:
		_record_label = "free-" + _slug(clean)
	return _start_turn(clean)


## Streams a hand-authored program (a bundled .oui file) through the same session, stream
## parser and world view as a model answer, with no model call, live key or not. It is never
## saved as a live recording, and the host labels it PREVIEW (recording_loaded).
func play_program(path: String, message: String) -> bool:
	if not FileAccess.file_exists(path):
		failed.emit("missing preview program: " + path)
		return false
	var transport := replay
	if transport == null:
		if _preview_transport == null:
			_preview_transport = OpenUIReplayTransport.new()
			_preview_transport.chunk_size = 18
		transport = _preview_transport
	transport.timed_chunks.clear()
	transport.program = FileAccess.get_file_as_string(path)
	current_recording_metadata = {"model": "hand-authored", "date": "bundled", "prompt": "", "path": path}
	recording_loaded.emit(current_recording_metadata)
	return _start_turn(message, transport if replay == null else null)


func is_replay() -> bool:
	return replay != null


## Replay mode: streams one recorded live answer (a .ouirec) as the answer to the exact prompt
## it was recorded with.
func play_recording(path: String) -> bool:
	if replay == null or not _load_replay(path): return false
	return _start_turn(str(current_recording_metadata.get("prompt", "")))


func _register_tools() -> void:
	session.register_tool("state", func(_args: Dictionary) -> Variant: return state.snapshot())
	session.register_tool("travel", func(args: Dictionary) -> Variant: return state.travel(str(args.get("node", ""))))
	session.register_tool("attack", func(args: Dictionary) -> Variant: return state.attack(str(args.get("target", "")), int(args.get("roll", 0))))
	session.register_tool("flee", func(args: Dictionary) -> Variant: return state.flee(int(args.get("roll", 0))))
	session.register_tool("take_loot", func(args: Dictionary) -> Variant: return state.take_loot(str(args.get("id", ""))))
	session.register_tool("accept_quest", func(args: Dictionary) -> Variant: return state.accept_quest(str(args.get("id", ""))))
	session.register_tool("buy_item", func(args: Dictionary) -> Variant: return state.buy_item(str(args.get("item_id", ""))))


func _on_response_done(_program: String) -> void:
	_save_recording()
	beat_rendered.emit(beat)
	model_turn_finished.emit(_request_count, _program)


func _on_world_action(event: Dictionary) -> void:
	if str(event.get("type", "")) != "continue_conversation": return
	var world_event: Dictionary = event.get("world_event", {})
	if replay == null or world_event.has("tool") or bool(world_event.get("via_tool", false)):
		_on_live_world_action(event)
		return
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
	# The clicked map node is authoritative even when a model reuses one travel action.
	if world_event.has("node") and (kind.is_empty() or kind == "mutation"): kind = "travel"
	if kind.is_empty(): return
	var via_tool := bool(world_event.get("via_tool", false))
	var message := str(event.get("humanFriendlyMessage", kind))
	match kind:
		"travel":
			var node := str(tool_args.get("node", action.get("node", "")) if action is Dictionary else tool_args.get("node", ""))
			if world_event.has("node"): node = str(world_event.node)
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
			elif not enemy.is_empty():
				next_message = "The target still stands. Show one Dice attack scene for the second strike, using the attack Mutation."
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
		var path := _newest_beat_recording(beat)
		if path.is_empty(): path = RECORDINGS + "beat-%d.oui" % beat
		if not FileAccess.file_exists(path):
			failed.emit("missing adventure recording: " + path)
			return false
		if not _load_replay(path): return false
	else: _record_label = "beat-%d" % beat
	return _start_turn(message)


func _start_turn(message: String, preview: OpenUIReplayTransport = null) -> bool:
	# Every adventure turn replaces the physical scene and must stream through push(),
	# including timed replays; patch mode buffers chunks until the end.
	session.current_program = ""
	session.history.clear()
	if replay == null:
		if _request_count > 0 or preview != null:
			client.cancel()
			client.set_transport(preview)
	_request_count += 1
	model_turn_started.emit(_request_count, message)
	_record_prompt = message
	_record_chunks.clear()
	_record_started_ms = Time.get_ticks_msec() if replay == null and _record_live and preview == null else 0
	var accepted := session.ask(message, {"beat": beat, "state": state.snapshot()})
	if not accepted:
		_record_started_ms = 0
		failed.emit("turn rejected by OpenUISession")
	return accepted


func _on_record_chunk(text: String) -> void:
	if _record_started_ms <= 0: return
	_record_chunks.append({"t_ms": Time.get_ticks_msec() - _record_started_ms, "text": text})


func _save_recording() -> void:
	if _record_started_ms <= 0 or _record_chunks.is_empty(): return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(LIVE_RECORDINGS))
	var date := Time.get_datetime_string_from_system(true)
	var stamp := date.replace("-", "").replace(":", "")
	var path := LIVE_RECORDINGS + "%s_%s.ouirec" % [stamp, _record_label]
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"model": session.model_name(), "date": date, "prompt": _record_prompt, "chunks": _record_chunks}, "  "))
	_record_started_ms = 0
	_record_chunks.clear()


func _load_replay(path: String) -> bool:
	if path.ends_with(".ouirec"):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not parsed is Dictionary or not parsed.get("chunks", []) is Array:
			failed.emit("invalid timed recording: " + path)
			return false
		for chunk in parsed.chunks:
			if not chunk is Dictionary or not chunk.has("t_ms") or not chunk.get("text") is String:
				failed.emit("invalid timed recording chunk: " + path)
				return false
		current_recording_metadata = {"model": str(parsed.get("model", "unknown model")), "date": str(parsed.get("date", "unknown date")), "prompt": str(parsed.get("prompt", "")), "path": path}
		replay.load_recording(parsed)
	else:
		current_recording_metadata = {"model": "recorded-adventure", "date": "bundled", "prompt": "", "path": path}
		replay.timed_chunks.clear()
		replay.program = FileAccess.get_file_as_string(path)
	recording_loaded.emit(current_recording_metadata)
	return true


func _newest_beat_recording(number: int) -> String:
	var suffix := "_beat-%d.ouirec" % number
	var matches: Array[String] = []
	for file in _recording_files():
		if file.ends_with(suffix): matches.append(file)
	matches.sort()
	return LIVE_RECORDINGS + matches[-1] if not matches.is_empty() else ""


func _closest_recording(message: String) -> String:
	var wanted := _words(message)
	var best := ""
	var best_score := 0
	# files are timestamped: sorted, a tie goes to the newest recording
	var files := _recording_files()
	files.sort()
	for file in files:
		var path := LIVE_RECORDINGS + file
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not parsed is Dictionary: continue
		var have := _words(str(parsed.get("prompt", "")))
		var score := 0
		for word in wanted:
			if have.has(word): score += 1
		if score > 0 and score >= best_score:
			best_score = score
			best = path
	return best


func _recording_files() -> Array[String]:
	# res:// paths, not globalized ones: exported builds (web) list the recordings inside the pck.
	if not DirAccess.dir_exists_absolute(LIVE_RECORDINGS): return []
	var files: Array[String] = []
	for file in DirAccess.get_files_at(LIVE_RECORDINGS):
		if str(file).ends_with(".ouirec"): files.append(str(file))
	return files


func _words(text: String) -> Array[String]:
	var words: Array[String] = []
	for raw in text.to_lower().split(" "):
		var word := str(raw).strip_edges().replace(",", "").replace(".", "").replace(";", "").replace(":", "")
		if word.length() >= 4 and not words.has(word): words.append(word)
	return words


func _slug(text: String) -> String:
	var words := _words(text)
	return "request" if words.is_empty() else "-".join(words.slice(0, mini(4, words.size())))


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

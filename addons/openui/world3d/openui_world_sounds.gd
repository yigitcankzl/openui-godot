class_name OpenUIWorldSounds
extends Node

## Plays the active world theme's `sounds` for what the renderer does: a subtle, rate-limited
## tick per streamed chunk, a mark when a statement completes, the part's arrival (a paper fold,
## a hologram humming in, a miniature set down), the die roll, the theme switch and UI clicks.
## Keys a theme may set: tick, complete, spawn, roll, switch, click (AudioStream values), and
## spawn_delay (seconds, so the sound lands with the part's own animation). Missing keys are
## silent. Uses plain AudioStreamPlayers on the Master bus, so `--audio-driver Dummy` (tests,
## headless shots) plays nothing.

const VOLUME := {"tick": -26.0, "complete": -17.0, "spawn": -11.0, "roll": -9.0, "switch": -10.0, "click": -14.0}
const PITCH_JITTER := {"tick": 0.12, "complete": 0.06, "spawn": 0.05, "roll": 0.04}

var view: Node
## Minimum seconds between two token ticks.
var tick_interval := 0.075
## How often each key was played (or would have been, with no stream), for tests and tools.
var played: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _clock := 0.0
var _last_tick := -10.0


func _init() -> void:
	name = "OpenUIWorldSounds"


func _ready() -> void:
	for i in 6:
		var player := AudioStreamPlayer.new()
		player.name = "Voice%d" % i
		add_child(player)
		_players.append(player)


func attach(world_view: Node) -> OpenUIWorldSounds:
	view = world_view
	view.chunk_pushed.connect(_on_chunk)
	view.statement_completed.connect(_on_statement_completed)
	if view.has_signal("theme_changed"): view.theme_changed.connect(func(_theme: Variant) -> void: play("switch"))
	return self


func _process(delta: float) -> void:
	_clock += delta


func current_theme() -> OpenUIWorldTheme:
	if view == null or not is_instance_valid(view) or not view.has_method("current_theme"): return null
	return view.call("current_theme") as OpenUIWorldTheme


## Plays one of the active theme's sounds; false when the theme has none for that key.
func play(key: String, delay := 0.0) -> bool:
	var theme := current_theme()
	var stream := theme.sound(key) if theme != null else null
	if stream == null: return false
	played[key] = int(played.get(key, 0)) + 1
	if delay > 0.0 and is_inside_tree():
		get_tree().create_timer(delay).timeout.connect(_start.bind(key, stream))
	else:
		_start(key, stream)
	return true


func _start(key: String, stream: AudioStream) -> void:
	if _players.is_empty(): return
	var player := _players[_next]
	_next = (_next + 1) % _players.size()
	player.stream = stream
	player.volume_db = float(VOLUME.get(key, -12.0))
	var jitter := float(PITCH_JITTER.get(key, 0.0))
	player.pitch_scale = 1.0 + randf_range(-jitter, jitter)
	player.play()


func _on_chunk(text: String) -> void:
	if text.strip_edges().is_empty() or _clock - _last_tick < tick_interval: return
	_last_tick = _clock
	play("tick")


func _on_statement_completed(id: String) -> void:
	var part: Node3D = view.call("statement_node", id) as Node3D if view.has_method("statement_node") else null
	var type_name := str(part.get_meta("openui_type", "")) if part != null else ""
	if part == null or OpenUIStreamView.FRAME_TYPES.has(type_name):
		play("complete")
		return
	var theme := current_theme()
	play("spawn", float(theme.sounds.get("spawn_delay", 0.0)) if theme != null else 0.0)
	if part.has_signal("sfx") and not part.is_connected("sfx", _on_part_sfx):
		part.connect("sfx", _on_part_sfx)


func _on_part_sfx(event_name: String) -> void:
	if event_name == "dice_throw": play("roll")

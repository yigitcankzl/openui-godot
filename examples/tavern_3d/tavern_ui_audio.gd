class_name TavernUIAudio
extends Node3D

const STREAMS := {
	"paper": "res://assets/audio/note_pin.ogg",
	"stamp": "res://assets/audio/stamp_thud.ogg",
	"coin": "res://assets/audio/coin_clink.ogg",
	"coin_flip": "res://assets/audio/coin_clink.ogg",
	"quill": "res://assets/audio/quill_scratch.ogg",
}

var muted := false
var _ambience := AudioStreamPlayer.new()
var _players: Dictionary = {}
var _last_played: Dictionary = {}


func _ready() -> void:
	add_to_group("tavern_ui_audio")
	var stream := load("res://assets/audio/tavern_ambience.ogg") as AudioStreamOggVorbis
	if stream != null:
		stream.loop = true
		_ambience.stream = stream
		_ambience.volume_db = -32.0
		add_child(_ambience)
		_ambience.play()
	for kind in STREAMS:
		var player := AudioStreamPlayer3D.new()
		player.stream = load(STREAMS[kind])
		player.volume_db = -16.0 if kind == "quill" else -10.0
		player.max_distance = 9.0
		player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(player)
		_players[kind] = player


func play_sfx(kind: String, world_position: Vector3) -> void:
	if muted or not _players.has(kind): return
	var now := Time.get_ticks_msec()
	var throttle := 170 if kind == "quill" else 55
	if now - int(_last_played.get(kind, -1000)) < throttle: return
	_last_played[kind] = now
	var player := _players[kind] as AudioStreamPlayer3D
	player.global_position = world_position
	player.play()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_M:
		muted = not muted
		_ambience.stream_paused = muted
		if muted:
			for player in _players.values(): (player as AudioStreamPlayer3D).stop()

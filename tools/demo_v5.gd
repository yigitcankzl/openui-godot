extends "res://tools/demo_v4.gd"

## Demo video v5 additions (tools/record_demo_v5.sh). Everything else comes from demo_v4.gd.
##
##   part=xclip5  the 12 s X clip: the take's recording replayed in paper from about 5 s before the
##                stream ends (the empty table, then the first fold-up), Y -> sci-fi, Y -> dungeon,
##                end card. Replay only: the chip says REPLAY. The clip opens at the mark
##                "clip_start" (stream_done - STREAM_SHOWN).

const STREAM_SHOWN := 5.0
const CLIP_SCIFI := 5.2
const CLIP_DUNGEON := 7.7
const CLIP_END_CARD := 10.0


func _run() -> void:
	if part != "xclip5":
		await super._run()
		return
	first_frame = Engine.get_frames_drawn()
	await _xclip5()
	quit(0)


func _xclip5() -> void:
	scene = await _new_scene(true)
	scene.gm.replay.game_clock = true
	_build_overlay()
	var recording := _newest_recording_for(prompt)
	if recording.is_empty() or not scene.gm._load_replay(recording):
		push_error("no recording for the X clip")
		quit(1)
		return
	_mark("start")
	await _wait(0.2)
	scene.gm._start_turn(str(scene.gm.current_recording_metadata.get("prompt", prompt)))
	_caption("A recorded live answer streams in")
	while scene.gm.client.is_active(): await process_frame
	_mark("stream_done")
	_pin_stream(true)
	var zero := _clock() - STREAM_SHOWN
	print("V4_MARK clip_start %.3f" % zero)
	# the key cue leads the key press by 0.45 s; the press lands on CLIP_SCIFI / CLIP_DUNGEON
	await _wait(maxf(0.0, zero + CLIP_SCIFI - 0.45 - _clock()))
	_mark("y_scifi")
	await _switch("scifi")
	await _wait(maxf(0.0, zero + CLIP_DUNGEON - 0.45 - _clock()))
	_mark("y_dungeon")
	await _switch("dungeon")
	await _wait(maxf(0.0, zero + CLIP_END_CARD - _clock()))
	_hide_caption()
	_hide_scene_chrome()
	_mark("end_card")
	await _end_card(2.4)


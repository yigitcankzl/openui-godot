#!/usr/bin/env bash
# Records the demo video v6: video/demo-v6.mp4 (about 60 s, 1280x720, H.264 + AAC) and
# video/x-clip-v6.mp4 (12 s). v6 has a new live opening on the current scenes (stage dressing,
# Prop scenery, adventure framing); everything after the take is shot like v5.
#
#   SOURCE=live STEPS=take tools/record_demo_v6.sh   the take: one real model call (OPENUI_LLM_* in
#                                    .env). Its footage is kept as video/take-v6-live.avi (+ .log)
#                                    and its stream as examples/adventure/recordings/live/*.ouirec
#   tools/record_demo_v6.sh          every other step and the assembly; no network, no key
#
# Steps:
#   take      tools/demo_v6.gd part=main. SOURCE=live asks the model once; SOURCE=replay (default)
#             replays the newest recording of the request into $WORK/take-replay.avi (rehearsal; the
#             chip says REPLAY) and never touches the live footage
#   bake      replays the take's recording (same request, seeded rolls, inspector clicks) so the
#             inspector's Bake button writes res://baked/part_inspector_dungeon.tscn again; only the
#             .tscn is used
#   end       the paper end card (demo_v4.gd part=end)
#   xclip     the X clip take (demo_v6.gd part=xclip5: the take's recording replayed, chip REPLAY)
#   panel     the Live 2D panel path: sales.oui streaming into Controls (tools/capture_panel.gd)
#   captions  caption strips as transparent PNGs (demo_v4.gd part=caption)
#   editor    the baked scene in a real Godot editor on its own Xvfb display: scene tree, framing,
#             then Run Current Scene; recorded with ffmpeg x11grab
#   music     the generated music bed (tools/make_music_bed.py)
#   assemble  cuts the take on its V4_MARK lines and joins the new shots; then the X clip
#
# Heavy steps run under systemd-run CPU/memory limits when available, always under nice. Nothing
# is played on the speakers: Godot runs with --audio-driver Dummy (the editor passes it on).
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
source tools/env.sh
SOURCE="${SOURCE:-replay}"
WORK="${WORK:-/tmp/openui_demo_v6}"
STEPS="${STEPS:-bake end xclip panel captions editor music assemble}"
TAKE="${TAKE:-video/take-v6-live.avi}"
BAKED="res://baked/part_inspector_dungeon.tscn"
# the editor's scene tree at 1280x720: y of the first row (BakedWorld) and the row pitch
SCENE_ROW0_Y="${SCENE_ROW0_Y:-104}"
SCENE_ROW_H="${SCENE_ROW_H:-17}"
mkdir -p "$WORK" video
LIMIT=(systemd-run --user --scope --quiet -p CPUQuota=400% -p MemoryMax=5G nice -n 10)
"${LIMIT[@]}" true 2>/dev/null || LIMIT=(nice -n 10)
step() { [[ " $STEPS " == *" $1 "* ]]; }

# Movie Maker takes its frame size from project settings; keep the override temporary.
cp project.godot "$WORK/project.godot.bak"
cleanup() {
	rm -f override.cfg
	cp "$WORK/project.godot.bak" project.godot
}
trap cleanup EXIT
movie() { # WxH out.avi script args...
	local size="$1" out="$2" script="$3"; shift 3
	printf '%s\n' '[display]' "window/size/viewport_width=${size%x*}" "window/size/viewport_height=${size#*x}" > override.cfg
	xvfb-run -a -s "-screen 0 ${size}x24" "${LIMIT[@]}" "$GODOT" --path . --audio-driver Dummy \
		--rendering-method forward_plus --fixed-fps 30 --resolution "$size" \
		--write-movie "$out" -s "$script" -- "$@" > "${out%.avi}.log" 2>&1 || true
	rm -f override.cfg
	grep -E '^V4_|^PANEL_' "${out%.avi}.log" || true
}
mark() { awk -v n="$2" '$1 == "V4_MARK" && $2 == n {print $3}' "$1"; }
caption_png() { # text out x y
	printf '%s\n' '[display]' 'window/size/viewport_width=1280' 'window/size/viewport_height=720' 'window/per_pixel_transparency/allowed=true' > override.cfg
	xvfb-run -a -s "-screen 0 1280x720x24" nice -n 10 "$GODOT" --path . --audio-driver Dummy --rendering-method forward_plus \
		--resolution 1280x720 -s tools/demo_v4.gd -- part=caption "text=$1" "out=$2" "x=$3" "y=$4" > /dev/null 2>&1
	rm -f override.cfg
}

if step take; then
	echo "== take ($SOURCE)"
	rm -f baked/part_inspector_dungeon.tscn
	if [[ "$SOURCE" == live ]]; then
		[[ ! -e video/take-v6-live.avi ]] || { echo "video/take-v6-live.avi exists; move it away to shoot a new live take" >&2; exit 1; }
		movie 1280x720 video/take-v6-live.avi tools/demo_v6.gd part=main source=live
		grep -q '^V4_LIVE_RECORDING' video/take-v6-live.log || echo "the live take saved no recording" >&2
	else
		movie 1280x720 "$WORK/take-replay.avi" tools/demo_v6.gd part=main source=replay
	fi
fi
if step bake; then
	echo "== bake (replay of the take's recording)"
	rm -f baked/part_inspector_dungeon.tscn
	movie 1280x720 "$WORK/bake.avi" tools/demo_v6.gd part=main source=replay
	grep -q 'V4_BAKE_STATUS Baked' "$WORK/bake.log" || { echo "the replayed take did not bake" >&2; exit 1; }
	rm -f "$WORK/bake.avi"
fi
if step end; then
	echo "== end card"
	movie 1280x720 "$WORK/end.avi" tools/demo_v4.gd part=end
fi
if step xclip; then
	echo "== X clip take"
	movie 1280x720 "$WORK/xclip.avi" tools/demo_v6.gd part=xclip5
fi
if step panel; then
	echo "== panel path"
	# captured at 1600x900 (the size the panel layout is designed for), scaled to 720p on assembly
	movie 1600x900 "$WORK/panel.avi" tools/capture_panel.gd
	grep -q '^PANEL_STATEMENTS' "$WORK/panel.log" || { echo "the panel capture did not finish" >&2; exit 1; }
fi
if step captions; then
	echo "== captions"
	caption_png "A real .tscn with readable nodes" "$WORK/cap-tree.png" 590 100
	caption_png "Run the baked scene" "$WORK/cap-run.png" 640 100
	caption_png "Standard OpenUI components → Godot Controls" "$WORK/cap-panel.png" 817 536
fi

if step editor; then
	echo "== editor capture"
	TSCN="baked/part_inspector_dungeon.tscn"
	[[ -f "$TSCN" ]] || { echo "no baked scene; run the bake step" >&2; exit 1; }
	# The inspected enemy is the last Enemy in the answer. Fold everything else (the theme's stage,
	# the other parts) and the enemy's own Hitbox/MiniBase/Nameplate, so the tree reads
	# BakedWorld / Area_root / Enemy_<id> / Model / Rig / <mini> / IdleLoop.
	PARTS="$(grep -oE '^\[node name="[^"]+" type="[^"]+" parent="Area_root"' "$TSCN" | sed -E 's/.*name="([^"]+)".*/\1/')"
	SURVIVOR="$(grep '^Enemy_' <<< "$PARTS" | tail -1)"
	[[ -n "$SURVIVOR" ]] || { echo "the baked scene has no enemy" >&2; exit 1; }
	ROW="$(grep -nx "$SURVIVOR" <<< "$PARTS" | cut -d: -f1)"
	FOLDED='NodePath("Scenery")'
	while read -r p; do
		[[ "$p" == "$SURVIVOR" ]] && continue
		grep -q "parent=\"Area_root/$p\"" "$TSCN" && FOLDED+=", NodePath(\"Area_root/$p\")"
	done <<< "$PARTS"
	for c in Hitbox MiniBase Nameplate; do FOLDED+=", NodePath(\"Area_root/$SURVIVOR/$c\")"; done
	# tree rows: BakedWorld, Scenery, Area_root, then Area_root's children in order
	ROW_Y=$((SCENE_ROW0_Y + (2 + ROW) * SCENE_ROW_H))
	echo "editor: select $SURVIVOR (row $ROW, y $ROW_Y)"
	rm -f .godot/editor/editor_layout.cfg
	FOLDING=".godot/editor/part_inspector_dungeon.tscn-folding-$(printf '%s' "$BAKED" | md5sum | cut -d' ' -f1).cfg"
	mkdir -p .godot/editor
	printf '[folding]\n\nnode_unfolds=[]\nresource_unfolds=[]\nnodes_folded=[%s]\n' "$FOLDED" > "$FOLDING"
	printf '\n[editor]\n\nrun/main_run_args="--audio-driver Dummy --rendering-method forward_plus --rendering-driver vulkan"\n' >> project.godot
	SETTINGS="$XDG_CONFIG_HOME/godot/editor_settings-4.7.tres"
	if [[ -f "$SETTINGS" ]] && ! grep -q 'always_open_output_on_play' "$SETTINGS"; then
		echo 'run/output/always_open_output_on_play = false' >> "$SETTINGS"
	fi
	DISP=93
	while [[ -e "/tmp/.X$DISP-lock" ]]; do DISP=$((DISP + 1)); done
	Xvfb ":$DISP" -screen 0 1280x720x24 >/dev/null 2>&1 &
	XPID=$!
	sleep 2
	# XMODIFIERS: no X input method under Xvfb; without it Godot warns that it cannot create one
	DISPLAY=":$DISP" XMODIFIERS=@im=none "${LIMIT[@]}" "$GODOT" --editor --path . \
		--audio-driver Dummy --rendering-method forward_plus --rendering-driver vulkan --resolution 1280x720 --position 0,0 \
		"$BAKED" > "$WORK/editor.log" 2>&1 &
	GPID=$!
	sleep 24
	export DISPLAY=":$DISP"
	xdotool mousemove 640 420
	nice -n 10 ffmpeg -v error -y -draw_mouse 1 -f x11grab -framerate 30 -video_size 1280x720 -i ":$DISP" -t 19 \
		-c:v libx264 -preset veryfast -crf 14 -pix_fmt yuv420p "$WORK/editor.mp4" &
	FPID=$!
	T0="$(date +%s.%N)"
	glide() { # x0 y0 x1 y1 steps
		for i in $(seq 1 "$5"); do
			xdotool mousemove $(($1 + ($3 - $1) * i / $5)) $(($2 + ($4 - $2) * i / $5)); sleep 0.025
		done
	}
	sleep 0.5
	glide 640 420 100 "$ROW_Y" 10
	sleep 0.15
	xdotool click 1                                       # select the enemy in the scene tree
	sleep 0.7
	glide 100 "$ROW_Y" 900 610 8
	xdotool key w; sleep 0.2                             # move tool: a smaller gizmo than the default
	xdotool key f; sleep 0.8                             # frame the selected enemy
	for _ in $(seq "${EDITOR_DOLLY:-8}"); do xdotool click 4; sleep 0.1; done  # dolly in
	sleep 1.3
	glide 900 610 1213 16 10
	sleep 0.3
	CLICK="$(echo "$(date +%s.%N) - $T0" | bc)"
	xdotool click 1                                       # Run Current Scene
	sleep 2
	xdotool mousemove 1279 400                            # pointer off the game view
	wait "$FPID" || true
	kill "$GPID" 2>/dev/null || true
	sleep 2
	kill "$XPID" 2>/dev/null || true
	export DISPLAY=""
	cp "$WORK/project.godot.bak" project.godot
	rm -f "$FOLDING"
	echo "$CLICK" > "$WORK/editor.click"
	if grep -E '^(WARNING|ERROR|SCRIPT ERROR)' "$WORK/editor.log" | grep -vE 'leaked|still in use|PagedAllocator|Unreferenced static string|Thread object is being destroyed'; then
		echo "the editor or the running scene printed warnings (see $WORK/editor.log)" >&2
	fi
fi

if step music; then
	echo "== music bed"
	nice -n 10 python3 -I tools/make_music_bed.py "$WORK/bed.wav" 80
fi

if step assemble; then
	echo "== assemble"
	TAKE_LOG="${TAKE%.avi}.log"
	CLICK="$(cat "$WORK/editor.click")"
	# The game appears when the frame turns warm (the editor and the boot splash are grey).
	GAME_AT="$(ffprobe -v error -f lavfi -i "movie=$WORK/editor.mp4,signalstats" -show_entries frame=pts_time:frame_tags=lavfi.signalstats.SATAVG \
		-of csv=p=0 | awk -F, -v c="$CLICK" '$1 > c + 0.5 && $2 > 8 {print $1; exit}')"
	[[ -n "$GAME_AT" ]] || { echo "the baked scene never appeared in the editor capture" >&2; exit 1; }
	echo "editor: Run Current Scene at ~${CLICK}s, game on screen at ${GAME_AT}s"
	E1_START=0.3
	# The editor leaves the 3D view for the Game tab ("Game starting...", grey, no colour) just after
	# the click; the editor shot ends on the frame before.
	SWITCH_AT="$(ffprobe -v error -f lavfi -i "movie=$WORK/editor.mp4,crop=600:400:300:200,signalstats" -show_entries frame=pts_time:frame_tags=lavfi.signalstats.SATAVG \
		-of csv=p=0 | awk -F, -v c="$CLICK" '$1 > c - 1.5 && $2 < 1 {print $1; exit}')"
	[[ -n "$SWITCH_AT" ]] || { echo "no switch to the Game tab in the editor capture" >&2; exit 1; }
	E1_END="$(printf %.3f "$(echo "$SWITCH_AT - 0.04" | bc)")"
	E1_LEN="$(echo "$E1_END - $E1_START" | bc)"
	E2_START="$(printf %.3f "$(echo "$GAME_AT + 0.3" | bc)")"
	E2_LEN=2.8
	# Cuts in the take, from its V4_MARK lines:
	#   0.30 .. typing      T cue and the dialog opening
	#   typing .. typed     the request being typed (scripted input, not the model): played at 2x
	#   typed .. ask+0.5    pointer to Ask storyteller, the click
	#   wait                the request in flight before the first chunk: cut down to 1.0 s on screen
	#                       (the chip's first-object time is the real latency, not the cut one)
	#   first_chunk-0.5 .. baked+1.2   the stream, rolls, Y, inspector, Bake click: untouched (the
	#                       last 0.5 s of the take's post-Bake hold is dropped)
	TYPING="$(mark "$TAKE_LOG" typing)"; TYPED="$(mark "$TAKE_LOG" typed)"; ASK="$(mark "$TAKE_LOG" ask)"
	FIRST="$(mark "$TAKE_LOG" first_chunk)"; BAKED_AT="$(mark "$TAKE_LOG" baked)"
	MAIN_END="$(printf %.3f "$(echo "$BAKED_AT + 1.2" | bc)")"
	[[ -n "$TYPING" && -n "$TYPED" && -n "$ASK" && -n "$FIRST" && -n "$BAKED_AT" ]] || { echo "missing marks in $TAKE_LOG" >&2; exit 1; }
	C_END="$(printf %.3f "$(echo "$ASK + 0.5" | bc)")"
	D_START="$(printf %.3f "$(echo "if ($FIRST - 0.5 > $C_END) $FIRST - 0.5 else $C_END" | bc)")"
	echo "take: typing $TYPING-$TYPED (2x), ask $ASK, first chunk $FIRST, cut $C_END-$D_START, untouched $D_START-$MAIN_END"
	PANEL_START=0.45
	PANEL_LEN=4.8
	# the end take hides the game HUD on its first frame; the card fades in over 0.35 s from 0.1 s
	END_LEN=3.0
	GAME_LEN="$(printf %.3f "$(echo "($TYPING - 0.30) + ($TYPED - $TYPING) / 2 + ($C_END - $TYPED) + ($MAIN_END - $D_START)" | bc -l)")"
	TOTAL="$(printf %.3f "$(echo "$GAME_LEN + $E1_LEN + $E2_LEN + $PANEL_LEN + $END_LEN" | bc -l)")"
	echo "game $GAME_LEN s, total $TOTAL s"
	"${LIMIT[@]}" ffmpeg -v error -y \
		-i "$TAKE" -i "$WORK/editor.mp4" -i "$WORK/panel.avi" -i "$WORK/end.avi" \
		-framerate 30 -loop 1 -t "$E1_LEN" -i "$WORK/cap-tree.png" \
		-framerate 30 -loop 1 -t "$E2_LEN" -i "$WORK/cap-run.png" \
		-framerate 30 -loop 1 -t "$PANEL_LEN" -i "$WORK/cap-panel.png" \
		-i "$WORK/bed.wav" -filter_complex "
		[0:v]split=4[v0a][v0b][v0c][v0d];
		[v0a]trim=0.30:$TYPING,setpts=PTS-STARTPTS,fps=30[g1];
		[v0b]trim=$TYPING:$TYPED,setpts=(PTS-STARTPTS)/2,fps=30[g2];
		[v0c]trim=$TYPED:$C_END,setpts=PTS-STARTPTS,fps=30[g3];
		[v0d]trim=$D_START:$MAIN_END,setpts=PTS-STARTPTS,fps=30[g4];
		[0:a]asplit=4[a0a][a0b][a0c][a0d];
		[a0a]atrim=0.30:$TYPING,asetpts=PTS-STARTPTS[ga1];
		[a0b]atrim=$TYPING:$TYPED,asetpts=PTS-STARTPTS,atempo=2[ga2];
		[a0c]atrim=$TYPED:$C_END,asetpts=PTS-STARTPTS[ga3];
		[a0d]atrim=$D_START:$MAIN_END,asetpts=PTS-STARTPTS[ga4];
		[g1][ga1][g2][ga2][g3][ga3][g4][ga4]concat=n=4:v=1:a=1[gv0][ga];
		[gv0]format=yuv420p[gv];
		[1:v]split=2[e1s][e2s];
		[e1s]trim=$E1_START:$E1_END,setpts=PTS-STARTPTS,fps=30[e1];
		[e2s]trim=$E2_START:$(echo "$E2_START + $E2_LEN" | bc),setpts=PTS-STARTPTS,fps=30[e2];
		[4:v]format=rgba,fade=t=in:st=0.3:d=0.2:alpha=1[c1];
		[5:v]format=rgba,fade=t=in:st=0.15:d=0.2:alpha=1[c2];
		[e1][c1]overlay=0:0:shortest=1[e1c];
		[e2][c2]overlay=0:0:shortest=1[e2c];
		[e1c][e2c]concat=n=2:v=1:a=0,format=yuv420p,fade=t=in:st=0:d=0.2[ev];
		anullsrc=r=48000:cl=stereo,atrim=0:$(echo "$E1_LEN + $E2_LEN" | bc)[ea];
		[2:v]trim=$PANEL_START:$(echo "$PANEL_START + $PANEL_LEN" | bc),setpts=PTS-STARTPTS,fps=30,scale=1280:720:flags=lanczos[p0];
		[6:v]format=rgba,fade=t=in:st=0.5:d=0.25:alpha=1[c3];
		[p0][c3]overlay=0:0:shortest=1,format=yuv420p[pv];
		anullsrc=r=48000:cl=stereo,atrim=0:$PANEL_LEN[pa];
		[3:v]trim=0.1:$(echo "0.1 + $END_LEN" | bc),setpts=PTS-STARTPTS,fps=30,format=yuv420p,fade=t=out:st=$(echo "$END_LEN - 0.4" | bc):d=0.4[nv];
		[3:a]atrim=0.1:$(echo "0.1 + $END_LEN" | bc),asetpts=PTS-STARTPTS,aresample=48000,afade=t=out:st=$(echo "$END_LEN - 0.5" | bc):d=0.5[na];
		[ga]aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo[ga48];
		[ea]aformat=sample_fmts=fltp:channel_layouts=stereo[ea48];
		[pa]aformat=sample_fmts=fltp:channel_layouts=stereo[pa48];
		[na]aformat=sample_fmts=fltp:channel_layouts=stereo[na48];
		[gv][ga48][ev][ea48][pv][pa48][nv][na48]concat=n=4:v=1:a=1[v][fx0];
		[fx0]loudnorm=I=-20:TP=-2:LRA=11,aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo[fx];
		[7:a]lowpass=f=2600,loudnorm=I=-31:TP=-9:LRA=5,aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo[bed];
		[fx][bed]amix=inputs=2:normalize=0:duration=first,alimiter=limit=0.89:level=false,afade=t=out:st=$(echo "$TOTAL - 0.8" | bc):d=0.8[a]" \
		-map '[v]' -map '[a]' -c:v libx264 -preset slow -crf 20 -pix_fmt yuv420p -r 30 \
		-c:a aac -b:a 160k -ar 48000 -movflags +faststart video/demo-v6.mp4

	XS="$(mark "$WORK/xclip.log" clip_start)"
	"${LIMIT[@]}" ffmpeg -v error -y -ss "$XS" -t 12 -i "$WORK/xclip.avi" -i "$WORK/bed.wav" -filter_complex "
		[0:v]fps=30,format=yuv420p,fade=t=in:st=0:d=0.15[v];
		[0:a]aresample=48000,loudnorm=I=-20:TP=-2:LRA=11,aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo[fx];
		[1:a]atrim=8:20,asetpts=PTS-STARTPTS,lowpass=f=2600,loudnorm=I=-31:TP=-9:LRA=5,aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo,afade=t=in:d=0.5[bed];
		[fx][bed]amix=inputs=2:normalize=0:duration=first,alimiter=limit=0.89:level=false,afade=t=out:st=11.3:d=0.7[a]" \
		-map '[v]' -map '[a]' -t 12 -c:v libx264 -preset slow -crf 22 -pix_fmt yuv420p -r 30 \
		-c:a aac -b:a 128k -ar 48000 -movflags +faststart video/x-clip-v6.mp4

	for f in video/demo-v6.mp4 video/x-clip-v6.mp4; do
		echo "--- $f ($(stat -c %s "$f") bytes)"
		ffprobe -v error -show_entries format=duration -show_entries stream=codec_type,codec_name,width,height,r_frame_rate \
			-of default=noprint_wrappers=1 "$f"
		ffmpeg -v info -i "$f" -af volumedetect -f null - 2>&1 | grep -E 'mean_volume|max_volume' || true
	done
fi

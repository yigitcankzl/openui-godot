#!/usr/bin/env bash
# Re-cuts the demo video: video/demo-v5.mp4 (about 60 s, 1280x720, H.264 + AAC) and
# video/x-clip-v5.mp4 (12 s). No model calls.
#
#   tools/record_demo_v5.sh                 every step
#   STEPS="editor assemble" tools/record_demo_v5.sh   only some steps (outputs stay in $WORK)
#
# Steps:
#   bake      replays the v4 take's committed recording through tools/demo_v4.gd (same request,
#             same seeded rolls, same inspector clicks) so the inspector's Bake button writes
#             res://baked/part_inspector_dungeon.tscn with the current baker; only the .tscn is used
#   end       the paper end card (demo_v4.gd part=end)
#   xclip     the X clip take (demo_v5.gd part=xclip5, replay, chip REPLAY)
#   panel     the Live 2D panel path: sales.oui streaming into Controls (tools/capture_panel.gd)
#   captions  caption strips as transparent PNGs (demo_v4.gd part=caption)
#   editor    the baked scene in a real Godot editor on its own Xvfb display: scene tree, framing,
#             then Run Current Scene; recorded with ffmpeg x11grab
#   music     the generated music bed (tools/make_music_bed.py)
#   assemble  cuts video/demo-v4.mp4 (the live take cannot be re-run, so its footage is reused) and
#             joins the new shots; then the X clip
#
# video/demo-v4.mp4 must exist (made by tools/record_demo_v4.sh live). Heavy steps run under
# systemd-run CPU/memory limits when available, always under nice. Nothing is played on the
# speakers: Godot runs with --audio-driver Dummy (the editor passes it to the game it runs).
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
source tools/env.sh
WORK="${WORK:-/tmp/openui_demo_v5}"
STEPS="${STEPS:-bake end xclip panel captions editor music assemble}"
V4="video/demo-v4.mp4"
BAKED="res://baked/part_inspector_dungeon.tscn"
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

if step bake; then
	echo "== bake (replay of the v4 take)"
	rm -f baked/part_inspector_dungeon.tscn
	movie 1280x720 "$WORK/take.avi" tools/demo_v4.gd part=main source=replay
	grep -q 'V4_BAKE_STATUS Baked' "$WORK/take.log" || { echo "the replayed take did not bake" >&2; exit 1; }
	rm -f "$WORK/take.avi"
fi
if step end; then
	echo "== end card"
	movie 1280x720 "$WORK/end.avi" tools/demo_v4.gd part=end
fi
if step xclip; then
	echo "== X clip take"
	movie 1280x720 "$WORK/xclip.avi" tools/demo_v5.gd part=xclip5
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
	# A fresh editor layout, the scene tree folded to the enemy that was edited (the editor's own
	# per-scene folding file), and the game the editor runs gets a dummy audio driver and the
	# Forward+ Vulkan renderer (the project default is Compatibility, which under Xvfb's software
	# GL prints a V-Sync warning into the Debugger).
	rm -f .godot/editor/editor_layout.cfg
	FOLDING=".godot/editor/part_inspector_dungeon.tscn-folding-$(printf '%s' "$BAKED" | md5sum | cut -d' ' -f1).cfg"
	mkdir -p .godot/editor
	cat > "$FOLDING" <<-'EOF'
	[folding]

	node_unfolds=[]
	resource_unfolds=[]
	nodes_folded=[NodePath("Scenery"), NodePath("Area_root/Enemy_warden"), NodePath("Area_root/Enemy_stalker/Hitbox"), NodePath("Area_root/Enemy_stalker/MiniBase"), NodePath("Area_root/Enemy_stalker/Nameplate"), NodePath("Area_root/Dice_dice"), NodePath("Area_root/Say_say")]
	EOF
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
	sleep 22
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
	glide 640 420 100 189 10
	sleep 0.15
	xdotool click 1                                       # select Enemy_stalker in the scene tree
	sleep 0.7
	glide 100 189 900 610 8
	xdotool key w; sleep 0.2                             # move tool: a smaller gizmo than the default
	xdotool key f; sleep 0.8                             # frame the selected enemy
	for _ in $(seq 8); do xdotool click 4; sleep 0.1; done  # dolly in
	sleep 1.3
	glide 900 610 1213 16 10
	sleep 0.3
	CLICK="$(echo "$(date +%s.%N) - $T0" | bc)"
	xdotool click 1                                       # Run Current Scene
	sleep 2
	xdotool mousemove 1279 400                            # pointer off the game view
	wait "$FPID" || true
	ps -o args= --ppid "$GPID" > "$WORK/editor.children" || true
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
	nice -n 10 python3 -I tools/make_music_bed.py "$WORK/bed.wav" 64
fi

if step assemble; then
	echo "== assemble"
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
	E2_LEN=3.3
	# Cuts in demo-v4.mp4 (seconds), found with mpdecimate/scdet on the v4 file:
	#   0.30-1.40   T cue and the dialog opening
	#   1.40-3.50   the request being typed (scripted input, not the model): played at 2x
	#   3.50-4.90   pointer to Ask storyteller, the click
	#   4.90-5.75   cut: byte-identical frames while the request is in flight (no chunk yet)
	#   5.75-44.62  the stream, rolls, Y, inspector, Bake, untouched (the chip's first-object time
	#               is the real one from the take)
	PANEL_START=0.45
	PANEL_LEN=5.4
	# the end take hides the game HUD on its first frame; the card fades in over 0.35 s from 0.1 s
	END_LEN=3.0
	GAME_LEN="$(printf %.3f "$(echo "(1.40 - 0.30) + (3.50 - 1.40) / 2 + (4.90 - 3.50) + (44.62 - 5.75)" | bc -l)")"
	TOTAL="$(printf %.3f "$(echo "$GAME_LEN + $E1_LEN + $E2_LEN + $PANEL_LEN + $END_LEN" | bc -l)")"
	"${LIMIT[@]}" ffmpeg -v error -y \
		-i "$V4" -i "$WORK/editor.mp4" -i "$WORK/panel.avi" -i "$WORK/end.avi" \
		-framerate 30 -loop 1 -t "$E1_LEN" -i "$WORK/cap-tree.png" \
		-framerate 30 -loop 1 -t "$E2_LEN" -i "$WORK/cap-run.png" \
		-framerate 30 -loop 1 -t "$PANEL_LEN" -i "$WORK/cap-panel.png" \
		-i "$WORK/bed.wav" -filter_complex "
		[0:v]split=4[v0a][v0b][v0c][v0d];
		[v0a]trim=0.30:1.40,setpts=PTS-STARTPTS[g1];
		[v0b]trim=1.40:3.50,setpts=(PTS-STARTPTS)/2,fps=30[g2];
		[v0c]trim=3.50:4.90,setpts=PTS-STARTPTS[g3];
		[v0d]trim=5.75:44.62,setpts=PTS-STARTPTS[g4];
		[0:a]asplit=4[a0a][a0b][a0c][a0d];
		[a0a]atrim=0.30:1.40,asetpts=PTS-STARTPTS[ga1];
		[a0b]atrim=1.40:3.50,asetpts=PTS-STARTPTS,atempo=2[ga2];
		[a0c]atrim=3.50:4.90,asetpts=PTS-STARTPTS[ga3];
		[a0d]atrim=5.75:44.62,asetpts=PTS-STARTPTS[ga4];
		[g1][ga1][g2][ga2][g3][ga3][g4][ga4]concat=n=4:v=1:a=1[gv][ga];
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
		[gv][ga48][ev][ea48][pv][pa48][nv][na48]concat=n=4:v=1:a=1[v][fx];
		[7:a]lowpass=f=2600,loudnorm=I=-31:TP=-9:LRA=5,aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo[bed];
		[fx][bed]amix=inputs=2:normalize=0:duration=first,alimiter=limit=0.89:level=false,afade=t=out:st=$(echo "$TOTAL - 0.8" | bc):d=0.8[a]" \
		-map '[v]' -map '[a]' -c:v libx264 -preset slow -crf 20 -pix_fmt yuv420p -r 30 \
		-c:a aac -b:a 160k -ar 48000 -movflags +faststart video/demo-v5.mp4

	XS="$(mark "$WORK/xclip.log" clip_start)"
	"${LIMIT[@]}" ffmpeg -v error -y -ss "$XS" -t 12 -i "$WORK/xclip.avi" -i "$WORK/bed.wav" -filter_complex "
		[0:v]fps=30,format=yuv420p,fade=t=in:st=0:d=0.15[v];
		[0:a]aresample=48000,loudnorm=I=-20:TP=-2:LRA=11,aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo[fx];
		[1:a]atrim=8:20,asetpts=PTS-STARTPTS,lowpass=f=2600,loudnorm=I=-31:TP=-9:LRA=5,aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo,afade=t=in:d=0.5[bed];
		[fx][bed]amix=inputs=2:normalize=0:duration=first,alimiter=limit=0.89:level=false,afade=t=out:st=11.3:d=0.7[a]" \
		-map '[v]' -map '[a]' -t 12 -c:v libx264 -preset slow -crf 22 -pix_fmt yuv420p -r 30 \
		-c:a aac -b:a 128k -ar 48000 -movflags +faststart video/x-clip-v5.mp4

	for f in video/demo-v5.mp4 video/x-clip-v5.mp4; do
		echo "--- $f ($(stat -c %s "$f") bytes)"
		ffprobe -v error -show_entries format=duration -show_entries stream=codec_type,codec_name,width,height,r_frame_rate \
			-of default=noprint_wrappers=1 "$f"
		ffmpeg -v info -i "$f" -af volumedetect -f null - 2>&1 | grep -E 'mean_volume|max_volume' || true
	done
fi

#!/usr/bin/env bash
# Records video/demo-v4.mp4 (about 60 s, 1280x720, H.264 + AAC) and video/x-clip.mp4 (12 s).
#
#   tools/record_demo_v4.sh live     one real model call (OPENUI_LLM_* in .env); the take's stream
#                                    is saved as examples/adventure/recordings/live/*.ouirec
#   tools/record_demo_v4.sh          replay (default): no network, the chip and captions say REPLAY
#
# Game footage: Godot Movie Maker running tools/demo_v4.gd (frame-locked, audio captured into the
# file, never played). Editor footage: a real Godot editor on its own Xvfb display, opened on the
# scene the take's Bake button wrote, recorded with ffmpeg x11grab; then Run Current Scene.
# Heavy steps run under systemd-run CPU/memory limits when available, always under nice.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
source tools/env.sh
SOURCE="${1:-replay}"
WORK="${WORK:-/tmp/openui_demo_v4}"
BAKED="res://baked/part_inspector_dungeon.tscn"
FONT="$ROOT/addons/openui/world3d/themes/paper/fonts/Karla.ttf"
mkdir -p "$WORK" video
LIMIT=(systemd-run --user --scope --quiet -p CPUQuota=400% -p MemoryMax=5G nice -n 10)
"${LIMIT[@]}" true 2>/dev/null || LIMIT=(nice -n 10)

# Movie Maker takes its frame size from project settings; keep the override temporary.
cleanup() { rm -f override.cfg; }
trap cleanup EXIT
movie() { # out.avi args...
	local out="$1"; shift
	printf '%s\n' '[display]' 'window/size/viewport_width=1280' 'window/size/viewport_height=720' > override.cfg
	xvfb-run -a -s "-screen 0 1280x720x24" "${LIMIT[@]}" "$GODOT" --path . --audio-driver Dummy \
		--rendering-method forward_plus --fixed-fps 30 --resolution 1280x720 \
		--write-movie "$out" -s tools/demo_v4.gd -- "$@" > "${out%.avi}.log" 2>&1 || true
	rm -f override.cfg
	grep -E '^V4_' "${out%.avi}.log" || true
}
mark() { awk -v n="$2" '$1 == "V4_MARK" && $2 == n {print $3}' "$1"; }
caption_png() { # text out [y]
	printf '%s\n' '[display]' 'window/size/viewport_width=1280' 'window/size/viewport_height=720' 'window/per_pixel_transparency/allowed=true' > override.cfg
	xvfb-run -a -s "-screen 0 1280x720x24" nice -n 10 "$GODOT" --path . --audio-driver Dummy --rendering-method forward_plus \
		--resolution 1280x720 -s tools/demo_v4.gd -- part=caption "text=$1" "out=$2" "y=${3:-18}" > /dev/null 2>&1
	rm -f override.cfg
}

# REUSE=1 keeps the previous take and editor capture in $WORK and only re-assembles.
if [[ "${REUSE:-0}" != 1 ]]; then
echo "== game take ($SOURCE)"
rm -f "$ROOT/baked/part_inspector_dungeon.tscn"
movie "$WORK/main.avi" part=main "source=$SOURCE"
movie "$WORK/end.avi" part=end
movie "$WORK/xclip.avi" part=xclip
grep -q 'V4_BAKE_STATUS Baked' "$WORK/main.log" || { echo "the take did not bake" >&2; exit 1; }
MAIN_END="$(mark "$WORK/main.log" end)"
caption_png "Bake to a real .tscn" "$WORK/cap-bake.png" 100
caption_png "Run the baked scene" "$WORK/cap-play.png" 100

echo "== editor capture"
# A fresh editor layout (Output panel closed) and no Output pop-up when the scene runs.
rm -f .godot/editor/editor_layout.cfg
# the editor rewrites project.godot on exit (it drops values equal to defaults); put it back
cp project.godot "$WORK/project.godot.bak"
SETTINGS="$XDG_CONFIG_HOME/godot/editor_settings-4.7.tres"
if [[ -f "$SETTINGS" ]] && ! grep -q 'always_open_output_on_play' "$SETTINGS"; then
	echo 'run/output/always_open_output_on_play = false' >> "$SETTINGS"
fi
DISP=93
while [[ -e "/tmp/.X$DISP-lock" ]]; do DISP=$((DISP + 1)); done
Xvfb ":$DISP" -screen 0 1280x720x24 >/dev/null 2>&1 &
XPID=$!
sleep 2
DISPLAY=":$DISP" OPENUI_WORLD_EDIT_DEMO=1 OPENUI_WORLD_EDIT_SCENE="$BAKED" "${LIMIT[@]}" "$GODOT" --editor --path . \
	--audio-driver Dummy --rendering-method forward_plus --rendering-driver vulkan --resolution 1280x720 --position 0,0 \
	"$BAKED" > "$WORK/editor.log" 2>&1 &
GPID=$!
sleep 22
export DISPLAY=":$DISP"
nice -n 10 ffmpeg -v error -y -draw_mouse 1 -f x11grab -framerate 30 -video_size 1280x720 -i ":$DISP" -t 24 \
	-c:v libx264 -preset veryfast -crf 14 -pix_fmt yuv420p "$WORK/editor.mp4" &
FPID=$!
T0="$(date +%s.%N)"
sleep 1
xdotool mousemove 600 350
xdotool key KP_1; sleep 0.4                           # front view
for _ in 1 2; do xdotool key KP_8; sleep 0.25; done   # orbit up
xdotool key f; sleep 0.8                              # frame the selected enemy
for _ in 1 2 3; do xdotool click 4; sleep 0.15; done  # dolly in a little
sleep 1.6
for i in $(seq 1 12); do xdotool mousemove $((600 + i * 51)) $((350 - i * 28)); sleep 0.03; done
sleep 0.5
CLICK="$(echo "$(date +%s.%N) - $T0" | bc)"
xdotool click 1                                       # Run Current Scene
wait "$FPID" || true
kill "$GPID" 2>/dev/null || true
sleep 2
kill "$XPID" 2>/dev/null || true
export DISPLAY=""
cp "$WORK/project.godot.bak" project.godot
echo "$CLICK" > "$WORK/editor.click"
fi
CLICK="$(cat "$WORK/editor.click")"
MAIN_END="$(mark "$WORK/main.log" end)"
# The game appears when the frame turns warm (the editor and the boot splash are grey).
GAME_AT="$(ffprobe -v error -f lavfi -i "movie=$WORK/editor.mp4,signalstats" -show_entries frame=pts_time:frame_tags=lavfi.signalstats.SATAVG \
	-of csv=p=0 | awk -F, -v c="$CLICK" '$1 > c + 0.5 && $2 > 8 {print $1; exit}')"
[[ -n "$GAME_AT" ]] || { echo "the baked scene never appeared in the editor capture" >&2; exit 1; }
echo "editor: Run Current Scene at ${CLICK}s, game on screen at ${GAME_AT}s"

echo "== assemble"
E1_START=1.0
E1_END="$(echo "$CLICK + 0.5" | bc)"
E2_START="$(echo "$GAME_AT + 0.4" | bc)"
"${LIMIT[@]}" ffmpeg -v error -y \
	-i "$WORK/main.avi" -i "$WORK/editor.mp4" -i "$WORK/end.avi" -i "$WORK/cap-bake.png" -i "$WORK/cap-play.png" \
	-f lavfi -t 12 -i anullsrc=r=48000:cl=stereo -filter_complex "
	[0:v]trim=0:$MAIN_END,setpts=PTS-STARTPTS,fps=30,format=yuv420p[mv];
	[0:a]atrim=0:$MAIN_END,asetpts=PTS-STARTPTS,aresample=48000[ma];
	[1:v]trim=$E1_START:$E1_END,setpts=PTS-STARTPTS,fps=30[e1];
	[1:v]trim=$E2_START:$(echo "$E2_START + 3.2" | bc),setpts=PTS-STARTPTS,fps=30[e2];
	[e1][3:v]overlay=0:0[e1c];
	[e2][4:v]overlay=0:0[e2c];
	[e1c][e2c]concat=n=2:v=1:a=0,format=yuv420p,fade=t=in:st=0:d=0.2[ev];
	[5:a]atrim=0:$(echo "$E1_END - $E1_START + 3.2" | bc),asetpts=PTS-STARTPTS[ea];
	[2:v]trim=0:6.5,setpts=PTS-STARTPTS,fps=30,format=yuv420p,fade=t=out:st=5.9:d=0.6[nv];
	[2:a]atrim=0:6.5,asetpts=PTS-STARTPTS,aresample=48000,afade=t=out:st=5.7:d=0.8[na];
	[mv][ma][ev][ea][nv][na]concat=n=3:v=1:a=1[v][a0];
	[a0]loudnorm=I=-20:TP=-2:LRA=11[a]" \
	-map '[v]' -map '[a]' -c:v libx264 -preset slow -crf 20 -pix_fmt yuv420p -r 30 \
	-c:a aac -b:a 160k -ar 48000 -movflags +faststart video/demo-v4.mp4

XS="$(echo "$(mark "$WORK/xclip.log" y_scifi) - 3.0" | bc)"
"${LIMIT[@]}" ffmpeg -v error -y -ss "$XS" -i "$WORK/xclip.avi" -t 12 \
	-vf "fps=30,format=yuv420p,fade=t=in:st=0:d=0.15" -af "aresample=48000,loudnorm=I=-20:TP=-2:LRA=11,afade=t=out:st=11.4:d=0.6" \
	-c:v libx264 -preset slow -crf 22 -pix_fmt yuv420p -c:a aac -b:a 128k -ar 48000 -movflags +faststart video/x-clip.mp4

for f in video/demo-v4.mp4 video/x-clip.mp4; do
	echo "--- $f ($(stat -c %s "$f") bytes)"
	ffprobe -v error -show_entries format=duration -show_entries stream=codec_type,codec_name,width,height,r_frame_rate \
		-of default=noprint_wrappers=1 "$f"
	ffmpeg -v info -i "$f" -af volumedetect -f null - 2>&1 | grep -E 'mean_volume|max_volume' || true
done

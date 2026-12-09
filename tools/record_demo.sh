#!/usr/bin/env bash
# Records video/demo.mp4: tavern tour + live_2d (Movie Maker), editor dock (x11grab), end card.
# Needs: Godot 4.7 (tools/env.sh), xvfb-run, Xvfb, ffmpeg. Uses recorded answers only: no network, no key.
set -euo pipefail
cd "$(dirname "$0")/.."
source tools/env.sh
mkdir -p video
W=/tmp/openui_demo
mkdir -p "$W"
LIMIT=(systemd-run --user --scope -p CPUQuota=300% -p MemoryMax=4G nice -n 10)
"${LIMIT[@]}" true 2>/dev/null || LIMIT=(nice -n 10)

# Movie Maker takes its size from project settings; a temporary override.cfg gives 1920x1080.
printf "[display]\nwindow/size/viewport_width=1920\nwindow/size/viewport_height=1080\n" > override.cfg
trap 'rm -f override.cfg' EXIT
for part in a b; do
  xvfb-run -a -s "-screen 0 1920x1080x24" "$GODOT" --path . --rendering-method gl_compatibility \
    --write-movie "$W/tour_$part.avi" --fixed-fps 30 -s tools/demo_tour.gd -- part=$part
done
rm -f override.cfg

# Editor dock: a real editor session on its own X display, replay mode, auto-selects the enemies and sends the prompt.
Xvfb :99 -screen 0 1920x1080x24 &
XPID=$!
sleep 2
DISPLAY=:99 OPENUI_EDITOR_REPLAY=1 OPENUI_EDITOR_DEMO=1 "$GODOT" --editor --path . \
  --rendering-method gl_compatibility --resolution 1920x1080 --position 0,0 examples/editor_demo/editor_demo.tscn &
GPID=$!
ffmpeg -v error -y -f x11grab -video_size 1920x1080 -framerate 30 -i :99 -t 30 -c:v libx264 -preset ultrafast -crf 18 -pix_fmt yuv420p "$W/editor_raw.mp4"
kill "$GPID"; sleep 2; kill "$XPID"

# The dock demo selects the enemies about 6 s after capture starts; keep 8 s around it.
EDITOR_START=${EDITOR_START:-6}
"${LIMIT[@]}" ffmpeg -v error -y -ss "$EDITOR_START" -t 8 -i "$W/editor_raw.mp4" -vf "fps=30,drawtext=fontfile=/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf:text='In the Godot editor - a dock that edits selected nodes with undo':fontcolor=white:fontsize=38:box=1:boxcolor=0x1c140cc0:boxborderw=16:x=(w-text_w)/2:y=h-120,fade=t=in:st=0:d=0.3,fade=t=out:st=7.7:d=0.3" -c:v libx264 -crf 18 -pix_fmt yuv420p "$W/seg_editor.mp4"
"${LIMIT[@]}" ffmpeg -v error -y -i "$W/tour_a.avi" -an -vf fps=30 -c:v libx264 -crf 18 -pix_fmt yuv420p "$W/seg_a.mp4"
"${LIMIT[@]}" ffmpeg -v error -y -t 5.2 -i "$W/tour_b.avi" -an -vf "fps=30,fade=t=out:st=4.6:d=0.6" -c:v libx264 -crf 18 -pix_fmt yuv420p "$W/seg_b.mp4"
printf "file '$W/seg_a.mp4'\nfile '$W/seg_editor.mp4'\nfile '$W/seg_b.mp4'\n" > "$W/list.txt"
"${LIMIT[@]}" ffmpeg -v error -y -f concat -safe 0 -i "$W/list.txt" -c:v libx264 -preset slow -crf 20 -pix_fmt yuv420p -movflags +faststart video/demo.mp4
ffprobe -v error -show_entries format=duration -of csv=p=0 video/demo.mp4

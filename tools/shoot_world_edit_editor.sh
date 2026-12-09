#!/usr/bin/env bash
# docs/shots/edit-inspector-editor.png: bakes the adventure ambush beat, opens it in a real editor (Xvfb 1280x720,
# Forward+), selects Ashbone, frames the scene with the editor's own view hotkeys and grabs the window.
set -euo pipefail
cd "$(dirname "$0")/.."
source tools/env.sh
LIMIT=(nice -n 10)
xvfb-run -a -s "-screen 0 1280x720x24" "${LIMIT[@]}" "$GODOT" --path . --rendering-method forward_plus --rendering-driver vulkan \
  --script tools/bake_adventure_scene.gd -- res://baked/adventure_ambush.tscn
Xvfb :98 -screen 0 1280x720x24 &
XPID=$!
sleep 2
DISPLAY=:98 OPENUI_WORLD_EDIT_DEMO=1 OPENUI_WORLD_EDIT_SCENE=res://baked/adventure_ambush.tscn "${LIMIT[@]}" "$GODOT" --editor --path . \
  --rendering-method forward_plus --rendering-driver vulkan --resolution 1280x720 --position 0,0 >/tmp/world_edit_editor.log 2>&1 &
GPID=$!
sleep 22
export DISPLAY=:98
xdotool mousemove 600 350
xdotool key KP_1; sleep 0.5          # front view
for _ in 1 2; do xdotool key KP_8; sleep 0.3; done   # orbit up
xdotool key f; sleep 1               # frame selection
for _ in 1; do xdotool click 5; sleep 0.2; done    # dolly out
xdotool mousemove 800 701; sleep 2
ffmpeg -v error -y -draw_mouse 0 -f x11grab -video_size 1280x720 -i :98 -frames:v 1 docs/shots/edit-inspector-editor.png
kill "$GPID"; sleep 2; kill "$XPID"

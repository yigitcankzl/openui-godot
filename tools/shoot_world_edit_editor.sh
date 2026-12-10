#!/usr/bin/env bash
# docs/shots/bake-world-editor.png: bakes the current paper ambush, opens it in a real editor (Xvfb 1280x720,
# Forward+), selects Drowned Bailiff, frames the baked scene with the editor's own view hotkeys and grabs the window.
set -euo pipefail
cd "$(dirname "$0")/.."
source tools/env.sh
LIMIT=(nice -n 10)
xvfb-run -a -s "-screen 0 1280x720x24" "${LIMIT[@]}" "$GODOT" --path . --rendering-method forward_plus --rendering-driver vulkan \
  --audio-driver Dummy --script tools/bake_world_theme_scene.gd -- paper res://baked/adventure_ambush_paper.tscn
Xvfb :98 -screen 0 1280x720x24 &
XPID=$!
sleep 2
DISPLAY=:98 OPENUI_WORLD_EDIT_DEMO=1 OPENUI_WORLD_EDIT_SCENE=res://baked/adventure_ambush_paper.tscn "${LIMIT[@]}" "$GODOT" --editor --path . \
  --rendering-method forward_plus --rendering-driver vulkan --resolution 1280x720 --position 0,0 res://baked/adventure_ambush_paper.tscn >/tmp/world_edit_editor.log 2>&1 &
GPID=$!
sleep 22
export DISPLAY=:98
xdotool mousemove 600 350
xdotool key KP_1; sleep 0.5          # front view
for _ in 1 2; do xdotool key KP_8; sleep 0.3; done   # orbit up
xdotool click 1; sleep 0.2          # focus the 3D viewport
xdotool key f; sleep 1               # frame selected scene
for _ in 1 3; do xdotool click 4; sleep 0.2; done # closer editor dolly steps
# Scene dock: scroll to the root, fold the scenery and re-select the enemy so the part tree reads at a glance.
for _ in $(seq 40); do xdotool mousemove 100 200 click 4; sleep 0.05; done
xdotool mousemove 65 121 click 1; sleep 0.3; xdotool key Left; sleep 0.3
xdotool mousemove 85 155 click 1; sleep 0.5
xdotool mousemove 800 701; sleep 2
ffmpeg -v error -y -draw_mouse 0 -f x11grab -video_size 1280x720 -i :98 -frames:v 1 docs/shots/bake-world-editor.png
kill "$GPID"; sleep 2; kill "$XPID"

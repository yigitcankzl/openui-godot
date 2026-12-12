#!/usr/bin/env bash
# Records the "drops into existing Godot games" clips: one short Movie Maker take per integration
# (1280x720, 30 fps) of its committed .oui replay streaming over the real game, then one scripted
# click through the GUI input path with a visible effect in the game. No network calls to a model:
# every panel is the recorded replay and says so on a RECORDED REPLAY chip.
#
#   tools/record_integration_clips.sh                       all three games
#   tools/record_integration_clips.sh tps-demo              one game
#   SKIP_SETUP=1 tools/record_integration_clips.sh          reuse the existing clones as they are
#   SKIP_SETUP=1 SYNC=1 ...                                 reuse the clones, but copy this checkout's
#                                                           addon and integration files into them first
#   RES=1920x1080 LEAD=1.2 OUT=video/integrations-1080 SHOTS=0 ...
#       capture size (default 1280x720), seconds of the game alone before the panel (default 0.4),
#       output folder, and SHOTS=0 to leave docs/shots alone
#   BEAT=world ...    the in-game beat instead: the game's own objects built from a hand-authored OpenUI
#       Lang answer (OpenUISceneRenderer); writes <game>-world.mp4 and docs/shots/game-<game>-world.png
#   SHEET=path.jpg    also writes a contact sheet of the take at 10 fps (one game per call)
#   UI_SCALE=1.5 ...  for a game without its own stretch settings (the city builder): an override.cfg
#       in the clone, for the run only, draws a RES frame with the 2D at that scale (canvas_items)
#
# Per game it writes
#   video/integrations/<game>.mp4                     the clip (H.264, no audio)
#   docs/shots/game-<game>-before.png                 the streamed panel, before the click
#   docs/shots/game-<game>-after.png                  about a second after the click
# Setup clones the pinned upstream into ../games/<game> via tools/games/setup.sh (needs git network
# access the first time). Godot runs with --audio-driver Dummy under xvfb, Forward+, one at a time.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
source tools/env.sh
GAMES_ROOT="/home/kizil/Desktop/hackathon/burnthechat/games"
WORK="${WORK:-/tmp/openui_integration_clips}"
GAMES=("$@")
[[ ${#GAMES[@]} -gt 0 ]] || GAMES=(Starter-Kit-City-Builder tps-demo godot-open-rpg)
RES="${RES:-1280x720}"
OUT="${OUT:-video/integrations}"
mkdir -p "$OUT" docs/shots "$WORK"
LIMIT=(systemd-run --user --scope --quiet -p CPUQuota=400% -p MemoryMax=5G nice -n 10)
"${LIMIT[@]}" true 2>/dev/null || LIMIT=(nice -n 10)
trap 'rm -rf "$WORK"' EXIT

for game in "${GAMES[@]}"; do
	echo "== $game"
	dest="$GAMES_ROOT/$game"
	[[ "${SKIP_SETUP:-}" == 1 ]] || tools/games/setup.sh "$game"
	if [[ "${SYNC:-}" == 1 ]]; then
		rm -rf "$dest/addons/openui"
		cp -R addons/openui "$dest/addons/openui"
		cp examples/integrations/demo_director.gd examples/integrations/stream_caption.gd examples/integrations/*.gd.uid "$dest/examples/integrations/"
		for f in examples/integrations/"$game"/*; do
			case "$f" in *.md|*.patch) ;; *) cp -R "$f" "$dest/examples/integrations/$game/" ;; esac
		done
	fi
	name="$game"
	before="$ROOT/docs/shots/game-$game-before.png"; after="$ROOT/docs/shots/game-$game-after.png"
	if [[ "${BEAT:-}" == world ]]; then
		name="$game-world"; before=""; after="$ROOT/docs/shots/game-$game-world.png"
	fi
	[[ "${SHOTS:-1}" == 1 ]] || { before=""; after=""; }
	timeout 600 "${LIMIT[@]}" "$GODOT" --headless --audio-driver Dummy --path "$dest" --import > "$WORK/$game-import.log" 2>&1 || true
	if [[ -n "${UI_SCALE:-}" ]]; then
		printf '%s\n' '[display]' "window/size/viewport_width=${RES%x*}" "window/size/viewport_height=${RES#*x}" \
			'window/stretch/mode="canvas_items"' 'window/stretch/aspect="expand"' "window/stretch/scale=$UI_SCALE" > "$dest/override.cfg"
	fi
	frames="$WORK/$game"
	rm -rf "$frames"; mkdir -p "$frames"
	OPENUI_DEMO=1 OPENUI_DEMO_BEAT="${BEAT:-}" \
	OPENUI_SHOT_BEFORE="$before" OPENUI_SHOT_AFTER="$after" OPENUI_DEMO_LEAD="${LEAD:-0.4}" \
	timeout 300 xvfb-run -a -s "-screen 0 ${RES}x24" "${LIMIT[@]}" "$GODOT" --path "$dest" \
		--audio-driver Dummy --rendering-method forward_plus --resolution "$RES" --fixed-fps 30 \
		--quit-after 600 --write-movie "$frames/frame.png" > "$WORK/$game-movie.log" 2>&1 || true
	rm -f "$dest/override.cfg"
	if grep -E "SCRIPT ERROR|Parse Error" "$WORK/$game-movie.log" | grep -v "addons/dialogic"; then
		echo "script errors while recording $game (log: $WORK/$game-movie.log)" >&2
	fi
	count=$(find "$frames" -name 'frame*.png' | wc -l)
	[[ "$count" -gt 0 ]] || { echo "no frames recorded for $game" >&2; cat "$WORK/$game-movie.log" >&2; exit 1; }
	nice -n 10 ffmpeg -loglevel error -y -framerate 30 -i "$frames/frame%08d.png" \
		-vf "scale=${RES%x*}:${RES#*x}:flags=lanczos,format=yuv420p" -c:v libx264 -preset slow -crf 16 -movflags +faststart \
		"$OUT/$name.mp4"
	printf '%s: %d frames, %.2f s -> %s/%s.mp4\n' "$game" "$count" "$(echo "$count / 30" | bc -l)" "$OUT" "$name"
	if [[ -n "${SHEET:-}" ]]; then
		rows=$(( (count / 3 + 5) / 6 ))
		nice -n 10 ffmpeg -loglevel error -y -framerate 30 -i "$frames/frame%08d.png" \
			-vf "fps=10,scale=320:-2,drawtext=text='%{n}':x=6:y=6:fontsize=16:fontcolor=white:box=1:boxcolor=black@0.6,tile=6x${rows}:padding=4:color=white" \
			-frames:v 1 -q:v 4 "$SHEET"
		echo "sheet -> $SHEET (10 fps, frame n = n/10 s)"
	fi
	rm -rf "$frames"
done

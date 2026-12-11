#!/usr/bin/env bash
# Records the "drops into existing Godot games" clips: one short Movie Maker take per integration
# (1280x720, 30 fps) of its committed .oui replay streaming over the real game, then one scripted
# click through the GUI input path with a visible effect in the game. No network calls to a model:
# every panel is the recorded replay and says so on a RECORDED REPLAY chip.
#
#   tools/record_integration_clips.sh                       all three games
#   tools/record_integration_clips.sh tps-demo              one game
#   SKIP_SETUP=1 tools/record_integration_clips.sh          reuse the existing clones as they are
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
mkdir -p video/integrations docs/shots "$WORK"
LIMIT=(systemd-run --user --scope --quiet -p CPUQuota=400% -p MemoryMax=5G nice -n 10)
"${LIMIT[@]}" true 2>/dev/null || LIMIT=(nice -n 10)
trap 'rm -rf "$WORK"' EXIT

for game in "${GAMES[@]}"; do
	echo "== $game"
	dest="$GAMES_ROOT/$game"
	[[ "${SKIP_SETUP:-}" == 1 ]] || tools/games/setup.sh "$game"
	timeout 600 "${LIMIT[@]}" "$GODOT" --headless --audio-driver Dummy --path "$dest" --import > "$WORK/$game-import.log" 2>&1 || true
	frames="$WORK/$game"
	rm -rf "$frames"; mkdir -p "$frames"
	OPENUI_DEMO=1 \
	OPENUI_SHOT_BEFORE="$ROOT/docs/shots/game-$game-before.png" \
	OPENUI_SHOT_AFTER="$ROOT/docs/shots/game-$game-after.png" \
	timeout 300 xvfb-run -a -s "-screen 0 1280x720x24" "${LIMIT[@]}" "$GODOT" --path "$dest" \
		--audio-driver Dummy --rendering-method forward_plus --resolution 1280x720 --fixed-fps 30 \
		--quit-after 600 --write-movie "$frames/frame.png" > "$WORK/$game-movie.log" 2>&1 || true
	if grep -E "SCRIPT ERROR|Parse Error" "$WORK/$game-movie.log" | grep -v "addons/dialogic"; then
		echo "script errors while recording $game (log: $WORK/$game-movie.log)" >&2
	fi
	count=$(find "$frames" -name 'frame*.png' | wc -l)
	[[ "$count" -gt 0 ]] || { echo "no frames recorded for $game" >&2; cat "$WORK/$game-movie.log" >&2; exit 1; }
	nice -n 10 ffmpeg -loglevel error -y -framerate 30 -i "$frames/frame%08d.png" \
		-vf "scale=1280:720:flags=lanczos,format=yuv420p" -c:v libx264 -preset slow -crf 17 -movflags +faststart \
		"video/integrations/$game.mp4"
	printf '%s: %d frames, %.2f s -> video/integrations/%s.mp4\n' "$game" "$count" "$(echo "$count / 30" | bc -l)" "$game"
	rm -rf "$frames"
done

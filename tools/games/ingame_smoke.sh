#!/usr/bin/env bash
# Smoke test for the in-game renderers: in each game clone, the integration streams its hand-authored
# world answer (OpenUISceneRenderer) in small chunks and checks that the game objects it leaves match a
# one-shot parse. Runs the real game scene headless with OPENUI_INGAME_TEST=1; passes on the
# "OPENUI_INGAME_TEST PASS" line, exit 0 and no SCRIPT ERROR.
#
#   tools/games/ingame_smoke.sh                     all three games (copies this checkout's addon and
#                                                   integration files into the clones first, like SYNC=1)
#   tools/games/ingame_smoke.sh tps-demo            one game
#   NO_SYNC=1 tools/games/ingame_smoke.sh ...       use the clones as they are
# The clones must exist (tools/games/setup.sh <game>).
set -uo pipefail
cd "$(dirname "$0")/../.."
source tools/env.sh
GAMES_ROOT="/home/kizil/Desktop/hackathon/burnthechat/games"
GAMES=("$@")
[[ ${#GAMES[@]} -gt 0 ]] || GAMES=(Starter-Kit-City-Builder tps-demo godot-open-rpg)
LOG="$(mktemp -d /tmp/openui_ingame_smoke.XXXXXX)"
trap 'rm -rf "$LOG"' EXIT
failed=0
for game in "${GAMES[@]}"; do
	dest="$GAMES_ROOT/$game"
	[[ -d "$dest/.git" ]] || { echo "FAIL $game: no clone at $dest (run tools/games/setup.sh $game)"; failed=1; continue; }
	if [[ "${NO_SYNC:-}" != 1 ]]; then
		rm -rf "$dest/addons/openui"
		cp -R addons/openui "$dest/addons/openui"
		cp examples/integrations/demo_director.gd examples/integrations/stream_caption.gd examples/integrations/*.gd.uid "$dest/examples/integrations/"
		for f in examples/integrations/"$game"/*; do
			case "$f" in *.md|*.patch) ;; *) cp -R "$f" "$dest/examples/integrations/$game/" ;; esac
		done
	fi
	timeout 600 nice -n 10 "$GODOT" --headless --audio-driver Dummy --path "$dest" --import > "$LOG/$game-import.log" 2>&1 || true
	OPENUI_INGAME_TEST=1 timeout 300 nice -n 10 "$GODOT" --headless --audio-driver Dummy --path "$dest" > "$LOG/$game.log" 2>&1
	code=$?
	line="$(grep -m1 "OPENUI_INGAME_TEST" "$LOG/$game.log")"
	errors="$(grep -E "SCRIPT ERROR|Parse Error" "$LOG/$game.log" | grep -v "addons/dialogic" | head -5)"
	if [[ $code -eq 0 && "$line" == *PASS* && -z "$errors" ]]; then
		echo "PASS $game: ${line#*PASS }"
	else
		echo "FAIL $game (exit $code): ${line:-no result line}"
		[[ -z "$errors" ]] || echo "$errors"
		tail -15 "$LOG/$game.log"
		failed=1
	fi
done
exit $failed

#!/usr/bin/env bash
# Rebuilds docs/hero.gif from PNG frames captured by Godot Movie Maker (tools/capture_hero.gd).
# Each theme segment (dungeon, paper, sci-fi) gets its own palette, so no theme's
# colours are squeezed into another's; size is kept under 6 MB by width and frame rate.
# Before encoding, tools/gif_settle.py holds pixels that only shimmer (candle flicker, scan lines)
# still, so the encoder only pays for what really moves.
# The sci-fi ending plays HOLD_LIVE seconds after its Y (the scan transition has landed by then),
# then holds its last frame still for HOLD_STILL seconds.
# Env: WIDTH (default 960); frame rates BUILD_FPS (6, the fast-forwarded dungeon build-up), FPS (10,
# the paper fold) and HOLD_FPS (8, sci-fi); COLORS (128 per theme); START (0.2 s); SETTLE (22, the
# change a pixel needs to be redrawn, 0-255) and PAPER_SETTLE (14: a faint trail shows on paper);
# HOLD_LIVE (1.9 s), HOLD_STILL (0.6 s); KEEP_FRAMES=1 keeps the PNG frames.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/tools/env.sh"
WIDTH="${WIDTH:-960}"
FPS="${FPS:-10}"
BUILD_FPS="${BUILD_FPS:-6}"
HOLD_FPS="${HOLD_FPS:-8}"
COLORS="${COLORS:-128}"
SETTLE="${SETTLE:-22}"
PAPER_SETTLE="${PAPER_SETTLE:-14}"
HOLD_LIVE="${HOLD_LIVE:-1.9}"
HOLD_STILL="${HOLD_STILL:-0.6}"

FRAME_DIR="$(mktemp -d /tmp/openui-hero.XXXXXX)"
cleanup() {
	if [[ "${KEEP_FRAMES:-0}" == 1 ]]; then echo "frames: $FRAME_DIR"; else rm -rf "$FRAME_DIR"; fi
}
trap cleanup EXIT

cd "$ROOT"
xvfb-run -a -s "-screen 0 1280x720x24" nice -n 10 "$GODOT" \
	--path . --audio-driver Dummy --rendering-method forward_plus --fixed-fps 30 --resolution 1280x720 \
	--write-movie "$FRAME_DIR/frame.png" -s tools/capture_hero.gd 2>&1 | tee "$FRAME_DIR/log.txt" | grep -E "^HERO_MARK|ERROR: Y selected" || true

# movie seconds at which Y was pressed (the capture prints "HERO_MARK <theme> <seconds>")
S1="$(awk '/^HERO_MARK paper/ {print $3}' "$FRAME_DIR/log.txt")"
S2="$(awk '/^HERO_MARK scifi/ {print $3}' "$FRAME_DIR/log.txt")"
if [[ -z "$S1" || -z "$S2" ]]; then
	echo "capture did not reach both theme switches" >&2
	exit 1
fi
# open on the empty table, just before the first chunk arrives
START="${START:-0.2}"
encode() { # part start end fps settle [seconds to hold the last frame]
	local dir="$FRAME_DIR/part$1"
	mkdir -p "$dir"
	nice -n 10 ffmpeg -v error -y -framerate 30 -i "$FRAME_DIR/frame%08d.png" -vf \
		"trim=start=$2:end=$3,setpts=PTS-STARTPTS,fps=$4,scale=$WIDTH:-1:flags=lanczos" "$dir/%05d.png"
	nice -n 10 python3 -I tools/gif_settle.py "$5" "$dir"
	nice -n 10 ffmpeg -v error -y -framerate "$4" -i "$dir/%05d.png" -filter_complex \
		"[0]${6:+tpad=stop_mode=clone:stop_duration=$6,}split[a][b];[a]palettegen=max_colors=$COLORS:stats_mode=full[p];[b][p]paletteuse=dither=none:diff_mode=rectangle" \
		"$FRAME_DIR/part$1.gif"
}
encode 1 "$START" "$S1" "$BUILD_FPS" "$SETTLE"
encode 2 "$S1" "$S2" "$FPS" "$PAPER_SETTLE"
encode 3 "$S2" "$(awk -v a="$S2" -v b="$HOLD_LIVE" 'BEGIN {print a + b}')" "$HOLD_FPS" "$SETTLE" "$HOLD_STILL"
# one GIF per theme keeps ffmpeg's frame diffing; the join gives each part its own palette
python3 -I tools/gif_concat.py docs/hero.gif "$FRAME_DIR/part1.gif" "$FRAME_DIR/part2.gif" "$FRAME_DIR/part3.gif"

SIZE="$(stat -c %s docs/hero.gif)"
if (( SIZE > 6000000 )); then
	echo "hero GIF is over 6 MB: $SIZE bytes (try a smaller WIDTH or FPS)" >&2
	exit 1
fi
echo "docs/hero.gif: $SIZE bytes, switches at ${S1}s and ${S2}s; frames kept only with KEEP_FRAMES=1"

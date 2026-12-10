#!/usr/bin/env bash
# Rebuilds docs/hero.gif from PNG frames captured by Godot Movie Maker (tools/capture_hero.gd).
# Each theme segment (paper, sci-fi, dungeon) gets its own 256-colour palette, so no theme's
# colours are squeezed into another's; size is kept under 5 MB by width and frame rate.
# Env: WIDTH (default 704, the widest that stays under 5 MB), FPS (default 10), START (default 1.0 s),
# KEEP_FRAMES=1 keeps the PNG frames.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/tools/env.sh"
WIDTH="${WIDTH:-704}"
FPS="${FPS:-10}"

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
S1="$(awk '/^HERO_MARK scifi/ {print $3}' "$FRAME_DIR/log.txt")"
S2="$(awk '/^HERO_MARK dungeon/ {print $3}' "$FRAME_DIR/log.txt")"
if [[ -z "$S1" || -z "$S2" ]]; then
	echo "capture did not reach both theme switches" >&2
	exit 1
fi
# open on the "storyteller is writing" slip, just before the first chunk arrives
START="${START:-1.0}"
encode() { # part start end
	nice -n 10 ffmpeg -v error -y -framerate 30 -i "$FRAME_DIR/frame%08d.png" -filter_complex \
		"[0]trim=start=$2:end=$3,setpts=PTS-STARTPTS,fps=$FPS,scale=$WIDTH:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=256:stats_mode=full[p];[b][p]paletteuse=dither=none:diff_mode=rectangle" \
		"$FRAME_DIR/part$1.gif"
}
encode 1 "$START" "$S1"
encode 2 "$S1" "$S2"
encode 3 "$S2" 999
# one GIF per theme keeps ffmpeg's frame diffing; the join gives each part its own palette
python3 -I tools/gif_concat.py docs/hero.gif "$FRAME_DIR/part1.gif" "$FRAME_DIR/part2.gif" "$FRAME_DIR/part3.gif"

SIZE="$(stat -c %s docs/hero.gif)"
if (( SIZE > 5000000 )); then
	echo "hero GIF is over 5 MB: $SIZE bytes (try a smaller WIDTH or FPS)" >&2
	exit 1
fi
echo "docs/hero.gif: $SIZE bytes, switches at ${S1}s and ${S2}s; frames kept only with KEEP_FRAMES=1"

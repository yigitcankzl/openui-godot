#!/usr/bin/env bash
# Rebuilds docs/hero.gif from PNG frames captured by Godot Movie Maker.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/tools/env.sh"

FRAME_DIR="$(mktemp -d /tmp/openui-hero.XXXXXX)"
cleanup() {
	if [[ "${KEEP_FRAMES:-0}" == 1 ]]; then echo "frames: $FRAME_DIR"; else rm -rf "$FRAME_DIR"; fi
}
trap cleanup EXIT

cd "$ROOT"
xvfb-run -a -s "-screen 0 1280x720x24" nice -n 10 "$GODOT" \
	--path . --audio-driver Dummy --rendering-method forward_plus --fixed-fps 30 \
	--write-movie "$FRAME_DIR/frame.png" -s tools/capture_hero.gd

FILTER="fps=15,scale=960:-1:flags=lanczos"
# Equal paper/sci-fi/dungeon samples keep one long-lived global GIF palette from favouring paper.
nice -n 10 ffmpeg -v error -y -framerate 30 -i "$FRAME_DIR/frame%08d.png" \
	-vf "select='eq(n,105)+eq(n,170)+eq(n,250)',scale=960:-1:flags=lanczos,tile=3x1,palettegen=max_colors=14:stats_mode=full" \
	"$FRAME_DIR/palette.png"
nice -n 10 ffmpeg -v error -y -framerate 30 -ss 0.2 -t 8.2 -i "$FRAME_DIR/frame%08d.png" -i "$FRAME_DIR/palette.png" \
	-lavfi "$FILTER [frames]; [frames][1:v] paletteuse=dither=none:diff_mode=rectangle" \
	-loop 0 docs/hero.gif

SIZE="$(stat -c %s docs/hero.gif)"
if (( SIZE > 4000000 )); then
	echo "hero GIF is over 4 MB: $SIZE bytes" >&2
	exit 1
fi
echo "docs/hero.gif: $SIZE bytes; frames kept only with KEEP_FRAMES=1"

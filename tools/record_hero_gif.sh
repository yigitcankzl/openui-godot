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

FILTER="setpts=0.86*PTS,fps=12,scale=800:-1:flags=lanczos"
# Keep the full cross-theme palette; size comes from a shorter cut, fewer frames and 800 px width.
nice -n 10 ffmpeg -v error -y -framerate 30 -ss 1.2 -i "$FRAME_DIR/frame%08d.png" \
	-filter_complex "$FILTER,split[a][b];[a]palettegen=max_colors=256:stats_mode=diff[p];[b][p]paletteuse=dither=none:diff_mode=rectangle" \
	-loop 0 docs/hero.gif

SIZE="$(stat -c %s docs/hero.gif)"
if (( SIZE > 5000000 )); then
	echo "hero GIF is over 5 MB: $SIZE bytes" >&2
	exit 1
fi
echo "docs/hero.gif: $SIZE bytes; frames kept only with KEEP_FRAMES=1"

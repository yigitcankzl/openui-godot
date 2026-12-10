#!/usr/bin/env bash
# Rebuilds docs/panel.gif from PNG frames captured by Godot Movie Maker (tools/capture_panel.gd):
# the Live 2D example streaming its recorded sales answer into Control nodes beside the X-ray.
# Env: WIDTH (default 1280), FPS (default 12), START (default 0.5 s), KEEP_FRAMES=1 keeps the PNG frames.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/tools/env.sh"
WIDTH="${WIDTH:-1280}"
FPS="${FPS:-12}"
START="${START:-0.5}"

FRAME_DIR="$(mktemp -d /tmp/openui-panel.XXXXXX)"
cleanup() {
	if [[ "${KEEP_FRAMES:-0}" == 1 ]]; then echo "frames: $FRAME_DIR"; else rm -rf "$FRAME_DIR"; fi
}
trap cleanup EXIT

cd "$ROOT"
xvfb-run -a -s "-screen 0 1600x900x24" nice -n 10 "$GODOT" \
	--path . --audio-driver Dummy --fixed-fps 30 --resolution 1600x900 \
	--write-movie "$FRAME_DIR/frame.png" -s tools/capture_panel.gd 2>&1 | tee "$FRAME_DIR/log.txt" | grep -E "^PANEL_|ERROR" || true
grep -q "^PANEL_STATEMENTS" "$FRAME_DIR/log.txt" || { echo "capture did not finish the stream" >&2; exit 1; }

# START skips the frames drawn before the scene is in the tree (Movie Maker's first frame is black)
nice -n 10 ffmpeg -v error -y -framerate 30 -i "$FRAME_DIR/frame%08d.png" -filter_complex \
	"[0]trim=start=$START,setpts=PTS-STARTPTS,fps=$FPS,scale=$WIDTH:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=256:stats_mode=full[p];[b][p]paletteuse=dither=none:diff_mode=rectangle" \
	docs/panel.gif

SIZE="$(stat -c %s docs/panel.gif)"
if (( SIZE > 2000000 )); then
	echo "panel GIF is over 2 MB: $SIZE bytes (try a smaller WIDTH or FPS)" >&2
	exit 1
fi
echo "docs/panel.gif: $SIZE bytes; frames kept only with KEEP_FRAMES=1"

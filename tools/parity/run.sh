#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"
source tools/env.sh

WEB_DIR="tools/parity/web"
mkdir -p docs/parity
npm ci --prefix "$WEB_DIR" --no-audit --no-fund
npm run build --prefix "$WEB_DIR"

for program in tools/parity/programs/*.oui; do
	name="$(basename "$program" .oui)"
	printf 'Rendering %s\n' "$name"
	node "$WEB_DIR/render.mjs" "$ROOT_DIR/$program" "/tmp/openui-parity-react-$name.png"
	nice -n 10 xvfb-run -a -s "-screen 0 1920x1080x24" "$GODOT" --path . \
		-s tools/parity/godot_shot.gd -- "$program" "/tmp/openui-parity-godot-$name.png"
	ffmpeg -y -loglevel error \
		-i "/tmp/openui-parity-react-$name.png" \
		-i "/tmp/openui-parity-godot-$name.png" \
		-filter_complex "[0:v]drawbox=x=12:y=10:w=182:h=28:color=black@0.68:t=fill,drawtext=fontfile=/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf:text='React (official)':fontcolor=white:fontsize=16:x=22:y=16[left];[1:v]drawbox=x=12:y=10:w=150:h=28:color=black@0.68:t=fill,drawtext=fontfile=/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf:text='Godot (this)':fontcolor=white:fontsize=16:x=22:y=16[right];[left][right]hstack=inputs=2" \
		-frames:v 1 "docs/parity/$name.png"
done

ffmpeg -y -loglevel error \
	-i docs/parity/card-grid.png \
	-i docs/parity/charts.png \
	-i docs/parity/form-validation.png \
	-i docs/parity/markdown-styles.png \
	-i docs/parity/tabs-table.png \
	-i docs/parity/live-workout.png \
	-filter_complex "[0:v]scale=640:200[a];[1:v]scale=640:200[b];[2:v]scale=640:200[c];[3:v]scale=640:200[d];[4:v]scale=640:200[e];[5:v]scale=640:200[f];[a][b][c]hstack=inputs=3[top];[d][e][f]hstack=inputs=3[bottom];[top][bottom]vstack=inputs=2" \
	-frames:v 1 docs/parity/parity-grid.png

printf 'Wrote %s\n' docs/parity/parity-grid.png

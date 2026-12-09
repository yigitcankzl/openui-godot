#!/usr/bin/env bash
# docs/shots/edit-strip.png: before / after of the Ask patch, side by side.
set -euo pipefail
cd "$(dirname "$0")/.."
F=/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf
DT="fontfile=$F:fontcolor=white:fontsize=17:box=1:boxcolor=0x1c140cd0:boxborderw=6:x=14:y=h-26"
ffmpeg -v error -y -i docs/shots/edit-ingame-panel.png -i docs/shots/edit-ask-patch.png -filter_complex \
"[0]scale=640:360,drawtext=$DT:text='Before - hp 8/8'[a];[1]scale=640:360,drawtext=$DT:text='After Ask make Ashbone stronger - hp 14/14'[b];[a][b]hstack=inputs=2" \
-frames:v 1 docs/shots/edit-strip.png

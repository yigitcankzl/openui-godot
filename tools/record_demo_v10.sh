#!/usr/bin/env bash
# Records the demo video v10b: video/demo-v10b.mp4 (about 63 s, 1920x1080 30 fps, H.264 + AAC) and
# video/x-clip-v10b.mp4 (12 s). v10 tells the v9 story in the grammar of a calm product film: deep
# navy background with a Godot-blue glow, one thing on screen, words that resolve out of a blur, the request
# typed in a floating pill that grows into the game window, spring entrances, slow camera pushes
# and cross-blurs instead of cuts. Music only; no captions. docs/VIDEO.md (v10) has the shot list.
#
# The motion is a Remotion composition (tools/demo_v10, React; Remotion is free for individuals).
# It is installed and rendered under $WORK, never inside the repo. Every game shot is a native
# 1920x1080 render from replays (the v9 steps) and is only ever shown at or below 1:1.
#
#   tools/record_demo_v10.sh                       every step; needs network once for npm
#   STEPS="render mix" tools/record_demo_v10.sh    re-render the motion over existing footage
#
# Steps:
#   footage   tools/record_demo_v9.sh take worlds menus editor (Movie Maker, 1920x1080, UI at 1.5x)
#             and the three integration clips (tools/record_integration_clips.sh, 1920x1080)
#   prep      footage -> $WORK/remotion/public (H.264 crf 12, no sound), Geist fonts, props.json
#             with the marks read from the logs
#   install   tools/demo_v10 -> $WORK/remotion, npm install (pinned versions)
#   render    remotion render: demo and xclip (headless Chromium renders frames offline; nothing
#             is played on the speakers)
#   music     tools/make_music_bed.py ... warm (C major, 92 BPM)
#   mix       the bed under the picture at -16 LUFS -> demo-v10b.mp4, x-clip-v10b.mp4
set -euo pipefail
cd "$(dirname "$0")/.."
source tools/env.sh
WORK="${WORK:-/tmp/openui_demo_v10}"
STEPS="${STEPS:-footage prep install render music mix}"
FOOT="$WORK/footage"
R="$WORK/remotion"
mkdir -p "$WORK" video
LIMIT=(systemd-run --user --scope --quiet -p CPUQuota=400% -p MemoryMax=5G nice -n 10)
systemd-run --user --scope --quiet true 2>/dev/null || LIMIT=(nice -n 10)
step() { [[ " $STEPS " == *" $1 "* ]]; }
mark() { grep -oE "V4_MARK $2 [0-9.]+" "$1" | tail -1 | awk '{print $3}'; }

if step footage; then
	echo "== footage"
	WORK="$FOOT" STEPS="take worlds menus editor" tools/record_demo_v9.sh
	# the clones keep the addon and integration files they were last synced with (SYNC=1 copies
	# this checkout's addons/openui into them; see tools/record_integration_clips.sh)
	SKIP_SETUP=1 RES=1920x1080 LEAD=1.2 SHOTS=0 OUT="$FOOT/games" WORK="$FOOT/games-tmp" UI_SCALE=1.5 \
		tools/record_integration_clips.sh Starter-Kit-City-Builder
	SKIP_SETUP=1 RES=1920x1080 LEAD=1.2 SHOTS=0 OUT="$FOOT/games" WORK="$FOOT/games-tmp" \
		tools/record_integration_clips.sh tps-demo godot-open-rpg
fi

if step prep; then
	echo "== prep"
	mkdir -p "$R/public/fonts"
	enc() { "${LIMIT[@]}" ffmpeg -v error -y -i "$1" -an -c:v libx264 -preset slow -crf 12 -g 15 -pix_fmt yuv420p -r 30 "$R/public/$2"; }
	enc "$FOOT/take.avi" take.mp4
	enc "$FOOT/worlds.avi" worlds.mp4
	enc "$FOOT/menus.avi" menus.mp4
	enc "$FOOT/editor.mp4" editor.mp4
	enc "$FOOT/games/Starter-Kit-City-Builder.mp4" city.mp4
	enc "$FOOT/games/tps-demo.mp4" tps.mp4
	enc "$FOOT/games/godot-open-rpg.mp4" rpg.mp4
	TL="$FOOT/take.log"; WL="$FOOT/worlds.log"; ML="$FOOT/menus.log"
	FIRST="$(grep -oE 'V9_FIRST_OBJECT [0-9.]+' "$TL" | tail -1 | awk '{print $2}')"
	python3 - "$R/public/props.json" <<-EOF
		import json, sys
		marks = {
		    "request": "Two skeleton knights guard a stone bridge by a campfire and a ruined tower. Roll to strike.",
		    "model": "qwen3-next-80b-instruct",
		    "firstObject": float("${FIRST:-2.7}"),
		    "ask": $(mark "$TL" ask), "done": $(mark "$TL" stream_done), "swap": $(mark "$TL" model_swapped), "baked": $(mark "$TL" baked),
		    "yPaper": $(mark "$WL" y_paper), "yScifi": $(mark "$WL" y_scifi),
		    "shop": $(mark "$ML" shop), "buy": $(mark "$ML" buy), "yMenus": $(mark "$ML" y_menus),
		    "city": float("${CITY_START:-0.8}"), "tps": float("${TPS_START:-0.9}"), "rpg": float("${RPG_START:-0.9}"),
		    "editor": float("${EDITOR_START:-0.4}"),
		}
		json.dump({"marks": marks}, open(sys.argv[1], "w"), indent=1)
		print(marks)
	EOF
fi

if step install; then
	echo "== install"
	mkdir -p "$R"
	rm -rf "$R/src"
	cp -R tools/demo_v10/src "$R/src"
	cp tools/demo_v10/package.json "$R/package.json"
	[[ -d "$R/node_modules/remotion" ]] || (cd "$R" && nice npm install --no-audit --no-fund)
	G="$R/node_modules/geist/dist/fonts"
	cp "$G"/geist-sans/Geist-{Regular,Medium,SemiBold}.woff2 "$G"/geist-mono/GeistMono-{Regular,Medium}.woff2 "$R/public/fonts/"
fi

if step render; then
	echo "== render"
	rm -rf "$R/src" && cp -R tools/demo_v10/src "$R/src"
	for comp in ${COMPS:-demo xclip}; do
		(cd "$R" && "${LIMIT[@]}" npx remotion render src/index.ts "$comp" "$WORK/$comp.mp4" \
			--props public/props.json --codec h264 --crf 14 --x264-preset slow --pixel-format yuv420p \
			--muted --concurrency "${CONCURRENCY:-2}" --offthreadvideo-cache-size-in-bytes 400000000 \
			--offthreadvideo-video-threads 2 ${FRAMES:+--frames "$FRAMES"} --log error)
	done
fi

if step music; then
	echo "== music"
	"${LIMIT[@]}" python3 tools/make_music_bed.py "$WORK/bed.wav" 70 warm
fi

if step mix; then
	echo "== mix"
	for pair in "demo demo-v10b" "xclip x-clip-v10b"; do
		set -- $pair
		D="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$WORK/$1.mp4")"
		"${LIMIT[@]}" ffmpeg -v error -y -i "$WORK/$1.mp4" -i "$WORK/bed.wav" -filter_complex "
			[1:a]atrim=0:$D,asetpts=PTS-STARTPTS,lowpass=f=5200,loudnorm=I=-16:TP=-1.5:LRA=7,alimiter=limit=0.85:level=false,
			afade=t=in:d=0.6,afade=t=out:st=$(python3 -c "print(max(0, $D - 1.6))"):d=1.6[a]" \
			-map 0:v -map '[a]' -c:v copy -c:a aac -b:a 192k -ar 48000 -shortest -movflags +faststart "video/$2.mp4"
		echo "--- video/$2.mp4 ($(stat -c %s "video/$2.mp4") bytes)"
		ffprobe -v error -show_entries format=duration -show_entries stream=codec_name,width,height,r_frame_rate -of csv=p=0 "video/$2.mp4" | tr '\n' ' '; echo
		ffmpeg -nostats -i "video/$2.mp4" -af ebur128=peak=true -f null - 2>&1 | grep -E '^\s+(I|Peak):' | tr -s ' ' | tr '\n' ' '; echo
	done
fi

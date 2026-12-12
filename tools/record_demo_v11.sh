#!/usr/bin/env bash
# Records the demo video v11: video/demo-v11-final2.mp4 (about 64 s, 1920x1080 30 fps, H.264 + AAC) and
# video/x-clip-v11-final2.mp4 (12 s). v11 keeps the v10 look (deep navy, Godot-blue glow, words that
# resolve out of a blur, floating cards, cross-blurs) and the v10c game music, and re-cuts the
# story: a cold open on the settled dungeon -> paper -> sci-fi flip under "OpenUI Lang -> native
# Godot nodes", the player's request, the build, Y, menus, a Playground beat (the upstream
# default-library KPI sample streams into native Controls, Y to sci-fi glass), three games with
# their OpenUI Lang beside them, the baked scene in the editor, an end card with the numbers.
# docs/VIDEO.md (v11) has the shot list.
#
# The motion is a Remotion composition (tools/demo_v11, React; Remotion is free for individuals).
# It is installed and rendered under $WORK, never inside the repo. Every game shot is a native
# 1920x1080 render from replays.
#
#   tools/record_demo_v11.sh                       every step; needs network once for npm
#   STEPS="render music mix" tools/record_demo_v11.sh    re-render the motion over existing footage
#
# Steps:
#   footage   tools/record_demo_v9.sh take worlds menus editor (Movie Maker, 1920x1080, UI at 1.5x),
#             the Playground (tools/demo_v11_playground.gd, same settings) and the three
#             in-game world clips (tools/record_integration_clips.sh BEAT=world, 1920x1080)
#   prep      footage -> $WORK/remotion/public (H.264 crf 12, no sound), props.json with the marks
#             read from the logs
#   install   tools/demo_v11 -> $WORK/remotion, npm install (pinned versions), Geist fonts
#   render    remotion render: demo and xclip (headless Chromium renders frames offline; nothing
#             is played on the speakers)
#   music     tools/make_music_bed.py ... game: the v10c track, cut to the v11 picture
#   mix       the music under the picture at -14.5 LUFS -> demo-v11-final2.mp4, x-clip-v11-final2.mp4;
#             with VO_DIR set, the voice-over over the ducked music -> demo-v11-vo.mp4, x-clip-v11-vo.mp4
set -euo pipefail
cd "$(dirname "$0")/.."
source tools/env.sh
WORK="${WORK:-/tmp/openui_demo_v11}"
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
	# the in-game beat: each game builds its own objects from a hand-authored OpenUI Lang answer
	# (OpenUISceneRenderer); SYNC=1 copies this checkout's addon and integration files into the clones
	SKIP_SETUP=1 SYNC=1 BEAT=world RES=1920x1080 LEAD=0.6 SHOTS=0 OUT="$FOOT/games" WORK="$FOOT/games-tmp" UI_SCALE=1.5 \
		tools/record_integration_clips.sh Starter-Kit-City-Builder
	SKIP_SETUP=1 SYNC=1 BEAT=world RES=1920x1080 LEAD=0.6 SHOTS=0 OUT="$FOOT/games" WORK="$FOOT/games-tmp" \
		tools/record_integration_clips.sh godot-open-rpg tps-demo
	cp project.godot "$WORK/project.godot.bak"
	trap 'rm -f override.cfg; cp "$WORK/project.godot.bak" project.godot' EXIT
	printf '%s\n' '[display]' 'window/size/viewport_width=1920' 'window/size/viewport_height=1080' \
		'window/stretch/mode="canvas_items"' 'window/stretch/aspect="expand"' 'window/stretch/scale=1.5' > override.cfg
	xvfb-run -a -s "-screen 0 1920x1080x24" "${LIMIT[@]}" "$GODOT" --path . --audio-driver Dummy \
		--rendering-method forward_plus --fixed-fps 30 --resolution 1920x1080 \
		--write-movie "$FOOT/playground.avi" -s tools/demo_v11_playground.gd > "$FOOT/playground.log" 2>&1 || true
	rm -f override.cfg
	grep -q 'V11_THEME scifi' "$FOOT/playground.log" || { echo "the Playground take did not finish" >&2; exit 1; }
fi

if step prep; then
	echo "== prep"
	mkdir -p "$R/public/fonts"
	enc() { "${LIMIT[@]}" ffmpeg -v error -y -i "$1" -an -c:v libx264 -preset slow -crf 12 -g 15 -pix_fmt yuv420p -r 30 "$R/public/$2"; }
	enc "$FOOT/take.avi" take.mp4
	enc "$FOOT/worlds.avi" worlds.mp4
	enc "$FOOT/menus.avi" menus.mp4
	enc "$FOOT/editor.mp4" editor.mp4
	enc "$FOOT/games/Starter-Kit-City-Builder-world.mp4" city.mp4
	enc "$FOOT/games/tps-demo-world.mp4" tps.mp4
	enc "$FOOT/games/godot-open-rpg-world.mp4" rpg.mp4
	enc "$FOOT/playground.avi" playground.mp4
	TL="$FOOT/take.log"; WL="$FOOT/worlds.log"; ML="$FOOT/menus.log"; PL="$FOOT/playground.log"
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
		    "city": float("${CITY_START:-0.6}"), "tps": float("${TPS_START:-1.0}"), "rpg": float("${RPG_START:-1.4}"),
		    "editor": float("${EDITOR_START:-0.4}"),
		    "pgStream": $(mark "$PL" stream), "pgY": [$(mark "$PL" y1), $(mark "$PL" y2), $(mark "$PL" y3)], "pgScifi": $(mark "$PL" scifi),
		}
		json.dump({"marks": marks}, open(sys.argv[1], "w"), indent=1)
		print(marks)
	EOF
fi

if step install; then
	echo "== install"
	mkdir -p "$R"
	rm -rf "$R/src"
	cp -R tools/demo_v11/src "$R/src"
	cp tools/demo_v11/package.json "$R/package.json"
	[[ -d "$R/node_modules/remotion" ]] || (cd "$R" && nice npm install --no-audit --no-fund)
	G="$R/node_modules/geist/dist/fonts"
	cp "$G"/geist-sans/Geist-{Regular,Medium,SemiBold}.woff2 "$G"/geist-mono/GeistMono-{Regular,Medium}.woff2 "$R/public/fonts/"
fi

if step render; then
	echo "== render"
	rm -rf "$R/src" && cp -R tools/demo_v11/src "$R/src"
	for comp in ${COMPS:-demo xclip}; do
		(cd "$R" && "${LIMIT[@]}" npx remotion render src/index.ts "$comp" "$WORK/$comp.mp4" \
			--props public/props.json --codec h264 --crf 14 --x264-preset slow --pixel-format yuv420p \
			--muted --concurrency "${CONCURRENCY:-2}" --offthreadvideo-cache-size-in-bytes 400000000 \
			--offthreadvideo-video-threads 2 ${FRAMES:+--frames "$FRAMES"} --log error)
	done
fi

# The music is cut to the picture: section starts, keycap presses and card swipes in seconds,
# computed from the composition's own timeline (tools/demo_v11/src/timeline.ts, cues()) and the
# marks in props.json; esbuild (a Remotion dependency) bundles it for Node.
cue() { python3 -c "import json,sys; print(json.load(open('$R/public/cues.json'))[sys.argv[1]])" "$1"; }

if step music; then
	echo "== music"
	rm -rf "$R/src" && cp -R tools/demo_v11/src "$R/src"
	(cd "$R" && npx esbuild src/cues.ts --bundle --platform=node --log-level=error --outfile="$WORK/cues.js")
	node "$WORK/cues.js" "$R/public/props.json" > "$R/public/cues.json"
	cat "$R/public/cues.json"
	"${LIMIT[@]}" python3 tools/make_music_bed.py "$WORK/music-demo.wav" "$(cue demoSeconds)" game "$(cue demoSections)" "$(cue demoAccents)" "$(cue demoWhooshes)"
	"${LIMIT[@]}" python3 tools/make_music_bed.py "$WORK/music-xclip.wav" "$(cue xclipSeconds)" game "$(cue xclipSections)" "$(cue xclipAccents)" "$(cue xclipWhooshes)"
fi

# Voice-over (VO_DIR=<folder with vo2/<key>.wav>, levelled by openai-fm/level.sh): each line starts
# about 0.3 s into its beat (T in timeline.ts) and ends before the next; the music ducks 7 dB under
# it (tools/mix_vo.py). Without VO_DIR the mix is music only.
VO_DEMO="l1@0.3 l2@5.2 l3@17.6 l4@26.6 l5@32.1 l6@40.8 l7@52.0 l8a@59.6 l8b@61.7"
VO_XCLIP="${VO_XCLIP-l1@0.3}"

if step mix; then
	echo "== mix"
	lufs() { ffmpeg -nostats -i "$1" -af ebur128 -f null - 2>&1 | grep -E '^\s+I:' | tail -1 | awk '{print $2}'; }
	SUFFIX="v11-final2"; [[ -n "${VO_DIR:-}" ]] && SUFFIX="v11-vo"
	for pair in "demo demo VO_DEMO" "xclip x-clip VO_XCLIP"; do
		set -- $pair
		# the picture: this run's render, else the v11 final cut (its video stream is copied unchanged)
		PIC="$WORK/$1.mp4"; [[ -f "$PIC" ]] || PIC="video/$2-v11-final2.mp4"
		BED="$WORK/music-$1.wav"
		if [[ -n "${VO_DIR:-}" ]]; then
			python3 tools/mix_vo.py "$BED" "$VO_DIR/vo2" "$WORK/vo-$1.wav" ${!3}
			BED="$WORK/vo-$1.wav"
		fi
		OUTV="video/$2-$SUFFIX.mp4"
		D="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$PIC")"
		GAIN="$(python3 -c "print(round(-14.5 - $(lufs "$BED"), 2))")"
		"${LIMIT[@]}" ffmpeg -v error -y -i "$PIC" -i "$BED" -filter_complex "
			[1:a]atrim=0:$D,asetpts=PTS-STARTPTS,volume=${GAIN}dB,alimiter=limit=0.84:level=false,
			afade=t=out:st=$(python3 -c "print(max(0, $D - 0.8))"):d=0.8[a]" \
			-map 0:v -map '[a]' -c:v copy -c:a aac -b:a 192k -ar 48000 -shortest -movflags +faststart "$OUTV"
		echo "--- $OUTV ($(stat -c %s "$OUTV") bytes)"
		ffprobe -v error -show_entries format=duration -show_entries stream=codec_name,width,height,r_frame_rate -of csv=p=0 "$OUTV" | tr '\n' ' '; echo
		ffmpeg -nostats -i "$OUTV" -af ebur128=peak=true -f null - 2>&1 | grep -E '^\s+(I|Peak):' | tr -s ' ' | tr '\n' ' '; echo
	done
fi

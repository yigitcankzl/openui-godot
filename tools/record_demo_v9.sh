#!/usr/bin/env bash
# Records the demo video v9: video/demo-v9.mp4 (63 s, 1920x1080 30 fps, H.264 + AAC),
# video/demo-v9-novo.mp4 (music and game sound, no voice) and video/x-clip-v9.mp4 (12 s).
# Every game shot is rendered natively at 1920x1080 from replays; no model is called and no 720p
# footage is scaled up. No caption strips: the voice-over and YouTube subtitles carry the words.
# docs/VIDEO.md (v9) has the shot list.
#
#   tools/record_demo_v9.sh                                     every step but vo
#   VO_DIR=<folder with vo2/> STEPS=vo tools/record_demo_v9.sh  the voice-over over demo-v9-novo.mp4
#
# Steps:
#   take      demo_v9.gd part=main7: the v7 request typed and sent, the committed live recording
#             replayed with its recorded arrival times, rolls, inspector edits, Bake (writes
#             baked/part_inspector_dungeon.tscn), Y. Chip: REPLAY of a live answer
#   worlds    demo_v9.gd part=worlds (HUD on: the Y moment) and part=worlds clean=1 (triptych)
#   menus     demo_v9.gd part=menus: B shop, Buy, Y, C (chip PREVIEW · hand-authored program)
#   games     tools/record_integration_clips.sh at 1920x1080 with a 1.2 s lead-in, into $WORK/games
#   editor    the baked .tscn in a real Godot editor at 1920x1080 on its own Xvfb display
#   cards     tools/make_v9_cards.py
#   music     the generated music bed (tools/make_music_bed.py)
#   assemble  one file per segment in $WORK/seg, the picture, the X clip picture
#   mix       game sound + bed -> demo-v9-novo.mp4 (copied to demo-v9.mp4) and x-clip-v9.mp4
#   vo        (not in the default STEPS) the voice-over lines over demo-v9-novo.mp4 -> demo-v9.mp4
#
# The game renders draw a 1920x1080 frame with the 2D UI at 1.5x (stretch mode canvas_items,
# scale 1.5): the 3D is native 1080p and the UI keeps the proportions of the 720p design.
# Heavy steps run under systemd-run CPU/memory limits when available, always under nice. Nothing
# is played on the speakers: Godot runs with --audio-driver Dummy.
set -euo pipefail
cd "$(dirname "$0")/.."
source tools/env.sh
WORK="${WORK:-/tmp/openui_demo_v9}"
STEPS="${STEPS:-take worlds menus games editor cards music assemble mix}"
VO_DIR="${VO_DIR:-}"
BAKED="res://baked/part_inspector_dungeon.tscn"
# the editor at 1920x1080: y of the scene tree's first row (BakedWorld) and the row pitch
SCENE_ROW0_Y="${SCENE_ROW0_Y:-136}"
SCENE_ROW_H="${SCENE_ROW_H:-22}"
mkdir -p "$WORK/seg" video
LIMIT=(systemd-run --user --scope --quiet -p CPUQuota=400% -p MemoryMax=5G nice -n 10)
"${LIMIT[@]}" true 2>/dev/null || LIMIT=(nice -n 10)
step() { [[ " $STEPS " == *" $1 "* ]]; }
mark() { awk -v n="$2" '$1 == "V4_MARK" && $2 == n {print $3}' "$1"; }
calc() { printf %.3f "$(echo "$1" | bc -l)"; }

cp project.godot "$WORK/project.godot.bak"
trap 'rm -f override.cfg; cp "$WORK/project.godot.bak" project.godot' EXIT
movie() { # out.avi args...
	local out="$1"; shift
	printf '%s\n' '[display]' 'window/size/viewport_width=1920' 'window/size/viewport_height=1080' \
		'window/stretch/mode="canvas_items"' 'window/stretch/aspect="expand"' 'window/stretch/scale=1.5' > override.cfg
	xvfb-run -a -s "-screen 0 1920x1080x24" "${LIMIT[@]}" "$GODOT" --path . --audio-driver Dummy \
		--rendering-method forward_plus --fixed-fps 30 --resolution 1920x1080 \
		--write-movie "$out" -s tools/demo_v9.gd -- "$@" > "${out%.avi}.log" 2>&1 || true
	rm -f override.cfg
	grep -E '^V4_|^V8_|^V9_' "${out%.avi}.log" | tr '\n' ' ' || true
	echo
}

if step take; then
	echo "== take (replay)"
	rm -f baked/part_inspector_dungeon.tscn
	movie "$WORK/take.avi" part=main7 source=replay
	grep -q 'V4_BAKE_STATUS Baked' "$WORK/take.log" || { echo "the replayed take did not bake" >&2; exit 1; }
fi
if step worlds; then
	echo "== worlds"
	movie "$WORK/worlds.avi" part=worlds
	movie "$WORK/clean.avi" part=worlds clean=1 hold=7
	grep -q 'w_scifi_end' "$WORK/clean.log" || { echo "the clean worlds take did not finish" >&2; exit 1; }
fi
if step menus; then
	echo "== menus"
	movie "$WORK/menus.avi" part=menus
	grep -q "V8_BUY gold 120 -> 60, button 'Owned'" "$WORK/menus.log" || { echo "Buy did not go through" >&2; exit 1; }
fi
if step games; then
	echo "== games"
	# the city builder has no stretch settings of its own: its 2D (HUD and panel) is drawn at 1.5x,
	# the size it has in a 720p frame; the shooter and the RPG bring their own 1920x1080 UI
	SKIP_SETUP=1 SYNC=1 RES=1920x1080 LEAD=1.2 SHOTS=0 OUT="$WORK/games" WORK="$WORK/games-tmp" UI_SCALE=1.5 \
		tools/record_integration_clips.sh Starter-Kit-City-Builder
	SKIP_SETUP=1 SYNC=1 RES=1920x1080 LEAD=1.2 SHOTS=0 OUT="$WORK/games" WORK="$WORK/games-tmp" \
		tools/record_integration_clips.sh tps-demo godot-open-rpg
fi

if step editor; then
	echo "== editor capture"
	TSCN="baked/part_inspector_dungeon.tscn"
	[[ -f "$TSCN" ]] || { echo "no baked scene; run the take step" >&2; exit 1; }
	# Fold everything but the last enemy, as in record_demo_v7.sh: BakedWorld / Area_root /
	# Enemy_<id> / Model / Rig / <mini> / IdleLoop
	PARTS="$(grep -oE '^\[node name="[^"]+" type="[^"]+" parent="Area_root"' "$TSCN" | sed -E 's/.*name="([^"]+)".*/\1/')"
	SURVIVOR="$(grep '^Enemy_' <<< "$PARTS" | tail -1)"
	ROW="$(grep -nx "$SURVIVOR" <<< "$PARTS" | cut -d: -f1)"
	FOLDED='NodePath("Scenery")'
	while read -r p; do
		[[ "$p" == "$SURVIVOR" ]] && continue
		grep -q "parent=\"Area_root/$p\"" "$TSCN" && FOLDED+=", NodePath(\"Area_root/$p\")"
	done <<< "$PARTS"
	for c in Hitbox MiniBase Nameplate; do FOLDED+=", NodePath(\"Area_root/$SURVIVOR/$c\")"; done
	ROW_Y=$((SCENE_ROW0_Y + (2 + ROW) * SCENE_ROW_H))
	echo "editor: select $SURVIVOR (row $ROW, y $ROW_Y)"
	rm -f .godot/editor/editor_layout.cfg
	FOLDING=".godot/editor/part_inspector_dungeon.tscn-folding-$(printf '%s' "$BAKED" | md5sum | cut -d' ' -f1).cfg"
	mkdir -p .godot/editor
	printf '[folding]\n\nnode_unfolds=[]\nresource_unfolds=[]\nnodes_folded=[%s]\n' "$FOLDED" > "$FOLDING"
	DISP=93
	while [[ -e "/tmp/.X$DISP-lock" ]]; do DISP=$((DISP + 1)); done
	Xvfb ":$DISP" -screen 0 1920x1080x24 >/dev/null 2>&1 &
	XPID=$!
	sleep 2
	DISPLAY=":$DISP" XMODIFIERS=@im=none "${LIMIT[@]}" "$GODOT" --editor --path . \
		--audio-driver Dummy --rendering-method forward_plus --rendering-driver vulkan --resolution 1920x1080 --position 0,0 \
		"$BAKED" > "$WORK/editor.log" 2>&1 &
	GPID=$!
	sleep "${EDITOR_BOOT:-85}"   # the editor takes over a minute to open the scene under Xvfb
	export DISPLAY=":$DISP"
	xdotool mousemove 960 600
	nice -n 10 ffmpeg -v error -y -draw_mouse 1 -f x11grab -framerate 30 -video_size 1920x1080 -i ":$DISP" -t 9 \
		-c:v libx264 -preset veryfast -crf 12 -pix_fmt yuv420p "$WORK/editor.mp4" &
	FPID=$!
	glide() { # x0 y0 x1 y1 steps
		for i in $(seq 1 "$5"); do
			xdotool mousemove $(($1 + ($3 - $1) * i / $5)) $(($2 + ($4 - $2) * i / $5)); sleep 0.025
		done
	}
	sleep 0.5
	glide 960 600 120 "$ROW_Y" 12
	sleep 0.15
	xdotool click 1                                       # select the enemy in the scene tree
	sleep 0.5
	glide 120 "$ROW_Y" 1300 800 10
	xdotool key w; sleep 0.2
	xdotool key f; sleep 0.8                             # frame the selected enemy
	for _ in $(seq "${EDITOR_DOLLY:-8}"); do xdotool click 4; sleep 0.1; done
	wait "$FPID" || true
	kill "$GPID" 2>/dev/null || true
	sleep 2
	kill "$XPID" 2>/dev/null || true
	export DISPLAY=""
	rm -f "$FOLDING"
fi
if step cards; then
	echo "== cards"
	ffmpeg -v error -y -ss "$(calc "$(mark "$WORK/clean.log" w_scifi) + 1.5")" -i "$WORK/clean.avi" -frames:v 1 "$WORK/end-bg.png"
	python3 -I tools/make_v9_cards.py "$WORK/cards" "$WORK/end-bg.png"
fi
if step music; then
	echo "== music bed"
	nice -n 10 python3 -I tools/make_music_bed.py "$WORK/bed.wav" 70
fi

# --- assembly --------------------------------------------------------------------
C="$WORK/cards"
ENC=(-c:v libx264 -preset slow -crf 14 -pix_fmt yuv420p -r 30 -c:a pcm_s16le -ar 48000 -ac 2)
AF="aresample=48000,aformat=sample_fmts=s16:channel_layouts=stereo"
V="setsar=1,fps=30,format=yuv420p"
seg() { # name duration filter inputs... (the filter writes [v] and [a])
	local name="$1" len="$2" filter="$3"; shift 3
	"${LIMIT[@]}" ffmpeg -v error -y "$@" -filter_complex "$filter" -map '[v]' -map '[a]' -t "$len" "${ENC[@]}" "$WORK/seg/$name.mkv"
	printf '%-10s %6.3f s\n' "$name" "$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$WORK/seg/$name.mkv")"
}
png() { echo -framerate 30 -loop 1 -t "$2" -i "$C/$1.png"; }
silence() { echo "anullsrc=r=48000:cl=stereo,atrim=0:$1,$AF[a]"; }
over() { # base input from to -> overlay chain fragment (0.15 s fades)
	echo "[$2:v]format=rgba,fade=t=in:st=$3:d=0.15:alpha=1,fade=t=out:st=$(calc "$4 - 0.15"):d=0.15:alpha=1[o$2];[$1][o$2]overlay=0:0:enable='between(t,$3,$4)'"
}
clip() { # input start len -> trimmed video and audio fragments labelled $4v / $4a
	echo "[$1:v]trim=$2:$(calc "$2 + $3"),setpts=PTS-STARTPTS,$V[$4v];[$1:a]atrim=$2:$(calc "$2 + $3"),asetpts=PTS-STARTPTS,$AF[$4a]"
}

if step assemble; then
	echo "== assemble"
	TL="$WORK/take.log"
	TYPING="$(mark "$TL" typing)"; DONE="$(mark "$TL" stream_done)"; SWAP="$(mark "$TL" model_swapped)"; BAKE="$(mark "$TL" baked)"
	[[ -n "$TYPING" && -n "$DONE" && -n "$SWAP" && -n "$BAKE" ]] || { echo "missing marks in $TL" >&2; exit 1; }

	# 1. hook (4.0 s): "Your AI answers in text.", then the question joins it
	seg 01-hook 4.0 "[0:v]fade=t=in:st=0:d=0.4[h1];[h1][1:v]xfade=transition=fade:duration=0.5:offset=1.3,$V[v];$(silence 4.0)" \
		$(png hook-a 1.8) $(png hook-b 2.7)

	# 2. the scene builds (12.0 s): the dialog at 1x, then typing, Ask, the wait and the whole
	#    stream at 2x under a small "2×" badge. The chip (REPLAY of a live answer · model · first
	#    object 2.7 s) is the game's own, at its normal size.
	S0="$(calc "$TYPING - 0.433")"
	seg 02-build 12.0 "
		[0:v]split=2[s1][s2];
		[s1]trim=$S0:$TYPING,setpts=PTS-STARTPTS,$V[b1];
		[s2]trim=$TYPING:$DONE,setpts=(PTS-STARTPTS)/2,$V[b2];
		[b1][b2]concat=n=2:v=1:a=0[bv];
		$(over bv 1 0.433 12.0),format=yuv420p[v];
		[0:a]asplit=2[a1][a2];
		[a1]atrim=$S0:$TYPING,asetpts=PTS-STARTPTS,$AF[c1];
		[a2]atrim=$TYPING:$DONE,asetpts=PTS-STARTPTS,atempo=2,$AF[c2];
		[c1][c2]concat=n=2:v=0:a=1,$AF[a]" \
		-i "$WORK/take.avi" $(png badge-2x 12)

	# 3. one answer, three worlds (10.0 s): the triptych (6.0 s, all three panels from the first
	#    frame), then Y paper -> sci-fi full frame (4.0 s)
	CL="$WORK/clean.log"; WL="$WORK/worlds.log"
	PD="$(calc "$(mark "$CL" w_dungeon) + 0.3")"; PP="$(calc "$(mark "$CL" w_paper) + 0.3")"; PS="$(calc "$(mark "$CL" w_scifi) + 0.3")"
	YS="$(calc "$(mark "$WL" y_scifi) - 0.7")"
	panel() { # input start crop_x crop_w crop_y label
		echo "[$1:v]trim=$2:$(calc "$2 + 6.0"),setpts=PTS-STARTPTS,crop=$4:$(calc "$4 * 775 / 620"):$3:$5,scale=620:775:flags=lanczos,format=rgba[$6]"
	}
	seg 03-worlds 10.0 "
		$(panel 1 "$PD" 420 800 30 pd);$(panel 2 "$PP" 660 864 0 pp);$(panel 3 "$PS" 690 864 0 ps);
		[0:v]fps=30,format=rgba[bg];
		[bg][pd]overlay=30:130:shortest=1[t1];[t1][pp]overlay=670:130[t2];[t2][ps]overlay=1310:130,format=yuv420p,fade=t=in:st=0:d=0.3[tri];
		[4:v]trim=$YS:$(calc "$YS + 4.0"),setpts=PTS-STARTPTS,$V[ym];
		$(over ym 5 0.4 2.2)[ymk];
		[tri][ymk]concat=n=2:v=1:a=0,format=yuv420p[v];
		[1:a]atrim=$PD:$(calc "$PD + 6.0"),asetpts=PTS-STARTPTS,$AF[wa1];
		[4:a]atrim=$YS:$(calc "$YS + 4.0"),asetpts=PTS-STARTPTS,$AF[wa2];
		[wa1][wa2]concat=n=2:v=0:a=1,$AF[a]" \
		$(png triptych 6.0) -i "$WORK/clean.avi" -i "$WORK/clean.avi" -i "$WORK/clean.avi" -i "$WORK/worlds.avi" $(png key-y 4.0)

	# 4. three real Godot games (18.0 s, 6.0 s each): the game alone, the panel streams in, a click,
	#    the effect. Recorded replays; each panel's RECORDED REPLAY chip is in frame.
	G="$WORK/games"
	GS=(${GAME_STARTS:-0.8 0.9 0.9})
	seg 04-games 18.0 "
		[0:v]trim=${GS[0]}:$(calc "${GS[0]} + 6.0"),setpts=PTS-STARTPTS,$V[g1];
		[1:v]trim=${GS[1]}:$(calc "${GS[1]} + 6.0"),setpts=PTS-STARTPTS,$V[g2];
		[2:v]trim=${GS[2]}:$(calc "${GS[2]} + 6.0"),setpts=PTS-STARTPTS,$V[g3];
		[g1][g2][g3]concat=n=3:v=1:a=0,format=yuv420p[v];$(silence 18.0)" \
		-i "$G/Starter-Kit-City-Builder.mp4" -i "$G/tps-demo.mp4" -i "$G/godot-open-rpg.mp4"

	# 5. menus (8.0 s): from the moment the shop window is on screen: Buy, Y, C
	ML="$WORK/menus.log"
	M0="$(calc "$(mark "$ML" shop_done) + 0.05")"
	KB=0; KY="$(calc "$(mark "$ML" y_menus) - $M0")"; KC="$(calc "$(mark "$ML" character) - $M0")"
	seg 05-menus 8.0 "
		[0:v]trim=$M0:$(calc "$M0 + 8.0"),setpts=PTS-STARTPTS,$V[mv];
		$(over mv 1 0 1.2)[m1];$(over m1 2 "$(calc "$KY - 0.2")" "$(calc "$KY + 1.4")")[m2];
		$(over m2 3 "$(calc "$KC - 0.2")" "$(calc "$KC + 1.4")"),format=yuv420p[v];
		[0:a]atrim=$M0:$(calc "$M0 + 8.0"),asetpts=PTS-STARTPTS,$AF[a]" \
		-i "$WORK/menus.avi" $(png key-b 8) $(png key-y 8) $(png key-c 8)

	# 6. developers (7.0 s): code card 2.0, the model swap 1.5, Bake 1.2, the baked .tscn in the
	#    editor 2.3
	seg 06-dev 7.0 "
		[0:v]fade=t=in:st=0:d=0.2,$V[k];
		[1:v]split=2[i1][i2];
		[i1]trim=$(calc "$SWAP - 1.3"):$(calc "$SWAP + 0.2"),setpts=PTS-STARTPTS,$V[n1];
		[i2]trim=$(calc "$BAKE - 0.9"):$(calc "$BAKE + 0.3"),setpts=PTS-STARTPTS,$V[n2];
		[2:v]trim=${EDITOR_START:-2.6}:$(calc "${EDITOR_START:-2.6} + 2.3"),setpts=PTS-STARTPTS,$V[e];
		[k][n1][n2][e]concat=n=4:v=1:a=0,format=yuv420p[v];
		[1:a]asplit=2[ia1][ia2];
		[ia1]atrim=$(calc "$SWAP - 1.3"):$(calc "$SWAP + 0.2"),asetpts=PTS-STARTPTS,$AF[ib1];
		[ia2]atrim=$(calc "$BAKE - 0.9"):$(calc "$BAKE + 0.3"),asetpts=PTS-STARTPTS,$AF[ib2];
		anullsrc=r=48000:cl=stereo,atrim=0:2.0,$AF[s1];anullsrc=r=48000:cl=stereo,atrim=0:2.3,$AF[s2];
		[s1][ib1][ib2][s2]concat=n=4:v=0:a=1,$AF[a]" \
		$(png code 2.0) -i "$WORK/take.avi" -i "$WORK/editor.mp4"

	# 7. end card (4.0 s)
	seg 07-end 4.0 "[0:v]fade=t=in:st=0:d=0.5,$V[v];$(silence 4.0)" $(png end 4.0)

	printf "file '%s'\n" "$WORK"/seg/0*.mkv > "$WORK/seg/list.txt"
	"${LIMIT[@]}" ffmpeg -v error -y -f concat -safe 0 -i "$WORK/seg/list.txt" -c copy "$WORK/picture.mkv"

	# X clip (12 s): hook -> triptych -> the city builder (panel, click, -$60) -> end card
	"${LIMIT[@]}" ffmpeg -v error -y -i "$WORK/seg/01-hook.mkv" -i "$WORK/seg/03-worlds.mkv" -i "$WORK/seg/04-games.mkv" -i "$WORK/seg/07-end.mkv" -filter_complex "
		$(clip 0 1.0 3.0 x1);$(clip 1 0.0 3.5 x2);$(clip 2 2.2 3.5 x3);$(clip 3 0.5 2.0 x4);
		[x1v][x1a][x2v][x2a][x3v][x3a][x4v][x4a]concat=n=4:v=1:a=1[v][a]" -map '[v]' -map '[a]' "${ENC[@]}" "$WORK/xpicture.mkv"
fi

# --- sound -------------------------------------------------------------------------
if step mix; then
	echo "== mix"
	TOTAL="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$WORK/picture.mkv")"
	"${LIMIT[@]}" ffmpeg -v error -y -i "$WORK/picture.mkv" -i "$WORK/bed.wav" -filter_complex "
		[0:a]loudnorm=I=-24:TP=-3:LRA=11,$AF[fx];
		[1:a]atrim=0:$TOTAL,lowpass=f=3200,loudnorm=I=-22:TP=-6:LRA=7,$AF[bed];
		[fx][bed]amix=inputs=2:normalize=0:duration=first,loudnorm=I=-16:TP=-1.5:LRA=11,alimiter=limit=0.8:level=false,afade=t=in:d=0.4,afade=t=out:st=$(calc "$TOTAL - 1.2"):d=1.2[a]" \
		-map 0:v -map '[a]' -c:v libx264 -preset slow -crf 16 -pix_fmt yuv420p -c:a aac -b:a 192k -ar 48000 -movflags +faststart video/demo-v9-novo.mp4
	cp video/demo-v9-novo.mp4 video/demo-v9.mp4
	"${LIMIT[@]}" ffmpeg -v error -y -i "$WORK/xpicture.mkv" -i "$WORK/bed.wav" -filter_complex "
		[0:a]loudnorm=I=-24:TP=-3:LRA=11,$AF[fx];
		[1:a]atrim=16:28,asetpts=PTS-STARTPTS,lowpass=f=3200,loudnorm=I=-22:TP=-6:LRA=7,$AF[bed];
		[fx][bed]amix=inputs=2:normalize=0:duration=first,loudnorm=I=-16:TP=-1.5:LRA=11,alimiter=limit=0.7:level=false,afade=t=in:d=0.3,afade=t=out:st=11.2:d=0.8[a]" \
		-map 0:v -map '[a]' -t 12 -c:v libx264 -preset slow -crf 16 -pix_fmt yuv420p -c:a aac -b:a 192k -ar 48000 -movflags +faststart video/x-clip-v9.mp4
	for f in video/demo-v9.mp4 video/x-clip-v9.mp4; do
		echo "--- $f ($(stat -c %s "$f") bytes)"
		ffprobe -v error -show_entries format=duration -show_entries stream=codec_name,width,height,r_frame_rate -of csv=p=0 "$f" | tr '\n' ' '; echo
		ffmpeg -nostats -i "$f" -af ebur128=peak=true -f null - 2>&1 | grep -E '^\s+(I|Peak):' | tr -s ' ' | tr '\n' ' '; echo
	done
fi

# Voice-over: one line per segment, each starting at its segment (+0.2-0.3 s). A line may run to
# 0.15 s before the next one starts; a longer one is sped up to fit, at most 12 % (level.sh already
# applies 6 %). The novo sound is turned down and ducked under the voice (sidechain); the whole
# mix goes to -16 LUFS. Needs only video/demo-v9-novo.mp4, so the voice can be dropped in later.
VO_KEYS=(s1_hook s2_stream s3_themes s4_games s5_menus s6_dev s7_end)
VO_AT=(0.25 4.3 16.3 26.3 44.3 52.3 59.3)
VO_UNTIL=(4.3 16.3 26.3 44.3 52.3 59.3 63.0)
if step vo; then
	echo "== voice-over"
	[[ -n "$VO_DIR" ]] || { echo "set VO_DIR to the folder with vo2/" >&2; exit 1; }
	TOTAL="$(ffprobe -v error -show_entries format=duration -of csv=p=0 video/demo-v9-novo.mp4)"
	VO_IN=(); VO_F=""; n=0
	for i in "${!VO_KEYS[@]}"; do
		w="$VO_DIR/vo2/${VO_KEYS[$i]}.wav"
		[[ -f "$w" ]] || continue
		len="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$w")"
		room="$(calc "${VO_UNTIL[$i]} - ${VO_AT[$i]} - 0.15")"
		tempo=1
		if (( $(echo "$len > $room" | bc) )); then
			tempo="$(calc "$len / $room")"
			(( $(echo "$tempo > 1.12" | bc) )) && { echo "warning: ${VO_KEYS[$i]} is $len s for $room s; shorten the line" >&2; tempo=1.12; }
			echo "${VO_KEYS[$i]}: $len s in $room s, atempo $tempo"
		fi
		VO_IN+=(-i "$w"); n=$((n + 1))
		VO_F+="[$n:a]atempo=$tempo,adelay=$(calc "${VO_AT[$i]} * 1000" | cut -d. -f1):all=1,$AF[l$n];"
	done
	(( n > 0 )) || { echo "no lines in $VO_DIR/vo2: demo-v9.mp4 stays the music-only cut"; exit 0; }
	LINES=""; for k in $(seq 1 "$n"); do LINES+="[l$k]"; done
	"${LIMIT[@]}" ffmpeg -v error -y -i video/demo-v9-novo.mp4 "${VO_IN[@]}" -filter_complex "
		$VO_F ${LINES}amix=inputs=$n:normalize=0:duration=longest,apad=whole_dur=$TOTAL,atrim=0:$TOTAL,asplit[vo][key];
		[0:a]volume=-8dB,$AF[under];
		[under][key]sidechaincompress=threshold=0.02:ratio=6:attack=40:release=350[ducked];
		[ducked][vo]amix=inputs=2:normalize=0:duration=first,loudnorm=I=-16:TP=-1.5:LRA=11,alimiter=limit=0.8:level=false,afade=t=in:d=0.4,afade=t=out:st=$(calc "$TOTAL - 1.2"):d=1.2[a]" \
		-map 0:v -map '[a]' -c:v copy -c:a aac -b:a 192k -ar 48000 -movflags +faststart video/demo-v9.mp4
	echo "voice-over: $n of ${#VO_KEYS[@]} lines"
	for i in "${!VO_KEYS[@]}"; do
		I="$(ffmpeg -nostats -ss "${VO_AT[$i]}" -to "${VO_UNTIL[$i]}" -i video/demo-v9.mp4 -vn -af ebur128 -f null - 2>&1 | grep -E '^\s+I:' | tail -1 | awk '{print $2}')"
		echo "  ${VO_KEYS[$i]} ${VO_AT[$i]}-${VO_UNTIL[$i]} s: $I LUFS"
	done
fi

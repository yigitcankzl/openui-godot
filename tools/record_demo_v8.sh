#!/usr/bin/env bash
# Records the demo video v8, a product-launch cut: video/demo-v8.mp4 (64 s, 1920x1080, H.264 + AAC),
# video/demo-v8-novo.mp4 (the same picture, music and game sound only) and video/x-clip-v8.mp4 (12 s).
# No model is called: the live part is the v7 live take (video/take-v7-live.avi + .log, shot by
# tools/record_demo_v7.sh SOURCE=live). docs/VIDEO.md (v8) has the shot list.
#
#   tools/record_demo_v8.sh                 every step
#   STEPS="assemble mix" tools/record_demo_v8.sh
#   VO_DIR=<dir with vo2/<key>.wav> STEPS=vo tools/record_demo_v8.sh    drop the voice-over in
#
# Steps:
#   worlds    demo_v8.gd part=worlds twice at 1920x1080: the take's recording replayed to the end and
#             held in dungeon, paper and sci-fi (game HUD on: the Y moment), and clean=1 hold=8.5
#             (game 2D layers off: the triptych panels). Chip/badge: REPLAY
#   menus     demo_v8.gd part=menus at 1920x1080: B shop, Buy, Y, C character sheet (PREVIEW)
#   bake      the v7 bake step (replays the take so Bake writes baked/part_inspector_dungeon.tscn)
#   editor    the v7 editor step: that .tscn in a real Godot editor (scene tree, framing)
#   cards     tools/make_v8_cards.py: title, code and end cards, captions, badges, key caps
#   music     the generated music bed (tools/make_music_bed.py)
#   assemble  one file per segment in $WORK/seg, then the picture, then the X clip
#   mix       game sound + bed -> demo-v8-novo.mp4 (copied to demo-v8.mp4) and x-clip-v8.mp4
#   vo        (not in the default STEPS) VO_DIR=<folder with vo2/>: the voice-over over
#             demo-v8-novo.mp4 -> demo-v8.mp4; needs nothing from $WORK
#
# Heavy steps run under systemd-run CPU/memory limits when available, always under nice. Nothing
# is played on the speakers: Godot runs with --audio-driver Dummy.
set -euo pipefail
cd "$(dirname "$0")/.."
source tools/env.sh
WORK="${WORK:-/tmp/openui_demo_v8}"
STEPS="${STEPS:-worlds menus bake editor cards music assemble mix}"
TAKE="${TAKE:-video/take-v7-live.avi}"
VO_DIR="${VO_DIR:-}"
mkdir -p "$WORK/seg" video research
LIMIT=(systemd-run --user --scope --quiet -p CPUQuota=400% -p MemoryMax=5G nice -n 10)
"${LIMIT[@]}" true 2>/dev/null || LIMIT=(nice -n 10)
step() { [[ " $STEPS " == *" $1 "* ]]; }
mark() { awk -v n="$2" '$1 == "V4_MARK" && $2 == n {print $3}' "$1"; }
calc() { printf %.3f "$(echo "$1" | bc -l)"; }

cp project.godot "$WORK/project.godot.bak"
trap 'rm -f override.cfg; cp "$WORK/project.godot.bak" project.godot' EXIT
movie() { # out.avi args...
	local out="$1"; shift
	printf '%s\n' '[display]' 'window/size/viewport_width=1920' 'window/size/viewport_height=1080' > override.cfg
	xvfb-run -a -s "-screen 0 1920x1080x24" "${LIMIT[@]}" "$GODOT" --path . --audio-driver Dummy \
		--rendering-method forward_plus --fixed-fps 30 --resolution 1920x1080 \
		--write-movie "$out" -s tools/demo_v8.gd -- "$@" > "${out%.avi}.log" 2>&1 || true
	rm -f override.cfg
	grep -E '^V4_|^V8_' "${out%.avi}.log" || true
}

if step worlds; then
	echo "== worlds"
	movie "$WORK/worlds.avi" part=worlds
	movie "$WORK/clean.avi" part=worlds clean=1 hold=8.5
	grep -q 'w_scifi_end' "$WORK/clean.log" || { echo "the clean worlds take did not finish" >&2; exit 1; }
fi
if step menus; then
	echo "== menus"
	movie "$WORK/menus.avi" part=menus
	grep -q "V8_BUY gold 120 -> 60, button 'Owned'" "$WORK/menus.log" || { echo "Buy did not go through" >&2; exit 1; }
fi
if step bake || step editor; then
	S=""; step bake && S="bake"; step editor && S="$S editor"
	WORK="$WORK/v7" STEPS="$S" tools/record_demo_v7.sh
fi
if step cards; then
	echo "== cards"
	ffmpeg -v error -y -ss "$(calc "$(mark "$WORK/clean.log" w_scifi) + 1.5")" -i "$WORK/clean.avi" -frames:v 1 "$WORK/end-bg.png"
	python3 -I tools/make_v8_cards.py "$WORK/cards" "$WORK/end-bg.png"
fi
if step music; then
	echo "== music bed"
	nice -n 10 python3 -I tools/make_music_bed.py "$WORK/bed.wav" 70
fi

# --- assembly --------------------------------------------------------------------
C="$WORK/cards"
ENC=(-c:v libx264 -preset medium -crf 15 -pix_fmt yuv420p -r 30 -c:a pcm_s16le -ar 48000 -ac 2)
AF="aresample=48000,aformat=sample_fmts=s16:channel_layouts=stereo"
FIT="scale=1920:1080:flags=lanczos,setsar=1,fps=30,format=yuv420p"
seg() { # name duration filter inputs... (the filter writes [v] and [a])
	local name="$1" len="$2" filter="$3"; shift 3
	"${LIMIT[@]}" ffmpeg -v error -y "$@" -filter_complex "$filter" -map '[v]' -map '[a]' -t "$len" "${ENC[@]}" "$WORK/seg/$name.mkv"
	printf '%-10s %6.3f s\n' "$name" "$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$WORK/seg/$name.mkv")"
}
png() { echo -framerate 30 -loop 1 -t "$2" -i "$C/$1.png"; }
silence() { echo "anullsrc=r=48000:cl=stereo,atrim=0:$1,$AF[a]"; }
over() { # base overlay from to fade -> overlay chain fragment
	echo "[$2:v]format=rgba,fade=t=in:st=$3:d=0.2:alpha=1,fade=t=out:st=$(calc "$4 - 0.2"):d=0.2:alpha=1[o$2];[$1][o$2]overlay=0:0:enable='between(t,$3,$4)'"
}

if step assemble; then
	echo "== assemble"
	L="${TAKE%.avi}.log"
	TYPING="$(mark "$L" typing)"; TYPED="$(mark "$L" typed)"; ASK="$(mark "$L" ask)"; DONE="$(mark "$L" stream_done)"
	[[ -n "$TYPING" && -n "$TYPED" && -n "$ASK" && -n "$DONE" ]] || { echo "missing marks in $L" >&2; exit 1; }

	# 1. hook: two title cards, cross-faded (5.0 s)
	seg 01-hook 5.0 "[0:v]fade=t=in:st=0:d=0.3[t1];[t1][1:v]xfade=transition=fadeblack:duration=0.3:offset=2.25,$FIT[v];$(silence 5.0)" \
		$(png title1 2.55) $(png title2 2.75)

	# 2. the live take (15.0 s). Typing (scripted input) and the stream after the first object play at
	#    2x under a "2× speed" badge; the click, the wait and the first object at 1x; then the
	#    finished scene. The game's own chip (LIVE · model · first object 2.7 s) is cut out of the
	#    corner and shown enlarged top right from the click on (the badge-2x pill sits under it).
	A_LEN="$(calc "($TYPED - $TYPING) / 2")"
	B_END="$(calc "$ASK + 0.5")"
	FO_END="$(calc "$ASK + 3.3")"      # the chip says "first object 2.7 s" from about ASK + 2.7
	D_LEN="$(calc "($DONE - $FO_END) / 2")"
	E_LEN="$(calc "15.0 - $A_LEN - ($B_END - $TYPED) - ($FO_END - $B_END) - $D_LEN")"
	echo "take: typing $TYPING-$TYPED (2x, $A_LEN s), 1x $TYPED-$FO_END, 2x $FO_END-$DONE ($D_LEN s), hold $E_LEN s"
	BOX="crop=760:428:260:180,$FIT"
	STREAM="crop=1138:640:0:0,$FIT"
	CHIP="crop=432:22:838:684,drawbox=x=0:y=0:w=62:h=3:color=0x1a1210:t=fill,scale=-1:44:flags=lanczos"
	seg 02-take 15.0 "
		[0:v]split=5[s1][s2][s3][s4][s5];
		[s1]trim=$TYPING:$TYPED,setpts=(PTS-STARTPTS)/2,$BOX[g1];
		[s2]trim=$TYPED:$B_END,setpts=PTS-STARTPTS,$BOX[g2];
		[s3]trim=$B_END:$FO_END,setpts=PTS-STARTPTS,split[g3][c3];
		[s4]trim=$FO_END:$DONE,setpts=(PTS-STARTPTS)/2,split[g4][c4];
		[s5]trim=$DONE:$(calc "$DONE + $E_LEN"),setpts=PTS-STARTPTS,$FIT[g5];
		[g3]$STREAM[g3s];[c3]$CHIP[c3s];[g3s][c3s]overlay=W-w-30:34[g3c];
		[g4]$STREAM[g4s];[c4]$CHIP[c4s];[g4s][c4s]overlay=W-w-30:34[g4c];
		[g1][g2][g3c][g4c][g5]concat=n=5:v=1:a=0[gv];
		[0:a]asplit=5[a1][a2][a3][a4][a5];
		[a1]atrim=$TYPING:$TYPED,asetpts=PTS-STARTPTS,atempo=2[b1];
		[a2]atrim=$TYPED:$B_END,asetpts=PTS-STARTPTS[b2];
		[a3]atrim=$B_END:$FO_END,asetpts=PTS-STARTPTS[b3];
		[a4]atrim=$FO_END:$DONE,asetpts=PTS-STARTPTS,atempo=2[b4];
		[a5]atrim=$DONE:$(calc "$DONE + $E_LEN"),asetpts=PTS-STARTPTS[b5];
		[b1][b2][b3][b4][b5]concat=n=5:v=0:a=1,$AF[a];
		$(over gv 1 0 "$A_LEN")[x1];
		$(over x1 2 "$(calc "15.0 - $D_LEN - $E_LEN")" "$(calc "15.0 - $E_LEN")")[x3];
		$(over x3 3 0 "$(calc "$A_LEN + $B_END - $TYPED")")[x5];
		$(over x5 4 "$(calc "$A_LEN + $B_END - $TYPED")" "$(calc "15.0 - $E_LEN")"),format=yuv420p[v]" \
		-i "$TAKE" $(png badge-2x 15) $(png badge-2x 15) $(png cap-ask 15) $(png cap-stream 15)

	# 3. one answer, three worlds (13.0 s): the triptych from the clean replay (8.0 s; panels come in
	#    0.35 s apart), then the HUD replay's paper -> sci-fi switch full frame (5.0 s)
	CL="$WORK/clean.log"; WL="$WORK/worlds.log"
	# the game's own chip in the 1080p renders, enlarged top right like the take's
	CHIP_HD="crop=372:42:1540:1028,scale=-1:84:flags=lanczos"
	PD="$(calc "$(mark "$CL" w_dungeon) - 0.0")"; PP="$(mark "$CL" w_paper)"; PS="$(mark "$CL" w_scifi)"
	YS="$(calc "$(mark "$WL" y_scifi) - 1.0")"
	panel() { # input crop_x crop_w delay label -> [label]
		echo "[$1:v]trim=$2:$(calc "$2 + 8.0"),setpts=PTS-STARTPTS,crop=$4:$(calc "$4 * 775 / 620"):$3:$5,scale=620:775:flags=lanczos,format=rgba,fade=t=in:st=$6:d=0.35:alpha=1[$7]"
	}
	seg 03-worlds 13.0 "
		$(panel 1 "$PD" 430 760 40 0.2 pd);$(panel 2 "$PP" 650 864 0 0.55 pp);$(panel 3 "$PS" 668 864 0 0.9 ps);
		[0:v]fps=30,format=rgba[bg];
		[bg][pd]overlay=30:170:shortest=1[t1];[t1][pp]overlay=670:170[t2];[t2][ps]overlay=1310:170,format=yuv420p,fade=t=in:st=0:d=0.25[tri];
		[4:v]trim=$YS:$(calc "$YS + 5.0"),setpts=PTS-STARTPTS,split[ys][yc];
		[yc]$CHIP_HD[ych];[ys][ych]overlay=W-w-12:16,$FIT[ym];
		$(over ym 5 0.9 5.0)[ymk];
		$(over tri 6 0 8.0)[trib];
		[trib][ymk]concat=n=2:v=1:a=0,format=yuv420p[v];
		[1:a]atrim=$PD:$(calc "$PD + 8.0"),asetpts=PTS-STARTPTS,$AF[wa1];
		[4:a]atrim=$YS:$(calc "$YS + 5.0"),asetpts=PTS-STARTPTS,$AF[wa2];
		[wa1][wa2]concat=n=2:v=0:a=1,$AF[a]" \
		$(png triptych 8.0) -i "$WORK/clean.avi" -i "$WORK/clean.avi" -i "$WORK/clean.avi" -i "$WORK/worlds.avi" \
		$(png key-y 5.0) $(png badge-replay 8.0)

	# 4. for developers (11.0 s): code card 3.0, the take's inspector (HP clicks 2.2, model swap and
	#    Bake 2.5; the 1.35 s between is cut), the baked .tscn in the editor 3.3
	ED="$WORK/v7/editor.mp4"
	# between v7's top caption and the Say's subtitle; the Bake button is the lowest thing kept
	INSP="crop=978:550:302:64,$FIT"
	seg 04-dev 11.0 "
		[0:v]fade=t=in:st=0:d=0.2,$FIT[k];
		[1:v]split=2[i1][i2];
		[i1]trim=34.30:36.50,setpts=PTS-STARTPTS,$INSP[n1];
		[i2]trim=37.85:40.35,setpts=PTS-STARTPTS,$INSP[n2];
		[2:v]trim=3.3:6.6,setpts=PTS-STARTPTS,crop=768:432:0:16,$FIT[e];
		[k][n1][n2][e]concat=n=4:v=1:a=0[dv];
		$(over dv 3 3.0 6.0)[d1];$(over d1 4 6.0 7.7)[d2];$(over d2 5 7.7 11.0),format=yuv420p[v];
		[1:a]asplit=2[ia1][ia2];
		[ia1]atrim=34.30:36.50,asetpts=PTS-STARTPTS,$AF[ib1];
		[ia2]atrim=37.85:40.35,asetpts=PTS-STARTPTS,$AF[ib2];
		anullsrc=r=48000:cl=stereo,atrim=0:3.0,$AF[s1];anullsrc=r=48000:cl=stereo,atrim=0:3.3,$AF[s2];
		[s1][ib1][ib2][s2]concat=n=4:v=0:a=1,$AF[a]" \
		$(png code 3.0) -i "$TAKE" -i "$ED" $(png cap-edit 11) $(png cap-bake 11) $(png cap-editor 11)

	# 5. menus too (10.0 s): the hand-authored Windows (B, Buy, Y, C)
	ML="$WORK/menus.log"
	M0=0.45
	KB="$(calc "$(mark "$ML" shop) - $M0")"; KY="$(calc "$(mark "$ML" y_menus) - $M0")"; KC="$(calc "$(mark "$ML" character) - $M0")"
	seg 05-menus 10.0 "
		[0:v]trim=$M0:$(calc "$M0 + 10.0"),setpts=PTS-STARTPTS,split[ms][mc];
		[mc]$CHIP_HD[mch];[ms][mch]overlay=W-w-12:16,$FIT[mv];
		$(over mv 1 "$(calc "$KB - 0.2")" "$(calc "$KB + 1.6")")[m1];
		$(over m1 2 "$(calc "$KY - 0.2")" "$(calc "$KY + 1.8")")[m2];
		$(over m2 3 "$(calc "$KC - 0.2")" "$(calc "$KC + 1.6")")[m3];
		$(over m3 4 0 "$(calc "$KY - 0.1")")[m4];
		$(over m4 5 "$(calc "$KY - 0.1")" "$(calc "$KC - 0.1")")[m5];
		$(over m5 6 "$(calc "$KC - 0.1")" 10.0),format=yuv420p[v];
		[0:a]atrim=$M0:$(calc "$M0 + 10.0"),asetpts=PTS-STARTPTS,$AF[a]" \
		-i "$WORK/menus.avi" $(png key-b 10) $(png key-y 10) $(png key-c 10) \
		$(png cap-menus 10) $(png cap-menus_theme 10) $(png cap-menus_sheet 10)

	# 6. drops into your Godot game (6.0 s): 2 s of each integration clip (recorded replays)
	IG=video/integrations
	seg 06-games 6.0 "
		[0:v]trim=4.2:6.2,setpts=PTS-STARTPTS,$FIT[g1];
		[1:v]trim=4.0:6.0,setpts=PTS-STARTPTS,$FIT[g2];
		[2:v]trim=1.2:3.2,setpts=PTS-STARTPTS,$FIT[g3];
		[g1][g2][g3]concat=n=3:v=1:a=0[gv];
		$(over gv 3 0 2.0)[h1];$(over h1 4 2.0 4.0)[h2];$(over h2 5 4.0 6.0)[h3];$(over h3 6 0 6.0),format=yuv420p[v];
		$(silence 6.0)" \
		-i "$IG/Starter-Kit-City-Builder.mp4" -i "$IG/tps-demo.mp4" -i "$IG/godot-open-rpg.mp4" \
		$(png badge-city 6) $(png badge-tps 6) $(png badge-rpg 6) $(png cap-games 6)

	# 7. end card (4.0 s)
	seg 07-end 4.0 "[0:v]fade=t=in:st=0:d=0.4,$FIT[v];$(silence 4.0)" $(png end 4.0)

	printf "file '%s'\n" "$WORK"/seg/0*.mkv > "$WORK/seg/list.txt"
	"${LIMIT[@]}" ffmpeg -v error -y -f concat -safe 0 -i "$WORK/seg/list.txt" -c copy "$WORK/picture.mkv"

	# X clip (12 s): hook line -> triptych -> menus (Buy, Y) -> end card
	"${LIMIT[@]}" ffmpeg -v error -y -i "$WORK/seg/01-hook.mkv" -i "$WORK/seg/03-worlds.mkv" -i "$WORK/seg/05-menus.mkv" -i "$WORK/seg/07-end.mkv" -filter_complex "
		[0:v]trim=2.6:4.6,setpts=PTS-STARTPTS,fade=t=in:st=0:d=0.2[x1];[0:a]atrim=2.6:4.6,asetpts=PTS-STARTPTS[y1];
		[1:v]trim=1.4:5.4,setpts=PTS-STARTPTS[x2];[1:a]atrim=1.4:5.4,asetpts=PTS-STARTPTS[y2];
		[2:v]trim=2.0:6.0,setpts=PTS-STARTPTS[x3];[2:a]atrim=2.0:6.0,asetpts=PTS-STARTPTS[y3];
		[3:v]trim=0.6:2.6,setpts=PTS-STARTPTS[x4];[3:a]atrim=0.6:2.6,asetpts=PTS-STARTPTS[y4];
		[x1][y1][x2][y2][x3][y3][x4][y4]concat=n=4:v=1:a=1[v][a]" -map '[v]' -map '[a]' "${ENC[@]}" "$WORK/xpicture.mkv"
fi

# --- sound -------------------------------------------------------------------------
# Voice-over: one line per segment (VO_DIR/vo.json keys), each placed at its segment start.
VO_KEYS=(s1_hook s2_stream s3_themes s4_dev s5_menus s6_games s7_end)
VO_AT=(0.3 5.3 20.3 33.3 44.3 54.2 60.3)
VO_END=(5.0 20.0 33.0 44.0 54.0 60.0 64.0)
if step mix; then
	echo "== mix"
	TOTAL="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$WORK/picture.mkv")"
	# game sound and the bed, no voice
	"${LIMIT[@]}" ffmpeg -v error -y -i "$WORK/picture.mkv" -i "$WORK/bed.wav" -filter_complex "
		[0:a]loudnorm=I=-24:TP=-3:LRA=11,$AF[fx];
		[1:a]atrim=0:$TOTAL,lowpass=f=3200,loudnorm=I=-22:TP=-6:LRA=7,$AF[bed];
		[fx][bed]amix=inputs=2:normalize=0:duration=first,loudnorm=I=-16:TP=-1.5:LRA=11,alimiter=limit=0.8:level=false,afade=t=in:d=0.4,afade=t=out:st=$(calc "$TOTAL - 1.2"):d=1.2[a]" \
		-map 0:v -map '[a]' -c:v copy -c:a aac -b:a 192k -ar 48000 -movflags +faststart video/demo-v8-novo.mp4
	# X clip: game sound and the bed
	"${LIMIT[@]}" ffmpeg -v error -y -i "$WORK/xpicture.mkv" -i "$WORK/bed.wav" -filter_complex "
		[0:a]loudnorm=I=-24:TP=-3:LRA=11,$AF[fx];
		[1:a]atrim=20:32,asetpts=PTS-STARTPTS,lowpass=f=3200,loudnorm=I=-22:TP=-6:LRA=7,$AF[bed];
		[fx][bed]amix=inputs=2:normalize=0:duration=first,loudnorm=I=-16:TP=-1.5:LRA=11,alimiter=limit=0.7:level=false,afade=t=in:d=0.3,afade=t=out:st=11.2:d=0.8[a]" \
		-map 0:v -map '[a]' -t 12 -c:v libx264 -preset slow -crf 20 -pix_fmt yuv420p -c:a aac -b:a 160k -ar 48000 -movflags +faststart video/x-clip-v8.mp4
	# the main cut re-encoded at delivery quality
	for f in video/demo-v8-novo.mp4; do
		"${LIMIT[@]}" ffmpeg -v error -y -i "$f" -c:v libx264 -preset slow -crf 19 -pix_fmt yuv420p -c:a copy -movflags +faststart "$WORK/tmp.mp4"
		mv "$WORK/tmp.mp4" "$f"
	done
	cp video/demo-v8-novo.mp4 video/demo-v8.mp4
	for f in video/demo-v8.mp4 video/demo-v8-novo.mp4 video/x-clip-v8.mp4; do
		echo "--- $f ($(stat -c %s "$f") bytes)"
		ffprobe -v error -show_entries format=duration -show_entries stream=codec_name,width,height -of csv=p=0 "$f" | tr '\n' ' '; echo
		ffmpeg -nostats -i "$f" -af ebur128=peak=true -f null - 2>&1 | grep -E '^\s+(I|Peak):' | tr -s ' ' | tr '\n' ' '; echo
	done
fi

# Voice-over: needs only video/demo-v8-novo.mp4 and $VO_DIR/vo2/<key>.wav (openai.fm lines after
# level.sh, each at -22 LUFS). The novo sound is turned down and ducked under the voice (sidechain),
# then the whole mix goes to -16 LUFS. Writes video/demo-v8.mp4 (picture copied, not re-encoded).
if step vo; then
	echo "== voice-over"
	[[ -n "$VO_DIR" ]] || { echo "set VO_DIR to the folder with vo2/" >&2; exit 1; }
	TOTAL="$(ffprobe -v error -show_entries format=duration -of csv=p=0 video/demo-v8-novo.mp4)"
	VO_IN=(); VO_F=""; n=0
	for i in "${!VO_KEYS[@]}"; do
		w="$VO_DIR/vo2/${VO_KEYS[$i]}.wav"
		[[ -n "$VO_DIR" && -f "$w" ]] || continue
		len="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$w")"
		room="$(calc "${VO_END[$i]} - ${VO_AT[$i]}")"
		# a line longer than its segment is sped up to fit, at most 12 % (level.sh already applies 6 %)
		tempo=1
		if (( $(echo "$len > $room - 0.15" | bc) )); then
			tempo="$(calc "$len / ($room - 0.15)")"
			(( $(echo "$tempo > 1.12" | bc) )) && { echo "warning: ${VO_KEYS[$i]} is $len s, its segment leaves $room s; shorten the line" >&2; tempo=1.12; }
			echo "${VO_KEYS[$i]}: $len s in $room s, atempo $tempo"
		fi
		VO_IN+=(-i "$w"); n=$((n + 1))
		VO_F+="[$n:a]atempo=$tempo,adelay=$(calc "${VO_AT[$i]} * 1000" | cut -d. -f1):all=1,$AF[l$n];"
	done
	if (( n > 0 )); then
		LINES=""; for k in $(seq 1 "$n"); do LINES+="[l$k]"; done
		# the voice ducks the rest (sidechain); the whole mix goes to -16 LUFS
		"${LIMIT[@]}" ffmpeg -v error -y -i video/demo-v8-novo.mp4 "${VO_IN[@]}" -filter_complex "
			$VO_F ${LINES}amix=inputs=$n:normalize=0:duration=longest,apad=whole_dur=$TOTAL,atrim=0:$TOTAL,asplit[vo][key];
			[0:a]volume=-8dB,$AF[under];
			[under][key]sidechaincompress=threshold=0.02:ratio=6:attack=40:release=350[ducked];
			[ducked][vo]amix=inputs=2:normalize=0:duration=first,loudnorm=I=-16:TP=-1.5:LRA=11,alimiter=limit=0.8:level=false,afade=t=in:d=0.4,afade=t=out:st=$(calc "$TOTAL - 1.2"):d=1.2[a]" \
			-map 0:v -map '[a]' -c:v copy -c:a aac -b:a 192k -ar 48000 -movflags +faststart video/demo-v8.mp4
		echo "voice-over: $n of ${#VO_KEYS[@]} lines"
		for i in "${!VO_KEYS[@]}"; do
			I="$(ffmpeg -nostats -ss "${VO_AT[$i]}" -to "${VO_END[$i]}" -i video/demo-v8.mp4 -vn -af ebur128 -f null - 2>&1 | grep -E '^\s+I:' | tail -1 | awk '{print $2}')"
			echo "  ${VO_KEYS[$i]} ${VO_AT[$i]}-${VO_END[$i]} s: $I LUFS"
		done
	else
		echo "no voice-over lines in $VO_DIR/vo2: demo-v8.mp4 stays the music-only cut"
	fi
fi

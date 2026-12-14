#!/usr/bin/env bash
# Same-angle shots of every world theme into one folder, for comparing two trees (docs/SIZE.md):
#   tools/size_shoot_themes.sh <out_dir> [theme ...]
# Runs tools/shoot_themes.gd (map, ambush, dead, loot, shop) per theme under Xvfb with Forward+,
# fixed 30 fps, so two runs of the same tree give the same frames. Needs Godot 4.7 (tools/env.sh).
set -euo pipefail
cd "$(dirname "$0")/.."
. tools/env.sh
out="$(realpath -m "$1")"; shift
themes="${*:-paper scifi dungeon ember}"
mkdir -p "$out"
for theme in $themes; do
	SHOT_OUT="$out/" xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT" --audio-driver Dummy --rendering-method forward_plus \
		--fixed-fps 30 --resolution 1280x720 --path . -s tools/shoot_themes.gd -- \
		"theme=$theme" map ambush dead loot shop > "$out/$theme.log" 2>&1 < /dev/null \
		|| echo "theme $theme: Godot exited $? (see $out/$theme.log)" >&2
	ls "$out"/theme-"$theme"-*.png
done

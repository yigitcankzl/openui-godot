#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DEST_ROOT="/home/kizil/Desktop/hackathon/burnthechat/games"
NAME="${1:-}"

if [[ "$NAME" != "tps-demo" && "$NAME" != "godot-open-rpg" && "$NAME" != "Starter-Kit-City-Builder" ]]; then
	printf 'usage: %s {tps-demo|godot-open-rpg|Starter-Kit-City-Builder}\n' "$0" >&2
	exit 2
fi

if [[ "$NAME" == "Starter-Kit-City-Builder" ]]; then
	DEST="$DEST_ROOT/Starter-Kit-City-Builder"
	if [[ ! -d "$DEST/.git" ]]; then
		git clone https://github.com/KenneyNL/Starter-Kit-City-Builder.git "$DEST"
	fi
	git -C "$DEST" fetch --quiet origin main
	git -C "$DEST" checkout --quiet 4535092b740b378b700efd9df9e27a631815b84a
	git -C "$DEST" restore --source=4535092b740b378b700efd9df9e27a631815b84a --staged --worktree .
	mkdir -p "$DEST/addons"
	rm -rf "$DEST/addons/openui"
	cp -R "$ROOT/addons/openui" "$DEST/addons/openui"
	mkdir -p "$DEST/examples/integrations/Starter-Kit-City-Builder"
	cp "$ROOT/examples/integrations/Starter-Kit-City-Builder/integration.gd" "$DEST/examples/integrations/Starter-Kit-City-Builder/integration.gd"
	cp "$ROOT/examples/integrations/Starter-Kit-City-Builder/main.tscn" "$DEST/examples/integrations/Starter-Kit-City-Builder/main.tscn"
	cp "$ROOT/examples/integrations/Starter-Kit-City-Builder/"*.oui "$DEST/examples/integrations/Starter-Kit-City-Builder/"
	rm -rf "$DEST/examples/integrations/Starter-Kit-City-Builder/thumbs"
	cp -R "$ROOT/examples/integrations/Starter-Kit-City-Builder/thumbs" "$DEST/examples/integrations/Starter-Kit-City-Builder/thumbs"
	cp "$ROOT/examples/integrations/demo_director.gd" "$ROOT/examples/integrations/stream_caption.gd" "$ROOT/examples/integrations/"*.gd.uid "$DEST/examples/integrations/"
	git -C "$DEST" apply "$ROOT/examples/integrations/Starter-Kit-City-Builder/upstream.patch"
	printf 'Ready: %s\n' "$DEST"
	exit 0
fi

if [[ "$NAME" == "godot-open-rpg" ]]; then
	DEST="$DEST_ROOT/godot-open-rpg"
	if [[ ! -d "$DEST/.git" ]]; then
		git clone https://github.com/GDQuest/godot-open-rpg.git "$DEST"
	fi
	git -C "$DEST" fetch --quiet origin main
	git -C "$DEST" checkout --quiet d59f2f71bc046ac53239a4e590861269e7100a36
	git -C "$DEST" restore --source=d59f2f71bc046ac53239a4e590861269e7100a36 --staged --worktree .
	mkdir -p "$DEST/addons"
	rm -rf "$DEST/addons/openui"
	cp -R "$ROOT/addons/openui" "$DEST/addons/openui"
	mkdir -p "$DEST/examples/integrations/godot-open-rpg"
	cp "$ROOT/examples/integrations/godot-open-rpg/integration.gd" "$DEST/examples/integrations/godot-open-rpg/integration.gd"
	cp "$ROOT/examples/integrations/godot-open-rpg/main.tscn" "$DEST/examples/integrations/godot-open-rpg/main.tscn"
	cp "$ROOT/examples/integrations/godot-open-rpg/"*.oui "$DEST/examples/integrations/godot-open-rpg/"
	cp "$ROOT/examples/integrations/demo_director.gd" "$ROOT/examples/integrations/stream_caption.gd" "$ROOT/examples/integrations/"*.gd.uid "$DEST/examples/integrations/"
	git -C "$DEST" apply "$ROOT/examples/integrations/godot-open-rpg/upstream.patch"
	printf 'Ready: %s\n' "$DEST"
	exit 0
fi

DEST="$DEST_ROOT/tps-demo"
if [[ ! -d "$DEST/.git" ]]; then
	git clone https://github.com/godotengine/tps-demo.git "$DEST"
fi
git -C "$DEST" fetch --quiet origin master
git -C "$DEST" checkout --quiet a82f15448e9b015440d3bbdf5e10801b260c4e9f
git -C "$DEST" restore --source=a82f15448e9b015440d3bbdf5e10801b260c4e9f --staged --worktree .
mkdir -p "$DEST/addons"
rm -rf "$DEST/addons/openui"
cp -R "$ROOT/addons/openui" "$DEST/addons/openui"
mkdir -p "$DEST/examples/integrations/tps-demo"
cp "$ROOT/examples/integrations/tps-demo/integration.gd" "$DEST/examples/integrations/tps-demo/integration.gd"
cp "$ROOT/examples/integrations/tps-demo/main.tscn" "$DEST/examples/integrations/tps-demo/main.tscn"
cp "$ROOT/examples/integrations/tps-demo/"*.oui "$DEST/examples/integrations/tps-demo/"
cp "$ROOT/examples/integrations/demo_director.gd" "$ROOT/examples/integrations/stream_caption.gd" "$ROOT/examples/integrations/"*.gd.uid "$DEST/examples/integrations/"
git -C "$DEST" apply "$ROOT/examples/integrations/tps-demo/upstream.patch"
printf 'Ready: %s\n' "$DEST"

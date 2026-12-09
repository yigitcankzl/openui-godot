#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DEST_ROOT="/home/kizil/Desktop/hackathon/burnthechat/games"
NAME="${1:-}"

if [[ "$NAME" != "tps-demo" ]]; then
	printf 'usage: %s tps-demo\n' "$0" >&2
	exit 2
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
cp "$ROOT/examples/integrations/tps-demo/upgrade_faster.oui" "$DEST/examples/integrations/tps-demo/upgrade_faster.oui"
git -C "$DEST" apply "$ROOT/examples/integrations/tps-demo/upstream.patch"
printf 'Ready: %s\n' "$DEST"

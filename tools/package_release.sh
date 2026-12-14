#!/usr/bin/env bash
# Builds the GitHub Release downloads from the committed tree (git HEAD, so the zips hold exactly
# what is tracked; local import caches are left out):
#   dist/release/openui-core.zip   addons/openui        (core: UI, streaming, editor dock)
#   dist/release/openui-world.zip  addons/openui_world  (optional: 3D world, themes, assets; needs core)
# Each zip holds one folder, addons/<name>/, with the license inside it: unzip into a Godot 4.4+
# project's root (or copy the folder into its addons/) and open the project. Prints both paths.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/dist/release"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
mkdir -p "$OUT"
cd "$ROOT"
if ! git diff --quiet HEAD -- addons; then
	echo "warning: addons/ has uncommitted changes; the zips hold the committed version" >&2
fi

# package <addon dir> <zip name>
package() {
	local addon="$1" zip="$OUT/$2"
	git archive --format=tar HEAD "addons/$addon" | tar -x -C "$STAGE"
	cp LICENSE "$STAGE/addons/$addon/LICENSE"
	rm -f "$zip"
	(cd "$STAGE" && zip -qrX "$zip" "addons/$addon")
	echo "$zip"
}

package openui openui-core.zip
package openui_world openui-world.zip

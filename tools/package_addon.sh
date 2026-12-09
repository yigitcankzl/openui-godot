#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ADDON_DIR="$ROOT/addons/openui"
PLUGIN_CFG="$ADDON_DIR/plugin.cfg"
DIST_DIR="$ROOT/dist"

if [[ ! -f "$PLUGIN_CFG" ]]; then
	echo "plugin.cfg not found at $PLUGIN_CFG" >&2
	exit 1
fi

VERSION="$(awk -F'"' '/^version=/{print $2; exit}' "$PLUGIN_CFG")"
if [[ -z "$VERSION" ]]; then
	echo "Could not read version from plugin.cfg" >&2
	exit 1
fi

ZIP_PATH="$DIST_DIR/openui-godot-addon-$VERSION.zip"
STAGE_DIR="$(mktemp -d)"
trap 'rm -rf "$STAGE_DIR"' EXIT

mkdir -p "$DIST_DIR" "$STAGE_DIR/addons"
cp -R "$ADDON_DIR" "$STAGE_DIR/addons/openui"
cp "$ROOT/LICENSE" "$STAGE_DIR/LICENSE"

EXCERPT_PATH="$STAGE_DIR/README_ASSET_EXCERPT.md"
cat > "$EXCERPT_PATH" <<'EOF'
# OpenUI for Godot (Addon Package)

This package contains only `addons/openui` plus the project license.

For installation, quick start, and links to full docs, see `addons/openui/README.md`.
EOF

rm -f "$ZIP_PATH"
(cd "$STAGE_DIR" && zip -qr "$ZIP_PATH" addons LICENSE README_ASSET_EXCERPT.md)
echo "$ZIP_PATH"

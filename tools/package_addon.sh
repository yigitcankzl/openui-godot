#!/usr/bin/env bash
# Packages the two addons into dist/ and prints both zip paths (core first, then world).
#   openui-godot-addon-<version>.zip        addons/openui (core renderer, UI only)
#   openui-godot-world-addon-<version>.zip  addons/openui_world (3D world, themes, assets; needs core)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIST_DIR="$ROOT/dist"
STAGE_ROOT="$(mktemp -d)"
trap 'rm -rf "$STAGE_ROOT"' EXIT
mkdir -p "$DIST_DIR"

addon_version() {
	local cfg="$ROOT/addons/$1/plugin.cfg"
	if [[ ! -f "$cfg" ]]; then
		echo "plugin.cfg not found at $cfg" >&2
		exit 1
	fi
	local version
	version="$(awk -F'"' '/^version=/{print $2; exit}' "$cfg")"
	if [[ -z "$version" ]]; then
		echo "Could not read version from $cfg" >&2
		exit 1
	fi
	echo "$version"
}

# package <addon dir name> <zip base name> <excerpt text>
package() {
	local addon="$1" base="$2" excerpt="$3"
	local version stage zip_path
	version="$(addon_version "$addon")"
	stage="$STAGE_ROOT/$addon"
	zip_path="$DIST_DIR/$base-$version.zip"
	mkdir -p "$stage/addons"
	cp -R "$ROOT/addons/$addon" "$stage/addons/$addon"
	cp "$ROOT/LICENSE" "$stage/LICENSE"
	printf '%s\n' "$excerpt" > "$stage/README_ASSET_EXCERPT.md"
	rm -f "$zip_path"
	(cd "$stage" && zip -qr "$zip_path" addons LICENSE README_ASSET_EXCERPT.md)
	echo "$zip_path"
}

package openui openui-godot-addon "# OpenUI for Godot (Core Addon Package)

This package contains only \`addons/openui\` plus the project license: the OpenUI Lang renderer for Godot UI.
For 3D worlds and themes, also install the OpenUI World package (\`addons/openui_world\`).

For installation, quick start, and links to full docs, see \`addons/openui/README.md\`."

package openui_world openui-godot-world-addon "# OpenUI for Godot (World Addon Package)

This package contains only \`addons/openui_world\` plus the project license: the 3D world view, world parts,
themes and their CC0 assets. It needs the core package (\`addons/openui\`) installed next to it.

For installation, quick start, and credits, see \`addons/openui_world/README.md\`."

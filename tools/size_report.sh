#!/usr/bin/env bash
# Prints the size of the optional 3D addon: unpacked bytes of addons/openui_world (tracked files only,
# so local import caches do not count), the biggest folders and files, and the release zip built by
# tools/package_release.sh. Rerun on any commit to compare (docs/SIZE.md).
#   tools/size_report.sh          sizes of the committed tree + dist/release/openui-world.zip
#   tools/size_report.sh --no-zip skip building the zips
set -euo pipefail
cd "$(dirname "$0")/.."

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
git archive --format=tar HEAD addons/openui_world | tar -x -C "$stage"

echo "commit $(git rev-parse --short HEAD)"
echo "addons/openui_world unpacked (du -sb, committed files): $(du -sb "$stage/addons/openui_world" | cut -f1) bytes, $(find "$stage/addons/openui_world" -type f | wc -l) files"
echo
echo "by folder (bytes):"
(cd "$stage/addons/openui_world" && du -sb assets/* themes/* | sort -rn | head -12) || true
echo
echo "largest files (bytes):"
(cd "$stage/addons/openui_world" && find . -type f -printf '%s\t%P\n' | sort -rn | head -10) || true

if [ "${1:-}" != "--no-zip" ]; then
	echo
	tools/package_release.sh >/dev/null
	echo "dist/release/openui-world.zip: $(stat -c %s dist/release/openui-world.zip) bytes"
	echo "dist/release/openui-core.zip:  $(stat -c %s dist/release/openui-core.zip) bytes"
fi

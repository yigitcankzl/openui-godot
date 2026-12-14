#!/usr/bin/env bash
# Turns the Playground's Ask box live in an exported web build (or back off with an empty URL).
#   tools/live-proxy/enable_ask.sh export/web https://openui-godot.yigitcankzl.dev/api
#   tools/live-proxy/enable_ask.sh export/web ""          # recorded answers only (the default)
# Rewrites the `window.OPENUI_ASK_PROXY = ...;` assignment the "Web" preset puts in index.html's
# head. OPENUI_WEB_PROXY (the other demos) is left untouched.
set -euo pipefail
dir="${1:?usage: enable_ask.sh <export dir> <proxy /api url or \"\">}"
url="${2-}"
page="$dir/index.html"
[[ -f "$page" ]] || { echo "no $page" >&2; exit 1; }
[[ -z "$url" || "$url" =~ ^https?://[A-Za-z0-9.:_/-]+$ ]] || { echo "not a plain http(s) URL: $url" >&2; exit 1; }
grep -q 'window.OPENUI_ASK_PROXY = ' "$page" || { echo "$page has no OPENUI_ASK_PROXY line (exported before the Ask box?)" >&2; exit 1; }
url="${url%/}"
sed -i -E "s#window\.OPENUI_ASK_PROXY = [^;]*;#window.OPENUI_ASK_PROXY = \"${url}\";#" "$page"
grep -o 'window.OPENUI_ASK_PROXY = [^;]*;' "$page"

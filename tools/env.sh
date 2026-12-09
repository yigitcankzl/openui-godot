# source this: keeps Godot's user data inside the repo (sandbox-friendly) and sets $GODOT.
# $GODOT resolution: existing $GODOT, then tools/godot (local wrapper, gitignored), then `godot`, then `godot4` on PATH.
_openui_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export XDG_DATA_HOME="$_openui_root/.home/data"
export XDG_CONFIG_HOME="$_openui_root/.home/config"
export XDG_CACHE_HOME="$_openui_root/.home/cache"
if [ -n "${GODOT:-}" ] && command -v "$GODOT" >/dev/null 2>&1; then :
elif [ -x "$_openui_root/tools/godot" ]; then GODOT="$_openui_root/tools/godot"
elif command -v godot >/dev/null 2>&1; then GODOT="$(command -v godot)"
elif command -v godot4 >/dev/null 2>&1; then GODOT="$(command -v godot4)"
else
	unset GODOT
	echo "tools/env.sh: Godot 4.7 not found. Install it from https://godotengine.org/download, then either put it on PATH as 'godot' or run: export GODOT=/path/to/Godot_v4.7-stable_linux.x86_64" >&2
	unset _openui_root
	return 1 2>/dev/null || exit 1
fi
export GODOT
unset _openui_root

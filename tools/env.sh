# source this: keeps Godot's user data inside the repo (sandbox-friendly)
export XDG_DATA_HOME="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/.home/data"
export XDG_CONFIG_HOME="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/.home/config"
export XDG_CACHE_HOME="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/.home/cache"
export GODOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/godot"

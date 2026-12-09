# OpenUI in `godotengine/tps-demo`

Pinned upstream commit: `a82f15448e9b015440d3bbdf5e10801b260c4e9f` (Godot 4.7).

This keeps the official TPS level and player scene, then adds an in-world
SubViewport terminal near the spawn point. The terminal streams
`upgrade_faster.oui`, runs Query/Mutation tools against a real weapon state,
and writes fire rate, damage, and ammo to the live player. The HUD mirrors the
same state so the effect is visible while playing.

Upstream attribution: `godotengine/tps-demo`, Copyright Juan Linietsky,
Fernando Miguel Calabró, and Godot contributors. Code is MIT; assets and music
are CC-BY 3.0. This integration preserves those notices and adds only MIT
OpenUI code. Run `tools/games/setup.sh tps-demo` from the OpenUI repository to
clone the pinned commit, copy the addon, apply the patch, and install these
files. Launch with `-- replay` for an offline recording.

Integration game-side code: 3 patched lines in `player/player.gd`; 237 lines
of new integration GDScript (terminal framing, replay stream, tools, HUD delta,
and shot staging hooks).

Showcase shots:
- `docs/shots/game-tps-demo-before.png`
- `docs/shots/game-tps-demo-after.png`

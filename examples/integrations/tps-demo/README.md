# OpenUI in `godotengine/tps-demo`

Pinned upstream commit: `a82f15448e9b015440d3bbdf5e10801b260c4e9f` (Godot 4.7).

This keeps the official TPS level and player scene, then adds an in-world SubViewport terminal near
the spawn point. The terminal is themed after the demo's own menu: a `HoloTheme` subclass of
`OpenUITheme` uses skewed translucent boxes, white hairlines, the cyan focus colour of
`menu/button_focus.tres`, and the menu's PT Sans Bold font. Each upgrade card shows its stat deltas
as chips (fire interval, rate, magazine, damage).

The terminal streams `upgrade_faster.oui` and runs Query/Mutation tools against a real weapon
state; Buy writes fire rate, damage and ammo to the live player (`FireCooldown`, ammo and damage
meta). A HUD in the same style shows the weapon name, rounds per second, damage and magazine as
bars with the change from the base weapon (for example `+100%`), plus an ammo counter.

Upstream attribution: `godotengine/tps-demo`, Copyright Juan Linietsky,
Fernando Miguel Calabró, and Godot contributors. Code is MIT; assets and music
are CC-BY 3.0 (the menu font is OFL). This integration preserves those notices and adds only MIT
OpenUI code. Run `tools/games/setup.sh tps-demo` from the OpenUI repository to
clone the pinned commit, copy the addon, apply the patch, and install these
files. The `.oui` recording works offline.

Integration game-side code: 3 patched lines in `player/player.gd`; 340 lines
of new integration GDScript (holo theme, terminal, replay stream, tools, HUD with deltas, and demo
staging).

Clip and shots: `tools/record_integration_clips.sh tps-demo` sets up the clone, records a 1280x720,
30 fps Movie Maker take into `video/integrations/tps-demo.mp4` (gitignored) and rewrites the two shots.
The take streams the committed `.oui` replay (the panel carries a RECORDED REPLAY chip), then
clicks one button through `Viewport.push_input`; `../demo_director.gd` only runs with `OPENUI_DEMO=1`.

Showcase shots:
- `docs/shots/game-tps-demo-before.png` (panel streamed, before the click)
- `docs/shots/game-tps-demo-after.png` (about a second after the click)

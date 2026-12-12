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

## In the level itself: `ambush.oui`

Press **P** (or record with `BEAT=world`) and a hand-authored OpenUI Lang answer to "Set up an ambush in
the cargo hall: three robots behind cover, alarm flares" streams into the level through
`OpenUISceneRenderer`. The game registers `Robot(at, facing?)` (the level's own `red_robot.tscn`, added
to `SpawnedNodes` like the level's spawner, with its own AI: within 20 m it turns, approaches and fires),
`Cover(kind, at, turn?)` (container, crates, barrel or gas tanks copied from the level's `props.glb`,
with box collision) and `Flare(at, color?)` (the level's light stick with a white, cyan, orange or red light). Each `at:
[x, z]` is dropped onto the hall floor with a ray; cover drops in and every new object gets a short cyan rim pulse as it lands. The
answer is hand-authored, not a model recording, and the overlay says so. For the recorded beat the
player waits up on the spawn walkway, outside the robots' detection range, so they hold their posts.

`tools/games/ingame_smoke.sh tps-demo` streams it at 1, 4 and 13 characters per chunk and checks the
spawned nodes (classes, floor positions, parents) against a one-shot parse.

Integration game-side code: 3 patched lines in `player/player.gd`; 574 lines of new integration
GDScript (holo theme, terminal, replay stream, tools, HUD with deltas, the encounter renderer, its
self-test, and demo staging).

Clip and shots: `tools/record_integration_clips.sh tps-demo` sets up the clone, records a 1280x720,
30 fps Movie Maker take into `video/integrations/tps-demo.mp4` (gitignored) and rewrites the two shots.
The take streams the committed `.oui` replay (the panel carries a RECORDED REPLAY chip), then
clicks one button through `Viewport.push_input`; `../demo_director.gd` only runs with `OPENUI_DEMO=1`.

Showcase shots:
- `docs/shots/game-tps-demo-before.png` (panel streamed, before the click)
- `docs/shots/game-tps-demo-after.png` (about a second after the click)
- `docs/shots/game-tps-demo-world.png` (the ambush, `BEAT=world`)

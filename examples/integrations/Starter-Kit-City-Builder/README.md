# OpenUI in `KenneyNL/Starter-Kit-City-Builder`

Pinned upstream commit: `4535092b740b378b700efd9df9e27a631815b84a` (Godot 4.6; opens in Godot 4.7).

The existing 3D city builder remains the game; the integration loads the game's own sample city
(`sample map/map.res`). OpenUI adds a City Advisor panel styled like Kenney's flat UI: a
`KenneyTheme` subclass of `OpenUITheme` gives white rounded cards with a darker bottom lip, and the
game's Lilita One font is used for everything. Each suggestion card shows an isometric thumbnail of
the structure, its real price, and a Build button.

Its Query reads the live `DataMap.cash`, structure prices and thumbnail paths. Build runs a
`build_structure` Mutation that places the structure on the named lot exactly like the game's own
build action (GridMap cell plus cash, so the `$` HUD drops), pops the model in, floats the cost
over the lot and glides the game's camera rig toward it. While the pointer is over the panel the
Builder stops processing, so a press on Build is not also a map click.

Thumbnails in `thumbs/` are renders of the upstream CC0 models made by
`tools/games/render_city_thumbs.gd` (run inside the clone under xvfb).

Upstream attribution: Kenney Starter Kit City Builder, MIT Copyright (c) 2026 Kenney. The upstream README and LICENSE.md identify the included 2D sprites, 3D models, and sound effects as CC0. Run `tools/games/setup.sh Starter-Kit-City-Builder` to clone the pinned commit, copy OpenUI, apply the patch, and install these files. The `.oui` recording works offline; live LLM use remains optional through the existing client.

Integration game-side code: 0 patched lines; 250 lines of new integration GDScript (sample city,
Kenney theme, panel, replay stream, city Query, build Mutation with pop-in, and demo staging).

Clip and shots: `tools/record_integration_clips.sh Starter-Kit-City-Builder` sets up the clone, records a 1280x720,
30 fps Movie Maker take into `video/integrations/Starter-Kit-City-Builder.mp4` (gitignored) and rewrites the two shots.
The take streams the committed `.oui` replay (the panel carries a RECORDED REPLAY chip), then
clicks one button through `Viewport.push_input`; `../demo_director.gd` only runs with `OPENUI_DEMO=1`.

Showcase shots:
- `docs/shots/game-Starter-Kit-City-Builder-before.png` (panel streamed, before the click)
- `docs/shots/game-Starter-Kit-City-Builder-after.png` (about a second after the click)

# OpenUI in `GDQuest/godot-open-rpg`

Pinned upstream commit: `d59f2f71bc046ac53239a4e590861269e7100a36` (Godot 4.7.2+).

The existing town and Smith NPC remain the game. OpenUI adds a Smith's Counter panel in the town's
pixel style: the navy `#262b44` of the game's own dialogue box, a cream border, square chamfered
corners without anti-aliasing (a `PixelTheme` subclass of `OpenUITheme`), and the game's
Kenney Pixel font. Item cards show the game's own wand icons (paths come from the Query via
`Inventory.get_item_icon`), a price and a Buy button.

Its Query reads the game's real `Inventory.restore()` resource; Buy mutations remove coins, add the
wand, save the resource, and let the existing inventory bar react to `item_changed`. The bought
wand also pops up over the player.

Upstream attribution: GDQuest Open RPG, MIT, Copyright (c) 2018 GDQuest.
External assets are credited by the upstream `CREDITS.md`: Kenney Tiny Town,
Tiny Dungeon, and related packs are CC0; the included audio is also CC0.
Run `tools/games/setup.sh godot-open-rpg` to clone the pinned commit, copy
OpenUI, apply the patch, and install these files. The `.oui` recording works
offline; live LLM use remains optional through the existing client. Demo runs reset the purse to
20 coins and no wands so every take starts the same.

## On the town's gameboard: `market_day.oui`

Press **P** (or record with `BEAT=world`) and a hand-authored OpenUI Lang answer to "Set up a market day
in the square: a merchant, a guard, the elder, and a prize chest" streams onto the town through
`OpenUISceneRenderer`. The game registers `NPC(name, look, cell, says)` (the game's `Gamepiece` with one
of its character sprites and a conversation `Interaction` whose Dialogic timeline is built from `says`),
`Chest(cell, item, amount?)` (its treasure chest) and `Pickup(cell, item, amount?)` (its pickup
trigger). Pieces snap to their cells and register on the gameboard like hand-placed ones, so the player
can walk up and talk, open the chest or collect the coins. The recorded beat then runs the merchant's
interaction: her streamed line plays in the town's own dialogue box. The answer is hand-authored, not a
model recording, and the overlay says so.

`tools/games/ingame_smoke.sh godot-open-rpg` streams it at 1, 4 and 13 characters per chunk and checks
the placed pieces, the merchant's cell and timeline and the chest's item against a one-shot parse.

Integration game-side code: 0 patched lines; 410 lines of new integration GDScript (cutscene skip,
pixel theme, panel, replay stream, inventory Query/Mutation tools, the market renderer, its self-test,
and demo staging).

Clip and shots: `tools/record_integration_clips.sh godot-open-rpg` sets up the clone, records a 1280x720,
30 fps Movie Maker take into `video/integrations/godot-open-rpg.mp4` (gitignored) and rewrites the two shots.
The take streams the committed `.oui` replay (the panel carries a RECORDED REPLAY chip), then
clicks one button through `Viewport.push_input`; `../demo_director.gd` only runs with `OPENUI_DEMO=1`.

Showcase shots:
- `docs/shots/game-godot-open-rpg-before.png` (panel streamed, before the click)
- `docs/shots/game-godot-open-rpg-after.png` (about a second after the click)
- `docs/shots/game-godot-open-rpg-world.png` (market day, `BEAT=world`)

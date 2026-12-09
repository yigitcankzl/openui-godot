# OpenUI in `GDQuest/godot-open-rpg`

Pinned upstream commit: `d59f2f71bc046ac53239a4e590861269e7100a36` (Godot 4.7.2+).

The existing town and Smith NPC remain the game. OpenUI adds a Smith counter
panel whose offline replay is streamed into native controls. Its Query reads
the game's real `Inventory.restore()` resource; Buy mutations remove coins,
add a wand, save the resource, and let the existing inventory bar react to
`item_changed`.

Upstream attribution: GDQuest Open RPG, MIT, Copyright (c) 2018 GDQuest.
External assets are credited by the upstream `CREDITS.md`: Kenney Tiny Town,
Tiny Dungeon, and related packs are CC0; the included audio is also CC0.
Run `tools/games/setup.sh godot-open-rpg` to clone the pinned commit, copy
OpenUI, apply the patch, and install these files. The `.oui` recording works
offline; live LLM use remains optional through the existing client.

Integration game-side code: 0 patched lines; 177 lines of new integration
GDScript (cutscene skip for integration scene, pixel-styled panel, replay
stream, inventory Query/Mutation tools, and shot staging hooks).

Showcase shots:
- `docs/shots/game-godot-open-rpg-before.png`
- `docs/shots/game-godot-open-rpg-after.png`

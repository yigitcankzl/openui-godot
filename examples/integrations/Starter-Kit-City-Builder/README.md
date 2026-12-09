# OpenUI in `KenneyNL/Starter-Kit-City-Builder`

Pinned upstream commit: `4535092b740b378b700efd9df9e27a631815b84a` (Godot 4.6; opens in Godot 4.7).

The existing 3D city builder remains the game. OpenUI adds an advisor panel with an offline replay. Its Query reads the live `DataMap.cash`, selected builder index, and structure prices. Selecting a card calls the existing builder's `update_structure()` so the game's real preview changes immediately.

Upstream attribution: Kenney Starter Kit City Builder, MIT Copyright (c) 2026 Kenney. The upstream README and LICENSE.md identify the included 2D sprites, 3D models, and sound effects as CC0. Run `tools/games/setup.sh Starter-Kit-City-Builder` to clone the pinned commit, copy OpenUI, apply the patch, and install these files. The `.oui` recording works offline; live LLM use remains optional through the existing client.

Integration game-side code: 0 patched lines; 198 lines of new integration GDScript (prebuilt town staging, Kenney-styled advisor panel, replay stream, city Query, selector Mutation tools, and shot hooks).

Showcase shots:
- `docs/shots/game-Starter-Kit-City-Builder-before.png`
- `docs/shots/game-Starter-Kit-City-Builder-after.png`

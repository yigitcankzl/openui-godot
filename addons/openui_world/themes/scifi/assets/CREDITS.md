# Sci-fi theme credits

- `models/` — the enemy and item models, all CC0 1.0 (`models/LICENSE.txt`): Quaternius Sci-Fi Essentials Kit (Eye Drone and Quad Shell enemies; rifle, sniper rifle, revolver, mine, health tube, chest, ammo box, crate), Quaternius Modular Sci-Fi MegaKit (Scolitex alien, access point), Quaternius Ultimate Space Kit (Mech 3 walker, pickup jar), a Quaternius crystal from poly.pizza, Kenney Space Kit (laser sabre). Textures were downsized for the repo. `props/enemy_<key>.tscn` and `props/item_<key>.tscn` place them (`tools/scifi_art/build_scifi_models.gd`); enemies are drawn as holograms over the model, items as they are.
- `props/prop_*.res` — scenery holograms baked by `tools/scifi_art/bake_scifi_props.gd` from CC0 models (geometry only, no textures shipped): Quaternius poly.pizza models (blob and spiral trees, rock, industrial tower, house pod, dome, water tank, crystal, sci-fi pod, banner), Quaternius Modular Sci-Fi MegaKit (door frame, broken wall, computer), Quaternius Sci-Fi Essentials (barrels), Quaternius Ultimate Space Kit (astronaut), KayKit Space Base Bits (space truck), Kenney Space Kit (portal), and the dungeon theme's bridge. `props/land_<kind>.res` are the map chart's landmarks, baked the same way (tower, coral tree, dome, scaffold, bridge, rock spire, radar mast).
- The bay around the table (`scifi_dressing.gd`, the station walls in `scifi_stage.gd`) uses `models/` too: Quaternius Modular Sci-Fi MegaKit wall panels, pipe columns, terminal and barrels, and Quaternius Sci-Fi Essentials crates, shelving, locker and barrel, all CC0 1.0.
- The console bezel, holo emitters and rim readouts are built in `scifi_dressing.gd` from Godot primitives and the theme's own shaders.
- `textures/*.png` — glyphs, reticle, chevron, console screen and 9-patch frames drawn by `tools/scifi_art/gen_scifi_art.py` (no third-party art).
- `shaders/*.gdshader` — written for this project.
- `fonts/ChakraPetch-*.ttf` — Chakra Petch by Cadson Demak, SIL Open Font License 1.1 (`fonts/OFL-ChakraPetch.txt`).
- `fonts/JetBrainsMono.ttf` — JetBrains Mono (variable) by JetBrains, SIL Open Font License 1.1 (`fonts/OFL-JetBrainsMono.txt`).

No audio is bundled with this theme.

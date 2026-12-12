# Sci-fi theme credits

- Enemies and scenery are the dungeon theme's own CC0 models (KayKit Skeletons and the `themes/dungeon/scenery/` miniatures; see the [shared credits](../../../assets/CREDITS.md)), projected at run time as holograms by `scifi_skin.gd` and `shaders/holo*.gdshader`.
- `models/` — the item and bay models, all CC0 1.0 (`models/LICENSE.txt`): Quaternius Sci-Fi Essentials Kit (Eye Drone, used as the helmet; rifle, sniper rifle, revolver, mine, health tube, chest, ammo box, crate), Quaternius Modular Sci-Fi MegaKit (access point), Quaternius Ultimate Space Kit (pickup jar), a Quaternius crystal from poly.pizza, Kenney Space Kit (laser sabre). Textures were downsized for the repo. `props/item_<key>.tscn` place them (`tools/scifi_art/build_scifi_models.gd`).
- `props/land_<kind>.res` — the map chart's landmark holograms, baked by `tools/scifi_art/bake_scifi_props.gd` from CC0 models (geometry only, no textures shipped): Quaternius poly.pizza models (industrial towers, coral tree, dome, rock spire, radar mast) and the dungeon theme's bridge.
- The bay around the table (`scifi_dressing.gd`, the station walls in `scifi_stage.gd`) uses `models/` too: Quaternius Modular Sci-Fi MegaKit wall panels, pipe columns, terminal and barrels, and Quaternius Sci-Fi Essentials crates, shelving, locker and barrel, all CC0 1.0.
- The console bezel, holo emitters and rim readouts are built in `scifi_dressing.gd` from Godot primitives and the theme's own shaders.
- `textures/*.png` — glyphs, reticle, chevron, console screen and 9-patch frames drawn by `tools/scifi_art/gen_scifi_art.py` (no third-party art).
- `shaders/*.gdshader` — written for this project.
- `fonts/ChakraPetch-*.ttf` — Chakra Petch by Cadson Demak, SIL Open Font License 1.1 (`fonts/OFL-ChakraPetch.txt`).
- `fonts/JetBrainsMono.ttf` — JetBrains Mono (variable) by JetBrains, SIL Open Font License 1.1 (`fonts/OFL-JetBrainsMono.txt`).

No audio is bundled with this theme.

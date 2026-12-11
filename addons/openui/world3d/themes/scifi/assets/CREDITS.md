# Sci-fi theme credits

- `models/` — the enemy and item models, all CC0 1.0 (`models/LICENSE.txt`): Quaternius Sci-Fi Essentials Kit (Trilobite, Eye Drone and Quad Shell enemies; rifle, sniper rifle, revolver, mine, health tube, chest, ammo box, crate), Quaternius Modular Sci-Fi MegaKit (access point), Quaternius Ultimate Space Kit (pickup jar) and Quaternius models from poly.pizza (flying robot, crystal), Kenney Space Kit (laser sabre). Textures were downsized for the repo. `props/enemy_<key>.tscn` and `props/item_<key>.tscn` place them (`tools/scifi_art/build_scifi_models.gd`); enemies are drawn as holograms over the model, items as they are.
- `props/prop_*.res` — scenery holograms baked by `tools/scifi_art/bake_scifi_props.gd` from CC0 models (geometry only, no textures shipped): Quaternius poly.pizza models (blob and spiral trees, rock, industrial tower, house pod, dome, water tank, crystal, sci-fi pod, banner), Quaternius Modular Sci-Fi MegaKit (door frame, broken wall, computer), Quaternius Sci-Fi Essentials (barrels), Quaternius Ultimate Space Kit (astronaut), KayKit Space Base Bits (space truck), Kenney Space Kit (portal), and the dungeon theme's bridge.
- `props/dressing/cargo_A_stacked`, `structure_tall`, `lights` (+ `spacebits_texture.png`) — KayKit Space Base Bits 1.0 by Kay Lousberg, CC0 1.0; `props/dressing/robot.obj` — Kenney Space Kit (www.kenney.nl), CC0 1.0 (`props/dressing/LICENSE-kenney-space-kit.txt`). Shown as dark silhouettes on the deck behind the table.
- The console bezel, holo emitters and rim readouts are built in `scifi_dressing.gd` from Godot primitives and the theme's own shaders.
- `textures/*.png` — glyphs, reticle, chevron, console screen and 9-patch frames drawn by `tools/scifi_art/gen_scifi_art.py` (no third-party art).
- `shaders/*.gdshader` — written for this project.
- `fonts/ChakraPetch-*.ttf` — Chakra Petch by Cadson Demak, SIL Open Font License 1.1 (`fonts/OFL-ChakraPetch.txt`).
- `fonts/JetBrainsMono.ttf` — JetBrains Mono (variable) by JetBrains, SIL Open Font License 1.1 (`fonts/OFL-JetBrainsMono.txt`).

No audio is bundled with this theme.

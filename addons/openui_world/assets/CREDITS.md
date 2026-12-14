# World3D asset credits

The bundled dungeon theme uses only CC0 assets already shipped with this repository:

- KayKit Dungeon Remastered 1.0 by Kay Lousberg — CC0 1.0, license in `kaykit_dungeon/LICENSE.txt`.
- KayKit Character Pack: Adventurers 1.0 by Kay Lousberg — CC0 1.0, license in `kaykit_adventurers/LICENSE.txt`.
- KayKit skeleton models — CC0 1.0, license in `assets/kaykit_skeletons/LICENSE.txt`.
- The six rigged `.glb` characters (`kaykit_skeletons/Skeleton_*.glb`, `kaykit_adventurers/characters/*.glb`) are trimmed to the animation clips the addon plays (idle variants, `Hit_A`, `Death_A`, `Cheer`, `Interact`) by `tools/strip_glb_animations.py`; meshes, rigs and textures are unchanged (docs/SIZE.md).
- IM FELL English / IM FELL English SC fonts — SIL Open Font License 1.1, license beside `assets/fonts/im_fell_english*`.

## Dungeon theme (`themes/dungeon/`)

- Pirata One (display) by Rodrigo Fuenzalida and Spectral (UI/body) by Production Type — SIL Open Font License 1.1, from the Google Fonts repository; license texts in `themes/dungeon/fonts/OFL-*.txt`.
- `themes/dungeon/props/coin*.gltf.glb` — coin and coin-stack models from KayKit Dungeon Remastered 1.0 by Kay Lousberg, CC0 1.0 (same license as `kaykit_dungeon/LICENSE.txt`).
- `themes/dungeon/props/dressing/` (the game-master's tavern corner): `candle_triple`, `skull_candle`, `lantern_hanging`, `lantern_standing`, `bench`, `candle_melted`, `candle_thin` from KayKit Halloween Bits 1.0 by Kay Lousberg, and `shelf_small_candles`, `banner_patternA_red` from KayKit Dungeon Remastered 1.0, all CC0 1.0 (license in `props/dressing/LICENSE.txt`). The books, scrolls, dice tower, dice bag, rug and the marker drawing on the battle mat are built in `dungeon_stage.gd` from Godot primitives and generated textures.
- `themes/dungeon/scenery/models/halloween/` — trees, arches and post from KayKit Halloween Bits 1.0 by Kay Lousberg, CC0 1.0 (`LICENSE.txt` beside them). `themes/dungeon/scenery/models/dungeon/` — rubble, broken wall, barrels, crates, banner, plank floor and box from KayKit Dungeon Remastered 1.0, CC0 1.0 (`LICENSE.txt` beside them). The scenery pieces (`scenery/<key>.tscn`) are composed from these and Godot primitives by `tools/dungeon_art/build_scenery.gd`; the statue is the KayKit Adventurers Barbarian posed and carved in stone. The water and portal shaders are authored for this repository.
- The reliquary (`props/relic.tscn`), great helm (`props/helmet.tscn`), coin-pile arrangement and the painted-miniature shader (`figure.gdshader`) were authored for this repository from Godot primitives; no third-party geometry.

## Theme sounds (`themes/<id>/sounds/`)

All CC0 1.0, renamed by what they do (`tick`, `complete`, `spawn`, `roll`, `switch`, `click`):

- [Interface Sounds](https://opengameart.org/content/interface-sounds) by Kenney (www.kenney.nl), CC0 1.0. Paper: `tick_002`, `scratch_001`, `click_003`, `minimize_001`. Sci-fi: `tick_004`, `select_001`, `maximize_008`, `click_001`, `switch_002`. Dungeon: `tick_001`, `drop_001`, `click_005`, `open_001`.
- [RPG Sound Pack](https://opengameart.org/content/rpg-sound-pack) on OpenGameArt, CC0 1.0: `inventory/wood-small.wav` (paper and dungeon `roll`) and `inventory/metal-small1.wav` (sci-fi `roll`), converted to Ogg Vorbis.
- Paper `spawn.ogg` is `assets/audio/note_pin.ogg` (`bookFlip1.ogg`) and dungeon `spawn.ogg` is `assets/audio/stamp_thud.ogg` (`bookPlace1.ogg`), both from [Kenney RPG Audio](https://kenney.nl/assets/rpg-audio), CC0 1.0 (see `assets/audio/CREDITS.md`).

## Sci-fi theme (`themes/scifi/`)

- `themes/scifi/models/` and `props/prop_<key>.res` — Quaternius (Sci-Fi Essentials Kit, Modular Sci-Fi MegaKit, Ultimate Space Kit, poly.pizza models), KayKit Space Base Bits and Kenney Space Kit, all CC0 1.0; see `themes/scifi/assets/CREDITS.md`.

## Paper theme (`themes/paper/`)

- The paper and sci-fi themes restyle the dungeon theme's skeletons, wares and scenery with their own shaders. The few paper cut-outs left (`cutouts/item_coin_purse`, `item_crate`, `item_lantern`, `land_*`) are inked renders of CC0 KayKit and Quaternius models (`tools/paper_art/render_models.gd` + `ink_pass.py`); only the renders are shipped. Per-model sources are in the [paper credits](../themes/paper/assets/CREDITS.md).

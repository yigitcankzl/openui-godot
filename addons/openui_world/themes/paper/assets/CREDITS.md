# Paper theme credits

- Enemies, wares and scenery are the dungeon theme's own CC0 models (KayKit Skeletons, the dungeon item models and `themes/dungeon/scenery/` miniatures; see the [shared credits](../../../assets/CREDITS.md)), redrawn as folded card at run time by `shaders/papercraft.gdshader` and `shaders/ink_outline.gdshader` (written for this project). No model ships with this theme.
- Cut-outs still shipped as renders of CC0 3D models, inked and coloured for print by `tools/paper_art/render_models.gd` and `tools/paper_art/ink_pass.py` (the models are read from the download folder at render time), all CC0 1.0: `item_coin_purse` (Quaternius **Fantasy Props MegaKit**, Standard), `item_crate` (Quaternius **Medieval Village MegaKit**, Standard), `item_lantern` (KayKit Halloween Bits 1.0 by Kay Lousberg), and the `land_*` map landmarks except `land_river` and `land_pawn` (KayKit Medieval Hexagon Pack 1.0 by Kay Lousberg: tower, house, pines, mountain, mine).
  Quaternius packs: https://quaternius.com (itch.io: quaternius.itch.io). KayKit: https://kaylousberg.com, https://github.com/KayKit-Game-Assets.
- The other cut-outs (page, map sheet, cards, HUD strips, coins, icons, `prop_river`, `prop_ground`, `land_river`, `land_pawn`, the not-yet-drawn standee) are drawn for this project by `tools/paper_art/gen_paper_art.py` (procedural ink strokes, no third-party art). Style follows Kenney's Scribble Dungeons (CC0); none of its files are shipped.
- `textures/paper_grain.png`, `textures/paper_normal.png` — cropped and resized from ambientCG **Paper001** (https://ambientcg.com/a/Paper001), CC0 1.0.
- `textures/paper_fibre.jpg`, `textures/paper_fibre_normal.jpg` — resized from ambientCG **Paper001** (https://ambientcg.com/a/Paper001), CC0 1.0; `textures/kraft.jpg` — resized from ambientCG **Cardboard002** (https://ambientcg.com/a/Cardboard002), CC0 1.0.
- The book's spine, ribbon and page block, the desk things (ink pot, quill, pencil, closed books) and the pop-up hills and tree line (`cutouts/popup_*.png`, drawn by `gen_paper_art.py`) are built in `paper_dressing.gd`; no third-party geometry.
- `fonts/DMSerifDisplay-*.ttf` — DM Serif Display by Colophon Foundry, SIL Open Font License 1.1 (`fonts/OFL-DMSerifDisplay.txt`).
- `fonts/Karla.ttf` — Karla by Jonny Pinhorn, SIL Open Font License 1.1 (`fonts/OFL-Karla.txt`).

No audio is bundled with this theme.

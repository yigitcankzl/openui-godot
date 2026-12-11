# Paper theme credits

- Figure cut-outs (`cutouts/enemy_*`, `item_*`, `prop_<key>` scenery, `land_*` map landmarks except `land_river` and `land_pawn`) are renders of CC0 3D models, inked and coloured for print by `tools/paper_art/render_models.gd` and `tools/paper_art/ink_pass.py`. Only the PNG renders are shipped; the models are read from the download folder at render time. Sources, all CC0 1.0:
  - enemies: KayKit Skeletons 1.0 by Kay Lousberg (the same models as `assets/kaykit_skeletons/`, with their blade and shield);
  - items: KayKit Dungeon Remastered 1.0 (chest, potion bottle), KayKit Character Pack Adventurers 1.0 (staff, crossbow; the knight's helmet), KayKit Halloween Bits 1.0 (lantern), all by Kay Lousberg; Quaternius **Fantasy Props MegaKit** (Standard) (sword, axe, shield, coin bag, scroll, chalice) and Quaternius **Medieval Village MegaKit** (Standard) (crate);
  - scenery: the dungeon theme's miniatures (`themes/dungeon/scenery/`: bridge, tent, campfire, statue, crystal, wall ruin, signpost; KayKit models and primitives), KayKit Medieval Hexagon Pack 1.0 by Kay Lousberg (tower, gate, house, well; map tower, house, pines, mountain, mine), KayKit Halloween Bits 1.0 (portal arch), Quaternius **Stylized Nature MegaKit** (Standard) (tree, pine, rock), Quaternius Fantasy Props MegaKit (barrel, crate, banner) and Medieval Village MegaKit (cart).
  Quaternius packs: https://quaternius.com (itch.io: quaternius.itch.io). KayKit: https://kaylousberg.com, https://github.com/KayKit-Game-Assets.
- The other cut-outs (page, map sheet, cards, HUD strips, coins, icons, `prop_river`, `prop_ground`, `land_river`, `land_pawn`, the not-yet-drawn standee) are drawn for this project by `tools/paper_art/gen_paper_art.py` (procedural ink strokes, no third-party art). Style follows Kenney's Scribble Dungeons (CC0); none of its files are shipped.
- `textures/paper_grain.png`, `textures/paper_normal.png` — cropped and resized from ambientCG **Paper001** (https://ambientcg.com/a/Paper001), CC0 1.0.
- `textures/paper_fibre.jpg`, `textures/paper_fibre_normal.jpg` — resized from ambientCG **Paper001** (https://ambientcg.com/a/Paper001), CC0 1.0; `textures/kraft.jpg` — resized from ambientCG **Cardboard002** (https://ambientcg.com/a/Cardboard002), CC0 1.0.
- The book's spine, ribbon and page block, the desk things (ink pot, quill, pencil, closed books) and the pop-up hills and tree line (`cutouts/popup_*.png`, drawn by `gen_paper_art.py`) are built in `paper_dressing.gd`; no third-party geometry.
- `fonts/DMSerifDisplay-*.ttf` — DM Serif Display by Colophon Foundry, SIL Open Font License 1.1 (`fonts/OFL-DMSerifDisplay.txt`).
- `fonts/Karla.ttf` — Karla by Jonny Pinhorn, SIL Open Font License 1.1 (`fonts/OFL-Karla.txt`).

No audio is bundled with this theme.

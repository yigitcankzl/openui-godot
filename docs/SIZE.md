# Size of the 3D world addon

`addons/openui_world` (optional; the core `addons/openui` is unchanged) was trimmed without changing
what the 3D world looks like.

| | before (`0bb49d2`) | after |
|---|---:|---:|
| `addons/openui_world` unpacked (committed files, `du -sb`) | 41,084,859 bytes, 523 files | 17,681,834 bytes, 510 files |
| `dist/release/openui-world.zip` (`tools/package_release.sh`) | 16,924,877 bytes | 9,180,761 bytes |
| the four skeleton rigs as imported (`.godot/imported/*.scn`, what the web export packs) | 7,298,506 bytes | 1,060,171 bytes |

Rerun the numbers on any commit:

```sh
tools/size_report.sh            # unpacked size, biggest folders and files, and both release zips
git checkout 0bb49d2 && tools/size_report.sh && git checkout -   # the "before" column
```

The last row is `ls -l .godot/imported/Skeleton_*.glb-*.scn` after an import (the addon copies; the
repo-root copies are imported too and did not change).

The web pack ships the addon's four skeleton rigs (it excludes the repo-root copies and the addon's
two adventurers). Re-exported with the "Web" preset on December 14, `export/web/index.pck` went from
25,999,984 bytes (0.3.0 export) to 19,387,932 bytes; `index.wasm` and `index.js` are the engine and
did not change.

## What changed

1. **Animation clips nobody plays.** The four KayKit skeletons and the two KayKit adventurers carried
   76-95 clips each, about 2 MB of keyframes per file. The addon plays only these:
   - the idle (`Idle_Combat`, `Idle`, `2H_Melee_Idle`, `Unarmed_Idle`, first one found:
     `parts/enemy.gd`, `openui_world_baker.gd`, `themes/paper/paper_kit.gd`,
     `themes/scifi/scifi_skin.gd`);
   - `Hit_A` and `Death_A` (`parts/enemy.gd`);
   - `Cheer`, which the statue bake poses (`tools/dungeon_art/build_scenery.gd`);
   - `Interact`, which the tavern NPCs use (they load the repo-root copy, but an addon-only install
     mirrors the addon's assets into `res://assets/`).

   `tools/strip_glb_animations.py --keep <clips> file.glb` removes the other clips and the buffer
   data only they used. Meshes, skins, nodes, materials and the embedded texture stay byte for byte
   the same. The six files went from 25.5 MB to 3.9 MB. The repo-root `assets/` copies, which the
   examples use, are not changed.
2. **Files nothing loads.** Four KayKit dungeon models (`table_long_tablecloth_decorated_A`,
   `table_medium_tablecloth_decorated_B`, `sword_shield`, `shelf_large`), the dungeon theme's
   `coin_stack_large` / `coin_stack_medium`, their extracted textures and `Spectral-Italic.ttf`.
   They were checked against static paths and built ones (`openui_world_assets.gd`,
   `openui_world_components.gd`, `dungeon_stage.gd`, the theme kits) in `addons/`, `examples/`,
   `tests/` and `tools/`. Many paths are built from strings, so files that might be loaded that way
   (paper cut-outs, sci-fi `land_*.res`, glyphs, the other glTF textures) were kept.
3. **Two paper textures re-encoded losslessly:** `page_spread.png` (its alpha was fully opaque, so it
   is now RGB) and `paper_normal.png`. Their pixels did not change.

The fonts were not subset, because model-written text can use any glyph. `ember` still has its own
copies of the `paper` fonts (170 KB), so each theme folder keeps working without the other.

## Same look: before | after

Shots come from `tools/size_shoot_themes.sh <dir>`. It runs `tools/shoot_themes.gd` (map, ambush,
dead, loot, shop; Forward+ under Xvfb; 30 fps fixed) for paper, scifi, dungeon and ember.
`tools/size_compare_shots.py <before> <after> <theme> <out>` builds the sheets in
[shots/size/](shots/size/) (before on the left, after on the right) and prints the per-shot
difference:

| shot | paper | scifi | dungeon | ember |
|---|---|---|---|---|
| map | 0.000 / 0.00 % | 0.000 / 0.00 % | 0.000 / 0.00 % | 0.000 / 0.00 % |
| ambush | 0.007 / 0.02 % | 7.318 / 18.89 % | 0.137 / 0.30 % | 0.053 / 0.09 % |
| dead | 0.073 / 0.15 % | 8.150 / 20.38 % | 0.000 / 0.00 % | 0.174 / 0.28 % |
| loot | 0.000 / 0.00 % | 0.742 / 1.61 % | 0.000 / 0.00 % | 0.000 / 0.00 % |
| shop | 0.000 / 0.00 % | 0.958 / 1.59 % | 0.000 / 0.00 % | 0.000 / 0.00 % |

Each cell is the mean absolute difference (0-255) / the share of pixels off by more than 8. Most
shots match exactly. The sci-fi ambush and dead shots are not the same from one run to the next even
on an unchanged tree. Two runs of the *after* tree differ by 4.223 / 12.42 % (ambush), 1.987 / 6.12 %
(dead), 0.148 / 0.15 % (loot) and 0.396 / 0.47 % (shop). The difference map shows a sub-pixel shift of
the whole frame (walls, HUD text, table), not a change in any model or texture. The sheets show the
same scene on both sides.

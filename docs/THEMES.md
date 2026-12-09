# World themes

`OpenUIWorldTheme` is the data contract for the 3D renderer. A theme is a folder, so another contributor can add a world without editing the reconciler:

```text
addons/openui/world3d/themes/<id>/
  theme.tres
  props/                 # optional PackedScenes and materials
  sounds/                # optional CC0 audio
```

The first implementation is [dungeon/theme.tres](../addons/openui/world3d/themes/dungeon/theme.tres). It has one display font, one body/UI font, a small palette, light colors, fallback names, and a `part_visuals` dictionary keyed by OpenUI part type and the model vocabulary. `Enemy.skeleton_warrior` and `Item.sword` are examples. The language still says `skeleton_warrior`; only the theme decides which PackedScene is shown.

## Adding a theme

1. Copy the dungeon folder to a new lowercase id.
2. Replace `theme.tres` and its resources. Keep `part_visuals` indexed by the existing model vocabulary (`skeleton_mage`, `relic`, `helmet`, and so on).
3. Use `part_fallbacks` for every built-in part type. Missing keys must remain missing: the renderer shows a generic themed standee and the requested key in its label.
4. Set `display_font` and `ui_font` to the two fonts used by the world. `apply_to_node()` also restyles generated 2D labels and the in-game theme picker.
5. Set `environment`, key/fill light values, and optional `sounds` keys (`spawn`, `complete`, `click`, `roll`). Hosts may apply the environment/light rig to their scene; the theme resource remains usable in headless tests.
6. Test it with `view.set_theme("<id>")`. This updates the current nodes in place, so HP, ownership, focus, positions, and program state survive the switch.

The API is intentionally open to host-registered parts. A custom part can expose `set_world_theme(theme)` to consume the same resource; otherwise the renderer still applies the palette fonts to its labels.

The planned `paper` pop-up-book and sci-fi low-poly themes can therefore be developed in parallel as folders only. No new model-facing vocabulary is required.

## Optional theme fields (all additive)

| Field / call | What it does |
| --- | --- |
| `part_styles` | `{ "<PartType>": { key: value } }`, read by parts through `theme.style(type, key, fallback)`. Missing keys fall back to the part's own defaults. |
| `ui_font_bold`, `bold_font()` | Third weight for nameplates, tags and buttons. Defaults to `ui_font`. |
| `camera_attributes` | Applied with the environment rig (the dungeon uses it for a soft depth of field). |
| `visual_keys(type)` | The model keys a theme dresses for a part type; the inspector builds its model picker from it. |
| `make_ui_theme(size)` | A Godot `Theme` (panels, buttons, line edits) built from the palette. |
| `overlay_ink()` | Readable HUD text colour over the 3D view: `palette.hud_ink`, else whichever of `ink`/`surface` contrasts more with `bg`. |

Palette keys the adventure table reads: `table`, `mat`, `mat_line`, `trim` (plus the base `bg`, `surface`, `ink`, `muted`, `outline`, `accent`, `danger`, `success`).

Label metadata honoured by `apply_to_node()`: `openui_theme_skip` (leave alone), `openui_theme_keep_color` (font only), `openui_font_role` = `display` / `body` / `bold`.

### Dungeon `part_styles` keys

- `Enemy`: `figure_shader` (a spatial shader with `source_texture`, `source_tint`, `tint`, `flash`, `fade` uniforms; the dungeon's `figure.gdshader` paints the KayKit skeletons as resin miniatures), `figure_light`, `figure_dark`, `paint`, `eye_color`, `base_top`, `base_rim`, `plate_edge`, `hp_full_color`, `rune_color`, `rune_rest`, `smoke_color`, `standee_card`.
- `Item`: `display_base`, `plinth`, `scale_<model>`, `rarity_<common|fine|rare|relic>`.
- `PriceTag`: `ink`, `price`, `glow`. `CoinPile`: `scene`, `scene_tint`, `scene_metallic`, `scene_roughness`, `gold`, `glint`, `emission`.
- `Dice`: `body`, `numbers`, `tray_felt`, `tray_rim`, `chalk_idle`. `MapTable`: `paper`, `paper_dark`, `ink`, `water`, `label`, `pawn`.

## Switching

`view.set_theme(id_or_resource, animate := true)` flips parts one after another in screen order: each turns edge-on, is reskinned while hidden, and lands in the new look with a burst of the new accent, while the environment, fog and lights cross-fade. Containers, tags and camera cues reskin without a flip. `theme_transition_length()` tells a host how long it takes, and `apply_theme_rig = false` (or a host-owned `WorldEnvironment`) keeps the host's own light. `theme_changed(theme)` lets a host restyle its HUD.

## Display modes

An anchor can carry `openui_item_display = "tabletop"`: items placed there stand on a plinth (rim coloured by `rarity`) with a standing tent-card tag, so wares read as merchandise on a game table.

## Editing a part in game

`OpenUIPartInspector` (addons/openui/world3d/openui_part_inspector.gd) is a themed side panel for one part: model picker with rendered thumbnails, colour swatches, size, turn and drag-on-table placement, part fields with human labels (Enemy name/HP/max HP/level, Item name/price/rarity/description, Dice sides/count, Note title/text), duplicate, delete, bake, and the live OpenUI Lang statement with the changed arguments highlighted.

Every control writes through `view.edit_part(id, changes)`. It rewrites only the changed arguments of the statement (bound expressions such as `$hp` survive). Hand placement (`offset`, `yaw`, and `size` for parts without a `scale` parameter) is kept beside the program and shown by `statement_source(id)` as a `# placed by hand:` comment; the lexer treats it as a comment, so the program text stays valid.

## Paper (pop-up book)

[paper/theme.tres](../addons/openui/world3d/themes/paper/theme.tres) is the second bundled theme and the one the video uses. Its `part_visuals` are `Texture2D` cutouts instead of PackedScenes; `paper_theme.gd` extends `OpenUIWorldTheme` and overrides `apply_to_node()` to give each generated part a `PaperSkin` child:

- the part's own meshes and lights are hidden through render layers only, so collisions, focus, tweens and program state are untouched;
- a paper version is built from the same props (standee on a hinge, name plate, inked HP bar, map sheet with pop-up landmarks, standing choice card, folded letter, paper coins, a real brass d20 in a paper tray);
- it folds up when the part's statement completes; parts the model just wrote letter their names in the one vermilion accent until the next statement lands;
- an unknown model key (`moss_dragon`) becomes a hand-lettered standee reading "Moss Dragon · not yet drawn";
- switching to another theme folds the skin down, restores the part's meshes and frees the skin.

The theme also offers optional host hooks. A host that wants the full look calls them from `theme_changed` (the adventure does):

| Hook | Effect |
|---|---|
| `dress_stage(host)` / `undress_stage(host)` | hide the host's room, lay an open book on a desk under one warm lamp, move the host's anchors onto the pages, restyle its 2D chrome as ink on paper strips; undress reverts everything |
| `camera_pose(target)` | the locked 3/4 view over the book, with a small push toward the focused anchor |

Cutout art is regenerated with `python3 tools/paper_art/gen_paper_art.py` (Pillow), then reimported by Godot. Shots: `tools/shoot_theme_paper.gd`.

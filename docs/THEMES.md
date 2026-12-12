# World themes

## Your first data-only theme

`ember` is the smallest useful example: one `theme.tres`, two OFL font files, a warm palette, and model swaps. It has no GDScript and does not edit the reconciler. Copy the folder, change the colours or resource paths, and keep the model vocabulary stable:

```text
addons/openui_world/themes/ember/
  theme.tres
  fonts/DMSerifDisplay-Regular.ttf
  fonts/Karla.ttf
```

The important pieces of [ember/theme.tres](../addons/openui_world/themes/ember/theme.tres) are:

```ini
id = "ember"
display_name = "Ember"
part_visuals = { "Enemy": { "skeleton_warrior": <PackedScene> }, "Item": { "sword": <PackedScene> } }
part_fallbacks = { "Enemy": "ember_figure", "Item": "ember_item", "Dice": "ember_die" }
palette = { "bg": <Color>, "surface": <Color>, "ink": <Color>, "accent": <Color>, "table": <Color> }
display_font = <FontFile: DMSerifDisplay-Regular.ttf>
ui_font = <FontFile: Karla.ttf>
```

That is the “theme is a folder” path: data, fonts, recolour, and two or three swapped `part_visuals`. The paper cutout and sci-fi holo looks are intentionally a different tier: skin-level themes are about 2k lines of GDScript each because they build and animate new geometry. They are still folders, but they are not the honest minimal example.

`OpenUIWorldTheme` is the data contract for the 3D renderer. A theme is a folder, so another contributor can add a world without editing the reconciler:

```text
addons/openui_world/themes/<id>/
  theme.tres
  props/                 # optional PackedScenes and materials
  sounds/                # optional CC0 audio
```

The baseline implementation is [dungeon/theme.tres](../addons/openui_world/themes/dungeon/theme.tres). Its `dungeon_theme.gd` keeps the host's room and adds a `DungeonStage` set to it through `dress_stage` / `undress_stage`: a game-master's tavern corner (a stack of books with a triple candle, scrolls, coin stacks, a dice tower and a dice bag, a skull candle), a wet-erase dungeon drawn in marker on the battle mat, and a candlelit back wall with shelves, a lantern, a candle bench, a banner and a torch under a hanging lantern, plus a slightly closer camera for the fight and the loot (`camera_pose`).
[ember/theme.tres](../addons/openui_world/themes/ember/theme.tres) is the minimal recolour-and-swap example. A program still says `skeleton_warrior`; only the theme decides which PackedScene is shown.

## Adding a theme

1. Copy the dungeon folder to a new lowercase id.
2. Replace `theme.tres` and its resources. Keep `part_visuals` indexed by the existing model vocabulary (`skeleton_mage`, `relic`, `helmet`, and so on).
3. Use `part_fallbacks` for every built-in part type. Missing keys must remain missing: the renderer shows a generic themed standee and the requested key in its label.
4. Set `display_font` and `ui_font` to the two fonts used by the world. `apply_to_node()` also restyles generated 2D labels and the in-game theme picker.
5. Set `environment`, key/fill light values, and optional `sounds` keys (`tick`, `complete`, `spawn`, `roll`, `switch`, `click`, plus `spawn_delay` in seconds; see [Sounds](#sounds)). Hosts may apply the environment/light rig to their scene; the theme resource remains usable in headless tests.
6. Test it with `view.set_theme("<id>")`. This updates the current nodes in place, so HP, ownership, focus, positions, and program state survive the switch.

The API is intentionally open to host-registered parts. A custom part can expose `set_world_theme(theme)` to consume the same resource; otherwise the renderer still applies the palette fonts to its labels.

The `paper` pop-up-book and `scifi` holo-table themes below use the same data contract and folder discovery, but add skin-level GDScript. No new model-facing vocabulary is required.

World Bake writes `res://baked/<scene>_<theme>.tscn` in the editor and development builds, and the folder is gitignored. The baked scene stores the OpenUI program in `openui_baked_program`, includes the visible theme skin as static nodes, and carries enough scenery/camera context to run without a theme script. Only the active theme's stage is baked (as `Stage`, without its script), nodes carry readable names (`Enemy_warden`, `Nameplate`, `Plate`, `Lights`, `Camera`) with no generated `_MeshInstance3D_33` leftovers, rigged models autoplay a looping idle clip through an `IdleLoop` AnimationPlayer instead of standing in T-pose, and the scene loads and plays without Output or Debugger messages. The only OpenUI dependency left is the plain `openui_*` node metadata. If an exported game cannot write `res://`, the same operation falls back to `user://baked/…`; the returned path is the path shown by the inspector and editor dock.

## Optional theme fields (all additive)

| Field / call | What it does |
| --- | --- |
| `part_styles` | `{ "<PartType>": { key: value } }`, read by parts through `theme.style(type, key, fallback)`. Missing keys fall back to the part's own defaults. |
| `ui_font_bold`, `bold_font()` | Third weight for nameplates, tags and buttons. Defaults to `ui_font`. |
| `camera_attributes` | Applied with the environment rig (the dungeon uses it for a soft depth of field). |
| `visual_keys(type)` | The model keys a theme dresses for a part type; the inspector builds its model picker from it. |
| `make_ui_theme(size)` | A Godot `Theme` (panels, buttons, line edits) built from the palette. |
| `overlay_ink()` | Readable HUD text colour over the 3D view: `palette.hud_ink`, else whichever of `ink`/`surface` contrasts more with `bg`. |
| `hud_panel()` | Background of HUD chips (the theme picker) over the 3D view: `palette.hud_panel`, else `bg` at 82 %. Border: `palette.hud_border`. |
| `part_transition` | `"flip"` (default), `"fold"` or `"scan"`: names the theme's own entrance (paper folds up, sci-fi scans in). An animated switch no longer plays it on every part; see the switch below. |
| `release_node(part)` | Called by the view when a part leaves the theme (animated or not), before the next theme dresses it. A theme that adds its own nodes to parts takes them off here; the base does nothing. |
| `OpenUIWorldTheme.set_render_layers(mesh, mask)` | The safe way for a skin to hide a part's own meshes (mask 0) and give them back. Setting `layers` directly while a light lights the mesh leaves a stale light pair in Godot 4.7, which crashes the next switch. |
| `lexicon` | The words the frame around the program uses in this world: `title`, `currency`, `currency_short`, `price` (`{amount}`, `{currency}`, `{currency_short}`), `buy_prompt` / `take_prompt` (`{name}`, `{price}`), `hp`, `speaker` (`{speaker}`), `speaker_case` (`upper` / `lower` / `none`). Read through `word(key)`, `price_text(amount)`, `item_prompt(name, price, take)` and `speaker_text(name)`; missing keys fall back to `LEXICON_DEFAULTS` (GOLD, `25g`, `[E] Buy … · 25g`, HP). The renderer's buy prompt, price tags, coin labels and the inspector use it; the adventure HUD reads its title, HP and currency words from it. Sci-fi counts `CREDITS` / `25 CR`, paper and dungeon `Gold` / `25 gold`. The program text itself never changes with the theme. |
| `make_stream_view()` | The Control that shows OpenUI Lang arriving, in this world's look (see [Streaming inside a theme](#streaming-inside-a-theme)). `part_styles.Stream.script` names an `OpenUIStreamView` subclass; without one, a plain strip in the palette and fonts. |
| `sound(key)` | One of the theme's `sounds` as an `AudioStream`, or null. |
| `thumbnail_subject(type, key)` (optional method) | A `Node3D` the part inspector renders as the model thumbnail. Without it the inspector instances `PackedScene` visuals, wraps `Mesh` visuals in a mesh instance and shows `Texture2D` visuals as they are. |

Palette keys the adventure table reads: `table`, `mat`, `mat_line`, `trim` (plus the base `bg`, `surface`, `ink`, `muted`, `outline`, `accent`, `danger`, `success`).

Label metadata honoured by `apply_to_node()`: `openui_theme_skip` (leave the node and everything under it alone), `openui_theme_keep_color` (font only), `openui_font_role` = `display` / `body` / `bold`.

### Dungeon `part_styles` keys

- `Enemy`: `figure_shader` (a spatial shader with `source_texture`, `source_tint`, `tint`, `flash`, `fade` uniforms; the dungeon's `figure.gdshader` paints the KayKit skeletons as resin miniatures, with a viewer-side fill and a warm candle-side rim of its own so faces read on the dark table), `figure_light`, `figure_dark`, `paint`, `eye_color`, `base_top`, `base_rim`, `plate_edge`, `hp_full_color`, `rune_color`, `rune_rest`, `smoke_color`, `standee_card`.
- `Item`: `display_base`, `plinth`, `scale_<model>`, `rarity_<common|fine|rare|relic>`. The dungeon's `sword` visual is a small prop scene that stands the blade upright in a stone socket when the anchor is a tabletop display.
- `PriceTag`: `ink`, `price`, `glow`. `CoinPile`: `scene` (the dungeon's is a pile of round beaded coins), `scene_tint`, `scene_metallic`, `scene_roughness`, `gold`, `glint`, `emission`.
- `Dice`: `body`, `numbers`, `tray_felt`, `tray_rim`, `chalk_idle`. `MapTable`: `paper`, `paper_dark`, `ink`, `water`, `label`, `pawn`.

### Shared UI `part_styles` keys (any theme)

- `Inspector` (the part inspector panel): colours `panel`, `ink`, `muted`, `rule`, `code`, `string`, `button`, `thumb`, `track`, `knob`, `on_accent`, `danger_ink`, `pressed_ink`, `shadow`; `corner` (radius), `chamfer` (pixels: cut the top-left and bottom-right corners at 45 degrees instead), `shadow_size`, `shadow_offset` (Vector2), `ruled` (a rule all round instead of the accent spine) and `rule_width`. Defaults reproduce the dark dungeon panel. Texture2D model visuals are shown as their own thumbnails.
- `Prompt` (the `[E] …` interaction prompt): `plate` (a Color puts the prompt on a printed strip), `ink`, `rule`, `scale` (prompt size for the theme's camera distance; the dungeon's closer camera uses 0.6), `min_lift` and `gap` (metres the prompt floats above the part; defaults 0.3 and 0.14, the dungeon 0.12 and 0.05 so it sits just over the ware, in front of the table and out of the depth-of-field blur).
- `Stream`: `script` (the theme's `OpenUIStreamView` subclass).

### In-game windows (`Window`)

`Window(title, children, subtitle?, side?)` is a world part (`parts/window.gd`) that docks a 2D panel beside the 3D scene. Its children are standard OpenUI components rendered by an `OpenUIView` into native Controls, laid out in a 720p reference frame and scaled with the viewport.

- `OpenUIWorldTheme.make_window_frame()` returns the frame: an `OpenUIWindowFrame` (a `Control` that draws behind the content). The skin themes set `part_styles.Window.script` to `paper_window.gd`, `scifi_window.gd` or `dungeon_window.gd`; a data-only theme gets the base frame coloured from its palette and fonts.
- Frame hooks: `_setup_style()` (width, padding, title and kicker fonts and sizes, colours), `_draw_frame(rect)`, `draw_header_rule(y)`, `panel_theme()` (the `OpenUITheme` the components use), `open_motion(content)`, `reveal_motion(control)` (a card arriving while the answer streams) and `changed_motion(control)`.
- `OpenUITheme.styles` lets a theme restyle the standard components without new code paths: StyleBoxes `panel`, `panel_soft`, `button`, `badge`, `divider`; colours `button_ink`, `chart_grid`, `chart_ink`; `badge_mode` (`"dark"`, `"stamp"` or `"glow"`) and `tint_icons`. An empty `styles` keeps the default panel look.
- A `Button` with an action emits the window's `activated` event, which the world view runs like any part's action plan. Buttons do nothing while the answer is still streaming.
- Shots: `tools/shoot_gameui.gd -- theme=<id> shop mid buy character switch` (under xvfb) and `python3 tools/gameui_sheet.py <shots> <out.jpg>` for the contact sheet; `tests/gameui_window_smoke.gd` covers the themes, Y and Buy.

### Scenery (`Prop`)

`Prop(key, label?, anchor?)` sets the place: 1–4 pieces of scenery around the action. The key is a fixed vocabulary of 20 words (`bridge`, `tree`, `pine`, `rock`, `tower`, `gate`, `wall_ruin`, `house`, `tent`, `campfire`, `statue`, `well`, `crystal`, `portal`, `cart`, `barrel`, `crate`, `banner`, `signpost`, `river`; the list and each key's size live in `parts/prop.gd`). A prop never acts: clicking it opens the inspector and sends nothing to the model.

- `part_visuals.Prop` maps each key to the theme's piece: a `PackedScene`, a `Texture2D` (a flat cut-out) or a `Mesh`. All three shipped looks point at the same dungeon miniature terrain in `themes/dungeon/scenery/` (built by `tools/dungeon_art/build_scenery.gd`): dungeon draws it as is, paper refolds it as card with an ink outline (`themes/paper/shaders/papercraft.gdshader`), sci-fi projects it as a cyan hologram. Enemies work the same way with the KayKit skeletons. Pieces are authored in part units (a skeleton miniature is about 1.1 tall) and stand on y = 0.
- `part_fallbacks.Prop` may name another installed theme id: a data-only theme then borrows that theme's scenery set, recoloured by `part_styles.Prop.tint` (a Color multiplied into every surface). Ember borrows the dungeon set this way. Any other value is just a fallback name.
- A key no theme draws becomes an honest marker that names the key: a lettered card "unknown prop" (dungeon, ember), the "not yet drawn" card (paper), "NO MATCH IN DATABASE" (sci-fi). It never borrows another piece.
- `part_styles.Prop`: `tint` (borrowed sets), `scale_<key>` (dungeon pieces); paper `model_scale`, `grass`, `height`, `plate_scale`, `plate_width`; sci-fi `intensity`, `body`, `scan_strength` and the palette key `terrain` (hologram colour; hostiles stay `danger`).

The host registers a `scenery` anchor (the adventure's sits on the table at miniature scale 0.27; the paper and sci-fi stages move it onto the book and the glass). Its uniform scale is the scale props are drawn at, and an optional `openui_scenery_extent` meta (Vector2, half width and depth in prop units, default 4.25 x 1.75) bounds where they may stand. `openui_scenery_layout.gd` places every prop with an empty, unknown or `scenery` anchor: the bridge stands at the back corner of the action on the roomier side, the river runs under it toward the reader (or left to right behind the action) and is shortened to fit, and every other piece takes the free spot nearest the action that is not on, or in front of, another part (tall pieces stay behind, small ones may stand beside). Spots are judged from the current camera, so a piece does not stand in the sight line of another one it would hide or be hidden by. When the river runs under the bridge and the back corner has no room for it, the bridge crosses in the widest gap between the figures instead, and the river stops at the first part in its path. In a shop (wares and no enemy) the wares keep a clear zone around and behind them. Stage dressing can keep scenery off itself: a node in the `openui_scenery_keepout` group with an `openui_keepout` meta (Vector2, half width and depth in metres) and an optional `openui_keepout_reach` (metres toward the reader) is treated as a part (the dungeon's GM corner and dice tower use it). With `openui_keepout_open` set it is only kept clear, not kept in sight (the paper stage keeps the HUD corner and the strip behind the middle of the action, where the buy prompt floats, free this way). A part whose look folds or grows into place can declare its finished footprint as an `openui_footprint` meta (AABB in the part's space); the paper skin does, so its cut-outs are measured standing, not lying flat before they fold up. Once a piece shows it stays exactly where it appeared (only a moved or rescaled `scenery` anchor, as a theme switch does, lays the set out again); what streams in later finds room around it. So that later arrivals never need that room, the view hands the layout the zones a fight will fill as soon as one is known (a `CameraFocus` on `enemy_floor` or a figure): the figure slots (a pair either side of the `enemy_floor` anchor, then a rank behind them; each figure keeps the slot it arrived in) and the dice tray. Scenery keeps off those zones and out of their sight lines from the first piece on. A slot's size is the anchor's `openui_zone` meta (Vector2, half width and depth in the anchor's units), else `part_styles.Enemy.zone` (the paper theme's figures stand narrower), else a default. A piece lower than a figure also avoids standing where a figure in front would cover the name floating over it; a theme that stands each name at its piece's foot instead (`part_styles.Prop.name_at_foot`, the paper theme) has every piece avoid that. Without a `scenery` anchor, props use the view's fallback anchor at its scale.

Names stay readable on screen: `openui_label_declutter.gd` (a child of every world view) measures each registered label every frame at its resting place (a Prop's caption, an Enemy's nameplate, the paper and sci-fi skins' place names and plates) and settles them nameplates first, then nearest first. A label that would overlap one already settled, or a figure whose front stands nearer the reader, is nudged the shortest way clear (up, or sideways when the label allows it; a bridge's name may slide further along the bridge), within a limit that keeps it next to its piece, and back into view when it would leave the top of the screen. Nudges ease in and out. A skin joins its own labels with `OpenUILabelDeclutter.register(node, axes, rank)`. A Prop's caption floats over the drawn model's real top, so a flag or spire never runs through it.

The adventure frames the scenery as well: while the stream strip is down and a prop is shown, the camera eases back (up to 1.5x) and slides sideways so every non-flat part, captions included, fits inside the window, clears the open inspector panel and stays under the HUD title, HP and gold readouts.

## Switching

`view.set_theme(id_or_resource, animate := true)` changes the world in place: the last frame of the old world is held on screen and cross-fades out over 0.42 s (`THEME_FADE_TIME`) while every part is reskinned at once where it stands and settles from 97% to full size (0.3 s, 0.03 s apart in screen order, at most six steps). Nothing leaves the table, flies in or reassembles, so the new world is readable within half a second. A host that re-places its anchors in `theme_changed` (the paper stage moves them onto a book) is respected: a part whose size the host changed settles to the new one. Containers, tags and camera cues reskin without the settle. `theme_transition_length()` tells a host how long it takes, and `apply_theme_rig = false` (or a host-owned `WorldEnvironment`) keeps the host's own light. `theme_changed(theme)` lets a host restyle its HUD.

## Display modes

An anchor can carry `openui_item_display = "tabletop"`: items placed there stand on a plinth (rim coloured by `rarity`) with a standing tent-card tag, so wares read as merchandise on a game table.

## Editing a part in game

`OpenUIPartInspector` (addons/openui_world/openui_part_inspector.gd) is a themed side panel for one supported part: model picker with rendered thumbnails, colour swatches, size, turn and drag-on-table placement, part fields with human labels (Enemy name/HP/max HP/level, Item name/price/rarity/description, Dice sides/count, Note title/text, ChoiceCard label/hint, CoinPile amount, Say speaker/text, PriceTag text/price, Prop label; a Prop's key is picked from the same thumbnail grid as models), duplicate, delete, bake, and the live OpenUI Lang statement with the changed arguments highlighted. `MapTable` is not currently supported by this inspector.

Every control writes through `view.edit_part(id, changes)`. It rewrites only the changed arguments of the statement (bound expressions such as `$hp` survive). Hand placement (`offset`, `yaw`, and `size` for parts without a `scale` parameter) is kept beside the program and shown by `statement_source(id)` as a `# placed by hand:` comment; the lexer treats it as a comment, so the program text stays valid.

## Paper (pop-up book)

[paper/theme.tres](../addons/openui_world/themes/paper/theme.tres) is the second bundled theme. Its enemies, wares and scenery are the dungeon theme's own models, rebuilt as folded card: flat-shaded faces (`shaders/papercraft.gdshader`: the model's texture printed in a few flat tones of coloured card, inked where its colours meet and in its darkest swatches so eye sockets, mouths and trim read, three crisp bands of lamp light) and an ink outline of constant pixel width (`shaders/ink_outline.gdshader`). Figures lean back toward the reader and a fight is seen a little lower (`camera_pose`), so a face shows under a hat brim; scenery stands in a few tufts of folded green card; the coin purse, crate and lantern stay `Texture2D` cut-outs; `paper_theme.gd` extends `OpenUIWorldTheme` and overrides `apply_to_node()` to give each generated part a `PaperSkin` child:

- the part's own meshes and lights are hidden through render layers only, so collisions, focus, tweens and program state are untouched;
- a paper version is built from the same props (standee on a hinge, name plate with an inked HP bar and a vermilion level seal, map sheet with pop-up landmarks, standing choice card, folded letter, paper coins, a real brass d20 in a paper tray, drawn 1.3x its physics body with its numerals in the display serif, and the roll lettered on a folded tent card); item plates print price and rarity, wares stand on a printed mount card that bridges the book's gutter, and a `tint` prints the figure on coloured stock;
- it folds up when the part's statement completes; parts the model just wrote letter their names in the one vermilion accent until the next statement lands;
- an unknown model key (`moss_dragon`) becomes a hand-lettered standee reading "Moss Dragon · not yet drawn";
- `part_transition = "fold"`: each part folds up as its own entrance; `release_node()` gives the part its meshes back.

It uses the shared API rather than private hooks where one exists: palette (`surface` paper, `ink`, one `accent`, `muted` for secondary lettering, `paper_shadow` for the back of the card, `hud_ink`/`hud_panel`/`hud_border` for ink on paper chips, and `table`/`mat`/`mat_line`/`trim` for hosts that keep their own table), fonts (DM Serif Display, Karla, and Karla at weight 700 as `ui_font_bold`), `make_ui_theme()` (printed card: paper sheet, ink rules, square corners, hard offset shadow), and `part_styles`:

- `Enemy`/`Item`: `height`, `plate_width` (`Enemy` also `model_height`, the card model's height, and `model_lean`, degrees it leans toward the reader; `Item` also `model_scale`, how much larger than the miniature a card ware prints, and `max_width`, so a wide ware keeps to its mount); `Prop`: `model_scale`, `grass` (tuft colour), `height`, `plate_scale`, `plate_width`; `ChoiceCard`/`Note`: `height`; `MapTable`: `landmark_height`, `label_size`; `Dice`: `d20`, `d6` (die colours).
- `Stage` (read by the stage hook): `desk`, `cloth`, `blotter`, `gilt`, `lamp_color`, `lamp_energy`, `lamp_angle`, `lamp_falloff`.
- `Inspector` and `Prompt` as above, so the part inspector is a printed sheet in the book and the buy prompt sits on a paper strip.

The theme also offers optional host hooks. A host that wants the full look calls them from `theme_changed` (the adventure does):

| Hook | Effect |
|---|---|
| `dress_stage(host)` / `undress_stage(host)` | hide the host's room, lay an open book on a gilt-ruled leather blotter under one high warm lamp (so every shadow lands on the pages or the blotter), move the host's anchors onto the pages (map on the near half, choice cards along the head of the book), paste its 2D chrome on paper: torn page strips for the title and spoken lines, ticket stubs for HP, gold, the quill hint and the mode badge, a tab for the speaker's name; a spoken line steps its size down instead of wrapping when the inspector opens, and the inspector ends above the mode badge (the inspector, theme picker and stream x-ray style themselves); undress reverts everything |
| `camera_pose(target)` | the locked 3/4 view over the book, with a small push toward the focused anchor |

`paper_dressing.gd` furnishes the book and the desk around it: page fibre and a striped page block from ambientCG paper, a cloth spine with a gilt headband and a ribbon marker, a pop-up hill range and tree line that fold up at the head of each page, faint map ink and margin doodles printed on the spread, and on the desk a kraft portfolio, an ink pot with a quill, a pencil and two closed books. Nothing stands on the near pages, where the action is.

The figures (enemies, items, scenery, map landmarks) are CC0 3D models printed as pop-up illustrations: `tools/paper_art/render_models.gd` renders each model offscreen (flat colour, normals, depth) and `tools/paper_art/ink_pass.py` (Pillow, NumPy, SciPy) snaps the colour to a small set of book inks, adds two hard light bands with pen hatching in the shadow, a pen contour and inner lines, and the white die-cut margin. The enemies are the dungeon theme's own KayKit skeletons, and several scenery pieces are the dungeon's miniatures, so a scene keeps its cast across themes. The cutout shader prints these in colour (`colour_art`); everything else stays ink on paper. Every standing piece of scenery gets printed ground at its foot (`cutouts/prop_ground.png`), and the stage keeps scenery on the pages and out of the corner under the HUD. The rest of the art (page, map sheet, cards, HUD strips, river) comes from `python3 tools/paper_art/gen_paper_art.py`. To regenerate the figures (models from `asset-staging/`, see the paper credits):

```
xvfb-run -a -s "-screen 0 1280x720x24" $GODOT --audio-driver Dummy --rendering-method forward_plus \
  --path . -s tools/paper_art/render_models.gd -- assets=/path/to/asset-staging out=/tmp/paper_renders
python3 tools/paper_art/ink_pass.py /tmp/paper_renders
```

Then reimport in Godot. Shots: `tools/shoot_themes.gd -- theme=paper` (see [Showcase shots](#showcase-shots)).

## Sci-fi (holo-table)

[scifi/theme.tres](../addons/openui_world/themes/scifi/theme.tres) is the third bundled theme. It uses the same mechanism as paper: `scifi_theme.gd` extends `OpenUIWorldTheme`, gives each generated part a `ScifiSkin` child, and offers the same optional `dress_stage` / `undress_stage` / `camera_pose` hooks. Its enemies and scenery are the dungeon theme's own models (KayKit skeletons, `themes/dungeon/scenery/`) projected as holograms; `Item` visuals are small scenes (`props/item_<key>.tscn`) that place a CC0 model from `models/` (Quaternius sci-fi kits, Kenney Space Kit); the vocabulary keys stay the same and a contributor can swap one file.

Colour has one grammar: cyan is the table's own data, ice white is lettering, and the single warm colour, amber, means hostile or warning (enemy projections, HP segments, threat level, a hard brief, the console's hazard strip). Type is Chakra Petch Bold for names and titles (`display_font`, also `ui_font_bold`), JetBrains Mono for readouts (`ui_font`), and Chakra Petch Regular for prose on cards and briefs.

- Enemies are red holograms of the rigged skeletons playing their idle clip (`part_styles.Enemy.projection`), eyes and lamps burning white (a depth prepass, then an additive fresnel shell with world-space scanlines, shading taken from the model's own base colour, normal and emission maps, and a materialize line that climbs from the projector) over an emitter, with a squared name plate: name, class, a notched `LV` chip, segmented HP and a numeric readout. A `tint` recolours the projection. A hit tears the projection sideways for a few frames; a death glitches it out, collapses it to a scan line like a CRT turning off, strikes the name and reports `SIGNAL LOST`.
- An unknown model key (`moss_dragon`) is projected as a standee that says `NO MATCH IN DATABASE` and carries the requested name. The plate says `HOSTILE · UNVERIFIED`.
- Wares are the textured models themselves (a laser sabre, rifles, a stim tube, a data slate, a xeno crystal...) turning slowly over a projector pad, with a holo plate showing the name, the price in credits and the rarity. Unknown item keys become a supply crate labelled `UNCATALOGUED`.
- The map is a sector chart on the glass with holographic landmarks (CC0 models baked small: a tower, a coral tree, a dome, a scaffold, a bridge, a rock spire, a radar mast), lit dashed routes and a white chevron for the player; its `SECTOR CHART` legend and node / route count run along the near edge, where no landmark can stand in front of them. Choice cards, notes (a `BRIEF`, amber when the risk is hard), price tags and `Say` lines are chamfered holo readouts that print in top to bottom. Credits are hex chips. The die stays physical, in gunmetal with lit numerals; `ROLL · D20` is lit on the glass at the tray's near edge and the result punches in as a large number over its landing zone.
- Scenery is a cyan hologram of the dungeon miniature over its own emitter.
- `part_transition = "scan"`; `release_node()` takes the projection off and gives the part its meshes back.
- `dress_stage` hides the host's room and stands a chamfered holo-table on a command deck walled in by a ring bulkhead with crew stations built into it (sloped desks with lit screens, wall screens and one light line round the ring, the stations behind the table throwing a little cyan on the deck), moves the anchors onto the glass, and restyles 2D chrome as squared glass readouts (the HUD title in capitals; a spoken line steps its size down instead of wrapping; the inspector, theme picker and stream x-ray style themselves, and the inspector ends above the mode badge). `undress_stage` reverts it.
- `scifi_dressing.gd` finishes the deck: a chamfered console bezel round the glass (panel seams, lit segments, corner caps with status lenses, readouts along the far rim), two holo emitters by the far corners turning a ringed planet and a station, two angled data boards standing on the far corners of the rim (a board folds away while program scenery stands in front of it), a slow radar sweep across the glass, and a lit cargo bay to either side (crates, shelving, a locker, barrels, a terminal and pipe columns from the Quaternius sci-fi kits, under cool work lamps). The ring's bulkheads are MegaKit wall panels.
- Scenery holograms share the enemy shader family; the river is a lit channel (`shaders/channel.gdshader`: bright banks, flow chevrons and current lines) that draws itself in along its length.
- The glass is a hex lattice of projector cells, a few of them waking with data, and the deck plating repeats it at a larger scale; this is the table's signature instead of a square grid. The physical die is drawn 1.75x its physics body so it reads beside the holograms.

Shared API it fills: palette (`accent` cyan, `danger` amber, `ink` ice, `hud_ink` / `hud_panel` / `hud_border` for glass chips, `table` / `mat` / `mat_line` / `trim` for hosts that keep their own table), `make_ui_theme()` (near-black glass panes with a cyan rule and cut corners, fields as dark wells with a lit underline, buttons that fill cyan when lit), `thumbnail_subject()` (the inspector's model thumbnails are the same holograms and wares, lit with alpha), and `part_styles`:

- `Enemy`: `height`, `plate_width`; `Item`: `plate_width`; `ChoiceCard` / `Note`: `size` (Vector2); `MapTable`: `label_size`, `title_size`; `Dice`: `body`, `numerals`, `label_size`.
- `Stage` (read by the stage hook): `deck`, `hull`, `key_color`, `key_energy`, `glow_energy`, `rim_color`, `screen_energy`, `hex_cell` (glass hex size in metres).
- `Inspector` (cyan on dark glass, `chamfer` 18, 1 px rule) and `Prompt` (the buy prompt on a dark glass strip with a cyan rule).

Models come in with `python3 -I tools/scifi_art/import_scifi_models.py <asset-staging>` (copies and downsizes the used files), their wrappers are rebuilt with `$GODOT --headless --path . -s tools/scifi_art/build_scifi_models.gd`, and scenery holograms are rebaked from asset-staging with `tools/scifi_art/bake_scifi_props.gd`; 2D art with `python3 tools/scifi_art/gen_scifi_art.py`. Shots: `tools/shoot_themes.gd -- theme=scifi` (plus `dead` for the death glitch).

## Showcase shots

`tools/shoot_themes.gd` feeds one set of OpenUI Lang programs (map with three choice cards, the Drowned Bailiff ambush, the Bell Clapper loot, Brom's shop) byte for byte to each theme, so names, narration, speaker and layout are identical in every shot; only the theme differs. These programs are hand-authored, and the mode chip says so (`PREVIEW · hand-authored program`); recorded model answers say `REPLAY · <model> · <date>` and a live run `LIVE · <model>`.

```sh
xvfb-run -a -s "-screen 0 1280x720x24" nice -n 10 $GODOT --rendering-method forward_plus \
  --fixed-fps 30 --resolution 1280x720 --path . -s tools/shoot_themes.gd -- theme=<dungeon|paper|scifi|ember>
```

It writes `docs/shots/theme-<id>-{map,ambush,loot,shop,edit}.png` and, for the switch into `<id>` (dungeon → paper → sci-fi → dungeon), `theme-switch-<id>-mid.png` and `theme-switch-<id>-after.png`. `docs/shots/themes-3x3.jpg` is the contact sheet (rows paper, sci-fi, dungeon; columns map, ambush, shop; 640x360 tiles of the full-size shots, 1920x1080, built with Pillow). The adventure opens in dungeon; Y cycles only through paper, sci-fi, and dungeon. Ember remains available by clicking the theme chip or calling `set_theme("ember")`.

## Streaming inside a theme

The model's answer arrives as OpenUI Lang, and each theme shows that text arriving in its own material. `OpenUIWorldTheme.make_stream_view()` returns an `OpenUIStreamView` (addons/openui_world/openui_stream_view.gd) that listens to the world view's real stream: `chunk_pushed` adds characters, `source_changed` starts a new answer, `statement_completed` marks a statement done, and `stream_finished` ends it. Nothing in it is scripted. Every line appears as the model writes it. The statement being parsed is highlighted. When a statement completes and spawns a part, the part gets a number, and a link is drawn from its line to the part on screen while the theme's own transition plays (the paper fold, the sci-fi scan or the dungeon rise). Statements for data and framing (`Query`, `Mutation`, `Action`, `Area`, `CameraFocus`, `Say`) are ticked, not linked. The strip grows with the answer up to about a sixth of the screen, stays up for a few seconds after the answer ends, then tucks away.

| Theme | Strip | Statement being parsed | Completed part |
|---|---|---|---|
| Paper | a ruled proof slip with a vermilion margin rule, pasted beside the book; component names in vermilion | a pencil wash and a steel pen nib writing at the end of the line; the newest characters ink in | a vermilion seal with its number; pencil dashes to the part and an ink ring drawn round its foot on the page |
| Sci-fi | an uplink feed on a chamfered glass pane with scanlines and one segment per statement; `Enemy` in amber | a lit edge and a block cursor | a numbered chip; corner brackets close on the projection as it scans in (amber for hostiles), tagged `01 WARDEN` |
| Dungeon | a candlelit parchment scroll that unrolls between two rolled ends; component names rubricated in red | a flickering candle-light wash and an ink drop | a wax seal with its number, pinned to the figure on a red thread |

A host adds it to a `CanvasLayer`, calls `attach(view)`, and on a theme change swaps in the new theme's view with `adopt(old)` so the lines carry over. The adventure also slides its camera sideways (`Camera3D.h_offset`) until no part's screen rect (`OpenUIStreamView.part_screen_rect()`) reaches the strip, and pulls back a little when the scene is too wide for the space left. The dark X-ray panel (`X`) is still there as a debug view and hides the strip while it is open. To give a theme its own strip, subclass `OpenUIStreamView`, override the `_draw_*` hooks, and set `part_styles.Stream.script`.

The shots replay one recorded live answer, `examples/adventure/recordings/live/20261210T011211_beat-2.ouirec` (qwen3-next-80b-instruct, untouched chunks with their original timing), through the normal session, stream parser and world view. The mid shots are taken 0.1 s after the first `Enemy` statement completes, while the later statements are still arriving:

| | Mid-stream | Done |
|---|---|---|
| Paper | ![](shots/stream-paper-mid.png) | ![](shots/stream-paper-done.png) |
| Sci-fi | ![](shots/stream-scifi-mid.png) | ![](shots/stream-scifi-done.png) |
| Dungeon | ![](shots/stream-dungeon-mid.png) | ![](shots/stream-dungeon-done.png) |

Off-script requests go through the `T` dialog, which is styled by the theme ([freeprompt-paper.png](shots/freeprompt-paper.png)). The live answer to "A moss dragon, not a skeleton, guards the bridge." asked for the model key `moss_dragon`, which no theme has art for, so each theme shows its fallback with the requested name: a hand-lettered paper standee "not yet drawn" ([freeprompt-dragon-paper.png](shots/freeprompt-dragon-paper.png)) and a sci-fi `NO MATCH IN DATABASE` projection ([freeprompt-dragon-scifi.png](shots/freeprompt-dragon-scifi.png)). (The first recorded answer to "A moss dragon guards the bridge." used `skeleton_warrior` for the dragon; both recordings are kept as they came.)

```sh
xvfb-run -a -s "-screen 0 1280x720x24" nice -n 10 $GODOT --rendering-method forward_plus \
  --fixed-fps 30 --resolution 1280x720 --path . -s tools/shoot_stream_themes.gd -- theme=<paper|scifi|dungeon> [stream prompt dragon]
```

New live recordings come from `tools/record_adventure_streams.gd` (five beats driven by actions, then two off-script requests; `free=<request>` records a single request). It needs the key in `.env` and never edits what the model wrote.

## Sounds

`OpenUIWorldSounds` (addons/openui_world/openui_world_sounds.gd) plays the active theme's `sounds`: a subtle `tick` per streamed chunk (at most one every 75 ms), `complete` when a data or framing statement completes, `spawn` when a part arrives (delayed by `spawn_delay` so it lands with the theme's transition: a paper fold snap, a hologram hum-in, a miniature set down on wood), `roll` when a die is thrown, `switch` on a theme change, and `click` for the host's buttons. It uses plain `AudioStreamPlayer`s on the Master bus, so tests and headless shots under `--audio-driver Dummy` play nothing. The three showcase themes ship CC0 sounds in `themes/<id>/sounds/`, credited in `addons/openui_world/assets/CREDITS.md`; Ember is data-only and uses no bundled sound set.

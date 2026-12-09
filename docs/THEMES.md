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

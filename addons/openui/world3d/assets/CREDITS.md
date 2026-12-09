# OpenUI world runtime assets

This folder contains the minimum runtime assets needed by `OpenUIWorldView` in a blank project addon install.

- `kaykit_skeletons/` from KayKit Character Pack Skeletons (CC0 1.0), license text in `kaykit_skeletons/LICENSE.txt`.
- `kaykit_adventurers/items/` and `kaykit_adventurers/characters/` from KayKit Character Pack Adventurers (CC0 1.0), license text in `kaykit_adventurers/LICENSE.txt`.
- `kaykit_dungeon/` from KayKit Dungeon Remastered (CC0 1.0), license text in `kaykit_dungeon/LICENSE.txt`.
- `fonts/im_fell_english/`, `fonts/im_fell_english_sc/`, `fonts/caveat/`, `fonts/cabin_sketch/` from Google Fonts, SIL Open Font License 1.1 (see each `OFL.txt`).

At runtime, world scripts still accept legacy `res://assets/...` paths for existing demos.
When those paths are missing, `OpenUIWorldAssetBundle` mirrors this bundle into `res://assets` so world parts continue to load unchanged.

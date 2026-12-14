# Godot Asset Library entries

Metadata for the two Godot Asset Library entries, ready to paste into the submission form at
https://godotengine.org/asset-library/asset/submit. Nothing here is submitted automatically.

The project ships as two entries: the core renderer and an optional 3D world addon that depends on it.
Both come from the same repository.

## Fields

| Field | Core | World |
|---|---|---|
| Asset name | `OpenUI for Godot` | `OpenUI for Godot: World` |
| Category | `Tools` | `3D Tools` |
| Godot version | `4.4` (checked on 4.4.1, 4.5.2, 4.6.3 and 4.7) | `4.4` (same) |
| Version | `0.4.0` | `0.4.0` |
| License | `MIT` | `MIT` (bundled third-party assets: CC0 1.0 and SIL OFL 1.1, listed in `addons/openui_world/assets/CREDITS.md`) |
| Repository host | GitHub | GitHub |
| Repository URL | https://github.com/yigitcankzl/openui-godot | same |
| Issues URL | https://github.com/yigitcankzl/openui-godot/issues | same |
| Icon URL | `https://raw.githubusercontent.com/yigitcankzl/openui-godot/<commit>/docs/asset-library/icon-core.png` | `https://raw.githubusercontent.com/yigitcankzl/openui-godot/<commit>/docs/asset-library/icon-world.png` |
| Download commit | the full 40-character hash of the release commit (tag `v0.4.0`) | same commit |

Icons: `icon-core.png` and `icon-world.png` in this folder, 128x128 PNG, rendered by
`tools/make_asset_icons.gd` from the bundled Lucide icons (ISC). Rebuild with:

```bash
$GODOT --headless --audio-driver Dummy --path . -s tools/make_asset_icons.gd
```

The Godot version is the oldest release the compatibility check below passed on (4.3 and older were not tried).

## Download and what gets installed

For a GitHub entry the Asset Library downloads the repository archive at the given commit. Godot's installer then shows
the file tree and lets the user pick what to install.

- Core entry: tell users to install `addons/openui` only.
- World entry: tell users to install `addons/openui_world`, and that it needs `addons/openui` (the core entry, or the
  same archive's `addons/openui` folder).

The repository archive also carries the demos, tests, docs and 3D assets, so it is much larger than the addons alone.
Before submitting, decide whether to add `export-ignore` rules in `.gitattributes` (so the archive holds only
`addons/` and `LICENSE`); that would change GitHub's source archives for every commit after it, so it is a separate
decision and is not done here. The GitHub Release zips (`openui-core.zip`, `openui-world.zip`, built by
`tools/package_release.sh`) stay the smallest download and are what the README links.

## Descriptions

### Core: short

Stream OpenUI Lang (LLM-written UI) into native Godot Controls, statement by statement. Pure GDScript.

### Core: long

OpenUI for Godot renders OpenUI Lang, the compact UI language that language models write, as native Godot `Control`
nodes. It parses the answer while it streams: each finished statement becomes nodes right away, and references that
have not arrived yet hold a sized placeholder, so the layout does not jump.

- `OpenUIView`: push streamed text with `push()`, finish with `end_stream()`, or render a whole program with
  `set_program()`.
- All 82 components of the OpenUI default library, plus the Intelligent UI and game-kit libraries (quest cards,
  stat bars, inventory grids, quest logs).
- `Query` and `Mutation` call tools you register in GDScript; `OpenUITheme` restyles every component.
- `OpenUISceneRenderer` maps OpenUI Lang onto your own game nodes.
- Editor dock: paste an answer and watch it stream, live panel preview, bake the result to a `.tscn`.
- Pure GDScript, no native code. It only goes online for the optional live model client and for image components
  whose source is an http(s) URL.

Passes the 71 official OpenUI Lang conformance cases (59 L1 + 12 L2) in the repository's test suite.

Install: copy `addons/openui` into your project. Enable **OpenUI** under Project Settings > Plugins only if you want
the editor dock.

### World: short

Optional 3D addon for OpenUI for Godot: streamed OpenUI Lang becomes a themed 3D scene. Needs the core addon.

### World: long

OpenUI for Godot: World renders OpenUI Lang world programs as 3D parts (tables, shelves, enemies, dice, map tables,
choice cards and more) through `OpenUIWorldView`, while the program streams. It ships four themes (paper, sci-fi,
dungeon, ember) with CC0 models, textures and sounds and SIL OFL fonts; `set_theme()` switches them without changing
the program. Supported parts can be edited with the in-game part inspector, and a scene can be baked to a static
`.tscn`.

Requires the core addon, `addons/openui` (the "OpenUI for Godot" entry).

Install: copy `addons/openui` and `addons/openui_world` into your project. Third-party asset licenses are listed in
`addons/openui_world/assets/CREDITS.md`.

## Compatibility check

Both addons need Godot 4.4 or newer (standard build; the .NET build is not tested). Each release was checked
with its official Linux x86_64 binary, verified against the release's `SHA512-SUMS.txt`:

| Godot | Core, blank project | Core + world, blank project | Test suite (`tools/run_tests.sh --no-blank`) |
|---|---|---|---|
| 4.4.1 | OK | OK | 55/55 |
| 4.5.2 | OK | OK | 55/55 |
| 4.6.3 | OK | OK | 55/55 |
| 4.7 | OK | OK | 55/55 (56/56 with the blank-project check) |

The blank-project columns are `tools/verify_blank_project.sh` (packaged addons unzipped into an empty project,
imported with the editor plugins on, then run). CI runs the same suite plus the blank-project check on each of
these versions (`compat` job in `.github/workflows/tests.yml`).

What older versions needed:

- The editor dock used `EditorDock` and `EditorPlugin.add_dock()`, which arrived in 4.6; on 4.4 and 4.5 the plugin
  failed to parse. `addons/openui/plugin.gd` now looks them up by name and falls back to `add_control_to_dock()`.
- On 4.4, setting the bake dialog's path before it was in the tree logged `Condition "!is_inside_tree()"`; the
  dialog is now added first.
- Rechecked on 4.4.1 after the 0.4.0 merges (56 tests then): one run of `layout_stability_smoke` failed (a sci-fi
  foe moved 1.1 m after it showed) and two reruns passed; one first-open import of the release zips crashed inside
  the 4.4.1 editor (core dump in `variant_op.cpp`) and two reruns passed. 4.5.2 and 4.6.3 were not rerun after
  the merges; 4.7 passed the full suite.
- 4.4's headless import of glTF models logs `Parameter "t" is null` from the dummy renderer (engine side, not addon
  code); the blank-project check ignores exactly that pair.

Godot 4.3 and older were not tested, so 4.4 is the stated minimum (the `.uid` files next to the scripts are a 4.4
feature).

Rerun one version locally (scratch copy, so the older editor does not touch this checkout's `.godot/`):

```bash
export GODOT=/path/to/Godot_v4.4.1-stable_linux.x86_64
tools/verify_blank_project.sh
cp -r . /tmp/openui-compat && rm -rf /tmp/openui-compat/.godot /tmp/openui-compat/.home
(cd /tmp/openui-compat && tools/run_tests.sh --no-blank)
```

## Packages

`tools/package_addon.sh` writes both addon zips to `dist/` (`addons/openui` and `addons/openui_world`, each with the
license). `tools/verify_blank_project.sh` unpacks them into blank projects and checks the core alone, then core +
world. `tools/package_release.sh` builds the GitHub Release zips from the committed tree; check them with:

```bash
OPENUI_CORE_ZIP=dist/release/openui-core.zip OPENUI_WORLD_ZIP=dist/release/openui-world.zip tools/verify_blank_project.sh
```

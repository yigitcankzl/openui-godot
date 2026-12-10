# OpenUI for Godot

OpenUI Lang renderer for Godot 4 — the model writes what, your theme decides how it looks.

![One recorded live OpenUI Lang answer streaming into paper, then switching to sci-fi and dungeon without changing the program](docs/hero.gif)

Streamed OpenUI Lang becomes native Godot nodes—`Control` panels or 3D world parts—statement by statement.<br>
The same program can render in any installed theme.<br>
Edit any generated part in the Inspector, then bake the result to `.tscn`.

## Quick start

Use the standard Godot 4.7 build, not .NET:

```bash
git clone https://github.com/yigitcankzl/openui-godot
cd openui-godot
source tools/env.sh
$GODOT --headless --path . --import
$GODOT --path .
```

The last command opens the bundled launcher. With no key it replays recorded model answers through the real streaming path; live mode reads these names from `.env` or the environment:

```text
OPENUI_LLM_API_BASE
OPENUI_LLM_API_KEY
OPENUI_LLM_MODEL
```

To use the renderer in another project, copy `addons/openui` into that project's `addons/` folder, then enable **OpenUI** under **Project > Project Settings > Plugins**.

Panel (`main.gd` on a `Control` root):

```gdscript
extends Control
func _ready() -> void:
    var view := OpenUIView.new()
    add_child(view)
    view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    view.set_program('root = Text("Panel path works")')
```

World (`main.gd` on a `Node3D` root):

```gdscript
extends Node3D
func _ready() -> void:
    var view := OpenUIWorldView.new()
    add_child(view)
    var table := Marker3D.new(); add_child(table)
    view.register_anchor("table", table)
    view.set_program(FileAccess.get_file_as_string(
        "res://addons/openui/world3d/recordings/smoke_world.oui"))
```

Both paths are exercised from a packaged addon in a blank project by [`tools/verify_blank_project.sh`](tools/verify_blank_project.sh).

## Why OpenUI Lang instead of tool calls?

- Partial statements render while the answer is still streaming; the screen does not wait for a complete tool-call batch.
- One declarative program gives the game a stable artifact it can diff, patch, inspect, and bake.
- `Query` and `Mutation` call GDScript you register, so inventory, combat, permissions, and validation stay in game code.
- Theme switching changes presentation without asking the model to rewrite content or state.
- The parser, interactions, and streaming/batch equivalence are checked against fixtures and randomized chunk splits.

## Themes

![The same map, ambush, and shop programs rendered as paper, sci-fi, and dungeon worlds](docs/shots/themes-3x3.jpg)

A theme is a folder. The bundled `ember` example is a roughly 30-line, data-only `theme.tres`: it changes the palette and fonts and swaps model resources without touching the renderer.

```text
addons/openui/world3d/themes/ember/
  theme.tres
  fonts/DMSerifDisplay-Regular.ttf
  fonts/Karla.ttf
```

```ini
id = "ember"
display_name = "Ember"
part_visuals = { "Enemy": { "skeleton_warrior": <PackedScene> } }
part_fallbacks = { "Enemy": "ember_figure", "Item": "ember_item" }
palette = { "bg": <Color>, "surface": <Color>, "ink": <Color>, "accent": <Color> }
display_font = <FontFile: DMSerifDisplay-Regular.ttf>
ui_font = <FontFile: Karla.ttf>
```

See [World themes](docs/THEMES.md) for the complete Ember resource, folder contract, animated skin themes, and custom-part hooks.

## Edit and bake

<img src="docs/shots/theme-paper-edit.png" alt="The in-game part inspector editing a paper enemy and its OpenUI Lang statement" width="49%"> <img src="docs/shots/bake-world-editor.png" alt="A baked themed world scene open in the Godot editor" width="49%">

Generated parts are ordinary `Node3D` children with exported properties.<br>
Inspector edits rewrite only the matching OpenUI Lang statement and preserve the rest of the program.<br>
**Bake** saves a standalone themed scene under `res://baked/` and opens it in the editor.

## Evidence

| Check | Result | Source |
|---|---:|---|
| OpenUI L1 conformance | 59/59 | [`tests/run_conformance.gd`](tests/run_conformance.gd) |
| OpenUI L2 interactions | 12/12 | [`tests/run_conformance.gd`](tests/run_conformance.gd) |
| Panel stream fuzz | 14,240 streams, 0 mismatches; 1,850 recovery cases | [`tests/stream_fuzz.gd`](tests/stream_fuzz.gd) |
| World stream fuzz | 640 streams, 0 mismatches across 8 recordings | [`tests/world_stream_fuzz.gd`](tests/world_stream_fuzz.gd) |
| Live adventure evaluation | 28/28 usable turns; 1,169 ms median first object | [`docs/EVALS.md`](docs/EVALS.md) |

## Docs

- [3D world renderer, custom parts, editing, and baking](docs/WORLD.md)
- [Theme folders and switching](docs/THEMES.md)
- [Live-model evaluation method and results](docs/EVALS.md)
- [Component and function coverage](docs/COVERAGE.md)
- [Web export and proxy setup](docs/WEB.md)
- [Addon-only installation notes](addons/openui/README.md)

## Limitations

Recorded replays work offline; live answer quality depends on the selected model, and the bundled replays are recorded live answers.

## More

- [Game Kit](docs/GAME_KIT.md)
- Existing-game integrations: [Godot TPS](examples/integrations/tps-demo/README.md), [GDQuest Open RPG](examples/integrations/godot-open-rpg/README.md), and [Kenney City Builder](examples/integrations/Starter-Kit-City-Builder/README.md)
- [Streaming benchmarks](docs/BENCH.md)

## License and credits

[MIT](LICENSE), Copyright (c) 2026 Yigitcan Kizil. OpenUI Lang conformance fixtures retain their upstream MIT notice in [`tests/fixtures/LICENSE.openui`](tests/fixtures/LICENSE.openui). Third-party models, textures, fonts, and sounds are listed in the [world asset credits](addons/openui/world3d/assets/CREDITS.md), [paper credits](addons/openui/world3d/themes/paper/assets/CREDITS.md), [sci-fi credits](addons/openui/world3d/themes/scifi/assets/CREDITS.md), and [audio credits](assets/audio/CREDITS.md).

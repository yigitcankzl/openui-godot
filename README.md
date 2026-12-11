# OpenUI for Godot

OpenUI Lang renderer for Godot 4 — the model writes what, your theme decides how it looks.

![One recorded live OpenUI Lang answer streaming three choice cards into paper, then switching to sci-fi and dungeon without changing the program](docs/hero.gif)

The hero is the adventure's opening beat: a recorded live answer (qwen3-next-80b-instruct) to a prompt that names the three destinations, replayed at its recorded chunk timings. It demonstrates streaming and theme switching, not an independent story sample.

Streamed OpenUI Lang becomes native Godot nodes—`Control` panels or 3D world parts—statement by statement.<br>
The same program can render in any installed theme.<br>
Edit supported generated parts in the in-game Inspector, then bake a static themed snapshot to `.tscn`.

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

The renderer ships as two addons:

| Addon | What it holds | Size |
|---|---|---|
| `addons/openui` | Core: streaming parser, `OpenUIView`, component registry, the Intelligent UI, OpenUI default (82 components) and game-kit libraries, functions, `Query`/`Mutation` tools, `OpenUITheme`, editor dock | about 1 MB |
| `addons/openui_world` | Optional: `OpenUIWorldView`, 3D world parts, the paper/sci-fi/dungeon/ember themes with their CC0 models, textures and sounds, world baker, part inspector | about 48 MB |

Copy `addons/openui` into another project's `addons/` folder for UI, then enable **OpenUI** under **Project > Project Settings > Plugins**. Add `addons/openui_world` as well for 3D worlds and themes; it depends on the core addon.

Panel (`main.gd` on a `Control` root):

```gdscript
extends Control
func _ready() -> void:
    var view := OpenUIView.new()
    add_child(view)
    view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    view.set_program('root = Text("Panel path works")')
```

World (`main.gd` on a `Node3D` root, needs `addons/openui_world`):

```gdscript
extends Node3D
func _ready() -> void:
    var view := OpenUIWorldView.new()
    add_child(view)
    var table := Marker3D.new(); add_child(table)
    view.register_anchor("table", table)
    view.set_program(FileAccess.get_file_as_string(
        "res://addons/openui_world/recordings/smoke_world.oui"))
```

Both paths are exercised from the packaged addons in a blank project by [`tools/verify_blank_project.sh`](tools/verify_blank_project.sh): first with the core addon alone (panel + streaming), then with both addons (panel + world).

## Run the tests

Headless, from the repository root after `source tools/env.sh`. Each test exits non-zero on failure:

```bash
$GODOT --headless --path . -s tests/run_conformance.gd        # L1 conformance: 59/59, L2 conformance: 12/12
$GODOT --headless --path . -s tests/readme_streaming_smoke.gd # README streaming snippet: OK
$GODOT --headless --path . -s tests/stream_fuzz.gd            # stream fuzz: 14240 streams, 0 mismatches (~6 min)
tools/verify_blank_project.sh                                 # packaged addons in a blank project (core only, core + world): OK
```

Every other `tests/*.gd` file runs the same way (`tests/live_smoke.gd -- replay` for the offline replay check).

## Streaming API

`push()` accepts arbitrary text chunks. Registered tools provide the host-owned reads and writes used by `Query` and `Mutation`:

```gdscript
var view := OpenUIView.new()
add_child(view)
view.register_tool("load_items", func(_args: Dictionary): return [])
view.register_tool("save_item", func(args: Dictionary): return {"saved": args.id})
var source := """items = Query("load_items", {}, [])
save = Mutation("save_item", {id: "potion"})
root = Card([Text("Streaming inventory"), Button("Save", Action([@Run(save), @Run(items)]))])"""
for offset in range(0, source.length(), 24):
    view.push(source.substr(offset, 24))
view.end_stream()
```

## Default component library

![A hand-authored program using OpenUI's default library: snippet cards, an area chart in tabs, a table with tag cells, image cards, steps, a callout, a form with select, chips, slider and switches, and an accordion](docs/shots/default-library.png)

Set `view.library_preset = "default"` to render OpenUI's own default library (the `@openuidev/react-ui` `openuiLibrary`, 82 components: `Stack`, `Tabs`, `Accordion`, `Modal`, `Table`, nine chart types, `Form` inputs, card blocks, ...) as native Godot Controls, and give the model `addons/openui/library/default.prompt.txt`. The program in the screenshot is hand-authored (`examples/default_library/showcase.oui`); **Replay stream** in `examples/default_library/default_library.tscn` streams it in chunks. Per-component status is in [COVERAGE](docs/COVERAGE.md#default-library-defaultspecjson).

## Panel path

![A recorded model answer streaming KPI cards, a chart and a table into ordinary Godot Control nodes, statement by statement, beside the X-ray stream view](docs/panel.gif)

In the bundled Live 2D example a recorded model answer streams Intelligent UI's `Card`, `Grid`, `Chart`, and `Table` into ordinary `Control` nodes, one statement at a time; the X-ray on the left shows the raw OpenUI Lang as it arrives. (The recording is untimed, so the GIF replays it at a fixed token rate.)

## Demo controls

- **Click** captures mouse look or activates the focused world part.
- **E** activates the focused world part.
- **Y** cycles the paper, sci-fi, and dungeon showcase themes; click the theme chip to include Ember.
- **T** opens the storyteller prompt.
- **X** toggles the stream X-ray.
- **B** opens Brom's shop window, **C** the character sheet and quest log (hand-authored programs, no model call).
- **Esc** releases the mouse or closes the part inspector.

## Why OpenUI Lang instead of tool calls?

- Partial statements render while the answer is still streaming; the screen does not wait for a complete tool-call batch.
- One declarative program gives the game a stable artifact it can diff, patch, inspect, and bake.
- `Query` and `Mutation` call GDScript you register, so inventory, combat, permissions, and validation stay in game code.
- Theme switching changes presentation without asking the model to rewrite content or state.
- The parser, interactions, and streaming/batch equivalence are checked against fixtures and randomized chunk splits.

## Themes

![The same map, ambush, and shop programs rendered as paper, sci-fi, and dungeon worlds](docs/shots/themes-3x3.jpg)

A theme is a folder. The bundled `ember` example is a small, data-only `theme.tres`: it changes the palette and fonts and swaps model resources without touching the renderer.

```text
addons/openui_world/themes/ember/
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

### In-game windows

![The same shop window in dungeon, paper, and sci-fi, with one in-scene shot each](docs/shots/gameui-3themes.jpg)

The model writes what, the theme decides how, for the world and for the menus. A world program may add one `Window(title, children, subtitle?, side?)` beside its world parts. Its children are standard OpenUI components (`Card`, `Row`, `Title`, `Text`, `Badge`, `Button`, `Chart`, `Icon`, ...). They become native Godot Controls in a frame the active theme draws: a die-cut printed card (paper), a chamfered holo panel (sci-fi), a stitched leather ledger (dungeon). Cards appear as their statements complete, **Y** restyles the window with the world without touching the program, and a `Button` reuses the world part's `Action`, so **Buy** runs the same `buy_item` Mutation as the 3D ware. In the adventure press **B** or **C**; the programs are `examples/adventure/recordings/window-shop.oui` and `window-character.oui`, shown as `PREVIEW · HAND-AUTHORED PROGRAM`.

See [World themes](docs/THEMES.md) for the complete Ember resource, folder contract, animated skin themes, and custom-part hooks.

## Edit and bake

<img src="docs/shots/theme-paper-edit.png" alt="The in-game part inspector editing a paper enemy and its OpenUI Lang statement" width="49%"> <img src="docs/shots/bake-world-editor.png" alt="A baked themed world scene open in the Godot editor" width="49%">

The in-game Inspector edits Enemy, Item, Dice, Note, ChoiceCard, CoinPile, Say, PriceTag, and Prop (scenery) properties, placement, and rotation; MapTable is not currently inspector-editable.<br>
Those edits rewrite only the matching OpenUI Lang statement and preserve the rest of the program.<br>
**Bake** saves a static themed snapshot under `res://baked/`: the in-game button only writes the file, while **World scene > Bake to scene** in the editor dock also opens that world snapshot in the editor. Panel baking writes the chosen `.tscn` path.

## Evidence

| Check | Result | Source |
|---|---:|---|
| OpenUI L1 conformance | 59/59 | [`tests/run_conformance.gd`](tests/run_conformance.gd) |
| OpenUI L2 interactions | 12/12 | [`tests/run_conformance.gd`](tests/run_conformance.gd) |
| Panel stream fuzz | 14,240 streams, 0 mismatches; 1,850 recovery cases | [`tests/stream_fuzz.gd`](tests/stream_fuzz.gd) |
| World stream fuzz | 640 streams, 0 mismatches across 8 recordings | [`tests/world_stream_fuzz.gd`](tests/world_stream_fuzz.gd) |
| OpenUI default library | 82/82 components render native Controls (76 full, 6 partial); 6/6 upstream examples; 28 random-chunk streams match the one-shot parse | [`tests/default_library_smoke.gd`](tests/default_library_smoke.gd) · [coverage](docs/COVERAGE.md#default-library-defaultspecjson) |
| Live adventure evaluation | 30 capped live calls: the first 6 exposed a no-root prompt bug (fixed); the last 24 were 24/24 usable; the final 3, after the prompt-echo fix, were 3/3 usable with 0 copy matches and an 872 ms median first object | [method](docs/EVALS.md) · [redacted report](docs/evals/adventure-live-2026-12-10.json) |

## Docs

- [3D world renderer, custom parts, editing, and baking](docs/WORLD.md)
- [Theme folders and switching](docs/THEMES.md)
- [Live-model evaluation method and results](docs/EVALS.md)
- [Component and function coverage](docs/COVERAGE.md)
- [Web export and proxy setup](docs/WEB.md)
- Addon-only installation notes: [core](addons/openui/README.md), [world](addons/openui_world/README.md)

## Limitations

Recorded replays work offline; live answer quality depends on the selected model, and the bundled replays are recorded live answers.

## More

- [Game Kit](docs/GAME_KIT.md)
- Existing-game integrations: [Godot TPS](examples/integrations/tps-demo/README.md), [GDQuest Open RPG](examples/integrations/godot-open-rpg/README.md), and [Kenney City Builder](examples/integrations/Starter-Kit-City-Builder/README.md)
- [Streaming benchmarks](docs/BENCH.md)

## License and credits

[MIT](LICENSE), Copyright (c) 2026 Yigitcan Kizil. OpenUI Lang conformance fixtures retain their upstream MIT notice in [`tests/fixtures/LICENSE.openui`](tests/fixtures/LICENSE.openui). Third-party models, textures, fonts, and sounds are listed in the [world asset credits](addons/openui_world/assets/CREDITS.md), [paper credits](addons/openui_world/themes/paper/assets/CREDITS.md), [sci-fi credits](addons/openui_world/themes/scifi/assets/CREDITS.md), and [audio credits](assets/audio/CREDITS.md).

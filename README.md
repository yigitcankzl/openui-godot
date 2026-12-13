# OpenUI for Godot

[![tests](https://github.com/yigitcankzl/openui-godot/actions/workflows/tests.yml/badge.svg)](https://github.com/yigitcankzl/openui-godot/actions/workflows/tests.yml)

OpenUI Lang renderer for Godot 4 — the model writes what, your theme decides how it looks.

**Try the Playground in your browser:** https://openui-godot.yigitcankzl.dev (no install, no key) · **Demo video (1 min):** https://youtu.be/epaAQVjM45Q

| The Playground: paste or stream any OpenUI Lang answer | A live answer streaming into a 3D world |
|---|---|
| ![The Playground: an OpenUI Lang program streaming into native Godot Controls, with the streamed lines tinted in the editor](docs/shots/playground-streaming.png) | ![One recorded live OpenUI Lang answer (two skeleton knights, a stone bridge, a campfire and a ruined tower) streaming into the dungeon at 4× speed, then switching to paper and sci-fi without changing the program](docs/hero.gif) |

**Install:** download [`openui-core.zip`](https://github.com/yigitcankzl/openui-godot/releases/latest/download/openui-core.zip), unzip it into your Godot 4.7 project and open the project: that adds `addons/openui`, with nothing to build or run. For 3D worlds and themes, add [`openui-world.zip`](https://github.com/yigitcankzl/openui-godot/releases/latest/download/openui-world.zip) the same way.

**71/71 official conformance (59 L1 + 12 L2)** · all 82 OpenUI default components · 14,560 fuzzed panel streams and 800 world streams, 0 mismatches in CI · sized placeholders hold every reference that has not streamed yet · pure GDScript, no native code · [component coverage](docs/COVERAGE.md)

The 3D clip is a recorded live answer (qwen3-next-80b-instruct, 11 Dec) to "Two skeleton knights guard a stone bridge by a campfire and a ruined tower. Roll to strike.", replayed at its recorded chunk timings played four times faster (the GIF says so), then switched with the Y key a player uses. It demonstrates streaming and theme switching, not an independent story sample. `tools/record_hero_gif.sh` rebuilds it.

Streamed OpenUI Lang becomes native Godot nodes—`Control` panels or 3D world parts—statement by statement.<br>
The same program can render in any installed theme.<br>
Edit supported generated parts in the in-game Inspector, then bake a static themed snapshot to `.tscn`.

## Try the demo

Use the standard Godot 4.7 build, not .NET:

```bash
git clone https://github.com/yigitcankzl/openui-godot
cd openui-godot
source tools/env.sh
$GODOT --headless --path . --import
$GODOT --path .
```

The last command opens the bundled launcher. With no key it runs in replay mode: each demo has no free-text prompt, lists the prompts it has recorded answers for (exact wording, tagged with model and date, or "hand-authored"), and plays them through the real streaming path. Live mode reads these names from `.env` or the environment:

```text
OPENUI_LLM_API_BASE
OPENUI_LLM_API_KEY
OPENUI_LLM_MODEL
```

### Try it in your browser: the Playground

**Open it: https://openui-godot.yigitcankzl.dev** (runs in the browser, replay mode, no key)

The web build opens the same launcher as the desktop one, with no install and no key. Its second card, **Playground** (key 2), is the quickest way to check this renderer against your own model output:

![The Playground: an OpenUI Lang program streaming into native Godot Controls, with the streamed lines tinted in the editor](docs/shots/playground-streaming.png)

- **Paste any OpenUI Lang answer** (Ctrl+V, or the Paste button) or pick a sample: upstream OpenUI docs examples, recorded model answers, a game-kit panel, a 3D scene from the adventure, and one broken on purpose.
- **Stream** replays it through `push()` in chunks from 1 character up to whole statements, at 5 to 480 chunks per second; **Render instantly** parses it in one go. It shows statements, errors and warnings (click one to jump to its line), node count and time to the first node.
- The library is picked from the component names (OpenUI default library, Intelligent UI, game kit or 3D world parts) or by hand. Panels render in `OpenUIView`; world programs render on the adventure's own table through `OpenUIWorldView`.
- **Y** (or the Theme menu) restyles without touching the program: Dark, Parchment, the paper / sci-fi / dungeon window frames and Tavern shop for panels; paper, sci-fi, dungeon and Ember for 3D.

| The same default-library answer in the sci-fi window frame | A live-recorded 3D answer on the paper table |
|---|---|
| ![The upstream KPI and product cards example rendered inside the sci-fi window frame](docs/shots/playground-scifi-frame.png) | ![A recorded qwen3 answer: two skeleton knights, a tower, a bridge and a die on the paper pop-up table](docs/shots/playground-world.png) |

In the browser, Ctrl+V reads the page's own paste event, so no clipboard permission is needed. The Paste button asks the clipboard API; if the browser refuses, a paste box opens over the game. Details and the browser test are in [docs/WEB.md](docs/WEB.md#playground).

### Placeholders while streaming

A model often writes `root = Stack([header, kpis, chart])` first and defines the children afterwards. Until a child arrives, its slot holds a sized placeholder (a skeleton with a shimmer, in the view's theme), and the real node takes the same index when it renders. Nodes already on screen are never rebuilt, so their state and focus stay. In 3D, a ghost in the theme's accent colour stands where each part will appear, at its size, and pending children wait as tokens at their parent's anchor. `stream_placeholders = false` turns them off. [`tests/placeholder_stream_smoke.gd`](tests/placeholder_stream_smoke.gd) checks every push of four 1-character streams for gaps.

| Default library, mid-stream (Dark, then Y to Parchment) | 3D: tokens for the figures, dice and speech still to come |
|---|---|
| ![The upstream KPI cards example mid-stream: two KPI cards rendered, the third and the product cards held by shimmer skeletons](docs/shots/placeholders/panel-dark.png) | ![The skeleton knights answer mid-stream on the paper table: tower, bridge and campfire placed, four tokens waiting for the rest](docs/shots/placeholders/world.png) |

## For developers

### Install

Each [release](https://github.com/yigitcankzl/openui-godot/releases/latest) has two zips, one folder each: `openui-core.zip` holds `addons/openui` (UI) and `openui-world.zip` holds `addons/openui_world` (3D worlds and themes; it needs the core). Unzip into your project's root, or copy the folders from this repository into your `addons/`, and open the project in Godot 4.7: no `env.sh`, no command-line import. Enabling **OpenUI** under **Project > Project Settings > Plugins** is only needed for the editor dock: **Paste OpenUI Lang** (paste an answer, see it render and stream), **Panel tools** (live preview and **Bake to scene**) and, with the world addon, **World scene**.

| Addon | What it holds | Size |
|---|---|---|
| `addons/openui` | Core: streaming parser, `OpenUIView`, component registry, the Intelligent UI, OpenUI default (82 components) and game-kit libraries, functions, `Query`/`Mutation` tools, `OpenUITheme`, editor dock | about 1 MB |
| `addons/openui_world` | Optional: `OpenUIWorldView`, 3D world parts, the paper/sci-fi/dungeon/ember themes with their CC0 models, textures and sounds, world baker, part inspector | about 42 MB |

### 60-second quick start

Attach this to any `Control` scene root and run. Chunks can be any size, so pass model deltas straight to `push()` as they arrive:

<!-- tests/readme_streaming_smoke.gd runs this block verbatim -->
```gdscript
extends Control

func _ready() -> void:
    var view := OpenUIView.new()
    add_child(view)
    view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    # Query and Mutation call host functions you register; game state stays in game code.
    view.register_tool("load_items", func(_args: Dictionary): return [])
    view.register_tool("save_item", func(args: Dictionary): return {"saved": args.id})
    view.action.connect(func(event: Dictionary): print(event.type, " ", event.humanFriendlyMessage))
    var source := """items = Query("load_items", {}, [])
save = Mutation("save_item", {id: "potion"})
root = Card([Text("Streaming inventory"), Button("Save", Action([@Run(save), @Run(items)]))])"""
    for offset in range(0, source.length(), 24):
        view.push(source.substr(offset, 24))
    view.end_stream()
```

The 3D version (needs `addons/openui_world`) is the same calls on a `Node3D` root; anchors tell the model's parts where to stand:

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

### API

`OpenUIView` (a `Control`) renders panels; `OpenUIWorldView` (a `Node3D`) renders world parts. They share the streaming and runtime surface:

| Call or signal | Panel | World | What it does |
|---|:-:|:-:|---|
| `push(chunk) -> Dictionary` | yes | yes | Feed any slice of the model's answer; completed statements render immediately. |
| `end_stream() -> Dictionary` | yes | yes | Finish the stream with one full parse; returns `{root, errors, statements, ...}`. |
| `set_program(text)` / `apply_patch(text)` | yes | yes | Render a whole program, or merge an edit answer into the current one. |
| `register_tool(name, callable)` | yes | yes | Host function behind `Query`/`Mutation`; return a value or a `Signal`. |
| `refresh_queries()`, `reset()` | yes | yes | Re-run every `Query`; clear the program and nodes. |
| `statement_node(id)`, `program_text()`, `state_snapshot()` | yes | yes | Node for a statement id, current source, `$state` values. |
| signal `action(event)` | yes | yes | `@ToAssistant` and custom actions: `{type, params, humanFriendlyMessage, formName, formState}`. |
| signal `tool_call(name, args, callback)` | yes | yes | Answer tools asynchronously (network, MCP) by calling `callback(value)`. |
| signals `statement_completed(id)`, `chunk_pushed(text)`, `stream_finished` | yes | yes | Stream progress hooks. |
| `stream_placeholders`, `placeholder_count()` | yes | yes | Placeholders for references not streamed yet (on by default); how many are showing. |
| `set_theme_preset(name)` | yes | | `default_dark`, `parchment`, `tavern_board`, `tavern_shop`. |
| `set_theme(id_or_theme)`, `available_themes()`, signal `theme_changed` | | yes | Switch theme folders live; the program and state are kept. |
| `register_anchor(name, node)`, `register_asset(key, resource)`, `register_part(name, script, schema)` | | yes | Host-owned places, models and custom parts; the model never sees `res://` paths. |
| `edit_part(id, changes)`, signal `part_edited` | | yes | Rewrite one statement in place (used by the in-game Inspector). |
| `bake_to_path(path)` | | yes | Save a static themed `.tscn` snapshot. Panels: `OpenUISceneBaker.save_view_to_path(view, path)`. |

For a model connection, `OpenUISession` binds a view to an `OpenUILLMClient` (any OpenAI-compatible endpoint) and streams answers with `ask(message)`; see [`tests/live_smoke.gd`](tests/live_smoke.gd) for the wiring.

### Render into your own game

Panels and the world addon's parts are OpenUI's own nodes. `OpenUISceneRenderer` (core addon) renders OpenUI Lang into **your game's** nodes instead: register components by signature with a factory that uses your own scenes and code, and a streamed answer creates, updates and removes real game objects statement by statement.

```gdscript
var scene := OpenUISceneRenderer.new()
scene.target = $Level/Spawned                  # where returned nodes go (default: the renderer's parent)
add_child(scene)
scene.register("Robot(at: number[], facing?: number)", func(p: Dictionary) -> Node3D:
    var robot := preload("res://enemies/robot.tscn").instantiate()
    robot.position = Vector3(p.at[0], 0, p.at[1])
    robot.rotation_degrees.y = p.get("facing", 0)
    return robot)
scene.register("Crate(at: number[], size?: \"small\" | \"big\")", make_crate)
system_prompt += scene.library_prompt()       # signatures and descriptions for the model

# root = Scene([guard, box])  /  guard = Robot([4, 2], 180)  /  box = Crate([5, 2], "big")
for chunk in answer_chunks: scene.push(chunk) # each object appears when its line is complete
scene.end_stream()                            # exactly the one-shot parse; dropped objects are removed
```

A factory may return a `Node` (added under `target` unless it already has a parent), any other handle (a GridMap cell list, an id) or `null`; optional `update(handle, props)` and `remove(handle)` callables follow it. Signature types are `string`, `number`, `boolean`, `object`, `any`, `"a" | "b"`, `T[]`, `Node` and `Node[]` (child components, rendered too); `Scene(children: Node[], title?: string)` is the built-in root. Signals `node_created`, `node_updated`, `node_removed` drive camera moves or effects, `rendered()` lists what is on screen, and `play(text, chunk, interval)` replays a recording. [`tests/scene_renderer_smoke.gd`](tests/scene_renderer_smoke.gd) checks streamed against one-shot results at seven chunk sizes.

The three existing-game integrations use it with their own systems (press **P** in each; hand-authored answers, not model recordings): the city builder grows a street block on its GridMap and pays for it from its cash, the TPS demo stages an ambush with its red robots, level props and light sticks, and Open RPG places NPCs with Dialogic lines, a treasure chest and pickups on its gameboard. `tools/games/ingame_smoke.sh` runs each game and compares the streamed objects with a one-shot parse.

| City builder: `east_end.oui` | TPS demo: `ambush.oui` | Open RPG: `market_day.oui` |
|---|---|---|
| ![Kenney city builder: roads, houses, a garage, parks and a fountain square built on the game's grid from a streamed answer](docs/shots/game-Starter-Kit-City-Builder-world.png) | ![Godot TPS demo: three red robots, a container, crates, gas tanks and a red light stick placed in the cargo hall](docs/shots/game-tps-demo-world.png) | ![GDQuest Open RPG: three new townspeople, a chest and pickups in the town square, the merchant speaking her line in the game's dialogue box](docs/shots/game-godot-open-rpg-world.png) |

### Run the tests

```bash
source tools/env.sh
tools/run_tests.sh             # every test headless, PASS/FAIL table, non-zero exit on failure (~6 min)
tools/run_tests.sh --full      # same, with the stream fuzzers at full size (14,560 + 800 streams, ~15 min)
tools/run_tests.sh run_conformance readme_streaming_smoke   # pick tests by file name
```

CI runs the same script on every push ([workflow](.github/workflows/tests.yml)): the whole suite with a fuzz subset and the blank-project check of both packaged addons, plus the full-size fuzzers in a second job. No test calls a live model. Full logs are written to `.home/test-logs/`.

## Default component library

![A hand-authored program using OpenUI's default library: snippet cards, an area chart in tabs, a table with tag cells, image cards, steps, a callout, a form with select, chips, slider and switches, and an accordion](docs/shots/default-library.png)

Set `view.library_preset = "default"` to render OpenUI's own default library (the `@openuidev/react-ui` `openuiLibrary`, 82 components: `Stack`, `Tabs`, `Accordion`, `Modal`, `Table`, nine chart types, `Form` inputs, card blocks, ...) as native Godot Controls, and give the model `addons/openui/library/default.prompt.txt`. The program in the screenshot is hand-authored (`examples/default_library/showcase.oui`); **Replay stream** in `examples/default_library/default_library.tscn` streams it in chunks. Per-component status is in [COVERAGE](docs/COVERAGE.md#default-library-defaultspecjson).

## Panel path

![A recorded model answer streaming KPI cards, a chart and a table into ordinary Godot Control nodes, statement by statement, beside the X-ray stream view](docs/panel.gif)

In the bundled Live 2D example a recorded model answer streams Intelligent UI's `Card`, `Grid`, `Chart`, and `Table` into ordinary `Control` nodes, one statement at a time; the X-ray on the left shows the raw OpenUI Lang as it arrives. (The recording is untimed, so the GIF replays it at a fixed token rate.)

## Demo controls

- **Click** captures mouse look or activates the focused world part.
- **E** activates the focused world part.
- **Y** cycles the paper, sci-fi, and dungeon showcase themes; click the theme chip to include Ember. In the Playground it cycles the themes of the current target whenever the code editor does not have the keyboard; the `Y next` hint beside the theme menu is also a button.
- **T** opens the storyteller prompt (in replay mode, the list of recorded requests: **1**-**8** play one, **R** replays, **N** plays the next).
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
| Panel stream fuzz | 14,560 streams, 0 mismatches; 1,870 recovery cases | [`tests/stream_fuzz.gd`](tests/stream_fuzz.gd) |
| World stream fuzz | 800 streams, 0 mismatches across 10 recordings | [`tests/world_stream_fuzz.gd`](tests/world_stream_fuzz.gd) |
| Streaming placeholders | Every push of 4 one-character streams (2 panel, 2 world): no empty slot, each reference renders at its placeholder's index, none left after `end_stream()` | [`tests/placeholder_stream_smoke.gd`](tests/placeholder_stream_smoke.gd) |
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

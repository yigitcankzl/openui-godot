# OpenUI for Godot

A pure-GDScript renderer for [OpenUI Lang](https://github.com/thesysdev/openui): stream a model's UI program into native Godot `Control` nodes, even onto a quad inside a 3D world.

![A live quest board in the 3D tavern](docs/shots/tavern-style-board.png)

![React and Godot renderer parity](docs/parity/parity-grid.png)

**59/59** L1 conformance · **12/12** L2 conformance · **46/50** Intelligent UI components full · **55/59** functions full · no GDExtension, no C#, no web view. Godot 4.7.

## Why it is interesting

- **Native, not embedded.** Every component is a real `Control` (`VBoxContainer`, `Tree`, `LineEdit`, ...). Themes, focus, and input work as in any Godot UI, and the view can sit in a `SubViewport` mapped onto 3D geometry.
- **Streaming that stays smooth.** The parser is incremental. Nodes have stable identity, are reconciled and never rebuilt per chunk, forward references resolve when their definition arrives, and new content is revealed with light pacing.
- **Tools and state.** `Query`, `Mutation`, `$state`, `@Run`, `@ToAssistant` and form payloads run against tools you register from GDScript.
- **Three surfaces.** A 3D game (live quest board and shop), a plain 2D app, and an editor dock that edits real scene nodes with undo.

## Install

1. Copy `addons/openui` into your project (or open this repo directly in Godot 4.7).
2. Project Settings > Plugins > enable **OpenUI** (only needed for the editor dock; the runtime classes work without it).

## Quick start

```gdscript
extends Control

func _ready() -> void:
	var view := OpenUIView.new()
	add_child(view)
	view.register_tool("get_gold", func(_args: Dictionary) -> Variant: return {"gold": 120})
	view.action.connect(func(event: Dictionary) -> void: print(event))
	# Chunks can arrive in any split; here they are fed by hand instead of a model.
	view.push('root = Col([title, coins])\ntitle = Title("Shop", "xl")\n')
	view.push('coins = Text("Gold: " + gold.gold)\ngold = Query("get_gold", {}, {gold: 0})\n')
	view.end_stream()
```

For a model-driven screen add `OpenUILLMClient` + `OpenUISession`: `session.bind(view, client)`, `session.register_tool(...)`, then `session.ask("a blacksmith shop")`. The session builds the system prompt, streams chunks into the view with `push`, and sends `@ToAssistant` button actions back as follow-up questions.

## Run the examples

Set up the shell once: `source tools/env.sh` (puts Godot at `$GODOT` and keeps user data in the repo).

| Example | Run | What it shows |
|---|---|---|
| Tavern (3D) | `$GODOT --path .` (main scene) | Walk with WASD, `E` to talk to Mara (quests) or Brom (shop), click the board and sign, and press `M` to mute. Accept sets a marker at the cellar hatch; Buy changes gold and inventory through registered tools. Add `-- replay` to force recorded answers. |
| Live 2D | `$GODOT --path . res://examples/live_2d/main.tscn` | Prompt box, no chat transcript: every answer becomes the canvas. |
| Gallery | `$GODOT --path . res://examples/gallery/gallery.tscn` | Static programs for every component group: text, layout, inputs, media, play, SVG drawing. |
| Editor dock | open `examples/editor_demo/editor_demo.tscn` in the editor, open the **OpenUI** dock, select the enemies, ask for a tuning panel | The model answers with a panel; edits are written to the selected nodes through `EditorUndoRedoManager`. |
| Web build | Project > Export > Web (preset included) | Runs in replay mode. For live answers set `window.OPENUI_WEB_PROXY` and deploy `tools/proxy/worker.js` (Cloudflare Worker that holds the key). |

All examples work with no network and no key: when no LLM is configured they replay recorded model output through the same streaming path as a live response.

## Works in existing games

The addon has been dropped into three pinned Godot games. Each integration keeps the original game scene and adds a small host bridge plus an offline `.oui` replay:

- [Godot TPS demo](examples/integrations/tps-demo/README.md) — in-world armory terminal; 237 integration lines + 3 patched gameplay lines. [Before](docs/shots/game-tps-demo-before.png) · [After](docs/shots/game-tps-demo-after.png)
- [GDQuest Open RPG](examples/integrations/godot-open-rpg/README.md) — Smith shop bound to the real inventory resource; 177 integration lines. [Before](docs/shots/game-godot-open-rpg-before.png) · [After](docs/shots/game-godot-open-rpg-after.png)
- [Kenney Starter Kit City Builder](examples/integrations/Starter-Kit-City-Builder/README.md) — advisor cards select the real Builder preview; 198 integration lines. [Before](docs/shots/game-Starter-Kit-City-Builder-before.png) · [After](docs/shots/game-Starter-Kit-City-Builder-after.png)

Run `tools/games/setup.sh <name>` to clone the exact upstream commit outside this repository, copy `addons/openui`, apply the small scene patch, and install the integration files.

## Game Kit

A reusable game UI library on top of the renderer: drag-and-drop inventory, item compare tooltips, branching dialogue, quest log, loot window, cooldown buttons, and world-bound `Waypoint` / `Highlight` components that act on your game objects through a small `OpenUIWorld` registry. Themable per game, works with streaming, bindings, actions and tools, and runs offline from recordings in the tavern. See [docs/GAME_KIT.md](docs/GAME_KIT.md).

![Item compare and a highlighted prop on Brom's counter](docs/shots/kit-compare.png)

## Conformance

Renderer comparisons against OpenUI's official React Intelligent UI renderer are in [docs/PARITY.md](docs/PARITY.md). Recreate them with `tools/parity/run.sh`.

```bash
source tools/env.sh
$GODOT --headless --path . -s tests/run_conformance.gd
# L1 conformance: 59/59
# L2 conformance: 12/12
```

Streaming equals batch parsing, checked by a seeded fuzz test (`tests/stream_fuzz.gd`: random chunk splits of every fixture and recording, truncated streams, malformed model output):

```bash
$GODOT --headless --path . -s tests/stream_fuzz.gd
# stream fuzz: 12640 streams, 0 mismatches (1750 recovery cases)
```

Benchmark (`tools/bench.gd`; tables with the pre-change baseline and what is still not incremental in [docs/BENCH.md](docs/BENCH.md); shared 16-thread Ryzen 9 7940HS, headless): streaming cost no longer grows with the program already received. In a 2,000-statement program a 12-character update now costs about 5 ms (about 1.3 ms when the program is a short root of 20-row sections) where it used to cost 150-210 ms, a 64-character chunk through the stream parser takes 0.3 / 0.6 / 4.3 ms at 20 / 200 / 2,000 statements against 1 / 9 / 108 ms for a from-scratch re-parse, and no update after the root statement evaluates more than 3 statements or visits more than 2 nodes. Completed statements are parsed once, only new or changed statements and the statements that depend on them (references, `$state`, Query results) are evaluated again, and `OpenUIView` reconciles only the changed subtrees. Not incremental: a long statement is re-parsed while it is the pending tail (the benchmark's 18 KB root line costs up to 50 ms per update while it streams), re-evaluating a statement costs time proportional to its own child list, and `end_stream()` does one full batch parse and reconcile (about 230 ms at 2,000 statements) so a stream always ends on exactly the batch result. Run the benchmark with `nice -n 10`; the machine is shared, so single numbers vary by about 30%.

The L1/L2 fixtures come from the OpenUI repository. Incremental evaluation and reconcile are checked against from-scratch parsing and rendering at every push (`tests/incremental_equiv.gd`, `tests/incremental_view.gd`). Other headless checks: `tests/smoke_render.gd`, `run_functions.gd`, `gallery_smoke.gd`, `live_smoke.gd` (pass `replay`), `tavern_smoke.gd`, `editor_tools_smoke.gd`, `game_kit_smoke.gd`.

## Streaming notes

- Incremental lexer, parser and evaluator: partial tokens, unclosed brackets and unresolved references are tolerated mid-stream; completed statements are never parsed or evaluated again unless something they depend on changes; `end_stream()` finalizes with one batch parse.
- Components are keyed by their statement path. A chunk that changes one value updates that node; siblings keep their node, focus and scroll.
- Half-streamed props never reach state. Input defaults are captured only when the program is complete.
- Newly created nodes fade in over ~0.12 s (`reveal_pacing`, off under `reduced_motion`), so cards arrive instead of popping.
- Edits: `apply_patch()` merges changed statements into the running program, and `OpenUISession.ask()` on an existing screen asks the model for only the changed statements.

## Coverage

All 50 Intelligent UI components and 59 functions are implemented. 46 components and 55 functions are full in [docs/COVERAGE.md](docs/COVERAGE.md); the remaining partial entries identify renderer capabilities that need a TeX/ICU/tessellation engine or richer component-host integration.

## LLM configuration

OpenAI-compatible chat completions with streaming. Set environment variables, or put them in a `.env` file at the project root (gitignored):

```
OPENUI_LLM_API_BASE=https://api.openai.com/v1
OPENUI_LLM_API_KEY=...
OPENUI_LLM_MODEL=...
```

Without a complete configuration the examples fall back to replay. Web builds never hold a key; they talk to the proxy in `tools/proxy/worker.js` (origin allow-list, model allow-list, rate limit).

## Architecture

```mermaid
flowchart LR
    LLM[LLM / replay recording] -->|SSE chunks| Client[OpenUILLMClient<br/>HTTP or web transport]
    Client --> Session[OpenUISession<br/>prompt, history, tools]
    Session -->|push / end_stream| View[OpenUIView]
    View --> Parser[Lexer + stream parser<br/>program, state, queries]
    Parser --> Reconciler[Reconciler<br/>stable nodes]
    Reconciler --> Controls[Native Control nodes<br/>50 components]
    Controls -->|action, tool_call| Session
    Session -->|register_tool| Host[Your game / editor code]
```

```
addons/openui/
  lang/       lexer, parser, stream parser, validation, program
  runtime/    OpenUIView (reconciler), OpenUISession
  llm/        OpenAI-compatible client, HTTP and web transports
  library/    component registry, functions, themes, specs and prompts
  editor/     editor dock and undoable selection tools
examples/     tavern_3d, live_2d, gallery, editor_demo
tools/        recorders, screenshot and demo-tour scripts, web proxy
```

## Demo video

`tools/demo_tour.gd` is a deterministic scripted run (replay recordings, no network) recorded with Godot Movie Maker. The shot list and voice-over script are in [docs/VIDEO.md](docs/VIDEO.md).

## License and notices

MIT, Copyright (c) 2026 Yigitcan Kizil (see [LICENSE](LICENSE)).

- OpenUI Lang specification and conformance fixtures: MIT, from the OpenUI project (`tests/fixtures/LICENSE.openui`).
- 3D models and textures in `assets/polyhaven/`: [Poly Haven](https://polyhaven.com), CC0.
- Stylized tavern models in `assets/kaykit_adventurers/`: [KayKit Character Pack: Adventurers 1.0](https://github.com/KayKit-Game-Assets/KayKit-Character-Pack-Adventures-1.0) by Kay Lousberg, CC0 1.0 (exact license text in `assets/kaykit_adventurers/LICENSE.txt`).
- Stylized tavern props in `assets/kaykit_dungeon/`: [KayKit Dungeon Remastered 1.0](https://github.com/KayKit-Game-Assets/KayKit-Dungeon-Remastered-1.0) by Kay Lousberg, CC0 1.0 (exact license text in `assets/kaykit_dungeon/LICENSE.txt`).
- Icons in `addons/openui/icons/`: [Lucide](https://lucide.dev), ISC.
- Tavern fonts in `assets/fonts/`: IM FELL English, IM FELL English SC, Cabin Sketch, and Caveat from [Google Fonts](https://fonts.google.com), SIL Open Font License 1.1 (license files beside each family).
- Tavern audio in `assets/audio/`: [Kenney RPG Audio](https://kenney.nl/assets/rpg-audio) and [Crowded Pub](https://opengameart.org/content/crowded-pub), CC0 1.0 (details in `assets/audio/CREDITS.md`).

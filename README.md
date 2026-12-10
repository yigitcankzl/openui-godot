# OpenUI for Godot

**A pure-GDScript [OpenUI](https://github.com/thesysdev/openui) renderer that streams a model's UI into native Godot nodes: Control panels or real 3D game objects.** Godot 4.7, no GDExtension, no C#, no web view.

![The Storyteller's Table: an AI game master's answer, rendered as skeletons rising next to a map and a die](docs/shots/adv-2b-rise.png)

![One answer streaming in: the map unrolls, skeletons rise, loot drops](docs/shots/readme-stream-strip.png)

The model writes OpenUI Lang. Instead of a chat bubble, each answer becomes a game moment: the map unrolls, skeletons rise, dice roll, loot drops, a quest note pins itself to the board. The same parser and streaming engine also build ordinary `Control` panels.

## Judges start here

Needs **Godot 4.7** (standard build, not .NET). Try it in the browser first: no install, no key (replay mode, see [honest notes](#honest-notes)). Hosting notes are in [docs/WEB.md](docs/WEB.md).

```bash
git clone <this repo> && cd <this repo>
export GODOT=/path/to/Godot_v4.7-stable_linux.x86_64   # or have `godot` / `godot4` on PATH
source tools/env.sh                                    # resolves $GODOT, keeps Godot user data in .home/
$GODOT --headless --path . --import                    # first run only: imports assets
$GODOT --path .                                        # opens the launcher
```

The launcher has three buttons (keys `1`/`2`/`3`; `Esc` inside a demo comes back):

| | Demo | What it shows |
|---|---|---|
| 1 | **The Storyteller's Table** | The hero demo. An AI game master; every answer is a 3D scene on a table. Click a road card, roll the die, take the loot (mouse; `Esc` frees it). |
| 2 | **Brom's Shop** | Walk the tavern (WASD, `E` to talk). Wares appear as items on the counter with price tags and coin piles; buying goes through registered tools. |
| 3 | **Panels & 2D** | The classic path: prompt box, every answer becomes a native Control canvas. |

No API key is needed: without one every demo replays recorded model output through the same streaming path as a live response. To go live, see [Live mode](#live-mode).

Check the claims yourself (about a minute, headless):

```bash
$GODOT --headless --path . -s tests/run_conformance.gd    # L1 59/59, L2 12/12
$GODOT --headless --path . -s tests/stream_fuzz.gd        # streaming == batch on random chunk splits
$GODOT --headless --path . -s tests/world_view_smoke.gd   # the 3D renderer; every tests/*.gd is a headless check
```

A prebuilt addon zip is produced by `tools/package_addon.sh` into `dist/` (gitignored; run it, or just copy `addons/openui`).

## Use it in your game

Copy `addons/openui` into your project (or unzip the `dist/` addon zip at the project root). Enabling the plugin is only needed for the editor dock; the runtime classes work without it.

**Control panel** (a model-driven screen):

```gdscript
var view := OpenUIView.new(); add_child(view)
var client := OpenUILLMClient.new(); add_child(client)       # reads OPENUI_LLM_* env or .env
var session := OpenUISession.new(); add_child(session)
session.bind(view, client)
session.register_tool("get_inventory", func(_args): return {"items": ["sword", "map"]})
session.ask("a blacksmith shop")                              # or: view.set_program('root = Text("Hello")')
```

**Real 3D objects** (same session, a world view instead of a panel):

```gdscript
var world := OpenUIWorldView.new(); add_child(world)
world.register_anchor("table", $Table/Anchor)                 # where parts may be placed
session.bind(world, client)
session.register_tool("roll", func(args): return GameRules.roll(args.get("sides", 20)))
session.ask("The party enters the keep")                      # model answers: Area([MapTable(...), Enemy(...), Dice(...)])
```

World parts: `MapTable`, `Enemy`, `Dice`, `Note`, `ChoiceCard`, plus `Item`, `PriceTag`, `Say`, `CoinPile`, `CameraFocus`. Each is a small `Node3D` scene in `addons/openui/world3d/parts/`; add your own the same way.

## How it works

```mermaid
flowchart LR
    LLM[LLM or replay recording] -->|SSE chunks| Client[OpenUILLMClient]
    Client --> Session[OpenUISession<br/>prompt, history, tools]
    Session -->|push| Parser[Lexer + stream parser + evaluator]
    Parser --> Panel[OpenUIView<br/>native Control nodes]
    Parser --> World[OpenUIWorldView<br/>3D parts at anchors]
    Panel -->|action, tool_call| Session
    World -->|activated, tool_call| Session
    Session -->|register_tool| Host[Your game code]
```

- **One engine, two render targets.** The OpenUI Lang lexer, incremental parser and evaluator are shared. `OpenUIView` reconciles the result into `Control` nodes; `OpenUIWorldView` reconciles it into 3D parts placed at named anchors. Nodes keep a stable identity per statement, so a chunk that changes one value touches one node.
- **Streaming.** Partial tokens, unclosed brackets and forward references are tolerated mid-stream; completed statements are never parsed twice; new nodes fade or animate in.
- **Query and Mutation tools.** `Query`, `Mutation`, `$state`, `@Run`, `@ToAssistant` run against tools you register from GDScript.
- **The model never computes outcomes.** It describes the scene and declares which tool decides what happens. Damage, gold and hit points live in your game code (`AdventureState`); dice rolls come from the die node being activated, and the result goes back to the model as an event.
- **Three surfaces beyond the demos:** an editor dock that edits real scene nodes with undo, and integrations into three existing open-source games (below).

## Proof

| Check | Result |
|---|---|
| OpenUI L1 / L2 conformance fixtures | **59/59** and **12/12** |
| Intelligent UI components / functions | all 50 / 59 implemented; 46 / 55 full ([docs/COVERAGE.md](docs/COVERAGE.md)) |
| Streaming vs batch fuzz | 13,760 random-split streams, 0 mismatches (1,820 recovery cases) |
| Incremental benchmark, 2,000-statement program, 12-character updates | p50 **5.2 ms**, p95 **31.8 ms**, max 43 ms ([docs/BENCH.md](docs/BENCH.md)) |
| Live-model eval, 55 sequential calls | 55/55 usable renders, 42/55 strictly clean (76%) ([docs/EVALS.md](docs/EVALS.md)) |
| React vs Godot renderer parity | [docs/PARITY.md](docs/PARITY.md) |

Notes on the benchmark: the p95 is dominated by updates that finish a long statement while it is still the pending tail; after the root statement the p95 is 6.9 ms. `end_stream()` does one full batch parse (about 225 ms at 2,000 statements). Machine: shared 16-thread Ryzen 9 7940HS, headless; numbers vary by about 30%.

"Strictly clean" counts a call only if there are no unresolved references, no unknown components, and every request-specific tool/component is present. The eval's usable-render metric is more lenient (recoverable parser diagnostics are warnings).

## Honest notes

- **Offline replay is recorded, keyword-matched output.** With no key, Brom's Shop and Panels & 2D pick a recording by keyword score against what you type. The Storyteller's Table prefers untouched `.ouirec` captures with the live chunk timing and shows a `REPLAY · <model> · <date>` badge (bundled hand-written `.oui` beats show `PREVIEW · hand-authored program`); press `T` and it plays the closest recorded request or says that a live model is needed. It exercises the real streaming parser and renderer, but it is not a model improvising. Web builds always replay unless a proxy is configured.
- **Live mode needs an OpenAI-compatible chat-completions endpoint with streaming.** The live path is evaluated (above) but quality depends on the model; strict-clean was 76%, not 100%.
- 4 Intelligent UI components and 4 functions are partial (they need a TeX/ICU/tessellation engine or deeper host integration).
- Software GL (headless, llvmpipe, browser SwiftShader) is slow; the screenshots were captured there.

## Live mode

OpenAI-compatible chat completions with streaming. Set environment variables, or put them in a `.env` file at the project root (gitignored):

```
OPENUI_LLM_API_BASE=https://api.openai.com/v1
OPENUI_LLM_API_KEY=...
OPENUI_LLM_MODEL=...
```

Pass `-- replay` after the scene arguments to force recordings even when a key is set. Web builds never hold a key; they talk to the proxy in `tools/proxy/worker.js` (origin allow-list, model allow-list, rate limit) via `window.OPENUI_WEB_PROXY`.

The adventure records each live answer under `examples/adventure/recordings/live/` as JSON containing only model, date, user prompt, and `{t_ms, text}` chunks—never the key. Pass `-- showcase` to show the real incoming OpenUI Lang beside each object as its completed statement appears; `X` toggles that overlay.

## Other examples

| Example | Run |
|---|---|
| Gallery | `$GODOT --path . res://examples/gallery/gallery.tscn`: static programs for every component group |
| Editor dock | open `examples/editor_demo/editor_demo.tscn`, open the **OpenUI** dock, select the enemies, ask for a tuning panel; edits go through `EditorUndoRedoManager` |
| Web build | Project > Export > Web (preset included, Compatibility renderer); see [docs/WEB.md](docs/WEB.md) |

## Works in existing games

The addon has been dropped into three pinned Godot games. Each integration keeps the original game scene and adds a small host bridge plus an offline `.oui` replay:

- [Godot TPS demo](examples/integrations/tps-demo/README.md) — in-world armory terminal; 237 integration lines + 3 patched gameplay lines. [Before](docs/shots/game-tps-demo-before.png) · [After](docs/shots/game-tps-demo-after.png)
- [GDQuest Open RPG](examples/integrations/godot-open-rpg/README.md) — Smith shop bound to the real inventory resource; 177 integration lines. [Before](docs/shots/game-godot-open-rpg-before.png) · [After](docs/shots/game-godot-open-rpg-after.png)
- [Kenney Starter Kit City Builder](examples/integrations/Starter-Kit-City-Builder/README.md) — advisor cards select the real Builder preview; 198 integration lines. [Before](docs/shots/game-Starter-Kit-City-Builder-before.png) · [After](docs/shots/game-Starter-Kit-City-Builder-after.png)

Run `tools/games/setup.sh <name>` to clone the exact upstream commit outside this repository, copy `addons/openui`, apply the small scene patch, and install the integration files.

## Game Kit

A reusable game UI library on top of the renderer: drag-and-drop inventory, item compare tooltips, branching dialogue, quest log, loot window, cooldown buttons, and world-bound `Waypoint` / `Highlight` components that act on your game objects through a small `OpenUIWorld` registry. Themable per game, works with streaming, bindings, actions and tools, and runs offline from recordings in the tavern. See [docs/GAME_KIT.md](docs/GAME_KIT.md).

![Item compare and a highlighted prop on Brom's counter](docs/shots/kit-compare.png)

## Streaming and benchmark details

- Incremental lexer, parser and evaluator: partial tokens, unclosed brackets and unresolved references are tolerated mid-stream; completed statements are never parsed or evaluated again unless something they depend on changes; `end_stream()` finalizes with one batch parse.
- Components are keyed by their statement path. A chunk that changes one value updates that node; siblings keep their node, focus and scroll.
- Half-streamed props never reach state. Input defaults are captured only when the program is complete.
- Newly created nodes fade in over ~0.12 s (`reveal_pacing`, off under `reduced_motion`), so cards arrive instead of popping.
- Edits: `apply_patch()` merges changed statements into the running program, and `OpenUISession.ask()` on an existing screen asks the model for only the changed statements.


Benchmark details (`tools/bench.gd`; tables with the pre-change baseline and what is still not incremental in [docs/BENCH.md](docs/BENCH.md); shared 16-thread Ryzen 9 7940HS, headless): streaming cost no longer grows with the program already received. In a 2,000-statement program a 12-character update now costs about 5 ms (about 1.3 ms when the program is a short root of 20-row sections) where it used to cost 150-210 ms, a 64-character chunk through the stream parser takes 0.3 / 0.6 / 4.3 ms at 20 / 200 / 2,000 statements against 1 / 9 / 108 ms for a from-scratch re-parse, and no update after the root statement evaluates more than 3 statements or visits more than 2 nodes. Completed statements are parsed once, only new or changed statements and the statements that depend on them (references, `$state`, Query results) are evaluated again, and `OpenUIView` reconciles only the changed subtrees. Not incremental: a long statement is re-parsed while it is the pending tail (the benchmark's 18 KB root line costs up to 50 ms per update while it streams), re-evaluating a statement costs time proportional to its own child list, and `end_stream()` does one full batch parse and reconcile (about 230 ms at 2,000 statements) so a stream always ends on exactly the batch result. Run the benchmark with `nice -n 10`; the machine is shared, so single numbers vary by about 30%.


Other headless checks: `tests/smoke_render.gd`, `run_functions.gd`, `gallery_smoke.gd`, `live_smoke.gd` (pass `-- replay`), `tavern_smoke.gd`, `adventure_smoke.gd`, `world_view_smoke.gd`, `parts_smoke.gd`, `editor_tools_smoke.gd`, `game_kit_smoke.gd`, `incremental_equiv.gd`, `incremental_view.gd`.

## Layout

```
addons/openui/
  lang/       lexer, parser, stream parser, validation, program
  runtime/    OpenUIView (reconciler), OpenUISession
  world3d/    OpenUIWorldView and the 3D parts
  llm/        OpenAI-compatible client, HTTP and web transports
  library/    component registry, functions, themes, specs and prompts
  editor/     editor dock and undoable selection tools
examples/     launcher, adventure, tavern_3d, live_2d, gallery, editor_demo, integrations
tools/        env.sh, recorders, screenshot scripts, web proxy, benchmarks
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

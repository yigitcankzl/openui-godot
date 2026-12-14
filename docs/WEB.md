# Web build

The launcher, the three demos and the Playground run in the browser: Godot 4.7 Web export, Compatibility renderer (WebGL 2),
single-threaded, so no `SharedArrayBuffer` and no special headers. Any static host works. The build holds no key:
with no proxy configured it runs in [replay mode](#replay-mode) and plays recorded answers through the same
streaming parser and renderer. Setting `window.OPENUI_WEB_PROXY` to a proxy URL (see the Worker section below)
switches to live answers and brings back the free-text prompts.

## Replay mode

Whenever no live model is configured (desktop: no key in `.env` or the environment; web: no
`window.OPENUI_WEB_PROXY`), the demos never offer a free-text prompt, because no model could answer it.
Each one lists the prompts it has answers for instead, worded exactly as they were recorded, each with a source
tag, and plays the picked one through the real streaming parser and renderer:

| Demo | Plays on open | Choices (keys 1-9, click) |
|------|---------------|---------------------------|
| The Storyteller's Table | the recorded opening (beat 1) | **T** lists the recorded requests: the newest take of each distinct free prompt in `examples/adventure/recordings/live/` (8, tagged `recorded · qwen3-next-80b-instruct · <date>`). **R** replays, **N** plays the next. |
| Brom's Shop | Mara's quest board and Brom's 3D counter | **E** next to an NPC opens the question list: Mara's three recorded questions (`recorded · 2026-12-09`, `tools/record_tavern.gd`) and the rumor board, and Brom's 3D wares and their gold patch, which are `hand-authored`. |
| Panels & 2D | the blacksmith shop | three cards with the full recorded prompts from `tools/record_stream.gd` (`recorded · 2026-12-09`). |

The 9 Dec recorders did not log the model name, so those tags carry only the date. Every demo has Replay, Next
and a 1×/2×/4× speed toggle, and a small note in its own HUD style: "Replay mode — recorded answers, no model
calls. Add a key (desktop .env) or a proxy (web) for live." In the Playground, pasting is the visitor's own input,
not a model call; its [Ask box](#ask-box-live-answers-in-the-playground) has its own switch,
`window.OPENUI_ASK_PROXY`, and plays three recorded answers while that is empty. `examples/launcher/demo_mode.gd` decides the mode and holds the shared helpers;
`examples/launcher/replay_choices.gd` is the card list. `tests/replay_mode_smoke.gd` checks both modes (live with a
fake configuration that is never called), and `tools/shoot_replay_mode.gd` shoots every demo in replay mode.

## Build

```bash
source tools/env.sh
$GODOT --headless --path . --import                 # once per clone
mkdir -p export/web && touch export/.gdignore       # keeps the editor from importing the build output
$GODOT --headless --path . --export-release "Web" export/web/index.html
```

Export templates must be installed for 4.7 (`tools/env.sh` keeps Godot's data under `.home/`, so they live in
`.home/data/godot/export_templates/4.7.stable/`). Output: `index.html`, `index.js`, `index.wasm`, `index.pck`,
two audio worklets and icons. `export/` is gitignored.

The preset (`export_presets.cfg`, "Web") uses the custom shell `web/shell.html` (loading bar, start-up error notice,
`window.OPENUI_BOOT` timings). `include_filter` adds the non-resource files the demos read at run time
(`*.oui`, `*.ouirec`, `*.txt`). `exclude_filter` drops tests, tools, docs, the integration/gallery/editor examples,
the editor plugin, `.env`, the git-ignored local output folders (`baked/`, which the bake tests fill with
large scenes, `video/`, `dist/`), the Poly Haven sets no web scene uses (treasure chest, kite shield, chandelier, barrels,
stool, round table, medieval wood), the `assets/kaykit_skeletons/*.glb` copies (the world parts load the
addon's bundled copies through the asset registry), and the addon's copies of the two KayKit character models and
the four paper fonts (the shop and the asset registry load the `assets/` copies; `OpenUIWorldAssetBundle.resolve_path`
falls back to them when the addon copy is missing).

## Serve and test locally

```bash
python3 -m http.server 8765 --bind 127.0.0.1 --directory export/web    # http://127.0.0.1:8765
PLAYWRIGHT_DIR=/path/to/node_modules node tools/web_test.mjs /tmp/web-shots 8765
```

`tools/web_test.mjs` drives one muted headless Chromium (real GPU through ANGLE/EGL; `GPU=swiftshader` for
software GL) through the launcher, the adventure (recorded opening, **T** for the recorded requests, **6** for
the merchant answer, `Y` three times, right-click on a part for the inspector), Brom's shop (board and counter
play on open) and Panels & 2D (the prompt cards, **3** for the sales recording), writes twelve screenshots and
prints engine-ready/first-frame times and any console errors. `MOCK_PROXY=1` serves a recorded adventure answer
from a local SSE endpoint and points `OPENUI_WEB_PROXY` at it: live mode, so **T** opens the free prompt, which
goes through the proxy path. In a shell that sourced `tools/env.sh` (which moves `XDG_CACHE_HOME`), point
Playwright at its browsers with `PLAYWRIGHT_BROWSERS_PATH=~/.cache/ms-playwright`.

## Playground

The Playground (launcher key 2, `examples/playground/`) is the scene a judge or visitor is most likely to try first,
so it has its own browser test:

```bash
python3 -m http.server 8765 --bind 127.0.0.1 --directory export/web    # http://127.0.0.1:8765
PLAYWRIGHT_DIR=/path/to/node_modules node tools/web_playground_test.mjs /tmp/web-playground 8765
```

It walks launcher → Playground → Ctrl+V into the editor → Stream → `Y` three times → Paste button (a recorded 3D
answer) → `Y` → Paste button with the clipboard API refused (paste box, native Ctrl+V into it) → a 1-character stream
of the broken sample, writes `pg-*.png`, reads the playground's state from `window.OPENUI_PLAYGROUND.state` and
exits non-zero on a failed step or a console error.

Clipboard in the web build: Godot's own clipboard is a cache there (it only holds text Godot copied), and Godot's key
handler cancels the default action of Ctrl+V, which also cancels the browser's paste. `playground_clipboard.gd`
injects a capture-phase `keydown` listener that takes Ctrl/Cmd+V before Godot sees it, so the browser fires its
`paste` event and the clipboard text goes to Godot through `JavaScriptBridge`: no permission prompt. If no paste event
follows within 300 ms, it falls back to `navigator.clipboard.readText()`. The Paste button uses `readText()` directly
(Chrome may ask once for clipboard access; Firefox shows its own Paste confirmation); if that is refused or missing,
an HTML paste box opens over the canvas, where native paste always works.

![The web build's paste box: an HTML textarea over the canvas, filled by native Ctrl+V after the clipboard API was refused](shots/playground-web-paste-box.png)

Result on 2026-12-12 (headless Chromium, machine GPU, local server): engine ready 3.5 s; the Playground opens and
renders its first sample (29 statements) in about 0.6 s; Ctrl+V arrived as one paste event; a pasted default-library
answer streamed in 16-character chunks at 1.3 ms per `push()` with the first node 6 ms in; the first world program
loads the 3D table in about 3.5 s, then streams at about 12 ms per `push()`; a 603-chunk, 1-character stream of the
broken sample ends with the same 7 statements and 1 error as the instant render; no console errors.

Re-measured after the streaming fix below: a 31-chunk world stream (the recorded merchant answer) at 4.8 ms per
`push()` (was about 12 ms), a 61-chunk one (skeleton knights) at 9.4 ms; panel streams at 1.3-1.5 ms.

**Where the world stream's time went.** A quick profile on desktop Compatibility (the skeleton-knights answer in
4-character chunks): the parser took 0.17 ms per push and reconciling the 3D parts about 1.2 ms; the other ~5 ms was
the hidden X-ray panel (`OpenUIXRay`, attached by the adventure) rebuilding one Control row per source line on
every streamed chunk and every 0.42 s cursor blink, while nobody could see it. It now builds rows only while it is
shown, at most once per frame: 6.6 → 1.5 ms per push on desktop. What is left is mostly relayout of the anchor
groups and scenery around the new parts, which runs on every push and is cheap enough not to throttle.

## Ask box: live answers in the Playground

The Playground's Ask box (top of the editor card, `examples/playground/playground_ask.gd`) sends a question
to a model and streams the answer through `OpenUILLMClient` and `push()` into the panel (Intelligent UI
library) or the 3D table (world parts): the same placeholders, library pick, stats and error list as a
pasted answer. **Auto** picks the table when the question names a place, a fight or things on a table;
**2D panel** and **3D world** force it.

It is off by default. The "Web" preset's head sets `window.OPENUI_ASK_PROXY = ""` next to (and separate
from) `OPENUI_WEB_PROXY`, so an export offers three recorded answers instead, with the note "Live answers
are off on this build":

| Choice | Question (as asked) | Renders |
|--------|---------------------|---------|
| Settings panel | A pause menu settings panel for my game: music and sound volume sliders, a difficulty select, a subtitles switch, and Save and Back buttons. | panel |
| Quest log | A quest log for an RPG: three active quests with progress bars and gold rewards, and a small chart of XP earned this week. | panel |
| Potion stall · 3D | A potion seller's stall at a forest crossroads: three potions with price tags on the counter and a pile of coins. | 3D table |

Each is a real `qwen3-next-80b-instruct` answer recorded on 2026-12-14 through the proxy below
(`tools/live-proxy/record_answers.sh`), stored as `examples/playground/ask/*.ouirec` with the question, model
id as the API returned it, date and every chunk with its time, and replayed at that timing.

![The Ask box in recorded mode: three recorded questions, the model and date, and a recorded settings panel streamed into the Playground](shots/playground-ask-recorded.png)

To go live, run the proxy (`tools/live-proxy/`, Node stdlib, Docker image, Caddy `handle /api/*`; deploy
steps in [its README](../tools/live-proxy/README.md)) and point the export at it:

```bash
tools/live-proxy/enable_ask.sh export/web https://openui-godot.yigitcankzl.dev/api
```

The browser then sends only `{"messages":[{"role":"user","content":"<question>"}]}` to
`<base>/panel/chat/completions` or `<base>/world/chat/completions`; the proxy keeps that one message, adds
the bundled system prompt for the mode (`tools/live-proxy/prompts/`, generated from the addon's prompt files
by `tools/live-proxy/export_prompts.gd`), the model and a `max_tokens` cap, and streams back only the answer
text. Limits (defaults): 8 answers per address per hour, 300 per UTC day for everyone, 8 KB bodies,
500-character questions, 2048 tokens, 4 streams at once, one allowed origin. The status line shows
"streaming / done / error" and "7 of 8 left this hour · 291 of 300 today" (`GET <base>/quota`). On a 429 it
says which limit, when it comes back, and shows the recorded answers again.

Desktop: the box is live with a key in `.env` (it then sends the same system prompt itself) or with the
`OPENUI_ASK_PROXY` environment variable; `-- replay` forces the recorded answers. A refused or failed
question leaves the last program in place; the stage is cleared only when the first chunk arrives. Tests:
`tools/run_tests.sh ask_box_smoke` (recorded answers stream to the same tree as a one-shot render; a stub
proxy for live and for 429) and `node --test tools/live-proxy/test/*.test.mjs` (limits, headers, prompt
injection, SSE streaming and no key in any response, against a fake upstream; with `GODOT` set it also drives
the desktop Playground through the real proxy). `tools/shoot_ask_box.gd` shoots the box (the live and limit
shots use a fixed quota, no proxy).

## Sizes and load time (2026-12-12)

| File | Raw | gzip -9 |
|------|-----|---------|
| `index.wasm` | 39.5 MB | 10.1 MB |
| `index.pck` | 26.0 MB | 22.9 MB (textures and meshes are already compressed) |
| `index.js` | 0.28 MB | 0.07 MB |

About 66 MB on disk and about 33 MB over the wire with gzip. Two things took the pck from 44.2 MB (55.4 MB in a
checkout whose `baked/` folder held bake-test output, which the old filter let in) down to 26.0 MB:
`baked/`, `video/` and `dist/` are excluded, and the large 3D textures (the Poly Haven sets the shop and dungeon
use, the sci-fi theme's model textures and the paper theme's textures) import as lossy WebP at quality 0.85
instead of lossless. Their `.import` files are tracked for that (see `.gitignore`); side-by-side shots on the GPU
and on SwiftShader show no visible difference at the table's camera distance. On 2026-12-11 the pck was 33.7 MB;
what came since is the world themes, not the Playground (its scripts and samples are about 40 KB). The wasm is
the stock 4.7 release template; most of what is left in the pck is the skinned KayKit skeletons and characters
(about 10 MB, each glb carries the full 95-clip animation set) and the sci-fi models.

Local load (127.0.0.1, headless Chromium on the machine's GPU): engine ready and first frame drawn 2-4 s after
the page script starts. Throttled to 50 Mbit/s with the cache off (and no gzip, as `python3 -m http.server`
serves): 12.3 s, against 17.1 s for the 55 MB pack. On a real connection the download dominates.

## What works

| State | Result |
|-------|--------|
| Launcher | Renders with the paper fonts and theme thumbnails; keys 1-4 open the adventure, the Playground, the shop and the panels; Esc twice comes back. |
| Adventure opening | The recorded live opening (qwen3-next-80b-instruct) streams; chip `REPLAY · <model> · <date>`, replay-mode note under the theme chip. |
| Recorded requests (T) | Lists the eight recorded requests with model and date; a key or click replays that answer at its recorded chunk timing, same chip. With a proxy, T is the free prompt. |
| `Y` theme cycle | Paper → sci-fi → dungeon → paper, the program carried across. |
| Part inspector | Right-click (or Tab) on a part opens it with the statement, properties and model picker. |
| Brom's shop | Intro card explains replay mode; the room and NPCs render, Mara's board and Brom's counter play on open, **E** lists each NPC's recorded or hand-authored questions. |
| Panels & 2D | Blacksmith recording on open under three recorded-prompt cards; **3** streams the KPI cards, bar chart and table. |
| Playground | Ctrl+V and the Paste button replace the program, Stream and Render instantly work, `Y` cycles panel and world themes, the 3D table loads on the first world program. See [Playground](#playground). |
| Playground Ask box | Recorded answers by default (three choices, model and date in the tooltip, "Live answers are off on this build"); live through `tools/live-proxy` once `OPENUI_ASK_PROXY` is set. See [Ask box](#ask-box-live-answers-in-the-playground). |

No console errors or failed requests during the walk-through, and no key prompt (`web_test.mjs` and
`web_playground_test.mjs`, 2026-12-12). Until then the adventure walk logged 12 `Parameter "material" is null`
engine errors when the free prompt started: the shop/loot `Item` part rebuilt its model on every push while its arguments streamed in
and freed each tinted material copy together with its mesh instance, which leaves Compatibility a stale material.
The part now releases the copies first (`_drop_tints`).

## Known differences from desktop Forward+

- **Paper theme grade.** Compatibility blends each shadowed light into an 8-bit buffer before tonemapping, so the
  lamp-lit page clipped to white and AgX turned it flat grey. Under Compatibility only, the paper stage switches
  to a linear tonemap with an in-shader exposure of 0.18 and saturation 0.78
  (`paper_stage.gd`, `_compat_grade`). The page reads cream again; it is a little brighter and the page line art
  a little darker than in Forward+. Forward+ output is unchanged (pixel-identical opening shot).
- No SSAO/SSIL, volumetric fog or depth-of-field blur in Compatibility: contact shadows under cards and props are
  softer, the dungeon card art is slightly darker, and sci-fi glass panels have less fill.
- Browsers start audio only after the first click or key press (autoplay policy).

## Host on GitHub Pages

1. Export as above and copy the contents of `export/web/` into a branch or folder Pages serves
   (for example the `gh-pages` branch root, or `docs/play/` on main).
2. Settings > Pages > choose that branch/folder. The game is at `https://<user>.github.io/<repo>/`.
3. Keep `index.html` as the entry; do not rename the other files (the loader derives names from `index`).

GitHub Pages serves gzip for `.wasm`/`.js`; `.pck` is already compressed content so it downloads at about its
raw size.

## Host on itch.io

1. Zip the contents of `export/web/` (so `index.html` is at the zip root).
2. New project > Kind of project: HTML > upload the zip, tick "This file will be played in the browser".
3. Viewport size 1280x720, enable "Fullscreen button". No SharedArrayBuffer option is needed.

## Live answers: Cloudflare Worker proxy (free tier)

The browser never holds a key. `tools/proxy/worker.js` holds it, allows one origin and a model list, caps the
request size and rate-limits per IP. It is not deployed by this repo.

1. Install and log in: `npm i -g wrangler && wrangler login`.
2. Create `wrangler.toml` next to `worker.js` (copy the worker to a scratch directory):
   ```toml
   name = "openui-tavern-proxy"
   main = "worker.js"
   compatibility_date = "2024-11-01"

   [vars]
   UPSTREAM_BASE = "https://api.openai.com/v1"      # any OpenAI-compatible base, no trailing slash
   ALLOWED_MODELS = "gpt-4o-mini"                    # first entry is the default ("default" maps to it)
   ALLOWED_ORIGIN = "https://<user>.github.io"       # exact origin of the page, no path, no trailing slash
   RATE_LIMIT = "12"                                 # requests per minute per IP
   ```
3. Store the key as a secret: `wrangler secret put UPSTREAM_API_KEY` (paste the key when asked).
4. `wrangler deploy`. Note the URL, e.g. `https://openui-tavern-proxy.<account>.workers.dev`.
5. Smoke test (replace the origin):
   ```bash
   curl -N https://openui-tavern-proxy.<account>.workers.dev/v1/chat/completions \
     -H "Origin: https://<user>.github.io" -H "Content-Type: application/json" \
     -d '{"model":"default","messages":[{"role":"user","content":"hi"}]}'
   ```
   Without the Origin header (or with another one) it must answer 403.
6. Point the build at it: in the "Web" preset set `html/head_include` to
   `<script>window.OPENUI_WEB_PROXY = "https://openui-tavern-proxy.<account>.workers.dev/v1";</script>`
   (or edit the same line in the exported `index.html`), re-export and re-upload. The client appends
   `/chat/completions`. The chip then reads `live answers`.

`ALLOWED_ORIGIN` is a single exact origin; use a second Worker (or edit the code) for a second site, and for
itch.io use the origin of the game iframe (`https://<id>.hwcdn.net`, check the browser console error).
The per-isolate rate limit is best effort; for hard limits add a Cloudflare rate-limiting rule on the route.
If the proxy fails, the board shows the error; reload and clear `OPENUI_WEB_PROXY` to fall back to replay mode.

## Browser notes

- The 2D UI is laid out for 1280x720. On the web the root window stretches it from that base
  (`Nav`, `content_scale_mode = canvas_items`, aspect `expand`), so a 1080p window or a 2x Retina
  canvas shows the same layout at a readable size instead of one physical pixel per unit; 3D still
  renders at the canvas's full resolution. Desktop keeps its native-pixel layout.
- Esc first closes what is open (the part inspector, the free prompt or the recorded requests, a talk panel), then returns to the
  launcher; in a text field it lets go of the field and returns.

- Mouse look needs pointer lock, which browsers only grant after a click. Esc releases the mouse (browser
  behaviour); a second Esc returns to the launcher.
- The tavern ignores one oversized relative mouse movement right after pointer lock engages (a Chromium quirk).
